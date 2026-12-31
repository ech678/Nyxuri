import contextlib
import fcntl
import io
import json
import os
import stat
import subprocess
import time
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from nyxuri.host import shell as shell_bridge
from nyxuri.host import theme as theme_host
from nyxuri.state.store import set_shell
from tests.utils import REPO_ROOT, TempEnv


class TestSessionShellStartupRecord(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.home = self._ctx.home
        self.bin_dir = self.home / "bin"
        self.bin_dir.mkdir()
        self.calls = self.home / "calls"
        self._write_command("systemctl", 'printf "systemctl:%s\\n" "$*" >> "$CALLS"')
        self._write_command("notify-send", 'printf "notify:%s\\n" "$*" >> "$CALLS"')
        self._write_command("sleep", "exit 0")
        self._write_command("noctalia", 'printf "noctalia\\n" >> "$CALLS"')
        self._state_dir = self.home / ".local" / "state" / "nyxuri"
        self._state_dir.mkdir(parents=True, exist_ok=True)

    def tearDown(self):
        self._ctx.__exit__()

    def _write_command(self, name, body):
        path = self.bin_dir / name
        path.write_text(f"#!/bin/sh\n{body}\n", encoding="utf-8")
        path.chmod(0o755)
        return path

    def _run_session_shell(self, extra_env=None):
        env = {
            "PATH": f"{self.bin_dir}:/usr/bin:/bin",
            "HOME": str(self.home),
            "XDG_STATE_HOME": str(self.home / ".local" / "state"),
            "CALLS": str(self.calls),
            "LANG": "C.UTF-8",
        }
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            ["/bin/bash", str(REPO_ROOT / "nyxuri" / "scripts" / "session-shell.sh")],
            capture_output=True, text=True, timeout=10, env=env,
        )

    def _record(self):
        return json.loads((self._state_dir / "shell-startup.json").read_text(encoding="utf-8"))

    def _wait_notify(self):
        deadline = time.monotonic() + 2.0
        while time.monotonic() < deadline:
            if self.calls.is_file() and "notify:" in self.calls.read_text(encoding="utf-8"):
                return
            time.sleep(0.02)

    def test_early_exit_records_failure_attempt_and_falls_back(self):
        fake_shell = self.bin_dir / "fake-shell"
        snapshot = self.home / "attempt.json"
        fake_shell.write_text(
            f"#!/bin/sh\ncp \"$XDG_STATE_HOME/nyxuri/shell-startup.json\" \"{snapshot}\"\necho shell-output\nexit 7\n",
            encoding="utf-8",
        )
        fake_shell.chmod(0o755)
        (self._state_dir / "state.json").write_text(
            json.dumps({"active_shell": "nyxuri-shell", "custom_shell_bin": str(fake_shell)}),
            encoding="utf-8",
        )
        proc = self._run_session_shell()
        self._wait_notify()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        attempt = json.loads(snapshot.read_text(encoding="utf-8"))
        self.assertEqual(attempt["result"], "attempt")
        self.assertEqual(attempt["stage"], "LAUNCH")
        record = self._record()
        self.assertEqual(record["schemaVersion"], 1)
        self.assertEqual(record["source"], "session-shell")
        self.assertEqual(record["intended"], "nyxuri-shell")
        self.assertEqual(record["actual"], "noctalia")
        self.assertEqual(record["result"], "failed")
        self.assertEqual(record["exit_code"], 7)
        self.assertEqual(record["stage"], "EARLY_EXIT")
        self.assertIn("rc=7", record["reason"])
        self.assertEqual(record["log_path"], str(self._state_dir / "nyxuri-shell-session.log"))
        self.assertTrue(record["timestamp"].endswith("Z"))
        self.assertNotIn("HOME=", json.dumps(record))
        self.assertEqual(stat.S_IMODE((self._state_dir / "shell-startup.json").stat().st_mode), 0o600)
        log_text = (self._state_dir / "nyxuri-shell-session.log").read_text(encoding="utf-8")
        self.assertIn("shell-output", log_text)
        self.assertIn("rc=7", log_text)
        self.assertIn(str(self._state_dir / "nyxuri-shell-session.log"), proc.stderr)
        calls = self.calls.read_text(encoding="utf-8")
        self.assertIn("noctalia", calls)
        self.assertIn(str(self._state_dir / "nyxuri-shell-session.log"), calls)

    def test_missing_binary_records_preflight_failure(self):
        (self._state_dir / "state.json").write_text(
            json.dumps({"active_shell": "nyxuri-shell", "custom_shell_bin": str(self.home / "missing-shell")}),
            encoding="utf-8",
        )
        proc = self._run_session_shell()
        self._wait_notify()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        record = self._record()
        self.assertEqual(record["result"], "failed")
        self.assertEqual(record["stage"], "PREFLIGHT")
        self.assertEqual(record["intended"], "nyxuri-shell")
        self.assertEqual(record["actual"], "noctalia")
        self.assertIsNone(record["exit_code"])
        self.assertIn("not executable", record["reason"])
        self.assertIn("noctalia", self.calls.read_text(encoding="utf-8"))
        self.assertIn("record:", proc.stderr)

    def test_normal_exit_records_exited_not_failed(self):
        fake_shell = self.bin_dir / "fake-shell"
        fake_shell.write_text('#!/bin/sh\nprintf "nyxuri-shell\\n" >> "$CALLS"\nexit 0\n', encoding="utf-8")
        fake_shell.chmod(0o755)
        (self._state_dir / "state.json").write_text(
            json.dumps({"active_shell": "nyxuri-shell", "custom_shell_bin": str(fake_shell)}),
            encoding="utf-8",
        )
        proc = self._run_session_shell()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        record = self._record()
        self.assertEqual(record["result"], "exited")
        self.assertEqual(record["stage"], "EXITED")
        self.assertEqual(record["actual"], "nyxuri-shell")
        self.assertEqual(record["exit_code"], 0)
        calls = self.calls.read_text(encoding="utf-8").splitlines()
        self.assertNotIn("noctalia", calls)
        self.assertIn("nyxuri-shell", calls)

    def test_noctalia_login_records_ready_state(self):
        (self._state_dir / "state.json").write_text(json.dumps({"active_shell": "noctalia"}), encoding="utf-8")
        proc = self._run_session_shell()
        self.assertEqual(proc.returncode, 0, proc.stderr)
        record = self._record()
        self.assertEqual(record["result"], "ready")
        self.assertEqual(record["intended"], "noctalia")
        self.assertEqual(record["actual"], "noctalia")
        self.assertEqual(record["stage"], "EXEC")
        self.assertIn("noctalia", self.calls.read_text(encoding="utf-8"))
        self.assertNotIn("notify:", self.calls.read_text(encoding="utf-8"))


class TestShellStatusContract(unittest.TestCase):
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
        from nyxuri.cli import _cmd_shell
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = _cmd_shell(list(argv))
        return code, out.getvalue(), err.getvalue()

    def _patch_shell(self, running=("none", None), runtime=None, diagnostics=None, ipc_dir=None):
        stack = contextlib.ExitStack()
        stack.enter_context(patch("nyxuri.host.shell.probe_running_shell", return_value=running))
        stack.enter_context(patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime))
        stack.enter_context(patch("nyxuri.host.shell.probe_nyxuri_shell_diagnostics", return_value=diagnostics))
        stack.enter_context(patch("nyxuri.host.shell.shell_ipc_dir", return_value=ipc_dir))
        return stack

    def test_normal_status_json_and_text(self):
        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {"stage": "IPC_READY", "units": {"loaded": 3, "declared": 3}, "tripped_units": []}
        diagnostics = {"services": [{"id": "shell.power", "state": "ready", "restarts": 0, "maxRestarts": 2}], "errors": [], "hosts": [{"role": "settingsHost", "owner": "shell.settings", "available": True, "registeredOwner": "shell.settings"}]}
        with self._patch_shell(running=("nyxuri-shell", 4321), runtime=runtime, diagnostics=diagnostics):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["schemaVersion"], 1)
        self.assertEqual(payload["status"], "ok")
        self.assertEqual(payload["exit_code"], 0)
        self.assertEqual(payload["active"], "nyxuri-shell")
        self.assertEqual(payload["effective_bin"], "/bin/sh")
        self.assertTrue(payload["bin_ready"])
        self.assertEqual(payload["running_name"], "nyxuri-shell")
        self.assertEqual(payload["running_pid"], 4321)
        self.assertEqual(payload["stage"], "IPC_READY")
        self.assertIsNone(payload["failure"])
        self.assertEqual(payload["units"], {"loaded": 3, "declared": 3})
        self.assertEqual(payload["tripped"], [])
        self.assertEqual(payload["services"], diagnostics["services"])
        self.assertEqual(payload["hosts"], diagnostics["hosts"])
        self.assertEqual(payload["failed_plugins"], [])
        self.assertTrue(payload["diagnostics"]["available"])
        self.assertTrue(payload["ipc"]["ready"])
        self.assertIsNone(payload["log_path"])
        self.assertEqual(payload["log_tail"], [])
        self.assertIsNone(payload["startup"])
        self.assertEqual(payload["issues"], [])
        with self._patch_shell(running=("nyxuri-shell", 4321), runtime=runtime, diagnostics=diagnostics):
            code, out, _ = self._run("status")
        self.assertEqual(code, 0)
        self.assertIn("Active Shell: nyxuri-shell", out)
        self.assertIn("Startup Stage: IPC_READY", out)
        self.assertIn("Running Instance: nyxuri-shell (PID: 4321)", out)

    def test_active_running_mismatch_fails_both_modes(self):
        set_shell("nyxuri-shell", "/bin/sh")
        for running in (("noctalia", 777), ("none", None)):
            with self.subTest(running=running):
                with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                     self._patch_shell(running=running):
                    code, out, _ = self._run("status", "--json")
                self.assertEqual(code, 1, out)
                payload = json.loads(out)
                self.assertEqual(payload["status"], "error")
                self.assertEqual(payload["exit_code"], 1)
                codes = [issue["code"] for issue in payload["issues"]]
                self.assertIn("active_running_mismatch", codes)
                self.assertEqual(payload["running_name"], running[0])
                with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
                     self._patch_shell(running=running):
                    code, out, _ = self._run("status")
                self.assertEqual(code, 1)
                self.assertIn("[✗] Active shell is nyxuri-shell but running instance is " + running[0], out)
                self.assertIn("Next: nyxuri shell switch nyxuri-shell", out)

    def test_headless_stopped_shell_keeps_text_compat(self):
        set_shell("nyxuri-shell", "/bin/sh")
        log_file = shell_bridge.shell_log_path("nyxuri-shell")
        log_file.parent.mkdir(parents=True, exist_ok=True)
        log_file.write_text("line one\nFATAL: Wayland display missing\n", encoding="utf-8")
        with self._patch_shell(running=("none", None)):
            code, out, _ = self._run("status")
        self.assertEqual(code, 0)
        self.assertIn("Last Session Log", out)
        self.assertIn("FATAL: Wayland display missing", out)

    def test_startup_record_failure_surfaces_reason_log_and_next_steps(self):
        set_shell("nyxuri-shell", "/bin/sh")
        log_file = shell_bridge.shell_log_path("nyxuri-shell")
        shell_bridge.write_startup_record(
            intended="nyxuri-shell", actual="noctalia", result="failed", stage="EARLY_EXIT",
            reason="Nyxuri Shell exited during startup (rc=7, elapsed=0s); fell back to Noctalia",
            exit_code=7, elapsed_ms=120, log_path=str(log_file), source="session-shell",
        )
        with self._patch_shell(running=("none", None)):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 1, out)
        payload = json.loads(out)
        self.assertEqual(payload["status"], "error")
        self.assertEqual(payload["startup"]["result"], "failed")
        self.assertEqual(payload["startup"]["exit_code"], 7)
        self.assertEqual(payload["startup"]["stage"], "EARLY_EXIT")
        self.assertEqual(payload["log_path"], str(log_file))
        codes = [issue["code"] for issue in payload["issues"]]
        self.assertIn("startup_fallback", codes)
        with self._patch_shell(running=("none", None)):
            code, out, _ = self._run("status")
        self.assertEqual(code, 1)
        self.assertIn("[✗] Last Startup: failed", out)
        self.assertIn("intended=nyxuri-shell actual=noctalia", out)
        self.assertIn("Last Startup Reason:", out)
        self.assertIn("Last Startup Log: " + str(log_file), out)
        self.assertIn("Next: nyxuri shell status", out)

    def test_ipc_dead_fails_and_unresolved_endpoint_stays_warning(self):
        set_shell("nyxuri-shell", "/bin/sh")
        shell_dir = self._ctx.home / "shelltree"
        shell_dir.mkdir()
        (shell_dir / "shell.qml").write_text("// fixture\n", encoding="utf-8")
        with self._patch_shell(running=("nyxuri-shell", 1234), runtime=None, ipc_dir=shell_dir):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 1, out)
        payload = json.loads(out)
        self.assertTrue(payload["ipc"]["resolved"])
        self.assertFalse(payload["ipc"]["ready"])
        codes = [issue["code"] for issue in payload["issues"]]
        self.assertIn("ipc_unresponsive", codes)
        with self._patch_shell(running=("nyxuri-shell", 1234), runtime=None, ipc_dir=shell_dir):
            code, out, _ = self._run("status")
        self.assertEqual(code, 1)
        self.assertIn("[✗] Nyxuri Shell process is running but its IPC status did not respond", out)
        self.assertIn("Next: nyxuri shell restart", out)
        with self._patch_shell(running=("nyxuri-shell", 1234), runtime=None, ipc_dir=None):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        codes = [issue["code"] for issue in payload["issues"]]
        self.assertIn("ipc_unresolved", codes)
        self.assertEqual(payload["status"], "degraded")

    def test_runtime_failed_stage_is_not_ignored(self):
        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {"stage": "FAILED", "failure_reason": "fatal qml error", "tripped_units": []}
        diagnostics = {"services": [], "errors": [{"source": "startup", "message": "fatal qml error"}]}
        with self._patch_shell(running=("nyxuri-shell", 1234), runtime=runtime, diagnostics=diagnostics):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 1, out)
        payload = json.loads(out)
        self.assertEqual(payload["stage"], "FAILED")
        self.assertEqual(payload["failure"], "fatal qml error")
        codes = [issue["code"] for issue in payload["issues"]]
        self.assertIn("runtime_failed", codes)
        self.assertEqual(codes.count("runtime_failed"), 1)

    def test_diagnostics_services_and_failed_plugins_summarized(self):
        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {"stage": "IPC_READY", "units": {"loaded": 5, "declared": 5}, "tripped_units": []}
        diagnostics = {
            "services": [
                {"id": "shell.power", "state": "tripped", "restarts": 2, "maxRestarts": 2, "lastVerdict": "trip"},
                {"id": "shell.dock", "state": "restarting", "restarts": 1, "maxRestarts": 3, "lastVerdict": "restart"},
            ],
            "errors": [
                {"source": "plugin:bad-plugin", "message": "manifest rejected"},
                {"source": "theme-generation", "message": "matugen failed"},
            ],
        }
        with self._patch_shell(running=("nyxuri-shell", 3210), runtime=runtime, diagnostics=diagnostics):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["status"], "degraded")
        self.assertEqual(len(payload["services"]), 2)
        self.assertEqual(payload["failed_plugins"], [{"id": "bad-plugin", "error": "manifest rejected"}])
        self.assertEqual(
            payload["diagnostics"]["errors"],
            [
                {"source": "plugin:bad-plugin", "message": "manifest rejected"},
                {"source": "theme-generation", "message": "matugen failed"},
            ],
        )
        codes = [issue["code"] for issue in payload["issues"]]
        self.assertIn("service_tripped", codes)
        self.assertIn("service_restarting", codes)
        self.assertIn("failed_plugins", codes)
        self.assertIn("theme_error", codes)
        with self._patch_shell(running=("nyxuri-shell", 3210), runtime=runtime, diagnostics=diagnostics):
            code, out, _ = self._run("status")
        self.assertEqual(code, 0)
        self.assertIn("[!] Service shell.power is tripped (restarts 2/2)", out)
        self.assertIn("[!] Service shell.dock is restarting (restarts 1/3)", out)
        self.assertIn("[!] Rejected plugins: bad-plugin: manifest rejected", out)
        self.assertIn("[!] Theme: matugen failed", out)

    def test_json_flag_rejected_for_non_status_shell_subcommands(self):
        with self.assertRaises(SystemExit) as caught:
            self._run("restart", "--json")
        self.assertEqual(caught.exception.code, 2)


class TestSwitchStartupRecords(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_hot_switch_spawn_failure_records_startup_failure(self):
        from nyxuri.host import shell as shell_mod
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
             patch.object(shell_mod, "preflight_shell", return_value=(True, "/bin/sh", "")), \
             patch.object(shell_mod, "ensure_compositor_gateway_scripts"), \
             patch.object(shell_mod, "probe_running_shells", return_value=[("noctalia", 1234)]), \
             patch.object(shell_mod, "is_shell_locked", return_value=False), \
             patch.object(shell_mod, "capture_active_theme_state", return_value=("dark", "")), \
             patch.object(shell_mod, "stop_shell_process", return_value=True), \
             patch.object(shell_mod, "stop_all_shell_instances", return_value=True), \
             patch.object(shell_mod, "spawn_shell", side_effect=OSError("boom")):
            ok, _message = shell_mod.hot_switch_shell("nyxuri-shell", "/bin/sh")
        self.assertFalse(ok)
        record = shell_mod.read_startup_record()
        self.assertEqual(record["result"], "failed")
        self.assertEqual(record["stage"], "SPAWN")
        self.assertEqual(record["intended"], "nyxuri-shell")
        self.assertEqual(record["actual"], "noctalia")
        self.assertEqual(record["source"], "hot-switch")
        self.assertIn("boom", record["reason"])

    def test_restart_readiness_failure_records_and_success_marks_ready(self):
        from nyxuri.host import shell as shell_mod
        proc = MagicMock(pid=4321)
        proc.poll.return_value = None
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
             patch.object(shell_mod, "probe_running_shells", return_value=[("nyxuri-shell", 111)]), \
             patch.object(shell_mod, "preflight_shell", return_value=(True, "/bin/sh", "")), \
             patch.object(shell_mod, "is_shell_locked", return_value=False), \
             patch.object(shell_mod, "stop_all_shell_instances", return_value=True), \
             patch.object(shell_mod, "spawn_shell", return_value=proc), \
             patch.object(shell_mod, "wait_shell_ready", return_value=False):
            ok, _message = shell_mod.restart_shell()
        self.assertFalse(ok)
        record = shell_mod.read_startup_record()
        self.assertEqual(record["result"], "failed")
        self.assertEqual(record["stage"], "READY_TIMEOUT")
        self.assertEqual(record["intended"], "nyxuri-shell")
        self.assertEqual(record["actual"], "none")
        self.assertEqual(record["source"], "restart")
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
             patch.object(shell_mod, "probe_running_shells", return_value=[("nyxuri-shell", 111)]), \
             patch.object(shell_mod, "preflight_shell", return_value=(True, "/bin/sh", "")), \
             patch.object(shell_mod, "is_shell_locked", return_value=False), \
             patch.object(shell_mod, "stop_all_shell_instances", return_value=True), \
             patch.object(shell_mod, "spawn_shell", return_value=proc), \
             patch.object(shell_mod, "wait_shell_ready", return_value=True):
            ok, message = shell_mod.restart_shell()
        self.assertTrue(ok, message)
        record = shell_mod.read_startup_record()
        self.assertEqual(record["result"], "ready")
        self.assertEqual(record["stage"], "READY")
        self.assertEqual(record["exit_code"], 0)
        self.assertEqual(record["actual"], "nyxuri-shell")
        self.assertEqual(record["source"], "restart")


class TestDoctorContract(unittest.TestCase):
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

    def _run_doctor(self, *argv):
        from nyxuri.cli import _cmd_doctor
        out, err = io.StringIO(), io.StringIO()
        with patch("nyxuri.ops.audit_report", return_value=({}, None)), \
             contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = _cmd_doctor(list(argv))
        return code, out.getvalue(), err.getvalue()

    def _sections(self, checks):
        from nyxuri.host import doctor
        return patch.object(doctor, "DOCTOR_SECTIONS", [("doctor_sec_desktop", checks)])

    def _std_checks(self):
        from nyxuri.system.i18n import msg

        def check_ok(env):
            print(msg("doctor_ok", "Compositor: Niri is running"))

        def check_warn(env):
            print(msg("doctor_warn", "Eye Care: wlsunset is missing"))

        def check_err(env):
            print(msg("doctor_err", "Wallpapers: missing"))

        return check_ok, check_warn, check_err

    def test_json_contract_summary_and_checks(self):
        check_ok, check_warn, _check_err = self._std_checks()
        with self._sections([check_ok, check_warn]):
            code, out, _ = self._run_doctor("--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["schemaVersion"], 1)
        self.assertEqual(payload["summary"], {"ok": 1, "warn": 1, "error": 0, "info": 0, "total": 2})
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["exit_code"], 0)
        self.assertTrue(payload["generatedAt"].endswith("Z"))
        self.assertEqual(payload["audit"], {})
        self.assertEqual(len(payload["checks"]), 2)
        first = payload["checks"][0]
        self.assertEqual(first["id"], "check_ok")
        self.assertEqual(first["section"], "desktop")
        self.assertEqual(first["severity"], "ok")
        self.assertEqual(first["label"], "Compositor")
        self.assertEqual(first["detail"], "Niri is running")
        self.assertEqual(payload["sections"][0]["id"], "desktop")
        self.assertEqual(payload["sections"][0]["label"], "Desktop & Compositor")
        self.assertNotIn("\x1b[", out)

    def test_error_check_sets_nonzero_exit_code(self):
        check_ok, check_warn, check_err = self._std_checks()
        with self._sections([check_ok, check_err]):
            code, out, _ = self._run_doctor("--json")
        self.assertEqual(code, 1, out)
        payload = json.loads(out)
        self.assertEqual(payload["summary"]["error"], 1)
        self.assertFalse(payload["ok"])
        self.assertEqual(payload["exit_code"], 1)
        with self._sections([check_ok, check_err]):
            code, out, _ = self._run_doctor()
        self.assertEqual(code, 1)
        self.assertIn("[✗]", out)
        self.assertNotIn("\x1b[", out)

    def test_strict_promotes_warnings_to_failure(self):
        check_ok, check_warn, _check_err = self._std_checks()
        with self._sections([check_ok, check_warn]):
            code, out, _ = self._run_doctor("--json")
        self.assertEqual(code, 0)
        self.assertFalse(json.loads(out)["strict"])
        with self._sections([check_ok, check_warn]):
            code, out, _ = self._run_doctor("--json", "--strict")
        self.assertEqual(code, 1, out)
        payload = json.loads(out)
        self.assertTrue(payload["strict"])
        self.assertEqual(payload["summary"]["warn"], 1)
        self.assertEqual(payload["exit_code"], 1)

    def test_ok_only_scenario_exits_zero(self):
        check_ok, _check_warn, _check_err = self._std_checks()
        with self._sections([check_ok]):
            code, out, _ = self._run_doctor("--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["summary"], {"ok": 1, "warn": 0, "error": 0, "info": 0, "total": 1})

    def test_ansi_suppressed_when_piped_or_no_color_requested(self):
        from nyxuri.host import doctor
        from nyxuri.system.i18n import msg

        def check_ok(env):
            print(msg("doctor_ok", "Compositor: Niri is running"))

        class TtyOut(io.StringIO):
            def isatty(self):
                return True

        with self._sections([check_ok]), patch.dict(os.environ, {"NO_COLOR": ""}):
            tty = TtyOut()
            with patch("nyxuri.ops.audit_report", return_value=({}, None)), contextlib.redirect_stdout(tty):
                code = doctor.run_doctor()
            self.assertEqual(code["exit_code"], 0)
            self.assertIn("\x1b[", tty.getvalue())
        with self._sections([check_ok]):
            tty = TtyOut()
            with patch("nyxuri.ops.audit_report", return_value=({}, None)), contextlib.redirect_stdout(tty):
                from nyxuri.cli import _cmd_doctor
                code = _cmd_doctor(["--no-color"])
            self.assertEqual(code, 0)
            self.assertNotIn("\x1b[", tty.getvalue())
        with self._sections([check_ok]), patch.dict(os.environ, {"NO_COLOR": "1"}):
            tty = TtyOut()
            with patch("nyxuri.ops.audit_report", return_value=({}, None)), contextlib.redirect_stdout(tty):
                from nyxuri.cli import _cmd_doctor
                code = _cmd_doctor([])
            self.assertEqual(code, 0)
            self.assertNotIn("\x1b[", tty.getvalue())
        with self._sections([check_ok]):
            pipe = io.StringIO()
            with patch("nyxuri.ops.audit_report", return_value=({}, None)), contextlib.redirect_stdout(pipe):
                from nyxuri.cli import _cmd_doctor
                code = _cmd_doctor([])
            self.assertEqual(code, 0)
            self.assertNotIn("\x1b[", pipe.getvalue())

    def test_plugin_json_contract(self):
        from nyxuri.cli import _cmd_doctor
        out = io.StringIO()
        with patch("nyxuri.ops.audit_report", return_value=({"kitty": "Synced"}, None)):
            with contextlib.redirect_stdout(out):
                code = _cmd_doctor(["kitty", "--json"])
        self.assertEqual(code, 0, out.getvalue())
        payload = json.loads(out.getvalue())
        self.assertEqual(payload["plugin"], "kitty")
        self.assertEqual(payload["state"], "Synced")
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["exit_code"], 0)
        self.assertEqual(payload["audit"], {"kitty": "Synced"})

    def test_audit_ghost_and_strict_drifted_exit_codes(self):
        from nyxuri.cli import _cmd_doctor
        for report, args, expected in (
            ({"kitty": "Ghost"}, ["kitty"], 1),
            ({"kitty": "Drifted"}, ["kitty"], 0),
            ({"kitty": "Drifted"}, ["kitty", "--strict"], 1),
        ):
            out = io.StringIO()
            with patch("nyxuri.ops.audit_report", return_value=(report, None)), \
                 contextlib.redirect_stdout(out):
                code = _cmd_doctor(args)
            self.assertEqual(code, expected, out.getvalue())
        out = io.StringIO()
        with patch("nyxuri.ops.audit_report", return_value=({"fish": "Ghost"}, None)), \
             patch("nyxuri.cli.run_doctor", return_value=True), \
             contextlib.redirect_stdout(out):
            code = _cmd_doctor([])
        self.assertEqual(code, 1)
        self.assertIn("Ghost", out.getvalue())
        out = io.StringIO()
        with patch("nyxuri.ops.audit_report", return_value=({"fish": "Ghost"}, None)), \
             patch("nyxuri.cli.run_doctor", return_value={"exit_code": 0, "ok": True}), \
             contextlib.redirect_stdout(out):
            code = _cmd_doctor(["--json"])
        self.assertEqual(code, 1)
        payload = json.loads(out.getvalue())
        self.assertEqual(payload["exit_code"], 1)
        self.assertFalse(payload["ok"])
        self.assertEqual(payload["audit_summary"], {"synced": 0, "drifted": 0, "ghost": 1})

    def test_shell_provider_reads_startup_record_and_mismatch(self):
        from nyxuri.host import doctor
        set_shell("nyxuri-shell", "/bin/sh")
        log_file = shell_bridge.shell_log_path("nyxuri-shell")
        shell_bridge.write_startup_record(
            intended="nyxuri-shell", actual="noctalia", result="failed", stage="EARLY_EXIT",
            reason="fatal startup", exit_code=9, log_path=str(log_file), source="session-shell",
        )
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            doctor._check_shell_provider(self._ctx.env)
        out = buf.getvalue()
        self.assertIn("Desktop Shell last startup", out)
        self.assertIn("fatal startup", out)
        self.assertIn(str(log_file), out)
        self.assertIn("[✗]", out)
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("noctalia", 555)):
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                doctor._check_shell_provider(self._ctx.env)
        out = buf.getvalue()
        self.assertIn("running shell is noctalia", out)
        self.assertIn("[✗]", out)
        self.assertIn("nyxuri shell switch nyxuri-shell", out)

    def test_shell_provider_reads_diagnostics_services_and_rejected_plugins(self):
        from nyxuri.host import doctor
        set_shell("nyxuri-shell", "/bin/sh")
        runtime = {"stage": "IPC_READY", "units": {"loaded": 2, "declared": 2}, "tripped_units": []}
        diagnostics = {
            "services": [{"id": "shell.power", "state": "tripped", "restarts": 2, "maxRestarts": 2}],
            "errors": [{"source": "plugin:bad", "message": "bad manifest"}],
        }
        buf = io.StringIO()
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-test"}), \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 1234)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_diagnostics", return_value=diagnostics), \
             contextlib.redirect_stdout(buf):
            doctor._check_shell_provider(self._ctx.env)
        out = buf.getvalue()
        self.assertIn("Desktop Shell service health: shell.power (tripped", out)
        self.assertIn("Desktop Shell rejected plugins: bad: bad manifest", out)
        self.assertIn("[✗]", out)


class TestBugReportShellSection(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        from nyxuri.system import i18n
        self._old_lang = i18n.get_lang()
        i18n.set_lang("en")
        set_shell("nyxuri-shell", "/bin/sh")
        self.log_file = shell_bridge.shell_log_path("nyxuri-shell")
        self.log_file.parent.mkdir(parents=True, exist_ok=True)
        self.log_file.write_text(
            f"booting from {self._ctx.home}/shell\nAPI_TOKEN=supersecret\ncontact /home/alice/project\n",
            encoding="utf-8",
        )
        shell_bridge.write_startup_record(
            intended="nyxuri-shell", actual="noctalia", result="failed", stage="EARLY_EXIT",
            reason=f"failed under {self._ctx.home}/shell", exit_code=7,
            log_path=str(self.log_file), source="session-shell",
        )

    def tearDown(self):
        from nyxuri.system import i18n
        i18n.set_lang(self._old_lang)
        self._ctx.__exit__()

    def test_bug_report_adds_redacted_shell_section(self):
        from nyxuri.host import doctor
        runtime = {"stage": "IPC_READY", "units": {"loaded": 2, "declared": 3}, "tripped_units": [
            {"unit": "shell.dock", "reason": "compiled-empty"}
        ]}
        diagnostics = {
            "services": [{"id": "shell.power", "state": "tripped", "restarts": 2, "maxRestarts": 2}],
            "errors": [{"source": "plugin:bad", "message": f"manifest at {self._ctx.home}/bad.toml failed"}],
            "paths": {"state": f"{self._ctx.home}/.local/state"},
        }
        buf = io.StringIO()
        with patch("nyxuri.host.doctor.shutil.which", side_effect=lambda name: "/usr/bin/qs" if name == "qs" else None), \
             patch("nyxuri.host.doctor.run_cmd", return_value=None), \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 4321)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_diagnostics", return_value=diagnostics), \
             contextlib.redirect_stdout(buf):
            report_file = doctor.generate_bug_report()
        self.assertIsNotNone(report_file)
        text = report_file.read_text(encoding="utf-8")
        self.assertIn("## 10. Nyxuri Shell", text)
        self.assertIn("### Last Startup Record", text)
        self.assertIn("### Shell Diagnostics (Sanitized)", text)
        self.assertIn("### Shell Session Log (Last 20 Lines)", text)
        self.assertIn("- **Active Shell**: nyxuri-shell", text)
        self.assertIn("- **Running Instance**: nyxuri-shell (PID 4321)", text)
        self.assertIn("- **Startup Stage**: IPC_READY", text)
        self.assertIn("- **Units Loaded**: 2/3", text)
        self.assertIn("shell.dock (compiled-empty)", text)
        self.assertIn("shell.power", text)
        self.assertIn("manifest at ~/bad.toml failed", text)
        self.assertIn("failed under ~/shell", text)
        self.assertIn("~/shell", text)
        self.assertNotIn(str(self._ctx.home), text)
        self.assertNotIn("/home/alice", text)
        self.assertNotIn("supersecret", text)
        self.assertIn("API_TOKEN=***", text)
        self.assertIn("## 1. System Information", text)
        self.assertIn("## 9. ", text)
        self.assertEqual(stat.S_IMODE(report_file.stat().st_mode), 0o600)

    def test_redaction_bounds_and_masks(self):
        from nyxuri.host import doctor
        text = (
            f"token=abc123 https://user:pass@example.test/x {self._ctx.home}/a /home/bob/b "
            + "x" * 500 + "\n" + "\n".join(f"line-{i}" for i in range(80))
        )
        redacted = doctor._redact_sensitive(text, self._ctx.home)
        self.assertNotIn("abc123", redacted)
        self.assertNotIn("user:pass", redacted)
        self.assertNotIn(str(self._ctx.home), redacted)
        self.assertNotIn("/home/bob", redacted)
        bounded = doctor._bounded_text(text, self._ctx.home, max_lines=5, max_chars=120, line_chars=40)
        self.assertLessEqual(len(bounded.splitlines()), 5)
        self.assertLessEqual(len(bounded), 140)


class TestThemeStatusContract(unittest.TestCase):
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
        from nyxuri.cli import _cmd_theme
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = _cmd_theme(list(argv))
        return code, out.getvalue(), err.getvalue()

    def test_status_json_skips_bus_probes_and_reports_nyxuri(self):
        set_shell("nyxuri-shell")
        with patch.object(theme_host, "_session_bus_available", return_value=False), \
             patch.object(theme_host.shutil, "which", side_effect=lambda name: "/usr/bin/" + name), \
             patch.object(theme_host, "nyxuri_shell_ipc", return_value="light"), \
             patch.object(theme_host, "timed_run", side_effect=AssertionError("probe must be skipped without a session bus")):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["scheme"], "unknown")
        self.assertEqual(payload["noctalia"], "unknown")
        self.assertEqual(payload["nyxuri"], "light")
        self.assertEqual(payload["mode"], "light")
        self.assertTrue(payload["available"])
        self.assertFalse(payload["degraded"])
        self.assertEqual(payload["source"], "nyxuri-shell")
        self.assertEqual(payload["active_shell"], "nyxuri-shell")
        self.assertEqual(payload["sources"]["gsettings"]["state"], "skipped")
        self.assertEqual(payload["sources"]["noctalia"]["state"], "skipped")
        self.assertEqual(payload["warnings"], [])

    def test_status_unknown_is_visible_in_text_and_json(self):
        with patch.object(theme_host, "_session_bus_available", return_value=False), \
             patch.object(theme_host.shutil, "which", return_value=None), \
             patch.object(theme_host, "nyxuri_shell_ipc", return_value=None):
            code, out, _ = self._run("status")
            code_json, out_json, _ = self._run("status", "--json")
        self.assertEqual(code, 0)
        self.assertIn("Current Scheme: unknown | Noctalia Mode: unknown | Nyxuri Mode: unknown", out)
        self.assertIn("[!] noctalia theme probe unavailable", out)
        self.assertIn("[!] no theme source responded; effective mode is unknown", out)
        self.assertNotIn("\x1b[", out)
        self.assertEqual(code_json, 0)
        payload = json.loads(out_json)
        self.assertFalse(payload["available"])
        self.assertTrue(payload["degraded"])
        self.assertEqual(payload["mode"], "unknown")
        self.assertEqual(payload["source"], "none")
        self.assertTrue(payload["warnings"])
        self.assertNotIn("\x1b[", out_json)

    def test_probes_use_short_timeouts_and_parallel_priority(self):
        calls = {}

        def fake_run(cmd, timeout, **kwargs):
            calls[cmd[0]] = timeout
            if cmd[0] == "noctalia":
                return subprocess.CompletedProcess(cmd, 0, "dark\n", "")
            return subprocess.CompletedProcess(cmd, 0, "'prefer-dark'\n", "")

        with patch.object(theme_host, "_session_bus_available", return_value=True), \
             patch.object(theme_host.shutil, "which", side_effect=lambda name: "/usr/bin/" + name), \
             patch.object(theme_host, "nyxuri_shell_ipc", return_value=None), \
             patch.object(theme_host, "timed_run", side_effect=fake_run):
            code, out, _ = self._run("status", "--json")
        self.assertEqual(code, 0, out)
        payload = json.loads(out)
        self.assertEqual(payload["mode"], "dark")
        self.assertEqual(payload["source"], "noctalia")
        self.assertFalse(payload["degraded"])
        self.assertLessEqual(calls["noctalia"], 1.0)
        self.assertLessEqual(calls["gsettings"], 1.0)

    def test_qsipc_direct_is_used_without_spawning_qs(self):
        set_shell("nyxuri-shell")
        with patch.object(theme_host.shutil, "which", side_effect=lambda name: "/usr/bin/qs" if name == "qs" else None), \
             patch.object(theme_host, "nyxuri_shell_dir", return_value=self._ctx.home), \
             patch.object(theme_host.qsipc, "exchange", return_value=(False, "dark")) as exchange, \
             patch.object(theme_host, "timed_run", side_effect=AssertionError("qs fallback must not spawn")):
            value = theme_host.nyxuri_shell_ipc(["theme", "status"])
        self.assertEqual(value, "dark")
        exchange.assert_called_once_with(str(self._ctx.home), "theme", "status", [], timeout=1.5, display="")

    def test_qsipc_fallback_policy(self):
        set_shell("nyxuri-shell")
        with patch.object(theme_host.shutil, "which", side_effect=lambda name: "/usr/bin/qs" if name == "qs" else None), \
             patch.object(theme_host, "nyxuri_shell_dir", return_value=self._ctx.home), \
             patch.object(theme_host.qsipc, "exchange", side_effect=theme_host.qsipc.Fallback("multiple instances")), \
             patch.object(theme_host, "timed_run", return_value=subprocess.CompletedProcess([], 0, "light\n", "")) as run:
            value = theme_host.nyxuri_shell_ipc(["theme", "status"])
        self.assertEqual(value, "light")
        run.assert_called_once_with(
            ["/usr/bin/qs", "-p", str(self._ctx.home), "ipc", "call", "theme", "status"],
            1.5, capture_output=True, text=True, check=False,
        )
        for error in (
            theme_host.qsipc.Failed("request timed out"),
            theme_host.qsipc.Unavailable("no live instance for config"),
            theme_host.qsipc.Unavailable("No such file or directory: '/run/user/1000/quickshell/by-path'"),
        ):
            with self.subTest(error=type(error).__name__), \
                 patch.object(theme_host.shutil, "which", side_effect=lambda name: "/usr/bin/qs" if name == "qs" else None), \
                 patch.object(theme_host, "nyxuri_shell_dir", return_value=self._ctx.home), \
                 patch.object(theme_host.qsipc, "exchange", side_effect=error), \
                 patch.object(theme_host, "timed_run", side_effect=AssertionError("must not replay after send failure or dead instance")):
                self.assertIsNone(theme_host.nyxuri_shell_ipc(["theme", "status"]))

    def test_sync_lock_contention_is_visible_and_nonzero(self):
        from nyxuri.host.theme import sync
        runtime_dir = self._ctx.home / "rt"
        runtime_dir.mkdir()
        lock_path = runtime_dir / f"nyxuri-{os.getuid()}-theme-sync.lock"
        handle = lock_path.open("w")
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        err = io.StringIO()
        try:
            with patch.dict(os.environ, {"XDG_RUNTIME_DIR": str(runtime_dir)}), \
                 contextlib.redirect_stderr(err):
                code = sync("dark")
        finally:
            fcntl.flock(handle, fcntl.LOCK_UN)
            handle.close()
        self.assertEqual(code, 1)
        self.assertIn("Another theme sync is already running", err.getvalue())

    def test_theme_json_flag_rejected_for_non_status(self):
        with self.assertRaises(SystemExit) as caught:
            self._run("dark", "--json")
        self.assertEqual(caught.exception.code, 2)


class TestQmlTransparencyContracts(unittest.TestCase):
    def test_shell_page_surfaces_service_health_and_palette_failures(self):
        source = (REPO_ROOT / "shell" / "plugins" / "settings" / "ShellPage.qml").read_text(encoding="utf-8")
        for token in (
            "ShellStartupService.serviceReportList()",
            "entry.state === \"restarting\" || entry.state === \"tripped\"",
            "ColorExtractionService.paletteError",
            "ColorExtractionService.generationError",
            "ColorExtractionService.regenerateFromCurrentWallpaper()",
            "TemplateService.renderErrors",
            "I18n.tr(\"Retry\")",
            "I18n.tr(\"Unhealthy\")",
            "ConfigService.degraded",
            "ConfigService.diagnostics.length > 0",
            "ConfigService.writeFailed",
            "I18n.tr(\"Configuration is invalid\")",
        ):
            self.assertIn(token, source, token)

    def test_host_diagnostics_include_theme_scan_service_and_template_errors(self):
        source = (REPO_ROOT / "shell" / "services" / "ShellDiagnosticsService.qml").read_text(encoding="utf-8")
        for token in (
            '"source": "theme-generation"',
            '"source": "plugin-scan"',
            '"source": "template-palette"',
            '"source": "template-mirror"',
            '"source": "service:" + entry.id',
            '"source": "template:" + id',
            '"source": "config"',
            '"source": "config:" + String(entry.source || entry.path || "diagnostic")',
            '"source": "config-write"',
            '"hosts": ActionGateway.hostRoles()',
        ):
            self.assertIn(token, source, token)

    def test_diagnostics_hosts_are_allowlisted_and_sanitized(self):
        import shutil
        node = shutil.which("node")
        if not node:
            self.skipTest("node required")
        code = (REPO_ROOT / "shell" / "services" / "ShellDiagnostics.js").read_text(encoding="utf-8").replace(".pragma library", "")
        script = code + """
const payload = buildDiagnostics({
  homePath: "/home/nyxuser",
  hosts: [
    { role: "settingsHost", owner: "shell.settings", available: true, registeredOwner: "shell.settings", extra: "leak" },
    { role: "", owner: "shell.power" },
    { role: "powerHost\\nsecret", owner: "shell.power\\n/home/nyxuser/x", available: false }
  ]
});
console.log(JSON.stringify(payload.hosts));
"""
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertEqual(rows, [
            {"role": "settingsHost", "owner": "shell.settings", "available": True, "registeredOwner": "shell.settings"},
            {"role": "powerHost secret", "owner": "shell.power ~/x", "available": False, "registeredOwner": ""},
        ])
        self.assertNotIn("leak", json.dumps(rows))

    def test_shell_diagnostics_survive_settings_plugin_disable(self):
        shell = (REPO_ROOT / "shell" / "shell.qml").read_text(encoding="utf-8")
        self.assertIn("ShellDiagnosticsService.diagnosticsJson()", shell)
        self.assertNotIn("settingsHost", shell)
        control = (REPO_ROOT / "shell" / "plugins" / "settings" / "ShellControlService.qml").read_text(encoding="utf-8")
        self.assertIn("return ShellDiagnosticsService.diagnosticsJson();", control)
        self.assertIn("return ShellDiagnosticsService.exportDiagnostics();", control)
        self.assertIn("return ShellDiagnosticsService.buildDiagnostics();", control)
        host = (REPO_ROOT / "shell" / "plugins" / "settings" / "SettingsHost.qml").read_text(encoding="utf-8")
        self.assertIn("return ShellDiagnosticsService.diagnosticsJson();", host)

    def test_shell_host_records_plugin_scan_failure(self):
        source = (REPO_ROOT / "shell" / "shell.qml").read_text(encoding="utf-8")
        self.assertIn('ShellStartupService.recordFailure("plugin scan failed: " + PluginRegistry.scanError)', source)


class TestCliFastPaths(unittest.TestCase):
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

    def test_help_and_unknown_commands_skip_lock_and_runtime_modules(self):
        from nyxuri.cli import main
        for argv, expected in ((["--help"], 2), (["definitely-unknown"], 2), (["help"], 0)):
            out, err = io.StringIO(), io.StringIO()
            with patch("sys.argv", ["nyxuri", *argv]), \
                 patch("nyxuri.cli.acquire_lock") as lock, \
                 patch("nyxuri.cli._load_deploy_modules") as deploy, \
                 patch("nyxuri.cli._load_ops") as ops, \
                 contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                with self.assertRaises(SystemExit) as caught:
                    main()
            self.assertEqual(caught.exception.code, expected, err.getvalue())
            lock.assert_not_called()
            deploy.assert_not_called()
            ops.assert_not_called()
            self.assertNotIn("\x1b[", out.getvalue() + err.getvalue())
            if expected == 0:
                self.assertIn("Usage", out.getvalue())
            else:
                self.assertIn("Unknown command", err.getvalue())
                self.assertIn("Usage", err.getvalue())

    def test_theme_status_uses_lightweight_dispatch(self):
        from nyxuri.cli import main
        out = io.StringIO()
        with patch("sys.argv", ["nyxuri", "theme", "status", "--json"]), \
             patch("nyxuri.cli.acquire_lock") as lock, \
             patch("nyxuri.cli._load_deploy_modules") as deploy, \
             patch("nyxuri.cli._load_ops") as ops, \
             patch("nyxuri.cli._load_host_shell") as shell_loader, \
             patch("nyxuri.host.theme.status", return_value=0) as status_call, \
             contextlib.redirect_stdout(out):
            with self.assertRaises(SystemExit) as caught:
                main()
        self.assertEqual(caught.exception.code, 0)
        lock.assert_not_called()
        deploy.assert_not_called()
        ops.assert_not_called()
        shell_loader.assert_not_called()
        status_call.assert_called_once_with(json_output=True)


if __name__ == "__main__":
    unittest.main()
