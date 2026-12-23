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

    def test_system_routing_uses_split_suites(self):
        cmds = check.plan_commands(["nyxuri/system/pkg.py"])
        unit = next(c for c in cmds if c[:3] == ["python3", "-m", "unittest"])
        self.assertIn("tests/system/test_pkg.py", unit)
        self.assertIn("tests/system/test_deps.py", unit)
        self.assertIn("tests/system/test_network.py", unit)
        self.assertNotIn("tests/packaging/test_packaging.py", unit)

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
                    "tests/shell/ui/test_m3e_design_gates.py",
                    "tests/shell/ui/test_m3e_controls.py",
                    "tests/shell/ui/test_m3e_motion.py",
                    "tests/shell/ui/test_type_scale.py",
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
