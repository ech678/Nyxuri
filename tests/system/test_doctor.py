"""Tests for doctor form-drift check (§8/§11)."""

import contextlib
import io
import os
import unittest
from unittest.mock import patch

from tests.utils import TempEnv


class TestFormDrift(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _run_drift(self):
        from nyxuri.host.doctor import _check_form_drift
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            _check_form_drift(self._ctx.env)
        return buf.getvalue()

    def test_default_active_no_warn(self):
        # All plugins at default → no drift.
        self.assertNotIn("已不在仓库", self._run_drift())

    def test_active_existing_form_no_warn(self):
        from nyxuri.deploy.forms import write_active_form
        # 'transparent' exists in the shipped kitty __forms__ → no drift.
        write_active_form("kitty", "transparent")
        self.assertNotIn("已不在仓库", self._run_drift())

    def test_active_missing_form_warns(self):
        from nyxuri.deploy.forms import write_active_form
        write_active_form("kitty", "ghost")  # not in repo or user forms
        out = self._run_drift()
        self.assertIn("kitty", out)
        self.assertIn("ghost", out)


class TestDoctorShellRuntime(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def test_shell_provider_surfaces_runtime_stage_and_tripped_units(self):
        from nyxuri.host.doctor import _check_shell_provider

        runtime = {
            "stage": "IPC_READY",
            "units": {"loaded": 9, "declared": 11},
            "tripped_units": [{"unit": "shell.dock", "reason": "compiled-empty"}],
        }
        buf = io.StringIO()
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-1"}), \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 1234)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime), \
             contextlib.redirect_stdout(buf):
            _check_shell_provider(self._ctx.env)
        out = buf.getvalue()
        self.assertIn("IPC_READY", out)
        self.assertIn("9/11", out)
        self.assertIn("shell.dock", out)

    def test_shell_provider_reports_failed_startup_stage(self):
        from nyxuri.host.doctor import _check_shell_provider

        runtime = {"stage": "FAILED", "failure_reason": "fatal qml error", "tripped_units": []}
        buf = io.StringIO()
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-1"}), \
             patch("nyxuri.host.shell.probe_running_shell", return_value=("nyxuri-shell", 1234)), \
             patch("nyxuri.host.shell.probe_nyxuri_shell_runtime", return_value=runtime), \
             contextlib.redirect_stdout(buf):
            _check_shell_provider(self._ctx.env)
        out = buf.getvalue()
        self.assertIn("[✗]", out)
        self.assertIn("fatal qml error", out)


class TestDoctorCompositorDeps(unittest.TestCase):
    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()

    def tearDown(self):
        self._ctx.__exit__()

    def _run(self, state: str) -> str:
        from nyxuri.host import doctor
        from nyxuri.system.compositors import Compositor

        fake = Compositor(
            id="faux",
            display_name="FauxWM",
            reload_argv=("fauxwm",),
            portal_conf="faux-portals.conf",
        )
        buf = io.StringIO()
        with patch.object(doctor, "COMPOSITORS", {"faux": fake}), \
             patch("nyxuri.state.store.all_plugins", return_value={"faux": {"state": state}}), \
             patch("nyxuri.host.doctor.shutil.which", side_effect=lambda name: "/usr/bin/" + name), \
             patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "unknown"}), \
             contextlib.redirect_stdout(buf):
            doctor._check_core_deps(self._ctx.env)
        return buf.getvalue()

    def test_enabled_compositor_is_checked_even_when_not_current_desktop(self):
        self.assertIn("FauxWM", self._run("enabled"))

    def test_disabled_compositor_is_not_checked(self):
        self.assertNotIn("FauxWM", self._run("disabled"))


class TestDoctorShellDeps(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__()

    def test_missing_qs_rs_recommends_nyxuri_shell_deps_not_pacman(self):
        from nyxuri.host.doctor import _check_nyxuri_shell_deps
        from nyxuri.state.store import set_shell

        set_shell("nyxuri-shell")
        buf = io.StringIO()
        with patch("nyxuri.host.shell_paths.resolve_qs_bin", return_value=None), \
             patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=["qs-rs-bin", "ttf-material-symbols-variable"]), \
             contextlib.redirect_stdout(buf):
            _check_nyxuri_shell_deps(self.ctx.env)
        out = buf.getvalue()
        self.assertIn("qs-rs-bin", out)
        self.assertIn("nyxuri shell deps", out)
        self.assertNotIn("sudo pacman -S", out)

    def test_satisfied_shell_deps_reports_qs_rs_runtime(self):
        from nyxuri.host.doctor import _check_nyxuri_shell_deps
        from nyxuri.state.store import set_shell

        set_shell("nyxuri-shell")
        buf = io.StringIO()
        with patch("nyxuri.host.shell_paths.resolve_qs_bin", return_value="/opt/qs-rs/bin/qs"), \
             patch("nyxuri.host.shell.missing_nyxuri_shell_packages", return_value=[]), \
             contextlib.redirect_stdout(buf):
            _check_nyxuri_shell_deps(self.ctx.env)
        out = buf.getvalue()
        self.assertIn("qs-rs", out)
        self.assertIn("qs-rs-bin", out)


if __name__ == "__main__":
    unittest.main()
