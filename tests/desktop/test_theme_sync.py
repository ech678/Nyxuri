import configparser
import os
import unittest
from unittest.mock import patch

from tests.utils import TempEnv


class TestThemeSync(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__()

    def test_sync_writes_both_gtk_settings_files(self):
        from nyxuri.system.theme import sync

        with patch("nyxuri.system.theme.shutil.which", return_value=None):
            self.assertEqual(sync("light"), 0)
        for version in ("gtk-3.0", "gtk-4.0"):
            parser = configparser.ConfigParser()
            parser.read(self.ctx.home / ".config" / version / "settings.ini")
            self.assertEqual(parser["Settings"]["gtk-application-prefer-dark-theme"], "false")
            self.assertEqual(parser["Settings"]["gtk-theme-name"], "adw-gtk3")

    def test_toggle_follows_daemon_mode_instead_of_inverting_it_again(self):
        from nyxuri.system.theme import sync

        for daemon_mode in ("dark", "light"):
            with patch("nyxuri.system.theme._propagate", return_value=("noctalia", daemon_mode)), \
                 patch("nyxuri.system.theme._mode_from_system") as mode_probe, \
                 patch("nyxuri.system.theme.shutil.which", return_value=None), \
                 patch("nyxuri.system.theme._sync_glow_layout") as glow:
                self.assertEqual(sync("toggle"), 0)
            mode_probe.assert_not_called()
            glow.assert_called_once_with(daemon_mode)
            parser = configparser.ConfigParser()
            parser.read(self.ctx.home / ".config" / "gtk-3.0" / "settings.ini")
            expected = "true" if daemon_mode == "dark" else "false"
            self.assertEqual(parser["Settings"]["gtk-application-prefer-dark-theme"], expected)

    def test_toggle_inverts_locally_when_no_channel_handles_it(self):
        from nyxuri.system.theme import sync

        with patch("nyxuri.system.theme._propagate", return_value=("none", None)), \
             patch("nyxuri.system.theme._mode_from_system", return_value="dark"), \
             patch("nyxuri.system.theme._nyxuri_shell_ipc", return_value=None), \
             patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch("nyxuri.system.theme._sync_glow_layout") as glow:
            self.assertEqual(sync("toggle"), 0)
        glow.assert_called_once_with("light")

    def test_status_returns_zero(self):
        from nyxuri.system.theme import status

        with patch("nyxuri.system.theme.shutil.which", return_value=None):
            self.assertEqual(status(), 0)

    def test_sync_respects_nyxuri_gtk_theme_env_precedence(self):
        from nyxuri.system.theme import sync
        import os

        env_vars = {
            "NYXURI_GTK_THEME_LIGHT": "custom-nyxuri-light",
        }
        with patch.dict(os.environ, env_vars, clear=False), \
             patch("nyxuri.system.theme.shutil.which", return_value=None):
            self.assertEqual(sync("light"), 0)
            parser = configparser.ConfigParser()
            parser.read(self.ctx.home / ".config" / "gtk-3.0" / "settings.ini")
            self.assertEqual(parser["Settings"]["gtk-theme-name"], "custom-nyxuri-light")

    def test_sync_propagates_to_nyxuri_shell_ipc(self):
        """R10: explicit mode rides the shell theme IPC when Noctalia is gone."""
        from unittest.mock import MagicMock
        from nyxuri.system.theme import sync

        calls = []

        def fake_ipc(args, timeout=3.0):
            calls.append(list(args))
            return "OK"

        # Noctalia binary absent; qs + shell tree resolvable.
        def which(name):
            return "/usr/bin/qs" if name == "qs" else None

        shell_dir = self.ctx.home / "shelltree"
        shell_dir.mkdir()
        (shell_dir / "shell.qml").write_text("// fixture\n")
        with patch("nyxuri.system.theme.shutil.which", side_effect=which), \
             patch("nyxuri.system.theme._nyxuri_shell_dir", return_value=shell_dir), \
             patch("nyxuri.system.theme._nyxuri_shell_ipc", side_effect=fake_ipc):
            self.assertEqual(sync("dark"), 0)
        self.assertIn(["theme", "set", "dark"], calls)

    def test_toggle_reads_inverts_and_sets_absolutely_over_ipc(self):
        """Toggle = status read (liveness probe) + absolute set, no readback."""
        from nyxuri.system.theme import sync
        from nyxuri.state.store import set_shell

        set_shell("nyxuri-shell")
        calls = []

        def fake_ipc(args, timeout=3.0):
            calls.append(list(args))
            if args == ["theme", "status"]:
                return "dark"
            return "OK"

        with patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch("nyxuri.system.theme._nyxuri_shell_ipc", side_effect=fake_ipc), \
             patch("nyxuri.system.theme._sync_glow_layout"):
            self.assertEqual(sync("toggle"), 0)
        self.assertEqual(calls, [["theme", "status"], ["theme", "set", "light"]])

    def test_shell_initiated_source_skips_shell_ipc_roundtrip(self):
        """NYXURI_THEME_SOURCE=shell (UiPreferences.systemThemeWriter) means
        the spawning shell already applied the mode: no IPC back into it."""
        import os
        from nyxuri.system.theme import sync

        with patch.dict(os.environ, {"NYXURI_THEME_SOURCE": "shell"}), \
             patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch("nyxuri.system.theme._nyxuri_shell_ipc") as mock_ipc:
            self.assertEqual(sync("dark"), 0)
        mock_ipc.assert_not_called()

    def test_sync_toggle_falls_back_to_system_flip_without_shells(self):
        from nyxuri.system.theme import sync

        with patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch("nyxuri.system.theme._nyxuri_shell_ipc", return_value=None):
            self.assertEqual(sync("toggle"), 0)
        # DEFAULT_MODE default is dark, so the flip lands on light.
        parser = configparser.ConfigParser()
        parser.read(self.ctx.home / ".config" / "gtk-3.0" / "settings.ini")
        self.assertEqual(parser["Settings"]["gtk-application-prefer-dark-theme"], "false")
        self.assertEqual(parser["Settings"]["gtk-theme-name"], "adw-gtk3")

    def test_sync_writes_kvantum_only_when_theme_installed(self):
        from nyxuri.system.theme import sync

        kvantum_dir = self.ctx.home / ".config" / "Kvantum" / "KvLibadwaitaDark"
        kvantum_dir.mkdir(parents=True)
        with patch("nyxuri.system.theme.shutil.which", return_value=None):
            self.assertEqual(sync("dark"), 0)
        parser = configparser.ConfigParser()
        parser.read(self.ctx.home / ".config" / "Kvantum" / "kvantum.kvconfig")
        self.assertEqual(parser["Settings"]["theme"], "KvLibadwaitaDark")

    def test_sync_swaps_glow_layout_and_reload_guards_on_niri(self):
        from nyxuri.system.theme import sync
        from nyxuri.state.store import set_plugin

        config = self.ctx.home / ".config"
        set_plugin("niri", state="disabled", form="glow")
        (config / "niri").mkdir()
        (config / "niri" / "layout-dark.kdl").write_text("// dark layout\n")
        (config / "niri" / "layout.kdl").write_text("// stale light layout\n")
        with patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "niri"}):
            self.assertEqual(sync("dark"), 0)
        self.assertEqual((config / "niri" / "layout.kdl").read_text(), "// dark layout\n")

        # Identical bytes must be a no-op (mtime-only churn avoided).
        before = (config / "niri" / "layout.kdl").stat().st_mtime_ns
        with patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "niri"}):
            self.assertEqual(sync("dark"), 0)
        self.assertEqual((config / "niri" / "layout.kdl").stat().st_mtime_ns, before)

    def test_sync_skips_glow_layout_when_form_inactive(self):
        from nyxuri.system.theme import sync
        from nyxuri.state.store import set_plugin

        config = self.ctx.home / ".config"
        set_plugin("niri", state="disabled", form="plain")
        (config / "niri").mkdir()
        (config / "niri" / "layout-dark.kdl").write_text("// dark layout\n")
        with patch("nyxuri.system.theme.shutil.which", return_value=None), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "niri"}):
            self.assertEqual(sync("dark"), 0)
        self.assertFalse((config / "niri" / "layout.kdl").exists())


if __name__ == "__main__":
    unittest.main()
