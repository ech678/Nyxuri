import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "shell"


class ConfigStateRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_config_service_state_and_migration_guards(self):
        service = self.read("services/ConfigService.qml")
        self.assertIn("function _legacyLayoutLanes(obj)", service)
        self.assertIn("lanes: root._legacyLayoutLanes(copy)", service)
        self.assertIn("root._legacyAbsorbed = null", service)
        self.assertIn("property bool promotePending", service)
        self.assertIn("root.promotePending = false", service)
        self.assertIn("root._overridesSchemaVersion = stampMatch ? Number(stampMatch[1]) : 0", service)
        self.assertIn("root._rebuildEffective()", service[service.index("parse error in conf.d/"):])
        migrations = self.read("services/ConfigMigrations.js")
        self.assertIn("changed = false;\n    }\n    return changed;", migrations)
        state = self.read("services/StateProjection.qml")
        self.assertIn("root._units = {};", state)
        self.assertIn("root.primed = true;\n            root.unitsChanged();", state)
        dock = self.read("services/DockPinned.qml")
        self.assertIn("if (!Array.isArray(value))", dock)
        todo = self.read("plugins/sidebars/dashboard/infotools/TodoService.qml")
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
