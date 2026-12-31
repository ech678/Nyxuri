"""Behavior contracts for CLI: exit code propagation, --force path, update hooks.

Safety: all tests run inside TempEnv. CLI main() calls acquire_lock, init_logger,
ensure_nyxuri_symlink — these are patched to avoid touching real system state.
"""

import os
import sys
import unittest
from unittest.mock import patch, MagicMock
from pathlib import Path

from nyxuri.system.env import PENDING_UPGRADE_ENV, PENDING_UPGRADE_MENU_ENV
from tests.utils import TempEnv


class TestRetiredModuleCommands(unittest.TestCase):
    """KM3 execution: module verbs are physically gone; invoking them still
    points at their plugin-verb replacements instead of dying silently."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _run(self, *argv):
        import contextlib
        import io
        from nyxuri.cli import main
        out, err = io.StringIO(), io.StringIO()
        with patch("sys.argv", ["nyxuri", *argv]):
            with patch("nyxuri.cli.acquire_lock"), \
                 patch("nyxuri.cli.init_logger"), \
                 patch("nyxuri.cli.ensure_nyxuri_symlink"), \
                 contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                with self.assertRaises(SystemExit) as caught:
                    main()
        return caught.exception.code, out.getvalue(), err.getvalue()

    def test_km3_5_legacy_commands_are_physically_gone(self):
        """KM3.5 enforcement: the alias table and every retired name are gone —
        old commands are plain unknown commands, not ghost pointers."""
        import io
        from nyxuri.cli import COMMANDS

        with open("nyxuri/cli.py", encoding="utf-8") as fh:
            source = fh.read()
        self.assertNotIn("RETIREMENTS", source, "the alias table must stay dead")
        retired = ("deploy", "backup", "restore", "purge", "recommended",
                   "wp", "report", "apps", "wallpapers", "greeter", "fcitx",
                   "gtk", "fisher", "preset", "-h", "--help")
        for name in retired:
            self.assertNotIn(name, COMMANDS, name)
            code, _, err = self._run(name, "extra")
            self.assertEqual(code, 2, name)
            self.assertNotIn("KM5", err, name)
        # "remove" left the KM3.5 grave: S1 resurrected it with third-party
        # plugin lifecycle semantics (operation-map 插件动词表) — a new
        # surface, not a ghost pointer of the old config-removal verb.
        self.assertIn("remove", COMMANDS)


class TestTuiHandoff(unittest.TestCase):
    """T2 M3: bare `nyxuri` on a tty hands off in-process to the Textual
    panel; missing python-textual offers a one-shot install — declining or a
    failed install falls back to the line-mode help, never the retired
    full-screen menus."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        from nyxuri.system import i18n
        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n
        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def _run_main(self):
        import contextlib
        import io
        from unittest.mock import MagicMock
        from nyxuri.cli import main
        out, err = io.StringIO(), io.StringIO()
        stdin = MagicMock()
        stdin.isatty.return_value = True
        with patch("sys.argv", ["nyxuri"]), patch("sys.stdin", stdin):
            with patch("nyxuri.cli.acquire_lock"), \
                 patch("nyxuri.cli.init_logger"), \
                 patch("nyxuri.cli.ensure_nyxuri_symlink"), \
                 contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                with self.assertRaises(SystemExit) as caught:
                    main()
        return caught.exception.code, out.getvalue(), err.getvalue()

    def test_bare_invocation_hands_off_to_textual(self):
        with patch("nyxuri.tui.ensure_textual"), patch("nyxuri.tui.main", return_value=7) as tui:
            code, out, _ = self._run_main()
        tui.assert_called_once_with()
        self.assertEqual(code, 7)

    def test_missing_textual_offers_install_then_launches(self):
        with patch("nyxuri.tui.ensure_textual",
                   side_effect=[ImportError("No module named 'textual'"), None]), \
             patch("nyxuri.tui.main", return_value=7) as tui, \
             patch("nyxuri.system.ask.prompt_confirm", return_value=True) as ask, \
             patch("nyxuri.system.pkg.install", return_value=True) as inst:
            code, out, _ = self._run_main()
        ask.assert_called_once_with("tui_textual_install_prompt", "y")
        inst.assert_called_once_with(["python-textual"])
        tui.assert_called_once_with()
        self.assertEqual(code, 7)

    def test_declined_install_falls_back_to_cli_with_guidance(self):
        with patch("nyxuri.tui.ensure_textual",
                   side_effect=ImportError("No module named 'textual'")), \
             patch("nyxuri.tui.main") as tui, \
             patch("nyxuri.system.ask.prompt_confirm", return_value=False), \
             patch("nyxuri.system.pkg.install") as inst:
            code, out, _ = self._run_main()
        inst.assert_not_called()
        tui.assert_not_called()
        self.assertEqual(code, 1)
        self.assertIn("pacman -S python-textual", out)
        self.assertIn("Usage", out)

    def test_failed_install_falls_back_to_cli_with_guidance(self):
        with patch("nyxuri.tui.ensure_textual",
                   side_effect=ImportError("No module named 'textual'")), \
             patch("nyxuri.tui.main") as tui, \
             patch("nyxuri.system.ask.prompt_confirm", return_value=True), \
             patch("nyxuri.system.pkg.install", return_value=False) as inst:
            code, out, _ = self._run_main()
        inst.assert_called_once_with(["python-textual"])
        tui.assert_not_called()
        self.assertEqual(code, 1)
        self.assertIn("Failed to install python-textual", out)
        self.assertIn("Usage", out)


class TestUpdateForcePath(unittest.TestCase):
    """update --force deploys wallpapers and replays enabled-plugin hooks."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_force_deploys_wallpapers_and_replays_hooks(self):
        from nyxuri.host.workflows import offer_overwrite_upgrade

        with patch("nyxuri.host.workflows.deploy_selected_configs", return_value=[]), \
             patch("nyxuri.host.workflows.enable_wallpapers_plugin", return_value=True) as mock_wp, \
             patch("nyxuri.host.workflows.engine.replay_enabled_hooks") as replay, \
             patch("nyxuri.host.workflows.render_completion_screen"):
            self.assertTrue(offer_overwrite_upgrade("--force"))

        mock_wp.assert_called_once_with()
        replay.assert_called_once()


class TestUserHookEntrypoints(unittest.TestCase):
    """Hooks run once only after a successful config deployment."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_force_update_runs_hooks_before_completion(self):
        from nyxuri.host.workflows import offer_overwrite_upgrade

        events = []
        with patch("nyxuri.host.workflows.deploy_selected_configs", side_effect=lambda **_: events.append("configs") or []), \
             patch("nyxuri.host.workflows.enable_wallpapers_plugin", side_effect=lambda: events.append("wallpapers") or True), \
             patch("nyxuri.host.workflows.engine.replay_enabled_hooks",
                   side_effect=lambda: events.append("plugin-hooks")), \
             patch("nyxuri.host.workflows.run_user_hooks", side_effect=lambda: events.append("hooks") or []), \
             patch("nyxuri.host.workflows.render_completion_screen", side_effect=lambda *_, **__: events.append("completion")):
            self.assertTrue(offer_overwrite_upgrade("--force"))

        self.assertEqual(events, ["configs", "wallpapers", "plugin-hooks", "hooks", "completion"])

    def test_failed_and_code_only_updates_skip_hooks(self):
        from nyxuri.host.workflows import offer_overwrite_upgrade

        with patch("nyxuri.host.workflows.deploy_selected_configs", return_value=["niri"]), \
             patch("nyxuri.host.workflows.render_completion_screen"), \
             patch("nyxuri.host.workflows.run_user_hooks") as hooks:
            self.assertFalse(offer_overwrite_upgrade("--force"))
        hooks.assert_not_called()

        with patch("nyxuri.host.workflows.run_user_hooks") as hooks:
            self.assertTrue(offer_overwrite_upgrade("--no-deploy"))
        hooks.assert_not_called()


class TestUpdateReexecHandoff(unittest.TestCase):
    """update must re-exec with the pending-upgrade marker so the deploy runs
    on the freshly pulled code, not on modules loaded before the pull."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _main_update(self, *flags, pull=True, checkout=True, exec_side_effect=None):
        from nyxuri.cli import main

        with patch("sys.argv", ["nyxuri", "update", *flags]):
            with patch("nyxuri.cli.acquire_lock"), \
                 patch("nyxuri.cli.init_logger"), \
                 patch("nyxuri.cli.ensure_nyxuri_symlink"), \
                 patch("nyxuri.cli.check_path_occlusion"), \
                 patch("nyxuri.cli.safe_git_pull", return_value=True if pull else False), \
                 patch("nyxuri.cli.safe_git_checkout_ref", return_value=True if checkout else False), \
                 patch("nyxuri.system.env.os.execve", side_effect=exec_side_effect) as mock_exec, \
                 patch("builtins.print"):
                with self.assertRaises(SystemExit) as ctx:
                    main()
        return mock_exec, ctx

    def test_update_reexecs_into_fresh_process(self):
        mock_exec, ctx = self._main_update()
        mock_exec.assert_called_once()
        target, argv, env = mock_exec.call_args[0]
        # §9 argument-shape contract: the restart goes back through the
        # permanent launcher entry — repo/standalone runs are only importable
        # there, since launcher.sh is what seeds sys.path (#138).
        launcher = Path(__file__).resolve().parent.parent / "nyxuri" / "launcher.sh"
        self.assertEqual(target, str(launcher))
        self.assertEqual(argv, [str(launcher)])
        self.assertEqual(env[PENDING_UPGRADE_ENV], "")
        self.assertNotIn(PENDING_UPGRADE_MENU_ENV, env)  # CLI source: exit after deploy
        self.assertEqual(ctx.exception.code, 0)

    def test_update_reexec_falls_back_to_module_without_launcher(self):
        with patch("nyxuri.system.env.launcher_path", return_value=None):
            mock_exec, ctx = self._main_update()
        target, argv, _ = mock_exec.call_args[0]
        self.assertEqual(target, sys.executable)
        self.assertEqual(argv, [sys.executable, "-m", "nyxuri"])
        self.assertEqual(ctx.exception.code, 0)

    def test_update_force_carries_flag(self):
        mock_exec, _ = self._main_update("--force")
        self.assertEqual(mock_exec.call_args[0][2][PENDING_UPGRADE_ENV], "--force")

    def test_update_no_deploy_also_hands_off(self):
        mock_exec, ctx = self._main_update("--no-deploy")
        mock_exec.assert_called_once()
        self.assertEqual(mock_exec.call_args[0][2][PENDING_UPGRADE_ENV], "--no-deploy")
        self.assertEqual(ctx.exception.code, 0)

    def test_update_to_ref_hands_off_too(self):
        mock_exec, _ = self._main_update("--to", "v3.0.3")
        mock_exec.assert_called_once()

    def test_reexec_failure_returns_1(self):
        mock_exec, ctx = self._main_update(exec_side_effect=OSError("boom"))
        mock_exec.assert_called_once()
        self.assertEqual(ctx.exception.code, 1)

    def test_pull_failure_returns_1_without_reexec(self):
        mock_exec, ctx = self._main_update(pull=False)
        mock_exec.assert_not_called()
        self.assertEqual(ctx.exception.code, 1)

    def test_update_keeps_foreign_cli_link(self):
        from nyxuri.cli import main

        target = self._ctx.env.home / ".local/bin" / "nyxuri"
        target.symlink_to(self._ctx.env.home / "another-launcher")
        with patch("sys.argv", ["nyxuri", "update"]), \
             patch("nyxuri.cli.acquire_lock"), \
             patch("nyxuri.cli.init_logger"), \
             patch("nyxuri.cli.safe_git_pull", return_value=None), \
             patch("builtins.print"):
            with self.assertRaises(SystemExit) as ctx:
                main()

        self.assertEqual(ctx.exception.code, 0)
        self.assertTrue(target.is_symlink())
        self.assertEqual(target.resolve(strict=False), (self._ctx.env.home / "another-launcher").resolve(strict=False))


class TestCliLinkOwnershipCallChains(unittest.TestCase):
    """Install and update retain an entry Nyxuri does not own."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_install_keeps_foreign_cli_file(self):
        from nyxuri.cli import main

        target = self._ctx.env.home / ".local/bin" / "nyxuri"
        target.write_text("my launcher")
        with patch("sys.argv", ["nyxuri", "install", "config"]), \
             patch("nyxuri.cli.acquire_lock"), \
             patch("nyxuri.cli.init_logger"), \
             patch("nyxuri.cli.install_configs_workflow", return_value=True):
            with self.assertRaises(SystemExit) as ctx:
                main()

        self.assertEqual(ctx.exception.code, 0)
        self.assertEqual(target.read_text(), "my launcher")


class TestCheckNewDepsPostUpdate(unittest.TestCase):
    """check_new_deps_post_update should detect and offer to install missing deps."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_no_missing_deps_no_action(self):
        from nyxuri.host.workflows import check_new_deps_post_update

        with patch("nyxuri.host.workflows.get_missing_deps", return_value=[]):
            with patch("nyxuri.host.workflows.install_selected_deps") as mock_install:
                check_new_deps_post_update()

        mock_install.assert_not_called()

    def test_missing_deps_non_interactive_auto_installs(self):
        from nyxuri.host.workflows import check_new_deps_post_update

        with patch("nyxuri.host.workflows.get_missing_deps", return_value=["some-pkg"]):
            with patch("sys.stdin.isatty", return_value=False):
                with patch("nyxuri.host.workflows.install_selected_deps") as mock_install:
                    with patch("builtins.print"):
                        check_new_deps_post_update()

        mock_install.assert_called_once_with(["some-pkg"])


class TestPendingUpgradeBranch(unittest.TestCase):
    """The fresh process handed the pending-upgrade marker must run the deploy
    offer there (on new code), then exit — or hand off to the Textual panel
    when the update came from the interactive menu."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        os.environ.pop(PENDING_UPGRADE_ENV, None)
        os.environ.pop(PENDING_UPGRADE_MENU_ENV, None)
        self._ctx.__exit__()

    def _main_pending(self, env_extra, tty=False, offer_result=True):
        from nyxuri.cli import main

        fake_stdin = MagicMock()
        fake_stdin.isatty.return_value = tty
        os.environ.update(env_extra)

        with patch("sys.argv", ["nyxuri"]), \
             patch("sys.stdin", fake_stdin), \
             patch("nyxuri.cli.acquire_lock"), \
             patch("nyxuri.cli.init_logger"), \
             patch("nyxuri.cli.ensure_nyxuri_symlink"), \
             patch("nyxuri.cli.offer_overwrite_upgrade", return_value=offer_result) as mock_offer, \
             patch("nyxuri.cli.check_new_deps_post_update") as mock_check, \
             patch("nyxuri.cli.launch_tui", return_value=0) as mock_tui, \
             patch("builtins.print"):
            if tty:
                try:
                    main()
                except SystemExit as e:
                    ctx = e
                else:
                    ctx = None
            else:
                with self.assertRaises(SystemExit) as ctx:
                    main()
        return mock_offer, mock_check, mock_tui, ctx

    def test_pending_flag_deploys_and_exits(self):
        mock_offer, mock_check, _, ctx = self._main_pending({PENDING_UPGRADE_ENV: "--force"})
        mock_offer.assert_called_once_with("--force")
        mock_check.assert_called_once()
        self.assertEqual(ctx.exception.code, 0)
        self.assertNotIn(PENDING_UPGRADE_ENV, os.environ)  # marker consumed

    def test_pending_deploy_failure_exits_1(self):
        _, _, _, ctx = self._main_pending({PENDING_UPGRADE_ENV: ""}, offer_result=False)
        self.assertEqual(ctx.exception.code, 1)

    def test_pending_cli_source_exits_even_interactive(self):
        _, _, mock_tui, ctx = self._main_pending({PENDING_UPGRADE_ENV: ""}, tty=True)
        mock_tui.assert_not_called()
        self.assertIsNotNone(ctx)
        self.assertEqual(ctx.code, 0)

    def test_pending_menu_source_hands_off_to_panel(self):
        env = {PENDING_UPGRADE_ENV: "", PENDING_UPGRADE_MENU_ENV: "1"}
        _, _, mock_tui, ctx = self._main_pending(env, tty=True)
        mock_tui.assert_called_once_with()
        self.assertIsNotNone(ctx)
        self.assertEqual(ctx.code, 0)


class TestDistroGuard(unittest.TestCase):
    """Non-Arch systems must get a clear message instead of a wall of pacman errors."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_install_full_blocked_without_pacman(self):
        from nyxuri.host.workflows import install_configs_workflow

        with patch("nyxuri.host.workflows.shutil.which", return_value=None), \
             patch("nyxuri.host.workflows.run_master_component_menu") as menu, \
             patch("builtins.print") as prn:
            result = install_configs_workflow("full")

        self.assertFalse(result)
        menu.assert_not_called()
        printed = " ".join(str(c.args[0]) for c in prn.call_args_list)
        self.assertIn("pacman", printed)

    def test_install_config_mode_not_blocked(self):
        from nyxuri.host.workflows import install_configs_workflow

        with patch("nyxuri.host.workflows.shutil.which", return_value=None), \
             patch("sys.stdin.isatty", return_value=True), \
             patch("nyxuri.host.workflows.run_master_component_menu", return_value=None), \
             patch("builtins.print"):
            result = install_configs_workflow("config")

        self.assertTrue(result)  # cancelled-by-user path, not the distro guard

    def test_install_summary_reports_already_enabled_honestly(self):
        from nyxuri.deploy.engine import Step
        from nyxuri.host.workflows import install_configs_workflow
        from nyxuri.system.i18n import msg

        class _Reporter:
            def __init__(self):
                self.summary_args = None

            def phase(self, *args, **kwargs): pass
            def step_start(self, *args, **kwargs): pass
            def step_line(self, *args, **kwargs): pass
            def step_finish(self, *args, **kwargs): pass

            def summary(self, ok, headline, rows, sections):
                self.summary_args = (ok, headline, rows, sections)

        def fake_plugin_on(uid, install_packages=None):
            return [Step(uid, True, "already-enabled")]

        reporter = _Reporter()
        with patch("nyxuri.host.workflows.catalog.plugin_ids", return_value=["fish", "kitty"]), \
             patch("nyxuri.host.workflows.engine.plugin_on", side_effect=fake_plugin_on), \
             patch("nyxuri.host.workflows.sync_gateway_scripts"), \
             patch("nyxuri.host.workflows.store.mark_onboarded"):
            ok = install_configs_workflow(
                "config",
                selection={"configs": ["fish", "kitty"], "wallpapers": False, "backup": False},
                reporter=reporter,
                skip_packages=True,
            )

        self.assertTrue(ok)
        _ok, headline, rows, sections = reporter.summary_args
        self.assertEqual(headline, msg("tui_summary_noop"))
        cfg_row = next(r for r in rows if r[0] == msg("tui_kv_configs"))
        self.assertEqual(cfg_row[2], "warn")
        self.assertIn("2", cfg_row[1])
        self.assertTrue(any(msg("summary_already_enabled_hint") in lines for _t, lines in sections))

    def test_component_menu_probes_declared_packages(self):
        """组件菜单对可选插件做已装判定：走声明包名，不再读退役的 detect 字段。

        回归用例：R0-2 步 5 处决 ``detect`` 后，菜单曾因 ``m.detect`` 直接
        AttributeError 崩溃（`nyxuri` 主菜单 → 应用配置）。
        """
        from nyxuri.host.workflows import run_master_component_menu
        from nyxuri.deploy.manifest import discover_manifest_apps

        probed = []

        with patch("nyxuri.host.workflows.discover_optional_apps",
                   return_value=["zed"]), \
             patch("nyxuri.host.workflows.discover_config_items",
                   return_value=["zed"]), \
             patch("nyxuri.host.workflows.DependencyProbe") as probe_cls, \
             patch("nyxuri.host.workflows.CheckboxList") as chk, \
             patch("nyxuri.host.workflows.discover_manifest_apps",
                   return_value=[("zed", discover_manifest_apps() and
                                  dict(discover_manifest_apps())["zed"])]):
            probe_cls.return_value.installed.side_effect = lambda name: probed.append(name) or True
            chk.return_value.run.return_value = []
            run_master_component_menu(is_update=False, mode="config")

        self.assertIn("zed", probed)


class TestPreflightSudo(unittest.TestCase):
    """Preflight must not request a password when sudo is already passwordless."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    @staticmethod
    def _result(command, returncode=0):
        import subprocess
        return subprocess.CompletedProcess(command, returncode)

    def _preflight(self):
        from nyxuri.host.workflows import _phase_preflight_check
        _phase_preflight_check("full", [], False, False)

    def test_passwordless_sudo_skips_interactive_authentication(self):
        calls = []

        def fake_run(command, **kwargs):
            calls.append(command)
            return self._result(command)

        with patch("sys.stdin.isatty", return_value=True), \
             patch("nyxuri.host.workflows.subprocess.run", side_effect=fake_run), \
             patch("sys.stdout"), \
             patch("builtins.print"):
            self._preflight()

        self.assertEqual(calls, [["sudo", "-n", "/bin/sh", "-c", ":"]])

    def test_password_sudo_falls_back_to_existing_tty_commands(self):
        for isatty, expected in ((True, ["sudo", "-v"]), (False, ["sudo", "-n", "-v"])):
            with self.subTest(isatty=isatty):
                calls = []

                def fake_run(command, **kwargs):
                    calls.append(command)
                    return self._result(command, 1 if len(calls) == 1 else 0)

                with patch("sys.stdin.isatty", return_value=isatty), \
                     patch("nyxuri.host.workflows.subprocess.run", side_effect=fake_run), \
                     patch("sys.stdout"), \
                     patch("builtins.print"):
                    self._preflight()

                self.assertEqual(calls, [["sudo", "-n", "/bin/sh", "-c", ":"], expected])

    def test_failed_fallback_still_aborts(self):
        for isatty, expected in ((True, ["sudo", "-v"]), (False, ["sudo", "-n", "-v"])):
            with self.subTest(isatty=isatty):
                calls = []

                def fake_run(command, **kwargs):
                    calls.append(command)
                    return self._result(command, 1)

                with patch("sys.stdin.isatty", return_value=isatty), \
                     patch("nyxuri.host.workflows.subprocess.run", side_effect=fake_run), \
                     patch("sys.stdout"), \
                     patch("builtins.print"), \
                     self.assertRaises(SystemExit) as ctx:
                    self._preflight()

                self.assertEqual(ctx.exception.code, 1)
                self.assertEqual(calls, [["sudo", "-n", "/bin/sh", "-c", ":"], expected])


class TestCoreVerbs(unittest.TestCase):
    """KM3 core verbs: argument shapes, disclosure, Step→prose, retirement countdown.

    The real repo configs serve as the blueprint; the ledger lives in the
    temp HOME. Package/transaction side effects are patched at the cli seam.
    """

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        from nyxuri.system import i18n
        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n
        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def _run(self, *argv):
        import contextlib
        import io
        from nyxuri.cli import main
        out, err = io.StringIO(), io.StringIO()
        with patch("sys.argv", ["nyxuri", *argv]):
            with patch("nyxuri.cli.acquire_lock"), \
                 patch("nyxuri.cli.init_logger"), \
                 patch("nyxuri.cli.ensure_nyxuri_symlink"), \
                 contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                with self.assertRaises(SystemExit) as caught:
                    main()
        return caught.exception.code, out.getvalue(), err.getvalue()

    # -- argument shapes ------------------------------------------------

    def test_on_without_unit_exits_2(self):
        code, _, _ = self._run("on")
        self.assertEqual(code, 2)

    def test_on_rejects_form_flag_without_value(self):
        code, _, _ = self._run("on", "kitty", "--form")
        self.assertEqual(code, 2)

    def test_on_rejects_deprecated_preset_flag_without_value(self):
        code, _, _ = self._run("on", "kitty", "--preset")
        self.assertEqual(code, 2)

    def test_on_rejects_unknown_flag(self):
        code, _, _ = self._run("on", "kitty", "--force")
        self.assertEqual(code, 2)

    def test_on_unknown_unit_exits_2_with_hint(self):
        code, _, err = self._run("on", "no-such-plugin")
        self.assertEqual(code, 2)
        self.assertIn("Unknown plugin", err)

    def test_list_detail_unknown_unit_exits_2(self):
        code, _, err = self._run("list", "no-such-plugin")
        self.assertEqual(code, 2)
        self.assertIn("Unknown plugin", err)

    def test_doctor_rejects_second_argument(self):
        code, _, _ = self._run("doctor", "kitty", "extra")
        self.assertEqual(code, 2)

    # -- verb wiring ----------------------------------------------------

    def test_on_forwards_form_and_injected_installer(self):
        from nyxuri.cli import _package_installer
        from nyxuri.deploy.engine import Step
        captured = {}

        def fake_unit_on(plugin, *, form=None, install_packages=None):
            captured.update(plugin=plugin, form=form, installer=install_packages)
            return [Step(plugin, True, "enabled")]

        with patch("nyxuri.deploy.engine.plugin_on", side_effect=fake_unit_on), \
             patch("nyxuri.deploy.engine.missing_packages", return_value=[]):
            code, out, _ = self._run("on", "kitty", "--form", "dark")
        self.assertEqual(code, 0)
        self.assertEqual(captured["plugin"], "kitty")
        self.assertEqual(captured["form"], "dark")
        self.assertIs(captured["installer"], _package_installer)
        self.assertIn("enabled", out)

    def test_on_rejects_deprecated_preset_flag_at_r0_3(self):
        """R0-3 sweep: --preset flag is retired, rejected with exit 2."""
        code, _, _ = self._run("on", "kitty", "--preset", "dark")
        self.assertEqual(code, 2)

    def test_on_reports_missing_packages_failure(self):
        from nyxuri.deploy.engine import Step
        steps = [Step("kitty", False, "missing-packages: kitty, fish")]
        with patch("nyxuri.deploy.engine.plugin_on", return_value=steps), \
             patch("nyxuri.deploy.engine.missing_packages", return_value=[]):
            code, out, _ = self._run("on", "kitty")
        self.assertEqual(code, 1)
        self.assertIn("missing declared packages: kitty, fish", out)
        self.assertIn("[✗]", out)
        self.assertNotIn("[✓]", out)

    def test_on_hook_failure_prints_failure_and_exits_1(self):
        from nyxuri.deploy.engine import Step
        steps = [Step("kitty", True, "enabled; hook-failed: post_install", hook_failed=True)]
        with patch("nyxuri.deploy.engine.plugin_on", return_value=steps), \
             patch("nyxuri.deploy.engine.missing_packages", return_value=[]):
            code, out, _ = self._run("on", "kitty")
        self.assertEqual(code, 1)
        self.assertIn("enabled", out)
        self.assertIn("system configuration failed: post_install", out)
        self.assertIn("[✗]", out)

    def test_remove_prints_off_details_vault_and_backup(self):
        from nyxuri.deploy.engine import Step
        result = {
            "id": "org.demo.plugin",
            "dir": "/tmp/plugin",
            "backup": "/tmp/trash/org.demo.plugin",
            "off_failed": False,
            "off_steps": [Step("org.demo.plugin", True, "disabled; archived: 2; foreign-left: keep.txt")],
            "vault": "/tmp/state/vault/org.demo.plugin",
        }
        with patch("nyxuri.deploy.sources.require_third_party"), \
             patch("nyxuri.deploy.sources.remove", return_value=result):
            code, out, _ = self._run("remove", "org.demo.plugin", "-y")
        self.assertEqual(code, 0)
        self.assertIn("archived 2 custom file(s) to the Archive", out)
        self.assertIn("foreign file(s) left untouched: keep.txt", out)
        self.assertIn("Archive: /tmp/state/vault/org.demo.plugin", out)
        self.assertIn("Non-pristine plugin tree backed up: /tmp/trash/org.demo.plugin", out)

    def test_remove_off_failure_prints_steps_and_exits_1(self):
        from nyxuri.deploy.engine import Step
        result = {
            "id": "org.demo.plugin",
            "dir": None,
            "backup": None,
            "off_failed": True,
            "off_steps": [Step("org.demo.plugin", False, "hook-failed: cleanup")],
            "vault": "/tmp/state/vault/org.demo.plugin",
        }
        with patch("nyxuri.deploy.sources.require_third_party"), \
             patch("nyxuri.deploy.sources.remove", return_value=result):
            code, _, err = self._run("remove", "org.demo.plugin", "-y")
        self.assertEqual(code, 1)
        self.assertIn("system configuration failed: cleanup", err)
        self.assertIn("Archive: /tmp/state/vault/org.demo.plugin", err)

    def test_off_forwards_cascade_flag(self):
        from nyxuri.deploy.engine import Step
        with patch("nyxuri.deploy.engine.plan_off", return_value=["kitty"]) as plan, \
             patch("nyxuri.deploy.engine.plugin_off",
                   return_value=[Step("kitty", True, "disabled")]) as off:
            code, out, _ = self._run("off", "kitty", "--cascade")
        plan.assert_called_once_with("kitty")
        off.assert_called_once_with("kitty", cascade=True)
        self.assertEqual(code, 0)
        self.assertIn("disabled", out)

    def test_off_blocked_without_cascade_never_transacts(self):
        with patch("nyxuri.deploy.engine.plan_off", return_value=["kitty", "bar"]) as plan, \
             patch("nyxuri.deploy.engine.plugin_off") as off:
            code, _, err = self._run("off", "kitty")
        plan.assert_called_once_with("kitty")
        off.assert_not_called()
        self.assertEqual(code, 1)
        self.assertIn("blocked by enabled dependents: bar", err)

    # -- list / doctor ----------------------------------------------------

    def test_list_prints_blueprint_inventory(self):
        code, out, _ = self._run("list")
        self.assertEqual(code, 0)
        self.assertIn("kitty", out)
        self.assertIn("niri", out)

    def test_list_header_aligns_with_row_columns(self):
        """`nyxuri list` header shares the row grid (2sp + 24 + 12), composed in
        code with display-width padding — never hand-spaced translation strings."""
        import re
        from nyxuri.system.width import ANSI_ESCAPE_RE

        code, out, _ = self._run("list")
        self.assertEqual(code, 0)
        lines = [ANSI_ESCAPE_RE.sub("", l) for l in out.splitlines()]
        header_idx = next(i for i, l in enumerate(lines) if l.lstrip().startswith("Plugin"))
        header_cols = [(m.start(), m.group()) for m in re.finditer(r"\S+", lines[header_idx])]
        self.assertEqual([t for _, t in header_cols], ["Plugin", "State", "Form"])
        row = next(l for l in lines[header_idx + 1:] if l.strip())
        tokens = [(m.start(), m.group()) for m in re.finditer(r"\S+", row)]
        self.assertEqual(len(tokens), 3, row)
        self.assertEqual(header_cols[1][0], tokens[1][0], "State column must start on the row grid")
        self.assertEqual(header_cols[2][0], tokens[2][0], "Form column must start on the row grid")

    def test_doctor_bare_prints_audit_then_checkup(self):
        with patch("nyxuri.deploy.engine.audit_plugins",
                   return_value={"kitty": "Synced", "fish": "Ghost"}) as audit, \
             patch("nyxuri.cli.run_doctor", return_value=True) as checkup:
            code, out, _ = self._run("doctor")
        audit.assert_called_once_with(None)
        checkup.assert_called_once()
        self.assertEqual(code, 1)
        self.assertIn("Synced", out)
        self.assertIn("Ghost", out)

    def test_doctor_unit_arg_skips_system_checkup(self):
        with patch("nyxuri.deploy.engine.audit_plugins", return_value={}) as audit, \
             patch("nyxuri.cli.run_doctor", return_value=True) as checkup:
            code, _, _ = self._run("doctor", "kitty")
        audit.assert_called_once_with("kitty")
        checkup.assert_not_called()
        self.assertEqual(code, 0)

    # -- retirement enforcement (KM3.5) ------------------------------------

    def test_retired_backup_alias_is_unknown_command(self):
        """The old `backup` alias is gone; `snapshot` is the only door."""
        code, _, err = self._run("backup")
        self.assertEqual(code, 2)
        self.assertTrue("未知命令" in err or "nknown command" in err, err)

    def test_snapshot_list_delegates_to_backup_listing(self):
        with patch("nyxuri.cli.list_backups") as listing:
            code, _, _ = self._run("snapshot", "list")
        listing.assert_called_once()
        self.assertEqual(code, 0)

    def test_snapshot_create_prints_success_path(self):
        code, out, _ = self._run("snapshot", "before-tweak")
        self.assertEqual(code, 0)
        backups = sorted((self._ctx.home / ".config" / "nyxuri" / "backups").glob("snapshot_*"))
        self.assertEqual(len(backups), 1, out)
        self.assertIn("Snapshot created", out)
        self.assertIn(str(backups[0]), out)


class TestTypeAnnotationsIntegrity(unittest.TestCase):
    """PEP 649 (Python 3.14) defers annotations, which can hide NameError until Python <=3.13.
    Force evaluation of __annotations__ across all nyxuri symbols."""

    def test_all_nyxuri_type_annotations_resolve(self):
        import importlib
        import importlib.util
        import inspect
        import pkgutil
        import nyxuri

        has_textual = importlib.util.find_spec("textual") is not None
        errors = []
        for _, modname, _ in pkgutil.walk_packages(nyxuri.__path__, prefix="nyxuri."):
            if not has_textual and (modname == "nyxuri.tui" or modname.startswith("nyxuri.tui.")):
                continue
            mod = importlib.import_module(modname)
            for name, obj in inspect.getmembers(mod):
                if (inspect.isfunction(obj) or inspect.isclass(obj)) and getattr(obj, "__module__", "") == modname:
                    try:
                        getattr(obj, "__annotations__", {})
                    except Exception as e:
                        errors.append(f"{modname}.{name}: {e}")
        self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()


class TestShellRestartDispatch(unittest.TestCase):
    """`nyxuri shell restart` delegates to the shell state machine and maps its
    tuple result onto the CLI exit code (no second implementation in cli.py)."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _run(self, *argv):
        import contextlib
        import io
        from nyxuri.cli import _cmd_shell
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = _cmd_shell(list(argv))
        return code, out.getvalue(), err.getvalue()

    def test_restart_reports_success_and_keeps_the_experimental_note(self):
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 7)), \
             patch("nyxuri.ops.missing_shell_packages", return_value=[]), \
             patch("nyxuri.host.shell.restart_shell",
                   return_value=(True, "nyxuri-shell restarted (PID: 9)")):
            code, out, _err = self._run("restart")
        self.assertEqual(code, 0)
        self.assertIn("[EXPERIMENTAL]", out)
        self.assertIn("nyxuri-shell restarted (PID: 9)", out)

    def test_restart_failure_returns_1_on_stderr(self):
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("noctalia", 7)), \
             patch("nyxuri.host.shell.restart_shell",
                   return_value=(False, "screen is locked")):
            code, out, err = self._run("restart")
        self.assertEqual(code, 1)
        self.assertIn("screen is locked", err)
        self.assertNotIn("restarted", out)

    def test_restart_rejects_extra_arguments(self):
        with self.assertRaises(SystemExit) as caught:
            self._run("restart", "noctalia")
        self.assertEqual(caught.exception.code, 2)

    def test_restart_bypasses_global_cli_lock(self):
        from nyxuri import cli

        with patch("sys.argv", ["nyxuri", "shell", "restart"]), \
             patch("nyxuri.cli.acquire_lock") as lock_mock, \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("noctalia", 7)), \
             patch("nyxuri.host.shell.restart_shell", return_value=(True, "noctalia restarted (PID: 9)")):
            with self.assertRaises(SystemExit) as caught:
                cli.main()
        self.assertEqual(caught.exception.code, 0)
        lock_mock.assert_not_called()


class TestSharedRenderLines(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        from nyxuri.system import i18n

        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n

        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def test_audit_lines_cover_tui_cli_and_plain_modes(self):
        from nyxuri import ops
        from nyxuri.system.env import ANSI_ESCAPE_RE, Colors
        from nyxuri.system.i18n import msg

        self.assertEqual(ops.audit_lines({}), [msg("cli_audit_clean")])
        report = {"niri": "Drifted", "kitty": "Synced", "fish": "Ghost", "odd": "Other"}
        tui = ops.audit_lines(report, tui_mode=True)
        self.assertEqual(tui[0], msg("cli_audit_header"))
        marks = {
            "fish": (Colors.BOLD_RED, "[✗]"),
            "kitty": (Colors.BOLD_GREEN, "[✓]"),
            "niri": (Colors.BOLD_YELLOW, "[!]"),
            "odd": (Colors.DIM, "[•]"),
        }
        for index, uid in enumerate(sorted(report), start=1):
            color, mark = marks[uid]
            self.assertEqual(tui[index], f"  {color}{mark}{Colors.RESET} {uid:<24}{report[uid]}")
        self.assertEqual(tui[-2], msg("tui_audit_drifted_hint"))
        self.assertEqual(tui[-1], msg("tui_audit_ghost_hint"))
        cli = ops.audit_lines(report, tui_mode=False)
        self.assertEqual(cli[1:-2], tui[1:-2])
        self.assertEqual(cli[-2], msg("cli_audit_drifted_hint"))
        self.assertEqual(cli[-1], msg("cli_audit_ghost_hint"))
        plain = ops.audit_lines(report, tui_mode=True, color=False)
        self.assertEqual(plain, [ANSI_ESCAPE_RE.sub("", line) for line in tui])
        self.assertNotIn(Colors.RESET, "".join(plain))

    def test_cli_audit_print_matches_shared_lines_for_tty_and_pipe(self):
        import contextlib
        import io

        from nyxuri import ops
        from nyxuri.cli import _cmd_doctor

        report = {"kitty": "Synced", "fish": "Ghost"}
        for owns, is_tty in ((True, True), (True, False), (False, False)):
            out = io.StringIO()
            if is_tty:
                out.isatty = lambda: True
            with patch.dict(os.environ, {"NO_COLOR": ""}), \
                 patch("nyxuri.deploy.engine.audit_plugins", return_value=report), \
                 patch("nyxuri.cli.run_doctor"), \
                 patch("nyxuri.system.ask.owns_tty", return_value=owns), \
                 contextlib.redirect_stdout(out):
                code = _cmd_doctor([])
            self.assertEqual(code, 1)
            self.assertEqual(
                out.getvalue().splitlines(),
                ops.audit_lines(report, tui_mode=not owns, color=is_tty),
            )

    def test_cli_doctor_unknown_plugin_keeps_stderr_and_exit_2(self):
        import contextlib
        import io

        from nyxuri.cli import _cmd_doctor

        err = io.StringIO()
        with patch("nyxuri.ops.audit_report", return_value=({}, "missing")), \
             contextlib.redirect_stderr(err):
            code = _cmd_doctor(["missing"])
        self.assertEqual(code, 2)
        self.assertIn("missing", err.getvalue())

    def test_shell_status_lines_cover_tui_cli_and_language_modes(self):
        from nyxuri import ops
        from nyxuri.system import i18n

        snapshot = {
            "active": "nyxuri-shell",
            "custom_bin": "/bin/sh",
            "effective_bin": "/bin/sh",
            "bin_ready": True,
            "running_name": "nyxuri-shell",
            "running_pid": 4321,
            "runtime": {
                "stage": "IPC_READY",
                "failure_reason": "x",
                "units": {"loaded": 3, "declared": 5},
                "tripped_units": [{"unit": "shell.dock", "reason": "empty"}],
            },
            "log_path": None,
            "log_tail": [],
        }
        tui = ops.shell_status_lines(snapshot, tui_mode=True)
        cli = ops.shell_status_lines(snapshot, tui_mode=False)
        self.assertEqual(tui[0], "Active Shell: nyxuri-shell")
        self.assertEqual(tui[1], "Running Instance: nyxuri-shell (PID 4321)")
        self.assertEqual(cli[0], "Active Shell: nyxuri-shell")
        self.assertEqual(cli[1], "Running Instance: nyxuri-shell (PID: 4321)")
        for line in (
            "Nyxuri Shell Binary: /bin/sh",
            "Nyxuri Shell Status: Ready",
            "Startup Stage: IPC_READY",
            "Failure Reason: x",
            "Loaded Units: 3/5",
            "Tripped Units: shell.dock (empty)",
        ):
            self.assertIn(line, tui)
            self.assertIn(line, cli)

        i18n.set_lang("zh")
        localized = ops.shell_status_lines(snapshot, tui_mode=True)
        self.assertEqual(localized[0], "当前外壳: nyxuri-shell")
        self.assertEqual(localized[1], "运行实例: nyxuri-shell (PID 4321)")
        english_cli = ops.shell_status_lines(snapshot, tui_mode=False)
        self.assertEqual(english_cli[0], "Active Shell: nyxuri-shell")
        self.assertEqual(english_cli[1], "Running Instance: nyxuri-shell (PID: 4321)")


class TestRepoAndUpdateCLI(unittest.TestCase):
    """CLI surface for repo management, list --json, and update --check/--all."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _run_fn(self, fn, *argv):
        import contextlib
        import io
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = fn(list(argv))
        return code, out.getvalue(), err.getvalue()

    def test_repo_lifecycle_json_and_list_json(self):
        import json
        from nyxuri.cli import _cmd_add, _cmd_list, _cmd_repo, _cmd_update

        code, out, _ = self._run_fn(_cmd_repo, "list", "--json")
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual(data["repos"][0]["slug"], "official")
        self.assertFalse(data["repos"][0]["enabled"])

        code, _, _ = self._run_fn(_cmd_repo, "remove", "official")
        self.assertEqual(code, 0)
        code, out, _ = self._run_fn(_cmd_repo, "list", "--json")
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual(data["repos"], [])
        self.assertTrue(data["official_available"])

        code, _, _ = self._run_fn(_cmd_repo, "add", "official", "--disabled")
        self.assertEqual(code, 0)

        local_repo = self._ctx.home / "my-plugins"
        plug = local_repo / "demo-plug"
        plug.mkdir(parents=True)
        (plug / "manifest.toml").write_text(
            'schemaVersion = 1\nid = "demo-plug"\nkinds = ["config"]\nlabel = "Demo"\n',
            encoding="utf-8",
        )
        (plug / "cfg.txt").write_text("ok\n", encoding="utf-8")

        code, _, _ = self._run_fn(_cmd_repo, "add", "localdev", str(local_repo))
        self.assertEqual(code, 0)
        code, out, _ = self._run_fn(_cmd_repo, "browse", "--repo", "localdev", "--json")
        self.assertEqual(code, 0)
        br = json.loads(out)
        self.assertEqual([e["id"] for e in br["entries"]], ["demo-plug"])

        code, _, _ = self._run_fn(_cmd_add, "localdev/demo-plug")
        self.assertEqual(code, 0)

        code, out, _ = self._run_fn(_cmd_list, "--json")
        self.assertEqual(code, 0)
        listed = json.loads(out)
        item = next(p for p in listed["plugins"] if p["id"] == "demo-plug")
        self.assertEqual(item["origin"], "third-party")
        self.assertTrue(item["source"]["local_only"])

        code, out, _ = self._run_fn(_cmd_update, "--check", "--json")
        self.assertEqual(code, 0)
        upd = json.loads(out)
        self.assertEqual(upd["updates"][0]["id"], "demo-plug")
        self.assertTrue(upd["updates"][0]["local_only"])

        code, out, _ = self._run_fn(_cmd_update, "--all", "-y", "--json")
        self.assertEqual(code, 0)
        res = json.loads(out)
        self.assertEqual(res["results"][0]["status"], "skipped")

    def test_update_plugin_redeploy_failure_is_reported(self):
        from nyxuri.cli import _cmd_update_plugin
        from nyxuri.deploy.engine import Step
        preview = {"ref": "main", "diff": "M payload.txt\n", "old_commit": "a", "new_commit": "b"}
        applied = {
            "id": "demo",
            "applied": True,
            "redeployed": False,
            "redeploy_ok": False,
            "redeploy_steps": [Step("demo", False, "missing-packages: foo")],
        }
        with patch("nyxuri.deploy.sources.update", return_value=preview), \
             patch("nyxuri.deploy.sources.update_apply", return_value=applied):
            code, out, _ = self._run_fn(_cmd_update_plugin, "demo", "-y")
        self.assertEqual(code, 1)
        self.assertIn("Updated: demo", out)
        self.assertIn("missing declared packages: foo", out)
        self.assertNotIn("re-applied configuration", out)

    def test_update_all_reports_redeploy_failure(self):
        from nyxuri.cli import _cmd_update
        rows = [{
            "id": "demo",
            "status": "updated",
            "ref": "main",
            "redeployed": False,
            "redeploy_ok": False,
            "redeploy_error": "demo: missing declared packages: foo",
        }]
        with patch("nyxuri.deploy.sources.update_all", return_value=rows):
            code, _, err = self._run_fn(_cmd_update, "--all", "-y")
        self.assertEqual(code, 1)
        self.assertIn("missing declared packages: foo", err)
