"""Dual shell runtime management, readiness probe, and hot-switching state machine.

Ensures safe transitions between Noctalia and Nyxuri Shell (custom) under Wayland.
Strictly follows the P0-06 state machine:
1. Target preflight
2. Lock safety check
3. Graceful stop of old instance (bounded 2.5s)
4. Background spawn of new instance
5. Bounded readiness probe (3.0s)
6. Commit state on success; rollback and restore old shell on failure.
"""

import fcntl
import json
import os
import shutil
import signal
import subprocess
import time
from pathlib import Path
from typing import Optional, Tuple

from nyxuri.state.store import custom_shell_bin, set_shell
from nyxuri.system import pkg
from nyxuri.system.env import ANSI_ESCAPE_RE, ensure_nyxuri_shell_symlink, get_env, log_msg
from nyxuri.system.shell_config import load_shell_config
from nyxuri.deploy import engine
from nyxuri.host import shell_paths
from nyxuri.host import qsipc
from nyxuri.host.shell_paths import find_default_custom_bin, find_pids, resolve_custom_bin

READY_TIMEOUT_COLD = 60.0
READY_TIMEOUT_WARM = 20.0
STARTUP_RECORD_SCHEMA_VERSION = 1
STARTUP_RECORD_NAME = "shell-startup.json"

NYXURI_SHELL_REQUIRED_PACKAGES = (
    "quickshell",
    "qt6-5compat",
    "ttf-material-symbols-variable",
)
NYXURI_SHELL_OPTIONAL_PACKAGES = ("matugen",)
NYXURI_SHELL_PACKAGES = NYXURI_SHELL_REQUIRED_PACKAGES + NYXURI_SHELL_OPTIONAL_PACKAGES


def _has_qs_runtime() -> bool:
    """Return True when qs (or a QS_BIN override such as qs-rs) is executable."""
    qs_override = os.environ.get("QS_BIN", "").strip()
    if qs_override and os.path.isfile(qs_override) and os.access(qs_override, os.X_OK):
        return True
    return shutil.which("qs") is not None


def missing_nyxuri_shell_packages(*, include_optional: bool = False) -> list[str]:
    """Return missing runtime packages required by the experimental Nyxuri Shell."""
    probe = pkg.DependencyProbe()
    targets = NYXURI_SHELL_PACKAGES if include_optional else NYXURI_SHELL_REQUIRED_PACKAGES
    qs_override = os.environ.get("QS_BIN", "").strip()
    has_qs_override = bool(qs_override and os.path.isfile(qs_override) and os.access(qs_override, os.X_OK))
    missing: list[str] = []
    for pkg_name in targets:
        if pkg_name == "quickshell" and has_qs_override:
            continue
        if not probe.installed(pkg_name):
            missing.append(pkg_name)
    return missing


def normalize_shell_name(name: str) -> str:
    return str(name).strip().lower()


def preflight_shell(target: str, bin_path: Optional[str] = None) -> Tuple[bool, str, str]:
    """Validate target shell readiness without acquiring shared desktop resources.

    Returns:
        (ok, resolved_binary, error_reason)
    """
    target = normalize_shell_name(target)
    if target not in ("noctalia", "nyxuri-shell"):
        return False, "", f"Unknown target shell: {target} (must be 'noctalia' or 'nyxuri-shell')"

    if target == "noctalia":
        executable = shutil.which("noctalia")
        if not executable:
            return False, "", "Executable 'noctalia' not found in PATH"
        return True, executable, ""

    # target == "nyxuri-shell"
    resolved = resolve_custom_bin(bin_path)
    if not resolved:
        return False, "", "Nyxuri Shell binary not specified and no default nyxuri-shell found"
    if not os.path.isfile(resolved):
        return False, resolved, f"Nyxuri Shell binary does not exist: {resolved}"
    if not os.access(resolved, os.X_OK):
        return False, resolved, f"Nyxuri Shell binary is not executable: {resolved}"
    if os.path.basename(resolved) == "nyxuri-shell" and not _has_qs_runtime():
        return False, resolved, "Executable 'qs' (quickshell) not found in PATH; install quickshell or set QS_BIN"

    return True, resolved, ""


def probe_running_shells() -> "list[Tuple[str, int]]":
    return shell_paths.probe_running_shells(
        resolve_bin=resolve_custom_bin, find_pids_fn=find_pids
    )


def probe_running_shell() -> Tuple[str, Optional[int]]:
    """Determine currently active running shell process and primary PID.

    Compatibility wrapper over probe_running_shells(); nyxuri-shell instances
    win over noctalia, matching the historical probe order.
    """
    instances = probe_running_shells()
    nyxuri = [pid for name, pid in instances if name == "nyxuri-shell"]
    if nyxuri:
        return "nyxuri-shell", nyxuri[0]
    noctalia = [pid for name, pid in instances if name == "noctalia"]
    if noctalia:
        return "noctalia", noctalia[0]
    return "none", None


def _is_pid_zombie(pid: int) -> bool:
    """Return True only when the entire thread group is zombie or dead.

    On Linux, /proc/<pid>/stat reports the thread-group leader state only.
    A multi-threaded process (such as quickshell) can enter Z on the leader
    while worker threads are still shutting down and still hold POSIX locks
    (instance.lock); returning True early causes the next `--no-duplicate`
    launch to abort with "An instance of this configuration is already running."
    """
    try:
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return False
    rparen = stat.rfind(")")
    if rparen == -1:
        return False
    fields = stat[rparen + 1:].split()
    if not fields or fields[0] not in ("Z", "X"):
        return False
    if len(fields) >= 18:
        try:
            if int(fields[17]) <= 1:
                return True
        except ValueError:
            pass
    task_dir = Path(f"/proc/{pid}/task")
    try:
        entries = list(task_dir.iterdir())
    except FileNotFoundError:
        return True
    except OSError:
        return False
    for entry in entries:
        try:
            tstat = (entry / "stat").read_text(encoding="utf-8", errors="ignore")
        except FileNotFoundError:
            continue
        except OSError:
            return False
        trparen = tstat.rfind(")")
        if trparen == -1:
            return False
        tfields = tstat[trparen + 1:].split()
        if not tfields or tfields[0] not in ("Z", "X"):
            return False
    return True


def _reap_child(pid: int) -> bool:
    """Attempt a non-blocking waitpid on pid; True when reaped."""
    try:
        reaped, _ = os.waitpid(pid, os.WNOHANG)
        return reaped == pid
    except OSError:
        return False


def _pid_exited(pid: int) -> bool:
    """Return True once pid is gone, reaped as our child, or already a zombie.

    A shell spawned earlier by the same long-lived process (such as the TUI)
    turns into a zombie upon termination until reaped. On Linux, os.kill(pid, 0)
    still succeeds on zombies, so waiting on os.kill alone stalls until timeout.
    """
    if _reap_child(pid):
        return True

    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return True
    except OSError:
        return False

    if _is_pid_zombie(pid):
        # The child may have transitioned to Z between the first waitpid and
        # the /proc read; reap it now if it belongs to us so no zombie lingers.
        _reap_child(pid)
        return True
    return False


def stop_shell_process(shell_name: str, pid: Optional[int], bin_path: str = "", timeout: float = 2.5) -> bool:
    """Gracefully terminate a shell process with bounded timeout.

    Returns True only when the target PID is verifiably gone (or no PID was
    given and only the bin-level stop ran). Callers that must guarantee a
    clean field re-probe afterwards instead of trusting this alone.
    """
    norm = normalize_shell_name(shell_name)
    deadline = time.time() + timeout
    if norm == "nyxuri-shell":
        effective_bin = bin_path or resolve_custom_bin()
        if effective_bin and os.path.isfile(effective_bin) and os.access(effective_bin, os.X_OK):
            try:
                subprocess.run([effective_bin, "--stop"], timeout=1.0, capture_output=True, check=False)
            except Exception:
                pass
            if pid:
                grace_deadline = min(deadline, time.time() + min(0.6, timeout))
                while time.time() < grace_deadline:
                    if _pid_exited(pid):
                        return True
                    time.sleep(0.05)

    if not pid:
        return True

    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        return True
    except Exception:
        pass

    while time.time() < deadline:
        if _pid_exited(pid):
            return True
        time.sleep(0.05)

    # Force kill if still lingering
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        return True
    except Exception:
        pass

    # Bounded wait so SIGKILL delivery is observable, not assumed.
    deadline = time.time() + 1.0
    while time.time() < deadline:
        if _pid_exited(pid):
            return True
        time.sleep(0.05)
    return False


def stop_all_shell_instances(shell_name: str, bin_path: str = "", timeout: float = 2.5) -> bool:
    """Stop every running instance of the given shell kind.

    True when none remain afterwards. This is the switcher's field-sweep
    primitive: single-PID stops are how dual-shell residue happens.
    """
    norm = normalize_shell_name(shell_name)
    clean = True
    for kind, pid in probe_running_shells():
        if kind != norm:
            continue
        if not stop_shell_process(kind, pid, bin_path, timeout=timeout):
            clean = False
    return clean


def shell_log_path(shell_name: str) -> Path:
    """Resolve the session log path for the given shell."""
    norm = normalize_shell_name(shell_name)
    state_base = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local" / "state")))
    return state_base / "nyxuri" / f"{norm}-session.log"


def read_shell_log_tail(shell_name: str, max_lines: int = 8) -> "list[str]":
    """Return the last non-empty lines from a shell session log."""
    path = shell_log_path(shell_name)
    if not path.is_file():
        return []
    try:
        lines = [line.strip() for line in path.read_text(encoding="utf-8", errors="replace").splitlines() if line.strip()]
    except OSError:
        return []
    return lines[-max_lines:] if max_lines > 0 else []


def shell_state_dir() -> Path:
    state_base = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local" / "state")))
    return state_base / "nyxuri"


def startup_record_path() -> Path:
    return shell_state_dir() / STARTUP_RECORD_NAME


def _record_text(value: object, limit: int = 500) -> str:
    cleaned = ANSI_ESCAPE_RE.sub("", str(value or ""))
    cleaned = " ".join(cleaned.split())
    return cleaned[:limit]


def write_startup_record(
    *,
    intended: str,
    actual: str = "unknown",
    result: str = "attempt",
    stage: str = "",
    reason: str = "",
    exit_code: Optional[int] = None,
    elapsed_ms: Optional[int] = None,
    log_path: str = "",
    source: str = "python",
) -> Optional[Path]:
    record = {
        "schemaVersion": STARTUP_RECORD_SCHEMA_VERSION,
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "source": _record_text(source, 64) or "python",
        "result": _record_text(result, 32) or "attempt",
        "intended": normalize_shell_name(intended) or "unknown",
        "actual": normalize_shell_name(actual) or "unknown",
        "exit_code": int(exit_code) if isinstance(exit_code, int) and not isinstance(exit_code, bool) else None,
        "elapsed_ms": int(elapsed_ms) if isinstance(elapsed_ms, (int, float)) and not isinstance(elapsed_ms, bool) else None,
        "stage": _record_text(stage, 64),
        "reason": _record_text(reason, 500),
        "log_path": str(log_path or ""),
    }
    path = startup_record_path()
    tmp: Optional[Path] = None
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
        with tmp.open("w", encoding="utf-8") as handle:
            json.dump(record, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
        return path
    except Exception:
        if tmp is not None:
            try:
                tmp.unlink(missing_ok=True)
            except OSError:
                pass
        return None


def read_startup_record() -> Optional[dict]:
    path = startup_record_path()
    try:
        if not path.is_file():
            return None
        raw = path.read_text(encoding="utf-8")
        if len(raw) > 65536:
            return None
        data = json.loads(raw)
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def startup_record_issue(
    record: Optional[dict],
    *,
    active: Optional[str] = None,
    running_name: Optional[str] = None,
) -> Optional[dict]:
    if not isinstance(record, dict) or not record:
        return None
    result = str(record.get("result") or "").strip().lower()
    intended = normalize_shell_name(str(record.get("intended") or "")) or "unknown"
    actual = normalize_shell_name(str(record.get("actual") or "")) or "unknown"
    failed = result == "failed"
    fallback = intended == "nyxuri-shell" and actual in ("noctalia", "none") and result != "ready"
    if not failed and not fallback:
        return None
    active_norm = normalize_shell_name(str(active or ""))
    running_norm = normalize_shell_name(str(running_name or ""))
    current_concern = active_norm == "nyxuri-shell" or (bool(active_norm) and bool(running_norm) and running_norm != active_norm)
    severity = "error" if current_concern else "warning"
    stage = str(record.get("stage") or "").strip()
    reason = str(record.get("reason") or "").strip()
    exit_code = record.get("exit_code")
    log_path = str(record.get("log_path") or "").strip()
    timestamp = str(record.get("timestamp") or "").strip()
    source = str(record.get("source") or "").strip()
    parts = [
        f"last startup fell back to {actual} (intended {intended})"
        if fallback
        else f"last startup failed (intended {intended}, actual {actual})"
    ]
    if stage:
        parts.append(f"stage={stage}")
    if exit_code is not None:
        parts.append(f"exit_code={exit_code}")
    if reason:
        parts.append(reason)
    message = "; ".join(parts)
    next_steps = [
        "nyxuri shell status",
        "nyxuri shell switch nyxuri-shell",
        "nyxuri shell switch noctalia",
        "nyxuri bug",
    ]
    return {
        "severity": severity,
        "code": "startup_fallback" if fallback else "startup_failed",
        "message": message,
        "intended": intended,
        "actual": actual,
        "result": result,
        "stage": stage,
        "reason": reason,
        "exit_code": exit_code,
        "elapsed_ms": record.get("elapsed_ms"),
        "log_path": log_path,
        "timestamp": timestamp,
        "source": source,
        "next_steps": next_steps,
        "hint": "; ".join(next_steps),
    }


def _ipc_call_direct(shell_dir: Path, args: "list[str]", timeout: float) -> Optional[str]:
    if len(args) < 2:
        return None
    target, function, arguments = args[0], args[1], list(args[2:])
    try:
        _is_void, value = qsipc.exchange(
            str(shell_dir), target, function, arguments, timeout=timeout, display=""
        )
        return value.strip() if isinstance(value, str) else ""
    except qsipc.Failed:
        return None
    except qsipc.Unavailable as exc:
        if "no live instance" in str(exc):
            return None
    except qsipc.Fallback:
        pass
    except Exception:
        return None
    qs_bin = shutil.which("qs")
    if not qs_bin:
        return None
    try:
        res = subprocess.run(
            [qs_bin, "-p", str(shell_dir), "ipc", "call", *args],
            timeout=max(0.2, timeout), capture_output=True, text=True, check=False,
        )
    except Exception:
        return None
    return res.stdout.strip() if res.returncode == 0 else None


def probe_nyxuri_shell_diagnostics(pid: Optional[int] = None, timeout: float = 1.5) -> Optional[dict]:
    shell_dir = shell_ipc_dir(pid) if pid is not None else running_shell_dir()
    if shell_dir is None:
        return None
    raw = _ipc_call_direct(shell_dir, ["shell", "diagnostics"], timeout)
    if not raw:
        return None
    try:
        parsed = json.loads(raw)
    except ValueError:
        lines = raw.splitlines()
        last = lines[-1].strip() if lines else ""
        try:
            parsed = json.loads(last)
        except ValueError:
            return None
    return parsed if isinstance(parsed, dict) else None


def assess_shell_state(
    active: str,
    running_name: str,
    running_pid: Optional[int],
    runtime: Optional[dict],
    *,
    ipc_resolved: Optional[bool] = None,
    startup_record: Optional[dict] = None,
    diagnostics: Optional[dict] = None,
    graphical: Optional[bool] = None,
) -> dict:
    issues: "list[dict]" = []

    def add(severity: str, code: str, message: str, hint: str = "") -> None:
        issues.append({"severity": severity, "code": code, "message": message, "hint": hint})

    graphical_session = bool(os.environ.get("WAYLAND_DISPLAY")) if graphical is None else bool(graphical)
    active_norm = normalize_shell_name(str(active or "")) or "unknown"
    running_norm = normalize_shell_name(str(running_name or "none")) or "none"
    runtime_failed = False
    if isinstance(runtime, dict):
        stage = str(runtime.get("stage") or "unknown")
        failure_reason = str(runtime.get("failure_reason") or "").strip()
        if stage == "FAILED" or failure_reason:
            runtime_failed = True
            add(
                "error",
                "runtime_failed",
                f"Nyxuri Shell startup failed (stage {stage}): {failure_reason or 'no failure reason reported'}",
                "nyxuri shell restart; nyxuri bug",
            )
        tripped_units = runtime.get("tripped_units") or []
        if isinstance(tripped_units, list) and tripped_units:
            summary = ", ".join(
                f"{entry.get('unit', '?')} ({entry.get('reason', '?')})"
                for entry in tripped_units
                if isinstance(entry, dict)
            )
            if summary:
                add("warning", "tripped_units", f"Tripped units: {summary}", "toggle the unit or run nyxuri bug")

    if running_norm == "nyxuri-shell" and running_pid:
        if runtime is None:
            if ipc_resolved is True:
                add(
                    "error",
                    "ipc_unresponsive",
                    "Nyxuri Shell process is running but its IPC status did not respond",
                    "nyxuri shell restart; inspect the session log",
                )
            elif ipc_resolved is False:
                add(
                    "warning",
                    "ipc_unresolved",
                    "Nyxuri Shell is running but its IPC endpoint could not be resolved",
                    "nyxuri shell restart",
                )

    startup_issue = startup_record_issue(startup_record, active=active_norm, running_name=running_norm)
    if startup_issue is not None:
        issues.append(startup_issue)

    diagnostics_unavailable = isinstance(diagnostics, dict) and diagnostics.get("status") == "unavailable"
    diagnostics_ready = isinstance(diagnostics, dict) and not diagnostics_unavailable
    if running_norm == "nyxuri-shell" and runtime is not None and diagnostics is None:
        add("warning", "diagnostics_unavailable", "Nyxuri Shell diagnostics did not respond", "run nyxuri bug")
    elif diagnostics_unavailable:
        reason = str(diagnostics.get("reason") or "diagnostics unavailable")
        add("warning", "diagnostics_unavailable", f"Nyxuri Shell diagnostics unavailable: {reason}", "run nyxuri bug")
    elif diagnostics_ready:
        services = diagnostics.get("services") or []
        if isinstance(services, list):
            for service in services:
                if not isinstance(service, dict):
                    continue
                state = str(service.get("state") or "").strip()
                if state not in ("restarting", "tripped"):
                    continue
                unit_id = str(service.get("id") or "service")
                restarts = service.get("restarts")
                max_restarts = service.get("maxRestarts")
                add(
                    "warning",
                    f"service_{state}",
                    f"Service {unit_id} is {state} (restarts {restarts}/{max_restarts})",
                    "check the unit health or run nyxuri bug",
                )
        failed_plugins: "list[str]" = []
        errors = diagnostics.get("errors") or []
        if isinstance(errors, list):
            for entry in errors:
                if not isinstance(entry, dict):
                    continue
                source = str(entry.get("source") or "").strip()
                message = str(entry.get("message") or "").strip()
                if not message:
                    continue
                if source.startswith("plugin:"):
                    failed_plugins.append(f"{source.split(':', 1)[1]}: {message}")
                elif source == "startup":
                    if not runtime_failed:
                        add("error", "runtime_failed", f"Nyxuri Shell startup failed: {message}", "nyxuri shell restart; nyxuri bug")
                elif source.startswith("unit:"):
                    if not isinstance(runtime, dict):
                        add("warning", "tripped_units", f"{source}: {message}", "toggle the unit or run nyxuri bug")
                elif source == "theme" or source == "theme-generation":
                    add("warning", "theme_error", f"Theme: {message}", "check the theme settings or run nyxuri bug")
                elif source == "plugin-scan":
                    add("error", "plugin_scan_failed", f"Plugin scan failed: {message}", "run nyxuri bug and inspect the shell log")
                elif source in ("compositor", "system-monitor"):
                    add("warning", f"{source}_error", f"{source}: {message}", "check the settings page or run nyxuri bug")
                elif source.startswith("template:"):
                    add("warning", "template_error", f"Template {source.split(':', 1)[1]}: {message}", "check the theme templates")
                elif source in ("template-palette", "template-mirror"):
                    add("warning", "template_error", f"{source}: {message}", "check the theme templates")
                else:
                    add("warning", "diagnostics_error", f"{source or 'shell'}: {message}", "run nyxuri bug")
        if failed_plugins:
            add("warning", "failed_plugins", "Rejected plugins: " + "; ".join(failed_plugins), "fix the plugin manifest or run nyxuri bug")

    startup_error = startup_issue is not None and startup_issue.get("severity") == "error"
    headless_idle = not graphical_session and running_norm == "none" and not runtime_failed and not startup_error
    if active_norm in ("nyxuri-shell", "noctalia") and running_norm != active_norm and not headless_idle:
        pid_note = f" (PID {running_pid})" if running_pid else ""
        hint = f"nyxuri shell switch {active_norm}" if active_norm in ("nyxuri-shell", "noctalia") else "nyxuri shell status"
        add(
            "error",
            "active_running_mismatch",
            f"Active shell is {active_norm} but running instance is {running_norm}{pid_note}",
            hint,
        )

    ordered = sorted(issues, key=lambda item: 0 if item.get("severity") == "error" else 1)
    has_error = any(item.get("severity") == "error" for item in ordered)
    has_warning = any(item.get("severity") == "warning" for item in ordered)
    status = "error" if has_error else ("degraded" if has_warning else "ok")
    return {"status": status, "exit_code": 1 if has_error else 0, "issues": ordered}


def spawn_shell(shell_name: str, bin_path: str) -> subprocess.Popen:
    """Launch target shell in an independent session with logging."""
    log_path = shell_log_path(shell_name)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [bin_path]
    with open(log_path, "a", encoding="utf-8") as log_file:
        return subprocess.Popen(
            cmd,
            stdout=log_file,
            stderr=log_file,
            start_new_session=True,
        )


def wait_shell_ready(shell_name: str, proc: subprocess.Popen, bin_path: str, timeout: float = 3.5) -> bool:
    """Poll for target shell readiness within bounded timeout."""
    norm = normalize_shell_name(shell_name)
    deadline = time.time() + timeout
    while time.time() < deadline:
        # Check if process crashed immediately
        poll_res = proc.poll()
        if poll_res is not None:
            return False

        if norm == "nyxuri-shell":
            try:
                res = subprocess.run([bin_path, "--check-ready"], timeout=5.0, capture_output=True, check=False)
                if res.returncode == 0:
                    return True
            except Exception:
                pass
        elif norm == "noctalia":
            # Probe the daemon over its real IPC surface. `noctalia msg` has
            # NO ping subcommand; theme-mode-get is the lightest query that
            # returns 0 only when the daemon answers. A process merely alive
            # past one second is NOT ready evidence: layer-shell conflicts
            # can keep it dying slowly, and reporting ready then would leave
            # both shells running.
            try:
                res = subprocess.run(["noctalia", "msg", "theme-mode-get"], timeout=1.0, capture_output=True, check=False)
                if res.returncode == 0:
                    return True
            except Exception:
                pass

        time.sleep(0.15)


def is_shell_locked(shell_name: str, bin_path: str = "") -> bool:
    """Check if the currently running shell is in locked state."""
    norm = normalize_shell_name(shell_name)
    if norm == "nyxuri-shell":
        effective_bin = bin_path or resolve_custom_bin()
        shell_dir = _shell_dir_from_bin(effective_bin)
        if shell_dir and (shell_dir / "shell.qml").is_file():
            try:
                _is_void, value = qsipc.exchange(str(shell_dir), "lock", "isLocked", timeout=1.0)
            except Exception:
                pass
            else:
                return value.strip().lower() in ("true", "1", "locked")
            try:
                res = subprocess.run(
                    ["qs", "-p", str(shell_dir), "ipc", "call", "lock", "isLocked"],
                    timeout=1.0, capture_output=True, text=True, check=False,
                )
                if res.returncode == 0 and res.stdout.strip().lower() in ("true", "1", "locked"):
                    return True
            except Exception:
                pass
    elif norm == "noctalia":
        try:
            res = subprocess.run(
                ["loginctl", "show-session", "self", "-p", "LockedHint"],
                timeout=0.5, capture_output=True, text=True, check=False,
            )
            if "LockedHint=yes" in res.stdout:
                return True
        except Exception:
            pass

    return False


def _atomic_sync_script(src: Path, dest: Path) -> None:
    """Atomically copy script and ensure executable permission."""
    if not src.is_file():
        return
    need_copy = False
    if not dest.is_file():
        need_copy = True
    else:
        try:
            if src.read_bytes() != dest.read_bytes():
                need_copy = True
        except OSError:
            need_copy = True

    if need_copy:
        dest.parent.mkdir(parents=True, exist_ok=True)
        temp_dest = dest.with_name(f".{dest.name}.tmp.{os.getpid()}")
        temp_dest.write_bytes(src.read_bytes())
        temp_dest.chmod(0o755)
        temp_dest.replace(dest)
    elif not os.access(dest, os.X_OK):
        dest.chmod(0o755)


def ensure_compositor_gateway_scripts() -> None:
    env = get_env()

    data_scripts_dir = Path(__file__).resolve().parent.parent / "scripts"

    central_dest_dir = env.config_dir / "nyxuri" / "scripts"
    central_dest_dir.mkdir(parents=True, exist_ok=True)

    gateway_scripts = ("session-shell.sh", "shell-action.sh", "action-tools.sh")
    for script_name in gateway_scripts:
        src = data_scripts_dir / script_name
        dest = central_dest_dir / script_name
        if src.is_file():
            _atomic_sync_script(src, dest)

    try:
        ensure_nyxuri_shell_symlink()
    except Exception:
        pass


def capture_active_theme_state(current_name: str) -> Tuple[Optional[str], Optional[str]]:
    """Capture the runtime theme mode (dark/light) and wallpaper path from current shell."""
    mode = None
    wallpaper = None
    norm = normalize_shell_name(current_name)

    # 1. Capture theme mode
    if norm == "noctalia" and shutil.which("noctalia"):
        try:
            res = subprocess.run(["noctalia", "msg", "theme-mode-get"], timeout=1.0, capture_output=True, text=True, check=False)
            if res.returncode == 0 and res.stdout.strip() in ("dark", "light"):
                mode = res.stdout.strip()
        except Exception:
            pass
    elif norm == "nyxuri-shell":
        try:
            from nyxuri.host.theme import nyxuri_shell_ipc
            val = nyxuri_shell_ipc(["theme", "status"], timeout=1.0)
            if val in ("dark", "light"):
                mode = val
        except Exception:
            pass

    if mode is None:
        try:
            data = load_shell_config()
            val = data.get("theme", {}).get("mode")
            if val in ("dark", "light"):
                mode = val
        except Exception:
            pass

    if mode is None:
        try:
            from nyxuri.host.theme import mode_from_system
            mode = mode_from_system()
        except Exception:
            mode = "dark"

    # 2. Capture wallpaper
    if norm == "noctalia" and shutil.which("noctalia"):
        try:
            res = subprocess.run(["noctalia", "msg", "wallpaper-get"], timeout=1.0, capture_output=True, text=True, check=False)
            if res.returncode == 0 and res.stdout.strip():
                wp = res.stdout.strip()
                if os.path.exists(wp):
                    wallpaper = wp
        except Exception:
            pass
    elif norm == "nyxuri-shell":
        try:
            data = load_shell_config()
            if data:
                wp_data = data.get("wallpaper", {})
                wp = ""
                if mode == "dark":
                    wp = wp_data.get("pathDark") or wp_data.get("path")
                elif mode == "light":
                    wp = wp_data.get("pathLight") or wp_data.get("path")
                else:
                    wp = wp_data.get("path")
                if wp and os.path.exists(wp):
                    wallpaper = wp
        except Exception:
            pass

    return mode, wallpaper


def handoff_theme_state(target: str, mode: Optional[str], wallpaper: Optional[str]) -> None:
    """Propagate the captured theme mode and wallpaper into the newly ready target shell."""
    norm = normalize_shell_name(target)
    if norm == "nyxuri-shell":
        try:
            from nyxuri.host.theme import nyxuri_shell_ipc
            if mode in ("dark", "light"):
                nyxuri_shell_ipc(["theme", "set", mode], timeout=2.0)
            if wallpaper and os.path.exists(wallpaper):
                nyxuri_shell_ipc(["wallpaper", "set", wallpaper], timeout=2.0)
        except Exception:
            pass
    elif norm == "noctalia" and shutil.which("noctalia"):
        try:
            if mode in ("dark", "light"):
                subprocess.run(["noctalia", "msg", "theme-mode-set", mode], timeout=2.0, capture_output=True, check=False)
            if wallpaper and os.path.exists(wallpaper):
                subprocess.run(["noctalia", "msg", "wallpaper-set", wallpaper], timeout=2.0, capture_output=True, check=False)
        except Exception:
            pass

    try:
        from nyxuri.host.theme import sync
        sync(mode or "sync")
    except Exception:
        pass


def _terminate_spawned_proc(proc) -> None:
    try:
        proc.terminate()
        time.sleep(0.2)
        if proc.poll() is None:
            proc.kill()
            proc.wait(timeout=1.0)
    except Exception:
        pass


def hot_switch_shell(target: str, custom_bin_override: Optional[str] = None) -> Tuple[bool, str]:
    """Execute end-to-end atomic hot-switch state machine between shells.

    Returns:
        (success, message)
    """
    started = time.monotonic()
    in_wayland = bool(os.environ.get("WAYLAND_DISPLAY"))
    target = normalize_shell_name(target)
    ok, target_bin, err = preflight_shell(target, custom_bin_override)
    if not ok:
        current_actual = probe_running_shell()[0]
        write_startup_record(
            intended=target, actual=current_actual, result="failed", stage="PREFLIGHT",
            reason=err, log_path=str(shell_log_path(target)), source="hot-switch",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        return False, f"Preflight failed: {err}"

    ensure_compositor_gateway_scripts()

    # If no graphical session is present, record target preference and exit cleanly
    if not in_wayland:
        set_shell(target, target_bin if target == "nyxuri-shell" else None)
        return True, f"Recorded preference for {target} (no graphical Wayland session active)"

    # Inventory every running instance of both shells.
    instances = probe_running_shells()
    target_pids = [pid for name, pid in instances if name == target]
    other_instances = [(name, pid) for name, pid in instances if name != target]

    def commit_running_bin() -> None:
        if target != "nyxuri-shell":
            set_shell(target, None)
            return
        set_shell(target, custom_shell_bin() or target_bin)

    # "Already active" requires a clean field: the target running AND zero
    # instances of the other shell. A target-up-but-side-lingering state is
    # crashed-switch residue, not success.
    if target_pids and not other_instances:
        commit_running_bin()
        return True, f"{target} is already the active running shell (PID: {target_pids[0]})"

    if target_pids and other_instances:
        removed = []
        for name, pid in other_instances:
            if stop_shell_process(name, pid, shutil.which(name) or "", timeout=2.5):
                removed.append(f"{name}({pid})")
        leftover = [(name, pid) for name, pid in probe_running_shells() if name != target]
        if not leftover:
            commit_running_bin()
            return True, (f"{target} is the active running shell (PID: {target_pids[0]}); "
                          f"cleaned lingering residue: {', '.join(removed)}")
        # Residue survived the sweep: fall through to a full switch with a
        # fresh view instead of pretending the field is clean.
        instances = probe_running_shells()
        target_pids = [pid for name, pid in instances if name == target]
        current_name, current_pid = (instances[0] if instances else ("none", None))
        other_instances = [(name, pid) for name, pid in instances if name != target]
    else:
        current_name, current_pid = (instances[0] if instances else ("none", None))

    # Stop current running shell
    old_bin = ""
    if current_name == "nyxuri-shell":
        old_bin = resolve_custom_bin()
    elif current_name == "noctalia":
        old_bin = shutil.which("noctalia") or ""

    # 2. Lock safety check: refuse switching while locked
    if is_shell_locked(current_name, old_bin):
        return False, "Cannot switch shell while screen is locked (security invariant violated)"

    # Capture active theme mode and wallpaper before terminating current shell
    captured_mode, captured_wallpaper = capture_active_theme_state(current_name)

    if current_pid:
        stop_shell_process(current_name, current_pid, old_bin, timeout=2.5)

    # Field sweep: neither kind may keep a surviving instance before the
    # target spawns. A target-side survivor would double the panels; a
    # current-side survivor would rot into a zombie shell.
    stop_all_shell_instances("nyxuri-shell", target_bin if target == "nyxuri-shell" else old_bin, timeout=1.5)
    stop_all_shell_instances("noctalia", timeout=1.5)

    # Launch target shell
    try:
        new_proc = spawn_shell(target, target_bin)
    except Exception as e:
        write_startup_record(
            intended=target, actual=current_name, result="failed", stage="SPAWN",
            reason=str(e), log_path=str(shell_log_path(target)), source="hot-switch",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        # Restore old shell immediately; sweep first so the revival is the
        # only instance on the field.
        stop_all_shell_instances("nyxuri-shell", "", timeout=1.5)
        stop_all_shell_instances("noctalia", timeout=1.5)
        if current_name != "none" and old_bin:
            try:
                spawn_shell(current_name, old_bin)
            except Exception as restore_error:
                return False, f"Failed to spawn target shell: {e}; restore of {current_name} also failed: {restore_error}"
        return False, f"Failed to spawn target shell: {e}"

    # Bounded readiness probe
    is_ready = wait_shell_ready(target, new_proc, target_bin, timeout=READY_TIMEOUT_COLD)
    if not is_ready:
        # Target failed to report ready or crashed: cleanup the whole field —
        # this spawn AND any residue from earlier switches — so the rollback
        # revives into a clean single-shell state.
        _terminate_spawned_proc(new_proc)
        stop_all_shell_instances("nyxuri-shell", "", timeout=1.5)
        stop_all_shell_instances("noctalia", timeout=1.5)

        # Rollback: revive old shell
        restored = False
        if current_name != "none" and old_bin:
            try:
                restore_proc = spawn_shell(current_name, old_bin)
                restored = wait_shell_ready(current_name, restore_proc, old_bin, timeout=READY_TIMEOUT_WARM)
            except Exception:
                pass

        fail_msg = f"Target shell {target} failed readiness probe within {READY_TIMEOUT_COLD:.1f}s."
        log_path = shell_log_path(target)
        tail = read_shell_log_tail(target, max_lines=5)
        if tail:
            fail_msg += f" Last log ({log_path}): {' | '.join(tail)}"
        elif log_path.is_file():
            fail_msg += f" See {log_path}."
        if restored:
            handoff_theme_state(current_name, captured_mode, captured_wallpaper)
            fail_msg += f" Successfully recovered and rolled back to {current_name}."
        else:
            fail_msg += f" Critical: Failed to restore previous shell {current_name}!"
        write_startup_record(
            intended=target, actual=current_name if restored else "none",
            result="failed", stage="READY_TIMEOUT",
            reason=f"{target} failed readiness probe within {READY_TIMEOUT_COLD:.1f}s"
                   + ("" if restored else "; previous shell restore failed"),
            log_path=str(shell_log_path(target)), source="hot-switch",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        return False, fail_msg

    # Successfully verified: commit state and hand off theme state
    set_shell(target, target_bin if target == "nyxuri-shell" else None)
    handoff_theme_state(target, captured_mode, captured_wallpaper)
    write_startup_record(
        intended=target, actual=target, result="ready", stage="READY", exit_code=0,
        log_path=str(shell_log_path(target)), source="hot-switch",
        elapsed_ms=int((time.monotonic() - started) * 1000),
    )
    return True, f"Successfully switched to {target} (PID: {new_proc.pid})"


def _acquire_restart_lock() -> Optional[int]:
    """Acquire a non-blocking lock dedicated to shell restart.

    Decoupled from the global nyxuri.lock so an open TUI does not block
    Mod+Alt+R, while rapid repeated presses cannot race each other.
    """
    state_dir = shell_state_dir()
    try:
        state_dir.mkdir(parents=True, exist_ok=True)
        lock_path = state_dir / "shell-restart.lock"
        fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
    except OSError:
        return None
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except (BlockingIOError, OSError):
        try:
            os.close(fd)
        except OSError:
            pass
        return -1
    return fd


def _release_restart_lock(fd: Optional[int]) -> None:
    if fd is None or fd < 0:
        return
    try:
        fcntl.flock(fd, fcntl.LOCK_UN)
    except OSError:
        pass
    try:
        os.close(fd)
    except OSError:
        pass


def restart_shell(timeout: float = READY_TIMEOUT_COLD) -> Tuple[bool, str]:
    """Hard-restart the desktop shell that is currently running.

    Deliberately narrower than hot_switch_shell(): this verb never rewrites
    the ledger, and it refuses an ambiguous field instead of picking a winner.
    Restarting is recovery, not preference management — a crashed field is
    resolved by an explicit `nyxuri shell switch`, so the user decides which
    shell survives.
    """
    started = time.monotonic()
    if not os.environ.get("WAYLAND_DISPLAY"):
        return False, "No graphical Wayland session active; nothing to restart"

    lock_fd = _acquire_restart_lock()
    if lock_fd == -1:
        return False, "Shell restart is already in progress"
    try:
        return _restart_shell_unlocked(started, timeout=timeout)
    finally:
        _release_restart_lock(lock_fd)


def _restart_shell_unlocked(started: float, *, timeout: float = READY_TIMEOUT_COLD) -> Tuple[bool, str]:
    instances = probe_running_shells()
    kinds = sorted({name for name, _pid in instances})
    if not kinds:
        return False, "No running shell instance found (see `nyxuri shell status`)"
    if len(kinds) > 1:
        return False, (
            f"Cannot restart an ambiguous field ({', '.join(kinds)} both running); "
            "resolve it with `nyxuri shell switch <target>` first"
        )

    target = kinds[0]
    ok, target_bin, err = preflight_shell(target)
    if not ok:
        write_startup_record(
            intended=target, actual=target, result="failed", stage="PREFLIGHT",
            reason=err, log_path=str(shell_log_path(target)), source="restart",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        return False, f"Preflight failed: {err}"

    if is_shell_locked(target, target_bin):
        return False, "Cannot restart the shell while screen is locked (security invariant violated)"

    if not stop_all_shell_instances(target, target_bin, timeout=2.5):
        write_startup_record(
            intended=target, actual=target, result="failed", stage="STOP",
            reason=f"Failed to stop every running {target} instance",
            log_path=str(shell_log_path(target)), source="restart",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        return False, f"Failed to stop every running {target} instance; restart aborted"

    try:
        new_proc = spawn_shell(target, target_bin)
    except Exception as exc:
        write_startup_record(
            intended=target, actual="none", result="failed", stage="SPAWN",
            reason=str(exc), log_path=str(shell_log_path(target)), source="restart",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        return False, f"Failed to spawn {target}: {exc}"

    if not wait_shell_ready(target, new_proc, target_bin, timeout=timeout):
        exit_code = new_proc.poll()
        stage = "EARLY_EXIT" if exit_code is not None else "READY_TIMEOUT"
        reason = (
            f"{target} exited prematurely with code {exit_code}"
            if exit_code is not None
            else f"{target} failed the {timeout:.1f}s readiness probe"
        )
        write_startup_record(
            intended=target, actual="none", result="failed", stage=stage,
            reason=reason, exit_code=exit_code,
            log_path=str(shell_log_path(target)), source="restart",
            elapsed_ms=int((time.monotonic() - started) * 1000),
        )
        # A shell that never reported ready did not restart. Sweep the field so
        # the next attempt does not inherit a half-dead instance.
        _terminate_spawned_proc(new_proc)
        stop_all_shell_instances(target, target_bin, timeout=1.5)
        log_path = shell_log_path(target)
        tail = read_shell_log_tail(target, max_lines=5)
        tail_note = f" Last log: {' | '.join(tail)}" if tail else ""
        if exit_code is not None:
            return False, (
                f"{target} exited prematurely with code {exit_code}. "
                f"See {log_path}.{tail_note}"
            )
        return False, (
            f"{target} failed the {timeout:.1f}s readiness probe and was stopped again. "
            f"See {log_path}.{tail_note}"
        )

    write_startup_record(
        intended=target, actual=target, result="ready", stage="READY", exit_code=0,
        log_path=str(shell_log_path(target)), source="restart",
        elapsed_ms=int((time.monotonic() - started) * 1000),
    )
    return True, f"{target} restarted (PID: {new_proc.pid})"


# --- Shell Event Bridge ---

def _shell_dir_from_bin(bin_path: str) -> Optional[Path]:
    return shell_paths._shell_dir_from_bin(bin_path)


def shell_ipc_dir(pid: Optional[int] = None) -> Optional[Path]:
    return shell_paths._shell_ipc_dir(
        pid, resolve_bin=resolve_custom_bin, dir_from_bin=_shell_dir_from_bin
    )


def running_shell_dir() -> Optional[Path]:
    return shell_paths.running_shell_dir(
        probe=probe_running_shells, ipc_dir=shell_ipc_dir
    )


def probe_nyxuri_shell_runtime(pid: Optional[int] = None, timeout: float = 1.5) -> Optional[dict]:
    """Query live nyxuri-shell startup stage, unit counts, and circuit-breaker state via IPC."""
    shell_dir = shell_ipc_dir(pid) if pid is not None else running_shell_dir()
    if shell_dir is None:
        return None
    raw = _ipc_call_direct(shell_dir, ["shell", "status"], timeout=timeout)
    if not raw:
        return None
    try:
        parsed = json.loads(raw)
    except ValueError:
        last_line = raw.splitlines()[-1].strip() if raw.splitlines() else ""
        try:
            parsed = json.loads(last_line)
        except ValueError:
            return None
    return parsed if isinstance(parsed, dict) else None


def notify_plugin_changed(plugin_id: str, state: str) -> None:
    """Deliver one plugin-changed event; best-effort by contract (§6).

    The event carries no payload — the Shell re-reads the state store as the
    single source of truth and projects it. Without a running nyxuri-shell
    this is a no-op returning before any subprocess is spawned.
    """
    running = [pid for name, pid in probe_running_shells() if name == "nyxuri-shell"]
    if not running:
        return
    shell_dir = running_shell_dir()
    if shell_dir is None:
        shell_dir = shell_ipc_dir()
    if shell_dir is None:
        log_msg("WARN", f"plugin-changed for {plugin_id}: shell dir not resolvable")
        return
    _ipc_call_direct(shell_dir, ["unit", "reload"], timeout=1.5)


def wire() -> None:
    """Inject the delivery into the engine's event port."""
    engine.set_event_sink(notify_plugin_changed)
