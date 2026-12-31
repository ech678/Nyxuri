"""Unit tests for tests.check diff router and Antigravity lifecycle hooks."""

from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from tests import check


class TestPlanCommands(unittest.TestCase):
    def test_notes_require_no_checks(self):
        self.assertEqual(check.plan_commands(["notes/scratch.md"]), [])

    def test_deploy_and_forms_routing(self):
        cmds = check.plan_commands(["nyxuri/deploy/forms.py"])
        self.assertIn(["python3", "-m", "compileall", "-q", "nyxuri"], cmds)
        unit = next(c for c in cmds if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/deploy/test_deploy.py", unit)
        self.assertIn("tests/test_plugin_model.py", unit)
        self.assertIn("tests/deploy/test_transaction.py", unit)
        self.assertIn("tests/deploy/test_forms.py", unit)
        manifest_cmds = check.plan_commands(["nyxuri/deploy/manifest.py"])
        manifest_unit = next(c for c in manifest_cmds if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/deploy/test_manifest.py", manifest_unit)
        self.assertIn("tests/test_architecture.py", manifest_unit)

    def test_system_routing_uses_split_suites(self):
        cmds = check.plan_commands(["nyxuri/system/pkg.py"])
        unit = next(c for c in cmds if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/system/test_pkg.py", unit)
        self.assertIn("tests/system/test_deps.py", unit)
        self.assertIn("tests/system/test_network.py", unit)
        self.assertIn("tests/system/test_auto_yes.py", unit)
        self.assertNotIn("tests/packaging/test_packaging.py", unit)
        self.assertNotIn("tests/system/test_doctor.py", unit)
        self.assertNotIn("tests/system/test_theme_sync.py", unit)
        self.assertNotIn("tests/system/test_shell_theme_handoff.py", unit)

    def test_host_routing_uses_moved_module_suites(self):
        shell_cmds = check.plan_commands(["nyxuri/host/shell.py"])
        shell_unit = next(c for c in shell_cmds if c[:3] == ["python3", "-m", "unittest"])
        for target in (
            "tests/shell/runtime/test_shell.py",
            "tests/shell/runtime/test_shell_switcher.py",
            "tests/shell/arch/test_shell_architecture.py",
            "tests/system/test_doctor.py",
            "tests/deploy/test_shell_units.py",
        ):
            self.assertIn(target, shell_unit)
        theme_unit = next(
            c for c in check.plan_commands(["nyxuri/host/theme.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/system/test_theme_sync.py", theme_unit)
        backup_unit = next(
            c for c in check.plan_commands(["nyxuri/host/backup.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/state/test_backup.py", backup_unit)
        workflows_unit = next(
            c for c in check.plan_commands(["nyxuri/host/workflows.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/test_cli.py", workflows_unit)
        self.assertIn("tests/deploy/test_update_to.py", workflows_unit)
        self.assertIn("tests/test_architecture.py", workflows_unit)
        shell_config_unit = next(
            c for c in check.plan_commands(["nyxuri/system/shell_config.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/shell/runtime/test_config_stores.py", shell_config_unit)
        self.assertNotIn("tests/system/test_shell_theme_handoff.py", shell_config_unit)

    def test_shell_fast_vs_full(self):
        fast_cmds = check.plan_commands(["shell/shell.qml"], fast=True)
        self.assertEqual(
            fast_cmds,
            [
                [
                    "python3",
                    "-m",
                    "unittest",
                    "tests/shell/arch/test_shell_architecture.py",
                    "tests/shell/plugins/test_plugin_manifests.py",
                    "tests/shell/plugins/test_plugin_decoupling.py",
                    "tests/shell/plugins/test_extensibility_contracts.py",
                    "tests/shell/plugins/test_host_contract.py",
                    "tests/shell/compositors/test_compositor_session_policy.py",
                    "tests/shell/runtime/test_sidebar_policy.py",
                    "tests/shell/runtime/test_startup_perf.py",
                    "tests/shell/arch/test_lifecycle_audit.py",
                    "tests/shell/arch/test_qml_structure.py",
                    "tests/shell/ui/test_m3e_design_gates.py",
                    "tests/shell/ui/test_m3e_controls.py",
                    "tests/shell/ui/test_m3e_motion.py",
                    "tests/shell/ui/test_type_scale.py",
                    "tests/shell/weather/test_weather_scroll_chrome.py",
                    "tests/shell/sidebars/test_sidebar_scroll_chrome.py",
                    "tests/shell/bar/test_bar_ui_radius_contracts.py",
                    "tests/shell/ui/test_rounded_viewport_masks.py",
                    "tests/shell/ui/test_file_picker_chrome.py",
                    "tests/shell/clipboard/test_clipboard_viewport_masks.py",
                ]
            ],
        )
        full_cmds = check.plan_commands(["shell/shell.qml"], fast=False)
        self.assertEqual(
            full_cmds,
            [["python3", "-m", "unittest", "discover", "-s", "tests/shell", "-t", ".", "-q"]],
        )

    def test_shell_test_changes_route_to_shell_suite(self):
        full_cmds = check.plan_commands(["tests/shell/bar/test_bar_model.py"])
        self.assertEqual(
            full_cmds,
            [["python3", "-m", "unittest", "discover", "-s", "tests/shell", "-t", ".", "-q"]],
        )
        fast_cmds = check.plan_commands(["tests/shell/bar/test_bar_model.py"], fast=True)
        self.assertEqual(fast_cmds, [["python3", "-m", "unittest", *check._SHELL_FAST_TESTS]])

    def test_live_docs_agents_and_packaging(self):
        cmds = check.plan_commands(
            [".agents/hooks.json", "llms-wiki/overview.md", "packaging/PKGBUILD"]
        )
        self.assertEqual(len(cmds), 1)
        self.assertIn("tests/test_ai_specs.py", cmds[0])
        self.assertIn("tests/packaging/test_packaging.py", cmds[0])

    def test_cli_and_test_self_routing(self):
        cli_cmds = check.plan_commands(["nyxuri/cli.py"])
        self.assertNotIn(
            ["python3", "-m", "unittest", "discover", "-s", "tests/tui", "-t", ".", "-q"], cli_cmds
        )
        self.assertTrue(any("tests/test_architecture.py" in c for c in cli_cmds))
        cli_unit = next(c for c in cli_cmds if c[:3] == ["python3", "-m", "unittest"])
        for target in (
            "tests/test_cli.py",
            "tests/test_ai_specs.py",
            *check._SHELL_CLI_OPS_TESTS,
            *check._TUI_FAST_TESTS,
            *check._TUI_CLI_CONTRACT_TESTS,
        ):
            self.assertIn(target, cli_unit)
        self_cmds = check.plan_commands(["tests/deploy/test_manifest.py"])
        self.assertEqual(self_cmds, [["python3", "-m", "unittest", "tests/deploy/test_manifest.py"]])

    def test_shared_helper_and_tui_fast_routing(self):
        claim_unit = next(
            c for c in check.plan_commands(["nyxuri/deploy/claim_utils.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/deploy/test_host_contract.py", claim_unit)
        self.assertIn("tests/deploy/test_repos.py", claim_unit)

        source_unit = next(
            c for c in check.plan_commands(["nyxuri/deploy/source_utils.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        for target in (
            "tests/deploy/test_sources.py",
            "tests/deploy/test_repos.py",
            "tests/deploy/test_timeout_degrade.py",
            "tests/tui/test_upgrade_probe.py",
        ):
            self.assertIn(target, source_unit)

        templates_unit = next(
            c for c in check.plan_commands(["nyxuri/deploy/templates.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        for target in (
            "tests/deploy/test_forms.py",
            "tests/deploy/test_mango_adaptation.py",
            "tests/deploy/test_hardware.py",
        ):
            self.assertIn(target, templates_unit)

        self.assertEqual(
            check.plan_commands(["nyxuri/tui/flows/upgrade.py"]),
            [
                ["python3", "-m", "compileall", "-q", "nyxuri"],
                [
                    "python3",
                    "-m",
                    "unittest",
                    "tests/test_architecture.py",
                    "tests/tui/test_upgrade_probe.py",
                ],
            ],
        )
        self.assertEqual(
            check.plan_commands(["nyxuri/tui/flows/ops.py"]),
            [
                ["python3", "-m", "compileall", "-q", "nyxuri"],
                [
                    "python3",
                    "-m",
                    "unittest",
                    "tests/test_architecture.py",
                    "tests/tui/test_shell_menu.py",
                ],
            ],
        )

    def test_ops_clean_and_utils_routing(self):
        ops_cmds = check.plan_commands(["nyxuri/ops.py"])
        ops_unit = next(c for c in ops_cmds if c[:3] == ["python3", "-m", "unittest"])
        for target in (
            "tests/test_architecture.py",
            "tests/test_cli.py",
            *check._SHELL_CLI_OPS_TESTS,
            *check._TUI_FAST_TESTS,
            *check._TUI_CLI_CONTRACT_TESTS,
            "tests/system/test_transparency_r7.py",
        ):
            self.assertIn(target, ops_unit)
        self.assertNotIn(
            ["python3", "-m", "unittest", "discover", "-s", "tests/tui", "-t", ".", "-q"], ops_cmds
        )
        clean_unit = next(
            c for c in check.plan_commands(["nyxuri/system/clean.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        for target in (
            "tests/system/test_config_scripts.py",
            "tests/system/test_text_width.py",
            *check._TUI_CLEAN_TESTS,
        ):
            self.assertIn(target, clean_unit)
        self.assertNotIn("tests/tui/test_tui.py", clean_unit)
        utils_unit = next(
            c for c in check.plan_commands(["tests/utils.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/test_cli.py", utils_unit)
        self.assertIn("tests/deploy/test_deploy.py", utils_unit)
        self.assertIn("tests/system/test_env_reset.py", utils_unit)

    def test_transparency_plugin_and_bootstrap_routes(self):
        for path in (
            "nyxuri/ops.py",
            "nyxuri/cli.py",
            "nyxuri/host/shell.py",
            "nyxuri/host/theme.py",
            "nyxuri/host/doctor.py",
            "nyxuri/host/tools.py",
        ):
            commands = check.plan_commands([path])
            unit = next(c for c in commands if c[:3] == ["python3", "-m", "unittest"])
            self.assertIn("tests/system/test_transparency_r7.py", unit, path)
        tool_unit = next(
            c for c in check.plan_commands(["nyxuri/host/tools.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/system/test_action_tools.py", tool_unit)
        plugin_commands = check.plan_commands(["plugins/fcitx5-rime/config.fish"])
        plugin_unit = next(c for c in plugin_commands if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/system/test_fcitx.py", plugin_unit)
        self.assertTrue(any("tests/plugins" in c for c in plugin_commands))
        entry_unit = next(
            c for c in check.plan_commands(["install.sh"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/deploy/test_entrypoint_guard.py", entry_unit)
        self.assertIn("tests/deploy/test_install_bootstrap.py", entry_unit)
        for path in ("nyxuri/system/env.py", "nyxuri/cli.py", "nyxuri/host/workflows.py", "nyxuri/host/backup.py"):
            unit = next(
                c for c in check.plan_commands([path])
                if c[:3] == ["python3", "-m", "unittest"]
            )
            self.assertIn("tests/system/test_startup_transparency.py", unit, path)
        main_commands = check.plan_commands(["nyxuri/tui/__main__.py"])
        main_unit = next(c for c in main_commands if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/system/test_startup_transparency.py", main_unit)
        self.assertFalse(any("discover" in c and "tests/tui" in c for c in main_commands))

    def test_steps_and_sources_routes_include_transparency_tests(self):
        for path in ("nyxuri/system/steps.py", "nyxuri/deploy/engine.py", "nyxuri/deploy/sources.py"):
            unit = next(
                c for c in check.plan_commands([path])
                if c[:3] == ["python3", "-m", "unittest"]
            )
            self.assertIn("tests/system/test_steps.py", unit, path)
            self.assertIn("tests/test_cli.py", unit, path)
        backup_unit = next(
            c for c in check.plan_commands(["nyxuri/host/backup.py"])
            if c[:3] == ["python3", "-m", "unittest"]
        )
        self.assertIn("tests/test_cli.py", backup_unit)

    def test_other_tui_changes_keep_full_suite(self):
        for path in ("nyxuri/tui/screens.py", "nyxuri/tui/backend.py", "nyxuri/tui/workspace.py"):
            cmds = check.plan_commands([path])
            self.assertIn(
                ["python3", "-m", "unittest", "discover", "-s", "tests/tui", "-t", ".", "-q"], cmds
            )
            unit = next(c for c in cmds if c[:3] == ["python3", "-m", "unittest"])
            self.assertIn("tests/test_architecture.py", unit)

    def test_test_module_and_helper_routing(self):
        self.assertEqual(
            check.plan_commands(["tests/tui/test_tui.py"]),
            [["python3", "-m", "unittest", "tests/tui/test_tui.py"]],
        )
        self.assertEqual(
            check.plan_commands(["tests/deploy/__init__.py"]),
            [["python3", "-m", "unittest", "discover", "-s", "tests/deploy", "-t", ".", "-q"]],
        )
        self.assertEqual(
            check.plan_commands(["tests/tui/__init__.py"]),
            [["python3", "-m", "unittest", "discover", "-s", "tests/tui", "-t", ".", "-q"]],
        )
        self.assertEqual(
            check.plan_commands(["tests/__init__.py"]),
            [["python3", "-m", "unittest", "discover", "-s", "tests", "-t", ".", "-q"]],
        )

    def test_porcelain_parser_handles_renames(self):
        out = " M ROADMAP.md\nR  old/a.py -> nyxuri/cli.py\n?? notes/todo.md\n"
        self.assertEqual(
            check.parse_porcelain_paths(out),
            ["ROADMAP.md", "nyxuri/cli.py", "notes/todo.md"],
        )


class TestHooks(unittest.TestCase):
    def test_pre_tool_blocks_symlink_to_home_config(self):
        res = check.handle_pre_tool(
            {
                "toolCall": {
                    "name": "run_command",
                    "args": {"CommandLine": "ln -sf plugins/niri ~/.config/niri"},
                }
            }
        )
        self.assertEqual(res.get("decision"), "deny")
        self.assertIn("物理隔离", res.get("reason", ""))

    def test_pre_tool_blocks_sudo_nyxuri_and_install(self):
        for cmd in ("sudo python3 -m nyxuri deploy", "sudo ./install.sh"):
            res = check.handle_pre_tool(
                {"toolCall": {"name": "run_command", "args": {"CommandLine": cmd}}}
            )
            self.assertEqual(res.get("decision"), "deny", cmd)

    def test_pre_tool_allows_safe_commands_and_sandbox_symlink(self):
        for cmd in (
            "git status",
            "python3 -m unittest tests/test_ai_specs.py",
            "HOME=$(mktemp -d) ln -s /tmp/a /tmp/b/.config/niri",
        ):
            res = check.handle_pre_tool(
                {"toolCall": {"name": "run_command", "args": {"CommandLine": cmd}}}
            )
            self.assertEqual(res, {}, cmd)

    def test_session_start_outputs_protojson_and_saves_baseline(self):
        with tempfile.TemporaryDirectory() as tmp:
            art = Path(tmp) / "art"
            res = check.handle_session_start(
                {"conversationId": "c1", "artifactDirectoryPath": str(art)},
                repo_root=check.REPO_ROOT,
            )
            steps = res["injectSteps"]
            self.assertIsInstance(steps, list)
            msg = steps[0]["systemMessage"]["systemMessage"]
            self.assertIn("[Nyxuri Harness]", msg)
            state_path = art / "scratch" / check.STATE_FILENAME
            self.assertTrue(state_path.is_file())
            saved = json.loads(state_path.read_text(encoding="utf-8"))
            self.assertIn("c1", saved)

    def test_stop_guards_and_backpressure(self):
        with tempfile.TemporaryDirectory() as tmp:
            art = Path(tmp) / "art"
            state_path = art / "scratch" / check.STATE_FILENAME
            state_path.parent.mkdir(parents=True)
            state_path.write_text(json.dumps({"c1": "fp-old"}), encoding="utf-8")

            base_payload = {
                "conversationId": "c1",
                "artifactDirectoryPath": str(art),
                "terminationReason": "NO_TOOL_CALL",
                "continuationActive": False,
            }

            # 1. continuationActive=True -> allow stop (no loop)
            self.assertEqual(
                check.handle_stop(
                    {**base_payload, "continuationActive": True},
                    fingerprint="fp-new",
                    changed_paths=["ROADMAP.md"],
                ),
                {},
            )

            # 2. Non-normal termination -> allow stop
            self.assertEqual(
                check.handle_stop(
                    {**base_payload, "terminationReason": "USER_CANCELED"},
                    fingerprint="fp-new",
                    changed_paths=["ROADMAP.md"],
                ),
                {},
            )

            # 3. Unchanged fingerprint (pure Q&A) -> allow stop
            called = []
            self.assertEqual(
                check.handle_stop(
                    base_payload,
                    fingerprint="fp-old",
                    changed_paths=["ROADMAP.md"],
                    runner=lambda cmds, root, t: called.append(cmds) or (True, ""),
                ),
                {},
            )
            self.assertEqual(called, [])

            # 4. Failure triggers continue with diagnostic reason
            res_fail = check.handle_stop(
                base_payload,
                fingerprint="fp-new",
                changed_paths=["ROADMAP.md"],
                runner=lambda cmds, root, t: (False, "FAILED (1): test_ai_specs"),
            )
            self.assertEqual(res_fail["decision"], "continue")
            self.assertIn("FAILED (1): test_ai_specs", res_fail["reason"])

            # 5. Success allows stop and updates fingerprint
            res_ok = check.handle_stop(
                base_payload,
                fingerprint="fp-new",
                changed_paths=["ROADMAP.md"],
                runner=lambda cmds, root, t: (True, ""),
            )
            self.assertEqual(res_ok, {})
            updated = json.loads(state_path.read_text(encoding="utf-8"))
            self.assertEqual(updated["c1"], "fp-new")


if __name__ == "__main__":
    unittest.main()
