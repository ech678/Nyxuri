import unittest
from unittest.mock import patch

from tests.utils import TempEnv


class TestUpgradeProbe(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_self_update_probe_identifies_affected_enabled_plugins(self):
        from nyxuri.deploy.source_utils import GitOutput
        from nyxuri.state import store
        from nyxuri.system.env import get_env
        from nyxuri.tui.flows.upgrade import _probe_self_update

        store.set_plugin("niri", state="enabled")
        env = get_env()

        def fake_git(args, *, cwd=None, timeout=60.0, env=None):
            if args[:2] == ["status", "--porcelain"]:
                return GitOutput(0, "")
            if args[:2] == ["rev-parse", "--short"] and args[-1] == "HEAD":
                return GitOutput(0, "abc1234\n")
            if args[:2] == ["rev-parse", "--abbrev-ref"]:
                return GitOutput(0, "origin/main\n")
            if "fetch" in args:
                return GitOutput(0, "")
            if args[:2] == ["rev-parse", "--short"]:
                return GitOutput(0, "def5678\n")
            if args[:2] == ["rev-list", "--count"]:
                return GitOutput(0, "2\n")
            if args[:2] == ["log", "--oneline"]:
                return GitOutput(0, "def5678 feat: update niri\n1111111 fix: kitty\n")
            if args[:2] == ["diff", "--name-only"]:
                return GitOutput(0, "plugins/niri/config.kdl\nplugins/kitty/kitty.conf\n")
            return GitOutput(0, "")

        with patch.object(env, "run_mode", "repo"), \
                patch("shutil.which", return_value="/usr/bin/git"), \
                patch("pathlib.Path.is_dir", return_value=True), \
                patch("nyxuri.tui.flows.upgrade.git_output", side_effect=fake_git):
            info = _probe_self_update(env)
        self.assertTrue(info["ok"])
        self.assertEqual(info["total"], 2)
        self.assertEqual(info["affected"], ["niri"])

    def test_self_update_probe_surfaces_git_fetch_timeout_error(self):
        from nyxuri.deploy.source_utils import GitOutput
        from nyxuri.system.env import get_env
        from nyxuri.tui.flows.upgrade import _probe_self_update

        env = get_env()
        timeout_text = "Command '['git', '-c', 'http.lowSpeedLimit=1000']' timed out after 30 seconds"

        def fake_git(args, *, cwd=None, timeout=60.0, env=None):
            if args[:2] == ["status", "--porcelain"]:
                return GitOutput(0, "")
            if args[:2] == ["rev-parse", "--short"]:
                return GitOutput(0, "abc1234\n")
            if args[:2] == ["rev-parse", "--abbrev-ref"]:
                return GitOutput(0, "origin/main\n")
            if "fetch" in args:
                return GitOutput(124, error=timeout_text, timed_out=True)
            return GitOutput(0, "")

        with patch.object(env, "run_mode", "repo"), \
                patch("shutil.which", return_value="/usr/bin/git"), \
                patch("pathlib.Path.is_dir", return_value=True), \
                patch("nyxuri.tui.flows.upgrade.git_output", side_effect=fake_git):
            info = _probe_self_update(env)
        self.assertFalse(info["ok"])
        self.assertEqual(info["error"], timeout_text)


if __name__ == "__main__":
    unittest.main()
