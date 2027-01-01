import os
import unittest
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    full = os.path.join(SHELL, relative)
    if full.endswith("PersonalizationConfig.qml"):
        return read_personalization(full)
    with open(full, "r", encoding="utf-8") as handle:
        return handle.read()


class ConfigStubContracts(unittest.TestCase):
    def test_dead_stubs_removed(self):
        config = read("services/PersonalizationConfig.qml")
        self.assertNotIn("islandLayoutMigrated", config)
        self.assertNotIn("barLayoutAllowedIds", config)
        self.assertIn("root.barConfigs = root.normalizeBarConfigs(bar.configs);", config)

    def test_spotlight_grid_columns_wired(self):
        grid = read("plugins/launcher/views/AppGridView.qml")
        self.assertIn("PersonalizationConfig.spotlightGridColumns", grid)
        self.assertIn("Math.floor(width / style.appGridCellWidth)", grid)
        panel = read("plugins/launcher/components/SpotlightResultsPanel.qml")
        self.assertIn("readonly property int appGridColumns: appGridLoader.item ? appGridLoader.item.columns : root._computedAppGridColumns", panel)
        page = read("plugins/launcher/SpotlightPage.qml")
        self.assertIn("setSpotlightGridColumns", page)
        self.assertIn('I18n.tr("Grid columns")', page)
        host = read("plugins/launcher/LauncherHost.qml")
        self.assertIn("function gridState(", host)
        self.assertIn("appGridColumns", host)

    def test_hot_corner_actions_have_settings_and_dispatch(self):
        page = read("plugins/sidebars/SidebarAppearanceSection.qml")
        for token in (
            "hotCornerActionOptions",
            "hotCornerIds",
            "PersonalizationConfig.setHotCornerAction(modelData",
            'I18n.tr("Hot corners")',
        ):
            self.assertIn(token, page, "hot corner settings missing " + token)
        shell = read("shell.qml")
        self.assertIn('action === "overview"', shell)
        self.assertIn("ActionGateway.requestSidebarOpenOnScreen(target[0], target[1], screenName)", shell)
        config = read("services/PersonalizationConfig.qml")
        self.assertIn("readonly property var hotCornerActionIds", config)
        self.assertIn("function setHotCornerAction(corner, action)", config)



if __name__ == "__main__":
    unittest.main()
