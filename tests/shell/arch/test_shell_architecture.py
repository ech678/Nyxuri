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





class TestCacheFingerprint(unittest.TestCase):
    def test_source_and_executable_bytes_invalidate_even_with_restored_mtime(self):
        wrapper = (SHELL_DIR / "nyxuri-shell").read_text()
        start = wrapper.index("qml_cache_fingerprint() {")
        function = wrapper[start:wrapper.index("\n}\n", start) + 3]
        with TempEnv() as isolated:
            tree = isolated.home / "source"
            tree.mkdir()
            source = tree / "A.qml"
            source.write_text("Item { property int value: 1 }\n")
            binary = isolated.home / "qs"
            binary.write_text("#!/bin/sh\nexit 99\n")
            binary.chmod(0o755)
            env = dict(
                os.environ,
                QS_BIN=str(binary),
                NYXURI_CACHE_STRICT_HASH="1",
                PATH=str(isolated.home) + os.pathsep + os.environ["PATH"],
            )
            command = ["bash", "-c", "set -euo pipefail\nSHELL_DIR=\"$1\"\n" + function + "\nqml_cache_fingerprint", "fingerprint", str(tree)]
            def fingerprint():
                with patch("subprocess.run", wraps=subprocess.run) as run:
                    result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=10)
                self.assertEqual(run.call_args.args[0], command)
                self.assertNotIn("shell", run.call_args.kwargs)
                self.assertEqual(result.returncode, 0, result.stderr)
                return result.stdout.strip()
            first = fingerprint()
            self.assertEqual(first, fingerprint())
            timestamp = source.stat().st_mtime_ns
            source.write_text("Item { property int value: 2 }\n")
            os.utime(source, ns=(timestamp, timestamp))
            self.assertNotEqual(first, fingerprint())
            source.write_text("Item { property int value: 1 }\n")
            self.assertEqual(first, fingerprint())
            references = tree / "references"
            references.mkdir()
            reference = references / "B.qml"
            reference.write_text("Item { property int reference: 1 }\n")
            self.assertEqual(first, fingerprint())
            reference.write_text("Item { property int reference: 2 }\n")
            self.assertEqual(first, fingerprint())
            binary.write_text("#!/bin/sh\nexit 98\n")
            self.assertNotEqual(first, fingerprint())

    def test_fast_metadata_fingerprint_invalidates_on_edit_and_ignores_references(self):
        wrapper = (SHELL_DIR / "nyxuri-shell").read_text()
        start = wrapper.index("qml_cache_fingerprint() {")
        function = wrapper[start:wrapper.index("\n}\n", start) + 3]
        with TempEnv() as isolated:
            tree = isolated.home / "source"
            tree.mkdir()
            source = tree / "A.qml"
            source.write_text("Item { property int value: 1 }\n")
            binary = isolated.home / "qs"
            binary.write_text("#!/bin/sh\nexit 99\n")
            binary.chmod(0o755)
            env = dict(
                os.environ,
                QS_BIN=str(binary),
                PATH=str(isolated.home) + os.pathsep + os.environ["PATH"],
            )
            env.pop("NYXURI_CACHE_STRICT_HASH", None)
            command = ["bash", "-c", "set -euo pipefail\nSHELL_DIR=\"$1\"\n" + function + "\nqml_cache_fingerprint", "fingerprint", str(tree)]

            def fingerprint():
                result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, 0, result.stderr)
                return result.stdout.strip()

            first = fingerprint()
            self.assertEqual(first, fingerprint())
            references = tree / "references"
            references.mkdir()
            (references / "B.qml").write_text("Item { property int reference: 1 }\n")
            self.assertEqual(first, fingerprint())
            source.write_text("Item { property int value: 100 }\n")
            self.assertNotEqual(first, fingerprint())
            second = fingerprint()
            binary.write_text("#!/bin/sh\nexit 1000\n")
            self.assertNotEqual(second, fingerprint())


class TestShellManagement(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_p2_layer_structure_and_session_decoupling(self):
        import os
        repo_root = str(REPO_ROOT)
        # Verify 5-layer directories exist (P0 / Omarchy 5 layers: shell.qml, commons, ui, services, plugins)
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "app")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "shell.qml")))
        self.assertTrue(os.path.isdir(os.path.join(repo_root, "shell", "commons")))
        self.assertTrue(os.path.isdir(os.path.join(repo_root, "shell", "ui")))
        self.assertTrue(os.path.isdir(os.path.join(repo_root, "shell", "services")))
        self.assertTrue(os.path.isdir(os.path.join(repo_root, "shell", "plugins", "power")))

        # Verify ActionGateway and SessionHost exist
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "services", "ActionGateway.qml")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "plugins", "power", "SessionHost.qml")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "plugins", "power", "SessionPanel.qml")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "plugins", "power", "IdleHost.qml")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "plugins", "power", "IdleBackend.qml")))
        self.assertTrue(os.path.isfile(os.path.join(repo_root, "shell", "plugins", "power", "IdleFadeOverlay.qml")))

        # Verify old PowerMenu directory and service are completely deleted
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "Modules", "PowerMenu")))
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "Services", "PowerMenuService.qml")))

    def test_action_gateway_command_arguments(self):
        import subprocess
        from pathlib import Path
        nyxuri_shell_bin = SHELL_DIR / "nyxuri-shell"
        self.assertTrue(nyxuri_shell_bin.exists() and os.access(nyxuri_shell_bin, os.X_OK))

        # Check help output lists session and all standard actions
        res = subprocess.run([str(nyxuri_shell_bin), "--help"], capture_output=True, text=True, check=True)
        self.assertIn("--action", res.stdout)
        self.assertIn("session", res.stdout)
        self.assertIn("launcher", res.stdout)
        self.assertIn("settings", res.stdout)
        self.assertIn("wallpaper-picker", res.stdout)

    def test_p3_settings_decoupling_and_module_structure(self):
        import os
        repo_root = str(REPO_ROOT)
        settings_dir = os.path.join(repo_root, "shell", "plugins", "settings")

        # Verify plugins/settings exists and contains required host/backend
        self.assertTrue(os.path.isdir(settings_dir))
        self.assertTrue(os.path.isfile(os.path.join(settings_dir, "SettingsHost.qml")))
        self.assertTrue(os.path.isfile(os.path.join(settings_dir, "SettingsBackend.qml")))
        self.assertTrue(os.path.isfile(os.path.join(settings_dir, "ControlCenterWindow.qml")))

        # R10: the zero-consumer WeatherMapBridge stub is deleted
        self.assertFalse(os.path.exists(os.path.join(settings_dir, "WeatherMapBridge.qml")))

        # Verify old ControlCenter directory and ControlCenterService are deleted
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "Modules", "ControlCenter")))
        self.assertFalse(os.path.exists(os.path.join(repo_root, "shell", "Services", "ControlCenterService.qml")))

        # Verify no QML file under plugins/settings statically imports Clavis.WeatherMap (except backend/WeatherMapBackend.qml)
        for root_path, _, files in os.walk(settings_dir):
            for file in files:
                if file.endswith(".qml") and file != "WeatherMapBackend.qml":
                    full_path = os.path.join(root_path, file)
                    with open(full_path, "r", encoding="utf-8") as f:
                        content = f.read()
                    self.assertNotIn("import Clavis.WeatherMap", content, f"Static import Clavis.WeatherMap found in {full_path}")

        # Verify no script references deleted Modules/ControlCenter.
        # S0-2: the catalog generator itself retired with the four-piece set
        # (PluginRegistry reads manifest.toml at runtime) — it must stay gone.
        gen_script = os.path.join(repo_root, "shell", "scripts", "dev", "generate-search-catalog.py")
        self.assertFalse(os.path.exists(gen_script), "the search-catalog generator must stay retired")
        check_script = os.path.join(repo_root, "shell", "scripts", "dev", "check.sh")
        with open(check_script, "r", encoding="utf-8") as f:
            self.assertNotIn("Modules/ControlCenter", f.read())

    def test_shell_directory_hygiene_and_module_unification(self):
        import os
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Top-level clutter and legacy mother directories removed / relocated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, ".github")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, ".gitignore")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "docs")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "tools")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "core")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "native", "tools", "window-preview")))
        # KM4.6: assets/ dissolved; third-party provenance lives in the LICENSE
        # third-party appendix (verbatim texts preserved).
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "assets")),
                         "shell/assets/ must stay dissolved (KM4.6)")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "licenses")))
        with open(os.path.join(shell_dir, "LICENSE"), encoding="utf-8") as _lf:
            license_text = _lf.read()
        self.assertIn("APPENDIX: THIRD-PARTY LICENSES AND PROVENANCE", license_text)
        self.assertIn("VERBATIM LICENSE TEXT: M3Shapes-Apache-2.0.txt", license_text)
        self.assertIn("VERBATIM LICENSE TEXT: ZenBrowser-MPL-2.0.txt", license_text)
        self.assertNotIn("VERBATIM LICENSE TEXT: caelestia-shell-GPL-3.0.txt", license_text)
        self.assertNotIn("VERBATIM LICENSE TEXT: end-4-dots-hyprland-GPL-3.0.txt", license_text)
        table_section = license_text.split("-" * 78)[0]
        for ref_path in set(re.findall(r"`((?:shell|tests)/[^`\s]+)`", table_section)):
            self.assertTrue(os.path.exists(os.path.join(repo_root, ref_path)),
                            f"shell/LICENSE cites missing path: {ref_path}")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "Components")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "ui", "ThemeIcon.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "launcher", "components", "FileThemeIcon.qml")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "ui", "SvgIcon.qml")))

        # Legacy mother directories and upstream artifacts eliminated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "Common")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "Services")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "Widgets")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "install.sh")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "i18n")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "matugen")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "assets", "matugen")))
        self.assertTrue(os.path.isdir(os.path.join(shell_dir, "commons", "i18n")))
        self.assertTrue(os.path.isdir(os.path.join(shell_dir, "commons", "assets", "templates")))
        self.assertTrue(os.path.isdir(os.path.join(shell_dir, "services")))
        self.assertTrue(os.path.isdir(os.path.join(shell_dir, "ui")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "ui", "effects", "CompositorBlurRegion.qml")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "shared", "compositor")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "shared")),
                         "old shared/ layer must stay gone (S0-1)")
        self.assertTrue(os.path.isdir(os.path.join(shell_dir, "commons")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "native")))
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "CMakeLists.txt")))

        # Runner directly launches quickshell
        runner_path = os.path.join(shell_dir, "nyxuri-shell")
        with open(runner_path, "r", encoding="utf-8") as f:
            runner_txt = f.read()
        self.assertIn('exec "${QS_BIN}" -p "${SHELL_DIR}"', runner_txt)
        self.assertNotIn("NATIVE_PLUGIN_PATH", runner_txt)
        self.assertNotIn("native/fallback", runner_txt)
        self.assertNotIn("FALLBACK_QML_PATH", runner_txt)
        self.assertIn("${SHELL_DIR}/ui/shapes", runner_txt)

        # 2. Host skeleton in shell.qml; app/ physically eliminated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "app")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "shell.qml")))

        # 3. Capitalized Modules/ directory completely eliminated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "Modules")))

        # 4. Units unified under plugins/ in uniform lowercase with all functional code preserved
        # KM4.5: plugins/<domain>/ = manifest.toml + code (one domain, one directory).
        expected_units = [
            "bar", "clipboard", "desktopcards", "dock", "launcher", "lock",
            "niri", "notifications", "power", "regionselector", "settings",
            "sidebars", "umbriel", "wallpaper"
        ]
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "plugins", "map")))
        # Support modules demolished at KM4.5: no fourth tree beside the units.
        for demolished in ("filepicker", "hotcorners", "quicksettings", "systemcards"):
            self.assertFalse(
                os.path.exists(os.path.join(shell_dir, "plugins", demolished)),
                f"Demolished support module must not exist under plugins/: {demolished}"
            )
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "modules")),
                         "shell/modules/ must be gone after KM4.5 (renamed to plugins/)")
        for mod in expected_units:
            self.assertTrue(
                os.path.isdir(os.path.join(shell_dir, "plugins", mod)),
                f"Expected unit directory missing: shell/plugins/{mod}"
            )
        for mod in expected_units:
            self.assertTrue(
                os.path.isfile(os.path.join(shell_dir, "plugins", mod, "manifest.toml")),
                f"Unit blueprint missing manifest.toml: shell/plugins/{mod}"
            )
        # Assert no PascalCase/uppercase directories anywhere in plugins/ (strictly all lowercase)
        # vendor/ exempts inert upstream baselines (B0): they keep their
        # source-relative layout; the layout gate resumes once promoted (B5).
        for root_path, dirs, _ in os.walk(os.path.join(shell_dir, "plugins")):
            dirs[:] = [d for d in dirs if d != "vendor"]
            for entry in dirs:
                self.assertEqual(
                    entry, entry.lower(),
                    f"Non-lowercase directory found in units: {os.path.join(root_path, entry)}"
                )

        # 5. Zero occurrences of obsolete imports across all QML/JS files
        qs_mod_re = re.compile(r"import\s+qs\.([A-Za-z0-9_.]+)")
        for root_path, dirs, files in os.walk(shell_dir):
            if root_path == shell_dir:
                dirs[:] = [entry for entry in dirs if entry != "references"]
            # vendor/: inert upstream baselines (B0) carry their own upstream
            # import vocabulary (qs.Common / qs.modules.* etc.); the obsolete-
            # import gate resumes once a file is promoted out of vendor/ (B5).
            dirs[:] = [entry for entry in dirs if entry != "vendor"]
            for file in files:
                if file.endswith((".qml", ".js")):
                    full_path = os.path.join(root_path, file)
                    with open(full_path, "r", encoding="utf-8") as f:
                        content = f.read()
                    self.assertNotIn("qs.Modules.", content, f"Obsolete qs.Modules. import found in {full_path}")
                    self.assertNotIn("import qs.Components", content, f"Obsolete qs.Components import found in {full_path}")
                    self.assertNotIn("import qs.Common", content, f"Obsolete qs.Common import found in {full_path}")
                    self.assertNotIn("import qs.Services", content, f"Obsolete qs.Services import found in {full_path}")
                    self.assertNotIn("qs.Widgets.", content, f"Obsolete qs.Widgets. import found in {full_path}")
                    self.assertNotIn("Common/functions", content, f"Obsolete Common/functions import found in {full_path}")
                    self.assertNotIn("qs.shared.compositor", content, f"Obsolete qs.shared.compositor import found in {full_path}")
                    self.assertNotIn("qs.modules.", content, f"Obsolete qs.modules. import found in {full_path} (KM4.5 renamed to qs.plugins.)")
                    self.assertNotIn("qs.units.", content, f"Obsolete qs.units. import found in {full_path} (S0-1 renamed to qs.plugins.)")
                    self.assertNotIn("qs.shared.", content, f"Obsolete qs.shared. import found in {full_path} (S0-1 folded into qs.commons/qs.ui)")
                    self.assertNotIn("qs.app.services", content, f"Obsolete qs.app.services import found in {full_path} (S0-1 renamed to qs.services)")
                    self.assertNotIn("qs.app.cards", content, f"Obsolete qs.app.cards import found in {full_path} (S0-1 folded into qs.commons.cards)")
                    for match in qs_mod_re.finditer(content):
                        mod_path = match.group(1)
                        for seg in mod_path.split("."):
                            self.assertEqual(
                                seg, seg.lower(),
                                f"Non-lowercase qs import '{mod_path}' found in {full_path}"
                            )

    def test_p3_appshell_host_assembly_and_wheel_contract(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Base hosts exist in plugins/
        self.assertTrue(os.path.isfile(bar_file("Bar.qml")))
        self.assertTrue(os.path.isfile(bar_file("DynamicIsland.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "wallpaper", "WallpaperBackground.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "desktopcards", "DesktopCardHost.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "dock", "DockHost.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "regionselector", "RegionSelector.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "surfaces", "HotCorners.qml")))
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "plugins", "sidebars", "SidebarHostWindow.qml")))

        # 2. NotificationContent and DynamicIsland exist for native notification chain
        self.assertTrue(os.path.isfile(os.path.join(shell_dir, "services", "surfaces", "NotificationContent.qml")))
        self.assertTrue(os.path.isfile(bar_file("DynamicIsland.qml")))

        # 3. Bar components exist
        self.assertTrue(os.path.isfile(bar_file("BarContent.qml")))
        self.assertTrue(os.path.isfile(bar_file("ClockWidget.qml")))
        self.assertTrue(os.path.isfile(bar_file("BatteryIndicator.qml")))

    def test_r4c_c05_cpp_toolchain_elimination(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Native C++ source, CMake build system and native targets are completely eliminated
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "native")), "shell/native must be eliminated")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "CMakeLists.txt")), "shell/CMakeLists.txt must be eliminated")
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "build")), "shell/build must not exist")

        for qmldir in sorted((Path(shell_dir) / "plugins").rglob("qmldir")):
            with open(qmldir, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line and not line.startswith("#"):
                        self.assertTrue(
                            line.startswith("singleton "),
                            f"{qmldir} must stay a singleton-only registry: {line}")

        # 3. pure-display layer strictly contains commons/ (assets + cards + i18n + flat
        # tokens/js) and ui/ (flat controls + shapes/); nothing else.
        commons_dir = os.path.join(shell_dir, "commons")
        commons_subdirs = sorted(e for e in os.listdir(commons_dir)
                                 if os.path.isdir(os.path.join(commons_dir, e)))
        self.assertEqual(commons_subdirs, ["assets", "cards", "i18n", "lib"])
        ui_dir = os.path.join(shell_dir, "ui")
        ui_subdirs = sorted(e for e in os.listdir(ui_dir)
                            if os.path.isdir(os.path.join(ui_dir, e)))
        self.assertEqual(ui_subdirs, ["containers", "effects", "m3", "preferences", "shapes"])

        # 4. KM4.6: fallback/ executed. The M3Shapes named-module shim (pure-QML
        # stand-in for the retired external plugin) lives beside the vendored
        # shape math in ui/shapes; the dead lottieqt stub is gone.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "fallback")),
                         "shell/fallback/ must stay executed (KM4.6)")
        shapes_dir = os.path.join(shell_dir, "ui", "shapes")
        self.assertTrue(os.path.isfile(os.path.join(shapes_dir, "M3Shapes", "qmldir")))
        self.assertTrue(os.path.isfile(os.path.join(shapes_dir, "M3Shapes", "MaterialShape.qml")))
        self.assertFalse(os.path.exists(os.path.join(shapes_dir, "Qt")),
                         "the dead lottieqt stub must not be resurrected")

        # 5. nyxuri-shell launcher mounts pure fallback but does not reference native plugins
        launcher_path = os.path.join(shell_dir, "nyxuri-shell")
        with open(launcher_path, "r", encoding="utf-8") as f:
            launcher_content = f.read()
        self.assertIn("SHAPES_QML_PATH", launcher_content)
        self.assertIn("${SHELL_DIR}/ui/shapes", launcher_content)
        self.assertNotIn("NATIVE_PLUGIN_PATH", launcher_content)
        self.assertNotIn("native/fallback", launcher_content)

        # 6. KM4.6: the shell's standalone release/packaging pipeline is executed —
        # the shell ships via repo mode; gen-deps owns the repo-root packaging/ only.
        self.assertFalse(os.path.exists(os.path.join(shell_dir, "packaging")),
                         "shell/packaging/ must stay executed (KM4.6)")

        # 7. No leftover C++ formatter or C++ source files
        self.assertFalse(os.path.exists(os.path.join(shell_dir, ".clang-format")))
        cxx_exts = (".c", ".cpp", ".cc", ".cxx", ".h", ".hpp")
        cxx_files = [
            os.path.relpath(os.path.join(root, f), shell_dir)
            for root, _, files in os.walk(shell_dir)
            for f in files
            if f.endswith(cxx_exts) and "references" not in root
        ]
        self.assertEqual(cxx_files, [], f"Leftover C/C++ files found in shell/: {cxx_files}")

    def test_p3_settings_wiring_and_weather_backend_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. ActionGateway has settingsHost property and requestSettings* uses it
        gw_path = os.path.join(shell_dir, "services", "ActionGateway.qml")
        with open(gw_path, "r", encoding="utf-8") as f:
            gw_content = f.read()
        self.assertIn("readonly property var settingsHost: root._hostValues.settingsHost || null", gw_content)
        self.assertIn("root.settingsHost.toggle", gw_content)

        # 2. SettingsHost self-registers on the gateway (plugin-model.md §6):
        # the host reference exists exactly while the unit is loaded, and
        # shell.qml no longer wires it by id.
        sh_path = os.path.join(shell_dir, "plugins", "settings", "SettingsHost.qml")
        with open(sh_path, "r", encoding="utf-8") as f:
            sh_content = f.read()
        self.assertIn('ActionGateway.registerHost("settingsHost", root, "shell.settings")', sh_content)
        self.assertIn('ActionGateway.unregisterHost("settingsHost", root, "shell.settings")', sh_content)
        app_path = os.path.join(shell_dir, "shell.qml")
        with open(app_path, "r", encoding="utf-8") as f:
            app_content = f.read()
        self.assertNotIn("settingsHost =", app_content)
        self.assertIn("function toggle(pageId)", sh_content)
        self.assertIn("return false;", sh_content)
        self.assertIn("return true;", sh_content)

        # 4. Pure QML WeatherBackend provides makeForecastModel and air-quality support
        weather_backend = os.path.join(shell_dir, "services", "weather", "WeatherBackend.qml")
        with open(weather_backend, "r", encoding="utf-8") as f:
            wb_content = f.read()
        self.assertIn("makeForecastModel", wb_content)
        self.assertIn("air-quality-api.open-meteo.com", wb_content)
        self.assertIn("calculateMoonPhaseAngle", wb_content)

        # 6. nyxuri-shell wallpaper-picker action directly routes to control-center without noctalia fallback
        nyxuri_shell = os.path.join(shell_dir, "nyxuri-shell")
        with open(nyxuri_shell, "r", encoding="utf-8") as f:
            ns_content = f.read()
        self.assertNotIn("wallpaper-picker.py", ns_content)

    def test_p3_audio_level_provider_and_settings_cleanup_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Pruned Cava: Visualizer provides spectrum without Clavis.Cava
        vis_path = bar_file("VisualizerWidget.qml")
        with open(vis_path, "r", encoding="utf-8") as f:
            vis_content = f.read()
        self.assertNotIn("Clavis.Cava", vis_content)
        self.assertIn("CavaProcess {", vis_content)

        # AudioSpectrum is physically deleted (R4-C-02)
        asp_path = os.path.join(shell_dir, "services", "AudioSpectrum.qml")
        self.assertFalse(os.path.exists(asp_path))

        # 2. ControlCenterWindow cleans up child windows on destruction
        cc_window = os.path.join(shell_dir, "plugins", "settings", "ControlCenterWindow.qml")
        with open(cc_window, "r", encoding="utf-8") as f:
            cc_content = f.read()
        self.assertIn("Component.onDestruction: root.closeChildWindows()", cc_content)

        # 3. MeteoIcon uses native font symbols (R6-01: pure subtraction, no lottie)
        meteo_icon = os.path.join(shell_dir, "ui", "MeteoIcon.qml")
        with open(meteo_icon, "r", encoding="utf-8") as f:
            meteo_content = f.read()
        self.assertIn("Fonts.materialSymbolsOutlined", meteo_content)

    def test_p3_bar_and_long_wheel_input_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Retired RippleButton stays deleted after D5-5 migration to M3 primitives
        rb_path = os.path.join(shell_dir, "ui", "legacy", "RippleButton.qml")
        self.assertFalse(os.path.exists(rb_path))

        # 2. BarContent handles scroll actions with step brightness and volume
        bc_path = bar_file("BarContent.qml")
        with open(bc_path, "r", encoding="utf-8") as f:
            bc_content = f.read()
        self.assertIn("function performScrollAction", bc_content)
        self.assertIn("BrightnessService.setBrightnessForScreen", bc_content)
        self.assertIn("VolumeService.setSinkVolume", bc_content)

    def test_bar_layout_two_way_synchronization_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. D4a: barConfigs is the single lane truth; the 2-zone mirror
        # properties retired. Everything else derives from the entry arrays.
        pc_path = os.path.join(shell_dir, "services", "PersonalizationConfig.qml")
        pc_content = read_personalization(pc_path)

        # "information" was an iNiR bar style name, never a renderable widget;
        # it must not be re-seeded into the lane layout.
        self.assertNotIn('"information"', pc_content)
        self.assertIn("property var barConfigs: root.defaultBarConfigs()", pc_content)
        self.assertIn("readonly property var barLayoutLeft: PersonalizationBar.laneIds(\"left\")", pc_content)
        self.assertIn("readonly property var barLayoutEntriesLeft: root.laneEntries(\"left\")", pc_content)
        # The retired 2-zone mirrors must not come back.
        self.assertNotIn("barLeadingComponents = ", pc_content)
        self.assertNotIn("barTrailingComponents = ", pc_content)
        # Mutations go through the clone-edit-reassign helper so the derived
        # views re-evaluate off one reference change.
        self.assertIn("function withBarConfigs(mutator)", pc_content)
        self.assertIn("root.barConfigs = next", pc_content)
        self.assertIn("const source = configSection(parsed);", pc_content)
        self.assertNotIn("ConfigMigrations", pc_content)
        self.assertNotIn("resolveBarLayouts", pc_content)

        # 2. BarContent delegates 3 lanes to Repeaters (entry model)
        bc_path = bar_file("BarContent.qml")
        with open(bc_path, "r", encoding="utf-8") as f:
            bc_content = f.read()
        self.assertIn("effectiveLeftLayout", bc_content)
        self.assertIn("effectiveMiddleLayout", bc_content)
        self.assertIn("effectiveRightLayout", bc_content)
        # D4e: the host consumes the entry view of its OWN bar (multi-bar);
        # the settings-facing views stay editor-only.
        self.assertIn("filterLayout(root.barConfig ? root.barConfig.lanes.left : [])", bc_content)
        self.assertIn("widgetEntry: modelData", bc_content)
        with open(bar_file("BarCapsule.qml"), "r", encoding="utf-8") as f:
            capsule = f.read()
        self.assertIn("root.widgetSource(root.widgetName)", capsule)
        self.assertIn("BarWidgetRegistry.sourceUrl(id)", capsule)
        self.assertIn("onLoaded: root.applyContext(item, root.widgetEntry)", capsule)
        self.assertIn("item.widgetEntry = entry", capsule)

    def test_p3_notification_island_chain_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. DiNotifs embeds NotificationService actions
        surface_path = bar_file("DiNotifs.qml")
        with open(surface_path, "r", encoding="utf-8") as f:
            surface_content = f.read()
        self.assertIn("NotificationService.dismissPopup", surface_content)
        self.assertIn("NotificationService.invokeDefaultAction", surface_content)

        # 2. NotificationContent provides ListView, sanitizedBody, normalActions, dismiss
        notif_content = os.path.join(shell_dir, "services", "surfaces", "NotificationContent.qml")
        with open(notif_content, "r", encoding="utf-8") as f:
            nc_content = f.read()
        self.assertIn("StyledListView {", nc_content)
        self.assertIn("sanitizedBody()", nc_content)
        self.assertIn("root.manager.normalActions", nc_content)
        self.assertIn("root.manager.dismissPopup", nc_content)
        self.assertIn("root.manager.invokeDefaultAction", nc_content)

        # 3. NotificationService holds timeout, persistence and DND inhibition
        nm_path = os.path.join(shell_dir, "services", "NotificationService.qml")
        with open(nm_path, "r", encoding="utf-8") as f:
            nm_content = f.read()
        self.assertIn("defaultPopupTimeoutMs: PersonalizationConfig.notificationTimeoutMs", nm_content)
        self.assertIn("notifications.json", nm_content)
        self.assertIn("silent: UiPreferences.dndEnabled", nm_content)
        self.assertIn("popupInhibited:", nm_content)

        # 4. Notification history components exist in sidebar
        hist_list = os.path.join(shell_dir, "plugins", "sidebars", "dashboard", "notifications", "NotificationList.qml")
        self.assertTrue(os.path.isfile(hist_list))

    def test_island_audio_osd_startup_suppression_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")
        surface_path = bar_file("DiOsd.qml")
        with open(surface_path, "r", encoding="utf-8") as f:
            surface_content = f.read()

        # 1. DiOsd binds to di provider
        self.assertIn("di.iconForProviderId", surface_content)
        self.assertIn("di.osdValueText", surface_content)

        # 2. DynamicIsland owns the island OSD producer (B8.4): one channel
        # state, with the value/icon methods DiOsd actually calls.
        di_main_path = bar_file("DynamicIsland.qml")
        with open(di_main_path, "r", encoding="utf-8") as f:
            di_content = f.read()
        self.assertIn("GlobalStates.osdKind", di_content)
        self.assertIn("function osdValueText()", di_content)
        self.assertIn("function osdIcon()", di_content)

    def test_p3_lock_screen_and_safety_switch_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Lock screen structure: Lock.qml, DefaultLockContent, CaelestiaLock, PAM config
        lock_path = os.path.join(shell_dir, "plugins", "lock", "Lock.qml")
        with open(lock_path, "r", encoding="utf-8") as f:
            lock_content = f.read()
        self.assertIn("WlSessionLock {", lock_content)
        self.assertIn("PreLockCapture {", lock_content)
        self.assertIn("function open()", lock_content)
        self.assertIn("function isLocked()", lock_content)
        self.assertIn("password.conf", lock_content)
        # Prevent capturePending from latching forever when preLockCapture is busy,
        # and keep GlobalStates.screenLocked scoped strictly to sessionLock.locked.
        self.assertIn("const requestId = preLockCapture.capture();", lock_content)
        self.assertIn("if (requestId <= 0)", lock_content)
        self.assertLess(
            lock_content.index("activeCaptureRequestId = requestId;"),
            lock_content.index("capturePending = true;"),
        )
        self.assertIn("GlobalStates.screenLocked = locked;", lock_content)
        self.assertNotIn("GlobalStates.screenLocked = root.active;", lock_content)

        # 2. Lock cards exist
        cards_dir = os.path.join(shell_dir, "plugins", "lock", "cards")
        for card in ["NotificationCard.qml", "MediaCard.qml", "WeatherCard.qml", "SystemGrid.qml"]:
            self.assertTrue(os.path.isfile(os.path.join(cards_dir, card)), f"Lock card missing: {card}")

        # 3. Hot switch refuses to switch when screen is locked (K06 invariant)
        from nyxuri.host.shell import hot_switch_shell, is_shell_locked
        with patch("nyxuri.host.shell.preflight_shell", return_value=(True, "/usr/bin/noctalia", "")), \
             patch("nyxuri.host.shell.is_shell_locked", return_value=True), \
             patch("nyxuri.host.shell.probe_running_shells", return_value=[("nyxuri-shell", 9999)]), \
             patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}):
            ok, msg = hot_switch_shell("noctalia")
            self.assertFalse(ok)
            self.assertIn("Cannot switch shell while screen is locked", msg)

        # 4. is_shell_locked properly resolves shell_dir containing shell.qml
        from nyxuri.host import qsipc
        shell_bin = os.path.join(shell_dir, "nyxuri-shell")
        with patch("nyxuri.host.shell.qsipc.exchange", side_effect=qsipc.Fallback), \
             patch("subprocess.run") as mock_sub:
            mock_sub.return_value = MagicMock(returncode=0, stdout="true")
            self.assertTrue(is_shell_locked("nyxuri-shell", shell_bin))
            mock_sub.assert_called_once()
            args, kwargs = mock_sub.call_args
            self.assertEqual(args[0][1:], ["-p", shell_dir, "ipc", "call", "lock", "isLocked"])
            self.assertTrue(args[0][0].endswith(("qs", "qs-rs")), args[0][0])
            self.assertEqual(kwargs, {"timeout": 1.0, "capture_output": True, "text": True, "check": False})

    def test_p3_lock_screen_ime_free_password_and_recovery_contracts(self):
        """Lock screen password input bypasses the input method entirely, and a
        shell that died while locked is taken over again on restart."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")
        lock_dir = os.path.join(shell_dir, "plugins", "lock")

        # 1. The lock module must not instantiate text-input controls anywhere:
        # with QT_IM_MODULE=fcitx a focused TextInput lets fcitx5-qt raise a
        # parentless xdg_popup from the session-lock surface, which niri rejects
        # with a fatal protocol error (red dead-locker screen afterwards).
        lock_qml_files = glob.glob(os.path.join(lock_dir, "**", "*.qml"), recursive=True)
        self.assertTrue(lock_qml_files)
        for qml_path in lock_qml_files:
            with open(qml_path, "r", encoding="utf-8") as f:
                content = f.read()
            self.assertNotIn("TextInput {", content, f"IME-capable control in {qml_path}")
            self.assertNotIn("TextField {", content, f"IME-capable control in {qml_path}")
            self.assertNotIn("inputMethodHints", content, f"IME hints in {qml_path}")

        # 2. PasswordCapture accumulates key events without any text-input control.
        capture_path = os.path.join(lock_dir, "components", "PasswordCapture.qml")
        self.assertTrue(os.path.isfile(capture_path))
        with open(capture_path, "r", encoding="utf-8") as f:
            capture_content = f.read()
        self.assertIn("FocusScope {", capture_content)
        self.assertIn("Keys.onPressed", capture_content)
        self.assertIn("currentText", capture_content)

        # 3. Both lock styles drive the shared capture component.
        with open(os.path.join(lock_dir, "components", "DefaultLockContent.qml"), "r", encoding="utf-8") as f:
            default_content = f.read()
        with open(os.path.join(lock_dir, "cards", "AuthCard.qml"), "r", encoding="utf-8") as f:
            auth_content = f.read()
        self.assertIn("PasswordCapture {", default_content)
        self.assertIn("PasswordCapture {", auth_content)

        # 4. The dead legacy context is gone (its failure path lacked unlockFailed).
        self.assertFalse(os.path.isfile(os.path.join(lock_dir, "LockContext.qml")))

        # 5. Failure state clears as soon as the user types again.
        lock_path = os.path.join(lock_dir, "Lock.qml")
        with open(lock_path, "r", encoding="utf-8") as f:
            lock_content = f.read()
        self.assertIn("onCurrentTextChanged: showFailure = false", lock_content)

        # 6. Crash recovery: the lock writes a session-scoped marker and a fresh
        # instance takes the session lock over when the marker is fresh.
        self.assertIn('lockMarkerPath: Paths.runtimeHome + "/lock-active"', lock_content)
        self.assertIn("XDG_SESSION_ID", lock_content)
        self.assertIn("previousInstanceDiedLocked", lock_content)
        self.assertIn("sessionLock.locked = true", lock_content)
        self.assertIn("writeLockMarker()", lock_content)
        self.assertIn("clearLockMarker()", lock_content)
        self.assertIn("FileView {", lock_content)

    def test_p3_notification_fallback_contracts(self):
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Standalone notification fallback host exists
        host_path = os.path.join(shell_dir, "plugins", "notifications", "NotificationPopupHost.qml")
        self.assertTrue(os.path.isfile(host_path))
        with open(host_path, "r", encoding="utf-8") as f:
            host_content = f.read()

        # 2. Reuses unified NotificationContent with manager injection
        self.assertIn("NotificationContent {", host_content)
        self.assertIn("manager: NotificationService", host_content)

        # 3. Includes CompositorBlurRegion and StyledRectangularShadow
        self.assertIn("CompositorBlurRegion {", host_content)
        self.assertIn("StyledRectangularShadow {", host_content)

        # 4. Respects Bar collision avoidance. D4g 批四b: the insets come
        # from the topology projection — per-screen, per-edge, autoHide
        # bars reserve nothing (the selected-bar bridge read could not
        # see a rail on another entry).
        self.assertIn('ScreenBarLayout.reservation(modelData, "top")', host_content)
        self.assertIn('ScreenBarLayout.reservation(modelData, "right")', host_content)
        self.assertNotIn("Config.options", host_content)
        self.assertNotIn("Sizes.barVisualThickness", host_content)

        # 5. Non-intrusive: does not steal keyboard focus
        self.assertIn("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None", host_content)

        # 6. The popup:notification slot arbitrates the island vs the standalone
        # popup host in the slot host (plugin-model.md §6, host-owned rule) —
        # not a private config conditional. B9.3: the island rides the bar unit
        # and owns the slot while it is a layout member; the retired
        # islandEnabled key is not a second gate.
        slot_path = os.path.join(shell_dir, "shell.qml")
        with open(slot_path, "r", encoding="utf-8") as f:
            slot_content = f.read()
        self.assertIn('unit.kind === "popup:notification"', slot_content)
        self.assertIn('StateProjection.isEnabledUnit("shell.bar")', slot_content)
        self.assertIn("PersonalizationConfig.islandInLayout", slot_content)
        self.assertNotIn("PersonalizationConfig.islandEnabled", slot_content)

    def test_p3_r10_lifecycle_and_sideeffect_contracts(self):
        """P3-R10 lifecycle & side-effect governance contract checks."""
        repo_root = str(REPO_ROOT)
        shell_dir = os.path.join(repo_root, "shell")

        # 1. Auditor clean execution across all target files
        audit_script = os.path.join(shell_dir, "scripts", "dev", "audit-lifecycle.py")
        self.assertTrue(os.path.isfile(audit_script), "audit-lifecycle.py missing")
        import subprocess
        proc = subprocess.run(
            ["python3", audit_script, "--root", shell_dir, "--scope", "all", "--check"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, f"Lifecycle auditor failed: {proc.stdout}\n{proc.stderr}")

        # 2. ActionGateway is the single convergence point for execDetached
        modules_dir = os.path.join(shell_dir, "plugins")
        display_dirs = [os.path.join(shell_dir, d) for d in ("commons", "ui")]
        service_dir = os.path.join(shell_dir, "services")

        for scan_root in [modules_dir, service_dir] + display_dirs:
            for root, dirs, files in os.walk(scan_root):
                # vendor/: inert upstream baselines (B0) keep their upstream
                # exec patterns; the gateway gate resumes on promotion (B5).
                dirs[:] = [d for d in dirs if d != "vendor"]
                for file in files:
                    if file.endswith((".qml", ".js")):
                        full_p = os.path.join(root, file)
                        rel_p = os.path.relpath(full_p, shell_dir)
                        if rel_p == "services/ActionGateway.qml":
                            continue
                        # S0-5 / T5: compositor drivers are the sole argv truth
                        # for their dialects; their exec calls are the confined
                        # channel, not a gateway bypass.
                        if rel_p in ("plugins/niri/Driver.qml", "plugins/umbriel/Driver.qml"):
                            continue
                        with open(full_p, "r", encoding="utf-8") as f:
                            c = f.read()
                        self.assertNotIn(
                            "Quickshell.execDetached",
                            c,
                            f"Illegal Quickshell.execDetached bypass found in {rel_p}; must route via ActionGateway",
                        )

        # 3. High-risk services teardown hooks present
        # BarContent left this list with B8.1: the bar background spectrum (and
        # its cava Process) was retired, so the component only lays out lanes.
        high_risk_files = [
            "services/system/SystemMonitorService.qml",
            "services/input/KeyboardIndicators.qml",
            "plugins/bar/island/DynamicIsland.qml",
            "services/net/NetworkService.qml",
            "services/net/NetworkManagerExtras.qml",
            "services/net/BluetoothService.qml",
            "plugins/launcher/FileSearchService.qml",
            "plugins/launcher/SpotlightSearchService.qml",
            "plugins/wallpaper/WallpaperService.qml",
        ]
        for rel in high_risk_files:
            fp = os.path.join(shell_dir, rel)
            self.assertTrue(os.path.isfile(fp), f"Service missing: {rel}")
            with open(fp, "r", encoding="utf-8") as f:
                content = f.read()
            self.assertIn("Component.onDestruction", content, f"Missing Component.onDestruction in {rel}")

    def test_p3_r10_20x_lifecycle_simulation(self):
        """P3-R10-04: Simulate 20 rapid open/close lifecycle cycles without leaked tokens."""
        class MockLifecycleConsumer:
            def __init__(self):
                self.generation = 0
                self.active = False
                self.running_processes = set()
                self.running_timers = set()
                self.stale_discards = 0

            def open(self):
                self.generation += 1
                self.active = True
                self.running_timers.add(f"poll_timer_g{self.generation}")
                self.running_processes.add(f"proc_g{self.generation}")

            def close(self):
                self.active = False
                # Teardown contracts must stop timers and mark processes aborted
                self.running_timers.clear()
                self.running_processes.clear()

            def process_response(self, response_generation, data):
                # Generation token isolation: stale responses must be dropped
                if response_generation != self.generation:
                    self.stale_discards += 1
                    return False
                return True

        consumer = MockLifecycleConsumer()
        for i in range(20):
            consumer.open()
            self.assertTrue(consumer.active)
            self.assertEqual(len(consumer.running_timers), 1)
            self.assertEqual(len(consumer.running_processes), 1)

            # Delayed response from an older generation arrives
            if i > 0:
                accepted = consumer.process_response(i, "delayed_data")
                self.assertFalse(accepted, "Stale generation token response must be discarded")

            consumer.close()
            self.assertFalse(consumer.active)
            self.assertEqual(len(consumer.running_timers), 0)
            self.assertEqual(len(consumer.running_processes), 0)

        self.assertEqual(consumer.generation, 20)
        self.assertEqual(consumer.stale_discards, 19)

if __name__ == "__main__":
    unittest.main()
