import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "shell"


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


class ClipboardRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_clipboard_scripts_hardening(self):
        clipboard_ops = self.read("scripts/system/clipboard-ops.py")
        self.assertIn("def undo_delete(undo_dir, max_items, file_path):", clipboard_ops)
        self.assertIn('os.path.basename(file_path) != "last.bin"', clipboard_ops)
        self.assertIn('prefix = entry_id + "."', clipboard_ops)
        store = self.read("scripts/system/clipboard-store.sh")
        self.assertIn("tr -dc", store)
        self.assertNotIn("grep -qUa", store)
        copy = self.read("scripts/system/clipboard-copy.sh")
        self.assertIn("trap 'rm -f", copy)


    def test_clipboard_service_uses_argv_helper_not_shell_strings(self):
        source = (SHELL / "services" / "ClipboardService.qml").read_text(encoding="utf-8")
        self.assertNotIn('"sh"', source)
        self.assertNotIn("sh -c", source)
        self.assertGreaterEqual(source.count("clipboard-ops.py"), 5)
        self.assertTrue((SHELL / "scripts" / "system" / "clipboard-ops.py").is_file())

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


if __name__ == "__main__":
    unittest.main()
