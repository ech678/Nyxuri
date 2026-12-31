"""Shared TUI widgets: vertical-spine lists, nav/filter strips, toast footer, and live step tree."""

import time
from typing import Any, Iterable, List, Optional, Sequence, Tuple

from rich.text import Text
from textual import events
from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.message import Message
from textual.widgets import OptionList, RichLog, Static
from textual.widgets.option_list import Option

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


class SpineList(OptionList):
    """Borderless OptionList anchored by a quiet uniform vertical left spine (│).

    Header rows and blank spacer rows carry no spine so sections breathe cleanly.
    When the list loses focus, the active accent │ softens back to dim │.
    """

    def __init__(
        self,
        rows: Sequence[Content],
        headers: Iterable[int] = (),
        *,
        spacers: Iterable[int] = (),
        dim_on_blur: bool = True,
        persist_active: bool = False,
        click_toggles: bool = False,
        inspect_on_click: bool = False,
        on_click_toggle: Optional[object] = None,
        **kwargs: Any,
    ) -> None:
        self._rows = list(rows)
        self._headers = set(headers)
        self._spacers = set(spacers)
        self._dim_on_blur = dim_on_blur
        self._persist_active = persist_active
        self._click_toggles = click_toggles
        self._inspect_on_click = inspect_on_click
        self._on_click_toggle = on_click_toggle
        self._suppress_click_select = False
        self._active_index: Optional[int] = None
        self._is_active_focus = True
        first = next(
            (i for i in range(len(self._rows)) if i not in self._headers and i not in self._spacers),
            None,
        )
        super().__init__(*self._build_options(first), compact=True, **kwargs)

    async def _on_click(self, event: events.Click) -> None:
        if self._click_toggles or self._inspect_on_click:
            clicked_option: Optional[int] = event.style.meta.get("option")
            self.focus()
            if clicked_option is not None and 0 <= clicked_option < len(self._options) and not self._options[clicked_option].disabled:
                # Textual invokes every _on_click in the MRO; suppress the
                # base OptionList._on_click -> action_select() call that follows.
                self._suppress_click_select = True
                self.highlighted = clicked_option
                if self._click_toggles:
                    if callable(self._on_click_toggle):
                        self._on_click_toggle(clicked_option)
                elif self._inspect_on_click and event.chain >= 2:
                    self.post_message(self.OptionSelected(self, self._options[clicked_option], clicked_option))
            event.stop()

    def action_select(self) -> None:
        if self._suppress_click_select:
            self._suppress_click_select = False
            return
        super().action_select()

    def _is_inert(self, index: int) -> bool:
        return index in self._headers or index in self._spacers

    def _build_options(self, focused: Optional[int]) -> List[Option]:
        return [
            Option(self._prompt(i, i == focused), disabled=self._is_inert(i))
            for i in range(len(self._rows))
        ]

    def _prompt(self, index: int, focused: bool) -> Content:
        if index in self._spacers:
            return Content("")
        if index in self._headers:
            return self._rows[index]
        is_focused_active = self._is_active_focus or not self._dim_on_blur
        if focused and is_focused_active:
            return Content.assemble(("│ ", "$accent"), self._rows[index])
        if self._persist_active and index == self._active_index:
            body = Content.styled(self._rows[index].plain, "$foreground bold") if not self._rows[index].spans else self._rows[index]
            return Content.assemble(("│ ", "$nyx-dim"), body)
        return Content.assemble(("│ ", "$nyx-dim"), self._rows[index])

    def set_active_index(self, index: Optional[int]) -> None:
        old = self._active_index
        self._active_index = index
        for idx in (old, index):
            if idx is not None and 0 <= idx < len(self._rows) and idx < self.option_count:
                self.replace_option_prompt_at_index(idx, self._prompt(idx, idx == self.highlighted))

    def set_row(self, index: int, row: Content) -> None:
        if 0 <= index < len(self._rows) and index < self.option_count:
            self._rows[index] = row
            self.replace_option_prompt_at_index(index, self._prompt(index, index == self.highlighted))

    def set_items(
        self,
        rows: Sequence[Content],
        headers: Iterable[int] = (),
        focus: Optional[int] = None,
        *,
        spacers: Iterable[int] = (),
    ) -> None:
        self.clear_options()
        self._rows = list(rows)
        self._headers = set(headers)
        self._spacers = set(spacers)
        if focus is None or focus >= len(self._rows) or self._is_inert(focus):
            focus = next(
                (i for i in range(len(self._rows)) if not self._is_inert(i)),
                None,
            )
        self.add_options(self._build_options(focus))
        if focus is not None:
            self.highlighted = focus

    def _refresh_focus_row(self) -> None:
        idx = self.highlighted
        if idx is not None and 0 <= idx < len(self._rows) and idx < self.option_count:
            self.replace_option_prompt_at_index(idx, self._prompt(idx, True))

    def on_focus(self) -> None:
        self._is_active_focus = True
        self._refresh_focus_row()

    def on_blur(self) -> None:
        if self._dim_on_blur:
            self._is_active_focus = False
            self._refresh_focus_row()

    def watch_highlighted(self, old: Optional[int], new: Optional[int]) -> None:
        for index, focused in ((old, False), (new, True)):
            if index is not None and 0 <= index < len(self._rows) and index < self.option_count:
                self.replace_option_prompt_at_index(index, self._prompt(index, focused))
        super().watch_highlighted(new)
        if new is not None and (new - 1) in self._headers:
            target = 0 if new <= 2 else new - 1
            if self.scroll_y > target:
                self.scroll_to(y=target, animate=False)


class NavStrip(Horizontal):
    """Centered minimalist 4-word navigation with a short ▔ underline under the active word."""

    class Changed(Message):
        def __init__(self, key: str, strip: "Optional[NavStrip]" = None) -> None:
            super().__init__()
            self.key = key
            self.strip = strip

        @property
        def control(self) -> "Optional[NavStrip]":
            return self.strip

    def __init__(self, items: Sequence[Tuple[str, str]], active: str, **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self._items = list(items)
        self._active = active

    def _render_item(self, label: str, is_active: bool) -> Content:
        if is_active:
            bar = "▔" * max(2, display_width(label))
            return Content.assemble((label, "$foreground bold"), "\n", (bar, "$accent"))
        return Content.assemble((label, "$nyx-dim"), "\n ")

    def compose(self) -> ComposeResult:
        for key, label in self._items:
            cls = "nav-item is-active" if key == self._active else "nav-item"
            yield Static(self._render_item(label, key == self._active), id=f"nav-{key}", classes=cls)

    def set_active(self, key: str) -> None:
        self._active = key
        for item_key, label in self._items:
            try:
                w = self.query_one(f"#nav-{item_key}", Static)
            except (LookupError, RuntimeError, ValueError, AttributeError):
                continue
            is_act = item_key == key
            w.set_class(is_act, "is-active")
            w.update(self._render_item(label, is_act))

    def set_labels(self, items: Sequence[Tuple[str, str]]) -> None:
        self._items = list(items)
        self.set_active(self._active)

    def on_click(self, event: Any) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid.startswith("nav-"):
            key = wid[4:]
            if any(k == key for k, _ in self._items):
                self.post_message(self.Changed(key, self))


class FilterStrip(Horizontal):
    """Quiet borderless text filter strip (`全部 28   启用 4   偏离 2`)."""

    class Changed(Message):
        def __init__(self, key: str, strip: "Optional[FilterStrip]" = None) -> None:
            super().__init__()
            self.key = key
            self.strip = strip

        @property
        def control(self) -> "Optional[FilterStrip]":
            return self.strip

    def __init__(self, items: Sequence[Tuple[str, str, int]], active: str, **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self._items = list(items)
        self._active = active

    def _render_item(self, label: str, count: int, is_active: bool) -> Content:
        if count == 0:
            if is_active:
                return Content.styled(label, "$foreground bold underline")
            return Content.styled(label, "$nyx-dim")
        if is_active:
            return Content.assemble((f"{label} ", "$foreground bold underline"), (str(count), "$accent bold underline"))
        return Content.assemble((f"{label} ", "$nyx-dim"), (str(count), "$nyx-dim"))

    def compose(self) -> ComposeResult:
        for key, label, count in self._items:
            cls = "filter-item is-active" if key == self._active else "filter-item"
            yield Static(self._render_item(label, count, key == self._active), id=f"flt-{key}", classes=cls)

    def update_items(self, items: Sequence[Tuple[str, str, int]], active: Optional[str] = None) -> None:
        self._items = list(items)
        if active is not None:
            self._active = active
        for key, label, count in self._items:
            try:
                w = self.query_one(f"#flt-{key}", Static)
            except (LookupError, RuntimeError, ValueError, AttributeError):
                continue
            is_act = key == self._active
            w.set_class(is_act, "is-active")
            w.update(self._render_item(label, count, is_act))

    def on_click(self, event: Any) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid.startswith("flt-"):
            key = wid[4:]
            if any(k == key for k, _, _ in self._items):
                self.post_message(self.Changed(key, self))


class ToastFooter(Horizontal):
    """Quiet bottom bar: 180ms-gated spinner + 2.5s auto-fading toast left, faint hint right."""

    def __init__(self, hint: str = "?", **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self._hint = hint
        self._clear_timer = None
        self._spin_timer = None
        self._spin_delay_timer = None
        self._spin_label = ""
        self._spin_active = False
        self._frame = 0

    def compose(self) -> ComposeResult:
        yield Static("", id="toast-text")
        yield Static(self._hint, id="footer-hint", markup=False)

    def set_hint(self, text: str) -> None:
        self._hint = text
        if self.is_mounted:
            self.query_one("#footer-hint", Static).update(text)

    def _stop_timers(self) -> None:
        for attr in ("_clear_timer", "_spin_timer", "_spin_delay_timer"):
            t = getattr(self, attr, None)
            if t is not None:
                t.stop()
                setattr(self, attr, None)
        self._spin_active = False

    def begin_inline(self, label: str) -> None:
        """Show spinner only if operation takes longer than 180ms (anti-flicker)."""
        self._stop_timers()
        self._spin_label = label
        if self.is_mounted:
            self.query_one("#toast-text", Static).update("")
        self._spin_delay_timer = self.set_timer(0.18, self._start_spin)

    def _start_spin(self) -> None:
        self._spin_active = True
        self._frame = 0
        self._tick_spin()
        self._spin_timer = self.set_interval(0.1, self._tick_spin)

    def _tick_spin(self) -> None:
        if not self._spin_active or not self.is_mounted:
            return
        frame = SPINNER[self._frame % len(SPINNER)]
        self._frame += 1
        self.query_one("#toast-text", Static).update(
            Content.assemble((frame, "$accent"), " ", (self._spin_label, "$nyx-dim"))
        )

    def show_toast(self, kind: str, text: str, duration: float = 2.5) -> None:
        """Display a quiet transient status message on the bottom left."""
        self._stop_timers()
        if not self.is_mounted:
            return
        glyph, color = _MARK_STYLES.get(kind, ("·", "bright_black"))
        msg_content = Content.assemble(
            (glyph, color),
            " ",
            (text, "$foreground" if kind in ("ok", "warn", "fail") else "$nyx-dim"),
        )
        self.query_one("#toast-text", Static).update(msg_content)
        if duration > 0:
            self._clear_timer = self.set_timer(duration, self.clear_toast)

    def clear_toast(self) -> None:
        self._stop_timers()
        if self.is_mounted:
            self.query_one("#toast-text", Static).update("")

    def cancel_inline(self) -> None:
        """Stop pending/active spinner without clearing a regular fading toast."""
        had_spinner = self._spin_active or self._spin_delay_timer is not None or self._spin_timer is not None
        for attr in ("_spin_timer", "_spin_delay_timer"):
            t = getattr(self, attr, None)
            if t is not None:
                t.stop()
                setattr(self, attr, None)
        self._spin_active = False
        if had_spinner and self._clear_timer is None and self.is_mounted:
            self.query_one("#toast-text", Static).update("")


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
