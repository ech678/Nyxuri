import unittest
from pathlib import Path
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


class BarRegressionTest(unittest.TestCase):
    def read(self, relative):
        full = SHELL / relative
        if full.name == "PersonalizationConfig.qml":
            return read_personalization(full)
        return full.read_text(encoding="utf-8")

    def test_active_window_uses_valid_colorizer_properties(self):
        source = (SHELL / "plugins" / "bar" / "widgets" / "ActiveWindow.qml").read_text(encoding="utf-8")
        self.assertNotIn("sourceVisible", source)
        self.assertIn("source: vertAppIcon", source)
        self.assertIn("source: horizAppIcon", source)

    def test_custom_button_uses_supported_pointer_handlers(self):
        source = (SHELL / "plugins" / "bar" / "widgets" / "CustomButton.qml").read_text(encoding="utf-8")
        self.assertNotIn("onWheeled", source)
        self.assertNotIn("onClicked:", source)
        self.assertIn("TapHandler {", source)
        self.assertIn("WheelHandler {", source)
        self.assertIn("BarWidgetActions.dispatchMouse(\"customButton\"", source)
        self.assertIn("root.wheelUpExec", source)
        self.assertIn("root.wheelDownExec", source)

    def test_bar_editor_overflow_and_multibar_ownership(self):
        overflow = self.read("plugins/bar/host/LaneOverflowHost.qml")
        self.assertIn("_hostedGroups", overflow)
        manager = self.read("plugins/bar/settings/BarManagerCard.qml")
        self.assertIn("first: barRow.index === 0", manager)
        self.assertIn("last: barRow.index === root.configs.length - 1", manager)
        editor = self.read("plugins/bar/settings/BarLiveEditorWindow.qml")
        self.assertIn("onEntryChanged", editor)
        self.assertIn("barAxes: root.barAxes", editor)
        content = self.read("plugins/bar/host/BarContent.qml")
        self.assertIn("liveAnchorProxy", content)
        self.assertIn("liveEditorSourceAnchor.mapToItem(root, 0, 0)", content)
        page = self.read("plugins/bar/settings/BarWidgetPage.qml")
        self.assertIn("barEntryZone", page)
        self.assertIn("property var barAxes", page)
        config = self.read("services/PersonalizationConfig.qml")
        self.assertIn("function withBarConfigForUid(uid, mutator)", config)
        self.assertIn("function barConfigIdForUid(uid)", config)
        self.assertIn("function barEntryByUid(uid, barId)", config)
        self.assertIn("return root.withBarConfigForUid(uid, config => {", config)

    def test_bar_reset_anchor_and_quick_toggles(self):
        config = self.read("services/PersonalizationConfig.qml")
        reset_body = config[config.index("function resetBarWidgetOverrides(uid)"):]
        reset_body = reset_body[:reset_body.index("function resetBarLanes()")]
        self.assertIn("forEachEntryRecursive", reset_body)
        style_body = config[config.index("function resetBarEntryStyle(uid)"):]
        style_body = style_body[:style_body.index("// ---- D4a bar lane entry machinery")]
        self.assertIn("forEachEntryRecursive", style_body)
        self.assertIn("if (Array.isArray(quickToggles))", config)
        bar = self.read("plugins/bar/host/BarContent.qml")
        self.assertIn("function syncLiveAnchor()", bar)
        self.assertIn("running: liveEditorLoader.active", bar)


if __name__ == "__main__":
    unittest.main()
