
from __future__ import annotations

from pathlib import Path

IGNORED_PARTS = frozenset({"references", "vendor", "__pycache__", ".git", "build", "local"})


def live_files(root: Path, suffixes: tuple[str, ...] = ()) -> list[Path]:
    root = Path(root)
    selected = []
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        relative = path.relative_to(root)
        if any(part in IGNORED_PARTS for part in relative.parts):
            continue
        if suffixes and not path.name.endswith(suffixes):
            continue
        selected.append(path)
    return selected
