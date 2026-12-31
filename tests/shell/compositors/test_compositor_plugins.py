"""Multi-compositor pluginization and Umbriel IPC/model contracts (T5)."""

import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from nyxuri.system.compositors import discover_compositors
from tests.utils import REPO_ROOT, SHELL_DIR



def _run_node_eval(js_files, script):
    node_bin = shutil.which("node")
    if not node_bin:
        raise unittest.SkipTest("node is unavailable")
    parts = []
    for path in js_files:
        text = Path(path).read_text(encoding="utf-8")
        lines = [line for line in text.splitlines() if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")]
        parts.append("\n".join(lines))
    parts.append(script)
    res = subprocess.run([node_bin, "-e", "\n".join(parts)], capture_output=True, text=True, check=True)
    return json.loads(res.stdout)


class TestCompositorPluginArchitecture(unittest.TestCase):
    """Compositor runtime drivers live as shell plugins behind CompositorDriver."""

    def test_compositor_driver_facade_has_no_ipc_or_process_machinery(self):
        facade = (SHELL_DIR / "services" / "CompositorDriver.qml").read_text(encoding="utf-8")
        self.assertIn("function attachDriver(driver)", facade)
        self.assertIn("function detachDriver(driver)", facade)
        self.assertIn("sessionCompositor", facade)
        for forbidden in ("Socket {", "Process {", "niri msg", "umbriel msg", "NiriDriver"):
            self.assertNotIn(forbidden, facade)

    def test_slot_host_mounts_only_matching_compositor_plugin(self):
        shell_qml = (SHELL_DIR / "shell.qml").read_text(encoding="utf-8")
        self.assertIn('unit.category === "compositor" && unit.id !== CompositorDriver.sessionCompositor', shell_qml)

    def test_core_services_and_pages_free_of_niri_config_or_script_bypasses(self):
        files = [
            SHELL_DIR / "services" / "theme" / "BlurService.qml",
            SHELL_DIR / "services" / "theme" / "DisplayColor.qml",
            SHELL_DIR / "services" / "ThemeService.qml",
            SHELL_DIR / "services" / "theme" / "ColorExtractionService.qml",
            SHELL_DIR / "services" / "theme" / "IconThemeService.qml",
            SHELL_DIR / "services" / "surfaces" / "HotCorners.qml",
            SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml",
            SHELL_DIR / "plugins" / "wallpaper" / "WallpaperService.qml",
            SHELL_DIR / "plugins" / "wallpaper" / "WallpaperPage.qml",
            SHELL_DIR / "plugins" / "settings" / "pages" / "ThemePage.qml",
            SHELL_DIR / "services" / "surfaces" / "ShortcutMap.qml",
            SHELL_DIR / "plugins" / "settings" / "pages" / "ShellPage.qml",
        ]
        for path in files:
            content = path.read_text(encoding="utf-8")
            for forbidden in ("NiriConfigService", "NiriSetupPrompt", "NiriActionNames", "/niri/scripts/", "/niri/effects.kdl"):
                self.assertNotIn(forbidden, content, f"{path.name} still references {forbidden}")

    def test_umbriel_root_config_plugin_discovered_and_template_present(self):
        comps = discover_compositors()
        self.assertIn("niri", comps)
        self.assertIn("umbriel", comps)
        self.assertEqual(comps["umbriel"].config_relpath, "umbriel/config.toml")
        self.assertEqual(comps["umbriel"].outputs_cmd, ("umbriel", "outputs", "--json"))
        self.assertTrue((REPO_ROOT / "plugins" / "theme" / "umbriel.toml").is_file())

    def test_compositor_engine_facts_declared_in_config_root_manifests(self):
        comps = discover_compositors()
        self.assertEqual(comps["niri"].outputs_cmd, ("niri", "msg", "outputs"))
        self.assertTrue(comps["niri"].main)
        self.assertEqual(comps["niri"].start_cmd, "niri-session")
        self.assertEqual(comps["niri"].capabilities, ("super-key-a11y",))
        self.assertEqual(comps["umbriel"].outputs_cmd, ("umbriel", "outputs", "--json"))
        self.assertFalse(comps["umbriel"].main)
        self.assertEqual(comps["umbriel"].start_cmd, "umbriel")
        self.assertEqual(comps["umbriel"].capabilities, ())
        self.assertIsNone(comps["mango"].outputs_cmd)
        self.assertFalse(comps["mango"].main)
        self.assertEqual(comps["mango"].start_cmd, "mango")
        self.assertEqual(comps["mango"].capabilities, ())


class TestUmbrielModelBehavior(unittest.TestCase):
    """Behavior checks for UmbrielModel.js, Toml.js, and CompositorModel.js."""

    def test_umbriel_snapshot_translation_and_action_requests(self):
        data = _run_node_eval(
            [SHELL_DIR / "plugins" / "umbriel" / "UmbrielModel.js"],
            """
            const ids = newIds();
            const outs = outputs(ids, [{
                name: "DP-1", make: "LG", model: "27GL", serial: "123",
                enabled: true, focused: true, powered: true,
                position: { x: 0, y: 0 }, logical_size: { width: 2560, height: 1440 },
                scale: 1.25, transform: "90",
                modes: [{ width: 2560, height: 1440, refresh_mhz: 144000, current: true, preferred: true }],
                adaptive_sync: true
            }]);
            const ws = workspaces(ids, [{
                id: "DP-1:1", index: 1, name: "WEB", named: true, output: "DP-1",
                active: true, focused: true, urgent: false, focused_window: "win-a", layout: "scrolling", window_count: 1
            }]);
            const wins = windows(ids, [{
                id: "win-a", title: "Firefox", app_id: "firefox", pid: 4242,
                workspace: "DP-1:1", output: "DP-1", active: true, floating: false,
                visible: true, column: 0, row: 0, x: 100, y: 50, w: 1200, h: 900,
                fullscreen: false, maximized: false, minimized: false
            }], 10000);
            const focusReqs = actionRequests(ids, { Action: { FocusWindow: { id: wins[0].id } } }, {
                workspaceRef: () => ({ workspace: 1, output: "DP-1" }),
                focusedWindowKey: () => "win-a"
            });
            const wsReqs = actionRequests(ids, { Action: { FocusWorkspace: { reference: { Id: ws[0].id } } } }, {
                workspaceRef: id => id === ws[0].id ? { workspace: 1, output: "DP-1" } : null,
                focusedWindowKey: () => "win-a"
            });
            const dpmsReqs = actionRequests(ids, { Action: { PowerOffMonitors: {} } }, {
                workspaceRef: () => null, focusedWindowKey: () => null
            });
            console.log(JSON.stringify({ outs, ws, wins, focusReqs, wsReqs, dpmsReqs }));
            """,
        )
        self.assertEqual(data["outs"]["DP-1"]["logical"]["transform"], "_90")
        self.assertTrue(data["outs"]["DP-1"]["vrr_enabled"])
        self.assertEqual(data["ws"][0]["name"], "WEB")
        self.assertEqual(data["ws"][0]["output"], "DP-1")
        self.assertEqual(data["wins"][0]["app_id"], "firefox")
        self.assertEqual(data["wins"][0]["layout"]["pos_in_scrolling_layout"], [1, 1])
        self.assertEqual(data["focusReqs"], [{"cmd": "action", "action": "window-focus", "window": "win-a"}])
        self.assertEqual(data["wsReqs"], [{"cmd": "action", "action": "workspace-switch", "workspace": 1, "output": "DP-1"}])
        self.assertEqual(data["dpmsReqs"], [{"cmd": "action", "action": "dpms-off"}])

    def test_umbriel_supports_minimize(self):
        driver = (SHELL_DIR / "plugins" / "umbriel" / "Driver.qml").read_text(encoding="utf-8")
        self.assertIn("readonly property bool supportsMinimize: true", driver)
        self.assertIn('action: "window-minimize"', driver)
        data = _run_node_eval(
            [SHELL_DIR / "plugins" / "umbriel" / "UmbrielModel.js"],
            """
            const ids = newIds();
            windows(ids, [{ id: "win-m", title: "Term", app_id: "kitty" }], 1);
            const reqs = actionRequests(ids, { Action: { MinimizeWindow: { id: 1 } } }, { rin: true });
            console.log(JSON.stringify({ reqs }));
            """,
        )
        self.assertEqual(data["reqs"], [{"cmd": "action", "action": "window-minimize", "window": "win-m"}])

    def test_umbriel_toml_and_shortcut_entries(self):
        data = _run_node_eval(
            [
                SHELL_DIR / "commons" / "Toml.js",
                SHELL_DIR / "plugins" / "umbriel" / "UmbrielModel.js",
            ],
            """
            const mainToml = (
                '[include]\\nfiles = ["binds.toml"]\\n' +
                '[general]\\nmod_key = "Alt"\\n'
            );
            const bindsToml = (
                '[keybinds]\\n' +
                '# Session\\n' +
                '"Mod+Tab" = { action = "overview-toggle", repeat = false }\\n' +
                '"Mod+R" = "spawn ~/.config/nyxuri/scripts/shell-action.sh launcher"\\n' +
                '"Mod+Return" = "spawn:kitty"\\n'
            );
            const parsed = parse(mainToml);
            const entries = shortcutEntries([bindsToml]);
            console.log(JSON.stringify({ modKey: parsed.general.mod_key, includes: parsed.include.files, entries }));
            """,
        )
        self.assertEqual(data["modKey"], "Alt")
        self.assertEqual(data["includes"], ["binds.toml"])
        self.assertEqual(len(data["entries"]), 3)
        self.assertEqual(data["entries"][0], {"key": "Mod+Tab", "category": "Session", "name": "Umbriel overview"})
        self.assertEqual(data["entries"][1]["name"], "Launcher")
        self.assertEqual(data["entries"][2]["name"], "Terminal")

    def test_compositor_model_fullscreen_and_sorting(self):
        data = _run_node_eval(
            [SHELL_DIR / "commons" / "lib" / "CompositorModel.js"],
            """
            const outs = { "DP-1": { logical: { x: 0, y: 0, width: 1920, height: 1080, scale: 1 } } };
            const wsMap = { 1: { id: 1, idx: 1, output: "DP-1", isActive: true } };
            const w1 = enrichWindow({ id: 2, app_id: "kitty", workspace_id: 1, is_focused: false, is_fullscreen: false, layout: { pos_in_scrolling_layout: [2, 1] } });
            const w2 = enrichWindow({ id: 1, app_id: "firefox", workspace_id: 1, is_focused: true, is_fullscreen: true, layout: { pos_in_scrolling_layout: [1, 1] } });
            const sorted = sortWindowsByLayout([w1, w2], wsMap, outs);
            const fs = fullscreenToplevelOnScreen(sorted, wsMap, "DP-1");
            const snap = outputSnapshot(outs);
            console.log(JSON.stringify({ ids: sorted.map(w => w.id), fs, snap }));
            """,
        )
        self.assertEqual(data["ids"], [1, 2])
        self.assertTrue(data["fs"])
        self.assertTrue(data["snap"][0]["enabled"])


if __name__ == "__main__":
    unittest.main()
