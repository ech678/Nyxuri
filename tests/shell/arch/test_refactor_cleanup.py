import ast
import os
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class DeadCodeRemoved(unittest.TestCase):
    """Dead-code cleanup: these files had zero consumers, no qmldir/manifest
    entry, and no script reference; they were replaced by live implementations
    (DashboardSidebarContent, WallpaperTransitionSurface, SystemMonitorService)."""

    FILES = (
        "commons/RecordingState.js",
        "plugins/sidebars/dashboard/InfoView.qml",
        "plugins/wallpaper/ProfileWallpaper.qml",
        "services/ResourceUsage.qml",
    )

    def test_dead_files_are_gone(self):
        for relative in self.FILES:
            self.assertFalse(os.path.exists(os.path.join(SHELL, relative)), relative + " is dead code")


class UptimeSingleSource(unittest.TestCase):
    """Uptime is owned by SystemIdentityService (lease-driven); DateTime must
    not poll /proc/uptime on its own and the clock popup leases the field."""

    def test_datetime_has_no_uptime_poller(self):
        content = read("services/DateTime.qml")
        self.assertNotIn("/proc/uptime", content)
        self.assertNotIn("FileView", content)
        self.assertNotIn("uptimeTimer", content)
        self.assertNotIn("property string uptime:", content)

    def test_system_identity_owns_uptime(self):
        content = read("services/system/SystemIdentityService.qml")
        self.assertIn("readonly property string uptimeText:", content)
        self.assertIn("readonly property string uptimeCompactText:", content)
        self.assertIn("function formatUptimeCompact(", content)
        self.assertIn("_uptimeConsumers", content)

    def test_clock_popup_leases_uptime(self):
        content = read("plugins/bar/widgets/system/ClockWidgetPopup.qml")
        self.assertIn('SystemIdentityService.setUptimeConsumer("bar.clock-popup"', content)
        self.assertIn("SystemIdentityService.uptimeCompactText", content)
        self.assertNotIn("DateTime.uptime", content)

    def test_only_system_identity_reads_proc_uptime(self):
        readers = []
        for root, dirs, files in os.walk(SHELL):
            dirs[:] = [d for d in dirs if d not in ("vendor", "references", "archive")]
            for name in files:
                if not name.endswith((".qml", ".js")):
                    continue
                path = os.path.join(root, name)
                with open(path, "r", encoding="utf-8", errors="replace") as handle:
                    if "/proc/uptime" in handle.read():
                        readers.append(os.path.relpath(path, SHELL))
        self.assertEqual(readers, [os.path.join("services", "system", "SystemIdentityService.qml")])


class LegacyCompatRemoved(unittest.TestCase):

    def test_timer_state_has_no_drawer_migration(self):
        content = read("services/shell/TimerState.qml")
        for token in ("legacyFilePath", "legacyText", "legacyReader", "loadLegacy", "maybeAdoptLegacy", "nyxuri-info-drawer.json"):
            self.assertNotIn(token, content)
        self.assertIn('nyxuri-timer.json', content)

    def test_dock_model_drops_retired_option_aliases(self):
        content = read("plugins/dock/DockModel.js")
        for token in ("Legacy option mappings", "rawOptions.autoHide", "rawOptions.surfaceStyle"):
            self.assertNotIn(token, content)

    def test_system_card_state_has_no_v1_v2_migration(self):
        content = read("commons/cards/SystemCardState.js")
        for token in ("legacyWallpaper", "version >= 4", "raw.column * 160", "raw.row * 168"):
            self.assertNotIn(token, content)

    def test_bar_hover_pill_has_no_retired_background_props(self):
        content = read("plugins/bar/common/BarHoverPill.qml")
        self.assertNotIn("property color pillColor", content)
        self.assertNotIn("property color hoverColor", content)
        self.assertNotIn("Legacy background props", content)

    def test_clipboard_has_no_compat_constant(self):
        content = read("services/input/ClipboardService.qml")
        self.assertNotIn("Retained compatibility constants", content)
        self.assertNotIn("property string commandName", content)

    def test_niri_legacy_wrappers_are_gone(self):
        for relative in ("scripts/system/manage-niri-effects.sh",
                         "scripts/theme/write-niri-cursor-config.sh",
                         "services/weather/WeatherMath.js",
                         "services/input/ClipboardParser.js",
                         "services/PersonalizationNormalize.js"):
            exists = os.path.exists(os.path.join(SHELL, relative))
            if relative.endswith(("WeatherMath.js", "ClipboardParser.js", "PersonalizationNormalize.js")):
                self.assertTrue(exists, relative + " must exist")
            else:
                self.assertFalse(exists, relative + " is retired")
        niri = read("scripts/system/niri_config.py")
        self.assertNotIn("def legacy(", niri)
        self.assertNotIn("'qs', '-c', 'clavis'", niri)

    def test_extracted_libraries_are_the_single_sources(self):
        self.assertIn('import "WeatherMath.js" as WeatherMath', read("services/weather/WeatherBackend.qml"))
        self.assertIn('import "../../services/input/ClipboardParser.js" as ClipboardParser', read("plugins/clipboard/ClipboardWindow.qml"))
        self.assertIn('import "PersonalizationNormalize.js" as Normalize', read("services/PersonalizationConfig.qml"))


class DeadImportsRemoved(unittest.TestCase):

    DIRS = ("nyxuri/deploy", "nyxuri/tui", "shell/scripts/dev")
    SKIP_PARTS = {"references", "vendor", "__pycache__", ".git", ".agents", "node_modules", "build"}

    @staticmethod
    def _module(path):
        parts = list(path.relative_to(REPO_ROOT_PATH).with_suffix("").parts)
        if parts[-1] == "__init__":
            parts = parts[:-1]
        return ".".join(parts)

    def _targets(self):
        targets = {}
        for relative in self.DIRS:
            for path in sorted((REPO_ROOT_PATH / relative).rglob("*.py")):
                rel = path.relative_to(REPO_ROOT_PATH)
                if path.name == "__init__.py" or self.SKIP_PARTS & set(rel.parts):
                    continue
                targets[self._module(path)] = path
        return targets

    @staticmethod
    def _imports(path):
        tree = ast.parse(path.read_text(encoding="utf-8"))
        imported = []
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    if alias.name != "*":
                        imported.append((alias.asname or alias.name.split(".")[0], node.lineno))
            elif isinstance(node, ast.ImportFrom):
                for alias in node.names:
                    if alias.name != "*":
                        imported.append((alias.asname or alias.name, node.lineno))
        used = {node.id for node in ast.walk(tree)
                if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Load)}
        exported = set()
        for node in tree.body:
            if isinstance(node, ast.Assign) and any(
                    isinstance(target, ast.Name) and target.id == "__all__"
                    for target in node.targets):
                if isinstance(node.value, (ast.List, ast.Tuple)):
                    exported = {
                        element.value for element in node.value.elts
                        if isinstance(element, ast.Constant) and isinstance(element.value, str)
                    }
        return imported, used, exported

    def _reexports(self, modules):
        hints = {module.rsplit(".", 1)[0] or module for module in modules}
        from_imports = {}
        module_aliases = {}
        for root, dirs, files in os.walk(REPO_ROOT_PATH):
            dirs[:] = [name for name in dirs if name not in self.SKIP_PARTS]
            for filename in files:
                if not filename.endswith(".py"):
                    continue
                path = Path(root) / filename
                text = path.read_text(encoding="utf-8")
                if not any(hint in text for hint in hints):
                    continue
                try:
                    tree = ast.parse(text)
                except SyntaxError:
                    continue
                for node in ast.walk(tree):
                    if isinstance(node, ast.ImportFrom):
                        if node.level:
                            continue
                        module = node.module or ""
                        if module in modules:
                            for alias in node.names:
                                from_imports.setdefault(module, set()).add(alias.name)
                        for alias in node.names:
                            candidate = f"{module}.{alias.name}" if module else alias.name
                            if candidate in modules:
                                module_aliases.setdefault(path, []).append(
                                    (alias.asname or alias.name, candidate))
                    elif isinstance(node, ast.Import):
                        for alias in node.names:
                            if alias.name in modules:
                                module_aliases.setdefault(path, []).append(
                                    (alias.asname or alias.name.split(".")[0], alias.name))
        attribute_imports = {}
        for path, pairs in module_aliases.items():
            tree = ast.parse(path.read_text(encoding="utf-8"))
            for node in ast.walk(tree):
                if isinstance(node, ast.Attribute) and isinstance(node.value, ast.Name):
                    for alias_name, module in pairs:
                        if node.value.id == alias_name:
                            attribute_imports.setdefault(module, set()).add(node.attr)
        return from_imports, attribute_imports

    def test_cleaned_modules_keep_no_unused_imports(self):
        targets = self._targets()
        self.assertGreater(len(targets), 20)
        pending = {}
        for module, path in targets.items():
            imported, used, exported = self._imports(path)
            candidates = [(name, lineno) for name, lineno in imported
                          if name != "annotations" and name not in used and name not in exported]
            if candidates:
                pending[module] = (path, candidates)
        from_imports, attribute_imports = self._reexports(set(pending))
        unused = []
        for module, (path, candidates) in pending.items():
            reexported = from_imports.get(module, set()) | attribute_imports.get(module, set())
            for name, lineno in candidates:
                if name in reexported:
                    continue
                unused.append(f"{path.relative_to(REPO_ROOT_PATH)}:{lineno} {name}")
        self.assertEqual(unused, [], "dead imports accumulated in cleaned modules")


if __name__ == "__main__":
    unittest.main()
