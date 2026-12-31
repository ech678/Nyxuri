"""Formatting and sanitization helpers for TUI task logs and exit records."""

import re
import shutil
import sys
from typing import Any, Optional

from nyxuri.system.width import truncate_display

COLUMN = 72

# Cursor homing / screen and line clears from the line-mode base: the TUI log
# only ever grows downward, so terminal-control escapes are stripped.
_SCREEN_CONTROL = re.compile(r"\x1b\[(?:H|J|2J|K|2K|\?25[hl])|\r(?!\n)")
_CLI_PREFIX = re.compile(r"^(\s*(?:\x1b\[[0-9;]*m)*)::\s+")
_CLI_BRACKET_MARK = re.compile(r"\[((?:\x1b\[[0-9;]*m)*)(✓|✗|!|·|•|\?)((?:\x1b\[[0-9;]*m)*)\]")
_LONG_RULE = re.compile(r"^(?:\x1b\[[0-9;]*m)*\s*─{6,}\s*(?:\x1b\[[0-9;]*m)*$")


def is_ok(value: object) -> bool:
    """True when a task or engine return value indicates success."""
    if isinstance(value, bool):
        return value
    if isinstance(value, int):
        return value == 0
    return value is None

DIM = "\033[90m"
RESET = "\033[0m"
MARKS = {
    "ok": "\033[32m✓\033[0m",
    "fail": "\033[31m✗\033[0m",
    "warn": "\033[33m!\033[0m",
}


def sanitize_line(line: str) -> str:
    cleaned = _SCREEN_CONTROL.sub("", line).rstrip()
    if not cleaned or _LONG_RULE.match(cleaned):
        return ""
    cleaned = _CLI_PREFIX.sub(r"\1● ", cleaned)

    def _replace_mark(match: re.Match) -> str:
        pre, glyph, post = match.groups()
        if glyph == "•":
            glyph = "·"
        return f"{pre}{glyph}{post}"

    cleaned = _CLI_BRACKET_MARK.sub(_replace_mark, cleaned)
    return cleaned


def column(width: int) -> tuple:
    """(left margin, span) for a terminal width — Textual's centering, by hand."""
    inner = max(1, width - 2)
    span = min(COLUMN, inner)
    return 1 + (inner - span) // 2, span


class Record:
    def __init__(self, stream: Any = None) -> None:
        self.stream = stream or sys.stdout

    def _size(self) -> int:
        return shutil.get_terminal_size((80, 24))

    def line(self, text: str = "") -> None:
        left, span = column(self._size().columns)
        body = truncate_display(text, span) if text else ""
        self.stream.write((" " * left + body).rstrip(" ") + "\n" if body else "\n")
        self.stream.flush()

    def result(self, kind: Optional[str], text: str) -> None:
        if kind == "skip":
            self.line(f"  └ {DIM}{text}{RESET}")
            return
        mark = MARKS.get(kind or "")
        self.line(f"  └ {mark} {text}" if mark else f"  └ {text}")
