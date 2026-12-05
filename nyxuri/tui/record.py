"""Formatting and sanitization helpers for TUI task logs and exit records."""

import re
import shutil
import sys
from contextlib import contextmanager
from typing import Optional

from nyxuri.system.width import truncate_display

COLUMN = 72

# Cursor homing / screen and line clears from the line-mode base: the TUI log
# only ever grows downward, so terminal-control escapes are stripped.
_SCREEN_CONTROL = re.compile(r"\x1b\[(?:H|J|2J|K|2K|\?25[hl])|\r(?!\n)")
_CLI_PREFIX = re.compile(r"^(\s*(?:\x1b\[[0-9;]*m)*)::\s+")
_CLI_BRACKET_MARK = re.compile(r"\[((?:\x1b\[[0-9;]*m)*)(✓|✗|!|·|•|\?)((?:\x1b\[[0-9;]*m)*)\]")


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
    """Turn legacy CLI output lines into clean TUI-native symbols."""
    cleaned = _SCREEN_CONTROL.sub("", line).rstrip()
    if not cleaned:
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
    def __init__(self, stream=None):
        self.stream = stream or sys.stdout

    def _size(self):
        return shutil.get_terminal_size((80, 24))

    def line(self, text: str = "") -> None:
        left, span = column(self._size().columns)
        body = truncate_display(text, span) if text else ""
        self.stream.write((" " * left + body).rstrip(" ") + "\n" if body else "\n")
        self.stream.flush()

    def step(self, title: str) -> None:
        self.line()
        self.line(f"● {title}")

    def result(self, kind: Optional[str], text: str) -> None:
        if kind == "skip":
            self.line(f"  └ {DIM}{text}{RESET}")
            return
        mark = MARKS.get(kind or "")
        self.line(f"  └ {mark} {text}" if mark else f"  └ {text}")

    @contextmanager
    def passthrough(self):
        """Engine prints inside this block land in the record, under the current step."""
        original = sys.stdout
        sys.stdout = _Indented(self, original)
        try:
            yield
        finally:
            sys.stdout.flush()
            sys.stdout = original


class _Indented:
    """A stdout stand-in: every finished line goes out on the record's left edge."""

    def __init__(self, record: Record, target):
        self.record = record
        self.target = target
        self.pending = ""

    def write(self, text: str) -> int:
        self.pending += _SCREEN_CONTROL.sub("", text)
        *lines, self.pending = self.pending.split("\n")
        left, _ = column(self.record._size().columns)
        for line in lines:
            body = line.strip()
            self.target.write(" " * left + line.rstrip() + "\n" if body else "\n")
        self.target.flush()
        return len(text)

    def flush(self) -> None:
        if self.pending:
            self.write("\n")
        self.target.flush()

    def isatty(self) -> bool:
        return self.target.isatty()

    def fileno(self) -> int:
        return self.target.fileno()

    @property
    def encoding(self):
        return getattr(self.target, "encoding", "utf-8")
