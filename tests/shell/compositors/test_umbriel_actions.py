import json
import shutil
import subprocess
import tomllib
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"


def read(path: str) -> str:
    return (SHELL / path).read_text(encoding="utf-8")


def run_node(script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    text = (SHELL / "plugins" / "umbriel" / "UmbrielModel.js").read_text(encoding="utf-8")
    source = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
    )
    result = subprocess.run([node, "-e", source + "\n" + script], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


class TestUmbrielActionRequests(unittest.TestCase):
    def test_overview_modes_and_spread_actions(self):
        result = run_node(
            """
function req(name, args) {
    return actionRequests({}, {Action: {[name]: args ?? {}}}, {focusedWindowKey: () => null});
}
console.log(JSON.stringify({
    toggle: req("ToggleOverview"),
    toggleSpread: req("ToggleOverview", {mode: "spread"}),
    openWorkspaces: req("OpenOverview", {mode: "workspaces"}),
    close: req("CloseOverview"),
    nativeToggle: req("ToggleSpreadOverview"),
    nativeOpen: req("OpenSpreadOverview")
}));
""",
        )
        self.assertEqual(result["toggle"], [{"cmd": "action", "action": "overview-toggle"}])
        self.assertEqual(result["toggleSpread"], [{"cmd": "action", "action": "overview-toggle", "mode": "spread"}])
        self.assertEqual(result["openWorkspaces"], [{"cmd": "action", "action": "overview-open", "mode": "workspaces"}])
        self.assertEqual(result["close"], [{"cmd": "action", "action": "overview-close"}])
        self.assertEqual(result["nativeToggle"], [{"cmd": "action", "action": "overview-toggle", "mode": "spread"}])
        self.assertEqual(result["nativeOpen"], [{"cmd": "action", "action": "overview-open", "mode": "spread"}])

    def test_tab_layout_scratchpad_output_and_screencast_actions(self):
        result = run_node(
            """
function req(name, args) {
    return actionRequests({}, {Action: {[name]: args ?? {}}}, {focusedWindowKey: () => null});
}
console.log(JSON.stringify({
    tabFocus: req("FocusTab", {index: 2}),
    tabFocusMissing: req("FocusTab"),
    tabNext: req("FocusTabNext"),
    tabPrev: req("FocusTabPrevious"),
    tabMoveNext: req("MoveTabNext"),
    tabMovePrev: req("MoveTabPrevious"),
    tabBar: req("ToggleTabBar"),
    displayTabbed: req("SetColumnDisplay", {display: "tabbed"}),
    displayInvalid: req("SetColumnDisplay", {display: "bogus"}),
    layoutToggle: req("ToggleWorkspaceLayout"),
    layoutCycle: req("SetWorkspaceLayout", {layout: "toggle", cycle: ["scrolling", "master"]}),
    scratchCycle: req("ScratchpadWindowCycle", {scratchpad: "terminal"}),
    outNext: req("FocusOutputNext"),
    castClear: req("ScreencastClear"),
    castOut: req("ScreencastSetOutput", {output: "DP-1"}),
    castWin: req("ScreencastSetWindow", {id: "w1"}),
    labelTab: _humanize("column-focus-tab 3"),
    labelSpread: _humanize("overview-toggle spread"),
    labelSpaced: _humanize("scratchpad-window-cycle terminal")
}));
""",
        )
        self.assertEqual(result["tabFocus"], [{"cmd": "action", "action": "column-focus-tab", "index": 2}])
        self.assertEqual(result["tabFocusMissing"], [])
        self.assertEqual(result["tabNext"], [{"cmd": "action", "action": "column-focus-tab-next"}])
        self.assertEqual(result["tabPrev"], [{"cmd": "action", "action": "column-focus-tab-previous"}])
        self.assertEqual(result["tabMoveNext"], [{"cmd": "action", "action": "column-move-tab-next"}])
        self.assertEqual(result["tabMovePrev"], [{"cmd": "action", "action": "column-move-tab-previous"}])
        self.assertEqual(result["tabBar"], [{"cmd": "action", "action": "column-toggle-tab-bar"}])
        self.assertEqual(result["displayTabbed"], [{"cmd": "action", "action": "column-set-display", "display": "tabbed"}])
        self.assertEqual(result["displayInvalid"], [])
        self.assertEqual(result["layoutToggle"], [{"cmd": "action", "action": "workspace-set-layout", "layout": "toggle"}])
        self.assertEqual(result["layoutCycle"], [{"cmd": "action", "action": "workspace-set-layout", "layout": "toggle", "cycle": ["scrolling", "master"]}])
        self.assertEqual(result["scratchCycle"], [{"cmd": "action", "action": "scratchpad-window-cycle", "scratchpad": "terminal"}])
        self.assertEqual(result["outNext"], [{"cmd": "action", "action": "output-focus-next"}])
        self.assertEqual(result["castClear"], [{"cmd": "action", "action": "screencast-clear"}])
        self.assertEqual(result["castOut"], [{"cmd": "action", "action": "screencast-set-output", "output": "DP-1"}])
        self.assertEqual(result["castWin"], [{"cmd": "action", "action": "screencast-set-window", "window": "w1"}])
        self.assertEqual(result["labelTab"], "Tab 3")
        self.assertEqual(result["labelSpread"], "Umbriel window spread")
        self.assertEqual(result["labelSpaced"], "Cycle scratchpad windows terminal")

    def test_binds_toml_has_new_actions_without_duplicates(self):
        raw = (REPO_ROOT / "plugins" / "umbriel" / "binds.toml").read_text(encoding="utf-8")
        data = tomllib.loads(raw)
        binds = data["keybinds"]
        self.assertEqual(binds["Mod+Alt+Escape"]["action"], "screencast-clear")
        self.assertEqual(binds["Mod+Shift+Grave"]["action"], "scratchpad-window-cycle terminal")
        self.assertEqual(binds["Mod+Shift+Z"]["action"], "column-focus-tab-previous")
        self.assertEqual(binds["Mod+Shift+C"]["action"], "column-focus-tab-next")
        self.assertEqual(binds["Mod+Shift+G"]["action"], "column-toggle-tab-bar")
        self.assertEqual(binds["Mod+Shift+L"]["action"], "workspace-set-layout toggle")

    def test_spread_hot_corner_is_capability_gated(self):
        sidebars = read("plugins/sidebars/SidebarAppearanceSection.qml")
        self.assertIn("if (CompositorDriver.supportsSpreadOverview)", sidebars)
        self.assertIn('"value": "spread"', sidebars)

        facade = read("services/CompositorDriver.qml")
        self.assertIn("supportsSpreadOverview", facade)
        self.assertIn("function toggleSpreadOverview()", facade)
        self.assertIn("function openSpreadOverview()", facade)

        shell_qml = read("shell.qml")
        self.assertIn('if (action === "spread")', shell_qml)
        self.assertIn("CompositorDriver.toggleSpreadOverview()", shell_qml)

        cfg = read("services/PersonalizationConfig.qml")
        self.assertIn('"spread"', cfg)


if __name__ == "__main__":
    unittest.main()
