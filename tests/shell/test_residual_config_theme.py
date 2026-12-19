import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualConfigThemeContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_system_theme_poller_is_started_on_boot(self):
        source = read("services/UiPreferences.qml")
        completed = source[source.index("Component.onCompleted:"):]
        self.assertIn("root.startSystemThemePolling();", completed)
        ready = source[source.index("function _startSystemThemePollingIfReady"):]
        self.assertIn("themePollTimer.start();", ready)

    def test_corrupt_overrides_rebuild_degraded_config(self):
        source = read("services/ConfigService.qml")
        marker = source.index('console.warn("[ConfigService] parse error; leaving existing config untouched:"')
        catch = source[source.rindex("catch (error) {", 0, marker):source.index("root._overridesLoaded = true;", marker)]
        self.assertIn("root._overridesParsed = {};", catch)
        self.assertIn("root._overridesLoaded = true;", catch)
        self.assertIn("root._rebuildEffective();", catch)

    def test_config_origins_keep_dropin_layers_and_report_errors(self):
        source = read("services/ConfigService.qml")
        self.assertIn("root._userFileLayers = userFiles;", source)
        self.assertIn("root._userFileLayers.length > 0 ? root._userFileLayers", source)
        self.assertIn("root._dropInErrors = nextErrors;", source)
        self.assertIn("source: failure.label", source)
        self.assertIn('label: "conf.d/" + fileName', source)

    def test_theme_generation_is_independent_of_template_listing(self):
        color_source = read("services/ColorExtractionService.qml")
        start = color_source[color_source.index("function startGeneration"):color_source.index("function resumeGeneration")]
        self.assertIn("if (generateColorsProcess.running || !PersonalizationConfig.ready)", start)
        self.assertNotIn("!TemplateService.ready", start.split("{", 1)[1].split("}", 1)[0])
        icon_source = read("services/IconThemeService.qml")
        self.assertIn("root.themesDetected = false;", icon_source)
        self.assertIn("root.themeDetectionError = ", icon_source)
        self.assertIn('"Unable to detect icon themes"', icon_source)
        self.assertIn('"Unable to detect cursor themes"', icon_source)
        catalog = (SHELL / "commons" / "i18n" / "zh_CN.toml").read_text(encoding="utf-8")
        self.assertIn('"Unable to detect icon themes"', catalog)
        self.assertIn('"Unable to detect cursor themes"', catalog)


if __name__ == "__main__":
    unittest.main()
