import asyncio
import contextlib
import io
import pathlib
import tomllib
import unittest
from unittest.mock import patch

from nyxuri.system import i18n
from nyxuri.tui.flows import ops as flow_ops
from tests.utils import TempEnv

ROOT = pathlib.Path(__file__).resolve().parents[2]
TRANSLATIONS = ROOT / "nyxuri" / "translations.toml"

SHELL_KEYS = (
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
         patch.object(flow_ops, "run_outcome_task", side_effect=fake_task), \
         patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=[]), \
         patch("nyxuri.host.shell.probe_running_shell", return_value=("none", None)):
        flow_ops.shell(FakeSession(choices, texts))
    return calls


class ShellMenuContracts(unittest.TestCase):
    def test_translations_cover_both_languages(self):
        data = tomllib.loads(TRANSLATIONS.read_text(encoding="utf-8"))
        for key in SHELL_KEYS:
            self.assertIn(key, data, "missing translation key " + key)
            self.assertTrue(str(data[key].get("zh", "")).strip(), key + " missing zh")
            self.assertTrue(str(data[key].get("en", "")).strip(), key + " missing en")

    def test_shell_status_dispatch(self):
        calls = dispatched_commands([0, None])
        self.assertEqual(len(calls), 1)
        title, fn, args, _ = calls[0]
        self.assertIs(fn, flow_ops._shell_status_task)
        self.assertEqual(args, ())

    def test_shell_switch_targets(self):
        expectations = {
            1: ("noctalia", None),
            2: ("nyxuri-shell", None),
            4: (),
        }
        for index, expected_args in expectations.items():
            calls = dispatched_commands([index, None])
            self.assertEqual(len(calls), 1, index)
            if index == 4:
                self.assertIs(calls[0][1], flow_ops._shell_restart_task)
            else:
                self.assertIs(calls[0][1], flow_ops._shell_switch_task)
            self.assertEqual(calls[0][2], expected_args, index)

    def test_shell_custom_binary(self):
        calls = dispatched_commands([3, None], ["/tmp/custom-nyxuri-shell"])
        self.assertEqual(len(calls), 1)
        self.assertIs(calls[0][1], flow_ops._shell_switch_task)
        self.assertEqual(calls[0][2], ("nyxuri-shell", "/tmp/custom-nyxuri-shell"))

    def test_shell_status_task_renders_ops_snapshot(self):
        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        snapshot = {
            "active": "nyxuri-shell",
            "custom_bin": "/bin/sh",
            "effective_bin": "/bin/sh",
            "bin_ready": True,
            "running_name": "none",
            "running_pid": None,
            "runtime": None,
            "log_path": None,
            "log_tail": [],
        }
        out = io.StringIO()
        with TempEnv(), patch("nyxuri.ops.shell_snapshot", return_value=snapshot), \
             contextlib.redirect_stdout(out):
            rc = flow_ops._shell_status_task()
        self.assertEqual(rc, 0)
        text = out.getvalue()
        self.assertNotIn("EXPERIMENTAL", text)
        self.assertIn("Nyxuri Shell Binary: /bin/sh", text)

    def test_shell_status_task_prints_shared_lines(self):
        from nyxuri import ops

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        snapshot = {
            "active": "nyxuri-shell",
            "custom_bin": "/bin/sh",
            "effective_bin": "/bin/sh",
            "bin_ready": True,
            "running_name": "nyxuri-shell",
            "running_pid": 4321,
            "runtime": {
                "stage": "IPC_READY",
                "units": {"loaded": 3, "declared": 5},
                "tripped_units": [{"unit": "shell.dock", "reason": "empty"}],
            },
            "log_path": None,
            "log_tail": [],
        }
        out = io.StringIO()
        with TempEnv(), patch("nyxuri.ops.shell_snapshot", return_value=snapshot), \
             contextlib.redirect_stdout(out):
            rc = flow_ops._shell_status_task()
        self.assertEqual(rc, 0)
        self.assertEqual(
            out.getvalue().splitlines(),
            ops.shell_status_lines(snapshot, tui_mode=True),
        )

    def test_shell_switch_task_uses_ops_service(self):
        out = io.StringIO()
        with TempEnv(), patch("nyxuri.ops.shell_switch", return_value=(True, "ok")) as switch, \
             contextlib.redirect_stdout(out):
            rc = flow_ops._shell_switch_task("noctalia", None)
        self.assertEqual(rc, 0)
        switch.assert_called_once_with("noctalia", None)
        self.assertIn("ok", out.getvalue())

    def test_doctor_task_uses_ops_and_doctor(self):
        out = io.StringIO()
        with TempEnv(), \
             patch("nyxuri.ops.audit_report", return_value=({"kitty": "Synced"}, None)) as report, \
             patch("nyxuri.host.doctor.run_doctor") as checkup, \
             contextlib.redirect_stdout(out):
            rc = flow_ops._doctor_task()
        self.assertEqual(rc, 0)
        report.assert_called_once_with(None)
        checkup.assert_called_once()
        self.assertIn("kitty", out.getvalue())

    def test_doctor_task_prints_shared_audit_lines(self):
        from nyxuri import ops

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        report = {"kitty": "Synced", "fish": "Drifted", "ghost": "Ghost"}
        out = io.StringIO()
        with TempEnv(), \
             patch("nyxuri.ops.audit_report", return_value=(report, None)), \
             patch("nyxuri.host.doctor.run_doctor"), \
             contextlib.redirect_stdout(out):
            rc = flow_ops._doctor_task()
        self.assertEqual(rc, 0)
        self.assertEqual(out.getvalue().splitlines(), ops.audit_lines(report, tui_mode=True))

    def test_doctor_task_reports_unknown_plugin_on_stderr(self):
        err = io.StringIO()
        with TempEnv(), \
             patch("nyxuri.ops.audit_report", return_value=({}, "bogus")), \
             patch("nyxuri.host.doctor.run_doctor") as checkup, \
             contextlib.redirect_stderr(err):
            rc = flow_ops._doctor_task()
        self.assertEqual(rc, 2)
        self.assertIn("bogus", err.getvalue())
        checkup.assert_not_called()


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
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.shell_modal import ShellModal
        from nyxuri.tui.widgets import SpineList

        calls = []

        def fake_task(session, title, fn, *args, **kwargs):
            calls.append((title, fn, args))
            return True

        fake_snap = {
            "active": "nyxuri-shell",
            "running_name": "nyxuri-shell",
            "running_pid": 4321,
            "runtime": {"stage": "READY"},
            "qs_bin": "/opt/qs-rs/bin/qs",
            "qs_runtime": "qs-rs",
            "missing_shell_pkgs": [],
            "qs_rs_migration_needed": False,
            "issues": [],
            "status": "ok",
        }

        with TempEnv():
            with patch.object(flow_ops, "run_outcome_task", side_effect=fake_task), \
                 patch("nyxuri.ops.shell_snapshot", return_value=fake_snap), \
                 patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "nyxuri-shell", "shell_running": True, "qs_runtime": "qs-rs", "missing_shell_pkgs": [], "qs_rs_migration_needed": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause()
                    if type(app.screen).__name__ == "WelcomeScreen":
                        welcome = app.screen.query_one(SpineList)
                        highlighted = await self._highlight_containing(pilot, welcome, ("Skip", "跳过"))
                        self.assertTrue(highlighted, "welcome skip not reachable")
                        await pilot.press("enter")
                        self.assertTrue(await self._wait_for_screen(pilot, app, "WorkspaceScreen"))

                    ov_list = app.screen.query_one("#overview-list", SpineList)
                    highlighted = await self._highlight_containing(pilot, ov_list, ("Shell", "外壳"))
                    self.assertTrue(highlighted, "Shell entry not reachable")
                    await pilot.press("enter")
                    self.assertTrue(await self._wait_for_screen(pilot, app, "ShellModal"))
                    self.assertIsInstance(app.screen, ShellModal)

                    shell_menu = app.screen.query_one("#shell-action-list", SpineList)
                    highlighted = await self._highlight_containing(pilot, shell_menu, ("Noctalia",))
                    self.assertTrue(highlighted, "Noctalia switch entry not reachable")
                    await pilot.press("enter")

                    for _ in range(120):
                        await pilot.pause()
                        await asyncio.sleep(0.05)
                        if calls:
                            break

        self.assertTrue(calls, "shell action never dispatched")
        self.assertIs(calls[0][1], flow_ops._shell_switch_task)
        self.assertEqual(calls[0][2], ("noctalia", None))


if __name__ == "__main__":
    unittest.main()
