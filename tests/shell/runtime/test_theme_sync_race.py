"""Regression contracts preventing stale gsettings from reverting themeMode."""

from __future__ import annotations

import unittest

from tests.utils import REPO_ROOT, SHELL_DIR


class ThemeSyncRaceContractTest(unittest.TestCase):
    def setUp(self) -> None:
        self.ui_prefs = (SHELL_DIR / "services" / "UiPreferences.qml").read_text(encoding="utf-8")
        self.theme_svc = (SHELL_DIR / "services" / "ThemeService.qml").read_text(encoding="utf-8")
        self.theme_py = (REPO_ROOT / "nyxuri" / "host" / "theme.py").read_text(encoding="utf-8")

    def test_startup_alignment_waits_for_personalization_loaded(self) -> None:
        start = self.ui_prefs.index("if (!root.startupAligned)")
        block = self.ui_prefs[start:start + 500]
        self.assertIn("if (!PersonalizationConfig.loaded)", block)
        self.assertLess(
            block.index("if (!PersonalizationConfig.loaded)"),
            block.index("root.startupAligned = true;"),
        )

    def test_pending_write_blocks_stale_gsettings_revert(self) -> None:
        self.assertIn('property bool requestedDarkMode: PersonalizationConfig.themeMode === "dark"', self.ui_prefs)
        self.assertIn("_systemThemeWritePendingAck = true;", self.ui_prefs)
        self.assertIn("systemThemeWriter.running || ", self.ui_prefs)
        self.assertIn("_systemThemeWritePendingAck)", self.ui_prefs)
        self.assertIn("ignoring stale system scheme", self.ui_prefs)

    def test_writer_failure_and_timeout_do_not_debounce_revert(self) -> None:
        writer_start = self.ui_prefs.index("id: systemThemeWriter")
        exit_start = self.ui_prefs.index("onExited: exitCode => {", writer_start)
        exit_block = self.ui_prefs[exit_start:exit_start + 900]
        fail_branch = exit_block[:exit_block.index("_lastSyncedDarkMode")]
        self.assertIn("if (exitCode !== 0)", fail_branch)
        self.assertNotIn("themeDebounce.restart()", fail_branch)

        watch_start = self.ui_prefs.index("id: systemThemeWriterSpawnWatch")
        watch_block = self.ui_prefs[watch_start:watch_start + 500]
        self.assertNotIn("themeDebounce.restart()", watch_block)

    def test_theme_transitions_log_origin_source(self) -> None:
        self.assertIn("source=", self.theme_svc)
        self.assertIn("system scheme observed:", self.ui_prefs)
        self.assertIn("theme sync: requested=", self.theme_py)


if __name__ == "__main__":
    unittest.main()
