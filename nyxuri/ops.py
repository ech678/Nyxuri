import datetime
import os
from typing import Dict, List, Optional, Tuple

from nyxuri.deploy import catalog, engine
from nyxuri.host import shell as shell_bridge
from nyxuri.host import shell_paths
from nyxuri.state.store import active_shell, custom_shell_bin
from nyxuri.system import pkg
from nyxuri.system.compositors import COMPOSITORS
from nyxuri.system.env import ANSI_ESCAPE_RE, Colors
from nyxuri.system.i18n import msg, text


def audit_lines(
    report: Dict[str, str],
    *,
    tui_mode: bool = False,
    color: bool = True,
) -> List[str]:
    if not report:
        line = msg("cli_audit_clean")
        return [ANSI_ESCAPE_RE.sub("", line)] if not color else [line]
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


def _append_issue_lines(lines: List[str], snapshot: Dict[str, object], lbl: object) -> None:
    startup = snapshot.get("startup")
    if isinstance(startup, dict):
        issue = shell_bridge.startup_record_issue(startup, active=str(snapshot.get("active") or ""), running_name=str(snapshot.get("running_name") or "none"))
        if issue:
            detail = f"{issue.get('result') or 'failed'} · intended={issue.get('intended')} actual={issue.get('actual')}"
            for k in ("exit_code", "stage"):
                if issue.get(k) is not None and issue.get(k) != "":
                    detail += f" · {k}={issue[k]}"
            if issue.get("timestamp"):
                detail += f" · {issue['timestamp']}"
            lines.append(f"{'[✗]' if issue.get('severity') == 'error' else '[!]'} {lbl('上次启动', 'Last Startup')}: {detail}")  # type: ignore[operator]
            for k, zh, en in (("reason", "上次启动原因", "Last Startup Reason"), ("log_path", "上次启动日志", "Last Startup Log"), ("hint", "下一步", "Next")):
                if issue.get(k):
                    lines.append(f"{lbl(zh, en)}: {issue[k]}")  # type: ignore[operator]
    for issue in (snapshot.get("issues") if isinstance(snapshot.get("issues"), list) else []):
        if not isinstance(issue, dict) or str(issue.get("code") or "").startswith("startup_"):
            continue
        severity = str(issue.get("severity") or "warning")
        lines.append(f"{'[✗]' if severity == 'error' else '[!]'} {issue.get('message', '')}")
        hint = str(issue.get("hint") or "").strip()
        if severity == "error" and hint:
            lines.append(f"{lbl('下一步', 'Next')}: {hint}")  # type: ignore[operator]
        log_path = str(issue.get("log_path") or "").strip()
        if log_path:
            lines.append(f"{lbl('日志', 'Log')}: {log_path}")  # type: ignore[operator]


def shell_status_lines(snapshot: Dict[str, object], *, tui_mode: bool = False) -> List[str]:
    def _lbl(zh: str, en: str) -> str:
        return text(zh, en) if tui_mode else en

    current, cbin, effective_bin = snapshot["active"], snapshot["custom_bin"], snapshot["effective_bin"]
    running_name, running_pid, runtime = snapshot["running_name"], snapshot["running_pid"], snapshot["runtime"]
    lines: List[str] = [f"{_lbl('当前外壳', 'Active Shell')}: {current}"]
    if tui_mode:
        lines.append(f"{text('运行实例', 'Running Instance')}: {running_name} ({f'PID {running_pid}' if running_pid else text('未运行', 'not running')})")
    else:
        lines.append(f"Running Instance: {running_name}{f' (PID: {running_pid})' if running_pid else ' (not running)'}")
    if current == "nyxuri-shell" or cbin:
        lines.append(f"{_lbl('Nyxuri Shell 程序', 'Nyxuri Shell Binary')}: {cbin or effective_bin or _lbl('<未设置>', '<unset>')}")
        lines.append(f"{_lbl('Nyxuri Shell 状态', 'Nyxuri Shell Status')}: {_lbl('就绪', 'Ready') if snapshot['bin_ready'] else _lbl('不可执行（将回退到 Noctalia）', 'Not executable (will fallback to Noctalia)')}")
        qs_runtime = str(snapshot.get("qs_runtime") or "")
        qs_bin = str(snapshot.get("qs_bin") or "")
        if qs_runtime == "qs-rs":
            lines.append(f"{_lbl('运行时', 'Runtime')}: qs-rs ({qs_bin})")
        elif qs_runtime == "quickshell":
            note = _lbl("回退模式，建议安装 qs-rs-bin", "fallback mode; install qs-rs-bin")
            lines.append(f"{_lbl('运行时', 'Runtime')}: quickshell ({note})")
        elif qs_runtime == "missing":
            lines.append(f"{_lbl('运行时', 'Runtime')}: {_lbl('未安装 qs-rs-bin / quickshell', 'missing qs-rs-bin / quickshell')}")
    if isinstance(runtime, dict):
        lines.append(f"{_lbl('启动阶段', 'Startup Stage')}: {runtime.get('stage', 'unknown')}")
        if str(runtime.get("failure_reason") or "").strip():
            lines.append(f"{_lbl('启动失败原因', 'Failure Reason')}: {str(runtime.get('failure_reason')).strip()}")
        units = runtime.get("units") or {}
        if "loaded" in units and "declared" in units:
            lines.append(f"{_lbl('已装载单元', 'Loaded Units')}: {units['loaded']}/{units['declared']}")
        tripped = runtime.get("tripped_units") or []
        if tripped:
            lines.append(f"{_lbl('熔断单元', 'Tripped Units')}: " + ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped))
    elif current == "nyxuri-shell" and running_name == "none" and snapshot["log_tail"]:
        lines.append(f"{_lbl('最近会话日志', 'Last Session Log')} ({snapshot['log_path']}): {snapshot['log_tail'][-1]}")  # type: ignore[index]
    _append_issue_lines(lines, snapshot, _lbl)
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


def _parse_diagnostics_snapshot(diagnostics: object) -> Tuple[List[dict], List[dict], List[dict], List[dict]]:
    services: List[dict] = []
    hosts: List[dict] = []
    failed_plugins: List[dict] = []
    diagnostics_errors: List[dict] = []
    if not isinstance(diagnostics, dict):
        return services, hosts, failed_plugins, diagnostics_errors
    if isinstance(diagnostics.get("services"), list):
        services = [e for e in diagnostics["services"] if isinstance(e, dict)]
    if isinstance(diagnostics.get("hosts"), list):
        hosts = [e for e in diagnostics["hosts"] if isinstance(e, dict)]
    if isinstance(diagnostics.get("errors"), list):
        for entry in diagnostics["errors"]:
            if not isinstance(entry, dict):
                continue
            source = str(entry.get("source") or "").strip()
            message = str(entry.get("message") or "").strip()
            if not message:
                continue
            diagnostics_errors.append({"source": source, "message": message})
            if source.startswith("plugin:"):
                failed_plugins.append({"id": source.split(":", 1)[1], "error": message})
    return services, hosts, failed_plugins, diagnostics_errors


def shell_snapshot() -> Dict[str, object]:
    current = active_shell()
    cbin = custom_shell_bin()
    effective_bin = shell_bridge.resolve_custom_bin(cbin)
    running_name, running_pid = shell_bridge.probe_running_shell()
    runtime = shell_bridge.probe_nyxuri_shell_runtime(running_pid) if running_name == "nyxuri-shell" and running_pid else None
    ipc_resolved: Optional[bool] = None
    if running_name == "nyxuri-shell" and running_pid and runtime is None:
        try:
            ipc_resolved = shell_bridge.shell_ipc_dir(running_pid) is not None
        except (OSError, ValueError, RuntimeError):
            ipc_resolved = False
    diagnostics = None
    if running_name == "nyxuri-shell" and running_pid and runtime is not None:
        try:
            diagnostics = shell_bridge.probe_nyxuri_shell_diagnostics(running_pid)
        except (OSError, ValueError, RuntimeError):
            diagnostics = None
    startup = shell_bridge.read_startup_record()
    log_path: Optional[str] = None
    log_tail: List[str] = []
    if not runtime and current == "nyxuri-shell" and running_name == "none":
        log_path = str(shell_bridge.shell_log_path("nyxuri-shell"))
        log_tail = shell_bridge.read_shell_log_tail("nyxuri-shell", max_lines=3) or []
    elif isinstance(startup, dict) and str(startup.get("log_path") or "").strip():
        log_path = str(startup["log_path"]).strip()
        log_tail = shell_bridge.read_shell_log_tail("nyxuri-shell", max_lines=5) or []
    services, hosts, failed_plugins, diagnostics_errors = _parse_diagnostics_snapshot(diagnostics)
    assessment = shell_bridge.assess_shell_state(current, running_name, running_pid, runtime, ipc_resolved=ipc_resolved, startup_record=startup, diagnostics=diagnostics)
    qs_bin = shell_paths.resolve_qs_bin() or ""
    qs_runtime = ("qs-rs" if shell_paths.is_qs_rs_bin(qs_bin) else "quickshell") if qs_bin else "missing"
    missing_shell_pkgs = shell_bridge.missing_nyxuri_shell_packages()
    return {
        "active": current, "custom_bin": cbin, "effective_bin": effective_bin,
        "bin_ready": bool(effective_bin and os.path.isfile(effective_bin) and os.access(effective_bin, os.X_OK)),
        "running_name": running_name, "running_pid": running_pid, "runtime": runtime,
        "qs_bin": qs_bin, "qs_runtime": qs_runtime,
        "missing_shell_pkgs": missing_shell_pkgs,
        "qs_rs_migration_needed": current == "nyxuri-shell" and qs_runtime == "quickshell",
        "ipc_resolved": ipc_resolved, "diagnostics": diagnostics, "services": services, "hosts": hosts,
        "failed_plugins": failed_plugins, "diagnostics_errors": diagnostics_errors,
        "startup": startup, "issues": assessment["issues"], "status": assessment["status"],
        "exit_code": assessment["exit_code"], "log_path": log_path, "log_tail": log_tail,
    }


def doctor_quick_snapshot() -> Dict[str, object]:
    """Fast structured health snapshot shared by TUI Overview and System Doctor."""
    xdg = os.environ.get("XDG_CURRENT_DESKTOP", "").strip()
    xdg_low = xdg.lower()
    matched_wm = next((c.id for c in COMPOSITORS.values() if c.id == xdg_low or c.id in xdg_low), "")
    snap = shell_snapshot()
    try:
        audit = engine.audit_plugins()
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        audit = {}
    known = set(catalog.plugin_ids())
    synced = sum(1 for v in audit.values() if v == engine.STATE_SYNCED)
    drifted = sorted(k for k, v in audit.items() if v == engine.STATE_DRIFTED)
    ghosts = sorted(k for k, v in audit.items() if v == engine.STATE_GHOST and k in known)
    residues = sorted(k for k, v in audit.items() if v == engine.STATE_GHOST and k not in known)
    try:
        core_missing = pkg.get_missing_deps()
    except (OSError, ValueError, RuntimeError):
        core_missing = []
    return {
        "xdg_desktop": xdg,
        "compositor": matched_wm,
        "shell": snap,
        "synced": synced,
        "drifted": drifted,
        "ghosts": ghosts,
        "residues": residues,
        "core_missing": core_missing,
    }


def shell_status_payload(snapshot: Dict[str, object]) -> Dict[str, object]:
    runtime = snapshot.get("runtime") if isinstance(snapshot.get("runtime"), dict) else None
    diagnostics = snapshot.get("diagnostics")
    diag_available = isinstance(diagnostics, dict) and diagnostics.get("status") != "unavailable"
    diag_reason = ""
    if isinstance(diagnostics, dict) and diagnostics.get("status") == "unavailable":
        diag_reason = str(diagnostics.get("reason") or "")
    elif snapshot.get("running_name") == "nyxuri-shell" and diagnostics is None:
        diag_reason = "unavailable"
    startup = snapshot.get("startup") if isinstance(snapshot.get("startup"), dict) else None
    tripped = runtime.get("tripped_units") if runtime else []
    return {
        "schemaVersion": 1,
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "status": snapshot.get("status") or "ok",
        "exit_code": int(snapshot.get("exit_code") or 0),
        "active": snapshot.get("active") or "unknown",
        "custom_bin": snapshot.get("custom_bin") or "",
        "effective_bin": snapshot.get("effective_bin") or "",
        "bin_ready": bool(snapshot.get("bin_ready")),
        "running_name": snapshot.get("running_name") or "none",
        "running_pid": snapshot.get("running_pid"),
        "stage": runtime.get("stage") if runtime else None,
        "failure": runtime.get("failure_reason") if runtime else None,
        "units": runtime.get("units") if runtime else None,
        "tripped": tripped if isinstance(tripped, list) else [],
        "ipc": {
            "resolved": snapshot.get("ipc_resolved"),
            "ready": bool(runtime is not None) if snapshot.get("running_name") == "nyxuri-shell" else None,
        },
        "services": snapshot.get("services") if isinstance(snapshot.get("services"), list) else [],
        "hosts": snapshot.get("hosts") if isinstance(snapshot.get("hosts"), list) else [],
        "failed_plugins": snapshot.get("failed_plugins") if isinstance(snapshot.get("failed_plugins"), list) else [],
        "diagnostics": {
            "available": diag_available,
            "reason": diag_reason,
            "errors": snapshot.get("diagnostics_errors") if isinstance(snapshot.get("diagnostics_errors"), list) else [],
        },
        "log_path": snapshot.get("log_path"),
        "log_tail": snapshot.get("log_tail") if isinstance(snapshot.get("log_tail"), list) else [],
        "startup": startup,
        "issues": snapshot.get("issues") if isinstance(snapshot.get("issues"), list) else [],
    }


def shell_switch(target: str, bin_path: Optional[str] = None) -> Tuple[bool, str]:
    return shell_bridge.hot_switch_shell(target, bin_path)


def shell_restart() -> Tuple[bool, str]:
    return shell_bridge.restart_shell()


def missing_shell_packages(*, include_optional: bool = False) -> List[str]:
    return shell_bridge.missing_nyxuri_shell_packages(include_optional=include_optional)


def install_shell_packages(missing: List[str], *, automatic: bool = True) -> bool:
    if not missing:
        return True
    aur_set = set(shell_bridge.NYXURI_SHELL_AUR_PACKAGES)
    repo_pkgs = [p for p in missing if p not in aur_set]
    aur_pkgs = [p for p in missing if p in aur_set]
    ok = True
    if repo_pkgs:
        mgr = pkg.preferred_manager()
        if not pkg.install(repo_pkgs, source="repo", manager=mgr, automatic=automatic):
            aur_mgr = pkg.aur_helper_usable()
            if aur_mgr and aur_mgr != "pacman":
                ok = pkg.install(repo_pkgs, source="aur", manager=aur_mgr, automatic=automatic)
            else:
                ok = False
    if aur_pkgs:
        aur_mgr = pkg.aur_helper_usable()
        if not aur_mgr or aur_mgr == "pacman":
            aur_mgr = pkg.ensure_aur_helper(auto_confirm=True if automatic else None)
        if aur_mgr and aur_mgr != "pacman":
            ok = pkg.install(aur_pkgs, source="aur", manager=aur_mgr, automatic=automatic) and ok
        else:
            ok = False
    return bool(ok)
