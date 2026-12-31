"""Progress, status-glyph, and live-log widgets for Nyxuri TUI."""

import time
from typing import Any, List, Optional, Sequence, Tuple

from rich.text import Text
from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.widgets import RichLog, Static

from nyxuri.system.width import display_width
from nyxuri.tui.record import sanitize_line

SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"

_MARK_STYLES = {
    "ok": ("✓", "green"),
    "fail": ("✗", "red"),
    "warn": ("!", "yellow"),
    "skip": ("·", "bright_black"),
}


def mark_text(kind: Optional[str]) -> Text:
    """Single-width semantic status glyph in terminal 16-color palette."""
    glyph, color = _MARK_STYLES.get(kind or "", ("·", "bright_black"))
    return Text(glyph, style=color)


def format_log_text(raw: str, *, dim: bool = False) -> Text:
    """Sanitize a log line into a wrapping Rich Text renderable."""
    cleaned = sanitize_line(raw)
    if not cleaned:
        return Text("", overflow="fold")
    rich_txt = Text.from_ansi(cleaned, overflow="fold")
    plain_txt = rich_txt.plain
    stripped = plain_txt.lstrip()
    if stripped.startswith(("✓ ", "✗ ", "! ", "· ", "● ")):
        lead_spaces = len(plain_txt) - len(stripped)
        glyph = stripped[0]
        rest = stripped[2:]
        color = {
            "✓": "green",
            "✗": "red",
            "!": "yellow",
            "·": "bright_black",
            "●": "magenta",
        }[glyph]
        out = Text(" " * lead_spaces, overflow="fold")
        out.append(glyph, style=color)
        out.append(" " + rest, style="bright_black" if (dim or glyph == "·") else "")
        return out
    if not rich_txt.spans:
        if plain_txt.startswith(("+++ ", "--- ")):
            rich_txt.stylize("bold")
        elif plain_txt.startswith("@@ "):
            rich_txt.stylize("bright_black")
        elif plain_txt.startswith("+"):
            rich_txt.stylize("green")
        elif plain_txt.startswith("-"):
            rich_txt.stylize("red")
        elif stripped.startswith("── ") and stripped.endswith(" ──"):
            rich_txt.stylize("bold magenta")
        elif dim:
            rich_txt.stylize("bright_black")
    return rich_txt


class KvRow(Horizontal):
    """Aligned key-value row with wrapping value column."""

    def __init__(self, key: str, value: str, *, kind: Optional[str] = None, **kwargs: Any) -> None:
        super().__init__(classes="kv-row", **kwargs)
        self._key = key
        self._value = value
        self._kind = kind

    def compose(self) -> ComposeResult:
        yield Static(self._key, classes="kv-key", markup=False)
        if self._kind:
            val = Text.assemble(mark_text(self._kind), f" {self._value}")
            val.overflow = "fold"
            yield Static(val, classes="kv-val")
        else:
            yield Static(Text(self._value, overflow="fold"), classes="kv-val")


class StepBlock(Vertical):
    """Live-updating vertical-spine task step: spinner -> semantic mark + ⎿ hanging-indent log."""

    def __init__(self, title: str, tag: str = "", status: str = "running", **kwargs: Any) -> None:
        classes = "step-block is-running" if status == "running" else "step-block"
        super().__init__(classes=classes, **kwargs)
        self.title_text = title
        self.tag_text = tag
        self.status = status
        self.started_at = time.monotonic()
        self.elapsed = 0.0
        self._summary_widget: Optional[Static] = None
        self._lines_box: Optional[RichLog] = None
        self._kv_box: Optional[Vertical] = None
        self._tail_box: Optional[Static] = None
        self._icon_widget: Optional[Static] = None
        self._title_widget: Optional[Static] = None
        self._elapsed_widget: Optional[Static] = None
        self._has_body = False
        self._pending_ops: list = []

    def compose(self) -> ComposeResult:
        with Horizontal(classes="step-head"):
            yield Static(self._render_icon(0), classes="step-icon")
            yield Static(self._render_title(), classes="step-title")
            yield Static("", classes="step-elapsed", markup=False)
        with Horizontal(classes="step-sub"):
            yield Static("  ⎿ ", classes="step-elbow", markup=False)
            with Vertical(classes="step-body"):
                yield Static("", classes="step-summary")
                yield RichLog(
                    classes="step-lines",
                    wrap=True,
                    markup=False,
                    highlight=False,
                    min_width=1,
                )
                yield Vertical(classes="step-kv")
                yield Static("", classes="step-tail", markup=False)

    def on_mount(self) -> None:
        self._icon_widget = self.query_one(".step-icon", Static)
        self._title_widget = self.query_one(".step-title", Static)
        self._elapsed_widget = self.query_one(".step-elapsed", Static)
        self._summary_widget = self.query_one(".step-summary", Static)
        self._lines_box = self.query_one(".step-lines", RichLog)
        self._kv_box = self.query_one(".step-kv", Vertical)
        self._tail_box = self.query_one(".step-tail", Static)
        self._summary_widget.display = False
        self._lines_box.display = False
        self._kv_box.display = False
        self._tail_box.display = False
        pending = list(self._pending_ops)
        self._pending_ops.clear()
        for fn in pending:
            fn()

    def _render_icon(self, frame: int) -> Text:
        if self.status == "running":
            return Text(SPINNER[frame % len(SPINNER)], style="magenta")
        return mark_text(self.status)

    def _render_title(self) -> Text:
        is_skip = self.status == "skip"
        title_style = "bright_black" if is_skip else ("bold" if self.status == "running" else "")
        out = Text(self.title_text, style=title_style, overflow="fold")
        if self.tag_text:
            out.append("  ")
            out.append(self.tag_text, style="bright_black")
        return out

    def _reveal_body(self) -> None:
        if not self._has_body:
            self._has_body = True
            self.add_class("has-body")

    def tick(self, frame: int) -> None:
        if self.status != "running" or not self.is_mounted:
            return
        self.elapsed = max(0.0, time.monotonic() - self.started_at)
        if self._icon_widget is not None:
            self._icon_widget.update(self._render_icon(frame))
        if self._elapsed_widget is not None:
            self._elapsed_widget.update(f"{self.elapsed:.1f}s")

    def set_summary(self, text: str, *, kind: Optional[str] = None) -> None:
        if not text:
            return
        if self._summary_widget is None:
            self._pending_ops.append(lambda: self.set_summary(text, kind=kind))
            return
        self._reveal_body()
        self._summary_widget.display = True
        if kind:
            rendered = Text.assemble(mark_text(kind), f" {text}")
            rendered.overflow = "fold"
        else:
            rendered = format_log_text(text, dim=False)
        self._summary_widget.update(rendered)

    def add_line(self, raw: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        cleaned = sanitize_line(raw)
        if not cleaned:
            return
        if self._lines_box is None:
            self._pending_ops.append(lambda: self.add_line(raw, kind=kind, dim=dim))
            return
        self._reveal_body()
        self._lines_box.display = True
        if kind:
            txt = Text.assemble(mark_text(kind), f" {cleaned}")
            txt.overflow = "fold"
        else:
            txt = format_log_text(cleaned, dim=dim)
        self._lines_box.write(txt)

    def add_kv(self, key: str, value: str, *, kind: Optional[str] = None) -> None:
        if not value:
            return
        if self._kv_box is None:
            self._pending_ops.append(lambda: self.add_kv(key, value, kind=kind))
            return
        self._reveal_body()
        self._kv_box.display = True
        self._kv_box.mount(KvRow(key, value, kind=kind))

    def set_tail(self, lines: Sequence[str]) -> None:
        if self._tail_box is None:
            snap = list(lines)
            self._pending_ops.append(lambda: self.set_tail(snap))
            return
        if not lines:
            self.clear_tail()
            return
        self._reveal_body()
        self._tail_box.display = True
        self._tail_box.update("\n".join(f"→ {line}" for line in lines))

    def clear_tail(self) -> None:
        if self._tail_box is not None:
            self._tail_box.update("")
            self._tail_box.display = False

    def finish(
        self,
        status: str,
        summary: str = "",
        *,
        tag: Optional[str] = None,
        summary_kind: Optional[str] = None,
    ) -> None:
        self.status = status
        self.elapsed = max(0.0, time.monotonic() - self.started_at)
        if tag is not None:
            self.tag_text = tag
        if self._icon_widget is None:
            self._pending_ops.append(
                lambda: self._apply_finish(status, summary, summary_kind)
            )
            return
        self._apply_finish(status, summary, summary_kind)

    def _apply_finish(self, status: str, summary: str, summary_kind: Optional[str]) -> None:
        self.remove_class("is-running")
        self.clear_tail()
        self._icon_widget.update(self._render_icon(0))
        self._title_widget.update(self._render_title())
        self._elapsed_widget.update("" if status == "skip" else f"{self.elapsed:.1f}s")
        if summary:
            self.set_summary(summary, kind=summary_kind)


class PhaseBlock(Vertical):
    """Named phase section with ● bullet, elapsed timer, and nested StepBlocks."""

    def __init__(self, title: str, meta: str = "", *, first: bool = False, **kwargs: Any) -> None:
        classes = "phase-block first-phase" if first else "phase-block"
        super().__init__(classes=classes, **kwargs)
        self.title_text = title
        self.meta_text = meta
        self.started_at = time.monotonic()
        self.finished = False
        self._meta_widget: Optional[Static] = None
        self._body: Optional[Vertical] = None
        self._pending_steps: List[StepBlock] = []

    def compose(self) -> ComposeResult:
        with Horizontal(classes="phase-head"):
            head = Text.assemble(("● ", "magenta"), (self.title_text, "bold"))
            head.overflow = "fold"
            yield Static(head, classes="phase-title")
            yield Static(self.meta_text, classes="phase-meta", markup=False)
        yield Vertical(classes="phase-body")

    def on_mount(self) -> None:
        self._meta_widget = self.query_one(".phase-meta", Static)
        self._body = self.query_one(".phase-body", Vertical)
        for step in self._pending_steps:
            self._body.mount(step)
        self._pending_steps.clear()

    def add_step(self, step: StepBlock) -> None:
        if self._body is None:
            self._pending_steps.append(step)
        else:
            self._body.mount(step)

    def tick(self, frame: int) -> None:
        if self.finished or not self.is_mounted:
            return
        elapsed = max(0.0, time.monotonic() - self.started_at)
        if self._meta_widget is not None and not self.meta_text:
            self._meta_widget.update(f"{elapsed:.1f}s")

    def finish(self, meta: Optional[str] = None) -> None:
        if not self.is_mounted:
            return
        self.finished = True
        elapsed = max(0.0, time.monotonic() - self.started_at)
        if meta is not None:
            self.meta_text = meta
        if self._meta_widget is not None:
            self._meta_widget.update(self.meta_text or f"{elapsed:.1f}s")


class SummaryBlock(Vertical):
    """Quiet borderless summary block (no horizontal rule)."""

    def __init__(
        self,
        ok: bool,
        headline: str,
        rows: Sequence[Tuple[str, str, Optional[str]]] = (),
        sections: Sequence[Tuple[str, Sequence[str]]] = (),
        **kwargs: Any,
    ) -> None:
        super().__init__(classes="summary-block", **kwargs)
        self.ok = ok
        self.headline = headline
        self.rows = list(rows)
        self.sections = [(t, list(lines)) for t, lines in sections if lines]

    def compose(self) -> ComposeResult:
        verdict = Text.assemble(
            mark_text("ok" if self.ok else "fail"),
            " ",
            (self.headline, "bold"),
        )
        verdict.overflow = "fold"
        yield Static(verdict, classes="summary-headline")
        if self.rows:
            with Vertical(classes="summary-kv"):
                for key, val, kind in self.rows:
                    yield KvRow(key, val, kind=kind)
        for sec_title, lines in self.sections:
            yield Static(sec_title, classes="summary-section-title", markup=False)
            for line in lines:
                yield Static(Text(f"  {line}", style="bright_black", overflow="fold"), classes="summary-section-line")
