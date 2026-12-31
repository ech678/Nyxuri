#!/usr/bin/env python3
"""Diff-based targeted test router and Antigravity lifecycle hook runner.

Pure Python 3.11+ stdlib (zero pip dependencies). Run from repo root:
    python3 -m tests.check [--staged | --base REF] [--dry-run] [--fast]
    python3 -m tests.check --hook-session-start | --hook-pre-tool | --hook-stop
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Callable, Iterable

REPO_ROOT = Path(__file__).resolve().parent.parent
STATE_FILENAME = ".check_stop_state.json"
MAX_REASON_CHARS = 1500
MAX_HOOK_CMD_TIMEOUT = 20

_SHELL_FAST_TESTS = (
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
)

_TUI_FAST_TESTS = (
    "tests/tui/test_shell_menu.py",
    "tests/tui/test_upgrade_probe.py",
)

_TUI_CLI_CONTRACT_TESTS = (
    "tests.tui.test_tui.TestTextualIsolation",
    "tests.tui.test_tui.TestFlow.test_every_cli_verb_has_a_tui_entry",
    "tests.tui.test_tui.TestFlow.test_cli_confirm_remove_formats_plugin_name",
)

_SHELL_CLI_OPS_TESTS = (
    "tests.shell.runtime.test_shell.TestOpsShellService",
    "tests.shell.runtime.test_shell.TestT4ShellDiagnosticsAndFailureFeedback",
    "tests.shell.runtime.test_shell.TestShellManagement.test_cmd_shell_get",
    "tests.shell.runtime.test_shell.TestShellManagement.test_cmd_shell_set",
    "tests.shell.runtime.test_shell.TestShellManagement.test_cmd_shell_switch",
    "tests.shell.runtime.test_shell.TestShellManagement.test_cmd_shell_status",
)

_TUI_CLEAN_TESTS = (
    "tests.tui.test_tui.TestFlow.test_system_clean_empty_selection_never_opens_task_screen",
    "tests.tui.test_tui.TestFlow.test_subpanes_borderless_centered_and_optically_aligned",
    "tests.tui.test_tui.TestFlow.test_system_top_headers_clean_blank_zero_and_snap_empty_footer",
)

_LN_SYMLINK_RE = re.compile(r"\bln\s+(?:-[a-zA-Z]*s[a-zA-Z]*\b|--symbolic\b)")
_CONFIG_TARGET_RE = re.compile(r"(?:~|\$HOME|\$\{HOME\})/\.config(?:/|\b)")
_SANDBOX_RE = re.compile(r"\bmktemp\b|/tmp/")
_SUDO_NYXURI_RE = re.compile(
    r"\bsudo\b[^\n;|&]*(?:\bpython3?\s+-m\s+nyxuri\b|(?<![/\w-])nyxuri\b|(?<![/\w-])(?:\./)?install\.sh\b)"
)


def _normalize_path(raw: str) -> str:
    p = raw.strip().strip('"').replace("\\", "/")
    if p.startswith("./"):
        p = p[2:]
    return p


def parse_porcelain_paths(output: str) -> list[str]:
    """Parse `git status --porcelain` lines into repo-relative POSIX paths."""
    paths: list[str] = []
    for line in output.splitlines():
        if len(line) < 4:
            continue
        entry = line[3:]
        if " -> " in entry:
            entry = entry.split(" -> ", 1)[1]
        norm = _normalize_path(entry)
        if norm and norm not in paths:
            paths.append(norm)
    return paths


def collect_changed_paths(
    repo_root: Path = REPO_ROOT,
    *,
    staged: bool = False,
    base: str | None = None,
) -> list[str]:
    """Collect changed repo-relative paths from git."""
    if base:
        proc = subprocess.run(
            ["git", "diff", "--name-only", f"{base}...HEAD"],
            cwd=repo_root,
            text=True,
            capture_output=True,
            check=False,
        )
        return [_normalize_path(line) for line in proc.stdout.splitlines() if line.strip()]
    if staged:
        proc = subprocess.run(
            ["git", "diff", "--cached", "--name-only"],
            cwd=repo_root,
            text=True,
            capture_output=True,
            check=False,
        )
        return [_normalize_path(line) for line in proc.stdout.splitlines() if line.strip()]
    proc = subprocess.run(
        ["git", "status", "--porcelain"],
        cwd=repo_root,
        text=True,
        capture_output=True,
        check=False,
    )
    return parse_porcelain_paths(proc.stdout)


def _is_live_doc_or_harness(path: str) -> bool:
    if path in ("AGENTS.md", "shell/AGENTS.md", "ROADMAP.md", "README.md", "README.zh-CN.md"):
        return True
    if path.startswith(".agents/") or path.startswith("humans-wiki/"):
        return True
    if path.startswith("llms-wiki/"):
        return True
    return False


def plan_commands(paths: Iterable[str], *, fast: bool = False) -> list[list[str]]:
    """Map changed repo-relative paths to minimal targeted verification commands."""
    clean = [_normalize_path(p) for p in paths if _normalize_path(p)]
    if not clean:
        return []

    need_compileall = False
    unit_files: list[str] = []
    discover_dirs: list[str] = []

    def add_unit(*files: str) -> None:
        for f in files:
            if f not in unit_files:
                unit_files.append(f)

    def add_discover(directory: str) -> None:
        if directory not in discover_dirs:
            discover_dirs.append(directory)

    for path in clean:
        if path.startswith("notes/"):
            continue

        if path in ("install.sh", "nyxuri/launcher.sh", "nyxuri/__main__.py"):
            add_unit("tests/deploy/test_entrypoint_guard.py", "tests/deploy/test_install_bootstrap.py")
            continue

        if path.startswith("nyxuri/") and path.endswith(".py"):
            need_compileall = True
            add_unit("tests/test_architecture.py")

        if path.startswith("nyxuri/deploy/") or path.startswith("plugins/"):
            add_unit(
                "tests/deploy/test_deploy.py",
                "tests/test_plugin_model.py",
                "tests/deploy/test_transaction.py",
            )
            if path.startswith("plugins/"):
                add_discover("tests/plugins")
                if path.startswith("plugins/fcitx5-rime/"):
                    add_unit("tests/system/test_fcitx.py")
                elif path.startswith("plugins/greeter/"):
                    add_unit("tests/system/test_greeter.py")
                elif path.startswith("plugins/niri/"):
                    add_unit("tests/system/test_scratch_toggle_expansion.py")
            if path == "nyxuri/deploy/forms.py":
                add_unit("tests/deploy/test_forms.py")
            if path in ("nyxuri/deploy/manifest.py", "nyxuri/deploy/roots.py"):
                add_unit("tests/deploy/test_manifest.py", "tests/deploy/test_sources.py")
            if path == "nyxuri/deploy/host_contract.py":
                add_unit(
                    "tests/deploy/test_host_contract.py",
                    "tests/deploy/test_sources.py",
                    "tests/shell/plugins/test_host_contract.py",
                )
            if path == "nyxuri/deploy/claim_utils.py":
                add_unit(
                    "tests/deploy/test_host_contract.py",
                    "tests/deploy/test_repos.py",
                )
            if path == "nyxuri/deploy/sources.py":
                add_unit(
                    "tests/deploy/test_sources.py",
                    "tests/deploy/test_repos.py",
                    "tests/test_cli.py",
                    "tests/system/test_steps.py",
                )
            if path == "nyxuri/deploy/repos.py":
                add_unit("tests/deploy/test_repos.py", "tests/deploy/test_sources.py")
            if path == "nyxuri/deploy/source_utils.py":
                add_unit(
                    "tests/deploy/test_sources.py",
                    "tests/deploy/test_repos.py",
                    "tests/deploy/test_timeout_degrade.py",
                    "tests/tui/test_upgrade_probe.py",
                )
            if path == "nyxuri/deploy/templates.py":
                add_unit(
                    "tests/deploy/test_forms.py",
                    "tests/deploy/test_mango_adaptation.py",
                    "tests/deploy/test_hardware.py",
                )
            if path == "nyxuri/deploy/engine.py":
                add_unit(
                    "tests/deploy/test_shell_units.py",
                    "tests/deploy/test_forms.py",
                    "tests/test_cli.py",
                    "tests/system/test_steps.py",
                )
            if path == "nyxuri/deploy/atomic.py":
                add_unit(
                    "tests/deploy/test_hardware.py",
                    "tests/deploy/test_shell_units.py",
                    "tests/deploy/test_mango_adaptation.py",
                )
        elif path.startswith("nyxuri/host/"):
            if path in ("nyxuri/host/shell.py", "nyxuri/host/shell_paths.py"):
                add_unit(
                    "tests/system/test_doctor.py",
                    "tests/system/test_shell_theme_handoff.py",
                    "tests/deploy/test_shell_units.py",
                    "tests/deploy/test_pr160_robustness.py",
                    "tests/deploy/test_gateway_scripts.py",
                    "tests/shell/runtime/test_shell.py",
                    "tests/shell/runtime/test_shell_switcher.py",
                    "tests/shell/arch/test_shell_architecture.py",
                    "tests/tui/test_shell_menu.py",
                    "tests/shell/compositors/test_compositor_plugins.py",
                    "tests/system/test_transparency_r7.py",
                )
            elif path == "nyxuri/host/theme.py":
                add_unit(
                    "tests/system/test_theme_engine.py",
                    "tests/system/test_theme_sync.py",
                    "tests/system/test_shell_theme_handoff.py",
                    "tests/deploy/test_mango_adaptation.py",
                    "tests/system/test_transparency_r7.py",
                )
            elif path == "nyxuri/host/doctor.py":
                add_unit(
                    "tests/system/test_doctor.py",
                    "tests/system/test_orbit_translate_pipeline.py",
                    "tests/deploy/test_hardware.py",
                    "tests/deploy/test_timeout_degrade.py",
                    "tests/deploy/test_mango_adaptation.py",
                    "tests/deploy/test_shell_units.py",
                    "tests/system/test_transparency_r7.py",
                )
            elif path == "nyxuri/host/tools.py":
                add_unit(
                    "tests/system/test_action_tools.py",
                    "tests/system/test_transparency_r7.py",
                )
            elif path == "nyxuri/host/backup.py":
                add_unit(
                    "tests/state/test_backup.py",
                    "tests/state/test_uninstall.py",
                    "tests/system/test_auto_yes.py",
                    "tests/deploy/test_system_mode.py",
                    "tests/test_cli.py",
                    "tests/system/test_transparency_r7.py",
                    "tests/system/test_startup_transparency.py",
                )
            elif path == "nyxuri/host/uninstall.py":
                add_unit(
                    "tests/state/test_uninstall.py",
                    "tests/state/test_backup.py",
                    "tests/system/test_auto_yes.py",
                    "tests/deploy/test_system_mode.py",
                    "tests/deploy/test_transaction.py",
                )
            elif path == "nyxuri/host/workflows.py":
                add_unit(
                    "tests/test_cli.py",
                    "tests/test_ai_specs.py",
                    "tests/deploy/test_update_to.py",
                    "tests/deploy/test_transaction.py",
                    "tests/deploy/test_deploy.py",
                    "tests/deploy/test_mango_adaptation.py",
                    "tests/system/test_startup_transparency.py",
                )
            elif path == "nyxuri/host/plugin_packages.py":
                add_unit(
                    "tests/system/test_deps.py",
                    "tests/deploy/test_transaction.py",
                    "tests/test_cli.py",
                )
            else:
                add_unit(
                    "tests/deploy/test_deploy.py",
                    "tests/state/test_backup.py",
                    "tests/test_cli.py",
                )
        elif path.startswith("nyxuri/state/"):
            add_discover("tests/state")
            add_unit("tests/deploy/test_transaction.py")
        elif path.startswith("nyxuri/system/"):
            add_unit(
                "tests/system/test_pkg.py",
                "tests/system/test_deps.py",
                "tests/system/test_network.py",
                "tests/system/test_auto_yes.py",
            )
            if path == "nyxuri/system/i18n.py":
                add_unit("tests/test_i18n.py")
                add_unit("tests/shell/runtime/test_i18n_catalog.py")
            if path == "nyxuri/system/compositors.py":
                add_unit(
                    "tests/shell/compositors/test_compositor_plugins.py",
                    "tests/deploy/test_mango_adaptation.py",
                )
            if path == "nyxuri/system/shell_config.py":
                add_unit("tests/shell/runtime/test_config_stores.py")
            if path == "nyxuri/system/clean.py":
                add_unit(
                    "tests/system/test_config_scripts.py",
                    "tests/system/test_text_width.py",
                    *_TUI_CLEAN_TESTS,
                )
            if path == "nyxuri/system/width.py":
                add_unit("tests/system/test_text_width.py")
            if path == "nyxuri/system/env.py":
                add_unit(
                    "tests/test_lock.py",
                    "tests/test_cli.py",
                    "tests/system/test_env_reset.py",
                    "tests/system/test_startup_transparency.py",
                )
            if path == "nyxuri/system/steps.py":
                add_unit("tests/system/test_steps.py", "tests/test_cli.py")
        elif path == "nyxuri/ops.py":
            add_unit(
                "tests/test_cli.py",
                *_SHELL_CLI_OPS_TESTS,
                *_TUI_FAST_TESTS,
                *_TUI_CLI_CONTRACT_TESTS,
                "tests/system/test_transparency_r7.py",
            )
        elif path == "nyxuri/cli.py":
            add_unit(
                "tests/test_cli.py",
                "tests/test_ai_specs.py",
                *_SHELL_CLI_OPS_TESTS,
                *_TUI_FAST_TESTS,
                *_TUI_CLI_CONTRACT_TESTS,
                "tests/system/test_transparency_r7.py",
                "tests/system/test_startup_transparency.py",
            )
        elif path.startswith("nyxuri/tui/"):
            if path == "nyxuri/tui/flows/upgrade.py":
                add_unit("tests/tui/test_upgrade_probe.py")
            elif path == "nyxuri/tui/flows/ops.py":
                add_unit("tests/tui/test_shell_menu.py")
            elif path == "nyxuri/tui/__main__.py":
                add_unit(
                    "tests/system/test_startup_transparency.py",
                    "tests/test_cli.py",
                )
            else:
                add_discover("tests/tui")
        elif path == "nyxuri/translations.toml":
            add_unit("tests/test_i18n.py", "tests/test_ai_specs.py")
        elif path.startswith("shell/"):
            if path.startswith("shell/scripts/dev/probe-thirdparty"):
                add_unit(
                    "tests/shell/runtime/test_thirdparty_plugin_runtime.py",
                    "tests/shell/plugins/test_extensibility_contracts.py",
                )
            if fast:
                add_unit(*_SHELL_FAST_TESTS)
            else:
                add_discover("tests/shell")
        elif path.startswith("tests/shell/"):
            if fast:
                add_unit(*_SHELL_FAST_TESTS)
            else:
                add_discover("tests/shell")
        elif path.startswith("packaging/"):
            add_unit("tests/packaging/test_packaging.py")
        elif _is_live_doc_or_harness(path):
            add_unit("tests/test_ai_specs.py")
        elif path in ("tests/check.py", "tests/test_check.py"):
            add_unit("tests/test_check.py")
        elif path == "tests/test_ai_specs.py":
            add_unit("tests/test_ai_specs.py")
        elif path == "tests/utils.py":
            add_unit(
                "tests/test_architecture.py",
                "tests/test_cli.py",
                "tests/deploy/test_deploy.py",
                "tests/shell/runtime/test_shell.py",
                "tests/system/test_env_reset.py",
                "tests/tui/test_shell_menu.py",
            )
        elif path.startswith("tests/") and path.endswith(".py"):
            if path.rsplit("/", 1)[-1].startswith("test_"):
                add_unit(path)
            else:
                add_discover(path.rsplit("/", 1)[0])

    commands: list[list[str]] = []
    if need_compileall:
        commands.append(["python3", "-m", "compileall", "-q", "nyxuri"])

    # Drop individual unit files already covered by a discovered directory.
    filtered_units = [
        f for f in unit_files if not any(f.startswith(f"{d}/") for d in discover_dirs)
    ]
    if filtered_units:
        commands.append(["python3", "-m", "unittest", *filtered_units])
    for d in discover_dirs:
        commands.append(["python3", "-m", "unittest", "discover", "-s", d, "-t", ".", "-q"])

    return commands


def compute_diff_fingerprint(repo_root: Path = REPO_ROOT) -> str:
    """Compute a sha256 fingerprint of tracked + untracked workspace state."""
    status = subprocess.run(
        ["git", "status", "--porcelain"],
        cwd=repo_root,
        capture_output=True,
        check=False,
    ).stdout
    diff = subprocess.run(
        ["git", "diff", "HEAD"],
        cwd=repo_root,
        capture_output=True,
        check=False,
    ).stdout
    h = hashlib.sha256()
    h.update(status)
    h.update(b"\0")
    h.update(diff)
    return h.hexdigest()


def _state_file(payload: dict) -> Path | None:
    art_dir = payload.get("artifactDirectoryPath")
    if not art_dir:
        return None
    return Path(art_dir) / "scratch" / STATE_FILENAME


def _load_state(path: Path | None) -> dict:
    if path is None or not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_state(path: Path | None, state: dict) -> None:
    if path is None:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(state), encoding="utf-8")


def _extract_roadmap_wip(repo_root: Path) -> list[str]:
    roadmap = repo_root / "ROADMAP.md"
    if not roadmap.is_file():
        return []
    lines = roadmap.read_text(encoding="utf-8").splitlines()
    in_wip = False
    items: list[str] = []
    for line in lines:
        if line.startswith("## "):
            in_wip = line.strip() == "## 进行中"
            continue
        if not in_wip:
            continue
        if line.startswith("### "):
            items.append(line[4:].strip())
        elif line.strip().startswith("- [ ]"):
            items.append(f"  {line.strip()}")
    return items[:12]


def handle_session_start(payload: dict, repo_root: Path = REPO_ROOT) -> dict:
    """Build SessionStart summary and snapshot baseline diff fingerprint."""
    conv_id = payload.get("conversationId") or "default"
    sfile = _state_file(payload)
    state = _load_state(sfile)
    state[conv_id] = compute_diff_fingerprint(repo_root)
    _save_state(sfile, state)

    status_out = subprocess.run(
        ["git", "status", "-s"],
        cwd=repo_root,
        text=True,
        capture_output=True,
        check=False,
    ).stdout
    status_lines = [ln for ln in status_out.splitlines() if ln.strip()]
    wip_lines = _extract_roadmap_wip(repo_root)

    parts = ["[Nyxuri Harness]"]
    if status_lines:
        parts.append("git status:")
        parts.extend(f"  {ln}" for ln in status_lines[:8])
        if len(status_lines) > 8:
            parts.append(f"  ... (+{len(status_lines) - 8} more)")
    else:
        parts.append("git status: clean")
    if wip_lines:
        parts.append("ROADMAP 进行中:")
        parts.extend(f"  {ln}" for ln in wip_lines)

    return {"injectSteps": [{"systemMessage": {"systemMessage": "\n".join(parts)}}]}


def handle_pre_tool(payload: dict) -> dict:
    """Block hard architectural/safety violations in run_command calls."""
    tool_call = payload.get("toolCall") or {}
    if tool_call.get("name") != "run_command":
        return {}
    args = tool_call.get("args") or {}
    cmd = str(args.get("CommandLine") or "")
    if not cmd:
        return {}

    if (
        _LN_SYMLINK_RE.search(cmd)
        and _CONFIG_TARGET_RE.search(cmd)
        and not _SANDBOX_RE.search(cmd)
    ):
        return {
            "decision": "deny",
            "reason": "违反物理隔离不变量：禁止用 ln -s 将配置软链进 ~/.config/，请走 atomic_replace_item 原子复制。",
        }

    if _SUDO_NYXURI_RE.search(cmd):
        return {
            "decision": "deny",
            "reason": "违反权限防御不变量：禁止以 root/sudo 直接运行 nyxuri 或 install.sh。",
        }

    return {}


def _run_command_list(
    commands: list[list[str]],
    repo_root: Path,
    timeout: int,
) -> tuple[bool, str]:
    for cmd in commands:
        try:
            proc = subprocess.run(
                cmd,
                cwd=repo_root,
                text=True,
                capture_output=True,
                timeout=timeout,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return False, f"TIMEOUT ({timeout}s): {' '.join(cmd)}"
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout or "").strip()
            msg = f"FAILED ({proc.returncode}): {' '.join(cmd)}"
            if detail:
                msg = f"{msg}\n{detail}"
            return False, msg
    return True, ""


def handle_stop(
    payload: dict,
    repo_root: Path = REPO_ROOT,
    *,
    runner: Callable[[list[list[str]], Path, int], tuple[bool, str]] = _run_command_list,
    changed_paths: list[str] | None = None,
    fingerprint: str | None = None,
) -> dict:
    """Run fast diff-routed checks on Stop when workspace changed since baseline."""
    if payload.get("terminationReason") != "NO_TOOL_CALL":
        return {}
    if payload.get("continuationActive"):
        return {}

    conv_id = payload.get("conversationId") or "default"
    sfile = _state_file(payload)
    state = _load_state(sfile)
    current_fp = fingerprint if fingerprint is not None else compute_diff_fingerprint(repo_root)
    if state.get(conv_id) == current_fp:
        return {}

    paths = changed_paths if changed_paths is not None else collect_changed_paths(repo_root)
    commands = plan_commands(paths, fast=True)
    if not commands:
        state[conv_id] = current_fp
        _save_state(sfile, state)
        return {}

    ok, output = runner(commands, repo_root, MAX_HOOK_CMD_TIMEOUT)
    if ok:
        state[conv_id] = current_fp
        _save_state(sfile, state)
        return {}

    reason = f"自动背压门禁未通过，请修复后再交付：\n{output}"
    if len(reason) > MAX_REASON_CHARS:
        reason = reason[: MAX_REASON_CHARS - 12] + "\n...(已截断)"
    return {"decision": "continue", "reason": reason}


def _read_stdin_json() -> dict:
    raw = sys.stdin.read().strip()
    if not raw:
        return {}
    data = json.loads(raw)
    return data if isinstance(data, dict) else {}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Nyxuri diff-routed check & hook runner")
    parser.add_argument("--staged", action="store_true", help="Check staged files")
    parser.add_argument("--base", help="Compare against git ref (<base>...HEAD)")
    parser.add_argument("--dry-run", action="store_true", help="Print planned commands only")
    parser.add_argument("--fast", action="store_true", help="Use fast subset for shell/")
    parser.add_argument("--files", nargs="*", help="Explicit repo-relative paths")
    parser.add_argument("--hook-session-start", action="store_true")
    parser.add_argument("--hook-pre-tool", action="store_true")
    parser.add_argument("--hook-stop", action="store_true")
    args = parser.parse_args(argv)

    if args.hook_session_start or args.hook_pre_tool or args.hook_stop:
        try:
            payload = _read_stdin_json()
            if args.hook_session_start:
                out = handle_session_start(payload)
            elif args.hook_pre_tool:
                out = handle_pre_tool(payload)
            else:
                out = handle_stop(payload)
        except Exception:
            out = {}
        sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")
        return 0

    if args.files is not None:
        paths = args.files
    else:
        paths = collect_changed_paths(REPO_ROOT, staged=args.staged, base=args.base)

    commands = plan_commands(paths, fast=args.fast)
    if not commands:
        print("No targeted checks needed for current changes.")
        return 0

    for cmd in commands:
        print("$ " + " ".join(cmd))
    if args.dry_run:
        return 0

    for cmd in commands:
        proc = subprocess.run(cmd, cwd=REPO_ROOT, check=False)
        if proc.returncode != 0:
            return proc.returncode
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
