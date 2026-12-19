"""Contract tests for Firefox Material You stylesheet distribution."""

from __future__ import annotations

import importlib.util
import os
import pathlib
import re
import tempfile
import unittest
from unittest.mock import patch

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SHELL_DIR = REPO_ROOT / "shell"
SCRIPT_PATH = SHELL_DIR / "scripts/theme/sync-firefox-m3.py"
TEMPLATE_DIR = SHELL_DIR / "commons/assets/templates/browser"

_EXPR_RE = re.compile(r"\{\{\s*colors\.([a-z0-9_]+)\.(default|dark|light)\.(hex|rgb_csv)\s*\}\}")


def _load_module():
    spec = importlib.util.spec_from_file_location("sync_firefox_m3", SCRIPT_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


class TestFirefoxM3Sync(unittest.TestCase):
    def test_templates_use_template_expr_subset_and_markers(self) -> None:
        mod = _load_module()
        chrome = (TEMPLATE_DIR / "firefox-userChrome.css").read_text(encoding="utf-8")
        content = (TEMPLATE_DIR / "firefox-userContent.css").read_text(encoding="utf-8")
        self.assertIn(mod.MANAGED_CHROME_MARKER, chrome)
        self.assertIn(mod.MANAGED_CONTENT_MARKER, content)
        for text in (chrome, content):
            cleaned = _EXPR_RE.sub("", text)
            self.assertNotIn("{{", cleaned)
            self.assertNotIn("}}", cleaned)
            self.assertNotIn("<*", cleaned)

    def test_sync_unsync_and_symlink_safety(self) -> None:
        mod = _load_module()
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            cache_dir = root / "cache/nyxuri"
            cache_dir.mkdir(parents=True)
            chrome_css = f"{mod.MANAGED_CHROME_MARKER} */\n:root {{ color: #abcdef; }}\n"
            content_css = f"{mod.MANAGED_CONTENT_MARKER} */\nbody {{ color: #abcdef; }}\n"
            (cache_dir / "firefox-userChrome.css").write_text(chrome_css, encoding="utf-8")
            (cache_dir / "firefox-userContent.css").write_text(content_css, encoding="utf-8")

            ff_root = root / ".mozilla/firefox"
            profile = ff_root / "main.default-release"
            profile.mkdir(parents=True)
            (profile / "prefs.js").write_text("// prefs\n", encoding="utf-8")
            (profile / "user.js").write_text('user_pref("custom.keep", true);\n', encoding="utf-8")

            # Custom non-Nyxuri profile with symlinked chrome dir must be skipped.
            sym_profile = ff_root / "sym.default-release"
            sym_profile.mkdir(parents=True)
            (sym_profile / "prefs.js").write_text("// prefs\n", encoding="utf-8")
            outside = root / "outside"
            outside.mkdir()
            (sym_profile / "chrome").symlink_to(outside)

            # Unadapted Zen profile must not be picked up by default roots.
            zen_profile = root / ".zen/zen.default"
            zen_profile.mkdir(parents=True)
            (zen_profile / "prefs.js").write_text("// prefs\n", encoding="utf-8")

            with patch.dict(
                os.environ,
                {
                    "HOME": str(root),
                    "NYXURI_ORIGINAL_CACHE_HOME": str(root / "cache"),
                    "XDG_CACHE_HOME": str(root / "cache"),
                },
                clear=False,
            ):
                default_found = mod.find_firefox_profiles()
                self.assertIn(profile, default_found)
                self.assertNotIn(zen_profile, default_found)

                res = mod.sync_firefox(roots=[ff_root], cache_dir=cache_dir)
                self.assertEqual(res["syncedProfiles"], [str(profile)])
                self.assertEqual(res["skippedProfiles"], [str(sym_profile)])
                self.assertEqual(list(outside.iterdir()), [])

                self.assertEqual((profile / "chrome/userChrome.css").read_text(encoding="utf-8"), chrome_css)
                self.assertEqual((profile / "chrome/userContent.css").read_text(encoding="utf-8"), content_css)
                user_js = (profile / "user.js").read_text(encoding="utf-8")
                self.assertIn('user_pref("custom.keep", true);', user_js)
                self.assertIn(mod.BLOCK_BEGIN, user_js)
                self.assertIn(mod.PREF_LINE, user_js)
                self.assertIn(mod.BLOCK_END, user_js)

                # Second sync is idempotent and does not duplicate the managed block.
                mod.sync_firefox(roots=[ff_root], cache_dir=cache_dir)
                self.assertEqual((profile / "user.js").read_text(encoding="utf-8").count(mod.BLOCK_BEGIN), 1)

                st = mod.status(roots=[ff_root])
                self.assertEqual(st["firefoxProfiles"], 2)

                # Unsync removes managed files and block while preserving user prefs.
                un = mod.unsync_firefox(roots=[ff_root])
                self.assertEqual(un["cleanedProfiles"], [str(profile)])
                self.assertFalse((profile / "chrome/userChrome.css").exists())
                self.assertFalse((profile / "chrome/userContent.css").exists())
                self.assertEqual(
                    (profile / "user.js").read_text(encoding="utf-8"),
                    'user_pref("custom.keep", true);\n',
                )

    def test_unsync_keeps_unmanaged_user_css(self) -> None:
        mod = _load_module()
        with tempfile.TemporaryDirectory() as tmp:
            ff_root = pathlib.Path(tmp) / ".mozilla/firefox"
            profile = ff_root / "custom.default"
            chrome_dir = profile / "chrome"
            chrome_dir.mkdir(parents=True)
            (profile / "prefs.js").write_text("// prefs\n", encoding="utf-8")
            (chrome_dir / "userChrome.css").write_text("/* my own theme */\n", encoding="utf-8")
            (profile / "user.js").write_text(
                f"{mod.BLOCK_BEGIN}\n{mod.PREF_LINE}\n{mod.BLOCK_END}\n",
                encoding="utf-8",
            )
            mod.unsync_firefox(roots=[ff_root])
            self.assertEqual((chrome_dir / "userChrome.css").read_text(encoding="utf-8"), "/* my own theme */\n")
            self.assertFalse((profile / "user.js").exists())

    def test_architecture_boundaries_preserved(self) -> None:
        template_service = (SHELL_DIR / "services/TemplateService.qml").read_text(encoding="utf-8")
        theme_service = (SHELL_DIR / "services/ThemeService.qml").read_text(encoding="utf-8")
        theme_page = (SHELL_DIR / "plugins/settings/ThemePage.qml").read_text(encoding="utf-8")
        self.assertIn('"SCRIPTS_DIR": Paths.scriptsDir', template_service)
        self.assertIn('"NYXURI_ORIGINAL_CACHE_HOME": Paths.xdgCacheHome', template_service)
        self.assertNotIn("Process {", theme_service)
        self.assertNotIn("firefox", theme_service.lower())
        self.assertNotIn("SettingsRow", theme_page)
        self.assertNotIn("Process {", theme_page)


if __name__ == "__main__":
    unittest.main()
