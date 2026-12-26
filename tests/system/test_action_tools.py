import contextlib
import io
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from nyxuri.host import tools
from nyxuri.host.shell import ensure_compositor_gateway_scripts
from tests.utils import REPO_ROOT, TempEnv

SHELL_ACTION = REPO_ROOT / "nyxuri" / "scripts" / "shell-action.sh"
NYXURI_SHELL = REPO_ROOT / "shell" / "nyxuri-shell"


def _write_exec(path: Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body, encoding="utf-8")
    path.chmod(0o755)


def _write_manifest(plugin_dir: Path, plugin_id: str, body: str = "") -> None:
    plugin_dir.mkdir(parents=True, exist_ok=True)
    (plugin_dir / "manifest.toml").write_text(
        f'schemaVersion = 1\nid = "{plugin_id}"\nkinds = ["config"]\n' + body,
        encoding="utf-8",
    )


def _write_state(home: Path, plugins: dict) -> None:
    state_dir = home / ".local" / "state" / "nyxuri"
    state_dir.mkdir(parents=True, exist_ok=True)
    (state_dir / "state.json").write_text(json.dumps({"plugins": plugins}), encoding="utf-8")


def _empty_bin(home: Path) -> Path:
    path = home / "empty-bin"
    path.mkdir(parents=True, exist_ok=True)
    return path


def _script_env(home: Path, *, path_prefix: str = "") -> dict:
    python_bin = str(Path(sys.executable).parent)
    path = f"{python_bin}:/usr/bin:/bin"
    if path_prefix:
        path = f"{path_prefix}:{path}"
    return {
        "HOME": str(home),
        "XDG_STATE_HOME": str(home / ".local" / "state"),
        "XDG_DATA_HOME": str(home / ".local" / "share"),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_CACHE_HOME": str(home / ".cache"),
        "PATH": path,
    }


class ActionToolResolverTest(unittest.TestCase):
    def test_manifest_declared_tool_resolves_with_args(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\n'
                'id = "orbit-translate"\n'
                'action = "translate"\n'
                'entry = "tools/translate.py"\n'
                'args = ["--mode", "fast"]\n',
            )
            tool = plugin / "tools" / "translate.py"
            _write_exec(tool, "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.source, "manifest")
            self.assertEqual(resolution.path, str(tool))
            self.assertEqual(resolution.plugin_id, "orbit-translate")
            self.assertEqual(resolution.tool_id, "orbit-translate")
            self.assertEqual(resolution.args, ("--mode", "fast"))

    def test_custom_target_resolves_deployed_living_copy(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                'target = "~/.config/translate-home"\n'
                '[[tools]]\nid = "translate"\naction = "translate"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", "#!/bin/sh\n")
            living = ctx.home / ".config" / "translate-home" / "run.py"
            _write_exec(living, "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.path, str(living))

    def test_disabled_plugin_is_skipped(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "translate"\naction = "translate"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "disabled"}})
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("translate"))

    def test_enabled_defaults_follow_plugin_kind_and_store(self):
        with TempEnv():
            self.assertFalse(tools.is_plugin_enabled("io.example.installed", kind="thirdparty"))
            self.assertFalse(tools.is_plugin_enabled("io.example.installed", kind="configroot"))
            self.assertTrue(tools.is_plugin_enabled("noctalia", kind="official"))
            self.assertTrue(tools.is_plugin_enabled("shell.bar", kind="shell"))
            self.assertTrue(tools.is_plugin_enabled(
                "io.example.installed", {"io.example.installed": "enabled"}, kind="thirdparty"))
            self.assertFalse(tools.is_plugin_enabled(
                "io.example.installed", {"io.example.installed": "disabled"}, kind="thirdparty"))
            with patch(
                "nyxuri.host.tools.store.read_state",
                return_value={"plugins": {"io.example.installed": {"state": "enabled"}}},
            ) as read_state:
                self.assertTrue(tools.is_plugin_enabled("io.example.installed"))
                self.assertEqual(read_state.call_count, 1)

    def test_thirdparty_tool_stays_off_without_enabled_record(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "translate"\naction = "translate"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", "#!/bin/sh\n")
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("translate"))
                _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.plugin_id, "orbit-translate")

    def test_config_root_tool_stays_off_without_enabled_record(self):
        with TempEnv() as ctx:
            plugin = ctx.env.config_dir / "nyxuri" / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "translate"\naction = "translate"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", "#!/bin/sh\n")
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("translate"))
                _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.source, "manifest")

    def test_official_and_shell_tools_default_to_enabled(self):
        with TempEnv() as ctx:
            fake_repo = ctx.home / "fake-repo"
            official = fake_repo / "plugins" / "official-tool"
            _write_manifest(
                official,
                "official-tool",
                '[[tools]]\nid = "official-launcher"\naction = "launcher"\nentry = "tools/run.py"\n',
            )
            _write_exec(official / "tools" / "run.py", "#!/bin/sh\n")
            _write_exec(ctx.home / ".config" / "official-tool" / "tools" / "run.py", "#!/bin/sh\n")
            shell = fake_repo / "shell" / "plugins" / "shelltool"
            _write_manifest(
                shell,
                "shell.shelltool",
                '[[tools]]\nid = "shell-translate"\naction = "translate"\nentry = "tools/run.py"\n',
            )
            _write_exec(shell / "tools" / "run.py", "#!/bin/sh\n")
            ctx.env.plugins_src = fake_repo / "plugins"
            ctx.env.shell_units_src = fake_repo / "shell" / "plugins"
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                launcher = tools.resolve_tool("launcher")
                translator = tools.resolve_tool("translate")
            self.assertEqual(launcher.plugin_id, "official-tool")
            self.assertEqual(translator.plugin_id, "shell.shelltool")

    def test_config_root_tool_uses_deployed_living_path_only(self):
        with TempEnv() as ctx:
            fake_repo = ctx.home / "fake-repo"
            official = fake_repo / "plugins" / "probeofficial"
            _write_manifest(
                official,
                "probeofficial",
                '[[tools]]\nid = "probe-launcher"\naction = "launcher"\nentry = "tools/run.py"\n',
            )
            _write_exec(official / "tools" / "run.py", "#!/bin/sh\n")
            (fake_repo / "shell" / "plugins").mkdir(parents=True)
            ctx.env.plugins_src = fake_repo / "plugins"
            ctx.env.shell_units_src = fake_repo / "shell" / "plugins"
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("launcher"))
                living = ctx.home / ".config" / "probeofficial" / "tools" / "run.py"
                _write_exec(living, "#!/bin/sh\n")
                resolution = tools.resolve_tool("launcher")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.path, str(living))
            self.assertEqual(resolution.source, "manifest")


class ActionToolCompatFallbackTest(unittest.TestCase):
    def test_legacy_directory_scan_is_fallback_and_disabled_aware(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(plugin, "orbit-translate")
            legacy = plugin / "orbit-translate.py"
            _write_exec(legacy, "#!/bin/sh\n")
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("translate"))
                _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
                resolution = tools.resolve_tool("translate")
                self.assertIsNotNone(resolution)
                self.assertEqual(resolution.source, "legacy")
                self.assertEqual(resolution.path, str(legacy))
                _write_state(ctx.home, {"orbit-translate": {"state": "disabled"}})
                self.assertIsNone(tools.resolve_tool("translate"))

    def test_manifest_declaration_wins_over_legacy_scan(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "translate"\naction = "translate"\nentry = "tools/run.py"\n',
            )
            declared = plugin / "tools" / "run.py"
            _write_exec(declared, "#!/bin/sh\n")
            _write_exec(plugin / "orbit-translate.py", "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.source, "manifest")
            self.assertEqual(resolution.path, str(declared))

    def test_manifest_tool_declaration_blocks_legacy_scan(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "launcher"\naction = "launcher"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", "#!/bin/sh\n")
            _write_exec(plugin / "orbit-translate.py", "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                self.assertIsNone(tools.resolve_tool("translate"))
                self.assertEqual(tools.resolve_tool("launcher").source, "manifest")

    def test_legacy_noctalia_tools_resolve_until_disabled(self):
        with TempEnv() as ctx:
            legacy = ctx.home / ".config" / "noctalia" / "tools" / "orbit-translate.py"
            _write_exec(legacy, "#!/bin/sh\n")
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}):
                resolution = tools.resolve_tool("translate")
                self.assertIsNotNone(resolution)
                self.assertEqual(resolution.source, "legacy")
                self.assertEqual(resolution.path, str(legacy))
                _write_state(ctx.home, {"noctalia": {"state": "disabled"}})
                self.assertIsNone(tools.resolve_tool("translate"))
                _write_state(ctx.home, {"orbit-translate": {"state": "disabled"}})
                self.assertIsNone(tools.resolve_tool("translate"))

    def test_path_fallback_when_no_plugin_tools(self):
        with TempEnv() as ctx:
            bin_dir = ctx.home / "bin"
            binary = bin_dir / "translate"
            _write_exec(binary, "#!/bin/sh\n")
            with patch.dict(os.environ, {"PATH": str(bin_dir)}):
                resolution = tools.resolve_tool("translate")
            self.assertIsNotNone(resolution)
            self.assertEqual(resolution.source, "path")
            self.assertEqual(resolution.path, str(binary))

    def test_unknown_action_is_rejected(self):
        with self.assertRaises(ValueError):
            tools.resolve_tool("teleport")


class ActionToolScriptsTest(unittest.TestCase):
    def test_shell_action_runs_manifest_declared_tool_with_args(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\n'
                'id = "orbit-translate"\n'
                'action = "translate"\n'
                'entry = "tools/translate.py"\n'
                'args = ["--mode", "fast"]\n',
            )
            _write_exec(
                plugin / "tools" / "translate.py",
                '#!/bin/sh\nprintf "RUN:%s\\n" "$*"\n',
            )
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            result = subprocess.run(
                ["bash", str(SHELL_ACTION), "translate"],
                capture_output=True, text=True,
                env=_script_env(ctx.home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), "RUN:--mode fast")

    def test_shell_action_runs_non_executable_python_tool(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "orbit-translate"\naction = "translate"\nentry = "tools/translate.py"\n',
            )
            tool = plugin / "tools" / "translate.py"
            tool.parent.mkdir(parents=True, exist_ok=True)
            tool.write_text('#!/usr/bin/env python3\nprint("PYTHON-TOOL")\n', encoding="utf-8")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            result = subprocess.run(
                ["bash", str(SHELL_ACTION), "translate"],
                capture_output=True, text=True,
                env=_script_env(ctx.home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), "PYTHON-TOOL")

    def test_shell_action_refuses_disabled_manifest_tool(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "orbit-translate"\naction = "translate"\nentry = "run.py"\n',
            )
            _write_exec(plugin / "run.py", '#!/bin/sh\nprintf "RAN\\n"\n')
            _write_state(ctx.home, {"orbit-translate": {"state": "disabled"}})
            result = subprocess.run(
                ["bash", str(SHELL_ACTION), "translate"],
                capture_output=True, text=True,
                env=_script_env(ctx.home),
            )
            self.assertEqual(result.returncode, 1)
            self.assertIn("Translate tool not found or disabled.", result.stderr)
            self.assertNotIn("RAN", result.stdout)

    def test_shell_action_path_fallback(self):
        with TempEnv() as ctx:
            bin_dir = ctx.home / "bin"
            _write_exec(bin_dir / "translate", '#!/bin/sh\nprintf "PATH-TOOL\\n"\n')
            result = subprocess.run(
                ["bash", str(SHELL_ACTION), "translate"],
                capture_output=True, text=True,
                env=_script_env(ctx.home, path_prefix=str(bin_dir)),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), "PATH-TOOL")

    def test_nyxuri_shell_uses_shared_resolver_for_declared_tool(self):
        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "probe-launcher"
            _write_manifest(
                plugin,
                "probe-launcher",
                '[[tools]]\nid = "probe-launcher"\naction = "launcher"\nentry = "tools/run.sh"\n',
            )
            _write_exec(plugin / "tools" / "run.sh", '#!/bin/sh\nprintf "DECLARED-LAUNCHER\\n"\n')
            _write_state(ctx.home, {"probe-launcher": {"state": "enabled"}})
            result = subprocess.run(
                ["bash", str(NYXURI_SHELL), "--action", "radial-launcher"],
                capture_output=True, text=True,
                env=_script_env(ctx.home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), "DECLARED-LAUNCHER")

    def test_gateway_sync_deploys_shared_action_tools_helper(self):
        with TempEnv() as ctx:
            ensure_compositor_gateway_scripts()
            scripts = ctx.env.config_dir / "nyxuri" / "scripts"
            for name in ("session-shell.sh", "shell-action.sh", "action-tools.sh"):
                self.assertTrue((scripts / name).is_file(), name)
            self.assertIn("action-tools.sh", (scripts / "shell-action.sh").read_text(encoding="utf-8"))

    def test_cli_tool_resolves_and_reports_json(self):
        from nyxuri.cli import _cmd_tool

        with TempEnv() as ctx:
            plugin = ctx.env.data_dir / "plugins" / "orbit-translate"
            _write_manifest(
                plugin,
                "orbit-translate",
                '[[tools]]\nid = "orbit-translate"\naction = "translate"\nentry = "tools/run.py"\n',
            )
            tool = plugin / "tools" / "run.py"
            _write_exec(tool, "#!/bin/sh\n")
            _write_state(ctx.home, {"orbit-translate": {"state": "enabled"}})
            stdout = io.StringIO()
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}), \
                    contextlib.redirect_stdout(stdout):
                code = _cmd_tool(["translate"])
            self.assertEqual(code, 0)
            self.assertEqual(stdout.getvalue().strip(), str(tool))
            stdout = io.StringIO()
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}), \
                    contextlib.redirect_stdout(stdout):
                code = _cmd_tool(["--json", "translate"])
            self.assertEqual(code, 0)
            payload = json.loads(stdout.getvalue())
            self.assertEqual(payload["action"], "translate")
            self.assertEqual(payload["source"], "manifest")
            self.assertEqual(payload["path"], str(tool))
            stderr = io.StringIO()
            with patch.dict(os.environ, {"PATH": str(_empty_bin(ctx.home))}), \
                    contextlib.redirect_stderr(stderr):
                code = _cmd_tool(["launcher"])
            self.assertEqual(code, 1)
            self.assertIn("Launcher tool not found or disabled.", stderr.getvalue())
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                code = _cmd_tool(["teleport"])
            self.assertEqual(code, 2)
            self.assertIn("Unknown tool action: teleport", stderr.getvalue())


class ActionToolHostContractTest(unittest.TestCase):
    def test_install_contract_rejects_launcher_but_accepts_translate(self):
        from nyxuri.deploy import sources

        def upstream(home: Path, plugin_id: str, action: str) -> Path:
            root = home / plugin_id
            root.mkdir()
            (root / "manifest.toml").write_text(
                f'schemaVersion = 1\nid = "{plugin_id}"\nkinds = ["config"]\n\n'
                '[[tools]]\n'
                f'id = "{plugin_id}-tool"\n'
                f'action = "{action}"\n'
                'entry = "run.py"\n',
                encoding="utf-8",
            )
            _write_exec(root / "run.py", "#!/bin/sh\n")
            return root

        with TempEnv() as ctx:
            rejected = upstream(ctx.home, "probe-launcher", "launcher")
            with self.assertRaisesRegex(
                ValueError,
                "host contract conflict: tool action 'launcher' conflicts with existing tool owner 'noctalia'",
            ):
                sources.add(str(rejected))
            accepted = upstream(ctx.home, "orbit-translate", "translate")
            result = sources.add(str(accepted))
            self.assertEqual(result["id"], "orbit-translate")
            self.assertIn("orbit-translate", sources.catalog.plugin_ids())


if __name__ == "__main__":
    unittest.main()
