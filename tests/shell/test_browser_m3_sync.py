"""Contract tests for browser Material You theme sync."""

from __future__ import annotations

import importlib.util
import json
import os
import pathlib
import tempfile
import unittest
from unittest.mock import patch

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SHELL_DIR = REPO_ROOT / "shell"
SCRIPT_PATH = SHELL_DIR / "scripts/theme/sync-browser-m3.py"


def _load_module():
    spec = importlib.util.spec_from_file_location("sync_browser_m3", SCRIPT_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


class TestBrowserM3Sync(unittest.TestCase):
    def test_sync_chrome_and_firefox_isolated(self) -> None:
        mod = _load_module()
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            cache_dir = root / "cache/nyxuri"
            data_dir = root / "data"
            cache_dir.mkdir(parents=True)
            (cache_dir / "palette.toml").write_text(
                'primary = "#abcdef"\n'
                'surface = "#111215"\n'
                'on_surface = "#e4e2e5"\n'
                'background = "#111215"\n'
                'on_background = "#e4e2e5"\n',
                encoding="utf-8",
            )
            policy_dir = root / "policies/managed"
            policy_dir.mkdir(parents=True)
            (policy_dir / "nyxuri-theme.json").write_text("{}", encoding="utf-8")

            ff_root = root / ".mozilla/firefox"
            profile = ff_root / "test.default-release"
            profile.mkdir(parents=True)
            (profile / "prefs.js").write_text("// prefs\n", encoding="utf-8")

            env_patch = {
                "HOME": str(root),
                "NYXURI_ORIGINAL_CACHE_HOME": str(root / "cache"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_DATA_HOME": str(data_dir),
                "XDG_STATE_HOME": str(root / "state"),
            }
            with patch.dict(os.environ, env_patch, clear=False):
                chrome_res = mod.sync_chrome(policy_dirs=(policy_dir,))
                manifest = json.loads(pathlib.Path(chrome_res["manifest"]).read_text(encoding="utf-8"))
                self.assertEqual(manifest["manifest_version"], 3)
                self.assertEqual(manifest["theme"]["colors"]["ntp_link"], [171, 205, 239])
                self.assertEqual(len(chrome_res["updatedPolicies"]), 1)
                policy = json.loads((policy_dir / "nyxuri-theme.json").read_text(encoding="utf-8"))
                self.assertEqual(policy["BrowserThemeColor"], "#abcdef")

                ff_res = mod.sync_firefox(roots=[ff_root])
                self.assertEqual(len(ff_res["syncedProfiles"]), 1)
                chrome_css = (profile / "chrome/userChrome.css").read_text(encoding="utf-8")
                content_css = (profile / "chrome/userContent.css").read_text(encoding="utf-8")
                user_js = (profile / "user.js").read_text(encoding="utf-8")
                self.assertIn("#abcdef", chrome_css)
                self.assertIn("#abcdef", content_css)
                self.assertNotIn("{{", chrome_css)
                self.assertNotIn("{{", content_css)
                self.assertIn("toolkit.legacyUserProfileCustomizations.stylesheets", user_js)

                st = mod.status(policy_dirs=(policy_dir,))
                self.assertTrue(st["policyAuthorized"])

    def test_theme_page_uses_service_and_i18n(self) -> None:
        theme_page = (SHELL_DIR / "plugins/settings/ThemePage.qml").read_text(encoding="utf-8")
        theme_service = (SHELL_DIR / "services/ThemeService.qml").read_text(encoding="utf-8")
        self.assertNotIn("Process {", theme_page)
        self.assertNotIn("Quickshell.Io", theme_page)
        self.assertNotIn("bash -c", theme_page)
        self.assertIn("ThemeService.syncChromeTheme()", theme_page)
        self.assertIn("ThemeService.authorizeChromePolicy()", theme_page)
        self.assertIn('PersonalizationConfig.isMatugenTemplateEnabled("browser_m3")', theme_page)
        self.assertIn('"pkexec", Paths.scriptPath("theme", "authorize-chrome-policy.sh")', theme_service)
        self.assertNotIn("bash -c", theme_service)


if __name__ == "__main__":
    unittest.main()
