import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


class ConfigStateRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_config_service_state_guards(self):
        service = self.read("services/ConfigService.qml")
        self.assertIn("readonly property int schemaVersion: 8", service)
        self.assertNotIn("ConfigMigrations", service)
        self.assertNotIn("_legacyLayoutLanes", service)
        self.assertNotIn("_runMemoryMigrations", service)
        self.assertNotIn("_overridesSchemaVersion", service)
        self.assertIn("property bool promotePending", service)
        self.assertIn("root.promotePending = false", service)
        self.assertIn("root._rebuildEffective()", service[service.index("parse error in conf.d/"):])
        self.assertFalse((SHELL / "services" / "ConfigMigrations.js").exists())
        state = self.read("services/StateProjection.qml")
        self.assertIn("root._units = {};", state)
        self.assertIn("root.primed = true;\n            root.unitsChanged();", state)
        dock = self.read("services/shell/DockPinned.qml")
        self.assertIn("if (!Array.isArray(value))", dock)
        todo = self.read("services/shell/TodoService.qml")
        self.assertIn("loadCorrupt", todo)
        self.assertIn("if (!root.storeReady || !root.ready || root.loadCorrupt)", todo)

    def test_palette_commit_async_guards(self):
        prefs = self.read("services/PersonalizationConfig.qml")
        service = self.read("services/ConfigService.qml")
        self.assertIn("signal paletteCommitFailed(string message)", prefs)
        self.assertIn("property var _pendingPaletteCommit: null", prefs)
        self.assertIn("function _completePaletteCommit()", prefs)
        self.assertIn("root.paletteCommitFailed(root.paletteCommitError)", prefs)
        self.assertIn("signal saved", service)
        self.assertIn("signal saveFailed(string message)", service)
        self.assertIn("root.saved()", service)
        self.assertIn("root.saveFailed(root.writeError)", service)




if __name__ == "__main__":
    unittest.main()
