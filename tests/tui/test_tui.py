"""T2 Textual TUI: isolation contract, centering, TaskScreen, backend, and flow tests."""

import ast
import asyncio
import io
import subprocess
import sys
import time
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
            handoff_seam = path.name == "cli.py"
            for name in _imports(path):
                if name.split(".")[0] in ("textual", "rich"):
                    leaks.append(f"{path.relative_to(REPO_ROOT)}: {name}")
                elif name.startswith("nyxuri.tui") and not handoff_seam:
                    leaks.append(f"{path.relative_to(REPO_ROOT)}: {name}")
        self.assertEqual(leaks, [])

    def test_engine_asks_through_the_seam(self):
        """Engine modules never import a surface; questions go through nyxuri.system.ask."""
        leaks = []
        for path in ENGINE.rglob("*.py"):
            rel = path.relative_to(ENGINE)
            if rel.parts[0] in ("tui", "_vendor") or rel.name in ("cli.py", "ask.py"):
                continue
            for name in _imports(path):
                if name.startswith("nyxuri.tui"):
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


class TestLivingPathDisplay(unittest.TestCase):
    def test_detail_and_unit_meta_use_living_path(self):
        from nyxuri.tui.flows import core
        from nyxuri.tui.workshop import detail_info

        with TempEnv() as env:
            pictures = env.home / "Pictures"
            with patch("nyxuri.system.env.get_pics_dir", return_value=pictures):
                self.assertEqual(detail_info("wallpapers").path, "~/Pictures/Wallpapers")
                self.assertEqual(core._unit_meta("wallpapers")[2], "~/Pictures/Wallpapers")
            self.assertEqual(detail_info("theme").path, "~/.config/nyxuri/templates")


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
            rec.line("● 插件工坊")
            rec.result("ok", "done")
        lines = [l for l in out.getvalue().splitlines() if l]
        self.assertEqual(lines[0], " " * 14 + "● 插件工坊")
        self.assertTrue(lines[1].startswith(" " * 16 + "└ "))

    def test_sanitize_line_strips_cli_noise(self):
        from nyxuri.tui.record import sanitize_line

        self.assertEqual(sanitize_line("\033[H\033[J:: Changes to apply:"), "● Changes to apply:")
        self.assertEqual(sanitize_line("  [✓] Configs: 10 installed"), "  ✓ Configs: 10 installed")
        self.assertEqual(sanitize_line("  [·] niri: already enabled"), "  · niri: already enabled")
        self.assertEqual(sanitize_line("\033[2m[•]\033[0m niri: already enabled"), "\033[2m·\033[0m niri: already enabled")
        self.assertEqual(sanitize_line("[\033[33m!\033[0m] check"), "\033[33m!\033[0m check")


class TestPilot(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def _run_screen(self, screen_factory, keys, size=(100, 36)):
        from nyxuri.tui.app import NyxuriApp

        async def drive():
            app = NyxuriApp(initial_screen_factory=screen_factory)
            async with app.run_test(size=size) as pilot:
                await pilot.pause()
                for key in keys:
                    await pilot.press(key)
                    await pilot.pause()
            return app.return_value

        return asyncio.run(drive())

    def test_screens_are_horizontally_and_vertically_centered(self):
        from nyxuri.state import store
        from nyxuri.tui.app import ChooseScreen, NyxuriApp

        store.mark_onboarded()

        async def measure(factory, selector, size=(100, 40)):
            app = NyxuriApp(initial_screen_factory=factory)
            async with app.run_test(size=size) as pilot:
                await pilot.pause()
                col = app.screen.query_one(selector).region
                hint = app.screen.query_one(".hint").region
                return col, hint, len(app.screen.query("Footer"))

        col, hint, footers = asyncio.run(
            measure(lambda: ChooseScreen("Title", [("Item A", None), ("Item B", None)]), "#modal-column", (100, 40))
        )
        self.assertEqual(footers, 0)
        self.assertEqual((col.x, col.width), (14, 72))
        self.assertEqual(hint.x, col.x)
        self.assertGreater(col.y, 0)

        async def measure_root(size=(100, 40)):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=size) as pilot:
                    await pilot.pause()
                    return (
                        app.screen.query_one("#stage").region,
                        app.screen.query_one("#toast-footer").region,
                        len(app.screen.query("Footer")),
                    )

        root_col, root_hint, root_footers = asyncio.run(measure_root((100, 40)))
        self.assertEqual(root_footers, 0)
        self.assertEqual((root_col.x, root_col.width), (4, 92))
        self.assertEqual(root_hint.x, root_col.x)
        self.assertLessEqual(root_hint.bottom, 40)

    def test_wordmark_responsive_breakpoints(self):
        from nyxuri.tui.app import WORDMARK, NyxuriApp

        art_width = len(WORDMARK.splitlines()[0])

        async def drive(size):
            app = NyxuriApp()
            async with app.run_test(size=size) as pilot:
                await pilot.pause()
                art = app.screen.query_one("#wordmark-art")
                return art.display, art.content_region, app.screen.query_one("#welcome-stage").region

        shown, art, col = asyncio.run(drive((100, 40)))
        self.assertTrue(shown)
        pad_left = art.x - col.x + (art.width - art_width) // 2
        self.assertLessEqual(abs(pad_left - (col.width - art_width - pad_left)), 1)
        for size in ((56, 40), (100, 22)):
            self.assertFalse(asyncio.run(drive(size))[0], size)

    def test_workspace_plugin_keys_and_detail_cache(self):
        from nyxuri.deploy import catalog
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()
        ids = sorted(catalog.plugin_ids())
        cache = {}
        pane = PluginsPane(cache=cache)
        pane._get_detail_info("kitty")
        self.assertIn("details", cache)

        calls = []

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    for _ in range(50):
                        await pilot.pause(0.02)
                        if pane._has_audit:
                            break
                    with patch.object(PluginsPane, "switch", side_effect=lambda verb: calls.append(verb)):
                        for key in ("o", "f", "u", "d", "a", "c", "M", "U", "x", "e", "i"):
                            await pilot.press(key)
                            await pilot.pause(0.02)
                    with patch("nyxuri.deploy.engine.audit_plugins", return_value={ids[0]: "Drifted"}) as audit:
                        await pilot.press("r")
                        for _ in range(50):
                            await pilot.pause(0.02)
                            if audit.called:
                                break
                    audit.assert_called_once()

        asyncio.run(drive())
        self.assertEqual(
            calls,
            ["on", "off", "use", "doctor", "add", "check_updates", "update_all", "update_plugin", "remove_plugin", "edit_repo", "manual_add"],
        )

    def test_workspace_escape_and_ctrl_c(self):
        from nyxuri.state import store
        from nyxuri.tui.app import CANCEL, NyxuriApp

        store.mark_onboarded()

        async def drive_tab():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    await pilot.press("2")
                    await pilot.pause(0.05)
                    await pilot.press("escape")
                    await pilot.pause(0.05)
                    tab = app.screen.active_tab
                    await pilot.press("escape")
                    await pilot.pause(0.05)
                return tab, app.return_value

        self.assertEqual(asyncio.run(drive_tab()), ("overview", 0))

        async def drive_cancel():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    await pilot.press("ctrl+c")
                    await pilot.pause(0.05)
                return app.return_value

        self.assertEqual(asyncio.run(drive_cancel()), CANCEL)

    def test_plugin_pane_cancelled_action_exits_app(self):
        from nyxuri.state import store
        from nyxuri.tui.app import CANCEL, NyxuriApp
        from nyxuri.tui.flows.core import Cancelled
        from nyxuri.tui.workspace import WorkspaceScreen

        store.mark_onboarded()

        def cancel_action(_self, _verb, _payload):
            raise Cancelled

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch.object(WorkspaceScreen, "plugin_action", cancel_action):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    await pilot.press("o")
                    for _ in range(60):
                        await pilot.pause(0.02)
                        if app.return_value is not None:
                            break
                return app.return_value

        self.assertEqual(asyncio.run(drive()), CANCEL)

    def test_form_pane_cancelled_action_exits_app(self):
        from nyxuri.state import store
        from nyxuri.tui.app import CANCEL, NyxuriApp
        from nyxuri.tui.flows.core import Cancelled
        from nyxuri.tui.workspace import WorkspaceScreen

        store.mark_onboarded()

        def cancel_action(_self, _verb, _app_name, _target, _value):
            raise Cancelled

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch.object(WorkspaceScreen, "form_action", cancel_action):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("forms", initial_app="niri")
                    await pilot.pause(0.1)
                    await pilot.press("s")
                    for _ in range(60):
                        await pilot.pause(0.02)
                        if app.return_value is not None:
                            break
                return app.return_value

        self.assertEqual(asyncio.run(drive()), CANCEL)

    def test_destructive_confirm_defaults_to_cancel(self):
        from nyxuri.tui.app import ConfirmScreen

        self.assertEqual(self._run_screen(lambda: ConfirmScreen(["body"], ["取消", "停用"]), ["enter"]), 0)
        self.assertIsNone(self._run_screen(lambda: ConfirmScreen(["body"], ["取消", "停用"]), ["2"]))
        self.assertEqual(self._run_screen(lambda: ConfirmScreen(["body"], ["取消", "停用"]), ["right", "enter"]), 1)

    def test_choose_skips_group_headers(self):
        from nyxuri.tui.app import ChooseScreen

        items = [("a", "G1"), ("b", None), ("c", "G2")]
        self.assertEqual(self._run_screen(lambda: ChooseScreen("t", items), ["enter"]), 0)
        self.assertEqual(self._run_screen(lambda: ChooseScreen("t", items), ["down", "down", "enter"]), 2)
        self.assertEqual(self._run_screen(lambda: ChooseScreen("t", items), ["3"]), 2)
        self.assertIsNone(self._run_screen(lambda: ChooseScreen("t", items), ["escape"]))

    def test_checklist_toggles_radio_and_all(self):
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import CANCEL, ChecklistScreen

        def entries():
            return [
                CheckboxEntry("sep", "Group", is_separator=True),
                CheckboxEntry("niri", "niri", checked=True, radio_group="wm"),
                CheckboxEntry("mango", "mango", radio_group="wm"),
                CheckboxEntry("kitty", "kitty"),
            ]

        self.assertEqual(self._run_screen(lambda: ChecklistScreen("t", entries()), ["enter"]), ["niri"])
        self.assertEqual(self._run_screen(lambda: ChecklistScreen("t", entries()), ["down", "space", "enter"]), ["mango"])
        self.assertEqual(self._run_screen(lambda: ChecklistScreen("t", entries()), ["a", "enter"]), ["niri", "kitty"])
        self.assertEqual(self._run_screen(lambda: ChecklistScreen("t", entries()), ["3", "enter"]), ["niri", "kitty"])
        self.assertIsNone(self._run_screen(lambda: ChecklistScreen("t", entries()), ["escape"]))
        self.assertEqual(self._run_screen(lambda: ChecklistScreen("t", entries()), ["ctrl+c"]), CANCEL)

    def test_text_prompt(self):
        from nyxuri.tui.app import TextPromptScreen

        self.assertEqual(self._run_screen(lambda: TextPromptScreen("note"), ["h", "i", "enter"]), "hi")
        self.assertIsNone(self._run_screen(lambda: TextPromptScreen("note"), ["q", "escape"]))

    def test_password_prompt_masks_retries_and_dismisses(self):
        from textual.widgets import Input
        from nyxuri.tui.app import CANCEL, NyxuriApp, PasswordPromptScreen

        async def drive_retry_success():
            seen = []

            def verify(pw: str) -> bool:
                seen.append(pw)
                return pw == "ok"

            app = NyxuriApp(initial_screen_factory=lambda: PasswordPromptScreen(verify))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause()
                inp = app.screen.query_one("#password-input", Input)
                self.assertTrue(inp.password)
                await pilot.press("b", "a", "d", "enter")
                for _ in range(30):
                    await pilot.pause(0.02)
                    if not app.screen._verifying:
                        break
                self.assertEqual(inp.value, "")
                self.assertTrue(app.screen.query_one("#box").has_class("has-error"))
                self.assertEqual(app.screen.attempts_left, 2)
                await pilot.press("o", "k", "enter")
                for _ in range(30):
                    await pilot.pause(0.02)
                    if app.return_value is not None:
                        break
            return seen, app.return_value

        seen, res = asyncio.run(drive_retry_success())
        self.assertEqual(seen, ["bad", "ok"])
        self.assertTrue(res)

        self.assertFalse(self._run_screen(lambda: PasswordPromptScreen(lambda _: False), ["escape"]))
        self.assertEqual(self._run_screen(lambda: PasswordPromptScreen(lambda _: False), ["ctrl+c"]), CANCEL)

    def test_task_screen_captures_and_holds_output(self):
        from nyxuri.tui.app import NyxuriApp, TaskScreen

        def work(task: TaskScreen):
            task.post_line(":: Changes to apply:")
            task.post_line("  [✓] Configs: 2 installed")
            task.post_result("ok", "done")
            return 42

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: TaskScreen("Install", work, hold_on_output=True))
            async with app.run_test(size=(100, 36)) as pilot:
                for _ in range(40):
                    await pilot.pause(0.02)
                    if getattr(app.screen, "finished", False):
                        break
                self.assertTrue(app.screen.finished)
                await pilot.press("enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive()), 42)

    def test_task_screen_log_throughput_stays_flat(self):
        """Regression guard: bare log lines land in RichLog chunks (O(n)).
        Per-line Static mounts were quadratic and stalled big installs
        (~30 lines/s at 3k lines; the RichLog path holds ~1k+ lines/s)."""
        from nyxuri.tui.app import NyxuriApp, TaskScreen

        timings: dict = {}

        def work(task: TaskScreen):
            t0 = time.perf_counter()
            for i in range(1500):
                task.post_line(f"install log line {i}: some meaningful engine output")
            timings["dt"] = time.perf_counter() - t0
            return True

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: TaskScreen("Throughput", work, hold_on_output=False))
            async with app.run_test(size=(100, 36)) as pilot:
                t0 = time.perf_counter()
                while app.test_result is None and time.perf_counter() - t0 < 60:
                    await pilot.pause(0.02)
            return timings.get("dt")

        elapsed = asyncio.run(drive())
        self.assertIsInstance(elapsed, float)
        self.assertLess(elapsed, 8.0, f"1500 log lines took {elapsed:.1f}s — per-line mount regression")

    def test_loading_screen_returns_worker_result(self):
        from nyxuri.tui.app import LoadingScreen, NyxuriApp

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: LoadingScreen("Loading", lambda: ["a", "b"]))
            async with app.run_test(size=(100, 36)) as pilot:
                for _ in range(40):
                    await pilot.pause(0.02)
                    if app.return_value is not None:
                        break
            return app.return_value

        self.assertEqual(asyncio.run(drive()), ("ok", ["a", "b"]))

    def test_workspace_opens_full_install(self):
        from nyxuri.state import store
        from nyxuri.system.compositors import Compositor
        from nyxuri.tui.app import NyxuriApp, TaskScreen
        from nyxuri.tui.widgets import SpineList
        from nyxuri.tui.wizard import SetupWizardScreen
        from nyxuri.tui.wizard_model import ComponentMeta, WizardPreflight, WizardState

        store.mark_onboarded()
        fake_state = WizardState(
            wm="umbriel",
            shell="nyxuri-shell",
            mode="config",
            has_pacman=False,
            selected_apps={"kitty"},
            wallpapers=False,
            backup=False,
            wms=[Compositor(id="umbriel", display_name="Umbriel", reload_argv=(), portal_conf="umbriel-portals.conf", main=True)],
            core_apps=[ComponentMeta(uid="kitty", optional=False, is_wallpaper=False, summary="Terminal", target_path="~/.config/kitty", packages=("kitty",), missing_pkgs=(), uses_aur=False, requires_root=False, support="official", state_kind="installed", state_label="installed")],
            opt_apps=[],
            wm_states={"umbriel": "running"},
            wm_summaries={"umbriel": "Primary"},
            wm_packages={"umbriel": ("umbriel",)},
        )
        fake_pf = WizardPreflight(
            wm="umbriel", shell="nyxuri-shell", mode="config", skip_packages=True,
            configs=["umbriel", "kitty"], wallpapers=False, backup=False,
            repo_pkgs=[], aur_pkgs=[], flatpak_pkgs=[], need_aur_bootstrap=False,
            needs_sudo=False, qs_runtime="qs-rs", shell_missing_pkgs=[],
        )

        async def drive():
            app = NyxuriApp()
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "nyxuri-shell", "shell_running": False, "issues": []}), \
                    patch("nyxuri.tui.wizard.build_wizard_state", return_value=fake_state), \
                    patch("nyxuri.tui.wizard.compute_wizard_preflight", return_value=fake_pf), \
                    patch("nyxuri.host.workflows.install_configs_workflow", return_value=True) as wf:
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    opts = app.screen.query_one("#overview-list", SpineList)
                    install_idx = next(i for i, act in enumerate(app.screen.query_one("#tab-overview")._actions) if act and act[0] == "install")
                    opts.highlighted = install_idx
                    await pilot.pause()
                    await pilot.press("enter")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, SetupWizardScreen):
                            break
                    self.assertIsInstance(app.screen, SetupWizardScreen)
                    for _ in range(40):
                        await pilot.pause(0.02)
                        if app.screen.query_one("#wiz-switcher").display:
                            break
                    self.assertTrue(app.screen.query_one("#wiz-switcher").display)
                    await pilot.press("right")
                    await pilot.pause(0.05)
                    self.assertEqual(app.screen.query_one("#wiz-switcher").current, "wiz-comps")
                    await pilot.press("right")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        vals = list(app.screen.query_one("#wiz-s3-body").query(".wiz-rev-val"))
                        if vals and "umbriel" in str(vals[0].content):
                            break
                    self.assertEqual(app.screen.query_one("#wiz-switcher").current, "wiz-review")
                    await pilot.press("enter")
                    for _ in range(40):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, TaskScreen) and app.screen.finished:
                            break
                    self.assertIsInstance(app.screen, TaskScreen)
                    self.assertTrue(app.screen.finished)
                    await pilot.press("enter")
                    await pilot.pause(0.05)
                    self.assertIs(app.screen, app._workspace_screen)
                wf.assert_called_once()
                self.assertEqual(wf.call_args.args, ("config",))
                self.assertEqual(
                    wf.call_args.kwargs["selection"],
                    {"configs": ["umbriel", "kitty"], "wallpapers": False, "backup": False},
                )
                self.assertEqual(wf.call_args.kwargs["shell_target"], "nyxuri-shell")

        asyncio.run(drive())

    def test_install_cancel_in_checklist_never_opens_task_screen(self):
        from nyxuri.state import store
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import ChecklistScreen, ChooseScreen, NyxuriApp, TaskScreen
        from nyxuri.tui.widgets import SpineList

        store.mark_onboarded()
        entries = [CheckboxEntry("config_kitty", "Config: kitty", checked=True)]

        async def drive():
            app = NyxuriApp()
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch("nyxuri.host.workflows.build_master_component_entries", return_value=entries), \
                    patch("nyxuri.host.workflows.install_configs_workflow") as wf:
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    opts = app.screen.query_one("#overview-list", SpineList)
                    install_idx = next(i for i, act in enumerate(app.screen.query_one("#tab-overview")._actions) if act and act[0] == "install")
                    opts.highlighted = install_idx
                    await pilot.pause()
                    await pilot.press("enter")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, ChooseScreen):
                            break
                    await pilot.press("down", "enter")
                    for _ in range(40):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, ChecklistScreen):
                            break
                    await pilot.press("escape")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if app.screen is app._workspace_screen:
                            break
                    self.assertIs(app.screen, app._workspace_screen)
                    self.assertNotIsInstance(app.screen, TaskScreen)
                wf.assert_not_called()

        asyncio.run(drive())

    def test_task_screen_step_tree_no_horizontal_overflow(self):
        from textual.containers import VerticalScroll
        from nyxuri.tui.app import NyxuriApp, TaskScreen
        from nyxuri.tui.widgets import StepBlock, SummaryBlock

        long_url = "Fetching https://api.github.com/repos/patrickf/fzf.fish/tarball/" + "a" * 60

        def work(task: TaskScreen):
            task.post_phase("Deploying plugins (2)")
            task.post_step_start("p:niri", "niri", tag="default")
            task.post_step_finish("p:niri", "skip", tag="already enabled")
            task.post_step_start("p:fish", "fish", tag="default")
            task.post_step_line("p:fish", long_url)
            task.post_step_line("p:fish", "[•] pinned Fisher plugin set installed")
            task.post_step_finish("p:fish", "ok")
            task.post_summary(True, "Installation complete", [("Configs", "2 ready", "ok")])
            return True

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: TaskScreen("Full install", work, hold_on_output=True))
            async with app.run_test(size=(90, 32)) as pilot:
                for _ in range(50):
                    await pilot.pause(0.02)
                    if getattr(app.screen, "finished", False):
                        break
                await pilot.pause(0.05)
                log = app.screen.query_one("#task-log", VerticalScroll)
                steps = list(app.screen.query(StepBlock))
                summaries = list(app.screen.query(SummaryBlock))
                self.assertEqual(log.max_scroll_x, 0)
                self.assertEqual(len(steps), 2)
                self.assertEqual([s.status for s in steps], ["skip", "ok"])
                self.assertEqual(len(summaries), 1)
                self.assertTrue(app.screen.has_summary)
                await pilot.press("enter")
                await pilot.pause()
            return app.return_value

        self.assertTrue(asyncio.run(drive()))

    def test_runtime_off_confirm_uses_runtime_copy_and_command_title_formatting(self):
        from nyxuri.system import i18n
        from nyxuri.tui.backend import _format_cmd_title, _is_noisy_progress
        from nyxuri.tui.flows.core import Session
        from nyxuri.tui.flows.plugins import _switch_off
        from nyxuri.tui.record import Record

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        self.assertEqual(_format_cmd_title(["pacman", "-S", "--needed", "--noconfirm", "fish", "fzf"]), "pacman install fish, fzf")
        self.assertTrue(_is_noisy_progress("[####----] 50%"))
        self.assertFalse(_is_noisy_progress("installing fish (4.0.2-1)"))

        s = Session(app=object(), record=Record(io.StringIO()))
        seen = {}

        def fake_confirm(body, choices, default=0, context=()):
            seen["body"] = body
            return 0

        with patch("nyxuri.state.store.get_plugin", return_value={"state": "enabled"}), \
                patch("nyxuri.deploy.engine.plan_off", return_value=["shell.sidebars"]), \
                patch.object(s, "confirm", side_effect=fake_confirm):
            _switch_off(s, "shell.sidebars")
        self.assertIn("Disable shell.sidebars?", seen["body"][0])


class TestBackend(unittest.TestCase):
    """The Textual answer to the ask seam: modals, suspend, and streamed tail."""

    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)
        from nyxuri.tui.backend import TuiBackend
        from nyxuri.tui.record import Record

        self.out = io.StringIO()
        self.backend = TuiBackend(Record(self.out))

    def _answer(self, answer):
        return patch("nyxuri.tui.backend.TuiBackend.answer", return_value=answer)

    def test_owns_tty_is_false(self):
        from nyxuri.system import ask

        self.assertTrue(ask.owns_tty())
        ask.set_backend(self.backend)
        self.addCleanup(ask.set_backend, None)
        self.assertFalse(ask.owns_tty())

    def test_destructive_confirm_focuses_cancel(self):
        captured = {}

        def spy(factory):
            with patch("nyxuri.tui.backend.ConfirmScreen", side_effect=lambda *a: captured.setdefault("args", a)):
                factory()
            return 1

        with patch.object(self.backend, "answer", side_effect=spy):
            self.assertTrue(self.backend.confirm("purge_prompt", "n", True))
        body, choices, focus = captured["args"]
        self.assertEqual(focus, 0)
        self.assertNotIn("[y/N]", body[0])

    def test_cancelled_answers_are_safe_and_marked(self):
        from unittest.mock import MagicMock
        from nyxuri.system.ask import CheckboxEntry, CheckboxList, Menu, MenuItem
        from nyxuri.tui.app import CANCEL

        self.backend.app = MagicMock()
        self.backend.app.push_and_wait.return_value = CANCEL
        self.assertFalse(self.backend.confirm("delete_prompt", "y", False))
        self.assertTrue(self.backend.cancelled)
        menu = Menu("menu_title", [MenuItem("a"), MenuItem("b")])
        self.assertEqual(self.backend.select(menu, 0), 1)
        chk = CheckboxList("clean_menu_title", [CheckboxEntry("x", "x")])
        self.assertIsNone(self.backend.checklist(chk))

    def test_seam_routes_to_installed_backend(self):
        from nyxuri.system import ask

        ask.set_backend(self.backend)
        self.addCleanup(ask.set_backend, None)
        with self._answer(["x"]), patch("builtins.input") as raw:
            chk = ask.CheckboxList("clean_menu_title", [ask.CheckboxEntry("x", "x")])
            self.assertEqual(chk.run(), ["x"])
        raw.assert_not_called()

    def test_engine_confirm_answered_by_installed_backend(self):
        from nyxuri.system import ask

        ask.set_backend(self.backend)
        self.addCleanup(ask.set_backend, None)
        with self._answer(True), patch("builtins.input") as raw:
            self.assertTrue(ask.prompt_confirm("purge_prompt", "n", destructive=True))
        raw.assert_not_called()

    def test_unattended_package_command_streams_tail(self):
        argv = ["sudo", "pacman", "-S", "--needed", "--noconfirm", "fish"]
        with patch.object(self.backend, "ensure_sudo", return_value=True) as sudo_check, \
                patch.object(self.backend, "stream_tail", return_value=(0, ["ok"])) as tail:
            self.assertEqual(self.backend.run(argv, 60).returncode, 0)
        sudo_check.assert_called_once()
        self.assertEqual(tail.call_args.args[1], ["sudo", "-n", "pacman", "-S", "--needed", "--noconfirm", "fish"])
        self.assertIn("✓", self.out.getvalue())

    def test_failed_tail_lands_in_the_record(self):
        argv = ["paru", "-S", "--noconfirm", "x"]
        self.backend.sudo_ready = True
        with patch.object(self.backend, "stream_tail", return_value=(1, ["error: target not found"])):
            self.assertEqual(self.backend.run(argv, 60).returncode, 1)
        self.assertIn("error: target not found", self.out.getvalue())

    def test_interactive_commands_suspend_tui(self):
        with patch("nyxuri.system.proc.subprocess.run") as run:
            run.return_value = subprocess.CompletedProcess([], 0)
            self.backend.run(["sudo", "pacman", "-Syu"], 60)
        run.assert_called_once_with(["sudo", "pacman", "-Syu"], check=False, text=True, timeout=60)

    def test_ensure_sudo_uses_password_modal_and_stdin_pipe(self):
        from unittest.mock import MagicMock

        self.backend.app = MagicMock()
        with patch.object(self.backend, "probe_sudo", return_value=True), \
                patch.object(self.backend, "answer") as ask_pw:
            self.assertTrue(self.backend.ensure_sudo())
        ask_pw.assert_not_called()

        self.backend.sudo_ready = False
        with patch.object(self.backend, "probe_sudo", return_value=False), \
                patch.object(self.backend, "answer", return_value=True) as ask_pw:
            self.assertTrue(self.backend.ensure_sudo())
        ask_pw.assert_called_once()

        with patch("nyxuri.system.proc.subprocess.run") as run:
            run.return_value = subprocess.CompletedProcess([], 0)
            self.assertTrue(self.backend._verify_sudo_password("s3cr3t"))
        args, kwargs = run.call_args
        self.assertEqual(args[0], ["sudo", "-S", "-p", "", "-v"])
        self.assertEqual(kwargs["input"], "s3cr3t\n")
        self.assertTrue(kwargs["capture_output"])


class TestFlow(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def test_every_cli_verb_has_a_tui_entry(self):
        import inspect

        from nyxuri.cli import COMMANDS
        from nyxuri.tui.workspace import NON_TUI_VERBS, TABS, WORKSPACE_VERBS, WorkspaceScreen

        self.assertEqual(set(COMMANDS) - NON_TUI_VERBS, set(WORKSPACE_VERBS))
        self.assertEqual(set(WORKSPACE_VERBS.values()), set(TABS))
        compose = inspect.getsource(WorkspaceScreen.compose)
        for tab in TABS:
            self.assertIn(f'id="tab-{tab}"', compose, tab)

    def test_workspace_labels_resolve_in_both_languages(self):
        from nyxuri.system import i18n
        from nyxuri.tui.workspace import TABS

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        for lang in ("zh", "en"):
            i18n.set_lang(lang)
            for tab in TABS:
                self.assertFalse(i18n.msg(f"tui_nav_{tab}").startswith("tui_"), (lang, tab))

    def test_run_task_cancel_unwinds(self):
        from nyxuri.tui.app import CANCEL
        from nyxuri.tui.flows.core import Cancelled, Session
        from nyxuri.tui.record import Record

        class FakeApp:
            def push_and_wait(self, _factory):
                return CANCEL

        s = Session(app=FakeApp(), record=Record(io.StringIO()))
        with self.assertRaises(Cancelled):
            s.run_task("Title", lambda _task: None)

    def test_switch_off_cancel_never_touches_engine(self):
        from nyxuri.state import store
        from nyxuri.tui.flows.core import Session
        from nyxuri.tui.flows.plugins import _switch_off
        from nyxuri.tui.record import Record

        store.set_plugin("kitty", state="enabled")
        s = Session(app=object(), record=Record(io.StringIO()))
        with patch.object(s, "confirm", return_value=0), \
                patch("nyxuri.deploy.engine.plan_off", return_value=["kitty"]), \
                patch("nyxuri.deploy.engine.plugin_off") as off:
            _switch_off(s, "kitty")
        off.assert_not_called()

    def test_switch_on_reports_engine_steps(self):
        from nyxuri.deploy.engine import Step
        from nyxuri.tui.flows.plugins import _switch_on

        class Task:
            def __init__(self):
                self.has_output = False
                self.has_summary = False
                self.hold_open = False
                self.lines = []

            def post_phase(self, *_args, **_kwargs):
                pass

            def post_step_start(self, *_args, **_kwargs):
                pass

            def post_step_line(self, _key, text, *, kind=None, dim=True):
                self.lines.append((kind, text))

            def post_step_kv(self, *_args, **_kwargs):
                pass

            def post_step_finish(self, _key, status, summary="", *, tag=None):
                self.lines.append((status, summary))

            def post_result(self, kind, text):
                self.lines.append((kind, text))

        class Backend:
            cancelled = False
            dismissed = False

            def ensure_sudo(self):
                return True

        class StubSession:
            def __init__(self):
                self.app = object()
                self.backend = Backend()
                self.workshop_cache = {}
                self.task = Task()

            def confirm(self, *_args, **_kwargs):
                return 0

            def invalidate_workshop(self, clear_details=False):
                pass

            def _run_in_task(self, _task, fn, *args, **kwargs):
                return fn(*args, **kwargs)

            def run_task(self, _title, fn, hold_on_output=True):
                result = fn(self.task)
                self.task.hold_open = True
                return result

        s = StubSession()
        with patch("nyxuri.deploy.engine.missing_packages", return_value=[]), \
                patch("nyxuri.deploy.engine.plugin_on", return_value=[Step("kitty", True, "enabled")]) as on:
            _switch_on(s, "kitty")
        self.assertEqual(on.call_args.args, ("kitty",))
        self.assertIn("install_packages", on.call_args.kwargs)
        self.assertTrue(any(kind == "ok" and "kitty" in text for kind, text in s.task.lines), s.task.lines)

    def test_snapshot_create_passes_the_note(self):
        from types import SimpleNamespace

        from nyxuri.tui.system_pane import SystemPane

        pane = SystemPane(SimpleNamespace(text=lambda *_a, **_k: "before tweak"))
        recorded = []

        def fake_run(session, title, fn, *args, **kwargs):
            recorded.append((session, title, fn, args, kwargs))
            return True

        with patch.object(pane, "post_refresh"), \
                patch("nyxuri.host.backup_configs", return_value=Path("/x")) as make, \
                patch("nyxuri.tui.flows.core.run_outcome_task", side_effect=fake_run):
            pane._do_snap_create()
            self.assertEqual(len(recorded), 1)
            recorded[0][2]()
        make.assert_called_once_with(note="before tweak", interactive=True)

    def test_uninstall_purge_routes_to_all(self):
        from types import SimpleNamespace

        from nyxuri.tui.system_pane import SystemPane

        fake_session = SimpleNamespace(
            invalidate_workshop=lambda: None,
            confirm=lambda *a, **kw: 1,
            backend=SimpleNamespace(ensure_sudo=lambda: True, cancelled=False),
        )
        pane = SystemPane(fake_session)
        recorded = []

        def fake_run(session, title, fn, *args, **kwargs):
            fn()
            recorded.append((title, args, kwargs))
            return True

        with patch.object(pane, "run_bg", side_effect=lambda fn: fn()), \
                patch("nyxuri.tui.flows.core.run_outcome_task", side_effect=fake_run), \
                patch("nyxuri.tui.system_diag.uninstall_nyxuri", return_value=True) as mock_u:
            pane.run_uninstall(1)
        mock_u.assert_called_once()
        self.assertEqual(mock_u.call_args.args, ("all",))
        self.assertFalse(mock_u.call_args.kwargs["selected_override"][1])

    def test_is_ok_distinguishes_false_from_zero(self):
        from nyxuri.tui.record import is_ok

        self.assertFalse(is_ok(False))
        self.assertTrue(is_ok(True))
        self.assertTrue(is_ok(0))
        self.assertFalse(is_ok(1))
        self.assertTrue(is_ok(None))

    def test_overview_theme_inline_toggle(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.workspace import OverviewPane

        store.mark_onboarded()

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch("nyxuri.tui.flows.install.toggle_theme_inline", return_value=(True, "light")) as toggle:
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    overview = app.screen.query_one("#tab-overview", OverviewPane)
                    theme_idx = next(i for i, act in enumerate(overview._actions) if act and act[0] == "theme")
                    overview.query_one("#overview-list").highlighted = theme_idx
                    await pilot.pause(0.05)
                    await pilot.press("enter")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if overview._theme_mode == "light":
                            break
                    self.assertEqual(overview._theme_mode, "light")
                    toggle.assert_called_once_with()

        asyncio.run(drive())

    def test_cli_confirm_remove_formats_plugin_name(self):
        from nyxuri import cli

        with patch("nyxuri.deploy.sources.require_third_party", return_value=Path("/x")), \
                patch("sys.stdin.isatty", return_value=True), \
                patch("nyxuri.cli.prompt_confirm", return_value=False) as confirm:
            self.assertEqual(cli._cmd_remove(["org.demo.plugin"]), 1)
        self.assertEqual(confirm.call_args.kwargs.get("args"), ("org.demo.plugin",))

    def test_choose_inline_filter_and_escape_reset(self):
        from nyxuri.tui.app import ChooseScreen, NyxuriApp

        items = [("alpha", "G1"), ("beta", None), ("gamma", "G2")]

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: ChooseScreen("Pick", items))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause()
                await pilot.press("slash", "g", "a", "m")
                await pilot.pause()
                await pilot.press("escape")
                await pilot.pause()
                self.assertFalse(app.screen.query_one("#box").has_class("filtering"))
                await pilot.press("slash", "g", "a", "m", "enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive()), 2)

    def test_text_prompt_rejects_empty_when_required(self):
        from nyxuri.tui.app import NyxuriApp, TextPromptScreen

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: TextPromptScreen("Prompt", allow_empty=False))
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause()
                await pilot.press("enter")
                await pilot.pause()
                self.assertTrue(app.screen.query_one("#box").has_class("has-error"))
                await pilot.press("o", "k", "enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive()), "ok")

    def test_confirm_screen_renders_scrollable_context(self):
        from nyxuri.tui.app import ConfirmScreen, NyxuriApp

        async def drive():
            app = NyxuriApp(
                initial_screen_factory=lambda: ConfirmScreen(
                    ["Apply?"], ["Yes", "No"], 0, context=["L1", "L2", "L3", "L4"]
                )
            )
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause()
                self.assertEqual(len(app.screen.query_one("#confirm-context").lines), 4)
                await pilot.press("enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive()), 0)

    def test_plugin_row_long_form_truncation(self):
        from nyxuri.system import i18n
        from nyxuri.tui.workshop import PluginsPane

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        pane = PluginsPane()
        pane.recs["kitty"] = {"state": "enabled", "form": "very-long-user-form-name"}
        pane.audit["kitty"] = "Drifted"
        rendered = pane._row_content("kitty").plain
        self.assertIn("drifted", rendered)
        self.assertNotIn("!", rendered)
        self.assertNotIn("namedrifted", rendered)

    def test_run_persistent_enables_mouse_tracking(self):
        from nyxuri.tui.app import NyxuriApp

        app = NyxuriApp()
        with patch.object(app, "run", return_value=0) as run_mock:
            self.assertEqual(app.run_persistent(), 0)
        run_mock.assert_called_once_with(inline=False, mouse=True)

    def test_plugins_tabs_filter_and_in_place_action(self):
        from nyxuri.deploy import catalog
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()
        ids = sorted(catalog.plugin_ids())

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch("nyxuri.tui.flows.install.try_quick_plugin_on", return_value=(True, True, "on")) as quick:
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    pane.audit = {ids[0]: "Drifted"}
                    pane._has_audit = True
                    pane._active_tab = "attention"
                    pane._populate_list(pane._focus_uid)
                    await pilot.pause(0.1)
                    self.assertEqual(pane._visible_ids, [ids[0]])
                    await pilot.press("o")
                    for _ in range(40):
                        await pilot.pause(0.02)
                        if quick.called:
                            break
                    self.assertEqual(app.screen.active_tab, "plugins")
                    self.assertEqual(pane._active_tab, "attention")
                    quick.assert_called_once()
                    pane._active_tab = "all"
                    pane._populate_list(pane._focus_uid)
                    await pilot.pause(0.1)
                    await pilot.press("slash", *list("kitty"), "enter")
                    await pilot.pause(0.1)
                    self.assertEqual(pane._visible_ids, ["kitty"])
                    await pilot.press("escape")
                    await pilot.pause(0.1)
                    self.assertEqual(sorted(pane._visible_ids), ids)

        asyncio.run(drive())

    def test_workspace_clean_no_scrollbar(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.widgets import SpineList

        store.mark_onboarded()

        async def drive(size):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=size) as pilot:
                    await pilot.pause(0.1)
                    self.assertEqual(len(app.screen.query("Tabs")), 0)
                    self.assertEqual(len(app.screen.query("Footer")), 0)
                    pl = app.screen.query_one("#overview-list", SpineList)
                    self.assertEqual(pl.styles.scrollbar_size_vertical, 0)
                    self.assertEqual(pl.max_scroll_y, 0)

        asyncio.run(drive((100, 36)))
        asyncio.run(drive((80, 24)))

    def test_forms_workspace_dual_pane_and_slots(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.app import TextPromptScreen
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.widgets import SpineList

        store.mark_onboarded()

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(110, 38)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("forms", initial_app="niri")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-forms", FormsPane)
                    self.assertEqual(pane._active_pane, "items")
                    self.assertEqual(pane._current_app, "niri")
                    self.assertEqual(len(app.screen.query("#forms-apps")), 1)
                    self.assertEqual(len(app.screen.query("#forms-items")), 1)
                    await pilot.press("tab")
                    await pilot.pause(0.05)
                    self.assertEqual(pane._active_pane, "apps")
                    await pilot.press("tab")
                    await pilot.pause(0.05)
                    self.assertEqual(pane._active_pane, "items")
                    slot_idx = next(
                        (i for i, e in enumerate(pane._right_entries) if e.get("kind") == "slot"),
                        None,
                    )
                    if slot_idx is not None:
                        items_list = app.screen.query_one("#forms-items", SpineList)
                        items_list.highlighted = slot_idx
                        await pilot.pause(0.02)
                        before = len(pane._right_entries)
                        await pilot.press("enter")
                        await pilot.pause(0.05)
                        self.assertGreater(len(pane._right_entries), before)
                    await pilot.press("s")
                    await pilot.pause(0.1)
                    self.assertIsInstance(app.screen, TextPromptScreen)
                    await pilot.press("escape")
                    await pilot.pause(0.1)
                    self.assertIs(app.screen, app._workspace_screen)
                    self.assertEqual(app.screen.active_tab, "forms")

        asyncio.run(drive())

    def test_confirm_destructive_and_checklist_click_toggle(self):
        from nyxuri.system import i18n
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import ChecklistScreen, ConfirmScreen, NyxuriApp
        from nyxuri.tui.widgets import SpineList

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")

        async def drive_confirm():
            cancel = i18n.msg("tui_choice_cancel")
            off = i18n.msg("tui_choice_off")
            app = NyxuriApp(initial_screen_factory=lambda: ConfirmScreen(["Disable?"], [cancel, off], default=0))
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause()
                self.assertTrue(app.screen.query_one("#box").has_class("is-destructive"))
                self.assertEqual(app.screen.selected, 0)
                await pilot.press("right", "enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive_confirm()), 1)

        async def drive_confirm_shortcuts():
            cancel = i18n.msg("tui_choice_cancel")
            off = i18n.msg("tui_choice_off")
            app = NyxuriApp(initial_screen_factory=lambda: ConfirmScreen(["Disable?"], [cancel, off], default=0))
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause()
                await pilot.press("n")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive_confirm_shortcuts()), 0)

        async def drive_checklist_click():
            entries = [CheckboxEntry("a", "Alpha"), CheckboxEntry("b", "Beta")]
            app = NyxuriApp(initial_screen_factory=lambda: ChecklistScreen("Pick", entries))
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause()
                pl = app.screen.query_one(SpineList)
                await pilot.click(pl, offset=(4, 0))
                await pilot.pause()
                self.assertIsNone(app.return_value)
                self.assertIn("1", str(app.screen.query_one("#box").border_subtitle))
                await pilot.press("enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive_checklist_click()), ["a"])

    def test_workspace_number_key_syncs_highlight(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp

        store.mark_onboarded()

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    await pilot.press("2")
                    await pilot.pause(0.05)
                    t2 = app.screen.active_tab
                    await pilot.press("3")
                    await pilot.pause(0.05)
                    t3 = app.screen.active_tab
                    await pilot.press("4")
                    await pilot.pause(0.05)
                    t4 = app.screen.active_tab
                    await pilot.press("bracketleft")
                    await pilot.pause(0.05)
                    tl = app.screen.active_tab
                    return t2, t3, t4, tl

        self.assertEqual(asyncio.run(drive()), ("plugins", "forms", "system", "forms"))

    def test_first_run_welcome_language_toggle_and_skip(self):
        from nyxuri.state import store
        from nyxuri.system import i18n
        from nyxuri.tui.app import NyxuriApp, WelcomeScreen
        from nyxuri.tui.workspace import WorkspaceScreen

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.05)
                    self.assertIsInstance(app.screen, WelcomeScreen)
                    wlist = app.screen.query_one("#welcome-list")
                    tagline = app.screen.query_one("#welcome-tagline")
                    self.assertGreater(wlist.region.height, 0)
                    self.assertIn("Take it easy", str(tagline.content))
                    await pilot.press("l")
                    await pilot.pause(0.05)
                    self.assertEqual(i18n.get_lang(), "zh")
                    self.assertEqual(store.saved_lang(), "zh")
                    self.assertEqual(str(tagline.content), "慢慢来，搭好属于你的干净日常。")
                    await pilot.press("down", "down", "enter")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, WorkspaceScreen):
                            break
                    self.assertIsInstance(app.screen, WorkspaceScreen)
                    self.assertTrue(store.is_onboarded())

        asyncio.run(drive())

    def test_checklist_notes_and_radio_enter_selects(self):
        from textual.widgets import Static
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import ChecklistScreen, NyxuriApp

        entries = [
            CheckboxEntry("niri", "niri", checked=True, radio_group="wm", note="Official default"),
            CheckboxEntry("mango", "mango", checked=False, radio_group="wm", note="Community toy"),
        ]

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: ChecklistScreen("Pick WM", entries))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause()
                note = app.screen.query_one("#check-note", Static)
                self.assertIn("Official default", str(note.content))
                await pilot.press("down")
                await pilot.pause()
                self.assertIn("Community toy", str(note.content))
                # Enter on an unchecked radio selects it instead of submitting old value
                await pilot.press("enter")
                await pilot.pause()
                self.assertIsNone(app.return_value)
                # Second Enter submits the newly selected radio
                await pilot.press("enter")
                await pilot.pause()
            return app.return_value

        self.assertEqual(asyncio.run(drive()), ["mango"])

    def test_plugins_u_on_non_form_warns_and_forms_excludes_target(self):
        from textual.widgets import Static
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()

        async def drive_ws():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    pane._populate_list("starship")
                    await pilot.pause(0.1)
                    await pilot.press("u")
                    await pilot.pause(0.1)
                    state_w = app.screen.query_one("#insp-state", Static)
                    self.assertIn("starship", str(state_w.content))
                    self.assertEqual(app.screen.active_tab, "plugins")
                    pane._populate_list("niri")
                    await pilot.pause(0.1)
                    await pilot.press("u")
                    await pilot.pause(0.1)
                    self.assertEqual(app.screen.active_tab, "forms")
                    forms = app.screen.query_one("#tab-forms", FormsPane)
                    self.assertEqual(forms._current_app, "niri")

        asyncio.run(drive_ws())
        fp = FormsPane()
        self.assertNotIn("starship", fp.apps)

    def test_workspace_multi_size_no_clipping_or_raw_keys(self):
        """All 4 workspaces render cleanly at 4 terminal sizes with zero clipping or raw i18n keys."""
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp

        store.mark_onboarded()
        store.set_plugin("niri", state="enabled", form="default")
        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": True, "issues": []}
        fake_audit = {"niri": "Synced"}

        async def check_size(size):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value=fake_audit):
                app = NyxuriApp()
                async with app.run_test(size=size) as pilot:
                    for tab in ("overview", "plugins", "forms", "system"):
                        app.screen.switch_to(tab)
                        await pilot.pause(0.1)
                        footer = app.screen.query_one("#toast-footer").region
                        self.assertLessEqual(footer.bottom, size[1], (size, tab, footer))
                        strips = app.screen._compositor.render_strips(app.screen.size)
                        full_text = "\n".join("".join(seg.text for seg in s) for s in strips)
                        self.assertNotIn("preset_src_", full_text, (size, tab))
                        self.assertNotIn("tui_", full_text, (size, tab))
                        self.assertNotIn("──────────", full_text, (size, tab))
                        self.assertNotIn("1. 取消", full_text, (size, tab))

        for sz in ((80, 24), (104, 34), (160, 45), (56, 30)):
            asyncio.run(check_size(sz))

    def test_system_clean_empty_selection_never_opens_task_screen(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp, TaskScreen
        from nyxuri.tui.system_pane import SystemPane

        store.mark_onboarded()
        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}
        fake_tasks = [{"key": "k1", "label": "Cache", "size": 1024, "target": "~/.cache", "sudo": False, "run": lambda: None}]

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={}), \
                    patch("nyxuri.system.clean.flatpak_cache_roots", return_value=[]), \
                    patch("nyxuri.system.clean.measured_roots", return_value=[]), \
                    patch("nyxuri.system.clean.build_tasks", return_value=fake_tasks), \
                    patch("nyxuri.system.clean.du", return_value=1024), \
                    patch("nyxuri.system.clean.main") as clean_main:
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("system", sub="clean")
                    pane = app.screen.query_one("#tab-system", SystemPane)
                    for _ in range(40):
                        await pilot.pause(0.02)
                        if pane._clean_loaded:
                            break
                    pane._clean_checked.clear()
                    pane.clean_run(dry=False)
                    await pilot.pause(0.05)
                    self.assertIs(app.screen, app._workspace_screen)
                    self.assertNotIsInstance(app.screen, TaskScreen)
                clean_main.assert_not_called()

        asyncio.run(drive())

    def test_plugins_grouped_mapping_and_dynamic_footer(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.widgets import SpineList
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={"niri": "Drifted"}):
                app = NyxuriApp()
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    lst = app.screen.query_one("#plugins-list", SpineList)
                    # Header rows carry no uid and are disabled
                    header_idx = next(i for i, u in enumerate(pane._row_uids) if u is None)
                    self.assertTrue(lst.get_option_at_index(header_idx).disabled)
                    # Shell row strips "shell." prefix while preserving full uid mapping
                    bar_row = pane._row_uids.index("shell.bar")
                    lst.highlighted = bar_row
                    await pilot.pause(0.05)
                    self.assertEqual(pane._selected_uid(), "shell.bar")
                    self.assertNotIn("shell.", pane._row_content("shell.bar").plain)
                    # Dynamic footer omits "u " for starship and includes it for kitty
                    lst.highlighted = pane._row_uids.index("starship")
                    await pilot.pause(0.05)
                    self.assertNotIn("u ", pane.footer_hint())
                    lst.highlighted = pane._row_uids.index("kitty")
                    await pilot.pause(0.05)
                    self.assertIn("u ", pane.footer_hint())

        asyncio.run(drive())

    def test_subpanes_borderless_centered_and_optically_aligned(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.widgets import SpineList
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()
        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": True, "issues": []}

        async def check(size):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={"niri": "Drifted"}), \
                    patch("nyxuri.system.pkg.check_all_deps", return_value={"fish": True}), \
                    patch("nyxuri.system.clean.flatpak_cache_roots", return_value=[]), \
                    patch("nyxuri.system.clean.measured_roots", return_value=[]), \
                    patch("nyxuri.system.clean.build_tasks", return_value=[]):
                app = NyxuriApp()
                async with app.run_test(size=size) as pilot:
                    await pilot.pause(0.1)
                    frames = {}
                    for tab, sel, right_sel in (
                        ("plugins", "#plugins-wrap", "#plugins-inspector"),
                        ("forms", "#forms-panes", "#forms-right"),
                        ("system", "#sys-panes", "#sys-content"),
                    ):
                        app.screen.switch_to(tab)
                        await pilot.pause(0.1)
                        pane = app.screen.query_one(f"#tab-{tab}")
                        right = pane.query_one(right_sel)
                        self.assertIn(right.styles.border_left[0], ("", "none"), (size, tab))
                        for sl in pane.query(SpineList):
                            self.assertEqual(sl.styles.scrollbar_size_vertical, 0, (size, tab, sl.id))
                        wrap = pane.query_one(sel).region
                        self.assertEqual(wrap.width, 92, (size, tab, wrap))
                        left_m = wrap.x
                        right_m = size[0] - wrap.right
                        self.assertLessEqual(abs(left_m - right_m), 1, (size, tab, left_m, right_m))
                        top_h = pane.query_one(".optical-top").region.height
                        self.assertGreater(top_h, 0, (size, tab))
                        self.assertLessEqual(app.screen.query_one("#toast-footer").region.bottom, size[1], (size, tab))
                        frames[tab] = wrap
                    # All 3 sub-workspaces share the exact same frame geometry
                    self.assertEqual(frames["plugins"], frames["forms"], size)
                    self.assertEqual(frames["forms"], frames["system"], size)

                    # Switching system sub-views keeps frame and rail 100% locked
                    sys_pane = app.screen.query_one("#tab-system")
                    base_frame = sys_pane.query_one("#sys-panes").region
                    base_rail = sys_pane.query_one("#sys-rail").region
                    for sub in ("deps", "pkg", "clean", "doctor", "uninstall", "snap"):
                        app.screen.switch_to("system", sub=sub)
                        await pilot.pause(0.1)
                        self.assertEqual(sys_pane.query_one("#sys-panes").region, base_frame, (size, sub))
                        self.assertEqual(sys_pane.query_one("#sys-rail").region, base_rail, (size, sub))

                    # Switching plugin filter keeps frame 100% locked
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    plug_pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    base_plug = plug_pane.query_one("#plugins-wrap").region
                    plug_pane.cycle_tab(2)
                    await pilot.pause(0.05)
                    self.assertEqual(plug_pane.query_one("#plugins-wrap").region, base_plug, size)

        for sz in ((104, 34), (160, 54)):
            asyncio.run(check(sz))

    def test_forms_single_default_guidance_and_no_truncation(self):
        from nyxuri.state import store
        from nyxuri.system.i18n import msg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane

        store.mark_onboarded()
        store.set_plugin("kitty", state="enabled", form="transparent")

        async def drive(size):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}):
                app = NyxuriApp()
                async with app.run_test(size=size) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("forms", initial_app="fastfetch")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-forms", FormsPane)
                    kitty_txt = pane._app_row("kitty").plain
                    self.assertIn("transparent", kitty_txt)
                    self.assertNotIn("…", kitty_txt)
                    right_plain = [r.plain for r in pane._build_right("fastfetch")[0]]
                    self.assertIn(msg("tui_forms_only_default"), right_plain)

        for sz in ((80, 24), (104, 34)):
            asyncio.run(drive(sz))

    def test_system_deps_missing_first_and_installed_locked(self):
        from textual.widgets import Static
        from nyxuri.state import store
        from nyxuri.system.i18n import msg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane
        from nyxuri.tui.widgets import SpineList

        store.mark_onboarded()
        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}

        async def drive(dep_map, expect_all_ok):
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.system.pkg.check_all_deps", return_value=dep_map), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={}):
                app = NyxuriApp()
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.05)
                    app.screen.switch_to("system", sub="deps")
                    await pilot.pause(0.2)
                    pane = app.screen.query_one("#tab-system", SystemPane)
                    core_entries = [e for e in pane._deps_entries if e[3] == "core"]
                    installed_flags = [inst for _, inst, _, _, _ in core_entries]
                    self.assertEqual(installed_flags, sorted(installed_flags))
                    head = str(pane.query_one("#sys-deps-head", Static).content)
                    if expect_all_ok:
                        self.assertEqual(head, msg("tui_deps_all_ok"))
                    else:
                        missing = sum(1 for _, inst, _, _, _ in pane._deps_entries if not inst)
                        self.assertIn(str(missing), head)
                        # Attempt to toggle an installed entry -> must stay locked
                        inst_row = next(r for r, i in enumerate(pane._dep_row_map) if i is not None and pane._deps_entries[i][1])
                        inst_idx = pane._dep_row_map[inst_row]
                        before = pane._deps_entries[inst_idx]
                        pane.query_one("#sys-deps-list", SpineList).highlighted = inst_row
                        await pilot.pause(0.05)
                        pane.toggle_current_item()
                        self.assertEqual(pane._deps_entries[inst_idx], before)

        from nyxuri.system.env import CORE_DEPS
        with patch("nyxuri.tui.system_maint.missing_nyxuri_shell_packages", return_value=[]):
            asyncio.run(drive({"fish": True, "kitty": True}, False))
            asyncio.run(drive({d: True for d in CORE_DEPS}, True))

    def test_system_top_headers_clean_blank_zero_and_snap_empty_footer(self):
        from textual.widgets import Static
        from nyxuri.state import store
        from nyxuri.system.i18n import msg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        store.mark_onboarded()
        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}
        fake_tasks = [
            {"key": "a", "label": "Cache A", "size": 2048, "target": "~/.cache/a", "sudo": False},
            {"key": "b", "label": "Cache B", "size": 0, "target": "~/.cache/b", "sudo": False},
        ]

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={}), \
                    patch("nyxuri.system.clean.flatpak_cache_roots", return_value=[]), \
                    patch("nyxuri.system.clean.measured_roots", return_value=[]), \
                    patch("nyxuri.system.clean.build_tasks", return_value=fake_tasks):
                app = NyxuriApp()
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.05)
                    app.screen.switch_to("system", sub="snap")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-system", SystemPane)
                    self.assertEqual(pane.footer_hint(), msg("tui_foot_sys_snap_empty"))
                    app.screen.switch_to("system", sub="clean")
                    await pilot.pause(0.2)
                    self.assertEqual(len(pane.query("#sys-clean-meta")), 0)
                    head = str(pane.query_one("#sys-clean-head", Static).content)
                    self.assertIn("2.0 KiB", head)
                    zero_row = pane.query_one("#sys-clean-list").get_option_at_index(1).prompt.plain
                    self.assertNotIn("—", zero_row)

        asyncio.run(drive())

    def test_plugins_browse_repos_offline_and_locked_geometry(self):
        from nyxuri.deploy import repos as repo_mgr
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.repos_ui import RepoFormScreen, format_timestamp, install_key, is_entry_installed
        from nyxuri.tui.widgets import SpineList
        from nyxuri.tui.workshop import PLUGIN_TABS, PluginsPane

        store.mark_onboarded()

        # Helpers
        self.assertEqual(install_key("https://example.com/r/", "/sub/"), "https://example.com/r#sub")
        self.assertTrue(
            is_entry_installed(
                {"id": "x", "url": "https://example.com/r", "subpath": "sub", "installed": False},
                {"other": {"url": "https://example.com/r/", "subpath": "sub"}},
            )
        )
        self.assertRegex(format_timestamp("2026-12-19T11:30:00+00:00"), r"^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$")

        # Local fixture repo with one plugin
        local_repo = self.env.home / "fixture-repo"
        plug = local_repo / "demo-tui-plug"
        plug.mkdir(parents=True)
        (plug / "manifest.toml").write_text(
            'schemaVersion = 1\nid = "demo-tui-plug"\nkinds = ["config"]\nlabel = "Demo TUI"\n',
            encoding="utf-8",
        )
        (plug / "cfg.txt").write_text("ok\n", encoding="utf-8")

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}), \
                    patch("nyxuri.deploy.repos.refresh_repo") as mock_refresh, \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={}):
                app = NyxuriApp()
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.1)
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.1)
                    pane = app.screen.query_one("#tab-plugins", PluginsPane)
                    base = pane.query_one("#plugins-wrap").region
                    self.assertEqual(base.width, 92)

                    # Cycle across all 5 tabs: geometry locked, zero remote refresh
                    for _ in range(len(PLUGIN_TABS)):
                        pane.cycle_tab(1)
                        await pilot.pause(0.05)
                        self.assertEqual(pane.query_one("#plugins-wrap").region, base)
                    mock_refresh.assert_not_called()

                    # Repos tab shows default-disabled official preset
                    pane._active_tab = "repos"
                    pane._refresh_repo_data()
                    pane._populate_list()
                    await pilot.pause(0.05)
                    self.assertEqual([r["slug"] for r in pane._repo_items], ["official"])
                    self.assertFalse(pane._repo_items[0]["enabled"])

                    # Add and enable local fixture repo, verify offline browse finds plugin
                    repo_mgr.add_repo("localdev", str(local_repo), enabled=True)
                    pane._active_tab = "browse"
                    pane._refresh_repo_data()
                    pane._populate_list()
                    await pilot.pause(0.05)
                    self.assertEqual([e["id"] for e in pane._browse_entries], ["demo-tui-plug"])
                    self.assertEqual(pane.query_one("#plugins-list", SpineList).option_count, 1)
                    mock_refresh.assert_not_called()

                    # Search filter narrows browse results cleanly
                    pane._filter_query = "no-such-plugin"
                    pane._populate_list()
                    await pilot.pause(0.05)
                    self.assertEqual(pane._browse_entries, [])
                    pane._filter_query = ""

                    # Verify narrow/short viewport keeps bottom bar inside bounds
                    self.assertLessEqual(app.screen.query_one("#toast-footer").region.bottom, 34)

                # RepoFormScreen validates invalid slug and submits valid add
                store.mark_onboarded()
                app2 = NyxuriApp(initial_screen_factory=lambda: RepoFormScreen(mode="add"))
                async with app2.run_test(size=(80, 24)) as pilot:
                    await pilot.pause(0.05)
                    await pilot.press("ctrl+s")
                    await pilot.pause(0.05)
                    self.assertTrue(app2.screen.query_one("#box").has_class("has-error"))
                    app2.screen.query_one("#repo-slug").value = "my-repo"
                    app2.screen.query_one("#repo-url").value = str(local_repo)
                    await pilot.press("ctrl+s")
                    await pilot.pause(0.05)
                self.assertEqual(app2.return_value["slug"], "my-repo")
                self.assertTrue(app2.return_value["enabled"])

        asyncio.run(drive())

    def test_repo_remove_defaults_cancel_and_restores_official(self):
        from nyxuri.deploy import repos as repo_mgr
        from nyxuri.tui.flows.core import Session
        from nyxuri.tui.flows.repos import remove_repo, restore_official_repo
        from nyxuri.tui.record import Record

        s = Session(app=object(), record=Record(io.StringIO()))
        with patch.object(s, "confirm", return_value=0) as ask_confirm:
            self.assertFalse(remove_repo(s, "official"))
            ask_confirm.assert_called_once()
            self.assertEqual(ask_confirm.call_args.kwargs.get("default"), 0)
        self.assertFalse(repo_mgr.official_repo_available())

        with patch.object(s, "confirm", return_value=1):
            self.assertTrue(remove_repo(s, "official"))
        self.assertTrue(repo_mgr.official_repo_available())

        self.assertTrue(restore_official_repo(s))
        self.assertFalse(repo_mgr.official_repo_available())
        self.assertFalse(repo_mgr.get_repo_info("official")["enabled"])

    def test_ux_audit_fixes_regression(self):
        from textual.widgets import Input, Static
        from nyxuri.state import store
        from nyxuri.system import i18n
        from nyxuri.tui.app import ChooseScreen, ConfirmScreen, NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.record import sanitize_line
        from nyxuri.tui.repos_ui import RepoFormScreen
        from nyxuri.tui.system_pane import SystemPane
        from nyxuri.tui.widgets import SpineList, ToastFooter
        from nyxuri.tui.workshop import PluginsPane

        store.mark_onboarded()
        self.addCleanup(i18n.set_lang, i18n.get_lang())

        # sanitize_line drops long box-drawing rules
        self.assertEqual(sanitize_line("  " + "─" * 44), "")

        fake_probe = {"theme": "dark", "shell": "noctalia", "shell_running": False, "issues": []}
        fake_tasks = [{"key": "k1", "label": "Cache A", "size": 2048, "target": "~/.cache/a", "sudo": False}]

        async def drive():
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=fake_probe), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={}), \
                    patch("nyxuri.system.clean.flatpak_cache_roots", return_value=[]), \
                    patch("nyxuri.system.clean.measured_roots", return_value=[]), \
                    patch("nyxuri.system.clean.build_tasks", return_value=fake_tasks), \
                    patch("nyxuri.system.clean.main") as clean_main, \
                    patch("nyxuri.system.pkg.check_all_deps", return_value={"fish": False, "kitty": True}), \
                    patch("nyxuri.system.pkg.install_selected_deps", return_value=True) as inst_deps:
                app = NyxuriApp()
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.1)

                    # System clean: click toggles without executing; space toggles; enter opens ConfirmScreen (default cancel)
                    app.screen.switch_to("system", sub="clean")
                    sp = app.screen.query_one("#tab-system", SystemPane)
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if sp._clean_loaded:
                            break
                    cl = sp.query_one("#sys-clean-list", SpineList)
                    await pilot.click(cl, offset=(4, 0))
                    await pilot.pause(0.05)
                    self.assertEqual(sp._clean_checked, set())
                    self.assertNotIsInstance(app.screen, ConfirmScreen)
                    await pilot.press("space")
                    await pilot.pause(0.05)
                    self.assertEqual(sp._clean_checked, {"k1"})
                    await pilot.press("enter")
                    for _ in range(20):
                        await pilot.pause(0.02)
                        if isinstance(app.screen, ConfirmScreen):
                            break
                    self.assertIsInstance(app.screen, ConfirmScreen)
                    await pilot.press("enter")  # default is cancel
                    await pilot.pause(0.05)
                    clean_main.assert_not_called()

                    # System deps: enter triggers install (not toggle)
                    app.screen.switch_to("system", sub="deps")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if sp._deps_loaded:
                            break
                    sp._focus_content()
                    await pilot.pause(0.05)
                    await pilot.press("enter")
                    for _ in range(30):
                        await pilot.pause(0.02)
                        if inst_deps.called:
                            break
                    self.assertTrue(inst_deps.called)
                    if app.screen is not app._workspace_screen:
                        await pilot.press("enter")
                        await pilot.pause(0.05)

                    # System pkg: Tab returns to rail
                    app.screen.switch_to("system", sub="pkg")
                    sp._pkg_search_hits = [("repo", "kitty")]
                    sp._render_pkg_list()
                    sp._focus_content()
                    await pilot.pause(0.05)
                    await pilot.press("tab")
                    await pilot.pause(0.05)
                    self.assertEqual(sp._pane_focus, "rail")

                    # System uninstall preserves selection & updates empty text on language toggle
                    app.screen.switch_to("system", sub="uninstall")
                    await pilot.pause(0.05)
                    sp.query_one("#sys-uninstall-list").highlighted = 1
                    await pilot.pause(0.05)
                    await pilot.press("L")
                    await pilot.pause(0.05)
                    self.assertEqual(sp.query_one("#sys-uninstall-list").highlighted, 1)
                    self.assertEqual(str(sp.query_one("#sys-snap-empty", Static).content), i18n.msg("tui_snapshot_none"))
                    await pilot.press("L")
                    await pilot.pause(0.05)

                    # Plugins: refresh_audit stops spinner
                    app.screen.switch_to("plugins")
                    await pilot.pause(0.05)
                    pp = app.screen.query_one("#tab-plugins", PluginsPane)
                    tf = app.screen.query_one("#toast-footer", ToastFooter)
                    pp.refresh_audit()
                    await pilot.pause(0.3)
                    self.assertFalse(tf._spin_active)

                    # Plugins: non-inline on cancels spinner
                    with patch("nyxuri.tui.flows.install.try_quick_plugin_on", return_value=(False, False, "")), \
                            patch("nyxuri.tui.flows.plugins._switch_on"):
                        app.screen.run_worker(lambda: app.screen.plugin_action("on", "kitty"), thread=True)
                        await pilot.pause(0.3)
                    self.assertFalse(tf._spin_active)

                    # Forms: filter + enter keeps bar visible and esc clears
                    app.screen.switch_to("forms")
                    await pilot.pause(0.05)
                    fp = app.screen.query_one("#tab-forms", FormsPane)
                    await pilot.press("slash", "z", "z", "z", "enter")
                    await pilot.pause(0.05)
                    self.assertTrue(fp.is_filtering())
                    self.assertTrue(fp.query_one("#forms-left").has_class("filtering"))
                    await pilot.press("escape")
                    await pilot.pause(0.05)
                    self.assertEqual(app.screen.active_tab, "forms")
                    self.assertEqual(fp._filter_query, "")

                    # Narrow footer toast keeps readable width in System clean
                    await pilot.resize_terminal(56, 30)
                    app.screen.switch_to("system", sub="clean")
                    await pilot.pause(0.05)
                    tf.show_toast("ok", "toast ok", duration=5)
                    await pilot.pause(0.05)
                    self.assertGreaterEqual(tf.query_one("#toast-text").region.width, 20)

            # RepoFormScreen edit mode hides ctrl+e hint; ChooseScreen single-item hides ←→ hint
            app2 = NyxuriApp(initial_screen_factory=lambda: RepoFormScreen(mode="edit", repo={"slug": "d", "url": "https://x"}))
            async with app2.run_test(size=(80, 24)) as pilot:
                await pilot.pause(0.05)
                self.assertNotIn("ctrl+e", str(app2.screen.query_one(".hint", Static).content))

            app3 = NyxuriApp(initial_screen_factory=lambda: ChooseScreen("One", [("Only", None)]))
            async with app3.run_test(size=(80, 24)) as pilot:
                await pilot.pause(0.05)
                self.assertNotIn("←→", str(app3.screen.query_one(".hint", Static).content))

        asyncio.run(drive())


class TestTuiRevolution(unittest.TestCase):
    """Focused contracts for the redesigned OOBE, wizard, ShellModal, ConfigSync, and qs-rs UX."""

    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def test_ordered_compositors_puts_umbriel_before_niri_before_mango(self):
        from nyxuri.system.compositors import COMPOSITORS, get_main_wm, ordered_compositors

        ids = [c.id for c in ordered_compositors()]
        self.assertEqual(get_main_wm(), "umbriel")
        self.assertLess(ids.index("umbriel"), ids.index("niri"))
        self.assertLess(ids.index("niri"), ids.index("mango"))
        self.assertEqual(COMPOSITORS["umbriel"].support, "official")
        self.assertTrue(COMPOSITORS["umbriel"].main)
        self.assertFalse(COMPOSITORS["niri"].main)

    def test_wizard_defaults_and_count_exclude_backup(self):
        from nyxuri.system.compositors import Compositor
        from nyxuri.tui.wizard_model import ComponentMeta, WizardState

        st = WizardState(
            wm="umbriel",
            shell="nyxuri-shell",
            mode="full",
            selected_apps={"fish", "kitty"},
            wallpapers=True,
            backup=True,
            wms=[Compositor("umbriel", "Umbriel", (), "umbriel-portals.conf", main=True)],
            core_apps=[ComponentMeta("fish", False, False, "", "~/.config/fish", (), (), False, False, "official", "enabled", "enabled")],
            opt_apps=[],
        )
        self.assertEqual(st.shell, "nyxuri-shell")
        self.assertEqual(st.selected_component_count(), 4)
        st.backup = False
        self.assertEqual(st.selected_component_count(), 4)

    def test_centered_toast_replaces_hint_and_restores(self):
        from nyxuri.state import store
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.widgets import ToastFooter
        from textual.widgets import Static

        async def drive():
            store.mark_onboarded()
            app = NyxuriApp()
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value={"theme": "dark", "shell": "nyxuri-shell", "shell_running": False, "qs_runtime": "qs-rs", "issues": []}):
                async with app.run_test(size=(104, 34)) as pilot:
                    await pilot.pause(0.1)
                    tf = app.screen.query_one("#toast-footer", ToastFooter)
                    hint = tf.query_one("#footer-hint", Static)
                    toast = tf.query_one("#toast-text", Static)
                    self.assertTrue(hint.display)
                    self.assertFalse(toast.display)
                    tf.show_toast("ok", "dark", duration=0)
                    await pilot.pause(0.05)
                    self.assertTrue(tf.has_class("has-toast"))
                    self.assertTrue(toast.display)
                    self.assertFalse(hint.display)
                    self.assertEqual(toast.region.width, tf.region.width)
                    tf.clear_toast()
                    await pilot.pause(0.05)
                    self.assertFalse(tf.has_class("has-toast"))
                    self.assertTrue(hint.display)

        asyncio.run(drive())

    def test_shell_modal_shows_qs_rs_fallback_and_strips_brackets(self):
        from nyxuri.system.i18n import set_lang
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.shell_modal import ShellModal
        from nyxuri.tui.widgets import SpineList

        set_lang("zh")
        snap = {
            "active": "nyxuri-shell", "running_name": "nyxuri-shell", "running_pid": 4242,
            "runtime": {"stage": "IPC_READY"}, "qs_bin": "/usr/bin/qs",
            "qs_runtime": "quickshell", "missing_shell_pkgs": ["qs-rs-bin"],
            "qs_rs_migration_needed": True, "issues": [], "status": "ok",
        }

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: ShellModal(initial_snapshot=snap))
            async with app.run_test(size=(104, 34)) as pilot:
                await pilot.pause(0.1)
                scr = app.screen
                self.assertIn("quickshell", str(scr.query_one("#shell-st-rt").content))
                lst = scr.query_one("#shell-action-list", SpineList)
                prompts = [str(lst.get_option_at_index(i).prompt) for i in range(lst.option_count)]
                self.assertTrue(any("qs-rs-bin" in p for p in prompts))
                self.assertTrue(all("[运行中]" not in p for p in prompts))
                self.assertEqual(prompts[0].count("qs-rs-bin"), 1)
                self.assertNotIn("!", prompts[0])
                self.assertNotIn("!", str(scr.query_one("#shell-st-rt").content))

        asyncio.run(drive())

    def test_config_sync_screen_toggles_policy_and_submits(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.sync_screen import ConfigSyncScreen

        diffs = [
            ("umbriel", ["--- a", "+++ b", "-old", "+new"], True),
            ("kitty", ["--- a", "+++ b", "-11", "+12"], False),
        ]

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: ConfigSyncScreen(diffs, focus_uid="umbriel"))
            async with app.run_test(size=(104, 34)) as pilot:
                await pilot.pause(0.1)
                await pilot.press("m")
                await pilot.pause(0.05)
                await pilot.press("b")
                await pilot.pause(0.05)
                await pilot.press("enter")
                await pilot.pause(0.05)
            self.assertEqual(app.test_result, {"configs": ["umbriel"], "adopt": True, "backup": False})

        asyncio.run(drive())

    def test_checklist_excludes_non_summary_entries_from_count(self):
        from nyxuri.system.ask import CheckboxEntry
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.checklist_modal import ChecklistScreen

        entries = [
            CheckboxEntry("config_umbriel", "umbriel", checked=True, radio_group="wm"),
            CheckboxEntry("config_kitty", "kitty", checked=True),
            CheckboxEntry("behavior_backup", "backup", checked=True, count_in_summary=False),
        ]
        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: ChecklistScreen("t", entries))
            async with app.run_test(size=(80, 24)) as pilot:
                await pilot.pause(0.05)
                self.assertIn("2", str(app.screen.query_one("#box").border_subtitle))

        asyncio.run(drive())

    def test_wizard_portrait_centering_and_pill_buttons(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.preview import make_scene_screen

        async def drive():
            app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("wizard:3", "quickshell-fallback"))
            async with app.run_test(size=(66, 52)) as pilot:
                await pilot.pause(0.25)
                scr = app.screen
                stage = scr.query_one("#wiz-stage").region
                top_gap = stage.y
                bot_gap = 52 - stage.bottom
                self.assertLessEqual(abs(top_gap - bot_gap), 2, (top_gap, bot_gap, stage))
                b0 = str(scr.query_one("#wiz-btn-0").content)
                b1 = str(scr.query_one("#wiz-btn-1").content)
                self.assertNotIn("│", b0)
                self.assertNotIn("│", b1)
                self.assertTrue(scr.query_one("#wiz-btn-0").has_class("is-focused"))
                self.assertEqual(len(scr.query("#wiz-hint")), 0)

        asyncio.run(drive())

    def test_v2_editorial_oobe_and_focus_contracts(self):
        from textual.widgets import Static
        from nyxuri.state import store
        from nyxuri.system.i18n import set_lang
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.modals import ConfirmScreen
        from nyxuri.tui.preview import build_mock_overview, make_scene_screen
        from nyxuri.tui.sync_screen import ConfigSyncScreen
        from nyxuri.tui.theme import WORDMARK
        from nyxuri.tui.widgets import SpineList
        from nyxuri.tui.workshop import PluginsPane

        set_lang("zh")
        # Wordmark restored from HEAD: 4 equal lines of width 30
        wm_lines = WORDMARK.splitlines()
        self.assertEqual(len(wm_lines), 4)
        self.assertEqual({len(ln) for ln in wm_lines}, {30})

        async def drive():
            # 1. WelcomeScreen: README dual-line slogan, no '快速'/tags/footer/stars, 2-line unbroken spine
            app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("oobe", "quickshell-fallback"))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause(0.1)
                tagline = str(app.screen.query_one("#welcome-tagline", Static).content)
                yukkuri = str(app.screen.query_one("#welcome-yukkuri", Static).content)
                self.assertEqual(tagline, "慢慢来，搭好属于你的干净日常。")
                self.assertEqual(yukkuri, "ゆっくりしていってね！")
                self.assertEqual(len(app.screen.query("#welcome-footer")), 0)
                wm_reg = app.screen.query_one("Wordmark").region
                tag_reg = app.screen.query_one("#welcome-tagline").region
                self.assertEqual(tag_reg.y - wm_reg.bottom, 1)
                yukkuri_reg = app.screen.query_one("#welcome-yukkuri").region
                lst_reg = app.screen.query_one("#welcome-list").region
                self.assertEqual(lst_reg.y - yukkuri_reg.bottom, 2)
                wrap_reg = app.screen.query_one("#welcome-list-wrap").region
                self.assertLessEqual(abs((wrap_reg.x + wrap_reg.width / 2) - 50), 1)
                lst = app.screen.query_one("#welcome-list", SpineList)
                all_txt = "\n".join(lst.get_option_at_index(i).prompt.plain for i in range(lst.option_count))
                for banned in ("快速", "fast", "定制", "稍后", "✦", "✧"):
                    self.assertNotIn(banned, all_txt)
                opt0 = lst.get_option_at_index(0).prompt.plain
                self.assertEqual(opt0.count("\n"), 1)
                self.assertTrue(all(ln.startswith("┃ ") for ln in opt0.splitlines()))
                await pilot.press("L")
                await pilot.pause(0.05)
                self.assertIn("Take it easy", str(app.screen.query_one("#welcome-tagline", Static).content))
                self.assertEqual(str(app.screen.query_one("#welcome-yukkuri", Static).content), "ゆっくりしていってね！")
                await pilot.press("L")
                await pilot.pause(0.05)

            # 2. SetupWizard wide split-preview updates live, clean 3-word header without numbers/hint wall, zero clipping across sizes
            for size in ((104, 34), (80, 24), (66, 52), (56, 30)):
                app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("wizard:1", "quickshell-fallback"))
                async with app.run_test(size=size) as pilot:
                    await pilot.pause(0.15)
                    self.assertEqual(len(app.screen.query("#wiz-progress")), 0)
                    self.assertEqual(len(app.screen.query("#wiz-step-num")), 0)
                    self.assertEqual(len(app.screen.query("#wiz-hint")), 0)
                    step0 = str(app.screen.query_one("#wiz-step-0", Static).content)
                    self.assertIn("▔", step0)
                    self.assertNotIn("01", step0)
                    if size[0] >= 92:
                        self.assertTrue(app.screen.query_one("#wiz-stage").has_class("is-wide"))
                        prev = app.screen.query_one("#wiz-s1-preview")
                        self.assertIn("umbriel", str(prev.query_one(".wiz-prev-title", Static).content))
                        sw = app.screen.query_one("#wiz-switcher")
                        self.assertLessEqual(prev.region.bottom, sw.region.bottom, (size, prev.region, sw.region))
                        await pilot.press("down")
                        await pilot.pause(0.05)
                        self.assertIn("niri", str(prev.query_one(".wiz-prev-title", Static).content))

            app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("wizard:2", "quickshell-fallback"))
            async with app.run_test(size=(104, 34)) as pilot:
                await pilot.pause(0.15)
                plan_lines = [str(w.content) for w in app.screen.query_one("#wiz-s2-preview").query(".wiz-prev-plan")]
                self.assertTrue(any("备份" in ln and "开" in ln for ln in plan_lines), plan_lines)
                s2_list = app.screen.query_one("#wiz-s2-list", SpineList)
                sw = app.screen.query_one("#wiz-switcher")
                self.assertLessEqual(s2_list.virtual_size.height, sw.region.height, (s2_list.virtual_size, sw.region))

            for size in ((104, 34), (80, 24), (66, 52), (56, 30)):
                app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("wizard:3", "quickshell-fallback"))
                async with app.run_test(size=size) as pilot:
                    await pilot.pause(0.2)
                    b0 = app.screen.query_one("#wiz-btn-0").region
                    b1 = app.screen.query_one("#wiz-btn-1").region
                    sw = app.screen.query_one("#wiz-switcher").region
                    self.assertLessEqual(b0.bottom, size[1], (size, b0))
                    self.assertLessEqual(b1.bottom, size[1], (size, b1))
                    self.assertLessEqual(b0.bottom, sw.bottom, (size, b0, sw))

            # 3. ConfirmScreen has title, question before context, and pill buttons without │
            app = NyxuriApp(initial_screen_factory=lambda: ConfirmScreen(["删除吗？"], ["取消", "删除"], default=0, context=["保留系统包"]))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause(0.1)
                self.assertTrue(app.screen.query_one("#box").border_title)
                q = app.screen.query_one(".confirm-question").region
                c = app.screen.query_one(".confirm-context-line").region
                self.assertLess(q.y, c.y)
                self.assertNotIn("│", str(app.screen.query_one("#confirm-choice-0", Static).content))
                self.assertTrue(app.screen.query_one("#confirm-choice-0").has_class("is-focused"))

            # 4. ConfigSyncScreen keeps policy tucked under list, names plugin in diff header, and keeps hint visible
            app = NyxuriApp(initial_screen_factory=lambda: make_scene_screen("sync", "quickshell-fallback"))
            async with app.run_test(size=(100, 36)) as pilot:
                await pilot.pause(0.1)
                lst = app.screen.query_one("#sync-list").region
                pol = app.screen.query_one("#sync-policy-head").region
                hint = app.screen.query_one("#sync-hint").region
                self.assertLessEqual(pol.y - lst.bottom, 3, (lst, pol))
                self.assertLessEqual(hint.bottom, 36, hint)
                self.assertIn("umbriel", str(app.screen.query_one("#sync-diff-meta", Static).content))

            # 5. PluginsPane & FormsPane initial highlight matches right detail, and no '!' in PluginsPane
            store.mark_onboarded()
            with patch("nyxuri.tui.flows.install.probe_overview_state", return_value=build_mock_overview("quickshell-fallback")), \
                    patch("nyxuri.deploy.engine.audit_plugins", return_value={"umbriel": "Synced", "theme": "Drifted"}):
                app = NyxuriApp()
                async with app.run_test(size=(100, 36)) as pilot:
                    await pilot.pause(0.15)
                    await pilot.press("2")
                    await pilot.pause(0.15)
                    pp = app.screen.query_one("#tab-plugins", PluginsPane)
                    self.assertEqual(pp._selected_uid(), str(pp.query_one("#insp-title", Static).content))
                    plst = pp.query_one("#plugins-list", SpineList)
                    p_txt = "\n".join(plst.get_option_at_index(i).prompt.plain for i in range(plst.option_count))
                    self.assertNotIn("!", p_txt)
                    self.assertGreaterEqual(pp.query_one("#plugins-inspector").content_region.width, 48)
                    await pilot.press("3")
                    await pilot.pause(0.15)
                    fp = app.screen.query_one("#tab-forms", FormsPane)
                    self.assertEqual(fp._current_app, fp._visible_apps[0])
                    apps_opt = fp.query_one("#forms-apps", SpineList).get_option_at_index(0).prompt.plain
                    items_opt = fp.query_one("#forms-items", SpineList).get_option_at_index(1).prompt.plain
                    self.assertTrue(apps_opt.startswith("┃ "))
                    self.assertTrue(items_opt.startswith("│ "))

        asyncio.run(drive())


if __name__ == "__main__":
    unittest.main()
