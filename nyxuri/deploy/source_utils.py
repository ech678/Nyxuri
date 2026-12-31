import os
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Mapping, Optional, Sequence

from nyxuri.system.env import is_safe_leaf_name, log_msg
from nyxuri.system.proc import run_cmd

GIT_TIMEOUT_RC = 124
GIT_SPAWN_ERROR_RC = 127


@dataclass(frozen=True)
class GitOutput:
    returncode: int
    stdout: str = ""
    stderr: str = ""
    error: str = ""
    timed_out: bool = False


def is_valid_plugin_id(name: str) -> bool:
    """True iff ``name`` is a safe, non-reserved plugin id (bare or dotted)."""
    if not isinstance(name, str) or not name or name != name.strip():
        return False
    if name.startswith(("shell.", "nyxuri.")):
        return False
    return is_safe_leaf_name(name)


def _git_env() -> dict[str, str]:
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def git_output(
    args: Sequence[str],
    *,
    cwd: Any = None,
    timeout: float = 60.0,
    env: Optional[Mapping[str, str]] = None,
) -> GitOutput:
    run_env = dict(os.environ)
    if env:
        run_env.update(env)
    try:
        res = run_cmd(
            ["git", *args],
            cwd=cwd,
            capture_output=True,
            text=True,
            check=False,
            env=run_env,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        return GitOutput(returncode=GIT_TIMEOUT_RC, error=str(exc), timed_out=True)
    except OSError as exc:
        return GitOutput(returncode=GIT_SPAWN_ERROR_RC, error=str(exc))
    return GitOutput(
        returncode=res.returncode,
        stdout=res.stdout or "",
        stderr=res.stderr or "",
    )


def _git(dir_: Path, *args: str, timeout: float = 60) -> Optional[GitOutput]:
    res = git_output(args, cwd=dir_, timeout=timeout, env=_git_env())
    if res.timed_out or res.error:
        if res.timed_out:
            log_msg("WARN", f"Command timed out after {timeout}s: git")
        else:
            log_msg("WARN", "Command not available: git")
        return None
    return res


def _git_ok(dir_: Path, *args: str, timeout: float = 60) -> bool:
    res = _git(dir_, *args, timeout=timeout)
    return res is not None and res.returncode == 0


def _git_out(dir_: Path, *args: str, timeout: float = 60) -> str:
    res = _git(dir_, *args, timeout=timeout)
    return (res.stdout or "").strip() if res is not None and res.returncode == 0 else ""


def _normalize_subpath(subpath: str) -> str:
    """Validate and normalize a relative collection-repo plugin subpath."""
    if "\\" in subpath:
        raise ValueError(f"unsafe subpath '{subpath}'")
    raw = subpath.strip().strip("/")
    if not raw:
        return ""
    parts = [p for p in raw.split("/") if p]
    if not parts or any(not is_safe_leaf_name(p) or p in (".git", ".github") for p in parts):
        raise ValueError(f"unsafe subpath '{subpath}'")
    return "/".join(parts)


def _split_source_spec(source: str, subpath: str = "") -> tuple[str, str]:
    """Split ``<git-url>#<subpath>`` unless explicit ``subpath`` or local path."""
    if subpath:
        return source, _normalize_subpath(subpath)
    if not Path(source).expanduser().exists() and "#" in source:
        url, raw_sub = source.rsplit("#", 1)
        if not url:
            raise ValueError(f"missing repository URL in '{source}'")
        return url, _normalize_subpath(raw_sub)
    return source, ""
