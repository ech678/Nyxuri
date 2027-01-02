from __future__ import annotations

import os
import shutil
from pathlib import Path
from typing import Callable, Optional, Tuple

from nyxuri.state.store import custom_shell_bin

QS_RS_DEFAULT_BIN = Path("/opt/qs-rs/bin/qs")


def is_qs_rs_bin(path: Optional[str]) -> bool:
    """Return True when path refers to a qs-rs binary or bundled runtime."""
    if not path:
        return False
    for candidate in (Path(path),):
        if candidate.name == "qs-rs" or "qs-rs" in candidate.parts:
            return True
        try:
            resolved = candidate.resolve()
        except OSError:
            continue
        if resolved.name == "qs-rs" or "qs-rs" in resolved.parts:
            return True
    return False


def resolve_qs_bin(
    *,
    which: Optional[Callable[[str], Optional[str]]] = None,
    qs_rs_bin: Optional[Path] = None,
) -> Optional[str]:
    """Resolve active runtime: QS_BIN -> /opt/qs-rs/bin/qs -> qs-rs -> qs."""
    qs_override = os.environ.get("QS_BIN", "").strip()
    if qs_override and os.path.isfile(qs_override) and os.access(qs_override, os.X_OK):
        return qs_override
    target_qs_rs = QS_RS_DEFAULT_BIN if qs_rs_bin is None else qs_rs_bin
    if target_qs_rs.is_file() and os.access(target_qs_rs, os.X_OK):
        return str(target_qs_rs)
    which_fn = shutil.which if which is None else which
    for name in ("qs-rs", "qs"):
        found = which_fn(name)
        if found and os.path.isfile(found) and os.access(found, os.X_OK):
            return found
    return None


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


def _known_shell_dirs(resolve_bin: Callable[[], str]) -> "set[Path]":
    dirs: "set[Path]" = set()
    for raw in (resolve_bin(), str(Path(__file__).resolve().parent.parent.parent / "shell")):
        if not raw:
            continue
        for probe in (Path(raw), Path(raw).parent):
            try:
                resolved = probe.resolve()
            except OSError:
                continue
            if resolved.is_dir():
                dirs.add(resolved)
    return dirs


def _qs_profile_arg(args: "list[str]") -> "str | None":
    for index, arg in enumerate(args):
        if arg == "-p" and index + 1 < len(args):
            return args[index + 1]
        if arg.startswith("-p") and len(arg) > 2:
            return arg[2:]
        if arg.startswith("--path="):
            return arg.split("=", 1)[1]
    return None


def _is_nyxuri_shell_env(pid: int) -> bool:
    try:
        raw = Path(f"/proc/{pid}/environ").read_bytes()
    except (PermissionError, ProcessLookupError, FileNotFoundError):
        return False
    return all(m in raw for m in (b"NYXURI_ORIGINAL_CACHE_HOME=", b"NYXURI_SHELL_GENERATED_HOME="))


def _classify_shell_pid(pid: int, args: "list[str]", known_dirs: "set[Path]") -> "str | None":
    prog = Path(args[0]).name
    cmd = " ".join(args)
    if any(bad in cmd for bad in ("nyxuri shell", "test_shell", "pytest", "shell_switcher")):
        return None
    if prog in ("qs", "qs-rs", "quickshell", "nyxuri-shell"):
        if any(sub in args for sub in ("ipc", "kill", "--stop", "--check-ready", "--status", "--stage")):
            return None
        if prog == "nyxuri-shell":
            return "nyxuri-shell"
        profile = _qs_profile_arg(args)
        if profile:
            try:
                return "nyxuri-shell" if Path(profile).resolve() in known_dirs else None
            except OSError:
                return None
        return "nyxuri-shell" if _is_nyxuri_shell_env(pid) else None
    if (prog == "noctalia" or args[0].endswith("/noctalia")) and "python" not in prog and "greeter" not in cmd:
        return "noctalia"
    return None


def probe_running_shells(
    *,
    resolve_bin: Optional[Callable[[], str]] = None,
    find_pids_fn: Optional[Callable[[str], list[int]]] = None,
) -> "list[Tuple[str, int]]":
    """Inventory every running shell instance of both kinds."""
    resolve_fn = resolve_bin or resolve_custom_bin
    find_fn = find_pids_fn or find_pids
    my_pid = os.getpid()
    known_dirs = _known_shell_dirs(resolve_fn)
    candidate_pids = sorted(set(
        find_fn("qs") + find_fn("qs-rs") + find_fn("quickshell") + find_fn("nyxuri-shell") + find_fn("noctalia")
    ))
    instances: "list[Tuple[str, int]]" = []
    for pid in candidate_pids:
        if pid == my_pid:
            continue
        try:
            raw = Path(f"/proc/{pid}/cmdline").read_bytes()
            args = [a.decode("utf-8", errors="ignore") for a in raw.split(b"\x00") if a]
            if not args:
                continue
            kind = _classify_shell_pid(pid, args, known_dirs)
            if kind:
                instances.append((kind, pid))
        except (OSError, ValueError):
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


def shell_ipc_dir(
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


_shell_ipc_dir = shell_ipc_dir


def running_shell_dir(
    *,
    probe: Optional[Callable[[], "list[Tuple[str, int]]"]] = None,
    ipc_dir: Optional[Callable[[Optional[int]], Optional[Path]]] = None,
) -> Optional[Path]:
    """Resolve the shell tree of a live nyxuri-shell process, if any."""
    for name, pid in (probe or probe_running_shells)():
        if name != "nyxuri-shell":
            continue
        found = (ipc_dir or shell_ipc_dir)(pid)
        if found is not None:
            return found
    return None
