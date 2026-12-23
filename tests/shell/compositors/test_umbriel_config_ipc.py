import json
import os
import shutil
import stat
import subprocess
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, TempEnv

SHELL = REPO_ROOT / "shell"
HOOKS = REPO_ROOT / "plugins" / "umbriel" / "hooks"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


def run_node(relative, script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    text = (SHELL / relative).read_text(encoding="utf-8")
    source = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
    )
    res = subprocess.run([node, "-e", source + "\n" + script], capture_output=True, text=True, check=True)
    return json.loads(res.stdout)


def _make_stub_bin(path: Path, body: str) -> Path:
    path.write_text(f"#!/bin/sh\n{body}\n", encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return path


class TestUmbrielConfigModel(unittest.TestCase):
    def test_key_formatting_states_and_patches(self):
        result = run_node(
            "plugins/umbriel/UmbrielConfigModel.js",
            """
console.log(JSON.stringify({
    bareKey: formatConfigKey(["output", "DP-1", "scale"]),
    quotedKey: formatConfigKey(["output", "LG C2 XYZ", "mode"]),
    dotKey: formatConfigKey(["output", "HDMI.1", "vrr"]),
    hotReady: hotCornersState({hot_corners: {top_left: {enabled: false}}}),
    hotConflict: hotCornersState({hot_corners: {bottom_right: {enabled: true}}}),
    ovReady: overviewState({overview: {workspace_wallpaper: false}, colors: {overview: {workspace_background: "#00000000"}}}),
    ovNeeds: overviewState({overview: {workspace_wallpaper: true}, colors: {overview: {workspace_background: "#00000044"}}}),
    curReady: cursorState({input: {cursor: {hardware_cursor: true}}}),
    curNeeds: cursorState({}),
    hotPatch: integrationPatch("hot-corners", {}),
    ovPatch: integrationPatch("overview", {}),
    curPatch: integrationPatch("cursor", {theme: "Bibata", size: 999, hideTyping: true, hideAfter: -10}),
    unknownPatch: integrationPatch("effects", {}),
    dispMode: displayPatch("LG C2 XYZ", "mode", "2560x1440@120"),
    dispBad: displayPatch("DP-1", "scale", 9),
    dispBadKey: displayPatch("DP-1", "bogus", true),
    dispEmpty: displayPatch("", "tearing", false),
    outs: outputSettings(
        {output: {"Dell U2720Q ABC": {vrr: "always", tearing: true, hdr: "auto", direct_scanout: false, scale: 1.5}}},
        {"DP-1": {name: "DP-1", config_name: "Dell U2720Q ABC", make: "Dell", model: "U2720Q", serial: "ABC", current_mode: 0, modes: [{width: 3840, height: 2160, refresh_rate: 60000}], logical: {scale: 1.25, transform: "_90"}, hdr_active: true, vrr_enabled: false, vrr_supported: true}}
    )
}));
""",
        )
        self.assertEqual(result["bareKey"], "output.DP-1.scale")
        self.assertEqual(result["quotedKey"], 'output."LG C2 XYZ".mode')
        self.assertEqual(result["dotKey"], 'output."HDMI.1".vrr')
        self.assertEqual(result["hotReady"], "ready")
        self.assertEqual(result["hotConflict"], "conflict")
        self.assertEqual(result["ovReady"], "ready")
        self.assertEqual(result["ovNeeds"], "needs-setup")
        self.assertEqual(result["curReady"], "ready")
        self.assertEqual(result["curNeeds"], "needs-setup")
        self.assertEqual(
            result["hotPatch"],
            {
                "set": {
                    "hot_corners.top_left.enabled": False,
                    "hot_corners.top_right.enabled": False,
                    "hot_corners.bottom_left.enabled": False,
                    "hot_corners.bottom_right.enabled": False,
                },
                "unset": [],
            },
        )
        self.assertEqual(
            result["ovPatch"],
            {
                "set": {
                    "overview.workspace_wallpaper": False,
                    "colors.overview.workspace_background": "#00000000",
                },
                "unset": [],
            },
        )
        self.assertEqual(result["curPatch"]["set"]["input.cursor.theme"], "Bibata")
        self.assertEqual(result["curPatch"]["set"]["input.cursor.size"], 128)
        self.assertEqual(result["curPatch"]["set"]["input.cursor.hide_timeout_ms"], 0)
        self.assertIsNone(result["unknownPatch"])
        self.assertEqual(result["dispMode"], {"set": {'output."LG C2 XYZ".mode': "2560x1440@120"}, "unset": []})
        self.assertIsNone(result["dispBad"])
        self.assertIsNone(result["dispBadKey"])
        self.assertIsNone(result["dispEmpty"])
        dp1 = result["outs"][0]
        self.assertEqual(dp1["configKey"], "Dell U2720Q ABC")
        self.assertEqual(dp1["mode"], "3840x2160@60")
        self.assertEqual(dp1["scale"], 1.5)
        self.assertEqual(dp1["transform"], "90")
        self.assertEqual(dp1["vrr"], "always")
        self.assertTrue(dp1["tearing"])
        self.assertFalse(dp1["direct_scanout"])


class TestUmbrielNativeIpcBoundaries(unittest.TestCase):
    def test_backend_uses_native_ipc_without_file_writes_or_toml_parsing(self):
        backend = read("plugins/umbriel/UmbrielConfigBackend.qml")
        code_only = "\n".join(line for line in backend.splitlines() if not line.strip().startswith("//"))
        for required in ("import Quickshell", "_probeUnsupported", "config-dump", "config-overrides", "output-preview", "output-confirm", "output-revert", "previewCountdownTimer", "ShellStartupService.registerQmlResource", "ShellStartupService.unregisterQmlResources"):
            self.assertIn(required, code_only)
        for forbidden in ("FileView", "setText", "UmbrielToml", "nyxuri-integration.toml"):
            self.assertNotIn(forbidden, code_only)

        driver = read("plugins/umbriel/Driver.qml")
        self.assertIn('readonly property bool hotCornersReady: !configBackend.overridesEnabled || configBackend.ready("hot-corners")', driver)

        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        self.assertLess(page.index("ColumnLayout {"), page.index("Connections {"), "Connections must live inside ColumnLayout under NexusPageBase")

    def test_facade_and_blueprint_stay_clean(self):
        facade = read("services/CompositorDriver.qml")
        for forbidden in ("umbrielDisplays", "umbrielOverview", "umbrielPreviewActive", "setUmbrielDisplay", "setUmbrielOverview", "globalShortcutApplications", "inputCapturePermissions"):
            self.assertNotIn(forbidden, facade)

        cfg = (REPO_ROOT / "plugins" / "umbriel" / "config.toml").read_text(encoding="utf-8")
        manifest = (REPO_ROOT / "plugins" / "umbriel" / "manifest.toml").read_text(encoding="utf-8")
        self.assertNotIn("nyxuri-integration.toml", cfg)
        self.assertNotIn("nyxuri-integration.toml", manifest)
        self.assertIn('post_install = "setup-overrides"', manifest)
        self.assertIn('post_remove = "cleanup-overrides"', manifest)

        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        self.assertNotIn("NexusStyle", page)
        self.assertIn("CompositorDriver.activeDriver", page)
        self.assertIn("M3Tokens.dp(2)", page)

    def test_unsupported_queries_are_cached_without_repeated_timeouts(self):
        driver = read("plugins/umbriel/Driver.qml")
        self.assertIn("property var _unsupportedCommands: ({})", driver)
        self.assertIn('if (root._unsupportedCommands[String(request.cmd || "")] === true)', driver)
        self.assertIn('Qt.callLater(() => callback(1, { err: "unsupported command" }))', driver)
        self.assertIn('console.info("UmbrielDriver: command unsupported on this compositor", cmd)', driver)
        self.assertIn("root._unsupportedCommands = ({})", driver)
        backend = read("plugins/umbriel/UmbrielConfigBackend.qml")
        self.assertIn("property bool _probePending: false", backend)
        self.assertIn("root._probeUnsupported || root._probePending", backend)
        self.assertIn('if (!reply || String(reply.err || "").indexOf("unknown command") >= 0)', backend)


class TestUmbrielOverrideHooks(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def _run_hook(self, name: str, umbriel_bin: Path):
        env = dict(os.environ)
        env["XDG_CONFIG_HOME"] = str(self._env.home / ".config")
        env["NYXURI_UMBRIEL_BIN"] = str(umbriel_bin)
        return subprocess.run([str(HOOKS / name)], env=env, capture_output=True, text=True, check=False)

    def test_skips_dropin_on_v1_1_0_and_cleans_stale_managed_file(self):
        dropin = self._env.home / ".config" / "systemd" / "user" / "umbriel.service.d" / "nyxuri-overrides.conf"
        dropin.parent.mkdir(parents=True)
        dropin.write_text("# Managed by Nyxuri (plugins/umbriel). Enables Umbriel native persisted overrides.\n[Service]\n", encoding="utf-8")

        stub = _make_stub_bin(self._env.home / "umbriel-old", "echo 'Usage: umbriel [-s <command>] [-c <config>]'")
        res = self._run_hook("setup-overrides", stub)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertFalse(dropin.exists())

    def test_writes_and_cleans_dropin_when_overrides_flag_supported(self):
        dropin = self._env.home / ".config" / "systemd" / "user" / "umbriel.service.d" / "nyxuri-overrides.conf"
        stub = _make_stub_bin(self._env.home / "umbriel-new", "echo 'Usage: umbriel [-c <config>] [--overrides <file>]'")

        res = self._run_hook("setup-overrides", stub)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(dropin.is_file())
        content = dropin.read_text(encoding="utf-8")
        self.assertIn("# Managed by Nyxuri (plugins/umbriel)", content)
        self.assertIn(f"ExecStart={stub} --overrides %S/nyxuri/umbriel-overrides.toml", content)

        res = self._run_hook("cleanup-overrides", stub)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertFalse(dropin.exists())
        self.assertFalse(dropin.parent.exists())

    def test_cleanup_refuses_to_remove_unmanaged_file(self):
        dropin = self._env.home / ".config" / "systemd" / "user" / "umbriel.service.d" / "nyxuri-overrides.conf"
        dropin.parent.mkdir(parents=True)
        dropin.write_text("[Service]\n# User custom file\n", encoding="utf-8")
        stub = _make_stub_bin(self._env.home / "umbriel-new", "echo '--overrides'")

        res = self._run_hook("cleanup-overrides", stub)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(dropin.exists())


if __name__ == "__main__":
    unittest.main()
