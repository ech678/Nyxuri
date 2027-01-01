"""Shell ROADMAP milestone architecture contracts (P2..R11).

Split from the former TestShellManagement ledger: these tests assert the
milestone architecture frozen in shell/ROADMAP.md, not runtime switching.
"""


import glob
import io
import os
import re
import shutil
import signal
import sys
import time
import tomllib
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch, MagicMock

from nyxuri.state.store import active_shell, custom_shell_bin, set_shell
from tests.utils import REPO_ROOT, SHELL_DIR, TempEnv
# Imports consolidated from the dissolved bugfix ledger.
import contextlib
import subprocess
from pathlib import Path
from tests.shell._pc import read_personalization
from tests.shell.bar._bar import bar_file







class TestShellContractsR(unittest.TestCase):
    def test_r2_pruned_optional_features_contract(self):
        """R2-02 Contract: Cava, Lyrics, WeatherMap, and WindowPreview completely abandoned.

        Ensures 0 imports of deleted plugins and safe zero-overhead stubs in consumers.
        """
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Scanned QML/JS files have zero imports of abandoned native plugins or modules
        forbidden_patterns = [
            "Clavis.Cava",
            "Clavis.WeatherMap",
            "Clavis.Lyrics",
            "Clavis.WindowPreview",
            "qs.plugins.map",
        ]
        for root_path, dirs, files in os.walk(shell_dir):
            if root_path == shell_dir:
                dirs[:] = [entry for entry in dirs if entry not in ("references", "tests", "build")]
            for file in files:
                if file.endswith((".qml", ".js")):
                    full_p = os.path.join(root_path, file)
                    with open(full_p, "r", encoding="utf-8") as f:
                        content = f.read()
                    for pattern in forbidden_patterns:
                        self.assertNotIn(
                            pattern,
                            content,
                            f"Forbidden pruned feature reference '{pattern}' found in {os.path.relpath(full_p, shell_dir)}"
                        )

        # 2. Deleted plugin directories are physically removed
        deleted_dirs = [
            os.path.join(shell_dir, "native", "plugin", "cava"),
            os.path.join(shell_dir, "native", "plugin", "lyrics"),
            os.path.join(shell_dir, "native", "plugin", "weathermap"),
            os.path.join(shell_dir, "native", "plugin", "windowpreview"),
            os.path.join(shell_dir, "plugins", "map"),
            os.path.join(shell_dir, "native", "tools", "window-preview"),
        ]
        for d in deleted_dirs:
            self.assertFalse(os.path.exists(d), f"Pruned directory still exists: {d}")

        # 3. AudioSpectrum is physically deleted (R4-C-02)
        asp_file = os.path.join(shell_dir, "services", "AudioSpectrum.qml")
        self.assertFalse(os.path.exists(asp_file))

        # 4. WindowPreviewService is physically deleted (R4-C-02)
        wps_file = os.path.join(shell_dir, "services", "WindowPreviewService.qml")
        self.assertFalse(os.path.exists(wps_file))

        # 5. WeatherMapBridge is physically deleted (R10): zero consumers, the
        # "not supported" stub answered no real call site
        wmb_file = os.path.join(shell_dir, "plugins", "settings", "WeatherMapBridge.qml")
        self.assertFalse(os.path.exists(wmb_file))

        # 6. Native directory and build files are completely eliminated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "native")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "CMakeLists.txt")))

    def test_r2_startup_closure_and_lazy_hosts(self):
        """R2-01 Contract: Startup closure and lazy loading of heavy hosts.

        KM4: lazy loading is slot-driven — shell.qml instantiates zero units
        by name; the slot host owns one Loader per UnitCatalog row keyed by
        StateProjection (plugin-model.md §6).
        """
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. shell.qml is the microkernel host: no unit instantiated by name.
        app_file = os.path.join(shell_dir, "shell.qml")
        with open(app_file, "r", encoding="utf-8") as f:
            app_content = f.read()
        for unit_component in ("LauncherHost {", "Lock {", "SessionHost {", "SettingsHost {",
                               "Island {", "RegionSelector {", "SidebarHostWindow {",
                               "WallpaperBackground {", "NotificationPopupHost {",
                               "DesktopCardHost {", "Bar {", "DockHost {"):
            self.assertNotIn(unit_component, app_content,
                             f"unit must not be instantiated by name in shell.qml: {unit_component}")
        self.assertIn("ShellRoot {", app_content)

        # 2. Slot loading: data-driven Loaders over the catalog, gated by the
        # ledger projection.
        slot_file = os.path.join(shell_dir, "shell.qml")
        with open(slot_file, "r", encoding="utf-8") as f:
            slot_content = f.read()
        self.assertIn("Repeater", slot_content)
        self.assertIn("Loader", slot_content)
        self.assertIn("StateProjection.isEnabled", slot_content)
        self.assertIn("PluginRegistry.units", slot_content)

        # 2b. DesktopCardHost gates its own windows on configured cards;
        # slot loading stays pure existence.
        dch_file = os.path.join(shell_dir, "plugins", "desktopcards", "DesktopCardHost.qml")
        with open(dch_file, "r", encoding="utf-8") as f:
            dch_content = f.read()
        self.assertIn("SystemCardService.desktopCardIds.length > 0", dch_content)

        # 3. ShellStartupService stages and lifecycle tracking
        self.assertIn("ShellStartupService.recordCoreReady()", app_content)
        self.assertIn("ShellStartupService.recordFirstFrame()", app_content)
        self.assertIn("ShellStartupService.recordIpcReady()", app_content)

        # 4. AppShell exposes shell IpcHandler
        self.assertIn("target: \"shell\"", app_content)
        self.assertIn("function stage(): string", app_content)
        self.assertIn("function isReady(): bool", app_content)
        self.assertIn("function status(): string", app_content)

        # 5. RegionSelector gated by RegionSelectionService.active
        reg_file = os.path.join(shell_dir, "plugins", "regionselector", "RegionSelector.qml")
        with open(reg_file, "r", encoding="utf-8") as f:
            reg_content = f.read()
        self.assertIn("active: RegionSelectionService.active", reg_content)

        sb_file = os.path.join(shell_dir, "plugins", "sidebars", "SidebarHostWindow.qml")
        with open(sb_file, "r", encoding="utf-8") as f:
            sb_content = f.read()
        self.assertIn("root.anySidebarOpen || root.anyPanelPresented()", sb_content)
        self.assertNotIn("dashboardSidebar.panelPresented", sb_content)
        self.assertNotIn("quickSettingsSidebar.panelPresented", sb_content)

        # 8. DynamicIsland exists and registers on gateway
        ks_file = bar_file("DynamicIsland.qml")
        with open(ks_file, "r", encoding="utf-8") as f:
            ks_content = f.read()
        self.assertIn('ActionGateway.registerHost("islandHost", root, "shell.bar")', ks_content)

        # 9. ShellStartupService defines valid stages
        sss_file = os.path.join(shell_dir, "services", "ShellStartupService.qml")
        with open(sss_file, "r", encoding="utf-8") as f:
            sss_content = f.read()
        self.assertIn("readonly property string stageInit: \"INIT\"", sss_content)
        self.assertIn("readonly property string stageFirstFrame: \"FIRST_FRAME\"", sss_content)
        self.assertIn("readonly property string stageReady: \"READY\"", sss_content)
        self.assertIn("readonly property string stageIpcReady: \"IPC_READY\"", sss_content)
        self.assertIn("readonly property string stageFailed: \"FAILED\"", sss_content)

        # 10. Runner nyxuri-shell supports --stage, --status, and updated check-ready
        runner_file = os.path.join(shell_dir, "nyxuri-shell")
        with open(runner_file, "r", encoding="utf-8") as f:
            runner_content = f.read()
        self.assertIn("--stage", runner_content)
        self.assertIn("--status", runner_content)
        self.assertIn("ipc call shell isReady", runner_content)

        # 11. ClockWidget defines time rendering
        clock_file = bar_file("ClockWidget.qml")
        with open(clock_file, "r", encoding="utf-8") as f:
            clock_content = f.read()
        self.assertIn("DateTime.time", clock_content)

    def test_r11_font_and_i18n_startup_dedup_contract(self):
        """Font and locale singletons own their one cold-start initialization."""
        repo_root = str(REPO_ROOT)
        app_content = Path(repo_root, "shell", "shell.qml").read_text(encoding="utf-8")
        font_content = Path(repo_root, "shell", "services", "theme", "FontService.qml").read_text(encoding="utf-8")
        i18n_content = Path(repo_root, "shell", "services", "I18nService.qml").read_text(encoding="utf-8")

        # The microkernel host must not queue these services a second time;
        # each singleton owns its own completion initializer.
        self.assertNotIn('scheduleBackground("fonts"', app_content)
        self.assertNotIn('scheduleBackground("i18n"', app_content)
        # The settings-only font model joins the shared queue; rendering
        # families remain synchronous (behavior covered by test_font_startup).
        self.assertIn('Component.onCompleted: ShellStartupService.scheduleBackground("font-options"', font_content)
        self.assertIn("Component.onCompleted: initialize()", i18n_content)
        self.assertEqual(font_content.count("Component.onCompleted"), 1)
        self.assertEqual(i18n_content.count("Component.onCompleted"), 1)

        # The markers are operational logs used by the container startup probe
        # to count real invocations without exposing a test-only QML property.
        self.assertIn("[FontService] refresh", font_content)
        self.assertIn("[I18nService] initialize language=", i18n_content)

    def test_r2_lifecycle_exit_sigterm_and_crash_recovery(self):
        """R2-03 Contract: SIGTERM exit bounding, early crash detection, and rollback safety."""
        from unittest.mock import MagicMock, patch
        from nyxuri.host.shell import wait_shell_ready, stop_shell_process, hot_switch_shell

        # 1. Early crash detection in wait_shell_ready: exits immediately if proc.poll() is not None
        mock_dead_proc = MagicMock()
        mock_dead_proc.poll.return_value = 1  # Process crashed with exit code 1
        t_start = time.time()
        ready = wait_shell_ready("nyxuri-shell", mock_dead_proc, "/bin/false", timeout=3.5)
        elapsed = time.time() - t_start
        self.assertFalse(ready)
        self.assertLess(elapsed, 0.5, "wait_shell_ready must exit immediately on process death without waiting for 3.5s timeout")

        # 2. stop_shell_process terminates within bounded timeout
        with patch("os.kill") as mock_kill, patch("subprocess.run"):
            # First call sends SIGTERM, then check loop raises ProcessLookupError
            mock_kill.side_effect = [None, ProcessLookupError]
            ok = stop_shell_process("nyxuri-shell", 12345, "/fake/nyxuri-shell", timeout=2.5)
            self.assertTrue(ok)
            mock_kill.assert_any_call(12345, signal.SIGTERM)

        # 3. Crash recovery rolls back ledger and restores old shell (strictly isolated)
        with TempEnv(), \
             patch("nyxuri.host.shell.ensure_compositor_gateway_scripts"), \
             patch("nyxuri.host.shell.capture_active_theme_state", return_value=("dark", None)), \
             patch("nyxuri.host.shell.handoff_theme_state") as mock_handoff, \
             patch("nyxuri.host.shell.write_startup_record"), \
             patch("nyxuri.host.shell.probe_running_shells", return_value=[("noctalia", 1111)]), \
             patch("nyxuri.host.shell.stop_all_shell_instances", return_value=True), \
             patch("nyxuri.host.shell.stop_shell_process", return_value=True), \
             patch("nyxuri.host.shell.spawn_shell") as mock_spawn, \
             patch("nyxuri.host.shell.wait_shell_ready") as mock_wait, \
             patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}):
            # Target shell fails to become ready; rollback restores noctalia
            mock_crashed = MagicMock()
            mock_crashed.poll.return_value = 1
            mock_restored = MagicMock()
            mock_spawn.side_effect = [mock_crashed, mock_restored]
            mock_wait.side_effect = [False, True]
            ok, msg = hot_switch_shell("nyxuri-shell", "/bin/sh")
            self.assertFalse(ok)
            self.assertIn("failed readiness probe", msg)
            self.assertEqual(active_shell(), "noctalia")
            mock_handoff.assert_called_once()

    def test_r3_brand_paths_and_toml_i18n_contracts(self):
        """R3 Contract: Brand convergence, nyxuri namespace, and TOML translation dictionaries."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Obsolete 26,000-line XML .ts files are completely purged from git
        ts_zh = os.path.join(shell_dir, "commons", "i18n", "clavis_zh_CN.ts")
        ts_en = os.path.join(shell_dir, "commons", "i18n", "clavis_en_US.ts")
        self.assertFalse(os.path.exists(ts_zh), f"Obsolete XML ts file must not exist: {ts_zh}")
        self.assertFalse(os.path.exists(ts_en), f"Obsolete XML ts file must not exist: {ts_en}")

        # 2. Modern clean TOML translation dictionaries exist
        toml_zh = os.path.join(shell_dir, "commons", "i18n", "zh_CN.toml")
        toml_en = os.path.join(shell_dir, "commons", "i18n", "en_US.toml")
        self.assertTrue(os.path.isfile(toml_zh), f"zh_CN.toml must exist: {toml_zh}")
        self.assertTrue(os.path.isfile(toml_en), f"en_US.toml must exist: {toml_en}")

        # 3. Translation compiler script exists and is executable
        compile_script = os.path.join(shell_dir, "scripts", "dev", "compile-i18n.py")
        self.assertTrue(os.path.isfile(compile_script))
        self.assertTrue(os.access(compile_script, os.X_OK))

        # 4. Paths.qml defaults configHome to nyxuri namespace
        paths_file = os.path.join(shell_dir, "services", "Paths.qml")
        with open(paths_file, "r", encoding="utf-8") as f:
            paths_content = f.read()
        self.assertIn('xdgConfigHome + "/nyxuri"', paths_content)
        self.assertIn('NYXURI_SHELL_CONFIG_HOME', paths_content)

        # 5. nyxuri_paths.py and nyxuri-paths.sh exist and default to nyxuri
        py_paths = os.path.join(shell_dir, "scripts", "lib", "nyxuri_paths.py")
        sh_paths = os.path.join(shell_dir, "scripts", "lib", "nyxuri-paths.sh")
        self.assertTrue(os.path.isfile(py_paths))
        self.assertTrue(os.path.isfile(sh_paths))
        with open(py_paths, "r", encoding="utf-8") as f:
            py_content = f.read()
        self.assertIn('config / "nyxuri"', py_content)

        # 6. vendor/kdl has no __pycache__ or .pyc tracked in git
        import subprocess
        tracked_vendor = subprocess.run(
            ["git", "ls-files", os.path.join(shell_dir, "scripts", "system", "vendor", "kdl")],
            capture_output=True, text=True, check=True
        ).stdout
        self.assertNotIn(".pyc", tracked_vendor)
        self.assertNotIn("__pycache__", tracked_vendor)

        # 7. i18n scanner captures qsTranslate contexts and correctly localizes settings
        from pathlib import Path
        import importlib.util
        spec = importlib.util.spec_from_file_location("compile_i18n", compile_script)
        compile_i18n = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(compile_i18n)
        contexts = compile_i18n.scan_source_strings(Path(shell_dir))
        self.assertIn("ControlCenterWindow", contexts)

        # S0-2: the route/anchor vocabulary lives in the plugin manifest, not
        # in qsTranslate literals. The translation bridge (SpotlightCatalog ->
        # I18n.tr(title, context)) must resolve every manifest settings entry
        # from its context section or the default dictionary.
        with open(os.path.join(shell_dir, "plugins", "settings", "manifest.toml"), "rb") as f:
            manifest = tomllib.load(f)
        with open(toml_zh, "rb") as f:
            zh = tomllib.load(f)
        default_strings = {k for k, v in zh.items() if isinstance(v, str)}
        unresolved = []
        for entry in manifest["settings"]:
            context_table = zh.get(entry["context"], {})
            if not isinstance(context_table, dict):
                context_table = {}
            for field in ("title", "description"):
                source_string = str(entry.get(field, ""))
                if not source_string:
                    continue
                if source_string not in context_table and source_string not in default_strings:
                    unresolved.append(f"{entry['id']}.{field}: {source_string!r}")
        self.assertEqual(unresolved, [],
                         f"manifest settings strings missing from zh_CN.toml: {unresolved}")

        # generate_ts still emits the window strings under their context.
        ts_zh_output = compile_i18n.generate_ts(Path(toml_zh), "zh_CN", contexts)
        self.assertIn("<name>ControlCenterWindow</name>", ts_zh_output)
        self.assertIn("<source>Settings</source>", ts_zh_output)

    def test_r4_architecture_and_lifecycle_contracts(self):
        """R4 Contract: Four-layer boundaries, shared purity, cross-domain isolation, and lifecycle separation."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Architecture matrix contract document exists
        matrix_file = os.path.join(repo_root, "llms-wiki", "shell", "architecture-matrix.md")
        self.assertTrue(os.path.isfile(matrix_file), f"architecture-matrix.md must exist: {matrix_file}")
        with open(matrix_file, "r", encoding="utf-8") as f:
            matrix_content = f.read()
        self.assertIn("app/", matrix_content)
        self.assertIn("plugins/", matrix_content)
        self.assertIn("shared/", matrix_content)
        self.assertIn("native/", matrix_content)

        # 2. Pure-display layer (commons/ui) is completely pure (zero side-effects, zero forbidden imports)
        pure_dirs = [os.path.join(shell_dir, d) for d in ("commons", "ui")]
        for root_dir, _, files in [e for d in pure_dirs for e in os.walk(d)]:
            for file in files:
                if file.endswith(".qml"):
                    full_p = os.path.join(root_dir, file)
                    with open(full_p, "r", encoding="utf-8") as f:
                        qml_text = f.read()
                    self.assertNotIn("import qs.app", qml_text, f"{file} in commons/ui must not import qs.app")
                    self.assertNotIn("import qs.modules", qml_text, f"{file} in commons/ui must not import qs.modules")
                    self.assertNotIn("import Quickshell.Io", qml_text, f"{file} in commons/ui must not import Quickshell.Io")
                    self.assertNotIn("import Clavis.", qml_text, f"{file} in commons/ui must not import Clavis native plugins")
                    self.assertNotIn("Process {", qml_text, f"{file} in commons/ui must not define Process")
                    self.assertNotIn("FileView {", qml_text, f"{file} in commons/ui must not define FileView")
                    self.assertNotIn("Quickshell.execDetached", qml_text, f"{file} in commons/ui must not call execDetached")

        # 3. Cross-domain module imports removed / decoupled
        launcher_file = os.path.join(shell_dir, "plugins", "launcher", "LauncherWindow.qml")
        with open(launcher_file, "r", encoding="utf-8") as f:
            launcher_content = f.read()
            self.assertNotIn("import qs.plugins.settings", launcher_content, "LauncherWindow must not import settings")
            self.assertNotIn("LocationPicker", launcher_content, "LauncherWindow must not instantiate LocationPicker")
            self.assertNotIn("locationPickerLoader", launcher_content, "LauncherWindow must not retain locationPickerLoader")

        dashboard_file = os.path.join(shell_dir, "plugins", "sidebars", "dashboard", "DashboardSidebar.qml")
        with open(dashboard_file, "r", encoding="utf-8") as f:
            sidebar_content = f.read()
            # P2: DashboardSidebar severs static import of wallpaper, using dynamic Loader
            self.assertNotIn('import "../../wallpaper"', sidebar_content, "DashboardSidebar must not statically import wallpaper")
            self.assertNotIn('import "../../settings"', sidebar_content, "DashboardSidebar must not import the settings aggregator")
            self.assertIn("import qs.services", sidebar_content, "DashboardSidebar needs app services for FilePickerWindow")
            self.assertNotIn("import qs.plugins.bar.island", sidebar_content, "DashboardSidebar must not import island")
            self.assertNotIn("import qs.plugins.launcher", sidebar_content, "DashboardSidebar must not import launcher")
            self.assertNotIn("import qs.plugins.bar", sidebar_content, "DashboardSidebar must not import bar")

        storage_card = os.path.join(shell_dir, "commons", "cards", "SystemStorageCard.qml")
        with open(storage_card, "r", encoding="utf-8") as f:
            storage_content = f.read()
            self.assertNotIn("import qs.plugins.settings", storage_content, "SystemStorageCard must not import settings")
            self.assertNotIn("PopupInputRegionService", storage_content, "SystemStorageCard must receive inputRegionService by injection")
            self.assertIn("inputRegionService: root.inputRegionService", storage_content)

        network_card = os.path.join(shell_dir, "commons", "cards", "SystemNetworkCard.qml")
        with open(network_card, "r", encoding="utf-8") as f:
            network_content = f.read()
            self.assertNotIn("import qs.plugins.settings", network_content, "SystemNetworkCard must not import settings")
            self.assertNotIn("PopupInputRegionService", network_content, "SystemNetworkCard must receive inputRegionService by injection")
            self.assertIn("inputRegionService: root.inputRegionService", network_content)
        card_path = os.path.join(shell_dir, "services", "cards", "SystemCardContent.qml")
        with open(card_path, "r", encoding="utf-8") as f:
            self.assertIn("inputRegionService: PopupInputRegionService", f.read())

        notif_host = os.path.join(shell_dir, "plugins", "notifications", "NotificationPopupHost.qml")
        with open(notif_host, "r", encoding="utf-8") as f:
            self.assertNotIn("import qs.plugins.bar.island.notifications", f.read(), "NotificationPopupHost must not import island")

        # Island notifications directory must be removed to avoid duplication
        island_notif_dir = os.path.join(shell_dir, "plugins", "bar", "island", "notifications")
        self.assertFalse(os.path.exists(island_notif_dir), "island/notifications directory must be removed to avoid duplication")

        # 4. SplitMenuButton is in ui/ as a pure UI control
        split_btn = os.path.join(shell_dir, "ui", "SplitMenuButton.qml")
        self.assertTrue(os.path.isfile(split_btn), "SplitMenuButton must exist in ui/")
        with open(split_btn, "r", encoding="utf-8") as f:
            btn_content = f.read()
            self.assertNotIn("import qs.services", btn_content, "ui/SplitMenuButton must be pure")

        # 5. NotificationContent is in services/
        notif_content = os.path.join(shell_dir, "services", "surfaces", "NotificationContent.qml")
        self.assertTrue(os.path.isfile(notif_content), "NotificationContent must exist in services/")
        for name in ("SystemCardContent.qml", "SystemWeatherCard.qml"):
            self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "cards", name)),
                            f"{name} must live in services/cards/")
            self.assertFalse(os.path.exists(os.path.join(shell_dir, "services", name)),
                             f"{name} must not remain flat in services/")
        for rel in ("plugins/desktopcards/DesktopCard.qml",
                    "plugins/desktopcards/DesktopCardHost.qml"):
            with open(os.path.join(shell_dir, rel), "r", encoding="utf-8") as f:
                self.assertIn("import qs.services.cards", f.read(),
                              f"{rel} must import qs.services.cards for SystemCardContent")

        # 6. Static audit tool passes with zero violations across entire tree
        import subprocess
        audit_res = subprocess.run(
            [sys.executable, os.path.join(shell_dir, "scripts", "dev", "audit-lifecycle.py"), "--check", "--scope", "all"],
            capture_output=True, text=True, check=True
        )
        self.assertIn("lifecycle-audit: clean", audit_res.stdout)

    def test_r4c_domain_reorganization_contract(self):
        """R4-C Contract: Domain reorganization — services live in their functional domains."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. The hand-frozen tree-inventory snapshot is retired; the tree is answered by git + architecture-matrix.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "wiki")), "shell/wiki must stay dissolved")
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "scripts", "dev", "generate-tree-inventory.py")))

        # 2. Assert single-module services relocated into their functional domains / shared services
        migrated_services = [
            "plugins/launcher/FileSearchService.qml",
            "plugins/launcher/SpotlightSearchService.qml",
            # SpotlightToolService.qml was retired when heavy external launcher tools were removed.
            "services/media/MediaPalette.qml",
            "plugins/sidebars/quicksettings/QuickToggleConfig.qml",
            "services/shell/TodoService.qml",
        ]
        for rel in migrated_services:
            target_file = os.path.join(shell_dir, rel)
            self.assertTrue(os.path.isfile(target_file), f"Migrated service missing in domain: {target_file}")

        # KM4.5: systemcards demolished — its stateful network history singleton is a
        # genuine app-layer service and lives in app/services (not a duplicate).
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "net", "NetworkInterfaceHistoryService.qml")),
                        "NetworkInterfaceHistoryService must live in app/services after KM4.5")

        # 3. Assert old app/services/ locations no longer exist (excluding shared services)
        old_service_names = [
            "FileSearchService.qml",
            "SpotlightToolService.qml",
            "TrayService.qml",
            "QuickToggleConfig.qml",
            "AutostartService.qml",
            "DisplayConfigService.qml",
        ]
        for name in old_service_names:
            old_file = os.path.join(shell_dir, "services", name)
            self.assertFalse(os.path.exists(old_file), f"Old service duplicate must not exist in app/services: {old_file}")

        # RecordingService/AudioRecordingService are live QML services again
        # (island recording face); they have no app-layer counterpart and are
        # owned by the shell services domain, not this retired-duplicate list.
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "media", "RecordingService.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "media", "AudioRecordingService.qml")))

        # 4. Redundant forwarders and duplicate wrappers physically deleted
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "bar", "island", "tools", "ToolsBackend.qml")),
                         "Redundant ToolsBackend.qml must be deleted")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "settings", "SplitMenuButton.qml")),
                         "Duplicate settings/SplitMenuButton.qml must be deleted")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "settings", "backend")),
                         "Empty settings/backend directory must not exist")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "native", "tools")),
                         "Empty native/tools directory must not exist")

        # 5. Static lifecycle audit passes clean with zero violations
        import subprocess
        audit_res = subprocess.run(
            [sys.executable, os.path.join(shell_dir, "scripts", "dev", "audit-lifecycle.py"), "--check", "--scope", "all"],
            capture_output=True, text=True, check=True
        )
        self.assertIn("lifecycle-audit: clean", audit_res.stdout)

    def test_r4c_naming_codex_and_dead_stub_elimination(self):
        """R4-C-02 Contract: Full library naming codex unified and dead code/stubs eliminated."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Island lyrics directory and files physically deleted
        lyrics_dir = os.path.join(shell_dir, "plugins", "bar", "island", "lyrics")
        self.assertFalse(os.path.exists(lyrics_dir), "Island lyrics directory must be deleted")

        # 2. Dock preview fake capture image physically deleted
        dock_preview_dir = os.path.join(shell_dir, "plugins", "dock", "preview")
        self.assertFalse(os.path.exists(dock_preview_dir), "Dock preview directory must be deleted")

        # 3. Deprecated Cava template stays deleted; the Tera asset tree is
        # fully replaced by the Noctalia-syntax builtin registry (P4).
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "assets", "matugen")),
                         "the retired matugen Tera asset tree must stay deleted")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "commons", "assets", "templates", "cava-colors.ini")),
                         "cava-colors.ini template must stay deleted")
        with open(os.path.join(shell_dir, "commons", "assets", "templates", "config.toml"), "r", encoding="utf-8") as f:
            registry_content = f.read()
        self.assertNotIn("cava-colors.ini", registry_content)
        self.assertNotIn("yazi", registry_content)

        # 4. AudioSpectrum and WindowPreviewService stubs deleted
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "services", "AudioSpectrum.qml")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "services", "WindowPreviewService.qml")))

        # 5. Service singletons renamed to *Service.qml and bare nouns eliminated
        services_dir = os.path.join(shell_dir, "services")
        renamed_services = {
            "media/VolumeService.qml": "Volume.qml",
            "system/BrightnessService.qml": "Brightness.qml",
            "DateTime.qml": "TimeService.qml",
            "WeatherService.qml": "WeatherPlugin.qml",
            "NotificationService.qml": "NotificationManager.qml",
            "media/MediaService.qml": "MediaManager.qml",
        }
        for new_name, old_name in renamed_services.items():
            self.assertTrue(os.path.isfile(os.path.join(services_dir, new_name)), f"{new_name} must exist")
            self.assertFalse(os.path.exists(os.path.join(services_dir, old_name)), f"Old {old_name} must not exist")

        # 7. JS tools 100% PascalCase.js
        calendar_layout = os.path.join(shell_dir, "plugins", "sidebars", "dashboard", "infotools", "CalendarLayout.js")
        self.assertTrue(os.path.isfile(calendar_layout))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "sidebars", "dashboard", "infotools", "calendar_layout.js")))

        pascal_case_re = re.compile(r"^[A-Z][a-zA-Z0-9]*\.js$")
        for root_dir, dirs, files in os.walk(shell_dir):
            if any(part in root_dir for part in ["native", "references", "build"]):
                continue
            for f in files:
                if f.endswith(".js"):
                    self.assertTrue(pascal_case_re.match(f), f"JS file must be PascalCase.js: {os.path.join(root_dir, f)}")

        # 8. CLI scripts unified to kebab-case
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "scripts", "dev", "compile-i18n.py")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "scripts", "dev", "compile_i18n.py")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "lock", "lock-snapshot.sh")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "scripts", "capture", "lock_snapshot.sh")))

        theme_scripts = [
            "generate-matugen-colors.sh",
            "generate-matugen-previews.sh",
            "list-cursor-icon-themes.sh",
            "manage-matugen-templates.sh",
            "matugen-registry.jq",
        ]
        for s in theme_scripts:
            self.assertTrue(os.path.isfile(os.path.join(shell_dir, "scripts", "theme", s)), f"{s} must exist")
            old_s = s.replace("-", "_")
            self.assertFalse(os.path.exists(os.path.join(shell_dir, "scripts", "theme", old_s)), f"Old {old_s} must not exist")
        # P4: the shell-side system writer is liquidated; nyxuri theme is the
        # single system-level writer.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "scripts", "theme", "set-system-color-scheme.sh")))

    def test_r4c_app_global_boundary_convergence(self):
        """R4-C-02a Contract: app/ global boundary convergence and domain state containment."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")
        services_dir = os.path.join(shell_dir, "services")

        # 1. Assert domain-specific and shared files migrated appropriately
        migrated_services = [
            "plugins/wallpaper/WallpaperService.qml",
            "plugins/wallpaper/WallpaperSceneService.qml",
            "plugins/wallpaper/WallpaperPaletteSession.qml",
            "plugins/desktopcards/DesktopPresentationService.qml",
            "services/shell/SystemCardDragSession.qml",
            "commons/cards/SystemCardDragState.js",
            "services/shell/TimerState.qml",
            "plugins/sidebars/dashboard/infotools/InfoDrawerState.qml",
        ]
        for rel in migrated_services:
            target_file = os.path.join(shell_dir, rel)
            self.assertTrue(os.path.isfile(target_file), f"Migrated service missing in domain: {target_file}")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "wallpaper", "AwwwWallpaperService.qml")),
                         "AwwwWallpaperService.qml must be deleted")

        # 2. Assert old app/services/ locations no longer exist
        old_service_names = [
            "WallpaperService.qml",
            "WallpaperSceneService.qml",
            "WallpaperPaletteSession.qml",
            "AwwwWallpaperService.qml",
            "DesktopPresentationService.qml",
            "SystemCardDragState.js",
            "TimerService.qml",
            "InfoDrawerState.qml",
        ]
        for name in old_service_names:
            old_file = os.path.join(services_dir, name)
            self.assertFalse(os.path.exists(old_file), f"Old service duplicate must not exist in app/services: {old_file}")

        # 3. Assert app/ is physically dissolved after P0:
        # shell.qml is the sole host skeleton; singletons moved to services/
        # and assets moved to commons/assets/.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "app")),
                         "app/ must be physically deleted under Omarchy 5-layer architecture")

        # 5. Static lifecycle audit passes clean with zero violations
        import subprocess
        audit_res = subprocess.run(
            [sys.executable, os.path.join(shell_dir, "scripts", "dev", "audit-lifecycle.py"), "--check", "--scope", "all"],
            capture_output=True, text=True, check=True
        )
        self.assertIn("lifecycle-audit: clean", audit_res.stdout)

    def test_r4c_niri_single_runtime_entry(self):
        """R4-C-02 (S0-5 form): CompositorDriver is the sole compositor surface;
        NiriDriver is the only live file allowed to speak niri's dialect."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")
        driver_path = os.path.join(shell_dir, "plugins", "niri", "Driver.qml")
        umbriel_path = os.path.join(shell_dir, "plugins", "umbriel", "Driver.qml")
        surface_path = os.path.join(shell_dir, "services", "CompositorDriver.qml")
        self.assertTrue(os.path.isfile(driver_path), f"Niri plugin Driver.qml must exist at {driver_path}")
        self.assertTrue(os.path.isfile(umbriel_path), f"Umbriel plugin Driver.qml must exist at {umbriel_path}")
        self.assertTrue(os.path.isfile(surface_path), f"CompositorDriver.qml must exist at {surface_path}")

        with open(driver_path, "r", encoding="utf-8") as f:
            driver_content = f.read()
        with open(surface_path, "r", encoding="utf-8") as f:
            surface_content = f.read()

        # 1. Driver contract invariants: the niri dialect (socket env, argv)
        # and the IPC machinery are confined to the niri plugin.
        self.assertIn("Component.onDestruction", driver_content)
        self.assertIn("eventStreamSocket", driver_content)
        self.assertIn("requestSocket", driver_content)
        self.assertIn("fetchOutputsProcess", driver_content)
        self.assertIn("workspacesModel", driver_content)
        self.assertIn("property var outputs:", driver_content)
        self.assertIn("property var windows:", driver_content)
        self.assertIn("property string currentOutput:", driver_content)
        self.assertIn("supportsMinimize: false", driver_content)
        self.assertIn("supportsMinimizeAnimation: false", driver_content)
        self.assertIn('Quickshell.env("NIRI_SOCKET")', driver_content)
        self.assertIn("setMonitorsPower", driver_content)
        self.assertIn("quitSession", driver_content)
        self.assertIn("CompositorDriver.attachDriver(root)", driver_content)

        # 2. Surface contract: the singleton facade projects the active plugin
        # driver and carries no compositor IPC dialect of its own.
        self.assertIn("pragma Singleton", surface_content)
        self.assertIn("function attachDriver(driver)", surface_content)
        self.assertNotIn("niri msg", surface_content)
        self.assertNotIn("umbriel msg", surface_content)
        self.assertIn("readonly property bool available:", surface_content)
        self.assertIn("function quitSession()", surface_content)
        self.assertIn("function setMonitorsPower(", surface_content)

        # 2a. No file outside plugins/niri/ may reference NiriConfigBackend.
        driver_referrers = []
        for scope_dir in ["plugins", "services", "ui", "commons"]:
            target_path = os.path.join(shell_dir, scope_dir)
            for root_dir, _, files in os.walk(target_path):
                for f in files:
                    if not f.endswith((".qml", ".js")):
                        continue
                    full_path = os.path.join(root_dir, f)
                    rel = os.path.relpath(full_path, shell_dir)
                    if rel.startswith("plugins/niri/"):
                        continue
                    with open(full_path, "r", encoding="utf-8") as qml_f:
                        txt = qml_f.read()
                        if "NiriDriver" in txt or "NiriConfigService" in txt or "NiriConfigBackend" in txt:
                            driver_referrers.append(rel)
        self.assertEqual(driver_referrers, [], f"Niri driver/config must stay inside plugins/niri/: {driver_referrers}")

        # 2b. S0-5 death sentence: the NiriService name must stay dead across
        # the live tree (references/ is a read-only upstream mirror).
        stragglers = []
        for scope_dir in ["plugins", "services", "ui", "commons"]:
            target_path = os.path.join(shell_dir, scope_dir)
            for root_dir, _, files in os.walk(target_path):
                for f in files:
                    if not f.endswith((".qml", ".js")):
                        continue
                    full_path = os.path.join(root_dir, f)
                    with open(full_path, "r", encoding="utf-8") as qml_f:
                        if "NiriService" in qml_f.read():
                            stragglers.append(os.path.relpath(full_path, shell_dir))
        self.assertEqual(stragglers, [], f"NiriService must not resurface: {stragglers}")

        # 2c. niri argv literals are driver-only in QML. (The Python config
        # tools scripts/system/niri_config.py + display_preview.py are the
        # registered exception: compositor config management, not runtime.)
        argv_offenders = []
        for scope_dir in ["plugins", "services", "ui", "commons"]:
            target_path = os.path.join(shell_dir, scope_dir)
            for root_dir, _, files in os.walk(target_path):
                for f in files:
                    if not f.endswith((".qml", ".js")):
                        continue
                    full_path = os.path.join(root_dir, f)
                    rel = os.path.relpath(full_path, shell_dir)
                    if rel == "plugins/niri/Driver.qml":
                        continue
                    with open(full_path, "r", encoding="utf-8") as qml_f:
                        if '["niri"' in qml_f.read():
                            argv_offenders.append(rel)
        self.assertEqual(argv_offenders, [], f"niri argv belongs to NiriDriver only: {argv_offenders}")

        # 3. Assert zero imports of Clavis.Niri across the live layers
        violating_files = []
        for scope_dir in ["plugins", "services", "commons", "ui"]:
            target_path = os.path.join(shell_dir, scope_dir)
            for root_dir, _, files in os.walk(target_path):
                for f in files:
                    if f.endswith(".qml"):
                        full_path = os.path.join(root_dir, f)
                        with open(full_path, "r", encoding="utf-8") as qml_f:
                            content = qml_f.read()
                            if "import Clavis.Niri" in content:
                                violating_files.append(os.path.relpath(full_path, shell_dir))

        self.assertEqual(violating_files, [], f"No QML file may import Clavis.Niri: {violating_files}")

        # 4. Assert former consumers reference CompositorDriver
        consumer_samples = [
            ("shell.qml", "CompositorDriver"),
            ("plugins/dock/DockService.qml", "CompositorDriver"),
            ("plugins/bar/widgets/compositor/Workspaces.qml", "CompositorDriver"),
            ("plugins/bar/widgets/compositor/ActiveWindow.qml", "CompositorDriver"),
            ("plugins/dock/DockSurface.qml", "CompositorDriver"),
            ("services/surfaces/HotCorners.qml", "CompositorDriver"),
            ("plugins/wallpaper/WallpaperSceneService.qml", "CompositorDriver"),
        ]
        for rel_path, pattern in consumer_samples:
            target_f = os.path.join(shell_dir, rel_path)
            self.assertTrue(os.path.isfile(target_f), f"Consumer {rel_path} must exist")
            with open(target_f, "r", encoding="utf-8") as cf:
                self.assertIn(pattern, cf.read(), f"{rel_path} must reference {pattern}")

    def test_r4c_i18n_service_and_catalog_contracts(self):
        """Assert I18nService is pure QML with zero C++ imports, preserves full public API, and catalogs are valid."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")
        i18n_service_path = os.path.join(shell_dir, "services", "I18nService.qml")
        self.assertTrue(os.path.isfile(i18n_service_path), f"I18nService.qml must exist at {i18n_service_path}")

        with open(i18n_service_path, "r", encoding="utf-8") as f:
            content = f.read()

        # 1. Pure QML with zero C++ plugin imports or legacy I18nManager invocations
        self.assertNotIn("import Clavis", content)
        self.assertNotIn("I18nManager", content)

        # 2. Public API surface strictly preserved
        self.assertIn("readonly property var supportedLanguages:", content)
        self.assertIn("readonly property string language:", content)
        self.assertIn("property bool ready:", content)
        self.assertIn("property string lastError:", content)
        self.assertIn("readonly property string systemLanguage:", content)
        self.assertIn("function normalizeLanguage(lang)", content)
        self.assertIn("function preferredLanguage(languages)", content)
        self.assertIn("function setLanguage(lang)", content)
        self.assertIn("function initialize()", content)
        self.assertIn("Languages.supportedLanguages()", content)
        self.assertIn("Languages.SOURCE_LANGUAGE", content)
        with open(os.path.join(shell_dir, "commons", "i18n", "Languages.js"), "r", encoding="utf-8") as f:
            languages_content = f.read()
        self.assertIn('code: "zh_CN"', languages_content)
        self.assertIn('code: "en_US"', languages_content)

        # 3. Translation catalog zh_CN.toml exists and has core mappings
        zh_toml = os.path.join(shell_dir, "commons", "i18n", "zh_CN.toml")
        self.assertTrue(os.path.isfile(zh_toml))
        with open(zh_toml, "r", encoding="utf-8") as f:
            toml_text = f.read()
        self.assertIn('"Desktop" = "桌面"', toml_text)
        self.assertIn('"Weather" = "天气"', toml_text)

        # 4. Pure shared i18n module, Toml.js utility, and Translations.js exist with zero C++ requirement
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "commons", "i18n", "I18n.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "commons", "i18n", "Translations.js")))
        self.assertFalse(os.path.isfile(os.path.join(shell_dir, "commons", "i18n", "qmldir")),
                         "pragma Singleton resolves in qs synthetic pools; handwritten qmldir is redundant")
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "commons", "Toml.js")))

        # 5. Cleanliness: zh_CN.json and root toml.js do not exist (pure TOML single source)
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "commons", "i18n", "zh_CN.json")))
        self.assertFalse(os.path.exists(os.path.join(repo_root, "toml.js")))

        # 6. SystemCardCatalog.js has no .import and preserves raw static names for Qt.include stability
        catalog_path = os.path.join(shell_dir, "commons", "cards", "SystemCardCatalog.js")
        with open(catalog_path, "r", encoding="utf-8") as f:
            cat_code = f.read()
        self.assertNotIn(".import", cat_code)
        self.assertNotIn("I18n.tr", cat_code)
        self.assertIn('"Clock"', cat_code)

    def test_r4c_c06_domain_closure_and_single_state_source(self):
        """R4-C-06 Contract: Domain closure, single Niri state entry, pure shared tier, and roadmap completion."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. The compositor driver is the sole runtime entry for compositor
        # state & IPC (T5: plugins/niri/Driver.qml behind CompositorDriver)
        niri_service_path = os.path.join(shell_dir, "plugins", "niri", "Driver.qml")
        self.assertTrue(os.path.isfile(niri_service_path))
        with open(niri_service_path, "r", encoding="utf-8") as f:
            ns_content = f.read()
        self.assertIn("workspacesModel", ns_content)
        self.assertIn("property var outputs:", ns_content)
        self.assertIn("property var windows:", ns_content)
        self.assertIn("property string currentOutput:", ns_content)

        # 2. Units tier self-containment: expected domains exist
        units_dir = os.path.join(shell_dir, "plugins")
        expected_domains = [
            "bar", "clipboard", "desktopcards", "dock", "launcher", "lock",
            "niri", "notifications", "power", "regionselector", "settings",
            "sidebars", "umbriel", "wallpaper"
        ]
        for domain in expected_domains:
            self.assertTrue(os.path.isdir(os.path.join(units_dir, domain)), f"Domain {domain} must exist in plugins/")

        # 3. Pure-display layer (commons/ui) is strictly pure with no upward dependencies
        pure_dirs = [os.path.join(shell_dir, d) for d in ("commons", "ui")]
        for root_dir, _, files in [e for d in pure_dirs for e in os.walk(d)]:
            for file in files:
                if file.endswith(".qml") or file.endswith(".js"):
                    full_p = os.path.join(root_dir, file)
                    with open(full_p, "r", encoding="utf-8") as f:
                        code = f.read()
                    self.assertNotIn("import qs.app", code, f"{file} must not import qs.app")
                    self.assertNotIn("import qs.modules", code, f"{file} must not import qs.modules")
                    self.assertNotIn("import Clavis", code, f"{file} must not import Clavis")

    def test_r5_resource_doc_and_test_closure(self):
        """R5 Contract: Resource integrity, documentation hygiene, and categorized test runner."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. ZenPaletteRenderer and zen-palette.frag retired in Pillar 14 (Wave 1).
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "services", "surfaces", "ZenPaletteRenderer.qml")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "services", "shaders", "qsb", "zen-palette.frag.qsb")))

        # 2. Dead icons and orphaned SvgIcon.qml eliminated
        for dead_icon in ["play.svg", "pause.svg", "previous.svg", "next.svg"]:
            self.assertFalse(os.path.exists(os.path.join(shell_dir, "commons", "assets", "icons", dead_icon)))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "ui", "SvgIcon.qml")))

        self.assertTrue(os.path.isfile(os.path.join(repo_root, "llms-wiki", "shell", "references.md")))
        dev_guide = os.path.join(repo_root, "llms-wiki", "shell", "development.md")
        with open(dev_guide, "r", encoding="utf-8") as f:
            dev_text = f.read()
        self.assertNotIn("cmake -S", dev_text)
        self.assertNotIn("ctest --test-dir", dev_text)

        # 6. Categorized test runner exists
        run_tests = os.path.join(shell_dir, "scripts", "dev", "run-tests.py")
        self.assertTrue(os.path.isfile(run_tests))
        self.assertTrue(os.access(run_tests, os.X_OK))

    def test_r6_performance_and_event_loop_governance(self):
        """R6 Contract: Weather icon subtraction, MPRIS DBus mitigation, and timer zero-interval prohibition."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Weather Icon Subtraction (R6-01): 48.5MB meteocons bloat eliminated
        meteocons_dir = os.path.join(shell_dir, "commons", "assets", "icons", "weather", "meteocons")
        self.assertFalse(os.path.exists(meteocons_dir), "meteocons directory must be physically eliminated")

        # KM4.6: packaging/ executed — meteocons subtraction contract is pinned by
        # the shared MeteoIcon implementation instead of a release manifest.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "packaging", "dependencies.json")),
                         "packaging/dependencies.json must stay executed (KM4.6)")

        meteo_icon_path = os.path.join(shell_dir, "ui", "MeteoIcon.qml")
        with open(meteo_icon_path, "r", encoding="utf-8") as f:
            meteo_code = f.read()
        self.assertIn("Fonts.materialSymbolsOutlined", meteo_code)
        self.assertNotIn("Qt.labs.lottieqt", meteo_code)
        self.assertNotIn("meteoconSvg", meteo_code)

        paths_qml_path = os.path.join(shell_dir, "services", "Paths.qml")
        with open(paths_qml_path, "r", encoding="utf-8") as f:
            paths_code = f.read()
        self.assertNotIn("meteoconsDir", paths_code)

        # 2. MPRIS DBus Mitigation (R6-02): reference-counted position polling and rogue signal removal
        media_service_path = os.path.join(shell_dir, "services", "media", "MediaService.qml")
        with open(media_service_path, "r", encoding="utf-8") as f:
            ms_code = f.read()
        self.assertIn("property int positionSubscribers: 0", ms_code)
        self.assertIn("function acquirePositionTracking()", ms_code)
        self.assertIn("function releasePositionTracking()", ms_code)
        self.assertIn("root.positionSubscribers > 0", ms_code)
        self.assertNotIn("player.positionChanged()", ms_code)
        self.assertIn("onObjectRemovedPost", ms_code)

        # 3. Timer Governance & Zero-Interval Prohibition (R6-03):
        # Assert zero occurrences of `interval: 0` across shell/ QML files
        zero_interval_regex = re.compile(r"\binterval:\s*0\b")
        for root_dir, dirs, files in os.walk(shell_dir):
            if any(p in root_dir for p in ["references", ".git", "build"]):
                continue
            for fname in files:
                if fname.endswith(".qml"):
                    full_p = os.path.join(root_dir, fname)
                    with open(full_p, "r", encoding="utf-8", errors="ignore") as qf:
                        code = qf.read()
                    self.assertIsNone(
                        zero_interval_regex.search(code),
                        f"Found interval: 0 in {full_p} - must use Qt.callLater or non-zero interval",
                    )

        # TimerState stopwatch timer interval is 100ms (not 10ms)
        timer_service_path = os.path.join(shell_dir, "services", "shell", "TimerState.qml")
        with open(timer_service_path, "r", encoding="utf-8") as f:
            ts_code = f.read()
        self.assertIn("interval: 100", ts_code)
        self.assertNotIn("interval: 10\n", ts_code)

        # ClockWidget ticker lifecycle
        clock_content_path = bar_file("ClockWidget.qml")
        with open(clock_content_path, "r", encoding="utf-8") as f:
            cc_code = f.read()
        self.assertIn("Component.onDestruction", cc_code)

        # LIFE007 and LIFE008 rules exist in audit-lifecycle.py
        audit_py_path = os.path.join(shell_dir, "scripts", "dev", "audit-lifecycle.py")
        with open(audit_py_path, "r", encoding="utf-8") as f:
            audit_code = f.read()
        self.assertIn("LIFE007", audit_code)
        self.assertIn("LIFE008", audit_code)

        # Zero duplicate Component.onCompleted or Component.onDestruction across shell
        for root_dir, dirs, files in os.walk(shell_dir):
            if any(p in root_dir for p in ["references", ".git", "build"]):
                continue
            for fname in files:
                if fname.endswith(".qml"):
                    full_p = os.path.join(root_dir, fname)
                    with open(full_p, "r", encoding="utf-8", errors="ignore") as qf:
                        code = qf.read()
                    completed_count = len(re.findall(r"^[ \t]{0,4}Component\.onCompleted\s*:", code, re.MULTILINE))
                    destruction_count = len(re.findall(r"^[ \t]{0,4}Component\.onDestruction\s*:", code, re.MULTILINE))
                    self.assertLessEqual(completed_count, 1, f"Duplicate Component.onCompleted in {full_p}")
                    self.assertLessEqual(destruction_count, 1, f"Duplicate Component.onDestruction in {full_p}")

    def test_r9_feature_toggles_and_real_lifecycle(self):
        """R9 Contract: Feature toggles control physical existence, layer-shell surfaces unmount, services guard lifecycles."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Slot-driven existence: unit gates live in shell.qml keyed by the
        # ledger projection; shell.qml holds no per-unit conditionals and no
        # private config switches (plugin-model.md §6).
        app_path = os.path.join(shell_dir, "shell.qml")
        with open(app_path, "r", encoding="utf-8") as f:
            app_code = f.read()
        self.assertIn("active: ShortcutMapService.visible", app_code)
        self.assertNotIn("PersonalizationConfig.barEnabled", app_code)
        self.assertNotIn("DockService.enabled", app_code)
        # B1: the island is a bar layout part, never a ledger unit — the host
        # must not address it by unit id (its gate is layout membership,
        # pinned by the popup arbitration contract).
        self.assertNotIn('StateProjection.isEnabled("island")', app_code)
        slot_path = os.path.join(shell_dir, "shell.qml")
        with open(slot_path, "r", encoding="utf-8") as f:
            slot_code = f.read()
        self.assertIn("StateProjection.isEnabledUnit(unit.unitId)", slot_code)
        self.assertIn("StateProjection.primed && root.slotActive(modelData)", slot_code)

        # 2. Layer-shell surfaces physically unmount when disabled or inactive
        ov_path = os.path.join(shell_dir, "plugins", "wallpaper", "OverviewWallpaper.qml")
        with open(ov_path, "r", encoding="utf-8") as f:
            ov_code = f.read()
        self.assertIn("model: PersonalizationConfig.overviewEnabled ? Quickshell.screens : []", ov_code)

        dw_path = os.path.join(shell_dir, "plugins", "wallpaper", "DesktopWallpaper.qml")
        with open(dw_path, "r", encoding="utf-8") as f:
            dw_code = f.read()
        self.assertIn("model: Quickshell.screens", dw_code)
        self.assertNotIn("AwwwWallpaperService", dw_code)

        hc_path = os.path.join(shell_dir, "services", "surfaces", "HotCorners.qml")
        with open(hc_path, "r", encoding="utf-8") as f:
            hc_code = f.read()
        # Whitespace-stripped: qmlformat may re-wrap long expressions.
        hc_compact = "".join(hc_code.split())
        self.assertIn('model:PersonalizationConfig.hotCornerIds.filter(id=>(PersonalizationConfig.hotCornerActions[id]||"disabled")!=="disabled")', hc_compact)

        rs_path = os.path.join(shell_dir, "plugins", "regionselector", "RegionSelector.qml")
        with open(rs_path, "r", encoding="utf-8") as f:
            rs_code = f.read()
        self.assertIn("model: RegionSelectionService.active ? Quickshell.screens : []", rs_code)

        # 3. DockService guards work and connections when disabled
        dock_path = os.path.join(shell_dir, "plugins", "dock", "DockService.qml")
        with open(dock_path, "r", encoding="utf-8") as f:
            dock_code = f.read()
        self.assertIn("if (!root.enabled) {", dock_code)
        self.assertIn("entries.clear();", dock_code)
        self.assertIn("launchTimeout.stop();", dock_code)
        self.assertIn("target: root.enabled ? CompositorDriver : null", dock_code)
        self.assertIn("target: root.enabled ? ApplicationService : null", dock_code)
        self.assertIn("target: root.enabled ? SpotlightAppUsage : null", dock_code)

        # 4. Service lifecycle teardown hooks
        ws_path = os.path.join(shell_dir, "plugins", "wallpaper", "WallpaperSceneService.qml")
        with open(ws_path, "r", encoding="utf-8") as f:
            ws_code = f.read()
        self.assertIn("function pruneScenes()", ws_code)
        self.assertIn("target: Quickshell", ws_code)
        self.assertIn("Component.onDestruction:", ws_code)

        sb_path = os.path.join(shell_dir, "plugins", "settings", "SettingsBackend.qml")
        with open(sb_path, "r", encoding="utf-8") as f:
            sb_code = f.read()
        self.assertIn("Component.onDestruction:", sb_code)
        # S0-3a: the search state machine moved to the SettingsSearch service;
        # the backend still cancels it on teardown.
        self.assertIn("SettingsSearch.cancelSearch();", sb_code)

    def test_r10_action_gateway_and_module_autonomy(self):
        """R10 Contract: unified action boundary, domain autonomy, UI free of direct I/O.

        - ActionGateway is the sole execDetached site and documents result semantics
        - dead actionDispatched feedback signal removed
        - AppShell keeps assembly/cross-module wiring/public IPC, no domain business
        - LIFE008 registered: views carry no FileView/Process
        - theme IPC target closes the CLI->shell propagation loop
        - optional color picker degrades explicitly via its domain service
        - generated palettes live under nyxuri/ with legacy clavis read fallback
        """
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        def read(rel):
            target = os.path.join(shell_dir, rel)
            if rel == "ROADMAP.md" and not os.path.exists(target):
                target = os.path.join(repo_root, "ROADMAP.md")
            with open(target, "r", encoding="utf-8") as f:
                return f.read()

        # 1. ActionGateway: result semantics documented, dead signal removed,
        # argument shape validation in place.
        gw = read("services/ActionGateway.qml")
        self.assertNotIn("actionDispatched", gw)
        self.assertIn("dispatch accepted", gw)
        self.assertIn("Array.isArray(args)", gw)
        self.assertIn("pendingSecurePowerAction", gw)

        # 2. shell.qml: microkernel assembly + generic IPC only. Unit-owned
        # targets (lock / spotlight / power-menu / control-center / settings)
        # moved into their unit roots; the kernel's unit-changed event lands
        # on the host's `unit` target. Gateway-owned search intents delegate
        # to ActionGateway.executeIntent. Wallpaper catalog intents delegate via
        # ActionGateway.wallpaperHost without static cross-plugin coupling.
        app = read("shell.qml")
        self.assertNotIn("pendingCycleAction", app)
        self.assertNotIn("executeSearchAction", app)
        self.assertNotIn('import "plugins/wallpaper"', app)
        self.assertIn("SpotlightCatalog.actionExecutor = ActionGateway.executeIntent", app)
        self.assertIn('ActionGateway.registerIntentHandler("shortcut-map"', app)
        self.assertIn("ActionGateway.requestSidebarOpenOnScreen", app)
        self.assertNotIn('target: "lock"', app)
        self.assertNotIn('target: "spotlight"', app)
        self.assertNotIn('target: "power-menu"', app)
        self.assertNotIn('target: "control-center"', app)
        self.assertIn('target: "unit"', app)
        self.assertIn('target: "theme"', app)
        self.assertIn('ThemeService.setThemeMode(mode, true, "ipc")', app)
        self.assertIn("ThemeService.toggleThemeMode()", app)
        self.assertIn("PersonalizationConfig.themeMode;", app)

        # 2b. Unit-owned IPC surfaces live in the unit roots.
        self.assertIn('target: "lock"', read("plugins/lock/Lock.qml"))
        self.assertIn('target: "spotlight"', read("plugins/launcher/LauncherHost.qml"))
        self.assertIn('target: "power-menu"', read("plugins/power/SessionHost.qml"))
        self.assertIn('target: "control-center"', read("plugins/settings/SettingsHost.qml"))

        # 3. WallpaperService owns its catalog action surface.
        self.assertIn("function runCatalogAction", read("plugins/wallpaper/WallpaperService.qml"))
        self.assertIn('ActionGateway.registerIntentHandler("wallpaper"', read("plugins/wallpaper/WallpaperBackground.qml"))

        # 4. Theme truth closure: system scheme changes reach themeMode; the
        # generated palette lives in nyxuri/ with no legacy fallback.
        theme_svc = read("services/ThemeService.qml")
        color_svc = read("services/theme/ColorExtractionService.qml")
        self.assertIn("function toggleThemeMode", theme_svc)
        self.assertIn("onSystemThemeModeObserved", theme_svc)
        self.assertNotIn("clavis", theme_svc)
        self.assertIn('"/nyxuri/colors.json"', color_svc)
        self.assertIn('"/nyxuri/scheme-previews.json"', color_svc)
        self.assertNotIn("clavis", color_svc)
        self.assertIn("--generated-home", color_svc)
        self.assertIn("--no-previews", color_svc)
        self.assertIn("--from-modes", color_svc)
        self.assertIn("applyCachedMode", color_svc)
        self.assertNotIn("--templates", color_svc)
        self.assertIn("systemThemeModeObserved", read("services/UiPreferences.qml"))
        template_svc = read("services/theme/TemplateService.qml")
        self.assertNotIn("scheme-previews.json", template_svc)
        self.assertNotIn("clavis", template_svc)
        self.assertIn('"/nyxuri/palette-modes.json"', template_svc)
        self.assertIn("renderingForceHook", template_svc)
        self.assertIn("renderUnchanged()", template_svc)

        # 5. The generation script assembles palettes from matugen --json;
        # the Tera render path is retired.
        previews_script = read("scripts/theme/generate-matugen-previews.sh")
        self.assertIn("$generated_home/nyxuri/scheme-previews.json", previews_script)
        self.assertNotIn("$generated_home/clavis/", previews_script)
        generator = read("scripts/theme/generate-matugen-colors.sh")
        self.assertIn("--json hex", generator)
        self.assertIn("palette-modes.json", generator)
        self.assertIn("palette-cache", generator)
        self.assertIn("--from-modes", generator)
        self.assertNotIn("templates.", generator)

        # 6. LIFE008 registered with allowlist; auditor stays green.
        audit_src = read("scripts/dev/audit-lifecycle.py")
        self.assertIn("LIFE008", audit_src)
        for allowlisted in ("plugins/lock/Lock.qml", "plugins/lock/components/PreLockCapture.qml"):
            self.assertIn(allowlisted, audit_src)

        # 7. Dock context menu stays free of direct Process execution.
        popup = read("plugins/dock/DockContextMenu.qml")
        self.assertNotIn("Process {", popup)
        self.assertNotIn("property Process", popup)

        # 8. Color picker and screenshot actions route via GlobalActions / BarClickActions.
        color_code = read("plugins/bar/widgets/controls/ColorPickerWidget.qml")
        self.assertIn('widgetId: "colorPicker"', color_code)
        snip_code = read("plugins/bar/widgets/controls/ScreenSnipWidget.qml")
        self.assertIn('widgetId: "screenSnip"', snip_code)
        click_actions = read("services/bar/BarClickActions.qml")
        self.assertIn('GlobalActions.runById("color-picker"', click_actions)
        self.assertIn('GlobalActions.runById("screenshot"', click_actions)
        # 9. The deleted map stub stays deleted.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "settings", "WeatherMapBridge.qml")))

    def test_r11_shell_control_plane_and_transparency(self):
        """R11 Contract: on-demand shell control page, gated self sampling,
        allowlisted sanitized diagnostics.

        - the control plane is a real settings route, auto-listed in the nav
        - the page is a pure view: no FileView/Process/Timer of its own
        - sampling lives in the domain service behind a double gate
          (page mounted AND persisted opt-in switch, default off)
        - diagnostics are built by allowlist in pure JS, masked and truncated
        - IPC diagnostics() is a one-line delegation, no inline business
        """
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        def read(rel):
            target = os.path.join(shell_dir, rel)
            if rel == "ROADMAP.md" and not os.path.exists(target):
                target = os.path.join(repo_root, "ROADMAP.md")
            with open(target, "r", encoding="utf-8") as f:
                return f.read()

        # 1. Route registration: top-level manifest entry, nav auto-derives
        #    from it. S0-2: routes live in [[settings]] blocks; a top-level
        #    route carries no `route` parent key.
        with open(os.path.join(shell_dir, "plugins", "settings", "manifest.toml"),
                  "rb") as f:
            manifest = tomllib.load(f)
        shell_routes = [e for e in manifest["settings"]
                        if e["id"] == "shell" and "route" not in e]
        self.assertEqual(len(shell_routes), 1)
        self.assertEqual(shell_routes[0]["source"], "pages/ShellPage.qml")
        self.assertIn("control-plane", shell_routes[0]["aliases"])
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "settings", "pages", "ShellPage.qml")))

        # 2. The page is a pure view: mounting arms the sampler, unmounting
        # disarms it; no I/O primitives in the view (LIFE008 spirit).
        page = read("plugins/settings/pages/ShellPage.qml")
        self.assertIn("ShellControlService.setPageMounted(true)", page)
        self.assertIn("Component.onDestruction: ShellControlService.setPageMounted(false)", page)
        self.assertNotIn("FileView", page)
        self.assertNotIn("Process {", page)
        self.assertNotIn("Quickshell.Io", page)
        self.assertNotIn("Timer {", page)

        # 3. ShellControlService owns sampling; ShellDiagnosticsService owns host diagnostics & export.
        service = read("plugins/settings/ShellControlService.qml")
        self.assertIn("import \"pages/ShellSamplerMath.js\" as SamplerMath", service)
        self.assertIn("readonly property bool samplingActive: pageMounted && UiPreferences.controlPlaneResourceSampling",
                      service)
        self.assertIn("interval: root.sampleIntervalMs", service)
        self.assertIn('path: "/proc/self/status"', service)
        self.assertIn('path: "/proc/self/stat"', service)
        self.assertIn("Component.onDestruction:", service)

        diagnostics_service = read("services/shell/ShellDiagnosticsService.qml")
        self.assertIn("import \"ShellDiagnostics.js\" as ShellDiagnostics", diagnostics_service)
        self.assertIn("atomicWrites: true", diagnostics_service)
        self.assertIn("Component.onDestruction:", diagnostics_service)
        # External command only through the argv-array Process, never a shell
        # string and never execDetached outside the gateway.
        self.assertIn('["mkdir", "-p", root.diagnosticsDir]', diagnostics_service)
        self.assertNotIn("execDetached", diagnostics_service)
        self.assertNotIn('"sh"', diagnostics_service)
        self.assertNotIn('"bash"', diagnostics_service)

        # 4. Sampling math and diagnostics sanitization are pure JS seams.
        sampler_math = read("plugins/settings/pages/ShellSamplerMath.js")
        self.assertIn(".pragma library", sampler_math)
        self.assertNotIn("Quickshell", sampler_math)
        self.assertNotIn("XMLHttpRequest", sampler_math)
        diagnostics_js = read("services/shell/ShellDiagnostics.js")
        self.assertIn(".pragma library", diagnostics_js)
        self.assertNotIn("Quickshell", diagnostics_js)
        self.assertNotIn("XMLHttpRequest", diagnostics_js)
        self.assertIn("function sanitizeText(", diagnostics_js)
        self.assertIn("function maskHome(", diagnostics_js)
        self.assertIn('split(home).join("~")', diagnostics_js)
        self.assertIn("/home/", diagnostics_js)

        # 5. The opt-in switch is persisted and defaults to off. Session-scoped
        #    state lives in SessionState (~/.local/state), never in config.toml;
        #    UiPreferences only projects it into the settings page.
        prefs = read("services/UiPreferences.qml")
        self.assertIn(
            "property bool controlPlaneResourceSampling: SessionState.controlPlaneResourceSampling",
            prefs)
        self.assertIn("function setControlPlaneResourceSampling(", prefs)
        self.assertIn("SessionState.setControlPlaneResourceSampling(enabled)", prefs)
        state = read("services/SessionState.qml")
        self.assertIn("property bool controlPlaneResourceSampling: false", state)
        self.assertIn("function setControlPlaneResourceSampling(", state)
        self.assertIn("atomicWrites: true", state)

        # 6. Compositor reconnection is publicly visible and recoverable.
        niri = read("plugins/niri/Driver.qml")
        umbriel = read("plugins/umbriel/Driver.qml")
        self.assertIn("readonly property bool reconnecting: reconnectTimer.running", niri)
        self.assertIn("function reconnect()", niri)
        self.assertIn("readonly property bool reconnecting: reconnectTimer.running", umbriel)
        self.assertIn("function reconnect()", umbriel)

        # 7. IPC diagnostics() delegates to host-owned ShellDiagnosticsService.
        app = read("shell.qml")
        self.assertIn("function diagnostics(): string", app)
        self.assertIn("ShellDiagnosticsService.diagnosticsJson()", app)
        self.assertNotIn("JSON.stringify(ShellControlService.buildDiagnostics()", app)

        # 8. The manifest search anchors carry the new route and sections
        #    (S0-2: SearchCatalog.js retired — [[settings]] blocks with a
        #    `route` key are the searchable section truth).
        with open(os.path.join(shell_dir, "plugins", "settings", "manifest.toml"), "rb") as f:
            anchor_ids = {entry["id"] for entry in tomllib.load(f)["settings"]
                          if "route" in entry}
        for anchor in ("shell.section.modules", "shell.section.sampling",
                       "shell.section.diagnostics"):
            self.assertIn(anchor, anchor_ids)

    def test_power_menu_and_secure_suspend_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. SessionPanel actions and badges: 5 items (1~5), no hibernate
        panel_path = os.path.join(shell_dir, "plugins", "power", "SessionPanel.qml")
        with open(panel_path, "r", encoding="utf-8") as f:
            panel_content = f.read()
        self.assertIn('"action": "lock"', panel_content)
        self.assertIn('"action": "logout"', panel_content)
        self.assertIn('"action": "suspend"', panel_content)
        self.assertIn('"action": "reboot"', panel_content)
        self.assertIn('"action": "poweroff"', panel_content)
        self.assertNotIn('"action": "hibernate"', panel_content)
        self.assertIn('"key": "1"', panel_content)
        self.assertIn('"key": "5"', panel_content)
        # Digit shortcuts are derived from the model length, never hard-coded.
        self.assertIn("Qt.Key_1", panel_content)
        self.assertNotIn("Qt.Key_5", panel_content)
        self.assertIn("shortcutIndex >= actionRepeater.count", panel_content)
        self.assertIn("if (selected)", panel_content)
        self.assertNotIn("Qt.Key_L:", panel_content)
        self.assertNotIn("Qt.Key_E:", panel_content)
        self.assertNotIn("Qt.Key_U:", panel_content)
        self.assertNotIn("Qt.Key_S:", panel_content)
        self.assertNotIn("Qt.Key_H:", panel_content)

        # 2. SessionHost closes immediately before triggering action
        host_path = os.path.join(shell_dir, "plugins", "power", "SessionHost.qml")
        with open(host_path, "r", encoding="utf-8") as f:
            host_content = f.read()
        self.assertIn("root.close();", host_content)

        # 3. ActionGateway uses systemctl for power actions and requests session close
        gateway_path = os.path.join(shell_dir, "services", "ActionGateway.qml")
        with open(gateway_path, "r", encoding="utf-8") as f:
            gateway_content = f.read()
        self.assertIn('root.execute(["systemctl", action], "session:secure-power")', gateway_content)
        self.assertNotIn('["loginctl", action]', gateway_content)
        self.assertIn("root.requestSessionClose()", gateway_content)
        # Pending secure power actions expire, so a lost secured() event can
        # never fire an unrelated suspend much later.
        self.assertIn("pendingSecurePowerTimer", gateway_content)
        self.assertIn("interval: 8000", gateway_content)
        self.assertIn("pendingSecurePowerTimer.restart()", gateway_content)
        self.assertIn("pendingSecurePowerTimer.stop()", gateway_content)

        # 3.5 Idle suspend goes through the secure lock pipeline, not a direct
        # loginctl call that would suspend without locking.
        idle_path = os.path.join(shell_dir, "plugins", "power", "IdleBackend.qml")
        with open(idle_path, "r", encoding="utf-8") as f:
            idle_content = f.read()
        self.assertNotIn("loginctl", idle_content)
        self.assertNotIn("suspendProcess", idle_content)
        self.assertNotIn("sh -c", idle_content)
        self.assertIn('ActionGateway.powerAction("suspend", "idle")', idle_content)
        self.assertIn("ActionGateway.sessionLocker", idle_content)
        fade_path = os.path.join(shell_dir, "plugins", "power", "IdleFadeOverlay.qml")
        with open(fade_path, "r", encoding="utf-8") as f:
            fade_content = f.read()
        self.assertIn("fadePending", fade_content)

        # 4. Lock.qml has heartbeat timer, screensChanged listener, and uses PersonalizationConfig.lockScreenStyle
        lock_path = os.path.join(shell_dir, "plugins", "lock", "Lock.qml")
        with open(lock_path, "r", encoding="utf-8") as f:
            lock_content = f.read()
        self.assertIn("property string sessionStyle: PersonalizationConfig.lockScreenStyle", lock_content)
        self.assertIn("LockSurface {", lock_content)
        self.assertIn("id: lockFocusHeartbeat", lock_content)
        self.assertIn("signal shouldReFocus", lock_content)
        self.assertIn("onScreensChanged", lock_content)

        # 5. LockSurface does NOT gate loader on locked state (unconditional load) and has global focus re-grab
        surface_path = os.path.join(shell_dir, "plugins", "lock", "components", "LockSurface.qml")
        with open(surface_path, "r", encoding="utf-8") as f:
            surface_content = f.read()
        self.assertNotIn("active: root.lock && root.lock.locked", surface_content)
        self.assertIn("function forceFieldFocus()", surface_content)
        self.assertIn("onShouldReFocus", surface_content)

        # 6. CaelestiaLock retired in Pillar 14; DefaultLock has 500ms safety fallback timer and uninhibited focusAuth
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "lock", "CaelestiaLock.qml")))

        default_lock_path = os.path.join(shell_dir, "plugins", "lock", "components", "DefaultLock.qml")
        with open(default_lock_path, "r", encoding="utf-8") as f:
            default_lock_content = f.read()
        self.assertIn("id: safetyFallbackTimer", default_lock_content)
        self.assertIn("function forceAuthFocus()", default_lock_content)

        # 7. Niri binds.kdl contains allow-when-locked=true for Mod+L
        binds_path = os.path.join(repo_root, "plugins", "niri", "binds.kdl")
        with open(binds_path, "r", encoding="utf-8") as f:
            binds_content = f.read()
        self.assertIn('Mod+L allow-when-locked=true { spawn "~/.config/nyxuri/scripts/shell-action.sh" "lock"; }', binds_content)

        # 8. Hard shell restart is bound to Mod+Alt+R (Mod+Shift+R is niri config reload)
        self.assertIn('Mod+Alt+R repeat=false { spawn "~/.config/nyxuri/scripts/shell-action.sh" "restart"; }', binds_content)
