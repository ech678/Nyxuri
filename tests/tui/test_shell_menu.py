import asyncio
import pathlib
import tomllib
import unittest
from unittest.mock import patch

from nyxuri import cli
from nyxuri.tui import flow
from tests.utils import TempEnv

ROOT = pathlib.Path(__file__).resolve().parents[2]
TRANSLATIONS = ROOT / "nyxuri" / "translations.toml"

SHELL_KEYS = (
    "tui_menu_look",
    "tui_menu_shell",
    "tui_shell_title",
    "tui_shell_status",
    "tui_shell_noctalia",
    "tui_shell_nyxuri",
    "tui_shell_bin",
    "tui_shell_bin_prompt",
    "tui_shell_restart",
    "tui_shell_body",
)


class FakeSession:
    def __init__(self, choices, texts=()):
        self.choices = list(choices)
        self.texts = list(texts)
        self.screens = []

    def choose(self, title, labels, focus=0, body=()):
        self.screens.append((title, tuple(labels)))
        if not self.choices:
            return None
        return self.choices.pop(0)

    def text(self, prompt, allow_empty=True):
        if not self.texts:
            return ""
        return self.texts.pop(0)

    def loading(self, _label, fn, *args, **kwargs):
        return fn(*args, **kwargs)

    def confirm(self, _body, _choices, default=0):
        return default


def dispatched_commands(choices, texts=()):
    calls = []

    def fake_task(session, title, fn, *args, **kwargs):
        calls.append((title, fn, args, kwargs))
        return True

    with TempEnv(), \
         patch.object(flow, "_run_outcome_task", side_effect=fake_task), \
         patch("nyxuri.system.shell.missing_nyxuri_shell_packages", return_value=[]), \
         patch("nyxuri.system.shell.probe_running_shell", return_value=("none", None)):
        flow.shell(FakeSession(choices, texts))
    return calls


class ShellMenuContracts(unittest.TestCase):
    def test_translations_cover_both_languages(self):
        data = tomllib.loads(TRANSLATIONS.read_text(encoding="utf-8"))
        for key in SHELL_KEYS:
            self.assertIn(key, data, "missing translation key " + key)
            self.assertTrue(str(data[key].get("zh", "")).strip(), key + " missing zh")
            self.assertTrue(str(data[key].get("en", "")).strip(), key + " missing en")

    def test_menu_look_exposes_desktop_shell(self):
        captured = {}

        def fake_submenu(session, title_key, items_spec, body_key=""):
            captured["title"] = title_key
            captured["items"] = list(items_spec)

        with patch.object(flow, "_submenu", side_effect=fake_submenu):
            flow.look(FakeSession([]))
        self.assertEqual(captured["title"], "tui_menu_look")
        keys = [key for key, _ in captured["items"]]
        self.assertIn("tui_menu_shell", keys)
        shell_action = dict(captured["items"])["tui_menu_shell"]
        self.assertIs(shell_action, flow.shell)

    def test_shell_status_dispatch(self):
        calls = dispatched_commands([0, None])
        self.assertEqual(len(calls), 1)
        title, fn, args, _ = calls[0]
        self.assertIs(fn, cli._cmd_shell)
        self.assertEqual(args, (["status"],))

    def test_shell_switch_targets(self):
        expectations = {
            1: (["set", "noctalia"],),
            2: (["set", "nyxuri-shell"],),
            4: (["restart"],),
        }
        for index, expected_args in expectations.items():
            calls = dispatched_commands([index, None])
            self.assertEqual(len(calls), 1, index)
            self.assertIs(calls[0][1], cli._cmd_shell)
            self.assertEqual(calls[0][2], expected_args, index)

    def test_shell_custom_binary(self):
        calls = dispatched_commands([3, None], ["/tmp/custom-nyxuri-shell"])
        self.assertEqual(len(calls), 1)
        self.assertIs(calls[0][1], cli._cmd_shell)
        self.assertEqual(calls[0][2], (["set", "nyxuri-shell", "/tmp/custom-nyxuri-shell"],))


class ShellMenuPilotTest(unittest.IsolatedAsyncioTestCase):
    async def _wait_for_screen(self, pilot, app, name, attempts=160):
        for _ in range(attempts):
            await pilot.pause()
            await asyncio.sleep(0.05)
            if type(app.screen).__name__ == name:
                return True
        return False

    async def _highlight_containing(self, pilot, rows, needles, attempts=16):
        if isinstance(needles, str):
            needles = (needles,)
        for _ in range(attempts):
            index = rows.highlighted
            if index is not None:
                prompt = str(rows.get_option_at_index(index).prompt)
                if any(needle in prompt for needle in needles):
                    return prompt
            await pilot.press("j")
            await pilot.pause()
        return ""

    async def test_look_desktop_shell_status_dispatch(self):
        from nyxuri.tui.app import NyxuriApp, PointerList

        calls = []

        def fake_task(session, title, fn, *args, **kwargs):
            calls.append((title, fn, args))
            return True

        with TempEnv():
            with patch.object(flow, "_run_outcome_task", side_effect=fake_task):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause()
                    if type(app.screen).__name__ == "WelcomeScreen":
                        welcome = app.screen.query_one(PointerList)
                        highlighted = await self._highlight_containing(pilot, welcome, ("Skip", "跳过"))
                        self.assertTrue(highlighted, "welcome skip not reachable")
                        await pilot.press("enter")
                        self.assertTrue(await self._wait_for_screen(pilot, app, "MainMenuScreen"))

                    menu = app.screen.query_one(PointerList)
                    highlighted = await self._highlight_containing(pilot, menu, ("Look", "外观"))
                    self.assertTrue(highlighted, "Look entry not reachable")
                    await pilot.press("enter")
                    self.assertTrue(await self._wait_for_screen(pilot, app, "ChooseScreen"))

                    look_menu = app.screen.query_one(PointerList)
                    highlighted = await self._highlight_containing(pilot, look_menu, ("Desktop shell", "桌面外壳"))
                    self.assertTrue(highlighted, "Desktop shell entry not reachable")
                    await pilot.press("enter")
                    self.assertTrue(await self._wait_for_screen(pilot, app, "ChooseScreen"))

                    shell_menu = app.screen.query_one(PointerList)
                    highlighted = await self._highlight_containing(pilot, shell_menu, ("Status", "查看状态"))
                    self.assertTrue(highlighted, "Shell status entry not reachable")
                    await pilot.press("enter")

                    for _ in range(120):
                        await pilot.pause()
                        await asyncio.sleep(0.05)
                        if calls:
                            break

        self.assertTrue(calls, "shell action never dispatched")
        self.assertIs(calls[0][1], cli._cmd_shell)
        self.assertEqual(calls[0][2], (["status"],))


if __name__ == "__main__":
    unittest.main()
