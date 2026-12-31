"""Single choke point for subprocess execution in ``nyxuri/``."""

from __future__ import annotations

import os
import subprocess
from typing import Any, Callable, Mapping, Optional, Sequence


def run_cmd(
    cmd: Sequence[str],
    *,
    timeout: Optional[float] = None,
    capture_output: Optional[bool] = None,
    text: bool = False,
    check: bool = False,
    cwd: str | os.PathLike[str] | None = None,
    env: Optional[Mapping[str, str]] = None,
    input: str | bytes | None = None,
    stdin: Any = None,
    stdout: Any = None,
    stderr: Any = None,
    errors: Optional[str] = None,
    pass_fds: Sequence[int] = (),
) -> subprocess.CompletedProcess[Any]:
    """Run an external command via argument vector without shell interpolation."""
    kwargs: dict[str, Any] = {"check": check}
    if timeout is not None:
        kwargs["timeout"] = timeout
    if capture_output is not None:
        kwargs["capture_output"] = capture_output
    if text:
        kwargs["text"] = True
    if cwd is not None:
        kwargs["cwd"] = cwd
    if env is not None:
        kwargs["env"] = env
    if input is not None:
        kwargs["input"] = input
    if stdin is not None:
        kwargs["stdin"] = stdin
    if stdout is not None:
        kwargs["stdout"] = stdout
    if stderr is not None:
        kwargs["stderr"] = stderr
    if errors is not None:
        kwargs["errors"] = errors
    if pass_fds:
        kwargs["pass_fds"] = tuple(pass_fds)
    return subprocess.run(list(cmd), **kwargs)


def timed_run(
    cmd: Sequence[str],
    timeout: float,
    *,
    on_warn: Optional[Callable[[str], None]] = None,
    **kw: Any,
) -> Optional[subprocess.CompletedProcess[Any]]:
    """Run a command with a bounded timeout, returning None on timeout or missing binary."""
    env = kw.get("env")
    kw["env"] = {**(os.environ if env is None else env), "PYTHONDONTWRITEBYTECODE": "1"}
    try:
        return subprocess.run(list(cmd), timeout=timeout, **kw)
    except subprocess.TimeoutExpired:
        if on_warn is not None:
            name = cmd[0] if cmd else "<empty>"
            on_warn(f"Command timed out after {timeout}s: {name}")
        return None
    except (FileNotFoundError, OSError):
        if on_warn is not None:
            name = cmd[0] if cmd else "<empty>"
            on_warn(f"Command not available: {name}")
        return None
