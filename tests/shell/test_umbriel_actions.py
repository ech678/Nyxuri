import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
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

    def test_tab_layout_and_screencast_actions(self):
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
    layoutSet: req("SetWorkspaceLayout", {layout: "master"}),
    layoutInvalid: req("SetWorkspaceLayout", {layout: "bogus"}),
    outputNext: req("FocusOutputNext"),
    outputLeft: req("FocusOutputLeft"),
    screencastClear: req("ScreencastClear"),
    followWindow: req("ScreencastFollowWindow"),
    followOutput: req("ScreencastFollowOutput"),
    followStop: req("ScreencastFollowStop"),
    setOutput: req("ScreencastSetOutput", {output: "DP-1"}),
    setWindow: req("ScreencastSetWindow", {window: "win-1"}),
    setWindowEmpty: req("ScreencastSetWindow"),
    scratchpadCycle: req("ScratchpadWindowCycle", {scratchpad: "terminal"})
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
        self.assertEqual(result["layoutSet"], [{"cmd": "action", "action": "workspace-set-layout", "layout": "master"}])
        self.assertEqual(result["layoutInvalid"], [])
        self.assertEqual(result["outputNext"], [{"cmd": "action", "action": "output-focus-next"}])
        self.assertEqual(result["outputLeft"], [{"cmd": "action", "action": "output-focus-left"}])
        self.assertEqual(result["screencastClear"], [{"cmd": "action", "action": "screencast-clear"}])
        self.assertEqual(result["followWindow"], [{"cmd": "action", "action": "screencast-follow-window"}])
        self.assertEqual(result["followOutput"], [{"cmd": "action", "action": "screencast-follow-output"}])
        self.assertEqual(result["followStop"], [{"cmd": "action", "action": "screencast-follow-stop"}])
        self.assertEqual(result["setOutput"], [{"cmd": "action", "action": "screencast-set-output", "output": "DP-1"}])
        self.assertEqual(result["setWindow"], [{"cmd": "action", "action": "screencast-set-window", "window": "win-1"}])
        self.assertEqual(result["setWindowEmpty"], [{"cmd": "action", "action": "screencast-set-window"}])
        self.assertEqual(result["scratchpadCycle"], [{"cmd": "action", "action": "scratchpad-window-cycle", "scratchpad": "terminal"}])


class TestUmbrielActionNames(unittest.TestCase):
    def test_shortcut_map_names_for_native_actions(self):
        result = run_node(
            """
console.log(JSON.stringify({
    toggle: _humanize("overview-toggle"),
    spread: _humanize("overview-toggle spread"),
    tabNext: _humanize("column-focus-tab-next"),
    tabNumber: _humanize("column-focus-tab 2"),
    tabBar: _humanize("column-toggle-tab-bar"),
    layout: _humanize("workspace-set-layout toggle"),
    screencast: _humanize("screencast-clear"),
    screencastArg: _humanize("screencast-set-output DP-1"),
    scratchpadArg: _humanize("scratchpad-toggle terminal"),
    focusOutput: _humanize("window-focus-or-output-left"),
    resetHeight: _humanize("window-set-secondary-extent 1.0"),
    existing: _humanize("focus-column-left")
}));
""",
        )
        self.assertEqual(result["toggle"], "Umbriel overview")
        self.assertEqual(result["spread"], "Umbriel window spread")
        self.assertEqual(result["tabNext"], "Next tab")
        self.assertEqual(result["tabNumber"], "Tab 2")
        self.assertEqual(result["tabBar"], "Toggle tab bar")
        self.assertEqual(result["layout"], "Next workspace layout")
        self.assertEqual(result["screencast"], "Stop screen sharing")
        self.assertEqual(result["screencastArg"], "Share output DP-1")
        self.assertEqual(result["scratchpadArg"], "Show the scratchpad terminal")
        self.assertEqual(result["focusOutput"], "Focus left or output left")
        self.assertEqual(result["resetHeight"], "Reset window height")
        self.assertEqual(result["existing"], "Focus left")


class TestUmbrielActionWiring(unittest.TestCase):
    def test_driver_and_facade_expose_spread_actions(self):
        driver = read("plugins/umbriel/Driver.qml")
        for token in (
            "function toggleSpreadOverview()",
            "function openSpreadOverview()",
            'action: "overview-toggle", mode: "spread"',
            'action: "overview-open", mode: "spread"',
        ):
            self.assertIn(token, driver)
        facade = read("services/CompositorDriver.qml")
        self.assertIn("function toggleSpreadOverview()", facade)
        self.assertIn("function openSpreadOverview()", facade)

    def test_spread_is_a_hot_corner_action(self):
        config = read("services/PersonalizationConfig.qml")
        self.assertIn('"disabled", "overview", "spread", "dashboard:info"', config)
        page = read("plugins/settings/AccountPage.qml")
        self.assertIn('"value": "spread"', page)
        self.assertIn('I18n.tr("Window spread")', page)
        shell = (REPO_ROOT / "shell" / "shell.qml").read_text(encoding="utf-8")
        self.assertIn('if (action === "spread")', shell)
        self.assertIn("CompositorDriver.toggleSpreadOverview()", shell)
        self.assertIn('"Window spread" = ', read("commons/i18n/zh_CN.toml"))

    def test_default_binds_cover_native_tab_layout_and_screencast_actions(self):
        binds = (REPO_ROOT / "plugins" / "umbriel" / "binds.toml").read_text(encoding="utf-8")
        for action in (
            "column-focus-tab-previous",
            "column-focus-tab-next",
            "column-toggle-tab-bar",
            "workspace-set-layout toggle",
            "screencast-clear",
            "scratchpad-window-cycle terminal",
        ):
            self.assertIn(f'action = "{action}"', binds)


if __name__ == "__main__":
    unittest.main()
