import json
import os
import subprocess
import sys
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
TOOL = os.path.join(REPO_ROOT, "shell", "scripts", "dev", "inventory", "perf_static_audit.py")


class StaticPerfAuditTool(unittest.TestCase):
    def run_tool(self, *args):
        return subprocess.run(
            [sys.executable, TOOL, "--root", os.path.join(REPO_ROOT, "shell"), *args],
            capture_output=True, text=True, timeout=120,
        )

    def test_json_contract(self):
        result = self.run_tool("--format", "json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["schema"], 1)
        self.assertEqual(report["evidence"], "static-source")
        self.assertFalse(report["runtime_claims"])
        for key in ("files", "lines", "timers", "processes", "fileViews", "singletons"):
            self.assertIn(key, report["totals"])
            self.assertGreater(report["totals"][key], 0)
        self.assertTrue(report["hotspots"])
        self.assertTrue(all(entry["interval"] < 1000 for entry in report["lowIntervals"]))
        self.assertTrue(all("running: true" in entry["source"] for entry in report["alwaysRunning"]))
        for entry in report["hotspots"]:
            self.assertNotIn("vendor", entry["path"].split(os.sep))
            self.assertNotIn("references", entry["path"].split(os.sep))

    def test_gated_watchdogs_are_not_unconditional_running_true(self):
        result = self.run_tool("--format", "json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        shell_root = os.path.join(REPO_ROOT, "shell")
        unconditional = {
            os.path.relpath(entry["path"], shell_root)
            for entry in report["alwaysRunning"]
        }
        for gated in ("shell.qml", "services/KeyboardIndicators.qml", "services/ServiceHealth.qml", "services/UpdatesService.qml"):
            self.assertNotIn(gated, unconditional)

    def test_markdown_contract(self):
        result = self.run_tool("--format", "md")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("# Static shell performance inventory", result.stdout)
        self.assertIn("## Totals", result.stdout)
        self.assertIn("## Hotspots", result.stdout)


if __name__ == "__main__":
    unittest.main()
