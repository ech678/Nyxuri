import os
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "shell"


class FuzzRegressionContractTest(unittest.TestCase):
    def test_action_gateway_exposes_bar_button_targets(self):
        source = (SHELL / "services" / "ActionGateway.qml").read_text(encoding="utf-8")
        self.assertIn("function requestLauncherToggle()", source)
        self.assertIn("function requestSidebarToggleOnScreen(target, screenName)", source)
        self.assertIn("launcherHost.toggleWindow()", source)
        self.assertIn("sidebarHost.setSidebarOpen(", source)
        self.assertIn("sidebarHost.openOnScreen(", source)

    def test_active_window_uses_valid_colorizer_properties(self):
        source = (SHELL / "plugins" / "bar" / "ActiveWindow.qml").read_text(encoding="utf-8")
        self.assertNotIn("sourceVisible", source)
        self.assertIn("source: vertAppIcon", source)
        self.assertIn("source: horizAppIcon", source)

    def test_custom_button_uses_supported_pointer_handlers(self):
        source = (SHELL / "plugins" / "bar" / "CustomButton.qml").read_text(encoding="utf-8")
        self.assertNotIn("onWheeled", source)
        self.assertNotIn("onClicked:", source)
        self.assertIn("TapHandler {", source)
        self.assertIn("WheelHandler {", source)
        self.assertIn("BarWidgetActions.dispatchMouse(\"customButton\"", source)
        self.assertIn("root.wheelUpExec", source)
        self.assertIn("root.wheelDownExec", source)

    def test_notification_history_keeps_live_in_scope(self):
        source = (SHELL / "services" / "NotificationService.qml").read_text(encoding="utf-8")
        loaded = source[source.index("id: notifFileView"):]
        loaded = loaded[:loaded.index("onLoadFailed:")]
        live_at = loaded.index("const live = root.list.filter")
        try_at = loaded.index("try {")
        self.assertLess(live_at, try_at)
        self.assertIn("root.list = live;", loaded)

    def test_clipboard_service_uses_argv_helper_not_shell_strings(self):
        source = (SHELL / "services" / "ClipboardService.qml").read_text(encoding="utf-8")
        self.assertNotIn('"sh"', source)
        self.assertNotIn("sh -c", source)
        self.assertGreaterEqual(source.count("clipboard-ops.py"), 5)
        self.assertTrue((SHELL / "scripts" / "system" / "clipboard-ops.py").is_file())


class ClipboardOpsHelperTest(unittest.TestCase):
    def test_probe_backup_undo_clear_and_inspect(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            state_dir = root / "state"
            cache_dir = root / "cache"
            undo_dir = root / "undo"
            bin_dir.mkdir()
            cache_dir.mkdir()
            store_log = root / "store.log"
            cliphist = bin_dir / "cliphist"
            cliphist.write_text(
                "#!/bin/sh\n"
                "if [ \"$1\" = \"-max-items\" ]; then shift 2; fi\n"
                "case \"$1\" in\n"
                "  decode) printf 'hello ops' ;;\n"
                "  store) cat > \"$STORE_LOG\"; echo stored >> \"$STORE_LOG\" ;;\n"
                "  wipe) echo wiped >> \"$STORE_LOG\" ;;\n"
                "  *) exit 0 ;;\n"
                "esac\n",
                encoding="utf-8",
            )
            cliphist.chmod(0o755)
            wl_copy = bin_dir / "wl-copy"
            wl_copy.write_text("#!/bin/sh\ncat >/dev/null\n", encoding="utf-8")
            wl_copy.chmod(0o755)
            wl_paste = bin_dir / "wl-paste"
            wl_paste.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            wl_paste.chmod(0o755)
            env = dict(os.environ)
            env["PATH"] = str(bin_dir) + os.pathsep + env.get("PATH", "")
            env["STORE_LOG"] = str(store_log)
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"

            def run(*args):
                return subprocess.run(
                    [sys.executable, str(ops), *args],
                    capture_output=True,
                    text=True,
                    timeout=15,
                    env=env,
                )

            probe = run("probe", str(state_dir), str(cache_dir), str(SHELL / "scripts" / "system" / "clipboard-paste.py"))
            self.assertEqual(probe.returncode, 0, probe.stderr)
            for line in ("cliphist=1", "wlCopy=1", "wlPaste=1"):
                self.assertIn(line, probe.stdout)

            backup = run("backup-delete", str(undo_dir), "1", str(undo_dir / "last.bin"))
            self.assertEqual(backup.returncode, 0, backup.stderr)
            self.assertEqual((undo_dir / "last.bin").read_bytes(), b"hello ops")

            undo = run("undo-delete", str(undo_dir), "250", str(undo_dir / "last.bin"))
            self.assertEqual(undo.returncode, 0, undo.stderr)
            self.assertIn("stored", store_log.read_text(encoding="utf-8"))
            self.assertFalse((undo_dir / "last.bin").exists())

            (cache_dir / "1.png").write_bytes(b"cached")
            clear = run("clear", str(cache_dir))
            self.assertEqual(clear.returncode, 0, clear.stderr)
            self.assertEqual(list(cache_dir.iterdir()), [])

            inspect = run("inspect-image", str(cache_dir), "1", str(cache_dir / "1.png"))
            self.assertEqual(inspect.returncode, 0, inspect.stderr)
            self.assertEqual((cache_dir / "1.png").read_bytes(), b"hello ops")


class ClipboardOpsFailureTest(unittest.TestCase):
    def test_undo_failure_keeps_backup_and_reports_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            undo_dir = root / "undo"
            bin_dir.mkdir()
            undo_dir.mkdir()
            backup = undo_dir / "last.bin"
            backup.write_bytes(b"important")
            cliphist = bin_dir / "cliphist"
            cliphist.write_text("#!/bin/sh\ncat >/dev/null\nexit 1\n", encoding="utf-8")
            cliphist.chmod(0o755)
            env = dict(os.environ)
            env["PATH"] = str(bin_dir) + os.pathsep + env.get("PATH", "")
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"
            result = subprocess.run(
                [sys.executable, str(ops), "undo-delete", str(undo_dir), "250", str(backup)],
                capture_output=True,
                text=True,
                timeout=15,
                env=env,
            )
            self.assertEqual(result.returncode, 1)
            self.assertTrue(backup.exists())
            self.assertEqual(backup.read_bytes(), b"important")

    def test_invalid_entry_id_is_rejected_by_inspect(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache_dir = root / "cache"
            cache_dir.mkdir()
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"
            result = subprocess.run(
                [sys.executable, str(ops), "inspect-image", str(cache_dir), "../evil", str(root / "evil.png")],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((root / "evil.png").exists())


class ProcessMatchHelperTest(unittest.TestCase):
    def test_exact_argument_match_handles_regex_characters(self):
        helper = SHELL / "scripts" / "system" / "process-match.py"
        marker = "/tmp/nyxuri+clip[1].mp4"
        child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(5)", marker])
        try:
            time.sleep(0.2)
            match = subprocess.run([sys.executable, str(helper), "python3", marker], capture_output=True, text=True, timeout=10)
            self.assertEqual(match.returncode, 0)
            wrong = subprocess.run([sys.executable, str(helper), "python3", "/tmp/nyxuri+clip1.mp4"], capture_output=True, text=True, timeout=10)
            self.assertEqual(wrong.returncode, 1)
            wrong_name = subprocess.run([sys.executable, str(helper), "wf-recorder", marker], capture_output=True, text=True, timeout=10)
            self.assertEqual(wrong_name.returncode, 1)
        finally:
            child.terminate()
            child.wait(timeout=10)


class MigrateConfigTest(unittest.TestCase):
    def test_migration_preserves_mode_and_symlink(self):
        script = SHELL / "scripts" / "system" / "migrate_config.py"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            config_dir = root / "config"
            config_dir.mkdir()
            config = config_dir / "config.toml"
            config.write_text("[keystone]\nfoo = 1\n", encoding="utf-8")
            config.chmod(0o600)
            result = subprocess.run(
                [sys.executable, str(script), "--config-dir", str(config_dir)],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(stat.S_IMODE(config.stat().st_mode), 0o600)
            self.assertIn("[island]", config.read_text(encoding="utf-8"))

            link_dir = root / "linked"
            link_dir.mkdir()
            real = link_dir / "real.toml"
            real.write_text("[keystone]\nbar = 2\n", encoding="utf-8")
            real.chmod(0o640)
            link = link_dir / "config.toml"
            link.symlink_to("real.toml")
            result = subprocess.run(
                [sys.executable, str(script), "--config-dir", str(link_dir)],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(link.is_symlink())
            self.assertEqual(stat.S_IMODE(real.stat().st_mode), 0o640)
            self.assertIn("[island]", real.read_text(encoding="utf-8"))


class CalculatorBackendTest(unittest.TestCase):
    def test_complex_result_returns_json_error(self):
        backend = SHELL / "scripts" / "system" / "nyxuri-shell-backend.py"
        for expression in ("(-1)**0.5", "(-8)**(1/3)"):
            result = subprocess.run(
                [sys.executable, str(backend), "tool", "calculator", "--expression", expression],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stderr, "")
            self.assertIn('"ok":false', result.stdout)
            self.assertIn('"invalid_expression"', result.stdout)


class AdditionalRegressionContractTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_intent_and_view_routing_fixes(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn('case "settings":', gateway)
        self.assertIn("Array.isArray(action.args)", gateway)
        self.assertIn('action.method', gateway)
        self.assertIn("function requestSidebarOpen(", gateway)
        brightness = self.read("plugins/bar/BrightnessWidget.qml")
        self.assertIn('requestSidebarOpenOnScreen("quicksettings", "settings", screenName)', brightness)
        self.assertNotIn('"display"', brightness)
        sidebar = self.read("plugins/sidebars/SidebarHostWindow.qml")
        self.assertIn('String(view || "") === "drawer" ? "info"', sidebar)

    def test_lyrics_stale_generation_and_refresh_cache(self):
        service = self.read("services/LyricsService.qml")
        self.assertIn("requestGeneration", service)
        self.assertIn("requestKey", service)
        self.assertIn("function startFetch(request)", service)
        self.assertIn("_pendingFetch", service)
        self.assertIn("onLyricSourceChanged", service)
        self.assertIn('args.push("--refresh")', service)
        script = self.read("scripts/media/kugou_lyrics.py")
        self.assertIn("def cache_path(title: str, artist: str, source_pref: str = \"kugou\")", script)
        self.assertIn('material += f"_{source_pref}"', script)

    def test_clipboard_pin_dedup_validation_and_watchdogs(self):
        window = self.read("plugins/clipboard/ClipboardWindow.qml")
        self.assertIn("if (entry.pinned === true)", window)
        service = self.read("services/ClipboardService.qml")
        self.assertIn("function _validEntryId(value)", service)
        self.assertIn("clipboard_backup_failed", service)
        self.assertIn("clipboard_undo_failed", service)
        self.assertIn("clipboard_pin_failed", service)
        self.assertIn("listWatchdog", service)
        self.assertIn("inspectWatchdog", service)
        self.assertIn("actionWatchdog", service)
        self.assertIn("undoRestoreWatchdog", service)
        self.assertIn("deletePrepWatchdog", service)
        self.assertIn("pinDecodeWatchdog", service)
        ops = self.read("scripts/system/clipboard-ops.py")
        self.assertIn(r"clipboard-store\.sh", ops)
        self.assertIn("def private_dir(", ops)

    def test_recording_state_machine_guards(self):
        video = self.read("services/RecordingService.qml")
        self.assertIn("function handleRecorderExit(exitCode)", video)
        self.assertIn("function beginOutputCheck(kind, path)", video)
        self.assertIn("outputCheck", video)
        self.assertIn("process-match.py", video)
        self.assertIn("_discard", video)
        self.assertNotIn("settleAfterExit()", video)
        self.assertNotIn("gifProbe", video)
        audio = self.read("services/AudioRecordingService.qml")
        self.assertIn("function handleRecorderExit(exitCode)", audio)
        self.assertIn("process-match.py", audio)
        self.assertNotIn("settleAfterExit()", audio)

    def test_bar_editor_overflow_and_multibar_ownership(self):
        overflow = self.read("plugins/bar/LaneOverflowHost.qml")
        self.assertIn("_hostedGroups", overflow)
        manager = self.read("plugins/bar/BarManagerCard.qml")
        self.assertIn("first: barRow.index === 0", manager)
        self.assertIn("last: barRow.index === root.configs.length - 1", manager)
        editor = self.read("plugins/bar/BarLiveEditorWindow.qml")
        self.assertIn("onEntryChanged", editor)
        self.assertIn("barAxes: root.barAxes", editor)
        content = self.read("plugins/bar/BarContent.qml")
        self.assertIn("liveAnchorProxy", content)
        self.assertIn("liveEditorSourceAnchor.mapToItem(root, 0, 0)", content)
        page = self.read("plugins/bar/BarWidgetPage.qml")
        self.assertIn("barEntryZone", page)
        self.assertIn("property var barAxes", page)
        config = self.read("services/PersonalizationConfig.qml")
        self.assertIn("function withBarConfigForUid(uid, mutator)", config)
        self.assertIn("function barConfigIdForUid(uid)", config)
        self.assertIn("function barEntryByUid(uid, barId)", config)
        self.assertIn("return root.withBarConfigForUid(uid, config => {", config)

    def test_other_robustness_fixes(self):
        custom = self.read("services/BarCustomCommandService.qml")
        self.assertIn("pollTimeout", custom)
        self.assertIn("onExited", custom)
        bluetooth = self.read("services/BluetoothPairingAgent.qml")
        self.assertIn("_probeInFlight", bluetooth)
        self.assertIn("_startAfterProbe", bluetooth)
        self.assertIn("/[\\r\\n]/.test(pin)", bluetooth)
        app = self.read("services/ApplicationService.qml")
        self.assertIn("_scopeSupport", app)
        self.assertIn('["env", "-C", String(workingDirectory), "--"]', app)
        umbriel = self.read("plugins/umbriel/Driver.qml")
        self.assertIn("function finishUmbrielRequest(exitCode)", umbriel)
        niri = self.read("plugins/niri/Driver.qml")
        self.assertIn("effectsCheckProc.linkTarget.indexOf(\"effects_eyecare.kdl\") >= 0", niri)
        niri_config = self.read("scripts/system/niri_config.py")
        self.assertIn("def xkb_library():", niri_config)
        self.assertNotIn("ctypes.CDLL('libxkbcommon.so.0')\n_xkb.xkb", niri_config)


class AuditRoundTwoTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_clipboard_keyboard_menu_and_masonry_guards(self):
        window = self.read("plugins/clipboard/ClipboardWindow.qml")
        self.assertIn("Keys.priority: Keys.BeforeItem", window)
        self.assertIn("root.handleOverlayKey(event)", window)
        self.assertIn("property string _menuEntryId", window)
        self.assertIn("function menuIndex()", window)
        self.assertIn("onCopyTextRequested", window)
        self.assertIn("actionErrorToast", window)
        self.assertIn('root.activeCategory !== "all" && (counts[root.activeCategory] || 0) === 0', window)
        masonry = self.read("plugins/clipboard/ClipboardMasonryView.qml")
        self.assertIn("function resetView()", masonry)
        self.assertIn("function ensureIndexAvailable(idx: int)", masonry)
        self.assertIn("onVisibleEntriesChanged: recomputeLayout()", masonry)
        preview = self.read("plugins/clipboard/ClipboardPreviewPane.qml")
        self.assertIn("signal copyTextRequested(string value)", preview)
        self.assertIn("enabled: root.modalSheet", preview)

    def test_bar_reset_and_anchor_tracking(self):
        config = self.read("services/PersonalizationConfig.qml")
        reset_body = config[config.index("function resetBarWidgetOverrides(uid)"):]
        reset_body = reset_body[:reset_body.index("function resetBarLanes()")]
        self.assertIn("forEachEntryRecursive", reset_body)
        style_body = config[config.index("function resetBarEntryStyle(uid)"):]
        style_body = style_body[:style_body.index("// ---- D4a bar lane entry machinery")]
        self.assertIn("forEachEntryRecursive", style_body)
        bar = self.read("plugins/bar/BarContent.qml")
        self.assertIn("function syncLiveAnchor()", bar)
        self.assertIn("running: liveEditorLoader.active", bar)
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn('role === "weather"', gateway)
        self.assertIn('root.requestSidebarOpen(arg, "")', gateway)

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
        updates = self.read("services/UpdatesService.qml")
        self.assertIn("_generation", updates)
        self.assertIn("root._generation += 1", updates)
        plugin = self.read("services/PluginRegistry.qml")
        self.assertIn("_scanTimedOut", plugin)
        weather = self.read("services/weather/WeatherBackend.qml")
        self.assertIn("requestEpoch", weather)
        self.assertIn("pendingRefresh", weather)
        self.assertIn("forecastLocationKey", weather)
        prefs = self.read("services/PersonalizationConfig.qml")
        self.assertIn("if (Array.isArray(quickToggles))", prefs)

    def test_helper_script_hardening(self):
        backend = self.read("scripts/system/nyxuri-shell-backend.py")
        self.assertIn('if (data.startswith(b"GIF87a") or data.startswith(b"GIF89a")) and len(data) >= 10:', backend)
        self.assertIn('errors="replace"', backend)
        self.assertIn("isinstance(data, dict)", backend)
        self.assertIn("cliphist_restore_failed", backend)
        self.assertIn("cliphist_delete_failed", backend)
        self.assertIn("cliphist_clear_failed", backend)
        self.assertIn("isinstance(node.value, bool)", backend)
        self.assertIn("invalid_arguments", backend)
        clipboard_ops = self.read("scripts/system/clipboard-ops.py")
        self.assertIn("def undo_delete(undo_dir, max_items, file_path):", clipboard_ops)
        self.assertIn('os.path.basename(file_path) != "last.bin"', clipboard_ops)
        self.assertIn('prefix = entry_id + "."', clipboard_ops)
        store = self.read("scripts/system/clipboard-store.sh")
        self.assertIn("tr -dc", store)
        self.assertNotIn("grep -qUa", store)
        copy = self.read("scripts/system/clipboard-copy.sh")
        self.assertIn("trap 'rm -f", copy)
        kugou = self.read("scripts/media/kugou_lyrics.py")
        self.assertIn("matched_by_hash", kugou)
        self.assertIn("deadline", kugou)
        self.assertIn("tempfile.mkstemp", kugou)
        self.assertIn("isinstance(payload, dict)", kugou)
        cover = self.read("scripts/media/fetch_cover.py")
        self.assertIn("redirects < 3", cover)
        self.assertIn("temporary = Path(temporary_name)", cover)
        self.assertIn("candidate.suffix not in {ext for _, ext in _MAGIC}", cover)
        preview = self.read("scripts/system/display_preview.py")
        self.assertIn("abs(wanted['refresh'] - got['refresh']) > 0.001", preview)
        niri = self.read("scripts/system/niri_config.py")
        self.assertIn("def _managed(main, migrate=True):", niri)
        self.assertIn("_managed(main, migrate=False)", niri)
        migrate = self.read("scripts/system/migrate_config.py")
        migrate_main = migrate[migrate.index("def main():"):]
        self.assertLess(migrate_main.index("if args.check:"), migrate_main.index("migrate_island_section("))
        templates = self.read("scripts/theme/manage-matugen-templates.sh")
        self.assertIn('chmod --reference="$config_path" "$config_temp"', templates)

    def test_display_preview_and_cover_cache_regressions(self):
        import importlib.util
        system_dir = str(SHELL / "scripts" / "system")
        if system_dir not in sys.path:
            sys.path.insert(0, system_dir)
        spec = importlib.util.spec_from_file_location("dp_regress", SHELL / "scripts/system/display_preview.py")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        live = {
            "current_mode": 0,
            "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000}],
            "logical": {"scale": 1, "x": 0, "y": 0, "transform": "Normal"},
            "vrr_enabled": False,
        }
        for mode in ("1920x1080@60", "1920x1080@60.0", "1920x1080@60.000"):
            self.assertTrue(module.verified({"enabled": True, "mode": mode}, live), mode)
        self.assertFalse(module.verified({"enabled": True, "mode": "1920x1080@59.9"}, live))
        cover = importlib.util.spec_from_file_location("fc_regress", SHELL / "scripts/media/fetch_cover.py")
        fc = importlib.util.module_from_spec(cover)
        cover.loader.exec_module(fc)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "abc.part").write_bytes(b"partial")
            self.assertIsNone(fc.find_cached(root, "abc"))
            (root / "abc.png").write_bytes(b"png")
            self.assertEqual(fc.find_cached(root, "abc").name, "abc.png")


if __name__ == "__main__":
    unittest.main()
