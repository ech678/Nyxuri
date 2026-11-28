"""T2 Textual TUI: isolation contract + pilot tests for the M1 surface."""

import ast
import asyncio
import io
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
ENGINE = REPO_ROOT / "nyxuri"
TUI = ENGINE / "tui"


def _imports(path: Path):
    tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            yield from (a.name for a in node.names)
        elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
            yield node.module


class TestTextualIsolation(unittest.TestCase):
    def test_textual_only_under_nyxuri_tui(self):
        leaks = []
        for path in ENGINE.rglob("*.py"):
            if path.is_relative_to(TUI) or "_vendor" in path.parts:
                continue
            for name in _imports(path):
                if name.split(".")[0] in ("textual", "rich") or name.startswith("nyxuri.tui"):
                    leaks.append(f"{path.relative_to(REPO_ROOT)}: {name}")
        self.assertEqual(leaks, [])

    def test_engine_asks_through_the_seam(self):
        """Engine modules never import a surface; questions go through nyxuri.system.ask."""
        leaks = []
        for path in ENGINE.rglob("*.py"):
            rel = path.relative_to(ENGINE)
            if rel.parts[0] in ("ui", "tui", "_vendor") or rel.name in ("cli.py", "ask.py"):
                continue
            for name in _imports(path):
                if name.startswith(("nyxuri.ui", "nyxuri.tui")):
                    leaks.append(f"{rel}: {name}")
            source = path.read_text(encoding="utf-8")
            for needle in ("input(", "sys.stdin.readline"):
                if needle in source:
                    leaks.append(f"{rel}: {needle}")
        self.assertEqual(leaks, [])

    def test_engine_imports_without_site_packages(self):
        code = (
            "import sys; sys.path.insert(0, sys.argv[1]);"
            "import nyxuri.cli, nyxuri.deploy.engine;"
            "assert 'textual' not in sys.modules"
        )
        result = subprocess.run(
            [sys.executable, "-I", "-S", "-c", code, str(REPO_ROOT)],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)


class TestRecordColumn(unittest.TestCase):
    def test_column_matches_textual_centering(self):
        from nyxuri.tui.record import column

        self.assertEqual(column(100), (14, 72))
        self.assertEqual(column(75), (1, 72))
        self.assertEqual(column(50), (1, 48))

    def test_record_lines_share_the_left_edge(self):
        from nyxuri.tui.record import Record

        out = io.StringIO()
        with patch("shutil.get_terminal_size", return_value=__import__("os").terminal_size((100, 40))):
            rec = Record(out)
            rec.step("插件工坊")
            rec.result("ok", "done")
        lines = [l for l in out.getvalue().splitlines() if l]
        self.assertEqual(lines[0], " " * 14 + "● 插件工坊")
        self.assertTrue(lines[1].startswith(" " * 16 + "└ "))


class TestPilot(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def _run(self, app, keys, size=(100, 30)):
        async def drive():
            async with app.run_test(size=size) as pilot:
                await pilot.pause()
                for key in keys:
                    await pilot.press(key)
                    await pilot.pause()
            return app.return_value

        return asyncio.run(drive())

    def test_workshop_column_is_centered(self):
        from nyxuri.tui.workshop import Workshop

        async def drive():
            app = Workshop()
            async with app.run_test(size=(100, 30)) as pilot:
                await pilot.pause()
                return app.query_one("#column").region

        region = asyncio.run(drive())
        self.assertEqual((region.x, region.width), (14, 72))

    def test_wordmark_is_centered_and_redrawn_with_the_area(self):
        from nyxuri.tui.app import WORDMARK
        from nyxuri.tui.workshop import Workshop

        art_width = len(WORDMARK.splitlines()[0])

        async def drive(size):
            app = Workshop()
            async with app.run_test(size=size) as pilot:
                await pilot.pause()
                art = app.query_one("#wordmark-art")
                return art.display, art.content_region, app.query_one("#column").region

        shown, art, col = asyncio.run(drive((100, 40)))
        self.assertTrue(shown)
        pad_left = art.x - col.x + (art.width - art_width) // 2
        self.assertLessEqual(abs(pad_left - (col.width - art_width - pad_left)), 1)
        for size in ((56, 40), (100, 18)):
            self.assertFalse(asyncio.run(drive(size))[0], size)

    def test_workshop_switch_keys(self):
        from nyxuri.deploy import catalog
        from nyxuri.tui.workshop import Workshop

        ids = sorted(catalog.plugin_ids())
        self.assertEqual(self._run(Workshop(), ["j", "o"]), ("on", ids[1]))
        self.assertEqual(self._run(Workshop(), ["f"]), ("off", ids[0]))
        self.assertEqual(self._run(Workshop(), ["enter"]), ("on", ids[0]))

    def test_escape_and_ctrl_c(self):
        from nyxuri.tui.app import CANCEL
        from nyxuri.tui.workshop import Workshop

        self.assertIsNone(self._run(Workshop(), ["escape"]))
        self.assertEqual(self._run(Workshop(), ["ctrl+c"]), CANCEL)

    def test_destructive_confirm_defaults_to_cancel(self):
        from nyxuri.tui.app import Confirm

        self.assertEqual(self._run(Confirm(["body"], ["取消", "停用"]), ["enter"]), 0)
        self.assertEqual(self._run(Confirm(["body"], ["取消", "停用"]), ["2"]), 1)

    def test_switch_off_cancel_never_touches_engine(self):
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        s = flow.Session(Record(io.StringIO()))
        with patch.object(s, "confirm", return_value=0), \
                patch("nyxuri.deploy.engine.plugin_off") as off:
            flow._switch_off(s, "kitty")
        off.assert_not_called()

    def test_switch_on_reports_engine_steps(self):
        from nyxuri.deploy.engine import Step
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        out = io.StringIO()
        s = flow.Session(Record(out))
        with patch("nyxuri.deploy.engine.missing_packages", return_value=[]), \
                patch("nyxuri.deploy.engine.plugin_on", return_value=[Step("kitty", True, "enabled")]) as on:
            flow._switch_on(s, "kitty")
        self.assertEqual(on.call_args.args, ("kitty",))
        self.assertIn("install_packages", on.call_args.kwargs)
        self.assertIn("✓", out.getvalue())

    def test_choose_skips_group_headers(self):
        from nyxuri.tui.app import Choose

        items = [("a", "G1"), ("b", None), ("c", "G2")]
        self.assertEqual(self._run(Choose("t", items), ["enter"]), 0)
        self.assertEqual(self._run(Choose("t", items), ["down", "down", "enter"]), 2)
        self.assertEqual(self._run(Choose("t", items), ["3"]), 2)
        self.assertIsNone(self._run(Choose("t", items), ["escape"]))

    def test_checklist_toggles_radio_and_all(self):
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import CANCEL, Checklist

        def entries():
            return [
                CheckboxEntry("sep", "Group", is_separator=True),
                CheckboxEntry("niri", "niri", checked=True, radio_group="wm"),
                CheckboxEntry("mango", "mango", radio_group="wm"),
                CheckboxEntry("kitty", "kitty"),
            ]

        self.assertEqual(self._run(Checklist("t", entries()), ["enter"]), ["niri"])
        self.assertEqual(self._run(Checklist("t", entries()), ["down", "space", "enter"]), ["mango"])
        self.assertEqual(self._run(Checklist("t", entries()), ["a", "enter"]), ["niri", "kitty"])
        self.assertEqual(self._run(Checklist("t", entries()), ["3", "enter"]), ["niri", "kitty"])
        self.assertIsNone(self._run(Checklist("t", entries()), ["escape"]))
        self.assertEqual(self._run(Checklist("t", entries()), ["ctrl+c"]), CANCEL)

    def test_text_prompt(self):
        from nyxuri.tui.app import TextPrompt

        self.assertEqual(self._run(TextPrompt("note"), ["h", "i", "enter"]), "hi")
        self.assertIsNone(self._run(TextPrompt("note"), ["q", "escape"]))

    def test_tail_streams_and_returns_code(self):
        from nyxuri.tui.app import Tail

        async def drive():
            app = Tail("t", [sys.executable, "-c", "print('one'); print('two'); raise SystemExit(3)"], 30)
            async with app.run_test(size=(100, 30)) as pilot:
                for _ in range(100):
                    await pilot.pause(0.05)
                    if app.return_value is not None:
                        break
            return app.return_value

        self.assertEqual(asyncio.run(drive()), (3, ["one", "two"]))


class TestBackend(unittest.TestCase):
    """The Textual answer to the ask seam: no engine question falls to line mode."""

    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)
        from nyxuri.tui.backend import TuiBackend
        from nyxuri.tui.record import Record

        self.out = io.StringIO()
        self.backend = TuiBackend(Record(self.out))

    def _answer(self, answer):
        return patch("nyxuri.tui.backend.TuiBackend._answer", return_value=answer)

    def test_destructive_confirm_focuses_cancel(self):
        with patch("nyxuri.tui.backend.Confirm") as box, \
                patch.object(box.return_value, "run_inline", return_value=1):
            self.assertTrue(self.backend.confirm("purge_prompt", "n", True))
        body, choices, focus = box.call_args.args
        self.assertEqual(focus, 0)
        self.assertNotIn("[y/N]", body[0])

    def test_cancelled_answers_are_safe_and_marked(self):
        from nyxuri.system.ask import CheckboxEntry, CheckboxList, Menu, MenuItem
        from nyxuri.tui.app import CANCEL

        with patch("nyxuri.tui.backend.Confirm.run_inline", return_value=CANCEL):
            self.assertFalse(self.backend.confirm("delete_prompt", "y", False))
        self.assertTrue(self.backend.cancelled)
        with self._answer(CANCEL):
            menu = Menu("menu_title", [MenuItem("a"), MenuItem("b")])
            self.assertEqual(self.backend.select(menu, 0), 1)
            chk = CheckboxList("clean_menu_title", [CheckboxEntry("x", "x")])
            self.assertIsNone(self.backend.checklist(chk, False))
            self.assertIsNone(self.backend.text("snapshot_note_prompt"))

    def test_seam_routes_to_installed_backend(self):
        from nyxuri.system import ask

        ask.set_backend(self.backend)
        self.addCleanup(ask.set_backend, None)
        with self._answer(["x"]), patch("builtins.input") as raw:
            chk = ask.CheckboxList("clean_menu_title", [ask.CheckboxEntry("x", "x")])
            self.assertEqual(chk.run(), ["x"])
        raw.assert_not_called()

    def test_unattended_package_command_gets_a_tail(self):
        argv = ["sudo", "pacman", "-S", "--needed", "--noconfirm", "fish"]
        with patch("nyxuri.tui.backend.subprocess.run") as run, \
                patch("nyxuri.tui.backend.Tail") as tail, \
                patch.object(tail.return_value, "run_inline", return_value=(0, ["ok"])):
            run.return_value = subprocess.CompletedProcess(["sudo", "-v"], 0)
            self.assertEqual(self.backend.run(argv, 60).returncode, 0)
        run.assert_called_once_with(["sudo", "-v"], check=False)
        self.assertEqual(tail.call_args.args[1], ["sudo", "-n", "pacman", "-S", "--needed", "--noconfirm", "fish"])
        self.assertIn("✓", self.out.getvalue())

    def test_failed_tail_lands_in_the_record(self):
        argv = ["paru", "-S", "--noconfirm", "x"]
        self.backend.sudo_ready = True
        with patch("nyxuri.tui.backend.Tail") as tail, \
                patch.object(tail.return_value, "run_inline", return_value=(1, ["error: target not found"])):
            self.assertEqual(self.backend.run(argv, 60).returncode, 1)
        self.assertIn("error: target not found", self.out.getvalue())

    def test_interactive_commands_own_the_terminal(self):
        with patch("nyxuri.tui.backend.subprocess.run") as run:
            run.return_value = subprocess.CompletedProcess([], 0)
            self.backend.run(["sudo", "pacman", "-Syu"], 60)
        run.assert_called_once_with(["sudo", "pacman", "-Syu"], check=False, text=True, timeout=60)


class TestFlow(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def test_every_cli_verb_has_a_tui_entry(self):
        from nyxuri.cli import COMMANDS
        from nyxuri.tui import flow

        entries = {action for _, group in flow.MENU for _, action in group}
        self.assertEqual(set(COMMANDS) - flow.NOT_IN_TUI, set(flow.VERBS))
        self.assertLessEqual(set(flow.VERBS.values()), entries)

    def test_menu_labels_resolve_in_both_languages(self):
        from nyxuri.system import i18n
        from nyxuri.tui import flow

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        for lang in ("zh", "en"):
            i18n.set_lang(lang)
            items, actions = flow.menu_items()
            self.assertEqual(len(items), len(actions))
            for label, header in items:
                self.assertFalse(label.startswith("tui_"), label)

    def test_act_answers_engine_questions_in_the_activity_area(self):
        from nyxuri.system import ask
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        out = io.StringIO()
        s = flow.Session(Record(out))

        def engine_step():
            print("\033[H\033[Jworking")
            return ask.prompt_confirm("purge_prompt", "n", destructive=True)

        with patch.object(s.backend, "confirm", return_value=True) as answered, \
                patch("builtins.input") as raw, patch.object(sys, "stdout", out):
            self.assertTrue(s.act(engine_step))
        answered.assert_called_once()
        raw.assert_not_called()
        self.assertIsInstance(ask.get_backend(), ask.LineBackend)
        self.assertNotIn("\033[H", out.getvalue())
        self.assertIn("working", out.getvalue())

    def test_ctrl_c_inside_engine_unwinds(self):
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        s = flow.Session(Record(io.StringIO()))

        def engine_step():
            s.backend.cancelled = True
            return False

        with self.assertRaises(flow.Cancelled):
            s.act(engine_step)

    def test_main_menu_dispatches_and_returns(self):
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        s = flow.Session(Record(io.StringIO()))
        _, actions = flow.menu_items()
        seen = []
        target = actions.index(flow.doctor)
        with patch.object(s, "ask", side_effect=[target, None]), \
                patch.object(flow, "MENU", tuple((g, tuple((k, (lambda s, a=a: seen.append(a)) if a is flow.doctor else a)
                                                          for k, a in e)) for g, e in flow.MENU)):
            flow.main_menu(s)
        self.assertEqual(seen, [flow.doctor])

    def test_snapshot_create_passes_the_note(self):
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        s = flow.Session(Record(io.StringIO()))
        with patch.object(s, "choose", side_effect=[0, None]), \
                patch.object(s, "text", return_value="before tweak"), \
                patch("nyxuri.state.backup_configs", return_value=Path("/x")) as make:
            flow.snapshots(s)
        make.assert_called_once_with(note="before tweak", interactive=True)

    def test_uninstall_purge_routes_to_all(self):
        from nyxuri.tui import flow
        from nyxuri.tui.record import Record

        s = flow.Session(Record(io.StringIO()))
        with patch.object(s, "choose", return_value=1), \
                patch("nyxuri.state.uninstall_nyxuri", return_value=True) as go:
            flow.uninstall(s)
        go.assert_called_once_with("all")

if __name__ == "__main__":
    unittest.main()
