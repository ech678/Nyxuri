"""Shared package adapter contracts: argv, failure propagation and probe scope."""

import contextlib
import io
import subprocess
import unittest
from unittest.mock import patch

from nyxuri.system import pkg
from nyxuri.system import pkg as cli
from nyxuri.system.pkg import DependencyProbe
from tests.utils import TempEnv
import os
import sys
from pathlib import Path


class _FakeSystemBackend:
    name = "fake"

    def __init__(self, packages=(), satisfied=(), versions=None, install_result=True):
        self.packages = set(packages)
        self.satisfied = set(satisfied)
        self.versions = dict(versions or {})
        self.install_result = install_result
        self.calls = []

    def available(self):
        return True

    def preferred_manager(self):
        return "fake-manager"

    def command(self, action, packages=(), *, source="repo", automatic=False, manager=None):
        self.calls.append(("command", action, list(packages), source, automatic, manager))
        return ["fake", action, *packages]

    def install(self, packages, *, source="repo", automatic=True, manager=None):
        self.calls.append(("install", list(packages), source, automatic, manager))
        return self.install_result

    def filter_missing(self, packages):
        self.calls.append(("filter_missing", list(packages)))
        return list(packages)

    def installed_packages(self):
        return set(self.packages)

    def satisfies(self, name):
        return name in self.satisfied

    def version(self, package):
        return self.versions.get(package)


class _FakeFlatpakBackend:
    name = "fake-flatpak"

    def __init__(self, apps=(), install_result=True):
        self.apps = set(apps)
        self.install_result = install_result
        self.calls = []

    def available(self):
        return True

    def install(self, app_ids):
        self.calls.append(("install", list(app_ids)))
        return self.install_result

    def installed_apps(self):
        return set(self.apps)


class TestPackageAdapter(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def test_install_command_shapes(self):
        cases = [
            ("pacman", "repo", ["sudo", "pacman", "-S", "--needed", "--noconfirm", "fish"]),
            ("paru", "aur", ["paru", "-S", "--needed", "--noconfirm", "fish"]),
            ("yay", "repo", ["yay", "-S", "--needed", "--noconfirm", "fish"]),
            ("shelly", "repo", ["shelly", "install", "standard", "--no-confirm", "fish"]),
            ("shelly", "aur", ["shelly", "install", "aur", "--no-confirm", "fish"]),
        ]
        for manager, source, expected in cases:
            with self.subTest(manager=manager, source=source), \
                 patch("nyxuri.system.pkg.filter_missing_packages", side_effect=lambda pkgs: pkgs), \
                 patch("nyxuri.system.proc.subprocess.run") as run:
                run.return_value = subprocess.CompletedProcess(expected, 0)
                self.assertTrue(pkg.install(["fish", "fish"], source=source, manager=manager))
                run.assert_called_once_with(expected, check=False, capture_output=False, text=True, timeout=1800)

    def test_remove_and_upgrade_commands(self):
        self.assertEqual(pkg.command("remove", ["fish"], manager="pacman"), ["sudo", "pacman", "-Rns", "fish"])
        self.assertEqual(pkg.command("remove", ["fish"], manager="shelly"), ["shelly", "remove", "standard", "fish"])
        self.assertEqual(pkg.command("upgrade", manager="shelly"), ["shelly", "upgrade", "all"])
        self.assertEqual(pkg.command("upgrade", manager="yay"), ["yay", "-Syu"])
        with self.assertRaises(ValueError):
            pkg.command("install", ["aur-pkg"], source="aur", manager="pacman")

    def test_failure_and_timeout_are_not_success(self):
        for failure in (subprocess.CompletedProcess([], 1), subprocess.TimeoutExpired([], 1800), FileNotFoundError("missing")):
            with self.subTest(failure=failure), patch("nyxuri.system.proc.subprocess.run") as run:
                if isinstance(failure, Exception):
                    run.side_effect = failure
                else:
                    run.return_value = failure
                self.assertFalse(pkg.install(["fish"], manager="pacman"))

    def test_upgrade_cancellation_does_not_retry_with_another_manager(self):
        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 130)) as run:
            self.assertEqual(cli.main(["upgrade"]), 130)
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0], ["shelly", "upgrade", "all"])

    def test_signal_exit_uses_shell_status(self):
        with patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], -2)):
            self.assertEqual(pkg.run(["paru", "-Syu"]).returncode, 130)

    def test_flatpak_remote_failure_stops_install(self):
        with patch("shutil.which", return_value="/usr/bin/flatpak"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 1)) as run:
            self.assertFalse(pkg.install_flatpaks(["com.qq.QQ"]))
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0], ["flatpak", "remote-add", "--system", "--if-not-exists", "flathub", pkg.FLATHUB_REMOTE_URL])

    def test_probe_caches_only_within_one_inspection(self):
        with patch("shutil.which", return_value="/usr/bin/pacman"), \
             patch("nyxuri.system.pkg.timed_run", side_effect=[
                 subprocess.CompletedProcess([], 0, "old\n"),
                 subprocess.CompletedProcess([], 0, "old\nnew\n"),
             ]) as run:
            first = DependencyProbe()
            self.assertEqual(first.packages, {"old"})
            self.assertEqual(first.packages, {"old"})
            self.assertEqual(DependencyProbe().packages, {"old", "new"})
        self.assertEqual(run.call_count, 2)
        self.assertEqual(run.call_args.args, (["pacman", "-Qq"], 30))

    def test_search_preserves_source_and_uses_bounded_query(self):
        with patch("nyxuri.system.pkg.preferred_manager", return_value="paru"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 0, "some-app\n", "")) as run, \
             contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(cli.main(["search", "aur", "some"]), 0)
        self.assertEqual(output.getvalue(), "[AUR] some-app\n")
        self.assertEqual(run.call_args.args[0], ["paru", "-Ssq", "--aur", "--", "some"])
        self.assertEqual(run.call_args.kwargs["timeout"], 30)

    def test_installer_reports_failed_dependency_batch(self):
        from nyxuri.system.pkg import install_selected_deps
        with patch("nyxuri.system.pkg.preferred_manager", return_value="pacman"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 7)) as run:
            self.assertFalse(install_selected_deps(["fish"]))
        self.assertEqual(run.call_args.args[0], ["sudo", "pacman", "-S", "--needed", "--noconfirm", "fish"])

    def test_shelly_search_decodes_structured_names(self):
        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 0, '[{"Name":"sample-bin","Description":"Name is not a package"}]', "")) as run, \
             contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(cli.main(["search", "aur sample"]), 0)
        self.assertEqual(output.getvalue(), "[AUR] sample-bin\n")
        self.assertEqual(run.call_args.args[0], ["shelly", "search", "aur", "--json", "--", "sample"])

    def test_block_page_is_not_a_package_list(self):
        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.proc.subprocess.run", return_value=subprocess.CompletedProcess([], 0, '<html>Blocked</html>', "")), \
             contextlib.redirect_stdout(io.StringIO()) as output, contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(cli.main(["search", "aur sample"]), 1)
        self.assertEqual(output.getvalue(), "")

    def test_selected_sources_reach_shelly_install(self):
        with patch("nyxuri.system.pkg.preferred_manager", return_value="shelly"), \
             patch("nyxuri.system.proc.subprocess.run", side_effect=[
                 subprocess.CompletedProcess([], 0, "fish\n", ""),
                 subprocess.CompletedProcess([], 0), subprocess.CompletedProcess([], 0),
             ]) as run:
            self.assertEqual(cli.main(["install", "repo/fish", "aur/sample-bin"]), 0)
        self.assertEqual([call.args[0] for call in run.call_args_list], [
            ["pacman", "-Slq"], ["shelly", "install", "standard", "fish"],
            ["shelly", "install", "aur", "sample-bin"],
        ])

    def test_tool_help_does_not_create_deployment_state(self):
        from pathlib import Path
        import os
        import sys
        before = set(self.env.home.rglob("*"))
        result = subprocess.run([sys.executable, "-m", "nyxuri", "clean", "--help"],
                                cwd=Path(__file__).resolve().parents[2],
                                env=dict(os.environ), capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("clean", result.stdout)
        self.assertEqual(set(self.env.home.rglob("*")), before)


class TestPackageBackendInjection(unittest.TestCase):
    def test_fake_system_backend_drives_command_install_and_queries(self):
        from nyxuri.system import pkg

        fake = _FakeSystemBackend(packages={"fish"}, satisfied={"vim"})
        with patch("nyxuri.system.proc.subprocess.run",
                   side_effect=AssertionError("fake backend must not spawn")):
            self.assertEqual(
                pkg.command("install", ["fish"], source="repo", automatic=True, backend=fake),
                ["fake", "install", "fish"],
            )
            self.assertEqual(pkg.preferred_manager(backend=fake), "fake-manager")
            self.assertEqual(pkg.filter_missing_packages(["vim", "fish"], backend=fake), ["vim", "fish"])
            self.assertTrue(pkg.install(["fish"], source="repo", manager="fake-manager", backend=fake))
            self.assertFalse(pkg.install(["fish"], backend=_FakeSystemBackend(install_result=False)))
        self.assertEqual(fake.calls, [
            ("command", "install", ["fish"], "repo", True, None),
            ("filter_missing", ["vim", "fish"]),
            ("install", ["fish"], "repo", True, "fake-manager"),
        ])

    def test_fake_flatpak_backend_drives_install_flatpaks(self):
        from nyxuri.system import pkg

        fake = _FakeFlatpakBackend(apps={"com.qq.QQ"})
        failing = _FakeFlatpakBackend(install_result=False)
        with patch("nyxuri.system.proc.subprocess.run",
                   side_effect=AssertionError("fake backend must not spawn")):
            self.assertTrue(pkg.install_flatpaks(["com.qq.QQ", "com.qq.QQ"], backend=fake))
            self.assertFalse(pkg.install_flatpaks(["com.other.App"], backend=failing))
            self.assertTrue(pkg.install_flatpaks([], backend=fake))
        self.assertEqual(fake.calls, [
            ("install", ["com.qq.QQ"]),
        ])
        self.assertEqual(failing.calls, [("install", ["com.other.App"])])

    def test_dependency_probe_uses_injected_backends(self):
        from nyxuri.system.pkg import DependencyProbe

        system = _FakeSystemBackend(packages={"fish"}, satisfied={"vim"}, versions={"mpvpaper": "1.8.0-1"})
        flatpak = _FakeFlatpakBackend(apps={"com.example.App"})
        probe = DependencyProbe(system_backend=system, flatpak_backend=flatpak)
        with patch("shutil.which", return_value=None):
            self.assertEqual(probe.packages, {"fish"})
            self.assertEqual(probe.flatpaks, {"com.example.App"})
            self.assertTrue(probe.installed("fish"))
            self.assertTrue(probe.installed("vim"))
            self.assertFalse(probe.installed("definitely-missing"))
        from nyxuri.system.pkg import probe_mpvpaper_leak
        with patch("nyxuri.system.pkg.shutil.which",
                   side_effect=lambda name: "/usr/bin/mpvpaper" if name == "mpvpaper" else None):
            self.assertEqual(probe_mpvpaper_leak(backend=system), "1.8.0-1")

    def test_plugin_package_installer_uses_injected_backends(self):
        from types import SimpleNamespace
        from nyxuri.system.pkg import plugin_package_installer

        system = _FakeSystemBackend()
        flatpak = _FakeFlatpakBackend()
        manifest = SimpleNamespace(
            packages_repo=[], packages_aur=[], packages_flatpak=["com.example.App"],
        )
        with patch("nyxuri.system.proc.subprocess.run",
                   side_effect=AssertionError("fake backend must not spawn")), \
             patch("builtins.print"):
            ok = plugin_package_installer(
                "probe", ["com.example.App"], manifest_loader=lambda pid: manifest,
                backend=system, flatpak_backend=flatpak,
            )
        self.assertTrue(ok)
        self.assertEqual(system.calls, [("install", ["flatpak"], "repo", True, None)])
        self.assertEqual(flatpak.calls, [("install", ["com.example.App"])])

    def test_plugin_package_installer_routes_aur_through_fake_backend(self):
        from types import SimpleNamespace
        from nyxuri.system.pkg import plugin_package_installer

        system = _FakeSystemBackend()
        manifest = SimpleNamespace(
            packages_repo=[], packages_aur=["aur-pkg"], packages_flatpak=[],
        )
        with patch("nyxuri.system.proc.subprocess.run",
                   side_effect=AssertionError("fake backend must not spawn")), \
             patch("nyxuri.system.pkg.ensure_aur_helper", return_value="paru"), \
             patch("builtins.print"):
            ok = plugin_package_installer(
                "probe", ["aur-pkg"], manifest_loader=lambda pid: manifest,
                backend=system,
            )
        self.assertTrue(ok)
        self.assertEqual(system.calls, [("install", ["aur-pkg"], "aur", True, "paru")])


class TestPackageArgv(unittest.TestCase):

    def test_scalar_packages_is_not_split_into_characters(self):
        from nyxuri.system import pkg
        with patch.object(pkg, "preferred_manager", return_value="pacman"):
            argv = pkg.command("install", "fish")
        self.assertEqual(argv[-1], "fish")
        self.assertNotIn("f", argv)
        with patch.object(pkg, "preferred_manager", return_value="pacman"), \
             patch.object(pkg, "filter_missing_packages", side_effect=lambda pkgs: pkgs), \
             patch.object(pkg, "run", return_value=type("R", (), {"returncode": 0})()) as runner:
            pkg.install("fish")
        self.assertEqual(runner.call_args.args[0][-1], "fish")

    def test_install_skips_packages_satisfied_by_provides(self):
        from nyxuri.system import pkg
        with patch("shutil.which", return_value="/usr/bin/pacman"), \
             patch.object(pkg, "preferred_manager", return_value="pacman"), \
             patch.object(pkg, "run") as runner:
            runner.return_value = subprocess.CompletedProcess([], 0, "", "")
            self.assertTrue(pkg.install(["vim"]))
        runner.assert_called_once_with(["pacman", "-T", "--", "vim"], capture=True, timeout=pkg.QUERY_TIMEOUT)

    def test_install_filters_satisfied_packages_from_mixed_batch(self):
        from nyxuri.system import pkg
        with patch("shutil.which", return_value="/usr/bin/pacman"), \
             patch.object(pkg, "preferred_manager", return_value="pacman"), \
             patch.object(pkg, "run") as runner:
            runner.side_effect = [
                subprocess.CompletedProcess([], 127, "fish\n", ""),
                subprocess.CompletedProcess([], 0, "", ""),
            ]
            self.assertTrue(pkg.install(["vim", "fish"]))
        self.assertEqual([c.args[0] for c in runner.call_args_list], [
            ["pacman", "-T", "--", "vim", "fish"],
            ["sudo", "pacman", "-S", "--needed", "--noconfirm", "fish"],
        ])

    def test_probe_recognizes_packages_satisfied_by_provides(self):
        with patch("shutil.which", return_value="/usr/bin/pacman"), \
             patch("nyxuri.system.pkg.timed_run", side_effect=[
                 subprocess.CompletedProcess([], 0, "gvim\n", ""),
                 subprocess.CompletedProcess([], 0, "", ""),
             ]) as trun:
            self.assertTrue(DependencyProbe().installed("vim"))
        self.assertEqual(trun.call_args_list[1].args[0], ["pacman", "-T", "--", "vim"])

    def test_shelly_aur_search_passes_the_separator(self):
        from nyxuri.system import pkg as cli
        with patch.object(cli, "preferred_manager", return_value="shelly"):
            with patch.object(cli, "run", return_value=type("R", (), {"returncode": 1, "stdout": "", "stderr": ""})()) as runner:
                cli.search("aur --regex")
        argv = runner.call_args.args[0]
        self.assertIn("--", argv)
        self.assertEqual(argv[-1], "--regex")

    def test_shelly_remove_classifies_aur_operands(self):
        from nyxuri.system import pkg as cli
        with patch.object(cli, "preferred_manager", return_value="shelly"), \
             patch.object(cli, "run") as runner:
            runner.side_effect = [
                type("R", (), {"returncode": 0, "stdout": "repo-pkg\n", "stderr": ""})(),
                type("R", (), {"returncode": 0, "stdout": "", "stderr": ""})(),
            ]
            rc = cli.main(["remove", "aur-pkg"])
            calls = [call.args[0] for call in runner.call_args_list]
        self.assertEqual(rc, 0)
        self.assertEqual(calls[-1][:3], ["shelly", "remove", "aur"])
