"""Behavior contracts for timeout degradation (timed_run + call sites).

v3.0.3 shipped `timeout=` on external commands but only network.py caught
TimeoutExpired — every other site turned a hang into a crash (real-world:
fisher install stalled on weak network, whole deploy died mid-flow). These
tests pin the degrade semantics: external commands are polish, never
load-bearing; a timeout must skip the step and move on.
"""

import subprocess
import sys
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import call, patch

from tests.utils import TempEnv
# Imports consolidated from the dissolved bugfix ledger.
import contextlib
import io
import os



def _cp(returncode=0, stdout=""):
    return CompletedProcess(args=[], returncode=returncode, stdout=stdout)


class TestTimedRun(unittest.TestCase):

    def test_timeout_degrades_to_none(self):
        from nyxuri.system.env import timed_run

        with patch("nyxuri.system.env.subprocess.run", side_effect=subprocess.TimeoutExpired(cmd=["x"], timeout=5)):
            self.assertIsNone(timed_run(["x"], 5, check=False))

    def test_passes_through_args_and_result(self):
        import os

        from nyxuri.system.env import timed_run

        with patch("nyxuri.system.env.subprocess.run", return_value=_cp(0)) as m:
            r = timed_run(["x"], 7, check=False, capture_output=True)
        m.assert_called_once_with(["x"], timeout=7, check=False, capture_output=True,
                                  env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"})
        self.assertEqual(r.returncode, 0)

    def test_child_interpreters_never_write_bytecode(self):
        """Blueprint-tree hook execution must not litter __pycache__ (plugin-model §1)."""
        import os

        from nyxuri.system.env import timed_run

        clean_env = {"PATH": "/usr/bin", "HOME": "/tmp"}
        with patch("nyxuri.system.env.subprocess.run", return_value=_cp(0)) as m:
            timed_run(["x"], 5, check=False, env=clean_env)
        (env,) = (call.kwargs["env"] for call in m.call_args_list)
        self.assertEqual(env["PYTHONDONTWRITEBYTECODE"], "1")
        self.assertEqual(env["PATH"], "/usr/bin")

    def test_missing_binary_degrades_to_none(self):
        from nyxuri.system.env import timed_run

        with patch("nyxuri.system.env.subprocess.run", side_effect=FileNotFoundError("missing")):
            self.assertIsNone(timed_run(["nonexistent-bin"], 5, check=False))

    def test_oserror_degrades_to_none(self):
        from nyxuri.system.env import timed_run

        with patch("nyxuri.system.env.subprocess.run", side_effect=OSError("permission denied")):
            self.assertIsNone(timed_run(["inaccessible-bin"], 5, check=False))

    def test_empty_cmd_does_not_raise(self):
        from nyxuri.system.env import timed_run

        with patch("nyxuri.system.env.subprocess.run", side_effect=FileNotFoundError()):
            self.assertIsNone(timed_run([], 5, check=False))
        with patch("nyxuri.system.env.subprocess.run", side_effect=subprocess.TimeoutExpired(cmd=[], timeout=5)):
            self.assertIsNone(timed_run([], 5, check=False))


class TestPostInstallHooksIndependence(unittest.TestCase):
    """A timed-out hook (theme-sync) must not abort the remaining hooks (fisher)."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_sync_timeout_does_not_block_deploy_services(self):
        from nyxuri.host.workflows import phase_post_install_services

        with patch("nyxuri.host.theme.sync", side_effect=RuntimeError("theme failure")), \
             patch("builtins.print"):
            result = phase_post_install_services()
        self.assertIsNone(result, "a failing theme sync is absorbed, not propagated")


class TestUserPostDeployHooks(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.hooks_dir = self._ctx.env.nyx_dir / "hooks"

    def tearDown(self):
        self._ctx.__exit__()

    def test_runs_scripts_in_filename_order_with_bash_argv(self):
        from nyxuri.deploy.deploy import USER_HOOK_TIMEOUT, run_user_hooks

        self.hooks_dir.mkdir(parents=True)
        first = self.hooks_dir / "10-first.sh"
        second = self.hooks_dir / "20-second.sh"
        first.touch()
        second.touch()
        (self.hooks_dir / "ignored.txt").touch()
        (self.hooks_dir / "directory.sh").mkdir()

        with patch("nyxuri.deploy.deploy.timed_run", return_value=_cp(0)) as run:
            self.assertEqual(run_user_hooks(), [])

        self.assertEqual(run.call_args_list, [
            call(["bash", str(first)], USER_HOOK_TIMEOUT, check=False),
            call(["bash", str(second)], USER_HOOK_TIMEOUT, check=False),
        ])

    def test_timeout_and_failure_do_not_stop_later_hooks(self):
        from nyxuri.deploy.deploy import run_user_hooks

        self.hooks_dir.mkdir(parents=True)
        hooks = [self.hooks_dir / name for name in ("10-timeout.sh", "20-failure.sh", "30-later.sh")]
        for hook in hooks:
            hook.touch()

        with patch("nyxuri.deploy.deploy.timed_run", side_effect=[None, _cp(7), _cp(0)]) as run, \
             patch("nyxuri.deploy.deploy.log_msg") as log, \
             patch("builtins.print") as output:
            diagnostics = run_user_hooks()

        self.assertEqual(len(diagnostics), 2)
        self.assertEqual(run.call_args_list, [
            call(["bash", str(hooks[0])], 30, check=False),
            call(["bash", str(hooks[1])], 30, check=False),
            call(["bash", str(hooks[2])], 30, check=False),
        ])
        self.assertTrue(all(entry.kwargs == {"file": sys.stderr} for entry in output.call_args_list))
        log.assert_has_calls([
            call("WARN", f"User deploy hook {hooks[0].name} timed out after 30s"),
            call("WARN", f"User deploy hook {hooks[1].name} exited with 7"),
        ])

    def test_completion_keeps_hook_diagnostics_after_clear_screen(self):
        from nyxuri.deploy.deploy import render_completion_screen

        output = StringIO()
        with patch("sys.stdin.isatty", return_value=False), \
             patch("nyxuri.deploy.deploy.show_logo"), \
             redirect_stdout(output):
            render_completion_screen(chosen_items=[], hook_diagnostics=["hook failed"])

        self.assertIn("hook failed", output.getvalue().rsplit("\033[H\033[J", 1)[-1])


class TestDepsTimeout(unittest.TestCase):

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_pacman_timeout_degrades_to_empty_set(self):
        from nyxuri.system.pkg import DependencyProbe
        with patch("nyxuri.system.pkg.timed_run", return_value=None):
            self.assertEqual(DependencyProbe().packages, set())

    def test_fc_list_timeout_degrades_to_empty(self):
        from nyxuri.system.pkg import DependencyProbe
        with patch("nyxuri.system.pkg.timed_run", return_value=None):
            self.assertEqual(DependencyProbe().fonts, "")

    def test_gi_probe_timeout_reports_missing(self):
        from nyxuri.system.pkg import DependencyProbe
        with patch("nyxuri.system.pkg.timed_run", return_value=None):
            self.assertFalse(DependencyProbe().installed("python-gobject"))


class TestDoctorTimeout(unittest.TestCase):
    """One stalled probe must not kill the whole diagnosis."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_check_timeout_does_not_abort_run_doctor(self):
        from nyxuri.host.doctor import run_doctor

        def boom(env):
            raise subprocess.TimeoutExpired(cmd="probe", timeout=1)

        with patch("nyxuri.host.doctor.DOCTOR_SECTIONS", [("doctor_sec_x", [boom])]), \
             patch("builtins.print"):
            self.assertTrue(run_doctor())


class TestGitTimeout(unittest.TestCase):
    """safe_git_pull must return False (not crash) when the reset step stalls."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        # TempEnv defaults repo_dir to the real repo root — redirect into the
        # temp HOME so we never mkdir inside the actual repository tree.
        self._ctx.env.repo_dir = self._ctx.home / "repo"
        (self._ctx.env.repo_dir / ".git").mkdir(parents=True)

    def tearDown(self):
        self._ctx.__exit__()

    def test_reset_timeout_returns_false(self):
        from nyxuri.system.net import safe_git_pull

        fake_env = type("E", (), {"run_mode": "cache"})()
        with patch("nyxuri.system.net.get_env", return_value=fake_env), \
             patch("nyxuri.system.net.shutil.which", return_value=True), \
             patch("nyxuri.system.net.subprocess.run", return_value=_cp(0, "")), \
             patch("nyxuri.system.net.run_git_transfer", side_effect=[_cp(1), _cp(0)]), \
             patch("nyxuri.system.net.timed_run", return_value=None):
            self.assertIs(safe_git_pull(self._ctx.env.repo_dir), False)


class TestGtkThemeTimeout(unittest.TestCase):

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()


class TestGitOutputSeam(unittest.TestCase):
    def test_git_output_passes_shape_and_returns_raw_streams(self):
        from nyxuri.deploy.source_utils import git_output

        done = CompletedProcess(["git", "status", "--porcelain"], 0, " M file\n", "")
        with patch("nyxuri.deploy.source_utils.subprocess.run", return_value=done) as run:
            res = git_output(["status", "--porcelain"], cwd="/repo", timeout=7, env={"LC_ALL": "C"})
        self.assertEqual((res.returncode, res.stdout, res.stderr, res.error), (0, " M file\n", "", ""))
        self.assertFalse(res.timed_out)
        args, kwargs = run.call_args
        self.assertEqual(args[0], ["git", "status", "--porcelain"])
        self.assertEqual(kwargs["cwd"], "/repo")
        self.assertEqual(kwargs["timeout"], 7)
        self.assertTrue(kwargs["capture_output"])
        self.assertTrue(kwargs["text"])
        self.assertFalse(kwargs["check"])
        self.assertEqual(kwargs["env"]["LC_ALL"], "C")
        self.assertIn("PATH", kwargs["env"])

    def test_git_output_reports_timeout_and_spawn_error_as_data(self):
        from nyxuri.deploy.source_utils import GIT_SPAWN_ERROR_RC, GIT_TIMEOUT_RC, git_output

        with patch(
            "nyxuri.deploy.source_utils.subprocess.run",
            side_effect=subprocess.TimeoutExpired(["git", "fetch"], 15),
        ):
            timed = git_output(["fetch"], timeout=15)
        self.assertTrue(timed.timed_out)
        self.assertEqual(timed.returncode, GIT_TIMEOUT_RC)
        self.assertIn("timed out", timed.error)

        with patch(
            "nyxuri.deploy.source_utils.subprocess.run",
            side_effect=FileNotFoundError("git"),
        ):
            missing = git_output(["status"])
        self.assertFalse(missing.timed_out)
        self.assertEqual(missing.returncode, GIT_SPAWN_ERROR_RC)
        self.assertEqual(missing.error, "git")

    def test_git_output_keeps_nonzero_streams_separate_from_spawn_error(self):
        from nyxuri.deploy.source_utils import git_output

        done = CompletedProcess(["git", "status"], 1, "out", "fatal: bad\n")
        with patch("nyxuri.deploy.source_utils.subprocess.run", return_value=done):
            res = git_output(["status"])
        self.assertEqual((res.returncode, res.stdout, res.stderr, res.error), (1, "out", "fatal: bad\n", ""))

    def test_source_utils_git_out_adapts_shared_result(self):
        from nyxuri.deploy.source_utils import GitOutput, _git, _git_out

        with patch(
            "nyxuri.deploy.source_utils.git_output",
            return_value=GitOutput(0, " abc123 \n"),
        ) as call:
            self.assertEqual(_git_out(Path("/repo"), "rev-parse", "HEAD", timeout=5), "abc123")
        args, kwargs = call.call_args
        self.assertEqual(tuple(args[0]), ("rev-parse", "HEAD"))
        self.assertEqual(kwargs["cwd"], Path("/repo"))
        self.assertEqual(kwargs["timeout"], 5)

        with patch(
            "nyxuri.deploy.source_utils.git_output",
            side_effect=[GitOutput(1, "partial", "fatal"), GitOutput(124, error="boom", timed_out=True)],
        ):
            self.assertEqual(_git_out(Path("/repo"), "status"), "")
            with patch("nyxuri.deploy.source_utils.log_msg") as log:
                self.assertIsNone(_git(Path("/repo"), "status"))
        log.assert_called_once()


if __name__ == "__main__":
    unittest.main()


def _quiet(fn, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()):
        return fn(*args, **kwargs)


class TestGitTimeoutDegrades(unittest.TestCase):

    def _repo(self, ctx):
        repo = ctx.env.repo_dir
        repo.mkdir(parents=True, exist_ok=True)
        (repo / ".git").mkdir(exist_ok=True)
        return repo

    def test_safe_git_pull_timeout_returns_falsy(self):
        import nyxuri.system.net as net
        with TempEnv() as ctx:
            repo = self._repo(ctx)

            def fake_run(cmd, **kwargs):
                if "pull" in cmd or "fetch" in cmd:
                    raise subprocess.TimeoutExpired(cmd, 120)
                return subprocess.CompletedProcess(cmd, 0, "", "")

            with patch("shutil.which", return_value="/usr/bin/git"), \
                 patch("subprocess.run", side_effect=fake_run):
                self.assertFalse(_quiet(net.safe_git_pull, repo))

    def test_safe_git_checkout_ref_timeout_returns_falsy(self):
        import nyxuri.system.net as net
        with TempEnv() as ctx:
            repo = self._repo(ctx)

            def fake_run(cmd, **kwargs):
                if "fetch" in cmd or "checkout" in cmd:
                    raise subprocess.TimeoutExpired(cmd, 120)
                return subprocess.CompletedProcess(cmd, 0, "", "")

            with patch("shutil.which", return_value="/usr/bin/git"), \
                 patch("subprocess.run", side_effect=fake_run):
                self.assertFalse(_quiet(net.safe_git_checkout_ref, repo, "v1"))
