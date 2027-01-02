
from __future__ import annotations

import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SCRIPTS = REPO / "shell" / "scripts" / "dev"


class DevToolingPathTest(unittest.TestCase):
    def test_compile_shaders_targets_plugins_and_committed_qsbs(self):
        script = (SCRIPTS / "compile-shaders.sh").read_text(encoding="utf-8")
        self.assertIn(
            'find "${project_dir}/plugins" "${project_dir}/services" "${project_dir}/ui" -path \'*/shaders/frag/*.frag\'',
            script,
        )
        self.assertIn('output_dir="$frag_dir/../qsb"', script)
        self.assertNotIn("project_dir}/units", script)
        frags = sorted(
            list((REPO / "shell" / "plugins").glob("*/shaders/frag/*.frag"))
            + list((REPO / "shell" / "services").glob("shaders/frag/*.frag"))
            + list((REPO / "shell" / "ui").glob("*/shaders/frag/*.frag"))
        )
        self.assertGreater(len(frags), 0)
        for frag in frags:
            qsb = frag.parents[1] / "qsb" / (frag.name + ".qsb")
            self.assertTrue(qsb.is_file(), f"missing committed qsb for {frag.relative_to(REPO)}")

    def test_no_retired_units_path_in_scripts_or_hooks(self):
        candidates = [
            path for path in SCRIPTS.rglob("*")
            if path.is_file() and "__pycache__" not in path.parts
        ] + list((REPO / "plugins").glob("*/hooks/*"))
        for path in candidates:
            if not path.is_file():
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            self.assertNotIn("units/", text, f"{path.relative_to(REPO)} still points at retired units/")

    def test_retired_dev_scripts_stay_removed(self):
        self.assertFalse((SCRIPTS / "run-tests.py").exists(), "retired script crept back: run-tests.py")


if __name__ == "__main__":
    unittest.main()
