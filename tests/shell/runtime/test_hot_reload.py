import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

WATCHER = SHELL_DIR / "scripts" / "dev" / "hot-reload.sh"
SCAN_SCRIPT = SHELL_DIR / "scripts" / "system" / "plugin-scan.sh"
SCAN_PROTOCOL = SHELL_DIR / "services" / "plugins" / "PluginScanProtocol.js"
SHELL_QML = SHELL_DIR / "shell.qml"


class HotReloadScriptTest(unittest.TestCase):
    def test_watcher_script_is_syntactically_valid_and_wired(self):
        self.assertTrue(WATCHER.is_file())
        result = subprocess.run(["bash", "-n", str(WATCHER)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        text = WATCHER.read_text(encoding="utf-8")
        for token in (
            "ipc call plugin rescan",
            "NYXURI_DEV_RESTART_CMD",
            "hot-reload: plugins changed -> rescan",
            "hot-reload: host QML changed -> restart",
            "--plugins-only",
            "--dry-run",
        ):
            self.assertIn(token, text)

    def test_first_party_revision_frames_flow_through_scan(self):
        wrapper = SCAN_SCRIPT.read_text(encoding="utf-8")
        self.assertIn("plugin-scan.py", wrapper)
        scan = (SHELL_DIR / "scripts" / "system" / "plugin-scan.py").read_text(encoding="utf-8")
        self.assertIn('b"revision"', scan)
        self.assertIn('b"firstparty"', scan)
        self.assertIn("sha256", scan)
        protocol = SCAN_PROTOCOL.read_text(encoding="utf-8")
        self.assertIn('"revision"', protocol)
        self.assertIn("group.revision", protocol)
        shell = SHELL_QML.read_text(encoding="utf-8")
        self.assertIn("function rescan(): string", shell)

    def _run_watcher(self, shell_dir, extra_args=()):
        return subprocess.Popen(
            ["bash", str(WATCHER), "--shell-dir", str(shell_dir),
             "--interval", "0.1", "--dry-run", *extra_args],
            cwd=str(shell_dir),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
        )

    def test_dry_run_watcher_dispatches_plugin_rescan_and_host_restart(self):
        with tempfile.TemporaryDirectory() as tmp:
            shell_dir = Path(tmp) / "shell"
            plugins = shell_dir / "plugins" / "demo"
            plugins.mkdir(parents=True)
            (plugins / "Main.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            (shell_dir / "services").mkdir(parents=True)
            (shell_dir / "services" / "Host.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            process = self._run_watcher(shell_dir)
            try:
                time.sleep(1.5)
                (plugins / "Main.qml").write_text(
                    "import QtQuick\nItem { Component.onCompleted: console.log('v2') }\n",
                    encoding="utf-8")
                time.sleep(1.2)
                (shell_dir / "services" / "Host.qml").write_text(
                    "import QtQuick\nItem { Component.onCompleted: console.log('host-v2') }\n",
                    encoding="utf-8")
                time.sleep(1.5)
            finally:
                process.terminate()
                try:
                    output, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    output, _ = process.communicate(timeout=3)
            self.assertIn("hot-reload: plugins changed -> rescan", output, "plugin change was not detected")
            self.assertIn("hot-reload: [dry-run] qs -p", output, "rescan command was not dispatched")
            self.assertIn("hot-reload: host QML changed -> restart", output, "host change was not detected")
            self.assertIn("hot-reload: [dry-run] restart shell", output, "host restart was not dispatched")

    def test_plugins_only_ignores_host_changes(self):
        with tempfile.TemporaryDirectory() as tmp:
            shell_dir = Path(tmp) / "shell"
            (shell_dir / "plugins" / "demo").mkdir(parents=True)
            (shell_dir / "plugins" / "demo" / "Main.qml").write_text(
                "import QtQuick\nItem {}\n", encoding="utf-8")
            (shell_dir / "services").mkdir(parents=True)
            (shell_dir / "services" / "Host.qml").write_text(
                "import QtQuick\nItem {}\n", encoding="utf-8")
            process = self._run_watcher(shell_dir, extra_args=("--plugins-only",))
            try:
                time.sleep(1.5)
                (shell_dir / "services" / "Host.qml").write_text(
                    "import QtQuick\nItem { Component.onCompleted: console.log('host-v2') }\n",
                    encoding="utf-8")
                time.sleep(1.0)
                (shell_dir / "plugins" / "demo" / "Main.qml").write_text(
                    "import QtQuick\nItem { Component.onCompleted: console.log('v2') }\n",
                    encoding="utf-8")
                time.sleep(1.2)
            finally:
                process.terminate()
                try:
                    output, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    output, _ = process.communicate(timeout=3)
            self.assertIn("hot-reload: plugins changed -> rescan", output)
            self.assertNotIn("host QML changed -> restart", output)


if __name__ == "__main__":
    unittest.main()
