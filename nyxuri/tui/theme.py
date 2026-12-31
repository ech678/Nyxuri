"""TUI theme tokens, wordmark, quiet hint helpers, and keymap overlay."""

from dataclasses import replace
import re
from typing import Any, List, Optional, Sequence

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.content import Content
from textual.screen import ModalScreen
from textual.theme import BUILTIN_THEMES
from textual.widgets import Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE, pad_display


_BASE = BUILTIN_THEMES["ansi-dark"]
THEME = replace(
    _BASE,
    name="nyxuri",
    primary="ansi_magenta",
    accent="ansi_magenta",
    variables={
        **_BASE.variables,
        "nyx-dim": "ansi_bright_black",
        "block-cursor-foreground": "ansi_black",
        "block-cursor-background": "ansi_magenta",
    },
)

CANCEL = "cancel"
TAIL_LINES = 8

_YES_NO = re.compile(r"\s*[\[(（][yY]/[nN][\])）]\s*[:：]?\s*$")
def plain(text: str) -> str:
    """Line-mode catalog text -> clean TUI text: no ANSI, no ── rules, no ▸ / :: / [y/N]."""
    text = ANSI_ESCAPE_RE.sub("", text).strip()
    text = text.strip("─ ").strip()
    text = text.removeprefix("::").removeprefix("▸").strip()
    text = _YES_NO.sub("", text)
    return text.rstrip(":：").strip()


WORDMARK = "\n".join((
    "▄▀▀▀▄ ▄   ▄ ▄   ▄ ▄   ▄ ▄▀▀▀ ▄",
    "█   █ █   █  ▀▄▀  █   █ █    █",
    "█   █ ▀▄▄▄█  ▄▀▄  █   █ █    █",
    "▀   ▀ ▄▄▄▄▀ ▀   ▀ ▀▄▄▄▀ ▀    ▀",
))


def hint_line(text: str) -> Content:
    """Render quiet key hints: `key|verb` separated by generous spacing (no middle dots)."""
    parts: List[Any] = []
    segs = [s.strip() for s in text.replace(" · ", "   ").split("   ") if s.strip()]
    for i, seg in enumerate(segs):
        if i:
            parts.append(("   ", "$nyx-dim"))
        key, sep, verb = seg.partition("|")
        if sep:
            parts.append((key, "$foreground"))
            parts.append((f" {verb}", "$nyx-dim"))
        else:
            parts.append((seg, "$nyx-dim"))
    return Content.assemble(*parts)


def make_hint(text: str, id: Optional[str] = None) -> Static:
    """Quiet hint line placed under modal cards."""
    return Static(hint_line(text), id=id, classes="hint")


class KeymapScreen(ModalScreen):
    """Minimal rounded keymap overlay; ?, esc, q, enter or ctrl+c dismisses."""

    BINDINGS = [
        Binding("ctrl+c,escape,q,enter,question_mark", "back", show=False, priority=True),
    ]

    def __init__(self, title: str, rows: Sequence[tuple[str, str]]) -> None:
        super().__init__()
        self.title_text = title
        self.rows = list(rows)

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box")
            box.border_title = self.title_text
            with box:
                for key, desc in self.rows:
                    yield Static(
                        Content.assemble(
                            (pad_display(key, 14), "$foreground"),
                            (desc, "$nyx-dim"),
                        ),
                        classes="keymap-row",
                        markup=False,
                    )

    def action_back(self) -> None:
        self.dismiss(None)


class Wordmark(Vertical):
    """Centered plush rounded wordmark; collapses to plain 'nyxuri' on small terminals."""

    def compose(self) -> ComposeResult:
        yield Static(WORDMARK, id="wordmark-art", markup=False)
        yield Static("nyxuri", id="wordmark-line", markup=False)
