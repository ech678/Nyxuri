"""Regression tests for upstream defects fixed during the bug-hunt rounds.

Each test reproduces a concrete failure that shipped in v4.0.0-alpha.1 and
asserts the corrected behavior, so the defect cannot silently return.
"""

import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch, MagicMock

from tests.utils import SHELL_DIR, TempEnv


def _quiet(fn, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        return fn(*args, **kwargs)


class TestShellSwitcherClassification(unittest.TestCase):

    def test_third_party_quickshell_is_not_nyxuri_shell(self):
        from nyxuri.host import shell as shell_switcher
        with TempEnv():
            cmdline = b"quickshell\x00-p\x00/home/u/.config/quickshell\x00"
            real_read = Path.read_bytes
            def fake_read(self):
                # Stage the fake quickshell AND neuter the argv-fallback: a bare
                # `quickshell` is only ours when /proc/<pid>/environ carries both
                # NYXURI markers — reading the HOST process 4242's environ leaks
                # the live desktop into the test, so pin it to marker-free.
                if str(self) == "/proc/4242/cmdline":
                    return cmdline
                if str(self) == "/proc/4242/environ":
                    return b"LANG=C.UTF-8"
                return real_read(self)
            from nyxuri.host import shell_paths
            with patch.object(shell_paths, "find_pids",
                              side_effect=lambda pat: [4242] if pat in ("qs", "quickshell") else []), \
                 patch.object(Path, "read_bytes", fake_read):
                self.assertEqual(shell_switcher.probe_running_shells(), [])

    def test_already_active_keeps_the_running_bin(self):
        from nyxuri.host import shell as shell_switcher
        from nyxuri.state.store import custom_shell_bin, set_shell
        with TempEnv():
            old_bin = str(Path(tempfile.mkdtemp()) / "old-shell")
            new_bin = str(Path(tempfile.mkdtemp()) / "new-shell")
            Path(old_bin).write_text("#!/bin/sh\n", encoding="utf-8")
            Path(new_bin).write_text("#!/bin/sh\n", encoding="utf-8")
            set_shell("nyxuri-shell", old_bin)
            with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                 patch.object(shell_switcher, "probe_running_shells", return_value=[("nyxuri-shell", 111)]), \
                 patch.object(shell_switcher, "preflight_shell", return_value=(True, new_bin, "")), \
                 patch.object(shell_switcher, "spawn_shell") as spawn, \
                 patch.object(shell_switcher, "ensure_compositor_gateway_scripts"), \
                 patch.object(shell_switcher, "is_shell_locked", return_value=False):
                ok, _ = shell_switcher.hot_switch_shell("nyxuri-shell", new_bin)
            self.assertTrue(ok)
            self.assertFalse(spawn.called)
            self.assertEqual(custom_shell_bin(), old_bin)

    def test_failed_restore_returns_tuple_instead_of_raising(self):
        from nyxuri.host import shell as shell_switcher
        with TempEnv():
            attempts = {"n": 0}

            def flaky(name, bin_path):
                attempts["n"] += 1
                if attempts["n"] == 1:
                    raise FileExistsError(17, "File exists")
                raise OSError(13, "Permission denied")

            with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                 patch.object(shell_switcher, "probe_running_shells", return_value=[("noctalia", 1234)]), \
                 patch.object(shell_switcher, "preflight_shell", return_value=(True, "/bin/sh", "")), \
                 patch.object(shell_switcher, "spawn_shell", side_effect=flaky), \
                 patch.object(shell_switcher, "ensure_compositor_gateway_scripts"), \
                 patch.object(shell_switcher, "stop_shell_process", return_value=True), \
                 patch.object(shell_switcher, "stop_all_shell_instances", return_value=True), \
                 patch.object(shell_switcher, "is_shell_locked", return_value=False), \
                 patch.object(shell_switcher.shutil, "which", return_value="/usr/bin/noctalia"):
                ok, message = shell_switcher.hot_switch_shell("nyxuri-shell", "/bin/sh")
            self.assertFalse(ok)
            self.assertIn("also failed", message)

    def test_probe_sees_parent_shell_dispatching_a_unit_switch(self):
        # Regression (2026-10-17): UnitControlService dispatches `nyxuri
        # on/off shell.X` from inside the RUNNING shell, so this CLI's
        # parent process IS the qs instance the bridge must notify.
        # probe_running_shells() used to exclude getppid(), went blind
        # there, and every shell-originated unit-changed delivery became
        # a silent no-op (toggles landed the ledger, the desktop never
        # re-projected). Reproduces the exact topology: a fake qs process
        # (binary exec, argv preserved verbatim in /proc) → child prober
        # whose getppid() is that qs.
        from nyxuri.host import shell as shell_switcher
        repo = Path(shell_switcher.__file__).resolve().parents[2]
        with TempEnv() as ctx:
            fake_wrapper = ctx.home / "nyxuri-shell"
            fake_wrapper.write_text("#!/bin/sh\n", encoding="utf-8")
            fake_wrapper.chmod(0o755)
            # resolve_custom_bin() via env pins known_shell_dirs to ctx.home,
            # so the fake instance must target -p ctx.home to classify.
            prober = ctx.home / "prober.py"
            prober.write_text(
                "import json\n"
                "from nyxuri.host import shell as shell_switcher\n"
                "print(json.dumps(shell_switcher.probe_running_shells()))\n",
                encoding="utf-8")
            out_path = ctx.home / "probe-out.json"
            err_path = ctx.home / "probe-err.txt"
            # The fake qs is the real python binary (execve keeps argv
            # verbatim: /proc shows "qs -c ... -p ... --no-duplicate").
            # -c must precede -p or CPython's own parser would reject -p.
            # The driver text ships inside the fake cmdline, so it touches
            # no module names (classify() bad-lists several); the prober
            # path travels via env instead.
            driver = (
                "import json, os, subprocess\n"
                "r = subprocess.run([os.environ['PROBE_PY'], os.environ['PROBER']],\n"
                "                   capture_output=True, text=True, timeout=25)\n"
                "with open(os.environ['PROBE_OUT'], 'w', encoding='utf-8') as fh:\n"
                "    fh.write(json.dumps({'out': r.stdout, 'err': r.stderr}))\n"
            )
            env = dict(os.environ,
                       NYXURI_CUSTOM_SHELL_BIN=str(fake_wrapper),
                       PROBE_PY=sys.executable, PROBER=str(prober), PROBE_OUT=str(out_path),
                       PYTHONPATH=str(repo) + os.pathsep + os.environ.get("PYTHONPATH", ""))
            fakeqs = subprocess.Popen(
                ["qs", "-c", driver, "-p", str(ctx.home), "--no-duplicate"],
                executable=sys.executable, env=env,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                fakeqs.wait(timeout=30)
            except subprocess.TimeoutExpired:
                fakeqs.kill()
                self.fail("fake qs instance did not exit")
            self.assertTrue(out_path.exists(), "prober driver wrote nothing")
            payload = json.loads(out_path.read_text(encoding="utf-8"))
            self.assertTrue(payload["out"].strip(),
                            f"prober produced no output; stderr: {payload['err']}")
            result = [tuple(item) for item in json.loads(payload["out"])]
            self.assertIn(("nyxuri-shell", fakeqs.pid), result)

class TestShellLauncherConfigRoot(unittest.TestCase):

    def _launcher(self):
        return SHELL_DIR / "nyxuri-shell"

    def test_launcher_ignores_a_divergent_xdg_config_home(self):
        self.assertNotIn("XDG_CONFIG_HOME", self._launcher().read_text(encoding="utf-8"))

    def test_radial_launcher_runs_the_deployed_tool_despite_divergent_xdg(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            tool = home / ".config" / "noctalia" / "tools" / "orbit-launcher.py"
            tool.parent.mkdir(parents=True)
            tool.write_text('#!/bin/sh\nprintf "ORBIT-LAUNCHER-STARTED\\n"\n', encoding="utf-8")
            tool.chmod(0o755)
            result = subprocess.run(
                ["bash", str(self._launcher()), "--action", "radial-launcher"],
                capture_output=True, text=True,
                env={"HOME": str(home), "XDG_CONFIG_HOME": str(home / "elsewhere"),
                     "PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("ORBIT-LAUNCHER-STARTED", result.stdout)

    def test_translate_runs_the_deployed_tool(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            tool = home / ".config" / "noctalia" / "tools" / "orbit-translate.py"
            tool.parent.mkdir(parents=True)
            tool.write_text('#!/bin/sh\nprintf "ORBIT-TRANSLATE-STARTED\\n"\n', encoding="utf-8")
            tool.chmod(0o755)
            result = subprocess.run(
                ["bash", str(self._launcher()), "--action", "translate"],
                capture_output=True, text=True,
                env={"HOME": str(home), "XDG_CONFIG_HOME": str(home / "elsewhere"),
                     "PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("ORBIT-TRANSLATE-STARTED", result.stdout)

    def test_launcher_tool_channel_boundaries(self):
        wrapper = self._launcher().read_text(encoding="utf-8")
        self.assertNotIn("NyxNiri", wrapper)
        self.assertNotIn("find_action_tool", wrapper)
        self.assertIn("action-tools.sh", wrapper)
        self.assertIn("run_action_tool", wrapper)
        self.assertIn("action_tools_run", wrapper)
        for action in (
            "launcher)", "session)", "settings)", "clipboard)", "lock)",
            "wallpaper-random)", "wallpaper-picker)", "radial-launcher)",
            "translate)", "super-down)", "super-up)", "stage)", "status)",
            "check-ready)", "restart)", "stop)",
        ):
            self.assertIn(action, wrapper)
        gateway = (SHELL_DIR.parent / "nyxuri" / "scripts" / "shell-action.sh").read_text(encoding="utf-8")
        self.assertNotIn("find_action_tool", gateway)
        self.assertIn("action-tools.sh", gateway)
        self.assertIn("run_action_tool", gateway)
        helper = (SHELL_DIR.parent / "nyxuri" / "scripts" / "action-tools.sh").read_text(encoding="utf-8")
        self.assertIn("nyxuri.host.tools", helper)
        self.assertIn("nyxuri tool --exec", helper)

class TestRuntimeHomeContract(unittest.TestCase):

    def test_shell_and_python_resolve_the_same_runtime_home(self):
        import shutil
        bash = shutil.which("bash")
        if not bash:
            self.skipTest("bash is not available")
        lib = SHELL_DIR / "scripts" / "lib"
        with tempfile.TemporaryDirectory() as temporary:
            env = {"HOME": temporary, "PATH": os.environ.get("PATH", "/usr/bin:/bin")}
            shell = subprocess.run(
                [bash, "-c", 'source "%s"\nnyxuri_paths_init\nprintf "%%s" "$NYXURI_SHELL_RUNTIME_HOME"'
                 % (lib / "nyxuri-paths.sh")],
                capture_output=True, text=True, env=env)
            self.assertEqual(shell.returncode, 0, shell.stderr)
            python = subprocess.run(
                [sys.executable, "-c",
                 'import sys; sys.path.insert(0, "%s")\n'
                 'from nyxuri_paths import NyxuriPaths\n'
                 'sys.stdout.write(str(NyxuriPaths.from_environment().runtime_home))' % lib],
                capture_output=True, text=True, env=env)
            self.assertEqual(python.returncode, 0, python.stderr)
        self.assertEqual(shell.stdout, python.stdout)
        self.assertTrue(shell.stdout.endswith("/nyxuri/runtime/nyxuri"), shell.stdout)


class TestShellRestart(unittest.TestCase):
    """`nyxuri shell restart` restarts exactly what is running — and nothing else.

    The verb is recovery, so the ledger must stay untouched and ambiguous
    fields must be refused rather than resolved by guesswork.
    """

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _restart(self, instances, **overrides):
        from nyxuri.host import shell as shell_switcher
        proc = MagicMock(pid=4321)
        proc.poll.return_value = None
        stub = {
            "probe_running_shells": instances,
            "preflight_shell": (True, "/bin/sh", ""),
            "is_shell_locked": False,
            "stop_all_shell_instances": True,
            "wait_shell_ready": True,
            "spawn_shell": proc,
        }
        stub.update(overrides)
        mocks = {}
        with contextlib.ExitStack() as stack:
            stack.enter_context(patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}))
            for name, value in stub.items():
                if isinstance(value, Exception):
                    mocks[name] = stack.enter_context(
                        patch.object(shell_switcher, name, side_effect=value))
                else:
                    mocks[name] = stack.enter_context(
                        patch.object(shell_switcher, name, return_value=value))
            mocks["set_shell"] = stack.enter_context(patch.object(shell_switcher, "set_shell"))
            result = shell_switcher.restart_shell()
        return result, mocks

    def test_restarts_whatever_is_running_without_touching_the_ledger(self):
        result, mocks = self._restart([("nyxuri-shell", 111)])
        self.assertTrue(result[0], result[1])
        self.assertIn("nyxuri-shell restarted (PID: 4321)", result[1])
        mocks["stop_all_shell_instances"].assert_called_once_with(
            "nyxuri-shell", "/bin/sh", timeout=2.5)
        mocks["spawn_shell"].assert_called_once_with("nyxuri-shell", "/bin/sh")
        mocks["set_shell"].assert_not_called()

    def test_noctalia_is_a_valid_restart_target(self):
        result, mocks = self._restart([("noctalia", 222)])
        self.assertTrue(result[0], result[1])
        mocks["spawn_shell"].assert_called_once_with("noctalia", "/bin/sh")
        mocks["stop_all_shell_instances"].assert_called_once_with(
            "noctalia", "/bin/sh", timeout=2.5)

    def test_ambiguous_field_is_refused_instead_of_guessed(self):
        result, mocks = self._restart([("nyxuri-shell", 1), ("noctalia", 2)])
        self.assertFalse(result[0])
        self.assertIn("ambiguous", result[1])
        mocks["stop_all_shell_instances"].assert_not_called()
        mocks["spawn_shell"].assert_not_called()

    def test_empty_field_is_not_a_restart(self):
        result, mocks = self._restart([])
        self.assertFalse(result[0])
        self.assertIn("No running shell", result[1])
        mocks["spawn_shell"].assert_not_called()

    def test_no_wayland_session_is_refused_before_probing(self):
        from nyxuri.host import shell as shell_switcher
        with patch.object(shell_switcher, "probe_running_shells") as probe, \
             patch.object(shell_switcher, "spawn_shell") as spawn:
            result = shell_switcher.restart_shell()
        self.assertFalse(result[0])
        self.assertIn("Wayland", result[1])
        probe.assert_not_called()
        spawn.assert_not_called()

    def test_locked_screen_is_refused(self):
        result, mocks = self._restart([("nyxuri-shell", 111)], is_shell_locked=True)
        self.assertFalse(result[0])
        self.assertIn("locked", result[1])
        mocks["stop_all_shell_instances"].assert_not_called()
        mocks["spawn_shell"].assert_not_called()

    def test_failed_preflight_aborts(self):
        result, mocks = self._restart(
            [("nyxuri-shell", 111)], preflight_shell=(False, "", "binary missing"))
        self.assertFalse(result[0])
        self.assertIn("binary missing", result[1])
        mocks["spawn_shell"].assert_not_called()

    def test_stop_failure_aborts_without_spawning(self):
        result, mocks = self._restart(
            [("nyxuri-shell", 111)], stop_all_shell_instances=False)
        self.assertFalse(result[0])
        self.assertIn("Failed to stop", result[1])
        mocks["spawn_shell"].assert_not_called()

    def test_spawn_failure_is_reported(self):
        result, _mocks = self._restart([("nyxuri-shell", 111)], spawn_shell=OSError("boom"))
        self.assertFalse(result[0])
        self.assertIn("boom", result[1])

    def test_failed_readiness_sweeps_and_points_at_the_session_log(self):
        result, mocks = self._restart([("nyxuri-shell", 111)], wait_shell_ready=False)
        self.assertFalse(result[0])
        self.assertIn("nyxuri-shell-session.log", result[1])
        self.assertEqual(mocks["stop_all_shell_instances"].call_count, 2)

    def test_stop_shell_process_reaps_direct_child_without_hanging_on_zombie(self):
        """A shell spawned earlier by the same long-lived process (e.g. TUI)
        becomes a zombie when terminated until reaped; os.kill(pid, 0) still
        succeeds on zombies, which used to make stop_shell_process time out."""
        from nyxuri.host import shell as shell_switcher

        fake_shell = self._ctx.home / "fake-shell.sh"
        fake_shell.write_text("#!/bin/sh\nexec sleep 30\n", encoding="utf-8")
        fake_shell.chmod(0o755)

        proc = shell_switcher.spawn_shell("noctalia", str(fake_shell))
        pid = proc.pid
        try:
            start = time.monotonic()
            stopped = shell_switcher.stop_shell_process("noctalia", pid, str(fake_shell), timeout=0.6)
            elapsed = time.monotonic() - start
            self.assertTrue(stopped, "stop_shell_process hung on unreaped direct child zombie")
            self.assertLess(elapsed, 0.5, f"expected immediate reap, took {elapsed:.2f}s")
            with self.assertRaises(ChildProcessError):
                os.waitpid(pid, os.WNOHANG)
        finally:
            try:
                os.kill(pid, 9)
            except ProcessLookupError:
                pass
            try:
                proc.wait(timeout=1.0)
            except Exception:
                pass

    def test_restart_succeeds_for_direct_child_spawned_in_same_process(self):
        """Reproduces switching then immediately restarting inside one TUI session."""
        from nyxuri.host import shell as shell_switcher

        fake_shell = self._ctx.home / "fake-shell.sh"
        fake_shell.write_text("#!/bin/sh\nexec sleep 30\n", encoding="utf-8")
        fake_shell.chmod(0o755)

        first = shell_switcher.spawn_shell("noctalia", str(fake_shell))
        first_pid = first.pid
        second_pid = None
        try:
            with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                 patch.object(shell_switcher, "probe_running_shells", return_value=[("noctalia", first_pid)]), \
                 patch.object(shell_switcher, "preflight_shell", return_value=(True, str(fake_shell), "")), \
                 patch.object(shell_switcher, "is_shell_locked", return_value=False), \
                 patch.object(shell_switcher, "wait_shell_ready", return_value=True):
                ok, message = shell_switcher.restart_shell()
            self.assertTrue(ok, message)
            match = re.search(r"PID:\s*(\d+)", message)
            self.assertIsNotNone(match, message)
            second_pid = int(match.group(1))
            self.assertNotEqual(second_pid, first_pid)
            with self.assertRaises(ChildProcessError):
                os.waitpid(first_pid, os.WNOHANG)
        finally:
            for pid in (first_pid, second_pid):
                if not pid:
                    continue
                try:
                    os.kill(pid, 9)
                except ProcessLookupError:
                    pass
                try:
                    os.waitpid(pid, 0)
                except ChildProcessError:
                    pass
            try:
                first.wait(timeout=1.0)
            except Exception:
                pass

    def test_pid_exited_treats_zombie_stat_as_exited_and_alive_as_running(self):
        from nyxuri.host import shell as shell_switcher

        real_read_text = Path.read_text

        def fake_stat(state_char, num_threads=1):
            def _reader(self, *args, **kwargs):
                if str(self) == "/proc/99999/stat":
                    # Fields after ')': state(0) .. num_threads(17)
                    mid = " ".join(["0"] * 16)
                    return f"99999 (qs (worker)) {state_char} {mid} {num_threads} 0\n"
                return real_read_text(self, *args, **kwargs)
            return _reader

        with patch("nyxuri.host.shell.os.waitpid", side_effect=ChildProcessError), \
             patch("nyxuri.host.shell.os.kill", return_value=None):
            with patch.object(Path, "read_text", fake_stat("Z", num_threads=1)):
                self.assertTrue(shell_switcher._pid_exited(99999))
            with patch.object(Path, "read_text", fake_stat("S", num_threads=1)):
                self.assertFalse(shell_switcher._pid_exited(99999))

    def test_pid_exited_waits_for_worker_threads_when_leader_is_zombie(self):
        from nyxuri.host import shell as shell_switcher

        real_read_text = Path.read_text
        real_iterdir = Path.iterdir
        worker_state = {"ch": "R"}

        def fake_stat(self, *args, **kwargs):
            s = str(self)
            mid = " ".join(["0"] * 16)
            if s == "/proc/99999/stat":
                return f"99999 (qs) Z {mid} 2 0\n"
            if s == "/proc/99999/task/99999/stat":
                return f"99999 (qs) Z {mid} 2 0\n"
            if s == "/proc/99999/task/100000/stat":
                return f"100000 (qs-worker) {worker_state['ch']} {mid} 2 0\n"
            return real_read_text(self, *args, **kwargs)

        def fake_iterdir(self):
            if str(self) == "/proc/99999/task":
                return iter([Path("/proc/99999/task/99999"), Path("/proc/99999/task/100000")])
            return real_iterdir(self)

        with patch("nyxuri.host.shell.os.waitpid", side_effect=ChildProcessError), \
             patch("nyxuri.host.shell.os.kill", return_value=None), \
             patch.object(Path, "read_text", fake_stat), \
             patch.object(Path, "iterdir", fake_iterdir):
            self.assertFalse(shell_switcher._pid_exited(99999))
            worker_state["ch"] = "Z"
            self.assertTrue(shell_switcher._pid_exited(99999))

    def test_stop_shell_process_skips_sigterm_when_ipc_stop_exits_gracefully(self):
        from nyxuri.host import shell as shell_switcher

        fake_bin = self._ctx.home / "nyxuri-shell"
        fake_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        fake_bin.chmod(0o755)

        exited_calls = {"n": 0}

        def fake_exited(_pid):
            exited_calls["n"] += 1
            return exited_calls["n"] >= 2

        with patch("nyxuri.system.proc.subprocess.run") as run_mock, \
             patch("nyxuri.host.shell._pid_exited", side_effect=fake_exited), \
             patch("nyxuri.host.shell.os.kill") as kill_mock:
            stopped = shell_switcher.stop_shell_process("nyxuri-shell", 54321, str(fake_bin), timeout=1.0)
        self.assertTrue(stopped)
        run_mock.assert_called_once()
        kill_mock.assert_not_called()

    def test_early_exit_reports_exit_code_instead_of_readiness_timeout(self):
        from nyxuri.host import shell as shell_switcher

        proc = MagicMock(pid=4321)
        proc.poll.return_value = 0
        with contextlib.ExitStack() as stack:
            stack.enter_context(patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}))
            stack.enter_context(patch.object(shell_switcher, "probe_running_shells", return_value=[("nyxuri-shell", 111)]))
            stack.enter_context(patch.object(shell_switcher, "preflight_shell", return_value=(True, "/bin/sh", "")))
            stack.enter_context(patch.object(shell_switcher, "is_shell_locked", return_value=False))
            stack.enter_context(patch.object(shell_switcher, "stop_all_shell_instances", return_value=True))
            stack.enter_context(patch.object(shell_switcher, "spawn_shell", return_value=proc))
            stack.enter_context(patch.object(shell_switcher, "wait_shell_ready", return_value=False))
            ok, message = shell_switcher.restart_shell()
        self.assertFalse(ok)
        self.assertIn("exited prematurely with code 0", message)
        self.assertNotIn("readiness probe", message)

    def test_concurrent_restart_is_rejected_by_dedicated_lock(self):
        import fcntl
        from nyxuri.host import shell as shell_switcher

        lock_path = shell_switcher.shell_state_dir() / "shell-restart.lock"
        lock_path.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                 patch.object(shell_switcher, "probe_running_shells") as probe:
                ok, message = shell_switcher.restart_shell()
            self.assertFalse(ok)
            self.assertIn("already in progress", message)
            probe.assert_not_called()
        finally:
            os.close(fd)
