"""Tests for clipboard service contract and helper scripts."""

import importlib.util
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR, TempEnv
from tests.shell._clipboard import read_clipboard_service

STORE_SCRIPT = SHELL_DIR / "scripts" / "system" / "clipboard-store.sh"
COPY_SCRIPT = SHELL_DIR / "scripts" / "system" / "clipboard-copy.sh"
PASTE_SCRIPT = SHELL_DIR / "scripts" / "system" / "clipboard-paste.py"


def _write_exec(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


class ClipboardContractTests(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__(None, None, None)

    def test_qml_error_codes_and_i18n(self):
        """Verify that ClipboardService.qml has all cliphist error codes mapped and localized in zh_CN.toml."""
        qml_path = SHELL_DIR / "services" / "input" / "ClipboardService.qml"
        self.assertTrue(qml_path.exists(), "ClipboardService.qml must exist")
        qml_content = read_clipboard_service(str(qml_path))
        qml_content += (SHELL_DIR / "services" / "input" / "ClipboardState.js").read_text(encoding="utf-8")

        expected_codes = [
            "cliphist_list_failed",
            "cliphist_store_failed",
            "cliphist_delete_failed",
            "cliphist_clear_failed",
            "cliphist_unavailable",
            "cliphist_watcher_inactive",
            "clipboard_paste_unavailable",
            "clipboard_paste_failed",
        ]
        for code in expected_codes:
            self.assertIn(
                code,
                qml_content,
                f"ClipboardService.qml must map error code {code}",
            )

        zh_toml_path = SHELL_DIR / "commons" / "i18n" / "zh_CN.toml"
        self.assertTrue(zh_toml_path.exists(), "zh_CN.toml must exist")
        zh_toml_content = zh_toml_path.read_text(encoding="utf-8")

        expected_strings = [
            "Unable to read clipboard history",
            "Unable to store clipboard entry",
            "Unable to delete clipboard entry",
            "Unable to clear clipboard history",
            "Wayland virtual keyboard paste is unavailable",
            "Unable to inject paste keystroke into target window",
        ]
        for text in expected_strings:
            self.assertIn(
                f'"{text}" =',
                zh_toml_content,
                f"zh_CN.toml must provide translation for '{text}'",
            )

    def test_qml_empty_db_fallback_logic(self):
        """Verify that ClipboardService.qml contains fallback handling for empty database."""
        qml_path = SHELL_DIR / "services" / "input" / "ClipboardService.qml"
        qml_content = read_clipboard_service(str(qml_path))
        self.assertIn("isEmptyDbFallback", qml_content)
        self.assertIn("cliphist_list_failed", qml_content)

    def test_qml_process_environment(self):
        """Verify that ClipboardProcesses.qml passes clean XDG_CACHE_HOME map to child processes."""
        qml_path = SHELL_DIR / "services" / "input" / "ClipboardProcesses.qml"
        content = qml_path.read_text(encoding="utf-8")
        self.assertIn('"XDG_CACHE_HOME": Paths.xdgCacheHome', content)
        self.assertGreaterEqual(content.count('"XDG_CACHE_HOME": Paths.xdgCacheHome'), 4)

    def test_masonry_notes_hide_tabs_and_wire_paste(self):
        """Verify notes mode hides category tabs/Tab cycling and wires auto-paste."""
        win_path = SHELL_DIR / "plugins" / "clipboard" / "ClipboardWindow.qml"
        win_src = win_path.read_text(encoding="utf-8")
        self.assertIn("!root.notesMode && root.available && root.availableCategories.length > 1", win_src)
        self.assertIn("ClipboardKeys.resolveKeyAction(", win_src)
        self.assertIn('case "cycleCategory":', win_src)
        keys_src = (SHELL_DIR / "plugins" / "clipboard" / "ClipboardKeys.js").read_text(encoding="utf-8")
        self.assertIn("if (state.notesMode)\n            return {action: \"\", accepted: true};", keys_src)
        self.assertIn("ClipboardService.triggerPasteKeystroke(pendingPasteId, pendingPasteShortcut)", win_src)

        masonry_src = (SHELL_DIR / "plugins" / "clipboard" / "components" / "ClipboardMasonryView.qml").read_text(encoding="utf-8")
        self.assertIn("signal pasteRequested(int idx)", masonry_src)
        self.assertIn("root.pasteRequested(index)", masonry_src)

        svc_src = read_clipboard_service(str(SHELL_DIR / "services" / "input" / "ClipboardService.qml"))
        self.assertIn("ClipboardActions.restorePlan(", svc_src)
        self.assertIn('UiPreferences.clipboardOrderOnUse !== "promote"', svc_src)
        actions_src = (SHELL_DIR / "services" / "input" / "ClipboardActions.js").read_text(encoding="utf-8")
        self.assertIn('"--skip-history"', actions_src)


class ClipboardHelperScriptTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir()
        self.runtime_dir = self.root / "runtime"
        self.runtime_dir.mkdir()
        self.log_file = self.root / "calls.log"
        self.stored_file = self.root / "stored.txt"

        _write_exec(
            self.bin_dir / "cliphist",
            f"""#!/usr/bin/env bash
printf 'cliphist %s\\n' "$*" >> "{self.log_file}"
for arg in "$@"; do
  if [ "$arg" = "store" ]; then
    cat > "{self.stored_file}"
    exit 0
  fi
done
if [ "$1" = "decode" ]; then
  if [ "$2" = "42" ]; then
    printf '<!--StartFragment--><b>Hello</b><!--EndFragment-->'
  elif [ "$2" = "7" ]; then
    printf '\\211PNG\\r\\n\\032\\n'
  fi
  exit 0
fi
exit 0
""",
        )
        _write_exec(
            self.bin_dir / "wl-paste",
            """#!/usr/bin/env bash
if [ "${MOCK_PASSWORD_HINT:-0}" = "1" ]; then
  printf 'x-kde-passwordManagerHint\\n'
else
  printf 'text/plain\\n'
fi
""",
        )
        _write_exec(
            self.bin_dir / "wl-copy",
            f"""#!/usr/bin/env bash
printf 'wl-copy %s\\n' "$*" >> "{self.log_file}"
cat > "{self.root / 'copied.dat'}"
""",
        )
        self.env = {
            **os.environ,
            "PATH": f"{self.bin_dir}:{os.environ.get('PATH', '')}",
            "XDG_RUNTIME_DIR": str(self.runtime_dir),
            "CLIPBOARD_STATE": "",
            "MOCK_PASSWORD_HINT": "0",
        }

    def tearDown(self):
        self.tmp.cleanup()

    def test_store_skips_sensitive_and_password_manager(self):
        res1 = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "250"],
            input="secret-pass",
            text=True,
            capture_output=True,
            env={**self.env, "CLIPBOARD_STATE": "sensitive"},
            check=False,
        )
        self.assertEqual(res1.returncode, 0, res1.stderr)
        self.assertFalse(self.stored_file.exists())

        res2 = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "250"],
            input="vault-secret",
            text=True,
            capture_output=True,
            env={**self.env, "MOCK_PASSWORD_HINT": "1"},
            check=False,
        )
        self.assertEqual(res2.returncode, 0, res2.stderr)
        self.assertFalse(self.stored_file.exists())

    def test_store_unwraps_browser_html_and_passes_max_items(self):
        res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "350"],
            input='<!--StartFragment--><p>Hello &amp; World</p><!--EndFragment-->',
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.stored_file.read_text(encoding="utf-8").strip(), "Hello & World")
        self.assertIn("cliphist -max-items 350 store", self.log_file.read_text(encoding="utf-8"))

    def test_copy_plain_strips_html_and_does_not_block(self):
        res = subprocess.run(
            [str(COPY_SCRIPT), "--id", "42", "--plain"],
            capture_output=True,
            text=True,
            env=self.env,
            timeout=3,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        log = self.log_file.read_text(encoding="utf-8")
        self.assertIn("cliphist decode 42", log)
        self.assertIn("wl-copy", log)
        self.assertIn("--type text/plain;charset=utf-8", log)

    def test_store_skips_oversized_payload(self):
        res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text"],
            input="0123456789abcdef0123456789abcdef",
            text=True,
            capture_output=True,
            env={**self.env, "NYXURI_CLIPBOARD_MAX_BYTES": "16"},
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertFalse(self.stored_file.exists())

    def test_skip_history_prevents_self_copy_reorder_and_preserves_new_copies(self):
        copy_res = subprocess.run(
            [str(COPY_SCRIPT), "--plain", "--skip-history"],
            input="alpha line",
            text=True,
            capture_output=True,
            env=self.env,
            timeout=3,
            check=False,
        )
        self.assertEqual(copy_res.returncode, 0, copy_res.stderr)

        # Simulated wl-paste --watch echo (with trailing newline appended by wl-paste)
        echo_res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "250"],
            input="alpha line\n",
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(echo_res.returncode, 0, echo_res.stderr)
        self.assertFalse(self.stored_file.exists(), "self-copy echo must be skipped")

        # Subsequent real copy (even different text) must be recorded normally
        new_res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "250"],
            input="beta line",
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(new_res.returncode, 0, new_res.stderr)
        self.assertEqual(self.stored_file.read_text(encoding="utf-8"), "beta line")

    def test_skip_history_expired_stamp_does_not_skip(self):
        copy_res = subprocess.run(
            [str(COPY_SCRIPT), "--plain", "--skip-history"],
            input="alpha line",
            text=True,
            capture_output=True,
            env={**self.env, "NYXURI_CLIPBOARD_SKIP_TTL": "-1"},
            timeout=3,
            check=False,
        )
        self.assertEqual(copy_res.returncode, 0, copy_res.stderr)

        store_res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "text", "--max-items", "250"],
            input="alpha line",
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(store_res.returncode, 0, store_res.stderr)
        self.assertEqual(self.stored_file.read_text(encoding="utf-8"), "alpha line")

    def test_skip_history_image_skips_exact_binary(self):
        copy_res = subprocess.run(
            [str(COPY_SCRIPT), "--id", "7", "--skip-history"],
            capture_output=True,
            text=True,
            env=self.env,
            timeout=3,
            check=False,
        )
        self.assertEqual(copy_res.returncode, 0, copy_res.stderr)

        store_res = subprocess.run(
            [str(STORE_SCRIPT), "--kind", "image", "--max-items", "250"],
            input=b"\x89PNG\r\n\x1a\n",
            capture_output=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(store_res.returncode, 0, store_res.stderr)
        self.assertFalse(self.stored_file.exists(), "self-copied image echo must be skipped")


class ClipboardPasteHelperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir()
        self.log_file = self.root / "paste_calls.log"
        _write_exec(
            self.bin_dir / "wtype",
            f"""#!/bin/sh
printf 'wtype %s\\n' "$*" >> "{self.log_file}"
""",
        )
        self.env = {
            **os.environ,
            "PATH": str(self.bin_dir),
            "WAYLAND_DISPLAY": "",
        }

    def tearDown(self):
        self.tmp.cleanup()

    def test_parse_xkb_keycodes_evdev_offset(self):
        spec = importlib.util.spec_from_file_location("clipboard_paste", str(PASTE_SCRIPT))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)

        keymap = """xkb_keymap {
xkb_keycodes "(unnamed)" {
    <LCTL> = 37;
    <LFSH> = 50;
    <AB04> = 55;
    <INS>  = 118;
};
xkb_symbols "(unnamed)" {
    key <LCTL> { [ Control_L ] };
    key <LFSH> { [ Shift_L ] };
    key <AB04> { [ 0x76, 0x56 ] };
    key <INS>  { [ Insert ] };
};
};"""
        parsed = mod.parse_xkb_keycodes(keymap)
        self.assertEqual(parsed["Control_L"], 29)
        self.assertEqual(parsed["Shift_L"], 42)
        self.assertEqual(parsed["v"], 47)
        self.assertEqual(parsed["Insert"], 110)

    def test_probe_json_and_wtype_fallback(self):
        probe_res = subprocess.run(
            [sys.executable, str(PASTE_SCRIPT), "--probe"],
            capture_output=True,
            text=True,
            env=self.env,
            check=False,
        )
        self.assertEqual(probe_res.returncode, 0, probe_res.stderr)
        payload = json.loads(probe_res.stdout)
        self.assertTrue(payload["supported"])
        self.assertEqual(payload["backend"], "wtype")

        for shortcut, expected in (
            ("ctrl_v", "wtype -M ctrl -k v -m ctrl"),
            ("ctrl_shift_v", "wtype -M ctrl -M shift -k v -m shift -m ctrl"),
            ("shift_insert", "wtype -M shift -k Insert -m shift"),
        ):
            res = subprocess.run(
                [sys.executable, str(PASTE_SCRIPT), "--shortcut", shortcut],
                capture_output=True,
                text=True,
                env=self.env,
                check=False,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
        calls = self.log_file.read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            calls,
            [
                "wtype -M ctrl -k v -m ctrl",
                "wtype -M ctrl -M shift -k v -m shift -m ctrl",
                "wtype -M shift -k Insert -m shift",
            ],
        )


if __name__ == "__main__":
    unittest.main()
