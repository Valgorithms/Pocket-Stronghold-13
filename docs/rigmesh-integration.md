# Rigmesh Integration (Opt-In)

Pocket Stronghold 13 works standalone without Rigmesh. Nothing in `tools/build/build`, `tgstation.dme`, the `core` submodule pointer, or the active `config/*.txt` files connects to a mesh node or changes local build behavior.

See [config/rigmesh.example.json](../config/rigmesh.example.json) for a disabled template (`"enabled": false`). Do not commit tokens, real addresses, hostnames, or local state paths.

## 1. Loopback Build Delegation & Artifact Sync

[tools/build/rigmesh_build_sync.py](../tools/build/rigmesh_build_sync.py) is a zero-dependency Python 3.12 stdlib helper for talking to a local Rigmesh node over literal loopback `127.0.0.1` using RM01 framing:

- Discovers `<state_dir>/ipc.json` (schema `rigmesh.ipc.v1`, `host` strictly `"127.0.0.1"`, valid integer `port` and `pid`, basename-only `token_file`) and its 64-hex `ipc-token` file.
- Refuses symlinks on the state directory, `ipc.json`, token file, artifact root, intermediate directories, and target files (plus `O_NOFOLLOW` and strict regular-file size bounds where supported).
- Never uses DNS, never logs or returns raw tokens or artifact contents, and never executes arbitrary shell commands or flags.
- Supports `--dry-run` (top-level flag, before the subcommand) to validate inputs, paths, and SHA-256 manifests without connecting or writing files.

### Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success (or `--dry-run` validation passed) |
| `2` | Mesh node offline, unconfigured, or unreachable (`ipc.json` absent or loopback connect failed) |
| `3` | Validation or security refusal (symlink, traversal, non-loopback host, bad token/schema, disallowed project/target/extension, digest mismatch, oversized inline payload) |
| `4` | Protocol error, remote refusal, or `jobs` workload that ends `failed`, `canceled`, or `timed_out` (read `state` and `exit_code` in stdout JSON) |

### Usage

Pass `--state-dir`, `--timeout`, and `--dry-run` before the subcommand (or set `RIGMESH_STATE_DIR`):

```bash
# Read-only sanitized node status (bsm.hello + bsm.metrics)
python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state status

# Validate and dispatch an allowlisted rigmesh.jobs.manifest.v1 workload (job.submit/status/logs/artifacts)
# Add --local-fallback to run locally (no shell) only when the Rigmesh node is offline/unreachable.
python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state \
  jobs --manifest rigmesh/jobs.manifest.json --workload ps13.build.storeys --target-peer laptop

# Delegate an allowlisted build target (bsm.build.delegate, artifacts_scope="builds")
# Allowed project: pocket-stronghold-13; target matches ^[A-Za-z0-9._-]{1,64}$ (not starting with '-')
python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state \
  delegate --target storeys --commit 13cce5b

# Plan, push, or atomically pull confined build artifacts (bsm.storage.sync, scope="builds")
python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state \
  sync plan --root . \
  --path tgstation.dmb \
  --path tgstation.rsc \
  --path _maps/map_files/Fortress/Fortress.storeys.dmm \
  --path _maps/df_storeys.json

python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state \
  sync push --root . \
  --path _maps/map_files/Fortress/Fortress.storeys.dmm \
  --path _maps/df_storeys.json

python3 tools/build/rigmesh_build_sync.py --state-dir /path/to/rigmesh-state \
  sync pull --root ./deploy-stage \
  --expected-manifest-sha256 <64-hex-manifest-sha256> \
  --path _maps/map_files/Fortress/Fortress.storeys.dmm \
  --path _maps/df_storeys.json
```

### Artifact rules & atomic sync

- Allowed extensions: `.dmb`, `.rsc`, `.dmm` (including `*.storeys.dmm` storey maps; must be non-empty UTF-8 with no NUL bytes), and `.json` (non-empty valid JSON object or array with no duplicate keys).
- Rejects absolute paths, `..`, `.`, empty segments, backslashes, drive/stream colons, control characters, and symlinks anywhere along the path.
- On `pull`, every artifact must match a requested path, decoded byte count, SHA-256 digest, and optional `--expected-manifest-sha256` (plus server-supplied `manifest` / `manifest_sha256` when present). All files are written to same-directory temp files (`O_EXCL | O_NOFOLLOW`), fsynced, re-read and SHA-256 verified on disk, and only then replaced with `os.replace()`. Any failure cleans up uncommitted temp files without modifying existing files.
- Inline single-frame RM01 transfers default to an 8 MiB per-artifact limit and a 12 MiB total JSON/base64 envelope cap so frames stay under the 16 MiB RM01 limit. Larger production `.dmb` or `.rsc` binaries should use chunked `rigmesh-storage` transfers on the Rigmesh node side rather than a single inline RM01 frame.

## 2. Opt-In `civ13-core` Hooks

The pinned `core/` submodule commit (`039dd8b3505693a3a684d6f893693a5a252e4197`) includes `valzargaming/civ13-core` PR #79 (loopback tunnel routing and HTTP `/datum/unloaded_store`) alongside PR #78 (`host` / `internal_address`), PR #84 (file-I/O safety guards), PR #85 (`roster_world()` hook), and PR #86 (`SpacemanDMM_return_type` annotations). These hooks stay opt-in and disabled by default in standalone PS13:

1. **Tunnel-aware region records (`remote_lookup`):**
   - Keep `address` as the player-facing endpoint.
   - Opt into `internal_address` (from `civ13-core` PR #78) and `tunnel_address` (for example `127.0.0.1:<tunnel-port>`) and `mesh_peer_id` (from `civ13-core` PR #79) on region records so inter-region lookups route over the local mutually authenticated Rigmesh TCP tunnel instead of exposing private addresses.
   - Keep single-host configs unchanged when those fields are omitted.
2. **Loopback unloaded store (`/datum/unloaded_store`):**
   - Enable only against a local `rust_g` HTTP endpoint bound to literal `127.0.0.1` (for example `http://127.0.0.1:<port>`).
   - Provide a random bearer/shared secret of at least 32 characters via environment or untracked local config (represented as `PS13_UNLOADED_STORE_TOKEN` in `config/rigmesh.example.json`); never commit the token.
   - Leave `/datum/unloaded_store` disabled by default on standalone servers.

## 3. Verification Provenance

- Offline unit tests in [tools/build/test_rigmesh_build_sync.py](../tools/build/test_rigmesh_build_sync.py) use a **simulated** loopback `127.0.0.1` mock RM01 server (`python3 -m unittest tools/build/test_rigmesh_build_sync.py -v`).
- End-to-end execution against a live Rigmesh node, real `bsm.build.delegate` / `bsm.storage.sync` handlers, and real BYOND/storey build artifacts is **untested** until run on target build/hosting machines.
