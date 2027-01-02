"""Contract tests for dual shell management and CLI (nyxuri shell)."""

import glob
import io
import json
import os
import re
import shutil
import signal
import sys
import time
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch, MagicMock

from nyxuri.state.store import active_shell, custom_shell_bin, set_shell
from nyxuri.host.shell import probe_running_shells
from nyxuri.cli import _cmd_shell
from tests.utils import SHELL_DIR, TempEnv
# Imports consolidated from the dissolved bugfix ledger.
import contextlib
import subprocess
from pathlib import Path





class TestShellManagement(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_default_shell_is_noctalia(self):
        self.assertEqual(active_shell(), "noctalia")
        self.assertEqual(custom_shell_bin(), "")

    def test_set_shell_valid(self):
        set_shell("nyxuri-shell", "/usr/bin/my-shell")
        self.assertEqual(active_shell(), "nyxuri-shell")
        self.assertEqual(custom_shell_bin(), "/usr/bin/my-shell")

        set_shell("noctalia")
        self.assertEqual(active_shell(), "noctalia")
        # custom_shell_bin remains recorded
        self.assertEqual(custom_shell_bin(), "/usr/bin/my-shell")

    def test_set_shell_invalid_raises_error(self):
        for invalid in ("invalid_shell", "custom", "nyxuri"):
            with self.assertRaises(ValueError):
                set_shell(invalid)

    def test_cmd_shell_get(self):
        set_shell("noctalia")
        f = io.StringIO()
        with redirect_stdout(f):
            ret = _cmd_shell(["get"])
        self.assertEqual(ret, 0)
        self.assertEqual(f.getvalue().strip(), "noctalia")

        set_shell("nyxuri-shell")
        f = io.StringIO()
        with redirect_stdout(f):
            ret = _cmd_shell(["get"])
        self.assertEqual(ret, 0)
        self.assertEqual(f.getvalue().strip(), "nyxuri-shell")

    def test_cmd_shell_set(self):
        f = io.StringIO()
        with redirect_stdout(f):
            ret = _cmd_shell(["set", "nyxuri-shell", "/bin/sh"])
        self.assertEqual(ret, 0)
        self.assertEqual(active_shell(), "nyxuri-shell")
        self.assertEqual(custom_shell_bin(), "/bin/sh")
        self.assertNotIn("EXPERIMENTAL", f.getvalue())

    def test_cmd_shell_switch(self):
        # 1. Switch with explicit target
        f = io.StringIO()
        with redirect_stdout(f):
            ret = _cmd_shell(["switch", "noctalia"])
        self.assertEqual(ret, 0)
        self.assertEqual(active_shell(), "noctalia")
        self.assertNotIn("EXPERIMENTAL", f.getvalue())

        # 2. Switch toggle: noctalia -> nyxuri-shell
        with patch("nyxuri.host.shell.hot_switch_shell", return_value=(True, "Switched successfully")) as mock_switch:
            f = io.StringIO()
            with redirect_stdout(f):
                ret = _cmd_shell(["switch"])
            self.assertEqual(ret, 0)
            mock_switch.assert_called_with("nyxuri-shell", None)
            self.assertNotIn("EXPERIMENTAL", f.getvalue())

        # 3. Switch toggle: nyxuri-shell -> noctalia
        set_shell("nyxuri-shell", "/bin/sh")
        with patch("nyxuri.host.shell.hot_switch_shell", return_value=(True, "Switched successfully")) as mock_switch:
            f = io.StringIO()
            with redirect_stdout(f):
                ret = _cmd_shell(["switch"])
            self.assertEqual(ret, 0)
            mock_switch.assert_called_with("noctalia", None)

    def test_cmd_shell_status(self):
        set_shell("nyxuri-shell", "/bin/sh")
        f = io.StringIO()
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("", None)), \
             redirect_stdout(f):
            ret = _cmd_shell(["status"])
        self.assertEqual(ret, 0)
        output = f.getvalue()
        self.assertNotIn("EXPERIMENTAL", output)
        self.assertIn("Active Shell: nyxuri-shell", output)
        self.assertIn("Nyxuri Shell Binary: /bin/sh", output)
        self.assertIn("Nyxuri Shell Status: Ready", output)

    def test_preflight_shell(self):
        from nyxuri.host.shell import preflight_shell
        ok, _, err = preflight_shell("invalid")
        self.assertFalse(ok)
        self.assertIn("Unknown target shell", err)

        ok, _, err = preflight_shell("nyxuri-shell", "/nonexistent/path/to/shell")
        self.assertFalse(ok)
        self.assertIn("does not exist", err)

        ok, resolved, err = preflight_shell("nyxuri-shell", "/bin/sh")
        self.assertTrue(ok)
        self.assertEqual(resolved, "/bin/sh")
        self.assertEqual(err, "")

        ok, _, err = preflight_shell("custom", "/bin/sh")
        self.assertFalse(ok)
        self.assertIn("Unknown target shell", err)

    def test_ensure_compositor_gateway_scripts(self):
        from nyxuri.system.env import get_env
        from nyxuri.host.shell import ensure_compositor_gateway_scripts
        env = get_env()

        ensure_compositor_gateway_scripts()

        # Central scripts must be deployed to ~/.config/nyxuri/scripts/
        central_dest = env.config_dir / "nyxuri" / "scripts"
        self.assertTrue((central_dest / "session-shell.sh").is_file())
        self.assertTrue((central_dest / "shell-action.sh").is_file())
        self.assertTrue(os.access(central_dest / "session-shell.sh", os.X_OK))
        self.assertTrue(os.access(central_dest / "shell-action.sh", os.X_OK))

    @patch("nyxuri.host.shell.stop_all_shell_instances")
    @patch("nyxuri.host.shell.wait_shell_ready")
    @patch("nyxuri.host.shell.spawn_shell")
    @patch("nyxuri.host.shell.stop_shell_process")
    @patch("nyxuri.host.shell.probe_running_shells")
    def test_hot_switch_success(self, mock_probe, mock_stop, mock_spawn, mock_wait, mock_sweep):
        import os
        from unittest.mock import MagicMock
        from nyxuri.host.shell import hot_switch_shell

        os.environ["WAYLAND_DISPLAY"] = "wayland-test"
        mock_probe.return_value = [("noctalia", 1234)]
        mock_proc = MagicMock()
        mock_proc.pid = 5678
        mock_spawn.return_value = mock_proc
        mock_wait.return_value = True

        ok, msg = hot_switch_shell("nyxuri-shell", "/bin/sh")
        self.assertTrue(ok)
        self.assertIn("Successfully switched to nyxuri-shell", msg)
        self.assertEqual(active_shell(), "nyxuri-shell")
        self.assertTrue(mock_stop.called)
        mock_spawn.assert_called_once_with("nyxuri-shell", "/bin/sh")
        mock_wait.assert_called_once()
        # R10-fix: the field sweep must cover BOTH kinds before spawning.
        swept = {call.args[0] for call in mock_sweep.call_args_list}
        self.assertIn("nyxuri-shell", swept)
        self.assertIn("noctalia", swept)

    @patch("nyxuri.host.shell.stop_all_shell_instances")
    @patch("nyxuri.host.shell.wait_shell_ready")
    @patch("nyxuri.host.shell.spawn_shell")
    @patch("nyxuri.host.shell.stop_shell_process")
    @patch("nyxuri.host.shell.probe_running_shells")
    def test_hot_switch_failure_and_rollback(self, mock_probe, mock_stop, mock_spawn, mock_wait, mock_sweep):
        import os
        from unittest.mock import MagicMock
        from nyxuri.host.shell import hot_switch_shell

        os.environ["WAYLAND_DISPLAY"] = "wayland-test"
        mock_probe.return_value = [("noctalia", 1234)]
        mock_new_proc = MagicMock()
        mock_new_proc.poll.return_value = None
        mock_restore_proc = MagicMock()
        mock_spawn.side_effect = [mock_new_proc, mock_restore_proc]
        # Target fails readiness, restore succeeds
        mock_wait.side_effect = [False, True]

        ok, msg = hot_switch_shell("nyxuri-shell", "/bin/sh")
        self.assertFalse(ok)
        self.assertIn("failed readiness probe", msg)
        self.assertIn("rolled back to noctalia", msg)
        # Ledger must NOT have been changed to target
        self.assertEqual(active_shell(), "noctalia")
        mock_new_proc.terminate.assert_called()

    @patch("nyxuri.host.shell.set_shell")
    @patch("nyxuri.host.shell.stop_all_shell_instances")
    @patch("nyxuri.host.shell.stop_shell_process")
    @patch("nyxuri.host.shell.probe_running_shells")
    def test_switch_cleans_lingering_side_when_target_already_running(
            self, mock_probe, mock_stop, mock_sweep, mock_set_shell):
        """R10-fix: target up + other shell lingering is residue, not success."""
        from nyxuri.host.shell import hot_switch_shell
        import os

        os.environ["WAYLAND_DISPLAY"] = "wayland-test"
        # First inventory: both alive. After the side sweep: target only.
        mock_probe.side_effect = [
            [("nyxuri-shell", 111), ("noctalia", 222)],
            [("nyxuri-shell", 111)],
        ]
        mock_stop.return_value = True

        ok, msg = hot_switch_shell("nyxuri-shell", "/bin/sh")
        self.assertTrue(ok)
        self.assertIn("cleaned lingering residue", msg)
        self.assertIn("noctalia(222)", msg)
        # The noctalia residue was the object of the stop, not the target.
        stopped = [call.args[:2] for call in mock_stop.call_args_list]
        self.assertIn(("noctalia", 222), stopped)
        mock_set_shell.assert_called_once()

    @patch("nyxuri.host.shell.stop_all_shell_instances")
    @patch("nyxuri.host.shell.wait_shell_ready")
    @patch("nyxuri.host.shell.spawn_shell")
    @patch("nyxuri.host.shell.stop_shell_process")
    @patch("nyxuri.host.shell.probe_running_shells")
    def test_switch_towards_noctalia_sweeps_noctalia_residue(
            self, mock_probe, mock_stop, mock_spawn, mock_wait, mock_sweep):
        """R10-fix: the old code swept nyxuri-shell when targeting noctalia —
        exactly how a surviving noctalia blocked every later attempt."""
        import os
        from unittest.mock import MagicMock
        from nyxuri.host.shell import hot_switch_shell

        os.environ["WAYLAND_DISPLAY"] = "wayland-test"
        mock_probe.return_value = [("nyxuri-shell", 34529)]
        mock_proc = MagicMock()
        mock_proc.pid = 64899
        mock_spawn.return_value = mock_proc
        mock_wait.return_value = True

        ok, msg = hot_switch_shell("noctalia", "")
        self.assertTrue(ok)
        swept = {call.args[0] for call in mock_sweep.call_args_list}
        self.assertIn("noctalia", swept)
        self.assertIn("nyxuri-shell", swept)

    def test_noctalia_readiness_requires_ipc_answer(self):
        """R10-fix: `noctalia msg` has no ping; the old alive-past-1s branch
        reported ready while the previous shell was still running."""
        import time
        from unittest.mock import MagicMock, patch
        from nyxuri.host.shell import wait_shell_ready

        proc = MagicMock()
        proc.poll.return_value = None

        real_sleep = time.sleep
        with patch("nyxuri.system.proc.subprocess.run", return_value=MagicMock(returncode=7)) as run_mock, \
             patch("nyxuri.host.shell.time.sleep", side_effect=lambda *_: None):
            start = time.time()
            self.assertFalse(wait_shell_ready("noctalia", proc, "/usr/bin/noctalia", timeout=0.4))
            self.assertLess(time.time() - start, 3.0)
        probed = run_mock.call_args_list[0].args[0]
        self.assertEqual(probed, ["noctalia", "msg", "theme-mode-get"])

        with patch("nyxuri.system.proc.subprocess.run", return_value=MagicMock(returncode=0)):
            self.assertTrue(wait_shell_ready("noctalia", proc, "/usr/bin/noctalia", timeout=2.0))
        real_sleep(0)

    def test_stop_shell_process_escalates_and_reports_survivor(self):
        """R10-fix: SIGKILL delivery is observed, not assumed; a survivor
        must surface as False so the switcher can re-sweep."""
        import signal
        from unittest.mock import patch
        from nyxuri.host.shell import stop_shell_process

        # PID checks always report alive: SIGTERM then SIGKILL both land, the
        # process survives them all -> False.
        def alive_kill(pid, sig):
            if sig == signal.SIGTERM:
                raise InterruptedError
        with patch("nyxuri.host.shell.os.kill", side_effect=alive_kill), \
             patch("nyxuri.host.shell.time.sleep", side_effect=lambda *_: None):
            self.assertFalse(stop_shell_process("noctalia", 222, "", timeout=0.2))

        # PID disappears after SIGTERM: bounded wait observes it -> True.
        kills = []
        def gone_after_term(pid, sig):
            kills.append(sig)
            if sig == signal.SIGTERM:
                raise InterruptedError
            raise ProcessLookupError
        with patch("nyxuri.host.shell.os.kill", side_effect=gone_after_term), \
             patch("nyxuri.host.shell.time.sleep", side_effect=lambda *_: None):
            self.assertTrue(stop_shell_process("noctalia", 222, "", timeout=0.2))
        self.assertEqual(kills[0], signal.SIGTERM)


class TestIssue140NoctaliaTemplatesDoNotCauseUnitDrift(unittest.TestCase):
    """Issue #140: Noctalia template rendering must not mutate kitty/niri/starship

    Enabling noctalia triggers render-gtk and templates-apply. The template
    products must not overwrite managed blueprint files or cause kitty, niri,
    or starship to report Drifted in doctor audit.
    """

    def test_units_remain_synced_after_noctalia_template_rendering(self):
        from nyxuri.deploy import engine
        with TempEnv() as ctx:
            for uid in ("kitty", "starship", "niri", "noctalia"):
                steps = engine.plugin_on(uid)
                self.assertTrue(steps[0].ok, f"failed to enable {uid}: {steps}")

            # Simulate template outputs landing from Noctalia:
            # 1. Kitty: themes/noctalia.conf rendered
            theme_file = ctx.home / ".config/kitty/themes/noctalia.conf"
            theme_file.parent.mkdir(parents=True, exist_ok=True)
            theme_file.write_text("color0 #000000\n", encoding="utf-8")

            # 2. Niri: noctalia.kdl rendered
            niri_tpl = ctx.home / ".config/niri/noctalia.kdl"
            niri_tpl.write_text("layout { focus-ring { active-color \"#ffffff\" } }\n", encoding="utf-8")

            # Reconcile all units
            report = engine.audit_plugins()
            self.assertEqual(report.get("kitty"), "Synced")
            self.assertEqual(report.get("starship"), "Synced")
            self.assertEqual(report.get("niri"), "Synced")
            self.assertEqual(report.get("noctalia"), "Synced")


class TestShellProcessDetection(unittest.TestCase):
    """A running shell must be detected even when argv lost its `-p` flag.

    Quickshell can surface as a bare `/usr/bin/quickshell` (crash-recovery
    child); the plugin-changed bridge used to return early in that state, so
    every settings toggle landed in state.json but never re-projected. The
    wrapper's two private env markers are the identity source.
    """

    def _spawn_named_shell(self, tmp: Path, name: str, env_extra: dict) -> subprocess.Popen:
        link = tmp / name
        link.symlink_to(shutil.which("sleep") or "/bin/sleep")
        env = os.environ.copy()
        env.update(env_extra)
        return subprocess.Popen([str(link), "10"], env=env)

    def _wait_for(self, pid: int, expected: bool) -> bool:
        deadline = time.time() + 3.0
        while time.time() < deadline:
            instances = probe_running_shells()
            found = any(instance_pid == pid for _, instance_pid in instances)
            if found == expected:
                return True
            time.sleep(0.05)
        return False

    def test_argvless_shell_is_identified_by_the_wrapper_env(self):
        import tempfile

        with tempfile.TemporaryDirectory() as raw:
            proc = self._spawn_named_shell(
                Path(raw), "qs",
                {
                    "NYXURI_ORIGINAL_CACHE_HOME": raw,
                    "NYXURI_SHELL_GENERATED_HOME": raw,
                },
            )
            try:
                self.assertTrue(self._wait_for(proc.pid, True),
                                "wrapper-marked qs process was not claimed as nyxuri-shell")
            finally:
                proc.terminate()
                proc.wait()

    def test_plain_quickshell_without_markers_is_not_claimed(self):
        import tempfile

        with tempfile.TemporaryDirectory() as raw:
            env = os.environ.copy()
            env.pop("NYXURI_ORIGINAL_CACHE_HOME", None)
            env.pop("NYXURI_SHELL_GENERATED_HOME", None)
            link = Path(raw) / "quickshell"
            link.symlink_to(shutil.which("sleep") or "/bin/sleep")
            proc = subprocess.Popen([str(link), "10"], env=env)
            try:
                time.sleep(0.2)
                self.assertTrue(self._wait_for(proc.pid, False),
                                 "an unrelated quickshell process was claimed as nyxuri-shell")
            finally:
                proc.terminate()
                proc.wait()

    def test_foreign_profile_qs_is_not_claimed_even_with_inherited_env(self):
        import tempfile

        with tempfile.TemporaryDirectory() as raw:
            foreign = Path(raw) / "other-shell"
            foreign.mkdir()
            link = Path(raw) / "qs"
            link.symlink_to(shutil.which("sh") or "/bin/sh")
            env = os.environ.copy()
            env["NYXURI_ORIGINAL_CACHE_HOME"] = raw
            env["NYXURI_SHELL_GENERATED_HOME"] = raw
            proc = subprocess.Popen(
                [str(link), "-c", "sleep 10", "qs", "-p", str(foreign)],
                env=env,
            )
            try:
                time.sleep(0.2)
                self.assertTrue(self._wait_for(proc.pid, False),
                                "an explicit non-nyxuri -p profile was claimed as nyxuri-shell")
            finally:
                proc.terminate()
                proc.wait()


class TestT4ShellDiagnosticsAndFailureFeedback(unittest.TestCase):
    """T4: runtime transparency in shell status, log tail on startup failure."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_probe_nyxuri_shell_runtime_ipc_shape_and_json(self):
        from nyxuri.host.shell import probe_nyxuri_shell_runtime

        repo_shell = SHELL_DIR
        payload = {"stage": "IPC_READY", "units": {"loaded": 9, "declared": 11}, "tripped_units": []}
        with patch("nyxuri.host.shell.shell_ipc_dir", return_value=repo_shell), \
             patch("nyxuri.host.shell._ipc_call_direct", return_value="INFO noise\n" + json.dumps(payload)) as ipc_mock:
            result = probe_nyxuri_shell_runtime(pid=4242)
        ipc_mock.assert_called_once_with(repo_shell, ["shell", "status"], timeout=1.5)
        self.assertEqual(result, payload)

        with patch("nyxuri.host.shell.shell_ipc_dir", return_value=repo_shell), \
             patch("nyxuri.host.shell._ipc_call_direct", return_value=None):
            self.assertIsNone(probe_nyxuri_shell_runtime(pid=4242))

    def test_cmd_shell_status_reports_runtime_stage_and_tripped_units(self):
        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {
            "stage": "IPC_READY",
            "units": {"loaded": 10, "declared": 11},
            "tripped_units": [{"unit": "shell.dock", "reason": "compiled-empty"}],
        }
        f = io.StringIO()
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 9876)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime), \
             redirect_stdout(f):
            ret = _cmd_shell(["status"])
        self.assertEqual(ret, 0)
        out = f.getvalue()
        self.assertIn("Startup Stage: IPC_READY", out)
        self.assertIn("Loaded Units: 10/11", out)
        self.assertIn("Tripped Units: shell.dock (compiled-empty)", out)

    def test_cmd_shell_status_surfaces_last_session_log_when_stopped(self):
        from nyxuri.host.shell import shell_log_path

        set_shell("nyxuri-shell", "/bin/sh")
        log_file = shell_log_path("nyxuri-shell")
        log_file.parent.mkdir(parents=True, exist_ok=True)
        log_file.write_text("line one\nFATAL: Wayland display missing\n", encoding="utf-8")

        f = io.StringIO()
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("none", None)), \
             redirect_stdout(f):
            ret = _cmd_shell(["status"])
        self.assertEqual(ret, 0)
        out = f.getvalue()
        self.assertIn("Last Session Log", out)
        self.assertIn("FATAL: Wayland display missing", out)

    def test_cmd_shell_status_switches_run_line_for_tui_capture(self):
        from nyxuri.cli import _cmd_shell
        from nyxuri.system import i18n

        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        set_shell("nyxuri-shell", "/bin/sh")
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 4321)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=None), \
             patch("nyxuri.host.shell.shell_ipc_dir", return_value=None):
            pipe_out = io.StringIO()
            with patch("nyxuri.system.ask.owns_tty", return_value=False), \
                 redirect_stdout(pipe_out):
                self.assertEqual(_cmd_shell(["status"]), 0)
            tty_out = io.StringIO()
            with patch("nyxuri.system.ask.owns_tty", return_value=True), \
                 redirect_stdout(tty_out):
                self.assertEqual(_cmd_shell(["status"]), 0)
        self.assertIn("Running Instance: nyxuri-shell (PID 4321)", pipe_out.getvalue())
        self.assertIn("Running Instance: nyxuri-shell (PID: 4321)", tty_out.getvalue())

    @patch("nyxuri.host.shell.stop_all_shell_instances")
    @patch("nyxuri.host.shell.wait_shell_ready", return_value=False)
    @patch("nyxuri.host.shell.spawn_shell")
    @patch("nyxuri.host.shell.stop_shell_process")
    @patch("nyxuri.host.shell.probe_running_shells", return_value=[("noctalia", 1234)])
    def test_hot_switch_failure_surfaces_session_log_tail(
            self, _probe, _stop, mock_spawn, _wait, _sweep):
        from nyxuri.host.shell import hot_switch_shell, shell_log_path

        log_file = shell_log_path("nyxuri-shell")
        log_file.parent.mkdir(parents=True, exist_ok=True)
        log_file.write_text("starting...\nerror: module qs.ui missing\n", encoding="utf-8")
        proc = MagicMock()
        proc.poll.return_value = 1
        mock_spawn.return_value = proc

        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}):
            ok, message = hot_switch_shell("nyxuri-shell", "/bin/sh")
        self.assertFalse(ok)
        self.assertIn("error: module qs.ui missing", message)
        self.assertIn(str(log_file), message)

    def test_cli_shell_deps_install_and_abort(self):
        from nyxuri.cli import _cmd_shell

        with patch("nyxuri.system.ask.owns_tty", return_value=True), \
             patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=["qs-rs-bin", "ttf-material-symbols-variable"]), \
             patch("nyxuri.cli.prompt_confirm", return_value=False) as mock_confirm, \
             patch("nyxuri.system.pkg.install") as mock_install:
            rc = _cmd_shell(["deps"])
            self.assertEqual(rc, 1)
            mock_confirm.assert_called_once()
            mock_install.assert_not_called()

        with patch("nyxuri.system.ask.owns_tty", return_value=True), \
             patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=["qs-rs-bin", "ttf-material-symbols-variable"]), \
             patch("nyxuri.system.pkg.preferred_manager", return_value="pacman"), \
             patch("nyxuri.system.pkg.aur_helper_usable", return_value="paru"), \
             patch("nyxuri.system.pkg.install", return_value=True) as mock_install:
            rc = _cmd_shell(["deps", "-y"])
            self.assertEqual(rc, 0)
            self.assertEqual(mock_install.call_count, 2)
            mock_install.assert_any_call(
                ["ttf-material-symbols-variable"], source="repo", manager="pacman", automatic=True
            )
            mock_install.assert_any_call(
                ["qs-rs-bin"], source="aur", manager="paru", automatic=True
            )

    def test_cli_shell_switch_installs_missing_deps(self):
        from nyxuri.cli import _cmd_shell

        with patch("nyxuri.system.ask.owns_tty", return_value=True), \
             patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=["matugen"]), \
             patch("nyxuri.system.pkg.preferred_manager", return_value="pacman"), \
             patch("nyxuri.system.pkg.install", return_value=True) as mock_install, \
             patch("nyxuri.host.shell.hot_switch_shell", return_value=(True, "ok")) as mock_switch:
            rc = _cmd_shell(["switch", "nyxuri-shell", "-y"])
            self.assertEqual(rc, 0)
            mock_install.assert_called_once_with(
                ["matugen"], source="repo", manager="pacman", automatic=True
            )
            mock_switch.assert_called_once_with("nyxuri-shell", None)

    def test_missing_nyxuri_shell_packages_keeps_matugen_optional_and_honors_qs_bin(self):
        from nyxuri.host import shell as shell_switcher
        from nyxuri.host import shell_paths

        fake_qs = self._ctx.home / "qs-rs"
        fake_qs.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        fake_qs.chmod(0o755)
        fake_upstream_qs = fake_qs.parent / "qs"
        fake_upstream_qs.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        fake_upstream_qs.chmod(0o755)
        missing_opt = fake_qs.parent / "no-such-opt" / "qs"

        class _UpstreamOnlyProbe:
            def installed(self, name):
                # Active migration prompt: upstream quickshell alone still flags qs-rs-bin.
                return name == "quickshell"

        with patch("nyxuri.system.pkg.DependencyProbe", return_value=_UpstreamOnlyProbe()), \
             patch.object(shell_paths, "QS_RS_DEFAULT_BIN", missing_opt), \
             patch("nyxuri.host.shell_paths.shutil.which", side_effect=lambda n: str(fake_upstream_qs) if n == "qs" else None), \
             patch.dict(os.environ, {"QS_BIN": ""}):
            self.assertEqual(
                shell_switcher.missing_nyxuri_shell_packages(),
                ["qs-rs-bin", "ttf-material-symbols-variable"],
            )
            self.assertEqual(
                shell_switcher.missing_nyxuri_shell_packages(include_optional=True),
                ["qs-rs-bin", "ttf-material-symbols-variable", "matugen"],
            )

        with patch("nyxuri.system.pkg.DependencyProbe", return_value=_UpstreamOnlyProbe()), \
             patch.object(shell_paths, "QS_RS_DEFAULT_BIN", missing_opt), \
             patch("nyxuri.host.shell_paths.shutil.which", side_effect=lambda n: str(fake_upstream_qs) if n == "qs" else None), \
             patch.dict(os.environ, {"QS_BIN": str(fake_upstream_qs)}):
            self.assertEqual(
                shell_switcher.missing_nyxuri_shell_packages(),
                ["ttf-material-symbols-variable"],
            )

        class _QsRsProvidesProbe:
            def installed(self, name):
                return name == "qs-rs"

        with patch("nyxuri.system.pkg.DependencyProbe", return_value=_QsRsProvidesProbe()), \
             patch.object(shell_paths, "QS_RS_DEFAULT_BIN", missing_opt), \
             patch("nyxuri.host.shell_paths.shutil.which", return_value=None), \
             patch.dict(os.environ, {"QS_BIN": ""}):
            self.assertEqual(
                shell_switcher.missing_nyxuri_shell_packages(),
                ["ttf-material-symbols-variable"],
            )

        class _NoneInstalledProbe:
            def installed(self, _name):
                return False

        with patch("nyxuri.system.pkg.DependencyProbe", return_value=_NoneInstalledProbe()), \
             patch.object(shell_paths, "QS_RS_DEFAULT_BIN", missing_opt), \
             patch("nyxuri.host.shell_paths.shutil.which", return_value=None), \
             patch.dict(os.environ, {"QS_BIN": str(fake_qs)}):
            self.assertEqual(
                shell_switcher.missing_nyxuri_shell_packages(),
                ["ttf-material-symbols-variable"],
            )

    def test_install_shell_packages_falls_back_to_aur_helper(self):
        from nyxuri.ops import install_shell_packages

        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.pkg.aur_helper_usable", return_value="shelly"), \
             patch("nyxuri.system.pkg.install", side_effect=[False, True]) as mock_install:
            self.assertTrue(install_shell_packages(["ttf-material-symbols-variable"], automatic=True))
        self.assertEqual(mock_install.call_args_list[0].kwargs["source"], "repo")
        self.assertEqual(mock_install.call_args_list[1].kwargs["source"], "aur")

    def test_install_shell_packages_splits_repo_and_aur_and_bootstraps_helper(self):
        from nyxuri.ops import install_shell_packages

        # CachyOS / shelly scenario: repo package uses source='repo', qs-rs-bin uses source='aur'.
        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.pkg.aur_helper_usable", return_value="shelly"), \
             patch("nyxuri.system.pkg.install", return_value=True) as mock_install:
            self.assertTrue(install_shell_packages(["qs-rs-bin", "ttf-material-symbols-variable"], automatic=True))
        mock_install.assert_any_call(["ttf-material-symbols-variable"], source="repo", manager="shelly", automatic=True)
        mock_install.assert_any_call(["qs-rs-bin"], source="aur", manager="shelly", automatic=True)

        # Plain pacman with no AUR helper yet: bootstraps helper for qs-rs-bin.
        with patch("nyxuri.system.pkg.preferred_manager", return_value="pacman"), \
             patch("nyxuri.system.pkg.aur_helper_usable", return_value=None), \
             patch("nyxuri.system.pkg.ensure_aur_helper", return_value="paru") as mock_boot, \
             patch("nyxuri.system.pkg.install", return_value=True) as mock_install:
            self.assertTrue(install_shell_packages(["qs-rs-bin"], automatic=True))
        mock_boot.assert_called_once_with(auto_confirm=True)
        mock_install.assert_called_once_with(["qs-rs-bin"], source="aur", manager="paru", automatic=True)

        # Fails cleanly when no AUR helper can be bootstrapped.
        with patch("nyxuri.system.pkg.aur_helper_usable", return_value=None), \
             patch("nyxuri.system.pkg.ensure_aur_helper", return_value=None), \
             patch("nyxuri.system.pkg.install") as mock_install:
            self.assertFalse(install_shell_packages(["qs-rs-bin"], automatic=True))
        mock_install.assert_not_called()


class TestOpsShellService(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_audit_report_returns_unknown_plugin_error(self):
        from nyxuri import ops

        report, error = ops.audit_report("no-such-plugin")
        self.assertEqual(report, {})
        self.assertEqual(error, "no-such-plugin")

    def test_shell_snapshot_collects_state_and_runtime(self):
        from nyxuri import ops

        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {"stage": "IPC_READY", "units": {"loaded": 1, "declared": 1}}
        with patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 1234)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime):
            snap = ops.shell_snapshot()
        self.assertEqual(snap["active"], "nyxuri-shell")
        self.assertEqual(snap["custom_bin"], "/bin/sh")
        self.assertEqual(snap["running_name"], "nyxuri-shell")
        self.assertEqual(snap["running_pid"], 1234)
        self.assertEqual(snap["runtime"], runtime)
        self.assertTrue(snap["bin_ready"])
        self.assertIsNone(snap["log_path"])

    def test_shell_switch_and_restart_forward_to_host(self):
        from nyxuri import ops

        with patch("nyxuri.host.shell.hot_switch_shell", return_value=(True, "ok")) as switch:
            self.assertEqual(ops.shell_switch("noctalia", None), (True, "ok"))
        switch.assert_called_once_with("noctalia", None)
        with patch("nyxuri.host.shell.restart_shell", return_value=(False, "locked")) as restart:
            self.assertEqual(ops.shell_restart(), (False, "locked"))
        restart.assert_called_once_with()
