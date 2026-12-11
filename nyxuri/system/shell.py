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

import json
import os
import shutil
import signal
import subprocess
import time
from pathlib import Path
from typing import Optional, Tuple

from nyxuri.state.store import active_shell, custom_shell_bin, set_shell

READY_TIMEOUT_COLD = 60.0
READY_TIMEOUT_WARM = 20.0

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
    from nyxuri.system.pkg import DependencyProbe

    probe = DependencyProbe()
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
    """Normalize shell slot names, accepting aliases 'custom' and 'nyxuri'."""
    s = str(name).strip().lower()
    if s in ("custom", "nyxuri", "nyxuri-shell"):
        return "nyxuri-shell"
    if s == "noctalia":
        return "noctalia"
    return s


def find_default_custom_bin() -> str:
    """Discover default nyxuri-shell binary from repo or PATH."""
    repo_root = Path(__file__).resolve().parent.parent.parent
    local_script = repo_root / "shell" / "nyxuri-shell"
    if local_script.is_file() and os.access(local_script, os.X_OK):
        return str(local_script)

    legacy_script = repo_root / "shell" / "bin" / "nyxuri-shell"
    if legacy_script.is_file() and os.access(legacy_script, os.X_OK):
        return str(legacy_script)

    from_path = shutil.which("nyxuri-shell")
    if from_path and os.path.isfile(from_path) and os.access(from_path, os.X_OK):
        return from_path

    return ""


find_default_shell_bin = find_default_custom_bin


def resolve_custom_bin(specified_bin: Optional[str] = None) -> str:
    """Resolve effective nyxuri-shell executable path."""
    if specified_bin and specified_bin.strip():
        candidate = specified_bin.strip()
        # Self-healing for explicit legacy path
        if candidate.endswith("/shell/bin/nyxuri-shell") and not os.path.isfile(candidate):
            healed = candidate.replace("/shell/bin/nyxuri-shell", "/shell/nyxuri-shell")
            if os.path.isfile(healed) and os.access(healed, os.X_OK):
                return healed
        return candidate

    from_env = os.environ.get("NYXURI_CUSTOM_SHELL_BIN")
    if from_env and from_env.strip():
        candidate = from_env.strip()
        if candidate.endswith("/shell/bin/nyxuri-shell") and not os.path.isfile(candidate):
            healed = candidate.replace("/shell/bin/nyxuri-shell", "/shell/nyxuri-shell")
            if os.path.isfile(healed) and os.access(healed, os.X_OK):
                return healed
        return candidate

    recorded = custom_shell_bin()
    if recorded and recorded.strip():
        candidate = recorded.strip()
        if candidate.endswith("/shell/bin/nyxuri-shell") and not os.path.isfile(candidate):
            healed = candidate.replace("/shell/bin/nyxuri-shell", "/shell/nyxuri-shell")
            if os.path.isfile(healed) and os.access(healed, os.X_OK):
                return healed
        return candidate

    return find_default_custom_bin()


resolve_shell_bin = resolve_custom_bin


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


def find_pids(pattern: str) -> list[int]:
    """Find running process IDs matching pattern using pure Python /proc parsing."""
    pids = []
    proc_dir = Path("/proc")
    if not proc_dir.is_dir():
        return pids

    for entry in proc_dir.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            cmdline_file = entry / "cmdline"
            if not cmdline_file.is_file():
                continue
            raw = cmdline_file.read_bytes()
            cmd = raw.replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip()
            if pattern in cmd and os.getpid() != int(entry.name):
                pids.append(int(entry.name))
        except (PermissionError, ProcessLookupError, FileNotFoundError):
            continue
    return pids


def probe_running_shells() -> "list[Tuple[str, int]]":
    """Inventory every running shell instance of both kinds.

    probe_running_shell() answers "what is running"; this answers "what is
    ALL running". A crashed switch can leave both shells alive, and a switch
    may only declare a clean field after removing every non-target instance.
    """
    instances: "list[Tuple[str, int]]" = []
    # Exclude only this process — never the parent. When the RUNNING shell
    # dispatches a plugin switch (PluginControlService), this CLI's parent IS
    # the qs instance the bridge must notify; excluding getppid() turned
    # every shell-originated plugin-changed delivery into a silent no-op
    # (2026-10-17 acceptance regression: toggles landed the state store but the
    # desktop never re-projected). The wrapper exec's into qs, so a parent
    # is never a lingering wrapper script, and non-shell parents (terminals,
    # test runners) are filtered by classify() anyway.
    my_pids = {os.getpid()}

    def nyxuri_shell_dirs() -> "set[Path]":
        dirs: "set[Path]" = set()
        for raw in (resolve_custom_bin(), str(Path(__file__).resolve().parent.parent.parent / "shell")):
            if not raw:
                continue
            path = Path(raw)
            for probe in (path, path.parent):
                try:
                    resolved = probe.resolve()
                except OSError:
                    continue
                if resolved.is_dir():
                    dirs.add(resolved)
        return dirs

    known_shell_dirs = nyxuri_shell_dirs()

    def qs_profile(args: "list[str]") -> "str | None":
        for index, arg in enumerate(args):
            if arg == "-p" and index + 1 < len(args):
                return args[index + 1]
            if arg.startswith("-p") and len(arg) > 2:
                return arg[2:]
            if arg.startswith("--path="):
                return arg.split("=", 1)[1]
        return None

    def is_nyxuri_shell_env(pid: int) -> bool:
        """Identify a shell whose argv lost its `-p <dir>` flag.

        Quickshell can end up as a bare `/usr/bin/quickshell` (crash-recovery
        child, process-title rewrite), and argv is then useless for
        classification. The wrapper always exports both markers, so exactly
        those two are required to avoid mistaking an unrelated quickshell for
        ours. Reading another same-user process's environ is allowed.
        """
        try:
            raw = Path(f"/proc/{pid}/environ").read_bytes()
        except (PermissionError, ProcessLookupError, FileNotFoundError):
            return False
        markers = (b"NYXURI_ORIGINAL_CACHE_HOME=", b"NYXURI_SHELL_GENERATED_HOME=")
        return all(marker in raw for marker in markers)

    def classify(pid: int, args: "list[str]") -> "str | None":
        prog = Path(args[0]).name
        cmd = " ".join(args)
        if any(bad in cmd for bad in ["nyxuri shell", "test_shell", "pytest", "shell_switcher"]):
            return None
        if prog in ("qs", "quickshell", "nyxuri-shell"):
            if any(sub in args for sub in ["ipc", "kill", "--stop", "--check-ready", "--status", "--stage"]):
                return None
            if prog == "nyxuri-shell":
                return "nyxuri-shell"
            profile = qs_profile(args)
            if profile:
                try:
                    if Path(profile).resolve() in known_shell_dirs:
                        return "nyxuri-shell"
                except OSError:
                    pass
            # Argv fallback: the running shell may have no `-p` left to read.
            if is_nyxuri_shell_env(pid):
                return "nyxuri-shell"
            return None
        if (prog == "noctalia" or args[0].endswith("/noctalia")) and "python" not in prog:
            if "greeter" not in cmd:
                return "noctalia"
        return None

    candidate_pids = sorted(set(
        find_pids("qs") + find_pids("quickshell") + find_pids("nyxuri-shell") + find_pids("noctalia")
    ))
    for pid in candidate_pids:
        if pid in my_pids:
            continue
        try:
            raw = Path(f"/proc/{pid}/cmdline").read_bytes()
            args = [a.decode("utf-8", errors="ignore") for a in raw.split(b"\x00") if a]
            if not args:
                continue
            kind = classify(pid, args)
            if kind:
                instances.append((kind, pid))
        except Exception:
            continue
    return instances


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
    """Return True if /proc/<pid>/stat reports the process as zombie or dead."""
    try:
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return False
    rparen = stat.rfind(")")
    if rparen == -1:
        return False
    rest = stat[rparen + 1:].lstrip()
    return bool(rest) and rest[0] in ("Z", "X")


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
    if norm == "nyxuri-shell":
        effective_bin = bin_path or resolve_shell_bin()
        if effective_bin and os.path.isfile(effective_bin) and os.access(effective_bin, os.X_OK):
            try:
                subprocess.run([effective_bin, "--stop"], timeout=1.0, capture_output=True, check=False)
            except Exception:
                pass

    if not pid:
        return True

    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        return True
    except Exception:
        pass

    deadline = time.time() + timeout
    while time.time() < deadline:
        if _pid_exited(pid):
            return True
        time.sleep(0.1)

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
        time.sleep(0.1)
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
        effective_bin = bin_path or resolve_shell_bin()
        shell_dir = None
        if effective_bin:
            p = Path(effective_bin).resolve()
            if (p.parent / "shell.qml").is_file():
                shell_dir = p.parent
            elif (p.parent.parent / "shell.qml").is_file():
                shell_dir = p.parent.parent
        if shell_dir and (shell_dir / "shell.qml").is_file():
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
    """Ensure central gateway scripts are deployed and backward-compatible across compositors."""
    from nyxuri.system.compositors import COMPOSITORS
    from nyxuri.system.env import get_env
    env = get_env()

    # 1. Resolve central source scripts (nyxuri/data/scripts/)
    data_scripts_dir = Path(__file__).resolve().parent.parent / "data" / "scripts"
    if not data_scripts_dir.is_dir() and hasattr(env, "repo_dir"):
        data_scripts_dir = env.repo_dir / "nyxuri" / "data" / "scripts"

    central_dest_dir = env.config_dir / "nyxuri" / "scripts"
    central_dest_dir.mkdir(parents=True, exist_ok=True)

    gateway_scripts = ("session-shell.sh", "shell-action.sh")
    for script_name in gateway_scripts:
        src = data_scripts_dir / script_name
        dest = central_dest_dir / script_name
        if src.is_file():
            _atomic_sync_script(src, dest)

    # 2. Backward compatibility: if legacy compositor scripts dir exists in ~/.config,
    # maintain compatible executable copies so old user shortcuts continue working.
    for comp in COMPOSITORS.values():
        if not comp.scripts_subpath:
            continue
        legacy_dir = env.config_dir / comp.scripts_subpath
        if not legacy_dir.is_dir():
            continue

        for script_name in gateway_scripts:
            central_script = central_dest_dir / script_name
            legacy_dest = legacy_dir / script_name
            if central_script.is_file():
                _atomic_sync_script(central_script, legacy_dest)

    try:
        from nyxuri.system.env import ensure_nyxuri_shell_symlink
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
            from nyxuri.system.theme import _nyxuri_shell_ipc
            val = _nyxuri_shell_ipc(["theme", "status"], timeout=1.0)
            if val in ("dark", "light"):
                mode = val
        except Exception:
            pass

    if mode is None:
        try:
            from nyxuri.system.shell_config import load_shell_config
            data = load_shell_config()
            val = data.get("theme", {}).get("mode")
            if val in ("dark", "light"):
                mode = val
        except Exception:
            pass

    if mode is None:
        try:
            from nyxuri.system.theme import _mode_from_system
            mode = _mode_from_system()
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
            from nyxuri.system.shell_config import load_shell_config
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

    if not wallpaper:
        try:
            from nyxuri.system.env import get_env
            env = get_env()
            for candidate in (env.state_dir / "current_wallpaper",
                              env.config_dir / "nyxuri" / "current_wallpaper",
                              Path.home() / ".cache" / "current_wallpaper"):
                if candidate.is_file():
                    content = candidate.read_text(encoding="utf-8").strip()
                    if content and os.path.exists(content):
                        wallpaper = content
                        break
        except Exception:
            pass

    return mode, wallpaper


def handoff_theme_state(target: str, mode: Optional[str], wallpaper: Optional[str]) -> None:
    """Propagate the captured theme mode and wallpaper into the newly ready target shell."""
    norm = normalize_shell_name(target)
    if norm == "nyxuri-shell":
        try:
            from nyxuri.system.theme import _nyxuri_shell_ipc
            if mode in ("dark", "light"):
                _nyxuri_shell_ipc(["theme", "set", mode], timeout=2.0)
            if wallpaper and os.path.exists(wallpaper):
                _nyxuri_shell_ipc(["wallpaper", "set", wallpaper], timeout=2.0)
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
        from nyxuri.system.theme import sync
        sync(mode or "sync")
    except Exception:
        pass


def hot_switch_shell(target: str, custom_bin_override: Optional[str] = None) -> Tuple[bool, str]:
    """Execute end-to-end atomic hot-switch state machine between shells.

    Returns:
        (success, message)
    """
    in_wayland = bool(os.environ.get("WAYLAND_DISPLAY"))
    target = normalize_shell_name(target)
    ok, target_bin, err = preflight_shell(target, custom_bin_override)
    if not ok:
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
        old_bin = resolve_shell_bin()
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
        try:
            new_proc.terminate()
            time.sleep(0.2)
            if new_proc.poll() is None:
                new_proc.kill()
                new_proc.wait(timeout=1.0)
        except Exception:
            pass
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
        return False, fail_msg

    # Successfully verified: commit state and hand off theme state
    set_shell(target, target_bin if target == "nyxuri-shell" else None)
    handoff_theme_state(target, captured_mode, captured_wallpaper)
    return True, f"Successfully switched to {target} (PID: {new_proc.pid})"


def restart_shell(timeout: float = READY_TIMEOUT_COLD) -> Tuple[bool, str]:
    """Hard-restart the desktop shell that is currently running.

    Deliberately narrower than hot_switch_shell(): this verb never rewrites
    the ledger, and it refuses an ambiguous field instead of picking a winner.
    Restarting is recovery, not preference management — a crashed field is
    resolved by an explicit `nyxuri shell switch`, so the user decides which
    shell survives.
    """
    if not os.environ.get("WAYLAND_DISPLAY"):
        return False, "No graphical Wayland session active; nothing to restart"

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
        return False, f"Preflight failed: {err}"

    if is_shell_locked(target, target_bin):
        return False, "Cannot restart the shell while screen is locked (security invariant violated)"

    if not stop_all_shell_instances(target, target_bin, timeout=2.5):
        return False, f"Failed to stop every running {target} instance; restart aborted"

    try:
        new_proc = spawn_shell(target, target_bin)
    except Exception as exc:
        return False, f"Failed to spawn {target}: {exc}"

    if not wait_shell_ready(target, new_proc, target_bin, timeout=timeout):
        # A shell that never reported ready did not restart. Sweep the field so
        # the next attempt does not inherit a half-dead instance.
        try:
            new_proc.terminate()
            time.sleep(0.2)
            if new_proc.poll() is None:
                new_proc.kill()
                new_proc.wait(timeout=1.0)
        except Exception:
            pass
        stop_all_shell_instances(target, target_bin, timeout=1.5)
        log_path = shell_log_path(target)
        tail = read_shell_log_tail(target, max_lines=5)
        tail_note = f" Last log: {' | '.join(tail)}" if tail else ""
        return False, (
            f"{target} failed the {timeout:.1f}s readiness probe and was stopped again. "
            f"See {log_path}.{tail_note}"
        )

    return True, f"{target} restarted (PID: {new_proc.pid})"


# --- Shell Event Bridge ---

def _shell_ipc_dir(pid: Optional[int] = None) -> Optional[Path]:
    """The shell config dir a Quickshell IPC call must target (marker: shell.qml)."""
    if pid is not None:
        try:
            raw = Path(f"/proc/{pid}/cmdline").read_bytes()
        except OSError:
            raw = b""
        parts = [part.decode("utf-8", "replace") for part in raw.split(b"\0") if part]
        for index, part in enumerate(parts):
            if part != "-p" or index + 1 >= len(parts):
                continue
            candidate = Path(parts[index + 1])
            if (candidate / "shell.qml").is_file():
                return candidate
    bin_path = resolve_custom_bin()
    if not bin_path:
        return None
    try:
        resolved = Path(bin_path).resolve()
    except OSError:
        return None
    for candidate in (resolved.parent, resolved.parent.parent):
        if (candidate / "shell.qml").is_file():
            return candidate
    return None


def running_shell_dir() -> Optional[Path]:
    """Resolve the shell tree of a live nyxuri-shell process, if any."""
    for name, pid in probe_running_shells():
        if name != "nyxuri-shell":
            continue
        found = _shell_ipc_dir(pid)
        if found is not None:
            return found
    return None


def probe_nyxuri_shell_runtime(pid: Optional[int] = None, timeout: float = 1.5) -> Optional[dict]:
    """Query live nyxuri-shell startup stage, unit counts, and circuit-breaker state via IPC."""
    shell_dir = _shell_ipc_dir(pid) if pid is not None else running_shell_dir()
    if shell_dir is None:
        return None
    try:
        res = subprocess.run(
            ["qs", "-p", str(shell_dir), "ipc", "call", "shell", "status"],
            timeout=timeout, capture_output=True, text=True, check=False,
        )
    except Exception:
        return None
    if res.returncode != 0 or not res.stdout:
        return None
    raw = res.stdout.strip()
    try:
        parsed = json.loads(raw)
    except ValueError:
        # Some qs builds emit log lines before the JSON line; check the last line.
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
    from nyxuri.system.env import log_msg
    running = [pid for name, pid in probe_running_shells() if name == "nyxuri-shell"]
    if not running:
        return
    shell_dir = running_shell_dir()
    if shell_dir is None:
        shell_dir = _shell_ipc_dir()
    if shell_dir is None:
        log_msg("WARN", f"plugin-changed for {plugin_id}: shell dir not resolvable")
        return
    subprocess.run(
        ["qs", "-p", str(shell_dir), "ipc", "call", "unit", "reload"],
        timeout=1.5, capture_output=True, check=False,
    )


def wire() -> None:
    """Inject the delivery into the engine's event port."""
    from nyxuri.deploy import engine
    engine.set_event_sink(notify_plugin_changed)
