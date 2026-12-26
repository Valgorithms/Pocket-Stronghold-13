#!/usr/bin/env python3
"""Pocket Stronghold 13 wrapper for ``core/tools/build/rigmesh_build_sync.py``."""
from __future__ import annotations

import importlib.util
import os
import sys
from typing import Any

_HERE = os.path.dirname(os.path.abspath(__file__))
_CORE_PATH = os.path.normpath(
    os.path.join(_HERE, "..", "..", "core", "tools", "build", "rigmesh_build_sync.py")
)
_CORE_MODULE_NAME = "_core_rigmesh_build_sync"


def _load_core() -> Any:
    mod = sys.modules.get(_CORE_MODULE_NAME)
    if mod is None:
        spec = importlib.util.spec_from_file_location(_CORE_MODULE_NAME, _CORE_PATH)
        if spec is None or spec.loader is None:
            raise ImportError(f"Unable to load core rigmesh_build_sync module from {_CORE_PATH}")
        mod = importlib.util.module_from_spec(spec)
        sys.modules[_CORE_MODULE_NAME] = mod
        spec.loader.exec_module(mod)
    mod.configure_project(
        default_project="pocket-stronghold-13",
        allowed_projects=("pocket-stronghold-13",),
        status_schema="ps13.rigmesh.status.v1",
        state_dir_env_var="RIGMESH_STATE_DIR",
        job_temp_prefix="ps13-rigmesh-job-",
        default_jobs_manifest_path="rigmesh/jobs.manifest.json",
        artifacts_scope="builds",
    )
    return mod


_core = _load_core()
__all__ = [name for name in dir(_core) if not name.startswith("__")]


def __getattr__(name: str) -> Any:
    return getattr(_core, name)


def __dir__() -> list[str]:
    return sorted(set(globals()) | set(dir(_core)))


if __name__ == "__main__":
    raise SystemExit(_core.main())
