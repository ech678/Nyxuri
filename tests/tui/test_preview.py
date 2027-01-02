"""Tests for zero-side-effect developer preview mode (`nyxuri preview`)."""

import asyncio
import unittest
from unittest.mock import patch

from nyxuri.cli import COMMANDS, _is_lock_free_command
from nyxuri.state import store
from nyxuri.system.i18n import get_lang, set_lang
from nyxuri.tui.app import NyxuriApp
from nyxuri.tui.preview import PreviewHubScreen, SCENARIOS, list_scenes, make_scene_screen
from tests.utils import TempEnv


class TestPreviewMode(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def test_cli_registers_lock_free_preview_verb(self):
        self.assertIn("preview", COMMANDS)
        self.assertTrue(_is_lock_free_command(["preview"]))
        self.assertTrue(_is_lock_free_command(["preview", "oobe"]))

    def test_all_documented_scenes_instantiate_without_disk_writes(self):
        state_file = store.store_path()
        self.assertFalse(state_file.exists())
        for scene in list_scenes():
            scr = make_scene_screen(scene)
            self.assertIsNotNone(scr, f"scene failed to construct: {scene}")
        self.assertIsNone(make_scene_screen("nonexistent-scene"))
        self.assertFalse(state_file.exists())

    def test_preview_hub_cycles_scenarios_and_toggles_language(self):
        orig_lang = get_lang()
        self.addCleanup(set_lang, orig_lang)
        set_lang("zh")

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: PreviewHubScreen("quickshell-fallback"))
            async with app.run_test(size=(104, 34)) as pilot:
                await pilot.pause(0.1)
                self.assertIn("quickshell-fallback", str(app.screen.query_one("#welcome-env").content))
                await pilot.press("s")
                await pilot.pause(0.05)
                self.assertIn(SCENARIOS[1], str(app.screen.query_one("#welcome-env").content))
                await pilot.press("l")
                await pilot.pause(0.05)
                self.assertEqual(get_lang(), "en")
                await pilot.press("q")
                await pilot.pause(0.05)

        asyncio.run(drive())
        self.assertFalse(store.store_path().exists())

    def test_preview_hub_opens_oobe_and_returns_on_esc(self):
        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: PreviewHubScreen())
            async with app.run_test(size=(104, 34)) as pilot:
                await pilot.pause(0.1)
                await pilot.press("enter")
                await pilot.pause(0.1)
                self.assertEqual(type(app.screen).__name__, "WelcomeScreen")
                await pilot.press("q")
                await pilot.pause(0.05)

        asyncio.run(drive())

    def test_run_preview_unknown_scene_returns_2(self):
        from nyxuri.tui.preview import run_preview

        self.assertEqual(run_preview("unknown"), 2)

    def test_cmd_preview_rejects_bad_flag(self):
        from nyxuri.cli import _cmd_preview

        with patch("sys.stderr"), self.assertRaises(SystemExit) as cm:
            _cmd_preview(["--bogus"])
        self.assertEqual(cm.exception.code, 2)

    def test_mock_wizard_follows_active_lang(self):
        import re
        from nyxuri.tui.preview import build_mock_wizard

        orig_lang = get_lang()
        self.addCleanup(set_lang, orig_lang)
        cjk = re.compile(r"[\u4e00-\u9fff]")

        set_lang("en")
        st_en, _pf_en = build_mock_wizard("quickshell-fallback")
        texts_en = [
            *st_en.wm_states.values(),
            *st_en.wm_summaries.values(),
            *(c.summary for c in (*st_en.core_apps, *st_en.opt_apps)),
            *(c.state_label for c in (*st_en.core_apps, *st_en.opt_apps)),
        ]
        self.assertTrue(all(not cjk.search(s) for s in texts_en), [s for s in texts_en if cjk.search(s)])

        set_lang("zh")
        st_zh, _pf_zh = build_mock_wizard("quickshell-fallback")
        texts_zh = [
            *st_zh.wm_states.values(),
            *st_zh.wm_summaries.values(),
            *(c.summary for c in (*st_zh.core_apps, *st_zh.opt_apps)),
            *(c.state_label for c in (*st_zh.core_apps, *st_zh.opt_apps)),
        ]
        self.assertTrue(all(cjk.search(s) for s in texts_zh), [s for s in texts_zh if not cjk.search(s)])


if __name__ == "__main__":
    unittest.main()
