import contextlib
import io
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from tests.utils import TempEnv


class _Tty(io.StringIO):
    def isatty(self):
        return True


class StartupLoggingTest(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()
        self.env = self.ctx.env
        from nyxuri.system import env as env_module
        from nyxuri.system import i18n

        self.env_module = env_module
        self.old_log = getattr(env_module, "_STATE").log_file
        self.old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n

        getattr(self.env_module, "_STATE").log_file = self.old_log
        i18n.set_lang(self.old_lang)
        self.ctx.__exit__()

    def write_log(self, count=850):
        log = self.env.state_dir / "install.log"
        log.write_text("".join(f"line-{i}\n" for i in range(count)), encoding="utf-8")
        return log

    def test_append_only_keeps_history_and_writes_no_header(self):
        log = self.write_log(850)
        self.env_module.init_logger(append_only=True)
        self.assertEqual(log.read_text(encoding="utf-8"), "".join(f"line-{i}\n" for i in range(850)))
        self.env_module.log_msg("WARN", "append-only probe")
        text = log.read_text(encoding="utf-8")
        self.assertTrue(text.startswith("line-0\n"))
        self.assertIn("line-849\n", text)
        self.assertIn("append-only probe", text)
        self.assertNotIn("Session Started", text)

    def test_default_logger_keeps_rotation_and_header(self):
        log = self.write_log(850)
        self.env_module.init_logger()
        lines = log.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 801)
        self.assertNotIn("line-0", lines)
        self.assertIn("Session Started", lines[-1])
        self.assertIn("[mode: Local Path]", lines[-1])

    def test_lock_free_command_logs_warn_without_lock_or_rotation(self):
        log = self.write_log(850)
        from nyxuri import cli
        from nyxuri.system.env import log_msg

        def fake_status(*, json_output=False):
            log_msg("WARN", "readonly probe warning")
            return 0

        out = io.StringIO()
        err = io.StringIO()
        with patch("sys.argv", ["nyxuri", "theme", "status", "--json"]), \
             patch("nyxuri.cli.acquire_lock") as lock, \
             patch("nyxuri.host.theme.status", side_effect=fake_status), \
             contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            with self.assertRaises(SystemExit) as caught:
                cli.main()
        self.assertEqual(caught.exception.code, 0)
        lock.assert_not_called()
        text = log.read_text(encoding="utf-8")
        self.assertTrue(text.startswith("line-0\n"))
        self.assertIn("readonly probe warning", text)
        self.assertNotIn("Session Started", text)

    def test_help_fast_path_stays_lock_free(self):
        from nyxuri import cli

        out = io.StringIO()
        with patch("sys.argv", ["nyxuri", "help"]), \
             patch("nyxuri.cli.acquire_lock") as lock, \
             contextlib.redirect_stdout(out):
            with self.assertRaises(SystemExit) as caught:
                cli.main()
        self.assertEqual(caught.exception.code, 0)
        lock.assert_not_called()
        self.assertIn("Usage", out.getvalue())


class StartupRecoveryTest(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()
        self.env = self.ctx.env
        from nyxuri.system import env as env_module
        from nyxuri.system import i18n

        self.env_module = env_module
        self.old_log = getattr(env_module, "_STATE").log_file
        self.old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n

        getattr(self.env_module, "_STATE").log_file = self.old_log
        i18n.set_lang(self.old_lang)
        self.ctx.__exit__()

    def make_journal(self):
        from nyxuri.deploy import atomic

        dest = self.env.config_dir / "kitty"
        old_dest = self.env.config_dir / "kitty.old.99999"
        tmp_new = self.env.config_dir / "kitty.new.99999"
        old_dest.mkdir(parents=True)
        (old_dest / "kitty.conf").write_text("font_size 12\n", encoding="utf-8")
        tmp_new.mkdir(parents=True)
        (tmp_new / "kitty.conf").write_text("stale\n", encoding="utf-8")
        getattr(atomic, "_swap_journal_begin")(dest, old_dest, tmp_new)
        return dest

    def run_cli(self, argv):
        from nyxuri import cli

        out = io.StringIO()
        err = io.StringIO()
        with patch("sys.argv", ["nyxuri", *argv]), \
             patch("nyxuri.cli.acquire_lock"), \
             patch("nyxuri.cli.ensure_nyxuri_symlink"), \
             contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            with self.assertRaises(SystemExit) as caught:
                cli.main()
        return caught.exception.code, out.getvalue(), err.getvalue()

    def test_cli_reports_recovered_swap_path_and_logs(self):
        dest = self.make_journal()
        code, out, err = self.run_cli(["list"])
        self.assertEqual(code, 0)
        self.assertTrue((dest / "kitty.conf").is_file())
        self.assertIn("Recovered interrupted deployment(s)", err)
        self.assertIn(str(dest), err)
        log = (self.env.state_dir / "install.log").read_text(encoding="utf-8")
        self.assertIn("recovered interrupted swap(s)", log)
        self.assertIn(str(dest), log)

    def test_cli_reports_recovery_failure_without_aborting_command(self):
        with patch("nyxuri.deploy.atomic.recover_interrupted_swaps", side_effect=RuntimeError("boom")):
            code, out, err = self.run_cli(["list"])
        self.assertEqual(code, 0)
        self.assertIn("Interrupted-swap recovery failed", err)
        self.assertIn("boom", err)
        log = (self.env.state_dir / "install.log").read_text(encoding="utf-8")
        self.assertIn("ERROR", log)
        self.assertIn("boom", log)

    def test_tui_entry_reports_recovered_swap(self):
        dest = self.make_journal()
        from nyxuri.tui import __main__ as tui_entry

        err = io.StringIO()
        with patch("sys.stdin", _Tty()), \
             patch("sys.stdout", _Tty()), \
             patch("os.geteuid", return_value=1000), \
             patch("nyxuri.system.env.acquire_lock"), \
             patch("nyxuri.system.env.ensure_nyxuri_symlink"), \
             patch("nyxuri.tui.ensure_textual"), \
             patch("nyxuri.tui.main", return_value=0) as tui_main, \
             contextlib.redirect_stderr(err):
            code = getattr(tui_entry, "_main")()
        self.assertEqual(code, 0)
        tui_main.assert_called_once_with()
        self.assertTrue((dest / "kitty.conf").is_file())
        self.assertIn("Recovered interrupted deployment(s)", err.getvalue())
        self.assertIn(str(dest), err.getvalue())


class UpdateSnapshotVisibilityTest(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()
        self.env = self.ctx.env
        from nyxuri.system import i18n

        self.old_lang = i18n.get_lang()
        i18n.set_lang("en")

    def tearDown(self):
        from nyxuri.system import i18n

        i18n.set_lang(self.old_lang)
        self.ctx.__exit__()

    def stage_unit(self):
        configs = self.env.home / "configs-src"
        plugin = configs / "app"
        plugin.mkdir(parents=True, exist_ok=True)
        (plugin / "manifest.toml").write_text(
            'schemaVersion = 1\nid = "app"\nkinds = ["config"]\npackages = []\n',
            encoding="utf-8",
        )
        (plugin / "a.conf").write_text("v1\n", encoding="utf-8")
        self.env.plugins_src = configs
        import nyxuri.deploy.deploy as _deploy_core
        import nyxuri.deploy.manifest as _deploy_manifest

        _deploy_core.clear_config_items_cache()
        _deploy_manifest.clear_manifest_cache()
        return plugin

    def snapshots(self):
        backups = self.env.nyx_dir / "backups"
        if not backups.is_dir():
            return []
        return sorted(backups.glob("snapshot_*"))

    def test_auto_backup_returns_snapshot_path_and_notice(self):
        from nyxuri.host import workflows

        snapshot = getattr(workflows, "_auto_backup")()
        self.assertIsNotNone(snapshot)
        self.assertTrue(snapshot.is_dir())
        notices = getattr(workflows, "_snapshot_notice")(snapshot)
        self.assertEqual(len(notices), 1)
        self.assertIn(str(snapshot), notices[0])
        self.assertEqual(getattr(workflows, "_snapshot_notice")(None), [])

    def test_update_notice_includes_pre_update_snapshot_path(self):
        from nyxuri.host import workflows

        self.stage_unit()
        captured = {}

        def fake_completion(mode, **kwargs):
            captured.update(kwargs)

        with patch("sys.stdin.isatty", return_value=False), \
             patch("nyxuri.host.workflows.enable_wallpapers_plugin", return_value=True), \
             patch("nyxuri.host.workflows.enable_theme_plugin", return_value=True), \
             patch("nyxuri.host.workflows.run_user_hooks", return_value=[]), \
             patch("nyxuri.host.workflows.render_completion_screen", side_effect=fake_completion):
            ok = workflows.offer_overwrite_upgrade("")
        self.assertTrue(ok)
        snapshots = self.snapshots()
        self.assertEqual(len(snapshots), 1)
        notices = captured.get("notice_lines") or []
        self.assertTrue(any(str(snapshots[0]) in line for line in notices), notices)

    def test_selection_backup_flag_controls_snapshot(self):
        from nyxuri.host import workflows

        self.stage_unit()
        captured = {}

        def fake_finish(mode, **kwargs):
            captured.update(kwargs)

        with patch("nyxuri.host.workflows.finish_successful_deploy", side_effect=fake_finish), \
             patch("nyxuri.host.workflows.enable_theme_plugin"):
            ok_without = workflows.offer_overwrite_upgrade(
                "", selection={"configs": ["app"], "wallpapers": False, "backup": False}
            )
        self.assertTrue(ok_without)
        self.assertEqual(self.snapshots(), [])
        self.assertFalse(any("snapshot_" in line for line in (captured.get("notice_lines") or [])))
        captured.clear()
        with patch("nyxuri.host.workflows.finish_successful_deploy", side_effect=fake_finish), \
             patch("nyxuri.host.workflows.enable_theme_plugin"):
            ok_with = workflows.offer_overwrite_upgrade(
                "", selection={"configs": ["app"], "wallpapers": False, "backup": True}
            )
        self.assertTrue(ok_with)
        snapshots = self.snapshots()
        self.assertEqual(len(snapshots), 1)
        notices = captured.get("notice_lines") or []
        self.assertTrue(any(str(snapshots[0]) in line for line in notices), notices)


if __name__ == "__main__":
    unittest.main()
