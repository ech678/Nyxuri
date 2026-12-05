"""Settings shell baseline: panel-style axis convergence and route metadata.

The settingsPanelStyle axis is converged to single-value ["default"], historical
"minimal" / "dashboard" configs fold to "default" through normalizedOption
fallbacks, and every settings route carries a top-level description.
"""

import re
import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def _qml_sources():
    for sub in ("app", "commons", "ui", "services", "plugins"):
        for pattern in ("*.qml", "*.js"):
            for path in (SHELL / sub).rglob(pattern):
                if "__pycache__" not in path.parts:
                    yield path


class TestPanelStyleAxisConvergence(unittest.TestCase):
    """settingsPanelStyles is a single-value axis; legacy values fold to default."""

    def _config_source(self):
        return (SHELL / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")

    def test_axis_is_default_only(self):
        source = self._config_source()
        start = source.index("readonly property var settingsPanelStyles")
        block = source[start:source.index("]", start)]
        values = re.findall(r'"value":\s*"([a-z]+)"', block)
        self.assertEqual(values, ["default"],
                         "panel-style axis must be default only")

    def test_legacy_styles_fold_to_default_on_load_and_write(self):
        source = self._config_source()
        self.assertIsNotNone(
            re.search(r'setValue\("settingsPanelStyle", normalizedOption\('
                      r'root\.settingsPanelStyles, value, "default"\)\)', source),
            "setter must keep folding unknown values to default")
        self.assertIsNotNone(
            re.search(r'root\.settingsPanelStyle = normalizedOption\('
                      r'root\.settingsPanelStyles, theme\.settingsPanelStyle,\s*"default"\)', source),
            "loader must keep folding stored legacy configs to default")

    def test_no_live_consumer_of_removed_panel_styles(self):
        offenders = [path.relative_to(REPO_ROOT)
                     for path in _qml_sources()
                     if '"minimal"' in path.read_text(encoding="utf-8")]
        self.assertEqual(offenders, [],
                         f'"minimal" panel-style value still referenced: {offenders}')
        settings_offenders = [
            path.relative_to(REPO_ROOT)
            for path in (SHELL / "plugins" / "settings").rglob("*.qml")
            if '"dashboard"' in path.read_text(encoding="utf-8")
        ]
        self.assertEqual(settings_offenders, [],
                         f'"dashboard" panel-style value still referenced: {settings_offenders}')


class TestRouteDescriptions(unittest.TestCase):
    """Every route carries a non-empty top-level description."""

    def test_every_route_has_a_nonempty_description(self):
        # S0-3a: domain pages live in their owning plugins' manifests; the
        # route set is the union of every plugin manifest's [[settings]].
        routes = []
        plugins = SHELL / "plugins"
        for domain in sorted(d.name for d in plugins.iterdir() if d.is_dir()):
            manifest = tomllib.loads((plugins / domain / "manifest.toml").read_text(encoding="utf-8"))
            routes.extend(entry for entry in manifest.get("settings", []) if "route" not in entry)
        # 45361df 定向瘦身（删除抽屉/显示/自启动/默认应用页面）与 ShortcutsPage 封存后的真实规模底线；
        # S0-2 起路由声明住 manifest.toml（[[settings]] 无 route 键 = 顶层路由）。
        self.assertGreaterEqual(len(routes), 15)
        missing = [entry["id"] for entry in routes
                   if not str(entry.get("description", "")).strip()]
        self.assertEqual(missing, [], f"routes without description: {missing}")


if __name__ == "__main__":
    unittest.main()
