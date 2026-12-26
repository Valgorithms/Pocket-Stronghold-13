#!/usr/bin/env python3
"""Offline unit tests for tools/build/rigmesh_build_sync.py delegating to core."""
from __future__ import annotations

import importlib.util
import os
import sys
import unittest

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import rigmesh_build_sync as rbs  # noqa: E402

_CORE_TEST_PATH = os.path.normpath(
    os.path.join(SCRIPT_DIR, "..", "..", "core", "tools", "build", "test_rigmesh_build_sync.py")
)
_CORE_TEST_SPEC = importlib.util.spec_from_file_location("_core_test_rigmesh_build_sync", _CORE_TEST_PATH)
if _CORE_TEST_SPEC is None or _CORE_TEST_SPEC.loader is None:
    raise ImportError(f"Unable to load core test_rigmesh_build_sync module from {_CORE_TEST_PATH}")
_core_tests = importlib.util.module_from_spec(_CORE_TEST_SPEC)
sys.modules[_CORE_TEST_SPEC.name] = _core_tests
_CORE_TEST_SPEC.loader.exec_module(_core_tests)


class TestRigmeshBuildSync(_core_tests.TestRigmeshBuildSync):
    RBS_MODULE = rbs
    TEMP_PREFIX = "ps13-rigmesh-test-"
    EXPECTED_PROJECT = "pocket-stronghold-13"
    EXPECTED_STATUS_SCHEMA = "ps13.rigmesh.status.v1"
    DELEGATE_TARGET = "storeys_v1.2-rc"
    CHECKED_IN_MANIFEST_PATH = os.path.normpath(
        os.path.join(SCRIPT_DIR, "..", "..", "rigmesh", "jobs.manifest.json")
    )
    MANIFEST_WORKLOAD_DM = "ps13.build.dm"
    MANIFEST_WORKLOAD_DM_CI = "ps13.build.dm_ci"
    MANIFEST_WORKLOAD_ALT = "ps13.build.storeys"
    MANIFEST_WORKLOAD_ALT_ARGV = ["node", "tools/build/build.js", "--ci", "storeys"]
    MANIFEST_EXPECTED_WORKLOADS = {
        "ps13.build.dm_all_maps": None,
        "ps13.build.full": None,
    }


if __name__ == "__main__":
    unittest.main()
