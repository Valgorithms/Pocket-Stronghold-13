"""Offline validation for Pocket Stronghold 13's civ13-core asset streaming config and DM adapter."""

import json
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
PACKER = REPO_ROOT / "core" / "tools" / "assets" / "build_packs.py"
CONFIG_PATH = REPO_ROOT / "config" / "assets.json"
ADAPTER_PATH = REPO_ROOT / "dwarfs" / "code" / "modules" / "hosting" / "asset_streaming.dm"


def _strip_dm_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", "", text)


class Ps13AssetStreamingTests(unittest.TestCase):
    def test_config_packs_build_deterministically(self) -> None:
        self.assertTrue(PACKER.is_file(), f"Missing core packer: {PACKER}")
        self.assertTrue(CONFIG_PATH.is_file(), f"Missing asset config: {CONFIG_PATH}")

        with tempfile.TemporaryDirectory(prefix="ps13-assets-") as tmp:
            out_a = Path(tmp) / "a"
            out_b = Path(tmp) / "b"
            for out_dir in (out_a, out_b):
                proc = subprocess.run(
                    [
                        sys.executable,
                        str(PACKER),
                        "--config",
                        str(CONFIG_PATH),
                        "--root",
                        str(REPO_ROOT),
                        "--out",
                        str(out_dir),
                        "--base-url",
                        "https://cdn.example.invalid/ps13",
                    ],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(proc.returncode, 0, f"packer failed: {proc.stderr}\n{proc.stdout}")

            manifest_a = json.loads((out_a / "manifest.json").read_text(encoding="utf-8"))
            manifest_b = json.loads((out_b / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest_a, manifest_b, "pack manifest must be deterministic")
            self.assertEqual(manifest_a["schema"], 1)
            self.assertEqual(manifest_a["starter_pack"], "starter")

            for pack_id, meta in manifest_a["packs"].items():
                pack_zip = out_a / meta["file"]
                self.assertTrue(pack_zip.is_file(), f"missing pack zip for {pack_id}: {pack_zip}")
                self.assertGreater(meta["file_count"], 0, f"pack {pack_id} is empty")
                with zipfile.ZipFile(pack_zip) as zf:
                    self.assertEqual(sorted(zf.namelist()), sorted(meta["entries"]))

            tgui_files = manifest_a["ui_groups"]["tgui"]["files"]
            self.assertIn("tgui.html", tgui_files)
            self.assertTrue((out_a / tgui_files["tgui.html"]).is_file())

    def test_adapter_compiled_literals_exist_and_no_fcopy_rsc(self) -> None:
        src = _strip_dm_comments(ADAPTER_PATH.read_text(encoding="utf-8"))
        self.assertNotIn("fcopy_rsc(", src, "never bypass compiled resources with fcopy_rsc()")
        self.assertNotIn("icon(file(", src, "never replace compiled .dmi literals with icon(file(...))")

        literals = re.findall(r"'([A-Za-z0-9_./-]+\.(?:dmi|ogg|wav|png|html|css|js))'", src)
        self.assertGreater(len(literals), 0, "expected compiled resource literals in asset_streaming.dm")
        for rel in literals:
            self.assertTrue((REPO_ROOT / rel).is_file(), f"compiled resource literal missing: {rel}")


if __name__ == "__main__":
    unittest.main()
