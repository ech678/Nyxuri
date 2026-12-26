from __future__ import annotations

import os
import shutil
from pathlib import Path
from typing import Callable, Optional, Tuple

from nyxuri.state.store import custom_shell_bin


def find_default_custom_bin() -> str:
    """Discover default nyxuri-shell binary from repo or PATH."""
    repo_root = Path(__file__).resolve().parent.parent.parent
    local_script = repo_root / "shell" / "nyxuri-shell"
    if local_script.is_file() and os.access(local_script, os.X_OK):
        return str(local_script)

    from_path = shutil.which("nyxuri-shell")
    if from_path and os.path.isfile(from_path) and os.access(from_path, os.X_OK):
        return from_path

    return ""


def resolve_custom_bin(specified_bin: Optional[str] = None) -> str:
    """Resolve effective nyxuri-shell executable path."""
    if specified_bin and specified_bin.strip():
        candidate = specified_bin.strip()
        return candidate

    from_env = os.environ.get("NYXURI_CUSTOM_SHELL_BIN")
    if from_env and from_env.strip():
        return from_env.strip()

    recorded = custom_shell_bin()
    if recorded and recorded.strip():
        return recorded.strip()

    return find_default_custom_bin()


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


def probe_running_shells(
    *,
    resolve_bin: Optional[Callable[[], str]] = None,
    find_pids_fn: Optional[Callable[[str], list[int]]] = None,
) -> "list[Tuple[str, int]]":
    """Inventory every running shell instance of both kinds.

    probe_running_shell() answers "what is running"; this answers "what is
    ALL running". A crashed switch can leave both shells alive, and a switch
    may only declare a clean field after removing every non-target instance.
    """
    resolve_bin = resolve_bin or resolve_custom_bin
    find_pids_fn = find_pids_fn or find_pids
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
        for raw in (resolve_bin(), str(Path(__file__).resolve().parent.parent.parent / "shell")):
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
                return None
            # Argv fallback: the running shell may have no `-p` left to read.
            if is_nyxuri_shell_env(pid):
                return "nyxuri-shell"
            return None
        if (prog == "noctalia" or args[0].endswith("/noctalia")) and "python" not in prog:
            if "greeter" not in cmd:
                return "noctalia"
        return None

    candidate_pids = sorted(set(
        find_pids_fn("qs") + find_pids_fn("quickshell") + find_pids_fn("nyxuri-shell") + find_pids_fn("noctalia")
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


def _shell_dir_from_bin(bin_path: str) -> Optional[Path]:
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


def _shell_ipc_dir(
    pid: Optional[int] = None,
    *,
    resolve_bin: Optional[Callable[[], str]] = None,
    dir_from_bin: Optional[Callable[[str], Optional[Path]]] = None,
) -> Optional[Path]:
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
    bin_path = (resolve_bin or resolve_custom_bin)()
    if not bin_path:
        return None
    return (dir_from_bin or _shell_dir_from_bin)(bin_path)


def running_shell_dir(
    *,
    probe: Optional[Callable[[], "list[Tuple[str, int]]"]] = None,
    ipc_dir: Optional[Callable[[Optional[int]], Optional[Path]]] = None,
) -> Optional[Path]:
    """Resolve the shell tree of a live nyxuri-shell process, if any."""
    for name, pid in (probe or probe_running_shells)():
        if name != "nyxuri-shell":
            continue
        found = (ipc_dir or _shell_ipc_dir)(pid)
        if found is not None:
            return found
    return None
