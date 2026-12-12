"""Tests for clipboard service contract and helper scripts."""

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL_DIR = REPO_ROOT / "shell"
STORE_SCRIPT = SHELL_DIR / "scripts" / "system" / "clipboard-store.sh"
COPY_SCRIPT = SHELL_DIR / "scripts" / "system" / "clipboard-copy.sh"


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
        qml_path = SHELL_DIR / "services" / "ClipboardService.qml"
        self.assertTrue(qml_path.exists(), "ClipboardService.qml must exist")
        qml_content = qml_path.read_text(encoding="utf-8")

        expected_codes = [
            "cliphist_list_failed",
            "cliphist_store_failed",
            "cliphist_delete_failed",
            "cliphist_clear_failed",
            "cliphist_unavailable",
            "cliphist_watcher_inactive",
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
        ]
        for text in expected_strings:
            self.assertIn(
                f'"{text}" =',
                zh_toml_content,
                f"zh_CN.toml must provide translation for '{text}'",
            )

    def test_qml_empty_db_fallback_logic(self):
        """Verify that ClipboardService.qml contains fallback handling for empty database."""
        qml_path = SHELL_DIR / "services" / "ClipboardService.qml"
        qml_content = qml_path.read_text(encoding="utf-8")
        self.assertIn("isEmptyDbFallback", qml_content)
        self.assertIn("cliphist_list_failed", qml_content)

    def test_qml_process_environment(self):
        """Verify that ClipboardService.qml passes clean XDG_CACHE_HOME map to child processes."""
        qml_path = SHELL_DIR / "services" / "ClipboardService.qml"
        content = qml_path.read_text(encoding="utf-8")
        self.assertIn('"XDG_CACHE_HOME": Paths.xdgCacheHome', content)
        self.assertGreaterEqual(content.count('"XDG_CACHE_HOME": Paths.xdgCacheHome'), 4)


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


if __name__ == "__main__":
    unittest.main()
