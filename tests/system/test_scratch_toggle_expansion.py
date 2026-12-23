"""Tests for shell-style command splitting and expansion in niri-scratch-toggle.sh."""

import json
import os
import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

_TOGGLE = Path(__file__).resolve().parents[2] / "plugins" / "niri" / "scripts" / "niri-scratch-toggle.sh"


class TestScratchToggleExpansion(unittest.TestCase):
    def _setup_env(self, home: Path):
        bindir = home / "bin"
        bindir.mkdir(exist_ok=True)
        calls_file = home / "niri_calls.jsonl"

        mock_niri = bindir / "niri"
        mock_niri.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "with open(os.environ['NIRI_CALLS'], 'a', encoding='utf-8') as f:\n"
            "    f.write(json.dumps(sys.argv[1:]) + '\\n')\n",
            encoding="utf-8",
        )
        mock_niri.chmod(0o755)

        mock_neovide = bindir / "neovide"
        mock_neovide.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        mock_neovide.chmod(0o755)

        env_vars = {
            **os.environ,
            "HOME": str(home),
            "PATH": f"{bindir}:/usr/bin:/bin",
            "NIRI_CALLS": str(calls_file),
            "XDG_RUNTIME_DIR": str(home),
        }
        return env_vars, calls_file

    def _run_toggle(self, cmd: str, env_vars: dict[str, str]):
        return subprocess.run(
            ["bash", str(_TOGGLE), cmd],
            capture_output=True,
            text=True,
            timeout=10,
            env=env_vars,
        )

    def _read_calls(self, calls_file: Path) -> list[list[str]]:
        if not calls_file.exists():
            return []
        return [
            json.loads(line)
            for line in calls_file.read_text(encoding="utf-8").splitlines()
            if line.strip()
        ]

    def test_tilde_in_argument_expands(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle("neovide ~/.config/niri/config.kdl", env_vars)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(
                self._read_calls(calls_file),
                [["msg", "action", "spawn", "--", "neovide", f"{ctx.home}/.config/niri/config.kdl"]],
            )

    def test_env_var_in_argument_expands(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle("neovide $HOME/notes.md", env_vars)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(
                self._read_calls(calls_file),
                [["msg", "action", "spawn", "--", "neovide", f"{ctx.home}/notes.md"]],
            )

    def test_quoted_argument_with_spaces_stays_single_arg(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle('neovide "~/my notes/file name.kdl"', env_vars)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(
                self._read_calls(calls_file),
                [["msg", "action", "spawn", "--", "neovide", f"{ctx.home}/my notes/file name.kdl"]],
            )

    def test_single_leading_tilde_script_path(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            script = ctx.home / ".config" / "niri" / "scripts" / "toggle-eyecare.sh"
            script.parent.mkdir(parents=True, exist_ok=True)
            script.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            script.chmod(0o755)

            res = self._run_toggle("~/.config/niri/scripts/toggle-eyecare.sh", env_vars)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(
                self._read_calls(calls_file),
                [["msg", "action", "spawn", "--", str(script)]],
            )

    def test_shell_metacharacters_remain_literal(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            marker = ctx.home / "should_not_exist"
            res = self._run_toggle(f"neovide $(id) | cat && touch {marker} > {marker}", env_vars)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertFalse(marker.exists())
            self.assertEqual(
                self._read_calls(calls_file),
                [["msg", "action", "spawn", "--", "neovide", "$(id)", "|", "cat", "&&", "touch", str(marker), ">", str(marker)]],
            )

    def test_unbalanced_quotes_errors_without_spawning(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle('neovide "unclosed', env_vars)
            self.assertNotEqual(res.returncode, 0)
            self.assertTrue(res.stderr.strip())
            self.assertEqual(self._read_calls(calls_file), [])

    def test_whitespace_only_errors_without_spawning(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle("   ", env_vars)
            self.assertNotEqual(res.returncode, 0)
            self.assertTrue(res.stderr.strip())
            self.assertEqual(self._read_calls(calls_file), [])

    def test_missing_executable_refuses_without_spawning(self):
        with TempEnv() as ctx:
            env_vars, calls_file = self._setup_env(ctx.home)
            res = self._run_toggle("nonexistent-app ~/.config/niri/config.kdl", env_vars)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("refusing", res.stderr)
            self.assertEqual(self._read_calls(calls_file), [])


if __name__ == "__main__":
    unittest.main()
