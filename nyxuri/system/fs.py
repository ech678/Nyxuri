"""Single choke point for destructive filesystem operations and atomic file writes."""

from __future__ import annotations

import os
import shutil
import tempfile
from pathlib import Path
from typing import Optional


def remove_path(path: Path, *, ignore_errors: bool = True) -> None:
    """Remove a path without following a top-level symlink."""
    try:
        if path.is_symlink():
            path.unlink(missing_ok=True)
        elif path.is_dir():
            shutil.rmtree(path, ignore_errors=ignore_errors)
        else:
            path.unlink(missing_ok=True)
    except OSError:
        if not ignore_errors:
            raise


def remove_tree(path: Path, *, ignore_errors: bool = False) -> None:
    """Remove a directory tree."""
    shutil.rmtree(path, ignore_errors=ignore_errors)


def unlink_path(path: Path, *, missing_ok: bool = True) -> None:
    """Unlink a file or symlink."""
    path.unlink(missing_ok=missing_ok)


def unlink_at(name: str, *, dir_fd: int) -> None:
    """Unlink a direct child entry relative to an open directory descriptor."""
    os.unlink(name, dir_fd=dir_fd)


def atomic_write_bytes(
    path: Path,
    data: bytes,
    *,
    mode: Optional[int] = None,
    fsync: bool = False,
) -> None:
    """Atomically write bytes via a sibling temp file and ``os.replace``."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, raw_tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=".tmp")
    tmp = Path(raw_tmp)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            if fsync:
                handle.flush()
                os.fsync(handle.fileno())
        if mode is not None:
            os.chmod(tmp, mode)
        os.replace(tmp, path)
        if fsync:
            dir_fd = os.open(path.parent, os.O_DIRECTORY)
            try:
                os.fsync(dir_fd)
            finally:
                os.close(dir_fd)
    except BaseException:  # boundary: unlink temp file before re-raising
        tmp.unlink(missing_ok=True)
        raise


def atomic_write_text(
    path: Path,
    content: str,
    *,
    encoding: str = "utf-8",
    mode: Optional[int] = None,
    fsync: bool = False,
) -> None:
    """Atomically write text via a sibling temp file and ``os.replace``."""
    atomic_write_bytes(path, content.encode(encoding), mode=mode, fsync=fsync)
