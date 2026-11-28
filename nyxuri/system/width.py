"""Display-width text helpers (CJK = 2 columns), shared by every surface."""

import re
import unicodedata
from typing import List

from nyxuri.system.env import Colors

ANSI_ESCAPE_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


def _char_width(ch: str) -> int:
    if unicodedata.combining(ch) or unicodedata.category(ch) in ("Cf", "Mn", "Me"):
        return 0
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def display_width(text: str) -> int:
    """Calculate the real physical terminal column width of a string (CJK = 2 cols)."""
    clean_text = ANSI_ESCAPE_RE.sub("", text)
    return sum(_char_width(ch) for ch in clean_text)


def pad_display(text: str, width: int) -> str:
    """Pad string with trailing spaces to achieve exact visual column alignment."""
    curr = display_width(text)
    if curr < width:
        return text + (" " * (width - curr))
    return text


def truncate_display(text: str, width: int, suffix: str = "…") -> str:
    """Clip ANSI-styled text to a physical terminal width without splitting CJK glyphs."""
    if width <= 0:
        return ""
    if display_width(text) <= width:
        return text

    suffix_width = display_width(suffix)
    if suffix_width > width:
        return truncate_display(suffix, width, suffix="")
    content_width = width - suffix_width
    output: List[str] = []
    used = 0
    pos = 0
    while pos < len(text):
        match = ANSI_ESCAPE_RE.match(text, pos)
        if match:
            output.append(match.group(0))
            pos = match.end()
            continue
        char = text[pos]
        char_width = _char_width(char)
        if used + char_width > content_width:
            break
        output.append(char)
        used += char_width
        pos += 1
    reset = Colors.RESET if ANSI_ESCAPE_RE.search(text) else ""
    return "".join(output) + suffix + reset
