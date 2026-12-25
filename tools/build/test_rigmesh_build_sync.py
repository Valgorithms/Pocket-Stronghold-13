#!/usr/bin/env python3
"""Offline unit tests for tools/build/rigmesh_build_sync.py using a loopback mock RM01 server."""
from __future__ import annotations

import base64
import contextlib
import hashlib
import io
import json
import os
import socket
import struct
import sys
import tempfile
import threading
import unittest
from typing import Any, Callable

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import rigmesh_build_sync as rbs  # noqa: E402

TEST_TOKEN = "a" * 64


def _recv_exact(conn: socket.socket, count: int) -> bytes:
    buf = bytearray()
    while len(buf) < count:
        chunk = conn.recv(count - len(buf))
        if not chunk:
            raise EOFError("client closed connection early")
        buf.extend(chunk)
    return bytes(buf)


class MockRm01Server:
    """Minimal loopback 127.0.0.1 RM01 server for offline tests."""

    def __init__(self, handler: Callable[[dict[str, Any], bytes], bytes | tuple[dict[str, Any], bytes]]) -> None:
        self._handler = handler
        self.received: list[tuple[dict[str, Any], bytes]] = []
        self._sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self._sock.bind(("127.0.0.1", 0))
        self.port: int = self._sock.getsockname()[1]
        self._sock.listen(8)
        self._sock.settimeout(0.2)
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def start(self) -> None:
        self._thread.start()

    def stop(self) -> None:
        self._stop.set()
        self._thread.join(timeout=2.0)
        self._sock.close()

    def __enter__(self) -> MockRm01Server:
        self.start()
        return self

    def __exit__(self, *_: Any) -> None:
        self.stop()

    def _serve(self) -> None:
        while not self._stop.is_set():
            try:
                conn, _ = self._sock.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with conn:
                conn.settimeout(2.0)
                try:
                    prefix = _recv_exact(conn, rbs.RM01_PREFIX_BYTES)
                    if prefix[:4] != rbs.RM01_MAGIC:
                        continue
                    header_len, payload_len = struct.unpack(">II", prefix[4:12])
                    raw_header = _recv_exact(conn, header_len)
                    payload = _recv_exact(conn, payload_len) if payload_len else b""
                    header = json.loads(raw_header.decode("utf-8"))
                    self.received.append((header, payload))
                    result = self._handler(header, payload)
                    if isinstance(result, bytes):
                        conn.sendall(result)
                    else:
                        reply_header, reply_payload = result
                        conn.sendall(rbs.encode_frame(reply_header, reply_payload))
                except (EOFError, OSError, json.JSONDecodeError, ValueError):
                    continue


def _write_ipc_state(
    state_dir: str,
    port: int,
    *,
    token: str = TEST_TOKEN,
    host: str = "127.0.0.1",
    schema: str = rbs.IPC_SCHEMA,
    token_file: str = "ipc-token",
    pid: Any = 1234,
) -> None:
    os.makedirs(state_dir, exist_ok=True)
    info = {
        "schema": schema,
        "host": host,
        "port": port,
        "pid": pid,
        "php_version": "8.6.0",
        "started_unix": 1_700_000_000,
        "token_file": token_file,
    }
    with open(os.path.join(state_dir, "ipc.json"), "w", encoding="utf-8") as fh:
        json.dump(info, fh)
    if token_file == os.path.basename(token_file) and token_file not in {"", ".", ".."}:
        with open(os.path.join(state_dir, token_file), "w", encoding="utf-8") as fh:
            fh.write(token + "\n")


def _unused_loopback_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return int(s.getsockname()[1])


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    stdout = io.StringIO()
    stderr = io.StringIO()
    with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
        code = rbs.main(argv)
    return code, stdout.getvalue(), stderr.getvalue()


def _artifact_payload_entry(rel_path: str, data: bytes) -> dict[str, Any]:
    return {
        "path": rel_path,
        "kind": rbs.classify_artifact_kind(rel_path),
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "content_base64": base64.b64encode(data).decode("ascii"),
    }


class TestRigmeshBuildSync(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="ps13-rigmesh-test-")
        self.base = self._tmp.name
        self.state_dir = os.path.join(self.base, "state")
        self.root_dir = os.path.join(self.base, "workspace")
        os.makedirs(self.root_dir, exist_ok=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _write_file(self, rel_path: str, content: bytes) -> str:
        full = os.path.join(self.root_dir, *rel_path.split("/"))
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb") as fh:
            fh.write(content)
        return full

    def _list_tmp_files(self, target_dir: str | None = None) -> list[str]:
        found: list[str] = []
        scan_root = self.root_dir if target_dir is None else target_dir
        for dirpath, _, filenames in os.walk(scan_root):
            for name in filenames:
                if name.endswith(".rigmesh.tmp"):
                    found.append(os.path.join(dirpath, name))
        return found

    def test_delegate_success_and_validation(self) -> None:
        def handler(header: dict[str, Any], payload: bytes) -> tuple[dict[str, Any], bytes]:
            self.assertEqual(header["op"], "bsm.build.delegate")
            self.assertEqual(header["token"], TEST_TOKEN)
            self.assertEqual(header["schema"], "bsm.build.delegate.v1")
            self.assertEqual(header["project"], "pocket-stronghold-13")
            self.assertEqual(header["artifacts_scope"], "builds")
            self.assertEqual(payload, b"")
            return ({"ok": True, "state": "queued"}, json.dumps({"ok": True, "job_id": "job-1", "token": TEST_TOKEN}).encode("utf-8"))

        with MockRm01Server(handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, out, err = _run_cli([
                "--state-dir", self.state_dir,
                "delegate",
                "--target", "storeys_v1.2-rc",
                "--peer-id", "builder-01:main",
                "--commit", "13cce5b",
            ])
            self.assertEqual(code, rbs.EXIT_OK, err)
            self.assertNotIn(TEST_TOKEN, out)
            parsed = json.loads(out)
            self.assertEqual(parsed["state"], "queued")
            self.assertEqual(parsed["reply"]["job_id"], "job-1")
            self.assertNotIn("token", parsed["reply"])

        bad_cases = [
            ["delegate", "--project", "other-game", "--target", "dm"],
            ["delegate", "--target=-DCIBUILDING"],
            ["delegate", "--target", "dm;id"],
            ["delegate", "--target", "../dm"],
            ["delegate", "--target", "a" * 65],
            ["delegate", "--target", "."],
            ["delegate", "--target", ".."],
            ["delegate", "--target", "dm", "--peer-id=-bad"],
            ["delegate", "--target", "dm", "--commit", "not-hex"],
        ]
        for argv in bad_cases:
            code, _, err = _run_cli(["--dry-run", *argv])
            self.assertEqual(code, rbs.EXIT_REFUSED, f"expected refusal for {argv}: {err}")

    def test_sync_plan_push_pull_roundtrip(self) -> None:
        dmb_bytes = b"\x01\x02DMB-BINARY\xff"
        rsc_bytes = b"\x03\x04RSC-ASSETS\x00\xfe"
        storey_bytes = b"//TGM map\n(1,1,1) = {\"a\"}\n"
        cfg_bytes = json.dumps({"map_name": "Fortress Storeys", "traits": [{"Surface": True}]}).encode("utf-8")

        self._write_file("tgstation.dmb", dmb_bytes)
        self._write_file("tgstation.rsc", rsc_bytes)
        self._write_file("_maps/map_files/Fortress/Fortress.storeys.dmm", storey_bytes)
        self._write_file("_maps/df_storeys.json", cfg_bytes)

        rel_paths = [
            "tgstation.dmb",
            "tgstation.rsc",
            "_maps/map_files/Fortress/Fortress.storeys.dmm",
            "_maps/df_storeys.json",
        ]
        stored: dict[str, dict[str, Any]] = {}

        def handler(header: dict[str, Any], payload: bytes) -> tuple[dict[str, Any], bytes]:
            self.assertEqual(header["op"], "bsm.storage.sync")
            self.assertEqual(header["token"], TEST_TOKEN)
            self.assertEqual(header["scope"], "builds")
            body = json.loads(payload.decode("utf-8"))
            direction = body["direction"]
            if direction == "plan":
                return ({"ok": True, "state": "planned"}, json.dumps({"ok": True, "needs_push": 3}).encode("utf-8"))
            if direction == "push":
                for art in body["artifacts"]:
                    stored[art["path"]] = art
                return (
                    {"ok": True, "state": "synced"},
                    json.dumps({"ok": True, "manifest_sha256": body["manifest_sha256"]}).encode("utf-8"),
                )
            if direction == "pull":
                arts = [stored[p] for p in body["paths"]]
                manifest = [
                    {"path": a["path"], "kind": a["kind"], "bytes": a["bytes"], "sha256": a["sha256"]}
                    for a in arts
                ]
                msha = rbs.compute_manifest_sha256(manifest)
                return (
                    {"ok": True, "state": "synced"},
                    json.dumps({"ok": True, "manifest": manifest, "manifest_sha256": msha, "artifacts": arts}).encode("utf-8"),
                )
            raise AssertionError(f"unexpected direction {direction}")

        with MockRm01Server(handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)

            # Plan includes an absent file cleanly.
            code, out, err = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "plan",
                "--root", self.root_dir,
                "--path", "tgstation.dmb",
                "--path", "missing.rsc",
            ])
            self.assertEqual(code, rbs.EXIT_OK, err)
            plan_res = json.loads(out)
            self.assertTrue(plan_res["manifest"][0]["present"])
            self.assertFalse(plan_res["manifest"][1]["present"])

            # Push all 4 artifacts.
            push_args = ["--state-dir", self.state_dir, "sync", "push", "--root", self.root_dir]
            for p in rel_paths:
                push_args.extend(["--path", p])
            code, out, err = _run_cli(push_args)
            self.assertEqual(code, rbs.EXIT_OK, err)
            push_res = json.loads(out)
            manifest_sha = push_res["manifest_sha256"]
            self.assertEqual(len(stored), 4)

            # Pull into a separate fresh directory and verify atomic commit.
            pull_root = os.path.join(self.base, "pull-target")
            os.makedirs(pull_root, exist_ok=True)
            pull_args = [
                "--state-dir", self.state_dir,
                "sync", "pull",
                "--root", pull_root,
                "--expected-manifest-sha256", manifest_sha,
            ]
            for p in rel_paths:
                pull_args.extend(["--path", p])
            code, out, err = _run_cli(pull_args)
            self.assertEqual(code, rbs.EXIT_OK, err)
            pull_res = json.loads(out)
            self.assertEqual(pull_res["manifest_sha256"], manifest_sha)

            for rel, expected in [
                ("tgstation.dmb", dmb_bytes),
                ("tgstation.rsc", rsc_bytes),
                ("_maps/map_files/Fortress/Fortress.storeys.dmm", storey_bytes),
                ("_maps/df_storeys.json", cfg_bytes),
            ]:
                with open(os.path.join(pull_root, *rel.split("/")), "rb") as fh:
                    self.assertEqual(fh.read(), expected)
            self.assertEqual(self._list_tmp_files(pull_root), [])

    def test_pull_atomic_refusal_on_bad_digest_and_unexpected_path(self) -> None:
        original_dmb = b"ORIGINAL-DMB"
        self._write_file("tgstation.dmb", original_dmb)

        def bad_digest_handler(_header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            good = _artifact_payload_entry("tgstation.dmb", b"UPDATED-DMB")
            bad = _artifact_payload_entry("tgstation.rsc", b"NEW-RSC")
            bad["sha256"] = "0" * 64
            return ({"ok": True}, json.dumps({"ok": True, "artifacts": [good, bad]}).encode("utf-8"))

        with MockRm01Server(bad_digest_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, err = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "pull",
                "--root", self.root_dir,
                "--path", "tgstation.dmb",
                "--path", "tgstation.rsc",
            ])
            self.assertEqual(code, rbs.EXIT_REFUSED, err)
            with open(os.path.join(self.root_dir, "tgstation.dmb"), "rb") as fh:
                self.assertEqual(fh.read(), original_dmb)
            self.assertFalse(os.path.exists(os.path.join(self.root_dir, "tgstation.rsc")))
            self.assertEqual(self._list_tmp_files(), [])

        def unrequested_handler(_header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            good = _artifact_payload_entry("tgstation.dmb", b"UPDATED-DMB")
            extra = _artifact_payload_entry("evil.rsc", b"EXTRA")
            return ({"ok": True}, json.dumps({"ok": True, "artifacts": [good, extra]}).encode("utf-8"))

        with MockRm01Server(unrequested_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, _ = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "pull",
                "--root", self.root_dir,
                "--path", "tgstation.dmb",
            ])
            self.assertEqual(code, rbs.EXIT_REFUSED)
            with open(os.path.join(self.root_dir, "tgstation.dmb"), "rb") as fh:
                self.assertEqual(fh.read(), original_dmb)

        def missing_handler(_header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            return ({"ok": True}, json.dumps({"ok": True, "artifacts": []}).encode("utf-8"))

        with MockRm01Server(missing_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, _ = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "pull",
                "--root", self.root_dir,
                "--path", "tgstation.dmb",
            ])
            self.assertEqual(code, rbs.EXIT_PROTOCOL)

    def test_push_digest_mismatch_refused(self) -> None:
        self._write_file("tgstation.dmb", b"DMB-DATA")

        def handler(_header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            return ({"ok": True}, json.dumps({"ok": True, "manifest_sha256": "f" * 64}).encode("utf-8"))

        with MockRm01Server(handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, _ = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "push",
                "--root", self.root_dir,
                "--path", "tgstation.dmb",
            ])
            self.assertEqual(code, rbs.EXIT_REFUSED)

    def test_traversal_symlink_and_content_refusals(self) -> None:
        outside_file = os.path.join(self.base, "outside.dmb")
        with open(outside_file, "wb") as fh:
            fh.write(b"SECRET")

        os.symlink(outside_file, os.path.join(self.root_dir, "link.dmb"))
        outside_dir = os.path.join(self.base, "outside_dir")
        os.makedirs(outside_dir, exist_ok=True)
        with open(os.path.join(outside_dir, "inner.dmb"), "wb") as fh:
            fh.write(b"SECRET")
        os.symlink(outside_dir, os.path.join(self.root_dir, "linkdir"))

        self._write_file("bad.dmm", b"abc\x00def")
        self._write_file("bad_utf8.dmm", b"\xff\xfe")
        self._write_file("bad.json", b"{not json")
        self._write_file("dup.json", b'{"a":1,"a":2}')
        self._write_file("empty.dmb", b"")

        for bad_path in [
            "../outside.dmb",
            "/etc/passwd.json",
            "sub\\file.dmb",
            "C:foo.dmb",
            "a//b.dmb",
            "a/./b.dmb",
            "script.sh",
            "code.dm",
            "link.dmb",
            "linkdir/inner.dmb",
            "bad.dmm",
            "bad_utf8.dmm",
            "bad.json",
            "dup.json",
            "empty.dmb",
        ]:
            code, _, _ = _run_cli([
                "--dry-run",
                "sync", "push",
                "--root", self.root_dir,
                "--path", bad_path,
            ])
            self.assertEqual(code, rbs.EXIT_REFUSED, f"expected refusal for {bad_path}")

        # Symlinked root dir refused.
        link_root = os.path.join(self.base, "root-link")
        os.symlink(self.root_dir, link_root)
        code, _, _ = _run_cli(["--dry-run", "sync", "plan", "--root", link_root, "--path", "tgstation.dmb"])
        self.assertEqual(code, rbs.EXIT_REFUSED)

        # Pull into symlink target refused without overwriting outside file.
        def handler(_header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            art = _artifact_payload_entry("link.dmb", b"OVERWRITE")
            return ({"ok": True}, json.dumps({"ok": True, "artifacts": [art]}).encode("utf-8"))

        with MockRm01Server(handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, _ = _run_cli([
                "--state-dir", self.state_dir,
                "sync", "pull",
                "--root", self.root_dir,
                "--path", "link.dmb",
            ])
            self.assertEqual(code, rbs.EXIT_REFUSED)
            with open(outside_file, "rb") as fh:
                self.assertEqual(fh.read(), b"SECRET")

    def test_ipc_discovery_refusals(self) -> None:
        port = _unused_loopback_port()

        # Non-loopback host values.
        for bad_host in ["0.0.0.0", "localhost", "::1", "192.0.2.10", "127.0.0.2"]:
            d = os.path.join(self.base, f"bad-host-{bad_host.replace(':', '_')}")
            _write_ipc_state(d, port, host=bad_host)
            with self.assertRaises(rbs.ValidationRefusalError):
                rbs.discover_ipc(d)

        # Bad schema, port, pid, token_file, token.
        cases: list[dict[str, Any]] = [
            {"schema": "rigmesh.ipc.v0"},
            {"port": 0},
            {"port": 70000},
            {"port": True},
            {"pid": 0},
            {"pid": True},
            {"token_file": "../ipc-token"},
            {"token_file": "sub/ipc-token"},
            {"token": "short"},
            {"token": "z" * 64},
            {"token": TEST_TOKEN + " "},
        ]
        for idx, kwargs in enumerate(cases):
            d = os.path.join(self.base, f"bad-meta-{idx}")
            case_kwargs = dict(kwargs)
            case_port = case_kwargs.pop("port", port)
            _write_ipc_state(d, case_port, **case_kwargs)
            with self.assertRaises(rbs.ValidationRefusalError, msg=f"case {kwargs}"):
                rbs.discover_ipc(d)

        # Duplicate JSON key in ipc.json.
        dup_dir = os.path.join(self.base, "dup-ipc")
        os.makedirs(dup_dir)
        with open(os.path.join(dup_dir, "ipc.json"), "w", encoding="utf-8") as fh:
            fh.write('{"schema":"rigmesh.ipc.v1","host":"127.0.0.1","host":"127.0.0.1","port":1,"pid":1,"token_file":"ipc-token"}')
        with open(os.path.join(dup_dir, "ipc-token"), "w", encoding="utf-8") as fh:
            fh.write(TEST_TOKEN)
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(dup_dir)

        # Oversized ipc.json and ipc-token.
        big_dir = os.path.join(self.base, "big-ipc")
        os.makedirs(big_dir)
        with open(os.path.join(big_dir, "ipc.json"), "wb") as fh:
            fh.write(b" " * (rbs.MAX_INFO_FILE_BYTES + 1))
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(big_dir)

        big_tok_dir = os.path.join(self.base, "big-tok")
        _write_ipc_state(big_tok_dir, port)
        with open(os.path.join(big_tok_dir, "ipc-token"), "wb") as fh:
            fh.write(b"a" * (rbs.MAX_TOKEN_FILE_BYTES + 1))
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(big_tok_dir)

        # Symlinked state dir, ipc.json, and ipc-token.
        real_dir = os.path.join(self.base, "real-ipc")
        _write_ipc_state(real_dir, port)
        sym_dir = os.path.join(self.base, "sym-ipc")
        os.symlink(real_dir, sym_dir)
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(sym_dir)

        sym_info_dir = os.path.join(self.base, "sym-info")
        os.makedirs(sym_info_dir)
        os.symlink(os.path.join(real_dir, "ipc.json"), os.path.join(sym_info_dir, "ipc.json"))
        with open(os.path.join(sym_info_dir, "ipc-token"), "w", encoding="utf-8") as fh:
            fh.write(TEST_TOKEN)
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(sym_info_dir)

        sym_tok_dir = os.path.join(self.base, "sym-tok")
        _write_ipc_state(sym_tok_dir, port)
        os.unlink(os.path.join(sym_tok_dir, "ipc-token"))
        os.symlink(os.path.join(real_dir, "ipc-token"), os.path.join(sym_tok_dir, "ipc-token"))
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.discover_ipc(sym_tok_dir)

    def test_status_sanitizes_sensitive_fields_and_prevents_header_override(self) -> None:
        def handler(header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            self.assertEqual(header["token"], TEST_TOKEN)
            if header["op"] == "bsm.hello":
                return (
                    {"ok": True, "token": TEST_TOKEN},
                    json.dumps({
                        "ok": True,
                        "node_role": "builder",
                        "api_key": "should-not-appear",
                        "note": f"leaked {TEST_TOKEN}",
                    }).encode("utf-8"),
                )
            if header["op"] == "bsm.metrics":
                return (
                    {"ok": True},
                    json.dumps({"ok": True, "queue_depth": 0, "secret_value": "hidden"}).encode("utf-8"),
                )
            raise AssertionError(f"unexpected op {header['op']}")

        with MockRm01Server(handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, out, err = _run_cli(["--state-dir", self.state_dir, "status"])
            self.assertEqual(code, rbs.EXIT_OK, err)
            self.assertNotIn(TEST_TOKEN, out)
            self.assertNotIn("should-not-appear", out)
            self.assertNotIn("hidden", out)
            parsed = json.loads(out)
            self.assertEqual(parsed["hello"]["node_role"], "builder")
            self.assertIn("[redacted-hex]", parsed["hello"]["note"])
            self.assertEqual(parsed["metrics"]["queue_depth"], 0)

            client = rbs.RigmeshRm01Client.from_state_dir(self.state_dir)
            client.request("bsm.metrics", {"op": "evil.op", "token": "b" * 64})
            self.assertEqual(srv.received[-1][0]["op"], "bsm.metrics")
            self.assertEqual(srv.received[-1][0]["token"], TEST_TOKEN)

    def test_protocol_errors_and_bad_magic(self) -> None:
        with MockRm01Server(lambda _h, _p: b"HTTP/1.1 200") as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, _ = _run_cli(["--state-dir", self.state_dir, "status"])
            self.assertEqual(code, rbs.EXIT_PROTOCOL)

        with MockRm01Server(lambda _h, _p: ({"error": f"denied {TEST_TOKEN}"}, b"")) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, err = _run_cli(["--state-dir", self.state_dir, "status"])
            self.assertEqual(code, rbs.EXIT_PROTOCOL)
            self.assertNotIn(TEST_TOKEN, err)
            self.assertIn("[redacted-hex]", err)

    def test_dry_run_and_offline_node(self) -> None:
        self._write_file("tgstation.dmb", b"DRYRUN-DMB")

        code, out, err = _run_cli(["--dry-run", "delegate", "--target", "dm"])
        self.assertEqual(code, rbs.EXIT_OK, err)
        self.assertTrue(json.loads(out)["dry_run"])

        code, out, err = _run_cli([
            "--dry-run", "sync", "push", "--root", self.root_dir, "--path", "tgstation.dmb",
        ])
        self.assertEqual(code, rbs.EXIT_OK, err)
        self.assertEqual(json.loads(out)["manifest"][0]["sha256"], hashlib.sha256(b"DRYRUN-DMB").hexdigest())

        code, out, err = _run_cli([
            "--dry-run", "sync", "pull", "--root", self.root_dir, "--path", "new_dir/Fortress.storeys.dmm",
        ])
        self.assertEqual(code, rbs.EXIT_OK, err)
        self.assertFalse(os.path.exists(os.path.join(self.root_dir, "new_dir")))

        code, out, err = _run_cli(["--dry-run", "status"])
        self.assertEqual(code, rbs.EXIT_OK, err)
        self.assertEqual(json.loads(out)["ops"], ["bsm.hello", "bsm.metrics"])

        # Missing state dir -> offline exit 2.
        code, _, err = _run_cli(["--state-dir", os.path.join(self.base, "missing"), "status"])
        self.assertEqual(code, rbs.EXIT_OFFLINE, err)

        # Empty state dir -> offline exit 2.
        empty_dir = os.path.join(self.base, "empty-state")
        os.makedirs(empty_dir)
        code, _, err = _run_cli(["--state-dir", empty_dir, "status"])
        self.assertEqual(code, rbs.EXIT_OFFLINE, err)

        # Closed port -> offline exit 2.
        closed_dir = os.path.join(self.base, "closed-state")
        _write_ipc_state(closed_dir, _unused_loopback_port())
        code, _, err = _run_cli(["--state-dir", closed_dir, "--timeout", "1.0", "status"])
        self.assertEqual(code, rbs.EXIT_OFFLINE, err)

        # Invalid ipc.json -> refusal exit 3 (not offline).
        bad_dir = os.path.join(self.base, "bad-state")
        _write_ipc_state(bad_dir, _unused_loopback_port(), host="198.51.100.5")
        code, _, _ = _run_cli(["--state-dir", bad_dir, "status"])
        self.assertEqual(code, rbs.EXIT_REFUSED)

    def test_strip_trailing_separators_and_drive_roots(self) -> None:
        from unittest import mock

        self.assertEqual(rbs._strip_trailing_separators("/"), "")
        self.assertEqual(rbs._strip_trailing_separators("///"), "")
        self.assertEqual(rbs._strip_trailing_separators("/tmp/state/"), "/tmp/state")
        self.assertEqual(rbs._strip_trailing_separators("C:\\"), "C:\\")
        self.assertEqual(rbs._strip_trailing_separators("C:///"), "C:/")
        self.assertEqual(rbs._strip_trailing_separators("c:/"), "c:/")
        self.assertEqual(rbs._strip_trailing_separators("C:\\builds\\"), "C:\\builds")

        for root_dir in ["/", "C:\\", "C:/"]:
            with self.assertRaises(rbs.ValidationRefusalError, msg=root_dir):
                rbs.discover_ipc(root_dir)

        with (
            mock.patch.object(rbs.os.path, "islink", return_value=False) as m_islink,
            mock.patch.object(rbs.os.path, "isdir", return_value=True) as m_isdir,
            mock.patch.object(rbs.os.path, "realpath", return_value="C:\\") as m_real,
        ):
            trimmed, real_root = rbs.validate_root_dir("C:\\")
            self.assertEqual(trimmed, "C:\\")
            self.assertEqual(real_root, "C:\\")
            m_islink.assert_called_once_with("C:\\")
            m_isdir.assert_called_once_with("C:\\")
            m_real.assert_called_once_with("C:\\")

    def test_reply_duplicate_json_keys_refused(self) -> None:
        def dup_header_frame() -> bytes:
            raw_hdr = b'{"ok":true,"ok":false}'
            return rbs.RM01_MAGIC + struct.pack(">II", len(raw_hdr), 0) + raw_hdr

        with MockRm01Server(lambda _h, _p: dup_header_frame()) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, err = _run_cli(["--state-dir", self.state_dir, "status"])
            self.assertEqual(code, rbs.EXIT_PROTOCOL, err)
            self.assertIn("Duplicate JSON key", err)

        def dup_payload_frame() -> bytes:
            raw_hdr = b'{"ok":true}'
            raw_body = b'{"ok":true,"ok":false}'
            return rbs.RM01_MAGIC + struct.pack(">II", len(raw_hdr), len(raw_body)) + raw_hdr + raw_body

        with MockRm01Server(lambda _h, _p: dup_payload_frame()) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, _, err = _run_cli(["--state-dir", self.state_dir, "status"])
            self.assertEqual(code, rbs.EXIT_REFUSED, err)
            self.assertIn("Duplicate JSON key", err)

    def test_checked_in_jobs_manifest_and_allowlist(self) -> None:
        manifest_path = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "..", "rigmesh", "jobs.manifest.json"))
        specs = rbs.load_jobs_manifest(manifest_path)
        self.assertIn("ps13.build.dm", specs)
        self.assertIn("ps13.build.dm_ci", specs)
        self.assertIn("ps13.build.dm_all_maps", specs)
        self.assertIn("ps13.build.storeys", specs)
        self.assertIn("ps13.build.full", specs)
        self.assertEqual(specs["ps13.build.dm_ci"]["argv"], ["node", "tools/build/build.js", "dm", "-DCIBUILDING"])
        self.assertEqual(specs["ps13.build.storeys"]["argv"], ["node", "tools/build/build.js", "--ci", "storeys"])

        # Dry-run resolves allowlisted argv without connecting.
        code, out, err = _run_cli(["--dry-run", "jobs", "--manifest", manifest_path, "--workload", "ps13.build.storeys", "--target-peer", "laptop"])
        self.assertEqual(code, rbs.EXIT_OK, err)
        parsed = json.loads(out)
        self.assertTrue(parsed["dry_run"])
        self.assertEqual(parsed["argv"], ["node", "tools/build/build.js", "--ci", "storeys"])

        # Disallowed workload and bad params refused (exit 3).
        code, _, _ = _run_cli(["--dry-run", "jobs", "--manifest", manifest_path, "--workload", "shell.exec"])
        self.assertEqual(code, rbs.EXIT_REFUSED)
        code, _, _ = _run_cli(["--dry-run", "jobs", "--manifest", manifest_path, "--workload", "ps13.build.dm", "--params-json", '{"extra":"nope"}'])
        self.assertEqual(code, rbs.EXIT_REFUSED)

        # Injection / traversal / duplicate-key / symlink refusals on custom manifest.
        custom = os.path.join(self.base, "custom.manifest.json")
        with open(custom, "w", encoding="utf-8") as fh:
            json.dump({
                "schema": rbs.JOBS_MANIFEST_SCHEMA,
                "workloads": [{
                    "workload_id": "demo.check",
                    "argv": ["node", "tools/build/build.js", "dm"],
                    "strict_params": True,
                    "allowed_params": {
                        "map": {"flag": "--map", "required": True, "pattern": "/^[a-z0-9_\\/]+\\.dmm$/D"},
                        "mode": {"flag": "--mode", "enum": ["fast", "full"]},
                    },
                }],
            }, fh)
        custom_specs = rbs.load_jobs_manifest(custom)
        self.assertEqual(
            rbs.build_workload_argv(custom_specs["demo.check"], {"map": "_maps/a.dmm", "mode": "fast"}),
            ["node", "tools/build/build.js", "dm", "--map", "_maps/a.dmm", "--mode", "fast"],
        )
        for bad_params in [{"map": "../x.dmm"}, {"map": "--flag.dmm"}, {"map": "a.dmm\n--bad"}, {"map": "a.dmm", "mode": "other"}]:
            with self.assertRaises(rbs.ValidationRefusalError):
                rbs.build_workload_argv(custom_specs["demo.check"], bad_params)

        link = os.path.join(self.base, "link.manifest.json")
        try:
            os.symlink(custom, link)
        except (OSError, NotImplementedError):
            pass
        else:
            with self.assertRaises(rbs.ValidationRefusalError):
                rbs.load_jobs_manifest(link)

    def test_jobs_remote_dispatch_failure_preservation_and_local_fallback(self) -> None:
        manifest_path = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "..", "rigmesh", "jobs.manifest.json"))

        # 1. Remote success with logs and artifacts over real loopback RM01 server.
        calls: list[str] = []

        def ok_handler(header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            op = header["op"]
            calls.append(op)
            self.assertEqual(header["token"], TEST_TOKEN)
            if op == "job.submit":
                return ({"ok": True, "job": {"job_id": "ps13-j1", "state": "queued"}}, b"")
            if op == "job.status":
                return ({"ok": True, "job": {"job_id": "ps13-j1", "state": "succeeded", "exit_code": 0}}, b"")
            if op == "job.logs":
                return ({"ok": True, "lines": [{"level": "info", "message": "storeys ok"}]}, b"")
            if op == "job.artifacts":
                return ({"ok": True, "artifacts": [{"name": "Fortress.storeys.dmm", "bytes": 42}]}, b"")
            return ({"ok": False, "error": "unexpected op"}, b"")

        with MockRm01Server(ok_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, out, err = _run_cli([
                "--state-dir", self.state_dir,
                "jobs",
                "--manifest", manifest_path,
                "--workload", "ps13.build.storeys",
                "--target-peer", "laptop",
                "--poll-interval", "0.01",
            ])
            self.assertEqual(code, rbs.EXIT_OK, err)
            parsed = json.loads(out)
            self.assertEqual(parsed["mode"], "remote")
            self.assertEqual(parsed["state"], "succeeded")
            self.assertEqual(parsed["artifacts"][0]["name"], "Fortress.storeys.dmm")
            self.assertEqual(calls, ["job.submit", "job.status", "job.logs", "job.artifacts"])

        # 2. Remote terminal failure must NOT fall back to local runner.
        def fail_handler(header: dict[str, Any], _payload: bytes) -> tuple[dict[str, Any], bytes]:
            op = header["op"]
            if op == "job.submit":
                return ({"ok": True, "job": {"job_id": "ps13-j2", "state": "queued"}}, b"")
            if op == "job.status":
                return ({"ok": True, "job": {"job_id": "ps13-j2", "state": "failed", "exit_code": 2}}, b"")
            return ({"ok": True}, b"")

        with MockRm01Server(fail_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            code, out, err = _run_cli([
                "--state-dir", self.state_dir,
                "jobs",
                "--manifest", manifest_path,
                "--workload", "ps13.build.dm",
                "--local-fallback",
                "--poll-interval", "0.01",
            ])
            self.assertEqual(code, rbs.EXIT_PROTOCOL, err)
            cli_fail = json.loads(out)
            self.assertEqual(cli_fail["mode"], "remote")
            self.assertEqual(cli_fail["state"], "failed")
            self.assertFalse(cli_fail["ok"])

        with MockRm01Server(fail_handler) as srv:
            _write_ipc_state(self.state_dir, srv.port)
            client = rbs.RigmeshRm01Client.from_state_dir(self.state_dir, timeout=2.0)
            ran_local = False

            def boom_runner(_argv: list[str], _spec: dict[str, Any], _t: int) -> dict[str, Any]:
                nonlocal ran_local
                ran_local = True
                return {"exit_code": 0}

            res = rbs.run_job_dispatch(
                client=client,
                manifest_path=manifest_path,
                workload_id="ps13.build.dm",
                local_fallback=True,
                local_runner=boom_runner,
                poll_interval=0.01,
            )
            self.assertFalse(ran_local)
            self.assertEqual(res["mode"], "remote")
            self.assertEqual(res["state"], "failed")
            self.assertFalse(res["ok"])

        # 3. Offline node triggers clean local-fallback when enabled, exit 2 otherwise.
        offline_client = rbs.RigmeshRm01Client("127.0.0.1", _unused_loopback_port(), TEST_TOKEN, timeout=0.5)
        captured_argv: list[str] = []

        def fake_local(argv: list[str], _spec: dict[str, Any], _t: int) -> dict[str, Any]:
            captured_argv.extend(argv)
            return {"exit_code": 0, "timed_out": False, "stdout": "ok", "stderr": ""}

        fallback_res = rbs.run_job_dispatch(
            client=offline_client,
            manifest_path=manifest_path,
            workload_id="ps13.build.dm_ci",
            local_fallback=True,
            local_runner=fake_local,
        )
        self.assertEqual(fallback_res["mode"], "local-fallback")
        self.assertTrue(fallback_res["ok"])
        self.assertEqual(captured_argv, ["node", "tools/build/build.js", "dm", "-DCIBUILDING"])
        self.assertIsNotNone(fallback_res["fallback_reason"])

        with self.assertRaises(rbs.MeshOfflineError):
            rbs.run_job_dispatch(
                client=None,
                manifest_path=manifest_path,
                workload_id="ps13.build.dm",
                local_fallback=False,
            )

        # 4. Connection loss after job.submit acceptance must NOT trigger local fallback.
        class DropAfterSubmitClient:
            def request(self, op: str, _extra: dict[str, Any]) -> rbs.IpcFrame:
                if op == "job.submit":
                    return rbs.IpcFrame({"ok": True, "job": {"job_id": "accepted-99", "state": "queued"}})
                raise rbs.MeshOfflineError("socket dropped during poll")

        ran_after_accept = False

        def never_run(_argv: list[str], _spec: dict[str, Any], _t: int) -> dict[str, Any]:
            nonlocal ran_after_accept
            ran_after_accept = True
            return {"exit_code": 0}

        with self.assertRaisesRegex(rbs.ProtocolError, "accepted-99"):
            rbs.run_job_dispatch(
                client=DropAfterSubmitClient(),  # type: ignore[arg-type]
                manifest_path=manifest_path,
                workload_id="ps13.build.dm",
                local_fallback=True,
                local_runner=never_run,
                poll_interval=0.0,
            )
        self.assertFalse(ran_after_accept)

        # 5. Non-finite poll_interval and non-string param type produce ValidationRefusalError.
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.run_job_dispatch(
                client=None,
                manifest_path=manifest_path,
                workload_id="ps13.build.dm",
                local_fallback=True,
                poll_interval=float("nan"),
            )
        bad_type_manifest = os.path.join(self.base, "bad_type.manifest.json")
        with open(bad_type_manifest, "w", encoding="utf-8") as fh:
            json.dump({
                "schema": rbs.JOBS_MANIFEST_SCHEMA,
                "workloads": [{
                    "workload_id": "bad.type",
                    "argv": ["node", "-v"],
                    "allowed_params": {"flag": {"flag": "--flag", "type": []}},
                }],
            }, fh)
        with self.assertRaises(rbs.ValidationRefusalError):
            rbs.load_jobs_manifest(bad_type_manifest)

        # 6. Missing executable in _run_local_argv returns structured failure instead of raising OSError.
        missing_res = rbs._run_local_argv(
            ["ps13-nonexistent-binary-xyz"],
            {"cwd": None, "env_overrides": {}},
            5,
        )
        self.assertEqual(missing_res["exit_code"], -1)
        self.assertFalse(missing_res["timed_out"])
        self.assertIn("local execution failed", missing_res["stderr"])


if __name__ == "__main__":
    unittest.main()
