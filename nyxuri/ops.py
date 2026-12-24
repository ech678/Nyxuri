import os
from typing import Dict, List, Optional, Tuple

from nyxuri.deploy import engine
from nyxuri.host import shell as shell_bridge
from nyxuri.state.store import active_shell, custom_shell_bin
from nyxuri.system import pkg
from nyxuri.system.env import ANSI_ESCAPE_RE, Colors
from nyxuri.system.i18n import msg, text

SHELL_EXPERIMENTAL_NOTE_ZH = (
    "[实验性] Nyxuri Shell 仍在积极开发中，界面与功能尚未定型，暂不建议作为主力日常使用。"
)
SHELL_EXPERIMENTAL_NOTE = (
    "[EXPERIMENTAL] Nyxuri Shell is under active development: expect bugs and an "
    "unfinished look. Not recommended for daily use yet."
)


def audit_lines(
    report: Dict[str, str],
    *,
    tui_mode: bool = False,
    color: bool = True,
) -> List[str]:
    if not report:
        return [msg("cli_audit_clean")]
    lines = [msg("cli_audit_header")]
    marks = {
        engine.STATE_SYNCED: (Colors.BOLD_GREEN, "[✓]"),
        engine.STATE_DRIFTED: (Colors.BOLD_YELLOW, "[!]"),
        engine.STATE_GHOST: (Colors.BOLD_RED, "[✗]"),
    }
    for uid in sorted(report):
        tone, mark = marks.get(report[uid], (Colors.DIM, "[•]"))
        if color:
            lines.append(f"  {tone}{mark}{Colors.RESET} {uid:<24}{report[uid]}")
        else:
            lines.append(f"  {mark} {uid:<24}{report[uid]}")
    if engine.STATE_DRIFTED in report.values():
        lines.append(msg("tui_audit_drifted_hint" if tui_mode else "cli_audit_drifted_hint"))
    if engine.STATE_GHOST in report.values():
        lines.append(msg("tui_audit_ghost_hint" if tui_mode else "cli_audit_ghost_hint"))
    if not color:
        lines = [ANSI_ESCAPE_RE.sub("", line) for line in lines]
    return lines


def shell_status_lines(
    snapshot: Dict[str, object],
    *,
    tui_mode: bool = False,
) -> List[str]:
    def _lbl(zh: str, en: str) -> str:
        return text(zh, en) if tui_mode else en

    lines: List[str] = []
    current = snapshot["active"]
    cbin = snapshot["custom_bin"]
    effective_bin = snapshot["effective_bin"]
    running_name = snapshot["running_name"]
    running_pid = snapshot["running_pid"]
    runtime = snapshot["runtime"]
    lines.append(f"{_lbl('当前外壳', 'Active Shell')}: {current}")
    if tui_mode:
        run_desc = f"PID {running_pid}" if running_pid else text("未运行", "not running")
        lines.append(f"{text('运行实例', 'Running Instance')}: {running_name} ({run_desc})")
    else:
        run_desc = f" (PID: {running_pid})" if running_pid else " (not running)"
        lines.append(f"Running Instance: {running_name}{run_desc}")
    if current == "nyxuri-shell" or cbin:
        unset = _lbl("<未设置>", "<unset>")
        lines.append(f"{_lbl('Nyxuri Shell 程序', 'Nyxuri Shell Binary')}: {cbin or effective_bin or unset}")
        if snapshot["bin_ready"]:
            status_val = _lbl("就绪", "Ready")
        else:
            status_val = _lbl("不可执行（将回退到 Noctalia）", "Not executable (will fallback to Noctalia)")
        lines.append(f"{_lbl('Nyxuri Shell 状态', 'Nyxuri Shell Status')}: {status_val}")
    if runtime:
        lines.append(f"{_lbl('启动阶段', 'Startup Stage')}: {runtime.get('stage', 'unknown')}")
        failure_reason = str(runtime.get("failure_reason") or "").strip()
        if failure_reason:
            lines.append(f"{_lbl('启动失败原因', 'Failure Reason')}: {failure_reason}")
        units = runtime.get("units") or {}
        if "loaded" in units and "declared" in units:
            lines.append(f"{_lbl('已装载单元', 'Loaded Units')}: {units['loaded']}/{units['declared']}")
        tripped = runtime.get("tripped_units") or []
        if tripped:
            summary = ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped)
            lines.append(f"{_lbl('熔断单元', 'Tripped Units')}: {summary}")
    elif current == "nyxuri-shell" and running_name == "none":
        tail = snapshot["log_tail"]
        if tail:
            lines.append(f"{_lbl('最近会话日志', 'Last Session Log')} ({snapshot['log_path']}): {tail[-1]}")
    return lines


def audit_report(plugin: Optional[str] = None) -> Tuple[Dict[str, str], Optional[str]]:
    try:
        return engine.audit_plugins(plugin), None
    except KeyError:
        return {}, plugin if plugin is not None else "unknown"


def shell_active() -> str:
    return active_shell()


def shell_running() -> Tuple[str, Optional[int]]:
    return shell_bridge.probe_running_shell()


def shell_snapshot() -> Dict[str, object]:
    current = active_shell()
    cbin = custom_shell_bin()
    effective_bin = shell_bridge.resolve_custom_bin(cbin)
    running_name, running_pid = shell_bridge.probe_running_shell()
    runtime = (
        shell_bridge.probe_nyxuri_shell_runtime(running_pid)
        if running_name == "nyxuri-shell" and running_pid
        else None
    )
    log_path: Optional[str] = None
    log_tail: List[str] = []
    if not runtime and current == "nyxuri-shell" and running_name == "none":
        log_path = str(shell_bridge.shell_log_path("nyxuri-shell"))
        log_tail = shell_bridge.read_shell_log_tail("nyxuri-shell", max_lines=3) or []
    return {
        "active": current,
        "custom_bin": cbin,
        "effective_bin": effective_bin,
        "bin_ready": bool(
            effective_bin
            and os.path.isfile(effective_bin)
            and os.access(effective_bin, os.X_OK)
        ),
        "running_name": running_name,
        "running_pid": running_pid,
        "runtime": runtime,
        "log_path": log_path,
        "log_tail": log_tail,
    }


def shell_switch(target: str, bin_path: Optional[str] = None) -> Tuple[bool, str]:
    return shell_bridge.hot_switch_shell(target, bin_path)


def shell_restart() -> Tuple[bool, str]:
    return shell_bridge.restart_shell()


def missing_shell_packages(*, include_optional: bool = False) -> List[str]:
    return shell_bridge.missing_nyxuri_shell_packages(include_optional=include_optional)


def install_shell_packages(missing: List[str], *, automatic: bool = True) -> bool:
    mgr = pkg.preferred_manager()
    if pkg.install(missing, source="repo", manager=mgr, automatic=automatic):
        return True
    aur_mgr = pkg.aur_helper_usable()
    if aur_mgr and aur_mgr != "pacman":
        return pkg.install(missing, source="aur", manager=aur_mgr, automatic=automatic)
    return False
