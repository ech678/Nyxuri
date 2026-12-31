import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from nyxuri.system import env as core


class EnvironmentResetApiTest(unittest.TestCase):
    def setUp(self):
        keys = ("HOME", "XDG_STATE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME")
        self._old = {key: os.environ.get(key) for key in keys}
        self.addCleanup(self._restore)
        core.reset_environment()

    def _restore(self):
        for key, value in self._old.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
        core.reset_environment()

    def _set_home(self, home: Path) -> None:
        os.environ["HOME"] = str(home)
        os.environ["XDG_STATE_HOME"] = str(home / ".local/state")
        os.environ["XDG_CONFIG_HOME"] = str(home / ".config")
        os.environ["XDG_DATA_HOME"] = str(home / ".local/share")
        os.environ["XDG_CACHE_HOME"] = str(home / ".cache")

    def test_reset_environment_rebuilds_and_clears_dir_caches(self):
        with tempfile.TemporaryDirectory() as raw:
            first = Path(raw) / "first"
            (first / "Pictures").mkdir(parents=True)
            self._set_home(first)
            no_output = subprocess.CompletedProcess([], 0, "", "")
            with patch("nyxuri.system.proc.subprocess.run", return_value=no_output):
                self.assertEqual(core.get_pics_dir(), first / "Pictures")
            self.assertEqual(core.get_env().home, first)

            second = Path(raw) / "second"
            (second / "Pictures").mkdir(parents=True)
            self._set_home(second)
            core.reset_environment()
            with patch("nyxuri.system.proc.subprocess.run", return_value=no_output):
                self.assertEqual(core.get_pics_dir(), second / "Pictures")
            self.assertEqual(core.get_env().home, second)

    def test_set_environment_and_context_restore_previous(self):
        with tempfile.TemporaryDirectory() as raw:
            home = Path(raw)
            self._set_home(home)
            core.reset_environment()
            base = core.get_env()
            core.set_environment(base)
            self.assertIs(core.get_env(), base)
            with core.environment_context() as current:
                self.assertIsNot(current, base)
                self.assertEqual(current.home, home)
                self.assertIs(core.get_env(), current)
            self.assertIs(core.get_env(), base)
            with core.environment_context(base) as current:
                self.assertIs(current, base)
            self.assertIs(core.get_env(), base)


if __name__ == "__main__":
    unittest.main()
