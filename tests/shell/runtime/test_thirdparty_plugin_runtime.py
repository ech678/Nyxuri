import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

PROBE = SHELL_DIR / "scripts" / "dev" / "probe-thirdparty.sh"
REQUIRED_TOOLS = ("sway", "qs", "dbus-daemon")
EXPECTED_PASS = (
    "third-party plugin default off (no marker)",
    "third-party bar widget hidden while disabled",
    "third-party compositor inactive while disabled",
    "third-party sidebar panel inactive while disabled",
    "disabled third-party sidebar refuses open",
    "third-party overlay mounted after enable",
    "third-party QML hot reload applied without shell restart",
    "third-party bar widget mounted after enable",
    "third-party compositor selected and mounted after enable",
    "third-party sidebar panel mounted after enable",
    "third-party sidebar opens through manifest alias",
    "third-party sidebar closes through sidebar IPC",
    "second third-party sidebar panel opens through manifest alias",
    "second third-party sidebar panel closes through sidebar IPC",
    "third-party host contract conflict rejected at runtime",
    "third-party IPC target answers ping",
    "schema defaults resolved from manifest and derived types",
    "third-party i18n merged from accepted plugin and conflict dictionary ignored",
    "third-party action executes through SpotlightCatalog and ActionGateway",
    "third-party bar widget options registered in BarWidgetRegistry",
    "third-party settings page loaded",
    "third-party manifest anchor registered in SettingsSearch",
    "third-party foreign anchor refused by owner policy",
    "third-party anchor search reveals page target",
    "third-party schema settings page opens",
    "third-party overlay unmounted after disable",
    "third-party bar widget unmounted after disable",
    "third-party compositor unmounted after disable",
    "third-party sidebar panel unmounted after disable",
    "disabled third-party sidebar refuses toggle",
    "shell log free of QML errors",
)
PROBE_TIMEOUT_SECONDS = 300


class ThirdPartyPluginRuntimeProbeTest(unittest.TestCase):
    def test_probe_missing_tools_exit_code_2(self):
        self.assertTrue(PROBE.is_file(), PROBE)
        bash = shutil.which("bash")
        self.assertIsNotNone(bash)
        tools = {}
        for name in ("dirname", "mktemp", "rm"):
            found = shutil.which(name)
            self.assertIsNotNone(found, name)
            tools[name] = found
        with tempfile.TemporaryDirectory(prefix="nyxuri-probe-skip-") as tmp:
            bin_dir = Path(tmp) / "bin"
            bin_dir.mkdir()
            for name, target in tools.items():
                (bin_dir / name).symlink_to(target)
            env = dict(os.environ)
            env["PATH"] = str(bin_dir)
            env["KEEP_ALIVE"] = "0"
            result = subprocess.run(
                [bash, str(PROBE)],
                capture_output=True,
                text=True,
                env=env,
                timeout=30,
            )
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("skip:", result.stderr)
        self.assertIn("sway", result.stderr)

    def test_probe_help_and_invalid_plugin_dir_exit_code_2(self):
        bash = shutil.which("bash")
        self.assertIsNotNone(bash)
        help_result = subprocess.run(
            [bash, str(PROBE), "--help"],
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(help_result.returncode, 0, help_result.stderr)
        self.assertIn("--plugin-dir", help_result.stdout)
        self.assertIn("Exit codes", help_result.stdout)
        with tempfile.TemporaryDirectory(prefix="nyxuri-probe-invalid-") as tmp:
            missing_result = subprocess.run(
                [bash, str(PROBE), "--plugin-dir", str(Path(tmp) / "missing")],
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(missing_result.returncode, 2, missing_result.stderr)
            self.assertIn("plugin directory not found", missing_result.stderr)
            no_manifest = Path(tmp) / "empty-plugin"
            no_manifest.mkdir()
            manifest_result = subprocess.run(
                [bash, str(PROBE), str(no_manifest)],
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(manifest_result.returncode, 2, manifest_result.stderr)
            self.assertIn("no manifest.toml", manifest_result.stderr)

    def test_probe_plugin_dir_argument_requires_value(self):
        bash = shutil.which("bash")
        self.assertIsNotNone(bash)
        result = subprocess.run(
            [bash, str(PROBE), "--plugin-dir"],
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("--plugin-dir requires a directory", result.stderr)

    def test_probe_bar_widget_fixture_uses_host_click_service(self):
        fixture = SHELL_DIR / "scripts" / "dev" / "probe-thirdparty" / "probe.thirdparty"
        widget_qml = (fixture / "ProbeBarWidgetState.qml").read_text(encoding="utf-8")
        self.assertIn("import qs.services", widget_qml)
        self.assertIn("BarClickActions.gestureForButton(Qt.LeftButton)", widget_qml)
        self.assertTrue((SHELL_DIR / "services" / "bar" / "BarClickActions.qml").is_file())
        self.assertFalse((SHELL_DIR / "plugins" / "bar" / "common" / "BarWidgetActions.qml").exists())

    def test_probe_third_party_plugin_runtime_end_to_end(self):
        self.assertTrue(PROBE.is_file(), PROBE)
        missing = [tool for tool in REQUIRED_TOOLS if shutil.which(tool) is None]
        if missing:
            self.skipTest("probe-thirdparty skipped: missing " + ", ".join(missing))
        try:
            result = subprocess.run(
                ["bash", str(PROBE)],
                capture_output=True,
                text=True,
                timeout=PROBE_TIMEOUT_SECONDS,
            )
        except subprocess.TimeoutExpired as exc:
            stdout = exc.stdout.decode(errors="replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
            stderr = exc.stderr.decode(errors="replace") if isinstance(exc.stderr, bytes) else (exc.stderr or "")
            self.fail(
                "probe-thirdparty timed out after "
                + str(PROBE_TIMEOUT_SECONDS)
                + "s\n"
                + stdout
                + "\n"
                + stderr
            )
        if result.returncode == 2:
            self.skipTest(result.stderr.strip() or "probe-thirdparty skipped")
        self.assertEqual(
            result.returncode,
            0,
            "probe-thirdparty failed\nSTDOUT:\n"
            + result.stdout
            + "\nSTDERR:\n"
            + result.stderr,
        )
        pass_lines = [
            line for line in result.stdout.splitlines()
            if line.startswith("PASS: ")
        ]
        self.assertEqual(len(pass_lines), len(EXPECTED_PASS), result.stdout)
        for expected in EXPECTED_PASS:
            self.assertTrue(
                any(expected in line for line in pass_lines),
                f"missing PASS line: {expected}\n{result.stdout}",
            )
        self.assertIn("THIRD-PARTY PROBE: PASS", result.stdout)
        self.assertNotIn("FAIL:", result.stdout)
        self.assertFalse(
            any(line.startswith("FAIL:") for line in result.stderr.splitlines()),
            result.stderr,
        )

    def test_probe_external_plugin_dir_end_to_end(self):
        self.assertTrue(PROBE.is_file(), PROBE)
        missing = [tool for tool in REQUIRED_TOOLS if shutil.which(tool) is None]
        if missing:
            self.skipTest("probe-thirdparty external skipped: missing " + ", ".join(missing))
        fixture = SHELL_DIR / "scripts" / "dev" / "probe-thirdparty"
        with tempfile.TemporaryDirectory(prefix="nyxuri-external-plugin-") as tmp:
            plugin_dir = Path(tmp) / "probe-thirdparty"
            shutil.copytree(fixture, plugin_dir)
            try:
                result = subprocess.run(
                    ["bash", str(PROBE), "--plugin-dir", str(plugin_dir)],
                    capture_output=True,
                    text=True,
                    timeout=PROBE_TIMEOUT_SECONDS,
                )
            except subprocess.TimeoutExpired as exc:
                stdout = exc.stdout.decode(errors="replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
                stderr = exc.stderr.decode(errors="replace") if isinstance(exc.stderr, bytes) else (exc.stderr or "")
                self.fail(
                    "probe-thirdparty external timed out after "
                    + str(PROBE_TIMEOUT_SECONDS)
                    + "s\n"
                    + stdout
                    + "\n"
                    + stderr
                )
        if result.returncode == 2:
            self.skipTest(result.stderr.strip() or "probe-thirdparty skipped")
        self.assertEqual(
            result.returncode,
            0,
            "probe-thirdparty external failed\nSTDOUT:\n"
            + result.stdout
            + "\nSTDERR:\n"
            + result.stderr,
        )
        pass_lines = [line for line in result.stdout.splitlines() if line.startswith("PASS: ")]
        for expected in (
            "external plugin probe-thirdparty registered and disabled by default",
            "external plugin probe-thirdparty enabled without runtime errors",
            "external plugin probe-thirdparty settings page opens",
            "external plugin probe-thirdparty disabled again",
            "shell log free of QML errors",
        ):
            self.assertTrue(
                any(expected in line for line in pass_lines),
                f"missing PASS line: {expected}\n{result.stdout}",
            )
        self.assertIn("THIRD-PARTY PROBE: PASS", result.stdout)
        self.assertFalse(
            any(line.startswith("FAIL:") for line in result.stderr.splitlines()),
            result.stderr,
        )


if __name__ == "__main__":
    unittest.main()
