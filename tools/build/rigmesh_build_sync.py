#!/usr/bin/env python3
"""Opt-in loopback RM01 client for Rigmesh build delegation and artifact sync.

This script has zero effect on normal local Pocket Stronghold 13 builds unless
explicitly invoked. It only talks to a local Rigmesh node over literal loopback
``127.0.0.1`` using ``rigmesh.ipc.v1`` discovery (``ipc.json`` + 64-hex
``ipc-token``), never invokes DNS, refuses symlinks and path traversal, and
verifies SHA-256 manifests with atomic stage-verify-replace commits.
"""
from __future__ import annotations

import argparse
import base64
import binascii
from dataclasses import dataclass
import hashlib
import hmac
import json
import math
import os
import re
import secrets
import socket
import stat
import struct
import subprocess
import sys
import tempfile
import time
from typing import Any, Callable

RM01_MAGIC = b"RM01"
RM01_PREFIX_BYTES = 12
DEFAULT_MAX_HEADER_BYTES = 262_144
DEFAULT_MAX_PAYLOAD_BYTES = 16_777_216
MAX_INLINE_PAYLOAD_BYTES = 12_000_000
DEFAULT_MAX_ARTIFACT_BYTES = 8_388_608
MAX_INFO_FILE_BYTES = 16_384
MAX_TOKEN_FILE_BYTES = 256

IPC_SCHEMA = "rigmesh.ipc.v1"
IPC_INFO_FILE = "ipc.json"
IPC_TOKEN_FILE = "ipc-token"
LOOPBACK_HOST = "127.0.0.1"
DEFAULT_TIMEOUT_SECONDS = 5.0
MAX_TIMEOUT_SECONDS = 120.0

OP_BUILD_DELEGATE = "bsm.build.delegate"
OP_STORAGE_SYNC = "bsm.storage.sync"
OP_HELLO = "bsm.hello"
OP_METRICS = "bsm.metrics"
OP_JOB_SUBMIT = "job.submit"
OP_JOB_STATUS = "job.status"
OP_JOB_LOGS = "job.logs"
OP_JOB_CANCEL = "job.cancel"
OP_JOB_ARTIFACTS = "job.artifacts"
OP_JOB_WORKLOADS = "job.workloads"

JOBS_MANIFEST_SCHEMA = "rigmesh.jobs.manifest.v1"
DEFAULT_JOBS_MANIFEST_PATH = "rigmesh/jobs.manifest.json"
MAX_MANIFEST_BYTES = 262_144
TERMINAL_JOB_STATES = frozenset({"succeeded", "failed", "canceled", "timed_out"})

WORKLOAD_ID_RE = re.compile(r"[A-Za-z0-9._:-]{1,128}")
FLAG_RE = re.compile(r"--?[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
PARAM_KEY_RE = re.compile(r"[A-Za-z][A-Za-z0-9_-]{0,63}")
ALLOWED_PARAM_TYPES = frozenset({"string", "int", "bool"})

DELEGATE_SCHEMA = "bsm.build.delegate.v1"
SYNC_SCHEMA = "bsm.storage.sync.v1"
STATUS_SCHEMA = "ps13.rigmesh.status.v1"
ARTIFACTS_SCOPE = "builds"

ALLOWED_PROJECTS = frozenset({"pocket-stronghold-13"})
ALLOWED_DIRECTIONS = frozenset({"plan", "push", "pull"})
ALLOWED_ARTIFACT_EXTENSIONS = frozenset({".dmb", ".rsc", ".dmm", ".json"})

HEX64_RE = re.compile(r"[0-9a-fA-F]{64}")
TARGET_RE = re.compile(r"[A-Za-z0-9._-]{1,64}")
PEER_ID_RE = re.compile(r"[A-Za-z0-9._:-]{1,128}")
COMMIT_RE = re.compile(r"[0-9a-fA-F]{7,40}")
STATE_TOKEN_RE = re.compile(r"[a-z0-9._-]{1,48}")

SENSITIVE_KEY_MARKERS = (
    "token",
    "secret",
    "password",
    "passwd",
    "authorization",
    "cookie",
    "private_key",
    "api_key",
    "credential",
)

EXIT_OK = 0
EXIT_OFFLINE = 2
EXIT_REFUSED = 3
EXIT_PROTOCOL = 4


class RigmeshSyncError(Exception):
    """Base error with an associated CLI exit code."""

    exit_code: int = EXIT_PROTOCOL


class MeshOfflineError(RigmeshSyncError):
    """Raised when the local Rigmesh node is unconfigured, absent, or unreachable."""

    exit_code: int = EXIT_OFFLINE


class ValidationRefusalError(RigmeshSyncError):
    """Raised when input, IPC discovery metadata, path confinement, or integrity fails."""

    exit_code: int = EXIT_REFUSED


class ProtocolError(RigmeshSyncError):
    """Raised on malformed RM01 frames, invalid replies, or remote refusals."""

    exit_code: int = EXIT_PROTOCOL


@dataclass(frozen=True, slots=True)
class IpcInfo:
    schema: str
    host: str
    port: int
    pid: int
    php_version: str
    started_unix: int
    token_file: str
    token: str


@dataclass(frozen=True, slots=True)
class IpcFrame:
    header: dict[str, Any]
    payload: bytes = b""


@dataclass(frozen=True, slots=True)
class StagedArtifact:
    rel_path: str
    dest_path: str
    tmp_path: str
    kind: str
    size: int
    sha256: str


def _is_strict_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _json_loads_no_duplicates(raw: str, label: str) -> Any:
    def _reject_duplicates(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
        obj: dict[str, Any] = {}
        for key, val in pairs:
            if key in obj:
                raise ValidationRefusalError(f"Duplicate JSON key in {label}.")
            obj[key] = val
        return obj

    try:
        return json.loads(raw, object_pairs_hook=_reject_duplicates)
    except json.JSONDecodeError as exc:
        raise ValidationRefusalError(f"Malformed JSON in {label}.") from exc


def _read_regular_file_bounded(path: str, max_bytes: int, label: str) -> bytes:
    if max_bytes < 0:
        raise ValidationRefusalError(f"Invalid byte limit for {label}.")
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)
    try:
        fd = os.open(path, flags)
    except OSError as exc:
        raise ValidationRefusalError(f"Refusing to open {label} (missing, symlink, or unreadable).") from exc

    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValidationRefusalError(f"{label} must be a regular file.")
        if st.st_size > max_bytes:
            raise ValidationRefusalError(f"{label} exceeds maximum allowed size ({max_bytes} bytes).")

        chunks: list[bytes] = []
        total = 0
        while True:
            chunk = os.read(fd, min(65_536, max_bytes + 1 - total))
            if not chunk:
                break
            total += len(chunk)
            if total > max_bytes:
                raise ValidationRefusalError(f"{label} exceeds maximum allowed size ({max_bytes} bytes).")
            chunks.append(chunk)
        return b"".join(chunks)
    finally:
        os.close(fd)


def assert_loopback_host(host: str) -> None:
    if not isinstance(host, str) or host != LOOPBACK_HOST:
        raise ValidationRefusalError("IPC host must be exactly 127.0.0.1 (loopback only).")


def assert_port(port: Any) -> int:
    if not _is_strict_int(port) or port < 1 or port > 65_535:
        raise ValidationRefusalError("IPC port must be an integer between 1 and 65535.")
    return port


def assert_valid_token(token: str) -> str:
    if not isinstance(token, str) or not HEX64_RE.fullmatch(token):
        raise ValidationRefusalError("IPC token must be a 64-character hexadecimal string.")
    return token


def assert_valid_timeout(timeout: float) -> float:
    if isinstance(timeout, bool) or not isinstance(timeout, (int, float)):
        raise ValidationRefusalError("Timeout must be a finite positive number.")
    value = float(timeout)
    if not math.isfinite(value) or value <= 0.0 or value > MAX_TIMEOUT_SECONDS:
        raise ValidationRefusalError(f"Timeout must be between 0 and {MAX_TIMEOUT_SECONDS} seconds.")
    return value


def assert_valid_project(project: str) -> str:
    if not isinstance(project, str) or project not in ALLOWED_PROJECTS:
        allowed = ", ".join(sorted(ALLOWED_PROJECTS))
        raise ValidationRefusalError(f"Disallowed project. Allowed: {allowed}.")
    return project


def assert_valid_target(target: str) -> str:
    if (
        not isinstance(target, str)
        or target in {".", ".."}
        or target.startswith("-")
        or not TARGET_RE.fullmatch(target)
    ):
        raise ValidationRefusalError("Invalid build target; must match ^[A-Za-z0-9._-]{1,64}$ and not start with '-'.")
    return target


def assert_valid_peer_id(peer_id: str | None) -> str | None:
    if peer_id is None:
        return None
    if not isinstance(peer_id, str) or peer_id.startswith("-") or not PEER_ID_RE.fullmatch(peer_id):
        raise ValidationRefusalError("Invalid peer_id; must match ^[A-Za-z0-9._:-]{1,128}$.")
    return peer_id


def assert_valid_commit(commit: str | None) -> str | None:
    if commit is None:
        return None
    if not isinstance(commit, str) or not COMMIT_RE.fullmatch(commit):
        raise ValidationRefusalError("Invalid commit SHA; must be 7-40 hex characters.")
    return commit.lower()


def assert_valid_direction(direction: str) -> str:
    if not isinstance(direction, str) or direction not in ALLOWED_DIRECTIONS:
        allowed = ", ".join(sorted(ALLOWED_DIRECTIONS))
        raise ValidationRefusalError(f"Invalid sync direction. Allowed: {allowed}.")
    return direction


def assert_valid_hex64(value: str | None, label: str) -> str | None:
    if value is None:
        return None
    if not isinstance(value, str) or not HEX64_RE.fullmatch(value):
        raise ValidationRefusalError(f"Invalid {label}; must be 64 hex characters.")
    return value.lower()


def assert_valid_max_artifact_bytes(max_bytes: int) -> int:
    if not _is_strict_int(max_bytes) or max_bytes < 1 or max_bytes > MAX_INLINE_PAYLOAD_BYTES:
        raise ValidationRefusalError(f"max_artifact_bytes must be between 1 and {MAX_INLINE_PAYLOAD_BYTES}.")
    return max_bytes


def _strip_trailing_separators(path: str) -> str:
    trimmed = path.rstrip("/\\")
    if not trimmed:
        return ""
    # Keep Windows drive roots like "C:\" or "C:/" intact instead of turning them into drive-relative "C:".
    if len(trimmed) == 2 and trimmed[1] == ":" and trimmed[0].isascii() and trimmed[0].isalpha():
        return path[:3]
    return trimmed


def discover_ipc(state_dir: str) -> IpcInfo:
    """Discover and strictly validate ``<state_dir>/ipc.json`` and its 64-hex token file."""
    if not isinstance(state_dir, str) or not state_dir or "\x00" in state_dir:
        raise MeshOfflineError("Rigmesh IPC state directory is not configured.")

    trimmed = _strip_trailing_separators(state_dir)
    if not trimmed or (len(trimmed) == 3 and trimmed[1] == ":" and trimmed[2] in "/\\"):
        raise ValidationRefusalError("IPC state directory must not be a filesystem root.")
    if not os.path.lexists(trimmed):
        raise MeshOfflineError("IPC state directory does not exist (mesh node appears offline).")
    if os.path.islink(trimmed):
        raise ValidationRefusalError("Refusing symlinked IPC state directory.")
    if not os.path.isdir(trimmed):
        raise ValidationRefusalError("IPC state path is not a directory.")

    real_dir = os.path.realpath(trimmed)
    info_path = os.path.join(trimmed, IPC_INFO_FILE)
    if not os.path.lexists(info_path):
        raise MeshOfflineError("ipc.json not found in IPC state directory (mesh node appears offline).")
    if os.path.islink(info_path):
        raise ValidationRefusalError("Refusing symlinked ipc.json file.")
    if not os.path.isfile(info_path):
        raise ValidationRefusalError("ipc.json must be a regular file.")
    real_info = os.path.realpath(info_path)
    if os.path.dirname(real_info) != real_dir:
        raise ValidationRefusalError("ipc.json resolved outside IPC state directory.")

    raw_info = _read_regular_file_bounded(info_path, MAX_INFO_FILE_BYTES, IPC_INFO_FILE)
    try:
        info_text = raw_info.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ValidationRefusalError("ipc.json must be valid UTF-8.") from exc

    data = _json_loads_no_duplicates(info_text, IPC_INFO_FILE)
    if not isinstance(data, dict):
        raise ValidationRefusalError("ipc.json must decode to a JSON object.")
    if data.get("schema") != IPC_SCHEMA:
        raise ValidationRefusalError(f"Unsupported IPC schema; expected {IPC_SCHEMA}.")

    host = data.get("host")
    assert_loopback_host(host)
    port = assert_port(data.get("port"))

    pid = data.get("pid")
    if not _is_strict_int(pid) or pid < 1:
        raise ValidationRefusalError("IPC pid must be a positive integer.")

    token_file = data.get("token_file")
    if (
        not isinstance(token_file, str)
        or token_file in {"", ".", ".."}
        or "/" in token_file
        or "\\" in token_file
        or "\x00" in token_file
        or os.path.basename(token_file) != token_file
    ):
        raise ValidationRefusalError("Invalid IPC token_file name.")

    token_path = os.path.join(trimmed, token_file)
    if not os.path.lexists(token_path):
        raise MeshOfflineError("IPC token file not found in IPC state directory.")
    if os.path.islink(token_path):
        raise ValidationRefusalError("Refusing symlinked IPC token file.")
    if not os.path.isfile(token_path):
        raise ValidationRefusalError("IPC token file must be a regular file.")
    real_token = os.path.realpath(token_path)
    if os.path.dirname(real_token) != real_dir:
        raise ValidationRefusalError("IPC token file resolved outside IPC state directory.")

    raw_token = _read_regular_file_bounded(token_path, MAX_TOKEN_FILE_BYTES, "IPC token file")
    try:
        token_text = raw_token.decode("ascii").rstrip("\r\n")
    except UnicodeDecodeError as exc:
        raise ValidationRefusalError("IPC token file must be ASCII hex.") from exc
    token = assert_valid_token(token_text)

    php_version = data.get("php_version") if isinstance(data.get("php_version"), str) else ""
    started_unix = data.get("started_unix") if _is_strict_int(data.get("started_unix")) else 0

    return IpcInfo(
        schema=IPC_SCHEMA,
        host=host,
        port=port,
        pid=pid,
        php_version=php_version,
        started_unix=started_unix,
        token_file=token_file,
        token=token,
    )


def encode_frame(
    header: dict[str, Any],
    payload: bytes = b"",
    max_header_bytes: int = DEFAULT_MAX_HEADER_BYTES,
    max_payload_bytes: int = DEFAULT_MAX_PAYLOAD_BYTES,
) -> bytes:
    """Encode a single RM01 binary frame."""
    if not isinstance(header, dict):
        raise ValidationRefusalError("RM01 header must be a dictionary.")
    if not isinstance(payload, (bytes, bytearray)):
        raise ValidationRefusalError("RM01 payload must be bytes.")
    raw_header = json.dumps(header, separators=(",", ":"), ensure_ascii=True).encode("utf-8")
    if len(raw_header) <= 0 or len(raw_header) > max_header_bytes:
        raise ValidationRefusalError("RM01 header exceeds frame size limits.")
    if len(payload) > max_payload_bytes:
        raise ValidationRefusalError("RM01 payload exceeds frame size limits.")
    return RM01_MAGIC + struct.pack(">II", len(raw_header), len(payload)) + raw_header + bytes(payload)


def _recv_exact(sock: socket.socket, count: int) -> bytes:
    buf = bytearray()
    while len(buf) < count:
        try:
            chunk = sock.recv(count - len(buf))
        except OSError as exc:
            raise ProtocolError("Error reading RM01 response from local Rigmesh node.") from exc
        if not chunk:
            raise ProtocolError("Local Rigmesh node closed IPC connection early.")
        buf.extend(chunk)
    return bytes(buf)


def sanitize_error_text(value: Any, max_len: int = 160) -> str:
    text = str(value) if value is not None else "unknown_error"
    cleaned = "".join(ch if 32 <= ord(ch) < 127 else " " for ch in text).strip()
    if not cleaned:
        return "unknown_error"
    # Never echo long hex strings that could be tokens.
    cleaned = re.sub(r"[0-9a-fA-F]{40,}", "[redacted-hex]", cleaned)
    return cleaned[:max_len]


def sanitize_value(value: Any, depth: int = 0) -> Any:
    """Recursively strip sensitive keys and bound response sizes before printing."""
    if depth >= 8:
        return "[truncated]"
    if value is None or isinstance(value, (bool, int)):
        return value
    if isinstance(value, float):
        return value if math.isfinite(value) else None
    if isinstance(value, str):
        return sanitize_error_text(value, max_len=256)
    if isinstance(value, list):
        return [sanitize_value(item, depth + 1) for item in value[:64]]
    if isinstance(value, dict):
        out: dict[str, Any] = {}
        for idx, (key, val) in enumerate(value.items()):
            if idx >= 64:
                break
            key_str = sanitize_error_text(key, max_len=64)
            low = key_str.lower()
            if any(marker in low for marker in SENSITIVE_KEY_MARKERS):
                continue
            out[key_str] = sanitize_value(val, depth + 1)
        return out
    return sanitize_error_text(value, max_len=64)


class RigmeshRm01Client:
    """Synchronous loopback-only RM01 IPC client."""

    def __init__(
        self,
        host: str,
        port: int,
        token: str,
        timeout: float = DEFAULT_TIMEOUT_SECONDS,
        max_header_bytes: int = DEFAULT_MAX_HEADER_BYTES,
        max_payload_bytes: int = DEFAULT_MAX_PAYLOAD_BYTES,
    ) -> None:
        assert_loopback_host(host)
        self.host = host
        self.port = assert_port(port)
        self._token = assert_valid_token(token)
        self.timeout = assert_valid_timeout(timeout)
        if max_header_bytes <= 0 or max_payload_bytes < 0:
            raise ValidationRefusalError("Invalid RM01 frame size limits.")
        self.max_header_bytes = max_header_bytes
        self.max_payload_bytes = max_payload_bytes

    @classmethod
    def from_state_dir(cls, state_dir: str, timeout: float = DEFAULT_TIMEOUT_SECONDS) -> RigmeshRm01Client:
        info = discover_ipc(state_dir)
        return cls(info.host, info.port, info.token, timeout=timeout)

    def request(self, op: str, extra_header: dict[str, Any] | None = None, payload: bytes = b"") -> IpcFrame:
        if not isinstance(op, str) or not op.strip():
            raise ValidationRefusalError("RM01 op must not be empty.")
        header: dict[str, Any] = dict(extra_header) if extra_header else {}
        # Set op and token last so caller params cannot override auth or operation routing.
        header["op"] = op.strip()
        header["token"] = self._token

        wire = encode_frame(header, payload, self.max_header_bytes, self.max_payload_bytes)
        try:
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        except OSError as exc:
            raise MeshOfflineError("Unable to create loopback TCP socket.") from exc

        try:
            sock.settimeout(self.timeout)
            try:
                sock.connect((self.host, self.port))
            except (ConnectionRefusedError, TimeoutError, OSError) as exc:
                raise MeshOfflineError("Unable to connect to local Rigmesh IPC server (mesh node offline).") from exc

            try:
                sock.sendall(wire)
            except OSError as exc:
                raise ProtocolError("Failed sending RM01 frame to local Rigmesh node.") from exc

            prefix = _recv_exact(sock, RM01_PREFIX_BYTES)
            if prefix[:4] != RM01_MAGIC:
                raise ProtocolError("Invalid RM01 frame magic from Rigmesh IPC server.")
            header_len, payload_len = struct.unpack(">II", prefix[4:12])
            if header_len <= 0 or header_len > self.max_header_bytes:
                raise ProtocolError("RM01 reply header size out of bounds.")
            if payload_len > self.max_payload_bytes:
                raise ProtocolError("RM01 reply payload size out of bounds.")
            reply_header_raw = _recv_exact(sock, header_len)
            reply_payload = _recv_exact(sock, payload_len) if payload_len else b""
        finally:
            sock.close()

        try:
            reply_header_text = reply_header_raw.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ProtocolError("Malformed JSON in RM01 reply header.") from exc
        try:
            reply_header = _json_loads_no_duplicates(reply_header_text, "RM01 reply header")
        except ValidationRefusalError as exc:
            raise ProtocolError(str(exc)) from exc
        if not isinstance(reply_header, dict):
            raise ProtocolError("RM01 reply header must be a JSON object.")
        if "error" in reply_header:
            raise ProtocolError(f"Rigmesh IPC error: {sanitize_error_text(reply_header['error'])}")
        return IpcFrame(header=reply_header, payload=reply_payload)


def validate_root_dir(root: str) -> tuple[str, str]:
    if not isinstance(root, str) or not root or "\x00" in root:
        raise ValidationRefusalError("Root directory must not be empty.")
    trimmed = _strip_trailing_separators(root)
    if not trimmed:
        trimmed = os.path.sep if root.startswith(os.path.sep) else root
    if os.path.islink(trimmed):
        raise ValidationRefusalError("Refusing symlinked artifact root directory.")
    if not os.path.isdir(trimmed):
        raise ValidationRefusalError("Artifact root directory does not exist.")
    return trimmed, os.path.realpath(trimmed)


def classify_artifact_kind(rel_path: str) -> str:
    if rel_path.endswith(".dmb"):
        return "dmb"
    if rel_path.endswith(".rsc"):
        return "rsc"
    if rel_path.endswith(".storeys.dmm"):
        return "storey_map"
    if rel_path.endswith(".dmm"):
        return "map_dmm"
    if rel_path.endswith(".json"):
        return "map_config_json"
    raise ValidationRefusalError(f"Disallowed artifact extension: {rel_path}")


def validate_relative_artifact_path(rel_path: str) -> str:
    """Validate and normalize a confined POSIX-style relative artifact path."""
    if not isinstance(rel_path, str) or not rel_path:
        raise ValidationRefusalError("Artifact path must be a non-empty relative path.")
    if "\x00" in rel_path or "\\" in rel_path:
        raise ValidationRefusalError("Artifact path must not contain backslashes or NUL bytes.")
    if rel_path.startswith("/"):
        raise ValidationRefusalError("Artifact path must be relative, not absolute.")
    if ":" in rel_path:
        raise ValidationRefusalError("Artifact path must not contain drive or stream colons.")

    parts = rel_path.split("/")
    for part in parts:
        if part in {"", ".", ".."}:
            raise ValidationRefusalError("Artifact path must not contain traversal or empty segments.")
        if any(ord(ch) < 32 or ord(ch) == 127 for ch in part):
            raise ValidationRefusalError("Artifact path contains control characters.")

    filename = parts[-1]
    _, ext = os.path.splitext(filename)
    if ext not in ALLOWED_ARTIFACT_EXTENSIONS:
        allowed = ", ".join(sorted(ALLOWED_ARTIFACT_EXTENSIONS))
        raise ValidationRefusalError(f"Disallowed artifact extension for '{filename}'. Allowed: {allowed}.")
    return "/".join(parts)


def _check_existing_path_confined(root_path: str, real_root: str, rel_path: str, require_file: bool) -> str:
    """Verify no component (existing dir or leaf) is a symlink and realpath stays inside root."""
    parts = rel_path.split("/")
    cur = root_path
    for idx, part in enumerate(parts):
        cur = os.path.join(cur, part)
        is_last = idx == len(parts) - 1
        if os.path.lexists(cur):
            if os.path.islink(cur):
                raise ValidationRefusalError(f"Refusing symlink along artifact path: {rel_path}")
            if not is_last and not os.path.isdir(cur):
                raise ValidationRefusalError(f"Non-directory component in artifact path: {rel_path}")
            if is_last and os.path.isdir(cur):
                raise ValidationRefusalError(f"Artifact path points to a directory: {rel_path}")
        elif is_last and require_file:
            raise ValidationRefusalError(f"Artifact file does not exist: {rel_path}")

    real_candidate = os.path.realpath(cur)
    try:
        common = os.path.commonpath([real_root, real_candidate])
    except ValueError as exc:
        raise ValidationRefusalError(f"Artifact path escaped root: {rel_path}") from exc
    if common != real_root or real_candidate == real_root:
        raise ValidationRefusalError(f"Artifact path escaped root: {rel_path}")
    return cur


def validate_artifact_bytes(rel_path: str, data: bytes, max_artifact_bytes: int) -> str:
    """Validate content rules for .dmb, .rsc, and storey map .dmm/.json artifacts."""
    if not isinstance(data, bytes):
        raise ValidationRefusalError(f"Artifact payload must be bytes: {rel_path}")
    if len(data) == 0:
        raise ValidationRefusalError(f"Artifact must not be empty: {rel_path}")
    if len(data) > max_artifact_bytes:
        raise ValidationRefusalError(
            f"Artifact '{rel_path}' exceeds max inline size ({len(data)} > {max_artifact_bytes} bytes)."
        )

    kind = classify_artifact_kind(rel_path)
    if kind in {"storey_map", "map_dmm"}:
        if b"\x00" in data:
            raise ValidationRefusalError(f"Map artifact contains NUL bytes: {rel_path}")
        try:
            data.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ValidationRefusalError(f"Map artifact is not valid UTF-8: {rel_path}") from exc
    elif kind == "map_config_json":
        if b"\x00" in data:
            raise ValidationRefusalError(f"JSON artifact contains NUL bytes: {rel_path}")
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ValidationRefusalError(f"JSON artifact is not valid UTF-8: {rel_path}") from exc
        parsed = _json_loads_no_duplicates(text, rel_path)
        if not isinstance(parsed, (dict, list)):
            raise ValidationRefusalError(f"JSON artifact must decode to an object or array: {rel_path}")
    return kind


def compute_manifest_sha256(entries: list[dict[str, Any]]) -> str:
    canonical = sorted(
        (
            {
                "bytes": entry.get("bytes"),
                "kind": entry.get("kind"),
                "path": entry["path"],
                "sha256": entry.get("sha256"),
            }
            for entry in entries
        ),
        key=lambda item: str(item["path"]),
    )
    encoded = json.dumps(canonical, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def _dedupe_artifact_paths(paths: list[str]) -> list[str]:
    if not paths:
        raise ValidationRefusalError("At least one --path artifact must be specified.")
    seen: set[str] = set()
    normalized: list[str] = []
    for raw in paths:
        rel = validate_relative_artifact_path(raw)
        if rel in seen:
            raise ValidationRefusalError(f"Duplicate artifact path: {rel}")
        seen.add(rel)
        normalized.append(rel)
    return normalized


def _ensure_parent_dirs_no_symlink(root_path: str, real_root: str, rel_path: str) -> str:
    parts = rel_path.split("/")
    cur = root_path
    for part in parts[:-1]:
        cur = os.path.join(cur, part)
        if os.path.lexists(cur):
            if os.path.islink(cur):
                raise ValidationRefusalError(f"Refusing symlinked parent directory for: {rel_path}")
            if not os.path.isdir(cur):
                raise ValidationRefusalError(f"Parent path is not a directory for: {rel_path}")
        else:
            os.mkdir(cur, 0o755)
        real_cur = os.path.realpath(cur)
        try:
            common = os.path.commonpath([real_root, real_cur])
        except ValueError as exc:
            raise ValidationRefusalError(f"Parent directory escaped root for: {rel_path}") from exc
        if common != real_root:
            raise ValidationRefusalError(f"Parent directory escaped root for: {rel_path}")
    return _check_existing_path_confined(root_path, real_root, rel_path, require_file=False)


def _write_staged_file(dest_path: str, data: bytes, expected_sha256: str) -> str:
    parent = os.path.dirname(dest_path)
    base = os.path.basename(dest_path)
    tmp_path = os.path.join(parent, f".{base}.{secrets.token_hex(8)}.rigmesh.tmp")
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)
    fd = os.open(tmp_path, flags, 0o600)
    try:
        view = memoryview(data)
        written = 0
        while written < len(data):
            n = os.write(fd, view[written:])
            if n <= 0:
                raise OSError("short write while staging artifact")
            written += n
        os.fsync(fd)
    except Exception:
        os.close(fd)
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise
    else:
        os.close(fd)

    # Re-read the staged file before commit to verify exact size and SHA-256 on disk.
    verify_bytes = _read_regular_file_bounded(tmp_path, len(data), f"staged {base}")
    actual_sha256 = hashlib.sha256(verify_bytes).hexdigest()
    if len(verify_bytes) != len(data) or not hmac.compare_digest(actual_sha256, expected_sha256):
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise ValidationRefusalError(f"Staged artifact integrity check failed for {base}.")
    return tmp_path


def _parse_reply_payload_object(payload: bytes) -> dict[str, Any]:
    if not payload:
        return {}
    try:
        text = payload.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ProtocolError("RM01 reply payload is not valid UTF-8.") from exc
    data = _json_loads_no_duplicates(text, "RM01 reply payload")
    if not isinstance(data, dict):
        raise ProtocolError("RM01 reply payload must be a JSON object.")
    return data


def _extract_safe_state(header: dict[str, Any], payload_obj: dict[str, Any], default: str) -> str:
    candidate = payload_obj.get("state", header.get("state"))
    if isinstance(candidate, str) and STATE_TOKEN_RE.fullmatch(candidate):
        return candidate
    return default


def run_delegate(
    *,
    client: RigmeshRm01Client | None,
    project: str,
    target: str,
    peer_id: str | None = None,
    commit: str | None = None,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Send an allowlisted ``bsm.build.delegate`` request."""
    valid_project = assert_valid_project(project)
    valid_target = assert_valid_target(target)
    valid_peer = assert_valid_peer_id(peer_id)
    valid_commit = assert_valid_commit(commit)

    header: dict[str, Any] = {
        "schema": DELEGATE_SCHEMA,
        "project": valid_project,
        "target": valid_target,
        "artifacts_scope": ARTIFACTS_SCOPE,
    }
    if valid_peer is not None:
        header["peer_id"] = valid_peer
    if valid_commit is not None:
        header["commit"] = valid_commit

    if dry_run:
        return {
            "ok": True,
            "dry_run": True,
            "op": OP_BUILD_DELEGATE,
            "request": header,
        }

    if client is None:
        raise MeshOfflineError("Rigmesh IPC client is not configured.")

    reply = client.request(OP_BUILD_DELEGATE, header)
    body = _parse_reply_payload_object(reply.payload)
    if reply.header.get("ok") is False or body.get("ok") is False:
        reason = sanitize_error_text(body.get("error") or body.get("reason") or reply.header.get("reason") or "delegate_refused")
        raise ProtocolError(f"Build delegation refused: {reason}")

    return {
        "ok": True,
        "dry_run": False,
        "op": OP_BUILD_DELEGATE,
        "state": _extract_safe_state(reply.header, body, "accepted"),
        "project": valid_project,
        "target": valid_target,
        "artifacts_scope": ARTIFACTS_SCOPE,
        "reply": sanitize_value({**{k: v for k, v in reply.header.items() if k != "token"}, **body}),
    }


def _build_local_manifest_and_items(
    *,
    root_path: str,
    real_root: str,
    rel_paths: list[str],
    direction: str,
    max_artifact_bytes: int,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    manifest: list[dict[str, Any]] = []
    items: list[dict[str, Any]] = []
    total_raw = 0

    for rel in rel_paths:
        kind = classify_artifact_kind(rel)
        if direction == "plan":
            full = _check_existing_path_confined(root_path, real_root, rel, require_file=False)
            if not os.path.lexists(full):
                manifest.append({"path": rel, "kind": kind, "present": False, "bytes": 0, "sha256": None})
                continue
            data = _read_regular_file_bounded(full, max_artifact_bytes, rel)
            validate_artifact_bytes(rel, data, max_artifact_bytes)
            digest = hashlib.sha256(data).hexdigest()
            manifest.append({"path": rel, "kind": kind, "present": True, "bytes": len(data), "sha256": digest})
        elif direction == "push":
            full = _check_existing_path_confined(root_path, real_root, rel, require_file=True)
            data = _read_regular_file_bounded(full, max_artifact_bytes, rel)
            validate_artifact_bytes(rel, data, max_artifact_bytes)
            total_raw += len(data)
            if total_raw > MAX_INLINE_PAYLOAD_BYTES:
                raise ValidationRefusalError(
                    f"Total push payload exceeds inline RM01 budget ({MAX_INLINE_PAYLOAD_BYTES} bytes)."
                )
            digest = hashlib.sha256(data).hexdigest()
            manifest.append({"path": rel, "kind": kind, "bytes": len(data), "sha256": digest})
            items.append(
                {
                    "path": rel,
                    "kind": kind,
                    "bytes": len(data),
                    "sha256": digest,
                    "content_base64": base64.b64encode(data).decode("ascii"),
                }
            )
        else:
            _check_existing_path_confined(root_path, real_root, rel, require_file=False)
            manifest.append({"path": rel, "kind": kind, "bytes": None, "sha256": None})

    return manifest, items


def _commit_pulled_artifacts(
    *,
    root_path: str,
    real_root: str,
    requested_paths: list[str],
    body: dict[str, Any],
    max_artifact_bytes: int,
    expected_manifest_sha256: str | None,
) -> tuple[list[dict[str, Any]], str]:
    raw_artifacts = body.get("artifacts")
    if not isinstance(raw_artifacts, list):
        raise ProtocolError("Pull reply payload must contain an 'artifacts' list.")

    requested_set = set(requested_paths)
    seen_returned: set[str] = set()
    decoded_entries: list[tuple[str, str, bytes, str]] = []
    manifest_entries: list[dict[str, Any]] = []

    for entry in raw_artifacts:
        if not isinstance(entry, dict):
            raise ProtocolError("Each pulled artifact entry must be a JSON object.")
        rel = validate_relative_artifact_path(entry.get("path", ""))
        if rel not in requested_set:
            raise ValidationRefusalError(f"Server returned unrequested artifact path: {rel}")
        if rel in seen_returned:
            raise ValidationRefusalError(f"Server returned duplicate artifact path: {rel}")
        seen_returned.add(rel)

        expected_size = entry.get("bytes")
        if not _is_strict_int(expected_size) or expected_size < 1 or expected_size > max_artifact_bytes:
            raise ValidationRefusalError(f"Invalid pulled artifact byte count for: {rel}")
        expected_sha = assert_valid_hex64(entry.get("sha256"), f"sha256 for {rel}")
        if expected_sha is None:
            raise ValidationRefusalError(f"Missing sha256 digest for pulled artifact: {rel}")

        b64 = entry.get("content_base64")
        if not isinstance(b64, str) or not b64:
            raise ValidationRefusalError(f"Missing content_base64 for pulled artifact: {rel}")
        try:
            data = base64.b64decode(b64, validate=True)
        except (binascii.Error, ValueError) as exc:
            raise ValidationRefusalError(f"Invalid base64 data for pulled artifact: {rel}") from exc

        if len(data) != expected_size:
            raise ValidationRefusalError(f"Byte length mismatch for pulled artifact: {rel}")
        kind = validate_artifact_bytes(rel, data, max_artifact_bytes)
        actual_sha = hashlib.sha256(data).hexdigest()
        if not hmac.compare_digest(actual_sha, expected_sha):
            raise ValidationRefusalError(f"SHA-256 mismatch for pulled artifact: {rel}")

        decoded_entries.append((rel, kind, data, actual_sha))
        manifest_entries.append({"path": rel, "kind": kind, "bytes": len(data), "sha256": actual_sha})

    missing = sorted(requested_set - seen_returned)
    if missing:
        raise ProtocolError(f"Pull reply omitted requested artifact(s): {', '.join(missing)}")

    # Cross-check server manifest array if supplied.
    if "manifest" in body:
        srv_manifest = body["manifest"]
        if not isinstance(srv_manifest, list) or len(srv_manifest) != len(manifest_entries):
            raise ValidationRefusalError("Pull reply manifest does not match returned artifacts.")
        actual_by_path = {item["path"]: item for item in manifest_entries}
        seen_srv: set[str] = set()
        for item in srv_manifest:
            if not isinstance(item, dict):
                raise ValidationRefusalError("Pull reply manifest entry must be a JSON object.")
            rel = validate_relative_artifact_path(item.get("path", ""))
            if rel not in actual_by_path or rel in seen_srv:
                raise ValidationRefusalError("Pull reply manifest contains unexpected or duplicate path.")
            seen_srv.add(rel)
            expected = actual_by_path[rel]
            srv_sha = assert_valid_hex64(item.get("sha256"), f"manifest sha256 for {rel}")
            if (
                not _is_strict_int(item.get("bytes"))
                or item["bytes"] != expected["bytes"]
                or srv_sha is None
                or not hmac.compare_digest(srv_sha, expected["sha256"])
            ):
                raise ValidationRefusalError(f"Pull reply manifest mismatch for: {rel}")

    computed_manifest_sha = compute_manifest_sha256(manifest_entries)
    if "manifest_sha256" in body:
        srv_manifest_sha = assert_valid_hex64(body["manifest_sha256"], "reply manifest_sha256")
        if srv_manifest_sha is None or not hmac.compare_digest(computed_manifest_sha, srv_manifest_sha):
            raise ValidationRefusalError("Pull reply manifest_sha256 mismatch.")
    if expected_manifest_sha256 is not None and not hmac.compare_digest(computed_manifest_sha, expected_manifest_sha256):
        raise ValidationRefusalError("Pulled artifacts do not match --expected-manifest-sha256.")

    # Stage all files first; commit via os.replace only after every file passes on-disk verification.
    staged: list[StagedArtifact] = []
    try:
        for rel, kind, data, digest in decoded_entries:
            dest_path = _ensure_parent_dirs_no_symlink(root_path, real_root, rel)
            tmp_path = _write_staged_file(dest_path, data, digest)
            staged.append(
                StagedArtifact(
                    rel_path=rel,
                    dest_path=dest_path,
                    tmp_path=tmp_path,
                    kind=kind,
                    size=len(data),
                    sha256=digest,
                )
            )

        # Re-check destinations immediately before committing.
        for item in staged:
            _check_existing_path_confined(root_path, real_root, item.rel_path, require_file=False)

        while staged:
            item = staged.pop(0)
            os.replace(item.tmp_path, item.dest_path)
    finally:
        for leftover in staged:
            try:
                os.unlink(leftover.tmp_path)
            except OSError:
                pass

    return manifest_entries, computed_manifest_sha


def run_sync(
    *,
    client: RigmeshRm01Client | None,
    root: str,
    direction: str,
    paths: list[str],
    peer_id: str | None = None,
    expected_manifest_sha256: str | None = None,
    max_artifact_bytes: int = DEFAULT_MAX_ARTIFACT_BYTES,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Run ``bsm.storage.sync`` (``plan``, ``push``, or ``pull``) with strict confinement."""
    valid_direction = assert_valid_direction(direction)
    valid_peer = assert_valid_peer_id(peer_id)
    valid_expected = assert_valid_hex64(expected_manifest_sha256, "expected_manifest_sha256")
    valid_max_bytes = assert_valid_max_artifact_bytes(max_artifact_bytes)
    root_path, real_root = validate_root_dir(root)
    rel_paths = _dedupe_artifact_paths(paths)

    manifest, items = _build_local_manifest_and_items(
        root_path=root_path,
        real_root=real_root,
        rel_paths=rel_paths,
        direction=valid_direction,
        max_artifact_bytes=valid_max_bytes,
    )

    manifest_sha = compute_manifest_sha256(manifest) if valid_direction in {"plan", "push"} else valid_expected

    header: dict[str, Any] = {
        "schema": SYNC_SCHEMA,
        "scope": ARTIFACTS_SCOPE,
        "direction": valid_direction,
        "artifact_count": len(rel_paths),
    }
    if manifest_sha is not None:
        header["manifest_sha256"] = manifest_sha
    if valid_peer is not None:
        header["peer_id"] = valid_peer

    if valid_direction == "plan":
        envelope: dict[str, Any] = {
            "schema": SYNC_SCHEMA,
            "scope": ARTIFACTS_SCOPE,
            "direction": "plan",
            "manifest": manifest,
            "manifest_sha256": manifest_sha,
        }
    elif valid_direction == "push":
        envelope = {
            "schema": SYNC_SCHEMA,
            "scope": ARTIFACTS_SCOPE,
            "direction": "push",
            "manifest": manifest,
            "manifest_sha256": manifest_sha,
            "artifacts": items,
        }
    else:
        envelope = {
            "schema": SYNC_SCHEMA,
            "scope": ARTIFACTS_SCOPE,
            "direction": "pull",
            "paths": rel_paths,
        }
        if valid_expected is not None:
            envelope["expected_manifest_sha256"] = valid_expected

    payload = json.dumps(envelope, separators=(",", ":"), ensure_ascii=True).encode("utf-8")
    if len(payload) > MAX_INLINE_PAYLOAD_BYTES:
        raise ValidationRefusalError(
            f"Encoded sync payload exceeds RM01 inline limit ({len(payload)} > {MAX_INLINE_PAYLOAD_BYTES} bytes)."
        )

    if dry_run:
        return {
            "ok": True,
            "dry_run": True,
            "op": OP_STORAGE_SYNC,
            "request": header,
            "payload_bytes": len(payload),
            "manifest": manifest,
        }

    if client is None:
        raise MeshOfflineError("Rigmesh IPC client is not configured.")

    reply = client.request(OP_STORAGE_SYNC, header, payload)
    body = _parse_reply_payload_object(reply.payload)
    if reply.header.get("ok") is False or body.get("ok") is False:
        reason = sanitize_error_text(body.get("error") or body.get("reason") or reply.header.get("reason") or "sync_refused")
        raise ProtocolError(f"Storage sync refused: {reason}")

    if valid_direction == "push":
        if "manifest_sha256" in body and manifest_sha is not None:
            srv_sha = assert_valid_hex64(body["manifest_sha256"], "reply manifest_sha256")
            if srv_sha is None or not hmac.compare_digest(srv_sha, manifest_sha):
                raise ValidationRefusalError("Storage sync push manifest_sha256 mismatch.")
        if "sha256" in body and len(manifest) == 1 and manifest[0]["sha256"] is not None:
            srv_file_sha = assert_valid_hex64(body["sha256"], "reply sha256")
            if srv_file_sha is None or not hmac.compare_digest(srv_file_sha, manifest[0]["sha256"]):
                raise ValidationRefusalError("Storage sync push artifact sha256 mismatch.")
        return {
            "ok": True,
            "dry_run": False,
            "op": OP_STORAGE_SYNC,
            "scope": ARTIFACTS_SCOPE,
            "direction": "push",
            "state": _extract_safe_state(reply.header, body, "synced"),
            "manifest_sha256": manifest_sha,
            "manifest": manifest,
        }

    if valid_direction == "pull":
        committed_manifest, committed_sha = _commit_pulled_artifacts(
            root_path=root_path,
            real_root=real_root,
            requested_paths=rel_paths,
            body=body,
            max_artifact_bytes=valid_max_bytes,
            expected_manifest_sha256=valid_expected,
        )
        return {
            "ok": True,
            "dry_run": False,
            "op": OP_STORAGE_SYNC,
            "scope": ARTIFACTS_SCOPE,
            "direction": "pull",
            "state": _extract_safe_state(reply.header, body, "synced"),
            "manifest_sha256": committed_sha,
            "manifest": committed_manifest,
        }

    return {
        "ok": True,
        "dry_run": False,
        "op": OP_STORAGE_SYNC,
        "scope": ARTIFACTS_SCOPE,
        "direction": "plan",
        "state": _extract_safe_state(reply.header, body, "planned"),
        "manifest_sha256": manifest_sha,
        "manifest": manifest,
        "plan": sanitize_value({k: v for k, v in body.items() if k != "artifacts"}),
    }


def run_status(
    *,
    client: RigmeshRm01Client | None,
    peer_id: str | None = None,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Query read-only sanitized node status via ``bsm.hello`` and ``bsm.metrics``."""
    valid_peer = assert_valid_peer_id(peer_id)
    extra: dict[str, Any] = {"peer_id": valid_peer} if valid_peer is not None else {}

    if dry_run:
        return {
            "ok": True,
            "dry_run": True,
            "schema": STATUS_SCHEMA,
            "ops": [OP_HELLO, OP_METRICS],
            "request": extra,
        }

    if client is None:
        raise MeshOfflineError("Rigmesh IPC client is not configured.")

    hello_reply = client.request(OP_HELLO, extra)
    hello_body = _parse_reply_payload_object(hello_reply.payload)
    if hello_reply.header.get("ok") is False or hello_body.get("ok") is False:
        reason = sanitize_error_text(hello_body.get("error") or hello_reply.header.get("reason") or "hello_refused")
        raise ProtocolError(f"bsm.hello refused: {reason}")

    metrics_reply = client.request(OP_METRICS, extra)
    metrics_body = _parse_reply_payload_object(metrics_reply.payload)
    if metrics_reply.header.get("ok") is False or metrics_body.get("ok") is False:
        reason = sanitize_error_text(metrics_body.get("error") or metrics_reply.header.get("reason") or "metrics_refused")
        raise ProtocolError(f"bsm.metrics refused: {reason}")

    return {
        "ok": True,
        "dry_run": False,
        "schema": STATUS_SCHEMA,
        "hello": sanitize_value({**{k: v for k, v in hello_reply.header.items() if k != "token"}, **hello_body}),
        "metrics": sanitize_value({**{k: v for k, v in metrics_reply.header.items() if k != "token"}, **metrics_body}),
    }


def _compile_pcre_pattern(pattern: str) -> re.Pattern[str]:
    if not isinstance(pattern, str) or len(pattern) < 2 or not pattern.startswith("/"):
        raise ValidationRefusalError("Invalid regex pattern in job manifest.")
    end = pattern.rfind("/")
    if end <= 0:
        raise ValidationRefusalError("Invalid regex pattern delimiters in job manifest.")
    body = pattern[1:end]
    raw_flags = pattern[end + 1 :]
    py_flags = 0
    for ch in raw_flags:
        if ch == "D":
            # Python rejects trailing \n in build_workload_argv before matching.
            continue
        if ch == "i":
            py_flags |= re.IGNORECASE
        elif ch == "m":
            py_flags |= re.MULTILINE
        elif ch == "s":
            py_flags |= re.DOTALL
        elif ch == "u":
            py_flags |= re.UNICODE
        else:
            raise ValidationRefusalError(f"Unsupported regex flag '{ch}' in job manifest.")
    try:
        return re.compile(body, py_flags)
    except re.error as exc:
        raise ValidationRefusalError("Invalid regex body in job manifest.") from exc


def _validate_command_spec(entry: Any) -> dict[str, Any]:
    if not isinstance(entry, dict):
        raise ValidationRefusalError("Each workload entry must be a JSON object.")
    workload_id = entry.get("workload_id")
    if not isinstance(workload_id, str) or not WORKLOAD_ID_RE.fullmatch(workload_id):
        raise ValidationRefusalError("Invalid workload_id in job manifest.")
    argv = entry.get("argv")
    if not isinstance(argv, list) or not argv:
        raise ValidationRefusalError(f"CommandSpec '{workload_id}' argv must be a non-empty list.")
    for arg in argv:
        if not isinstance(arg, str) or arg == "" or "\x00" in arg:
            raise ValidationRefusalError(f"CommandSpec '{workload_id}' argv entries must be non-empty strings without NUL.")

    cwd = entry.get("cwd")
    if cwd is not None:
        if not isinstance(cwd, str) or cwd == "" or "\x00" in cwd:
            raise ValidationRefusalError(f"CommandSpec '{workload_id}' cwd must be null or a non-empty path without NUL.")

    max_timeout = entry.get("max_timeout_seconds", 300)
    if not _is_strict_int(max_timeout) or max_timeout < 1 or max_timeout > 86_400:
        raise ValidationRefusalError(f"CommandSpec '{workload_id}' max_timeout_seconds must be between 1 and 86400.")

    strict_params = entry.get("strict_params", True)
    if not isinstance(strict_params, bool):
        raise ValidationRefusalError(f"CommandSpec '{workload_id}' strict_params must be a boolean.")

    raw_params = entry.get("allowed_params", {})
    if not isinstance(raw_params, dict):
        raise ValidationRefusalError(f"CommandSpec '{workload_id}' allowed_params must be a JSON object.")
    allowed_params: dict[str, dict[str, Any]] = {}
    for key, rule in raw_params.items():
        if not isinstance(key, str) or not PARAM_KEY_RE.fullmatch(key):
            raise ValidationRefusalError(f"Invalid allowed_params key '{key}'.")
        if not isinstance(rule, dict):
            raise ValidationRefusalError(f"Rule for param '{key}' must be a JSON object.")
        flag = rule.get("flag")
        if not isinstance(flag, str) or not FLAG_RE.fullmatch(flag):
            raise ValidationRefusalError(f"Invalid flag for param '{key}'.")
        param_type = rule.get("type", "string")
        if not isinstance(param_type, str) or param_type not in ALLOWED_PARAM_TYPES:
            raise ValidationRefusalError(f"Unsupported type for param '{key}'.")
        if "pattern" in rule:
            _compile_pcre_pattern(rule["pattern"])
        if "enum" in rule and (not isinstance(rule["enum"], list) or not all(isinstance(v, str) for v in rule["enum"])):
            raise ValidationRefusalError(f"enum for param '{key}' must be a list of strings.")
        allowed_params[key] = dict(rule)

    env_overrides = entry.get("env_overrides", {})
    if not isinstance(env_overrides, dict):
        raise ValidationRefusalError(f"CommandSpec '{workload_id}' env_overrides must be a JSON object.")
    for k, v in env_overrides.items():
        if not isinstance(k, str) or k == "" or "\x00" in k or "=" in k or not isinstance(v, str) or "\x00" in v:
            raise ValidationRefusalError(f"Invalid env_overrides entry for workload '{workload_id}'.")

    manifest_key = entry.get("artifact_manifest_key")
    if manifest_key is not None and (not isinstance(manifest_key, str) or manifest_key == ""):
        raise ValidationRefusalError(f"Invalid artifact_manifest_key for workload '{workload_id}'.")

    return {
        "workload_id": workload_id,
        "argv": list(argv),
        "cwd": cwd,
        "allowed_params": allowed_params,
        "strict_params": strict_params,
        "max_timeout_seconds": max_timeout,
        "env_overrides": dict(env_overrides),
        "artifact_manifest_key": manifest_key,
    }


def load_jobs_manifest(manifest_path: str) -> dict[str, dict[str, Any]]:
    """Load and validate a ``rigmesh.jobs.manifest.v1`` file, refusing symlinks."""
    if not isinstance(manifest_path, str) or not manifest_path or "\x00" in manifest_path:
        raise ValidationRefusalError("Job manifest path must not be empty or contain NUL bytes.")
    trimmed = _strip_trailing_separators(manifest_path)
    if not trimmed:
        raise ValidationRefusalError("Job manifest path must not be a filesystem root.")
    cur = trimmed
    while cur:
        if os.path.islink(cur):
            raise ValidationRefusalError("Refusing symlinked job manifest path component.")
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        cur = parent
    raw = _read_regular_file_bounded(trimmed, MAX_MANIFEST_BYTES, "job manifest")
    if not raw:
        raise ValidationRefusalError("Job manifest file must not be empty.")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ValidationRefusalError("Job manifest must be valid UTF-8.") from exc
    data = _json_loads_no_duplicates(text, "job manifest")
    if not isinstance(data, dict):
        raise ValidationRefusalError("Job manifest root must be a JSON object.")
    if data.get("schema") != JOBS_MANIFEST_SCHEMA:
        raise ValidationRefusalError(f"Unsupported job manifest schema; expected {JOBS_MANIFEST_SCHEMA}.")
    workloads = data.get("workloads")
    if not isinstance(workloads, list):
        raise ValidationRefusalError("Job manifest must contain a workloads array.")

    specs: dict[str, dict[str, Any]] = {}
    for entry in workloads:
        spec = _validate_command_spec(entry)
        wid = spec["workload_id"]
        if wid in specs:
            raise ValidationRefusalError(f"Duplicate workload_id in manifest: '{wid}'.")
        specs[wid] = spec
    return specs


def build_workload_argv(spec: dict[str, Any], params: dict[str, Any]) -> list[str]:
    """Validate parameters and build an allowlisted argv list matching CommandSpec::buildArgv()."""
    if not isinstance(params, dict):
        raise ValidationRefusalError("Job parameters must be a JSON object.")
    workload_id = spec["workload_id"]
    allowed = spec["allowed_params"]
    if spec["strict_params"]:
        for key in params:
            if not isinstance(key, str) or key not in allowed:
                raise ValidationRefusalError(f"Disallowed parameter '{key}' for workload '{workload_id}'.")

    result = list(spec["argv"])
    for key, rule in allowed.items():
        if key not in params or params[key] is None:
            if rule.get("required") is True:
                raise ValidationRefusalError(f"Missing required parameter '{key}' for workload '{workload_id}'.")
            continue
        value = params[key]
        param_type = rule.get("type", "string")
        flag = rule["flag"]
        if param_type == "bool":
            if not isinstance(value, bool):
                raise ValidationRefusalError(f"Parameter '{key}' must be a boolean.")
            if value:
                result.append(flag)
            continue
        if param_type == "int":
            if not _is_strict_int(value):
                raise ValidationRefusalError(f"Parameter '{key}' must be an integer.")
            string_val = str(value)
        else:
            if not isinstance(value, str):
                raise ValidationRefusalError(f"Parameter '{key}' must be a string.")
            string_val = value

        if "\x00" in string_val or "\r" in string_val or "\n" in string_val:
            raise ValidationRefusalError(f"Parameter '{key}' contains forbidden control characters.")
        if ".." in string_val:
            raise ValidationRefusalError(f"Parameter '{key}' must not contain path traversal ('..').")
        if param_type != "int" and string_val.startswith("-"):
            raise ValidationRefusalError(f"Parameter '{key}' must not start with '-'.")
        if "enum" in rule and string_val not in rule["enum"]:
            raise ValidationRefusalError(f"Parameter '{key}' value is not in the allowlisted enum.")
        if "pattern" in rule:
            compiled = _compile_pcre_pattern(rule["pattern"])
            if compiled.search(string_val) is None:
                raise ValidationRefusalError(f"Parameter '{key}' failed allowlist pattern validation.")
        result.extend([flag, string_val])

    return result


def _read_file_tail(path: str, max_bytes: int = 4000) -> str:
    try:
        with open(path, "rb") as fh:
            fh.seek(0, os.SEEK_END)
            size = fh.tell()
            start = max(0, size - max_bytes)
            fh.seek(start)
            return fh.read(max_bytes).decode("utf-8", errors="replace")
    except OSError:
        return ""


def _kill_process_tree(proc: subprocess.Popen[bytes]) -> None:
    if proc.poll() is not None:
        return
    if os.name == "nt":
        subprocess.run(
            ["taskkill", "/T", "/F", "/PID", str(proc.pid)],
            shell=False,
            capture_output=True,
            check=False,
        )
    else:
        import signal

        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
        except OSError:
            proc.terminate()
        try:
            proc.wait(timeout=2.0)
            return
        except subprocess.TimeoutExpired:
            pass
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except OSError:
            proc.kill()
    try:
        proc.wait(timeout=5.0)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=2.0)


def _run_local_argv(argv: list[str], spec: dict[str, Any], timeout_seconds: int) -> dict[str, Any]:
    env = None
    if spec["env_overrides"]:
        env = dict(os.environ)
        env.update(spec["env_overrides"])
    with tempfile.TemporaryDirectory(prefix="ps13-rigmesh-job-") as tmp_dir:
        out_path = os.path.join(tmp_dir, "stdout.log")
        err_path = os.path.join(tmp_dir, "stderr.log")
        try:
            with open(out_path, "wb") as out_fh, open(err_path, "wb") as err_fh:
                proc = subprocess.Popen(
                    argv,
                    cwd=spec["cwd"],
                    env=env,
                    shell=False,
                    stdin=subprocess.DEVNULL,
                    stdout=out_fh,
                    stderr=err_fh,
                    start_new_session=(os.name != "nt"),
                )
                timed_out = False
                try:
                    exit_code = proc.wait(timeout=timeout_seconds)
                except subprocess.TimeoutExpired:
                    timed_out = True
                    _kill_process_tree(proc)
                    exit_code = -1
        except OSError as exc:
            return {
                "exit_code": -1,
                "timed_out": False,
                "stdout": "",
                "stderr": sanitize_error_text(f"local execution failed: {exc}"),
            }
        return {
            "exit_code": exit_code,
            "timed_out": timed_out,
            "stdout": _read_file_tail(out_path, 4000),
            "stderr": _read_file_tail(err_path, 4000),
        }


def _extract_job_object(reply: IpcFrame) -> dict[str, Any]:
    body = _parse_reply_payload_object(reply.payload)
    merged = {**reply.header, **body}
    job = merged.get("job")
    if isinstance(job, dict):
        return job
    return merged


def run_job_dispatch(
    *,
    client: RigmeshRm01Client | None,
    manifest_path: str,
    workload_id: str,
    params: dict[str, Any] | None = None,
    target_peer: str | None = None,
    timeout_seconds: int | None = None,
    dry_run: bool = False,
    local_fallback: bool = False,
    local_runner: Callable[[list[str], dict[str, Any], int], dict[str, Any]] | None = None,
    poll_interval: float = 0.1,
    max_wait: float | None = None,
) -> dict[str, Any]:
    """Validate against ``rigmesh.jobs.manifest.v1`` and dispatch via RM01 ``job.*`` ops."""
    specs = load_jobs_manifest(manifest_path)
    if workload_id not in specs:
        raise ValidationRefusalError(f"Workload '{workload_id}' is not allowlisted in job manifest.")
    spec = specs[workload_id]
    valid_params = {} if params is None else params
    argv = build_workload_argv(spec, valid_params)
    valid_peer = assert_valid_peer_id(target_peer)

    effective_timeout = spec["max_timeout_seconds"] if timeout_seconds is None else timeout_seconds
    if not _is_strict_int(effective_timeout) or effective_timeout < 1 or effective_timeout > spec["max_timeout_seconds"]:
        raise ValidationRefusalError(
            f"timeout_seconds must be an integer between 1 and {spec['max_timeout_seconds']}."
        )
    if isinstance(poll_interval, bool) or not isinstance(poll_interval, (int, float)) or not math.isfinite(float(poll_interval)) or float(poll_interval) < 0.0:
        raise ValidationRefusalError("poll_interval must be a finite non-negative number.")
    valid_poll_interval = float(poll_interval)

    if dry_run:
        return {
            "ok": True,
            "dry_run": True,
            "schema": JOBS_MANIFEST_SCHEMA,
            "workload_id": workload_id,
            "argv": argv,
            "target_peer": valid_peer,
            "timeout_seconds": effective_timeout,
            "local_fallback": local_fallback,
        }

    fallback_reason: str | None = None
    if client is not None:
        submit_hdr: dict[str, Any] = {
            "workload_id": workload_id,
            "params": valid_params,
            "timeout_seconds": effective_timeout,
        }
        if valid_peer is not None:
            submit_hdr["target_peer"] = valid_peer
        submitted: dict[str, Any] | None = None
        try:
            submit_reply = client.request(OP_JOB_SUBMIT, submit_hdr)
            if submit_reply.header.get("ok") is False or isinstance(submit_reply.header.get("error"), str):
                reason = sanitize_error_text(submit_reply.header.get("error") or "job_submit_refused")
                raise ProtocolError(f"job.submit refused: {reason}")
            submitted = _extract_job_object(submit_reply)
        except MeshOfflineError as exc:
            if not local_fallback:
                raise
            fallback_reason = sanitize_error_text(exc)

        if submitted is not None:
            job_id = submitted.get("job_id")
            if not isinstance(job_id, str) or not job_id:
                raise ProtocolError("job.submit reply did not include job.job_id.")

            wait_budget = float(effective_timeout) if max_wait is None else float(max_wait)
            deadline = time.monotonic() + max(0.05, wait_budget)
            job = submitted
            while str(job.get("state", "")) not in TERMINAL_JOB_STATES:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise ProtocolError(f"Timed out waiting for remote job '{job_id}'.")
                if valid_poll_interval > 0:
                    time.sleep(min(valid_poll_interval, remaining))
                if time.monotonic() >= deadline:
                    raise ProtocolError(f"Timed out waiting for remote job '{job_id}'.")
                try:
                    status_reply = client.request(OP_JOB_STATUS, {"job_id": job_id, "limit": 1})
                except MeshOfflineError as exc:
                    raise ProtocolError(
                        f"Lost connection polling accepted remote job '{job_id}': {sanitize_error_text(exc)}"
                    ) from exc
                if status_reply.header.get("ok") is False or isinstance(status_reply.header.get("error"), str):
                    reason = sanitize_error_text(status_reply.header.get("error") or "job_status_refused")
                    raise ProtocolError(f"job.status refused for remote job '{job_id}': {reason}")
                job = _extract_job_object(status_reply)

            logs: list[Any] = []
            artifacts: list[Any] = []
            try:
                logs_reply = client.request(OP_JOB_LOGS, {"job_id": job_id, "limit": 50, "offset": 0})
                logs_body = {**logs_reply.header, **_parse_reply_payload_object(logs_reply.payload)}
                if isinstance(logs_body.get("lines"), list):
                    logs = sanitize_value(logs_body["lines"])
            except RigmeshSyncError:
                logs = []
            try:
                arts_reply = client.request(OP_JOB_ARTIFACTS, {"job_id": job_id})
                arts_body = {**arts_reply.header, **_parse_reply_payload_object(arts_reply.payload)}
                if isinstance(arts_body.get("artifacts"), list):
                    artifacts = sanitize_value(arts_body["artifacts"])
            except RigmeshSyncError:
                artifacts = []

            state = str(job.get("state", "failed"))
            return {
                "ok": state == "succeeded",
                "dry_run": False,
                "schema": JOBS_MANIFEST_SCHEMA,
                "mode": "remote",
                "workload_id": workload_id,
                "job_id": job_id,
                "target_peer": valid_peer,
                "state": state,
                "exit_code": job.get("exit_code") if _is_strict_int(job.get("exit_code")) else None,
                "job": sanitize_value(job),
                "logs": logs,
                "artifacts": artifacts,
                "fallback_reason": None,
            }
    elif not local_fallback:
        raise MeshOfflineError("Rigmesh IPC client is not configured.")

    runner = _run_local_argv if local_runner is None else local_runner
    local_res = runner(argv, spec, effective_timeout)
    exit_code = local_res.get("exit_code", -1)
    timed_out = bool(local_res.get("timed_out", False))
    state = "timed_out" if timed_out else ("succeeded" if exit_code == 0 else "failed")
    return {
        "ok": state == "succeeded",
        "dry_run": False,
        "schema": JOBS_MANIFEST_SCHEMA,
        "mode": "local-fallback" if fallback_reason is not None else "local",
        "workload_id": workload_id,
        "job_id": None,
        "target_peer": valid_peer,
        "state": state,
        "exit_code": exit_code,
        "stdout": sanitize_error_text(local_res.get("stdout", ""), max_len=1000) if local_res.get("stdout") else "",
        "stderr": sanitize_error_text(local_res.get("stderr", ""), max_len=1000) if local_res.get("stderr") else "",
        "fallback_reason": fallback_reason,
    }


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Opt-in loopback RM01 client for Rigmesh build delegation and atomic artifact sync."
    )
    parser.add_argument(
        "--state-dir",
        default=os.environ.get("RIGMESH_STATE_DIR", ""),
        help="Path to the local Rigmesh state directory containing ipc.json and ipc-token (or set RIGMESH_STATE_DIR).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT_SECONDS,
        help=f"Loopback IPC timeout in seconds (default: {DEFAULT_TIMEOUT_SECONDS}, max: {MAX_TIMEOUT_SECONDS}).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate inputs/artifacts and print the sanitized request plan without connecting or writing files.",
    )

    sub = parser.add_subparsers(dest="command", required=True)

    p_delegate = sub.add_parser("delegate", help="Delegate an allowlisted build target via bsm.build.delegate.")
    p_delegate.add_argument("--project", default="pocket-stronghold-13", help="Allowlisted project name.")
    p_delegate.add_argument("--target", required=True, help="Build target matching ^[A-Za-z0-9._-]{1,64}$.")
    p_delegate.add_argument("--peer-id", default=None, help="Optional target peer identifier.")
    p_delegate.add_argument("--commit", default=None, help="Optional commit SHA (7-40 hex chars).")

    p_sync = sub.add_parser("sync", help="Plan, push, or atomically pull build artifacts via bsm.storage.sync.")
    p_sync.add_argument("direction", choices=sorted(ALLOWED_DIRECTIONS), help="Sync direction: plan, push, or pull.")
    p_sync.add_argument("--root", default=".", help="Confined root directory for local artifacts.")
    p_sync.add_argument(
        "--path",
        dest="paths",
        action="append",
        required=True,
        help="Relative artifact path (.dmb, .rsc, .dmm, or .json). Repeatable.",
    )
    p_sync.add_argument("--peer-id", default=None, help="Optional peer identifier.")
    p_sync.add_argument(
        "--expected-manifest-sha256",
        default=None,
        help="Optional expected 64-hex manifest SHA-256 verified during pull.",
    )
    p_sync.add_argument(
        "--max-artifact-bytes",
        type=int,
        default=DEFAULT_MAX_ARTIFACT_BYTES,
        help=f"Per-artifact inline byte limit (default: {DEFAULT_MAX_ARTIFACT_BYTES}, max: {MAX_INLINE_PAYLOAD_BYTES}).",
    )

    p_status = sub.add_parser("status", help="Read sanitized node status via bsm.hello and bsm.metrics.")
    p_status.add_argument("--peer-id", default=None, help="Optional peer identifier.")

    p_jobs = sub.add_parser("jobs", help="Validate and dispatch an allowlisted rigmesh.jobs.manifest.v1 workload.")
    p_jobs.add_argument("--manifest", default=DEFAULT_JOBS_MANIFEST_PATH, help="Path to rigmesh.jobs.manifest.v1 JSON file.")
    p_jobs.add_argument("--workload", required=True, help="Allowlisted workload_id from the manifest.")
    p_jobs.add_argument("--params-json", default=None, help="Optional JSON object of allowlisted parameters.")
    p_jobs.add_argument("--target-peer", default=None, help="Optional target peer identifier.")
    p_jobs.add_argument("--timeout-seconds", type=int, default=None, help="Optional timeout override (bounded by manifest).")
    p_jobs.add_argument("--local-fallback", action="store_true", help="Run locally (no shell) only if Rigmesh node is offline.")
    p_jobs.add_argument("--poll-interval", type=float, default=0.1, help="Seconds between remote job.status polls.")

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)

    try:
        assert_valid_timeout(args.timeout)
        client: RigmeshRm01Client | None = None
        if not args.dry_run:
            try:
                client = RigmeshRm01Client.from_state_dir(args.state_dir, timeout=args.timeout)
            except MeshOfflineError:
                if args.command == "jobs" and args.local_fallback:
                    client = None
                else:
                    raise

        if args.command == "delegate":
            result = run_delegate(
                client=client,
                project=args.project,
                target=args.target,
                peer_id=args.peer_id,
                commit=args.commit,
                dry_run=args.dry_run,
            )
        elif args.command == "sync":
            result = run_sync(
                client=client,
                root=args.root,
                direction=args.direction,
                paths=args.paths,
                peer_id=args.peer_id,
                expected_manifest_sha256=args.expected_manifest_sha256,
                max_artifact_bytes=args.max_artifact_bytes,
                dry_run=args.dry_run,
            )
        elif args.command == "status":
            result = run_status(
                client=client,
                peer_id=args.peer_id,
                dry_run=args.dry_run,
            )
        elif args.command == "jobs":
            params = {}
            if args.params_json is not None:
                parsed_params = _json_loads_no_duplicates(args.params_json, "--params-json")
                if not isinstance(parsed_params, dict):
                    raise ValidationRefusalError("--params-json must decode to a JSON object.")
                params = parsed_params
            result = run_job_dispatch(
                client=client,
                manifest_path=args.manifest,
                workload_id=args.workload,
                params=params,
                target_peer=args.target_peer,
                timeout_seconds=args.timeout_seconds,
                dry_run=args.dry_run,
                local_fallback=args.local_fallback,
                poll_interval=max(0.01, float(args.poll_interval)),
            )
        else:
            raise ValidationRefusalError("Unknown command.")
    except RigmeshSyncError as exc:
        error_obj = {
            "ok": False,
            "error": sanitize_error_text(exc),
            "exit_code": exc.exit_code,
        }
        sys.stderr.write(json.dumps(error_obj, sort_keys=True) + "\n")
        return exc.exit_code

    sys.stdout.write(json.dumps(result, sort_keys=True) + "\n")
    if args.command == "jobs" and not args.dry_run and not result.get("ok", False):
        return EXIT_PROTOCOL
    return EXIT_OK


if __name__ == "__main__":
    raise SystemExit(main())
