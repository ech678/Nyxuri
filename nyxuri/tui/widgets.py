"""Shared TUI widgets: vertical-spine lists, nav/filter strips, toast footer, and live step tree."""

from typing import Any, Iterable, List, Optional, Sequence, Tuple

from textual import events
from textual.app import ComposeResult
from textual.containers import Horizontal
from textual.content import Content
from textual.message import Message
from textual.widgets import OptionList, Static
from textual.widgets.option_list import Option

from nyxuri.system.width import display_width
from nyxuri.tui.theme import RAIL_ACTIVE, RAIL_IDLE


from nyxuri.tui.progress_widgets import (
    SPINNER,
    PhaseBlock,
    StepBlock,
    SummaryBlock,
    _MARK_STYLES,
    format_log_text,
    mark_text,
)


def _bold_default_spans(line: Content, style: str = "$foreground bold") -> Content:
    """Apply bold foreground ONLY to unstyled primary spans, keeping dim/semantic spans crisp."""
    plain_txt = line.plain
    if not plain_txt:
        return line
    if not line.spans:
        return Content.styled(plain_txt, style)
    n = len(plain_txt)
    covered = sorted((max(0, s.start), min(n, s.end), s.style) for s in line.spans if s.end > s.start)
    parts: List[Any] = []
    pos = 0
    for start, end, sp_style in covered:
        if start > pos:
            parts.append((plain_txt[pos:start], style))
        parts.append((plain_txt[start:end], sp_style))
        pos = max(pos, end)
    if pos < n:
        parts.append((plain_txt[pos:n], style))
    return Content.assemble(*parts)


def _prefix_spine_lines(body: Content, rail: str, rail_style: str, *, bold_primary: bool = False) -> Content:
    """Prepend a collinear vertical rail glyph to every line of a single- or multi-line row."""
    lines = body.split("\n")
    parts: List[Any] = []
    for i, ln in enumerate(lines):
        if i:
            parts.append("\n")
        parts.append((rail, rail_style))
        parts.append(_bold_default_spans(ln) if bold_primary else ln)
    return Content.assemble(*parts)


class SpineList(OptionList):
    """Borderless OptionList anchored by a quiet uniform vertical left spine (│ / ┃).

    Header rows and blank spacer rows carry no spine so sections breathe cleanly.
    Focused rows swap dim │ for collinear heavy accent ┃ and bold only the primary label.
    Multi-line Content rows keep the vertical spine unbroken across every line.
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
            return _prefix_spine_lines(self._rows[index], RAIL_ACTIVE, "$accent", bold_primary=True)
        if self._persist_active and index == self._active_index:
            return _prefix_spine_lines(self._rows[index], RAIL_IDLE, "$nyx-dim", bold_primary=True)
        return _prefix_spine_lines(self._rows[index], RAIL_IDLE, "$nyx-dim", bold_primary=False)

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

    def on_mount(self) -> None:
        if self._dim_on_blur:
            self._is_active_focus = self.has_focus
            self._refresh_focus_row()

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
                return Content.styled(label, "$foreground bold")
            return Content.styled(label, "$nyx-dim")
        if is_active:
            return Content.assemble((f"{label} ", "$foreground bold"), (str(count), "$accent bold"))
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
    """Optically centered bottom bar: quiet hint swaps in-place to 180ms spinner or 2.5s toast."""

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
            self.remove_class("has-toast")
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
        self.add_class("has-toast")
        self.query_one("#toast-text", Static).update(
            Content.assemble((frame, "$accent"), " ", (self._spin_label, "$nyx-dim"))
        )

    def show_toast(self, kind: str, text: str, duration: float = 2.5) -> None:
        """Display a quiet centered transient status message replacing the hint."""
        self._stop_timers()
        if not self.is_mounted:
            return
        glyph, color = _MARK_STYLES.get(kind, ("·", "bright_black"))
        msg_content = Content.assemble(
            (glyph, color),
            " ",
            (text, "$foreground" if kind in ("ok", "warn", "fail") else "$nyx-dim"),
        )
        self.add_class("has-toast")
        self.query_one("#toast-text", Static).update(msg_content)
        if duration > 0:
            self._clear_timer = self.set_timer(duration, self.clear_toast)

    def clear_toast(self) -> None:
        self._stop_timers()
        if self.is_mounted:
            self.remove_class("has-toast")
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
            self.remove_class("has-toast")
            self.query_one("#toast-text", Static).update("")
