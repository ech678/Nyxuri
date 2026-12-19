"""Persistent Textual application and shared vertical-spine / modal primitives."""

from contextlib import contextmanager
from dataclasses import replace
from pathlib import Path
import re
import threading
import time
from typing import Any, Callable, Iterable, List, Optional, Sequence

from rich.text import Text
from textual import events
from textual.app import App, ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.content import Content
from textual.screen import ModalScreen, Screen
from textual.theme import BUILTIN_THEMES
from textual.widgets import (
    Input,
    LoadingIndicator,
    OptionList,
    RichLog,
    Static,
)

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE, pad_display, truncate_display
from nyxuri.tui.record import is_ok
from nyxuri.tui.widgets import (
    SPINNER,
    PhaseBlock,
    SpineList,
    StepBlock,
    SummaryBlock,
    format_log_text,
    mark_text,
)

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
_GIT_DESCRIBE_RE = re.compile(r"^v?(\d+\.\d+)(?:\.\d+)?(?:\.(alpha|beta|rc)\.?(\d+))?(?:\.r\d+\.g[0-9a-f]+)?")


def short_version(raw: str) -> str:
    """Turn raw git-describe version into a clean label (e.g. 4.0-alpha.2)."""
    cleaned = raw.strip().lstrip("v")
    m = _GIT_DESCRIBE_RE.match(cleaned)
    if not m:
        return cleaned.split(".r", 1)[0]
    base, pre, pre_n = m.groups()
    if pre:
        return f"{base}-{pre}.{pre_n}" if pre_n else f"{base}-{pre}"
    return base


def plain(text: str) -> str:
    """Line-mode catalog text -> clean TUI text: no ANSI, no ── rules, no ▸ / :: / [y/N]."""
    text = ANSI_ESCAPE_RE.sub("", text).strip()
    text = text.strip("─ ").strip()
    text = text.removeprefix("::").removeprefix("▸").strip()
    text = _YES_NO.sub("", text)
    return text.rstrip(":：").strip()


# Plush rounded block wordmark (4 rows, pure single-width Unicode half-blocks).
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

    def __init__(self, title: str, rows: Sequence[tuple[str, str]]):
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


class PointerList(SpineList):
    """Backwards-compatible alias for SpineList (vertical left-spine OptionList)."""


class _ChecklistList(SpineList):
    """SpineList for checklists: clicking a row toggles it instead of submitting."""

    _from_click: bool = False

    async def _on_click(self, event: events.Click) -> None:
        self._from_click = True
        clicked_option: Optional[int] = event.style.meta.get("option")
        if clicked_option is not None and not self._options[clicked_option].disabled:
            self.highlighted = clicked_option
            screen = self.screen
            if hasattr(screen, "_flip_and_update"):
                screen._flip_and_update(clicked_option)

    def action_select(self) -> None:
        if self._from_click:
            self._from_click = False
            return
        super().action_select()


class _ListModal(ModalScreen):
    """Shared navigation bindings for centered list modals."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q", "back", show=False),
        Binding("j", "cursor('down')", show=False),
        Binding("k", "cursor('up')", show=False),
    ]

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one(SpineList), f"action_cursor_{direction}")()

    def on_key(self, event) -> None:
        if isinstance(self.focused, Input):
            return
        if event.character and event.character in "123456789":
            event.stop()
            self.pick(int(event.character) - 1)

    def pick(self, index: int) -> None:
        options = self.query_one(SpineList)
        if index < options.option_count:
            options.highlighted = index


class ConfirmScreen(ModalScreen):
    """Single-layer rounded confirm dialog with unnumbered horizontal choice bar."""

    def __init__(
        self,
        body: List[str],
        choices: List[str],
        default: int = 0,
        context: Sequence[str] = (),
        title: str = "",
    ):
        super().__init__()
        self.body = body
        self.choices = choices
        self.default = max(0, min(default, len(choices) - 1)) if choices else 0
        self.selected = self.default
        self.context = [line.rstrip() for line in context if line is not None]
        self.title_text = title
        self._destructive = (
            len(self.choices) == 2
            and self.default == 0
            and self.choices[0] == msg("tui_choice_cancel")
        )
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("enter", "select_current", show=False),
            Binding("left,h,up,k", "move(-1)", show=False),
            Binding("right,l,down,j,tab", "move(1)", show=False),
            Binding("shift+tab", "move(-1)", show=False),
            Binding("y", "shortcut_yes", show=False),
            Binding("n", "shortcut_no", show=False),
            Binding("pageup", "scroll_context(-1)", show=False),
            Binding("pagedown", "scroll_context(1)", show=False),
        ])

    def _render_choice(self, idx: int) -> Content:
        label = self.choices[idx]
        if idx == self.selected:
            return Content.assemble(("│ ", "$error" if (self._destructive and idx == 1) else "$accent"), (label, "$foreground bold"))
        return Content.assemble("  ", (label, "$nyx-dim"))

    def _sync_choices(self) -> None:
        for i in range(len(self.choices)):
            w = self.query_one(f"#confirm-choice-{i}", Static)
            w.set_class(i == self.selected, "is-focused")
            w.update(self._render_choice(i))

    def compose(self) -> ComposeResult:
        box_classes = "is-destructive" if self._destructive else ""
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box", classes=box_classes)
            if self.title_text:
                box.border_title = self.title_text
            with box:
                if self.context:
                    if len(self.context) > 3:
                        yield RichLog(id="confirm-context", min_width=1, markup=False, highlight=False, wrap=True)
                    else:
                        for line in self.context:
                            yield Static(line, classes="confirm-context-line", markup=False)
                for line in self.body:
                    yield Static(line, classes="body", markup=False)
                with Horizontal(id="confirm-actions"):
                    for i in range(len(self.choices)):
                        cls = "confirm-choice is-focused" if i == self.selected else "confirm-choice"
                        yield Static(self._render_choice(i), id=f"confirm-choice-{i}", classes=cls)
            yield make_hint(msg("tui_confirm_hint"))

    def on_mount(self) -> None:
        if len(self.context) > 3:
            ctx_log = self.query_one("#confirm-context", RichLog)
            for line in self.context:
                ctx_log.write(Text.from_ansi(line))

    def action_move(self, delta: int) -> None:
        if not self.choices:
            return
        self.selected = (self.selected + delta) % len(self.choices)
        self._sync_choices()

    def action_select_current(self) -> None:
        if 0 <= self.selected < len(self.choices):
            self.dismiss(self.selected)

    def action_shortcut_yes(self) -> None:
        if len(self.choices) == 2:
            self.dismiss(1 if self._destructive else 0)

    def action_shortcut_no(self) -> None:
        if len(self.choices) == 2:
            self.dismiss(0 if self._destructive else 1)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)

    def action_scroll_context(self, delta: int) -> None:
        if len(self.context) <= 3:
            return
        ctx_log = self.query_one("#confirm-context", RichLog)
        if delta < 0:
            ctx_log.scroll_page_up(animate=False)
        else:
            ctx_log.scroll_page_down(animate=False)

    def on_click(self, event) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid.startswith("confirm-choice-"):
            try:
                idx = int(wid.rsplit("-", 1)[-1])
            except ValueError:
                return
            if 0 <= idx < len(self.choices):
                self.selected = idx
                self._sync_choices()
                self.dismiss(idx)

    def on_key(self, event) -> None:
        if event.character and event.character in "123456789":
            idx = int(event.character) - 1
            if idx < len(self.choices):
                event.stop()
                self.dismiss(idx)


class ChooseScreen(_ListModal):
    """Centered single-choice rounded modal; returns index, None or CANCEL."""

    def __init__(
        self,
        title: str,
        items: Sequence[tuple],
        focus: int = 0,
        body: Sequence[str] = (),
        hint_key: str = "",
        wordmark: bool = False,
        filterable: bool = True,
    ):
        super().__init__()
        self.title_text = title
        self.body = list(body)
        self.hint_key = hint_key
        self.wordmark = wordmark
        self.filterable = filterable and len(items) > 1
        self._all_items = list(items)
        self._filtering = False
        self.rows: List[Content] = []
        self.headers: List[int] = []
        self.index_of: List[Optional[int]] = []
        self._build_filtered("")
        self.start = self.index_of.index(focus) if focus in self.index_of else 0

        bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("enter", "select_current", show=False),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
            Binding("up", "cursor('up')", show=False),
            Binding("down", "cursor('down')", show=False),
            Binding("question_mark", "keys", show=False),
        ]
        if self.filterable:
            bindings.insert(2, Binding("slash", "start_filter", show=False))
        self._bindings = BindingsMap(bindings)

    def action_keys(self) -> None:
        rows = [
            ("↑↓ / jk", msg("tui_km_move")),
            ("1-9", msg("tui_km_jump")),
            ("↵", msg("tui_km_confirm")),
        ]
        if self.filterable:
            rows.insert(2, ("/", msg("tui_km_filter")))
        rows.append(("esc / q", msg("tui_km_back")))
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), rows))

    def _build_filtered(self, query: str) -> None:
        needle = query.strip().casefold()
        self.rows = []
        self.headers = []
        self.spacers = []
        self.index_of = []
        pending_header: Optional[str] = None
        for i, (label, header) in enumerate(self._all_items):
            if header:
                pending_header = header
            if needle and needle not in label.casefold():
                continue
            if pending_header:
                if self.rows:
                    self.spacers.append(len(self.rows))
                    self.rows.append(Content(""))
                    self.index_of.append(None)
                self.headers.append(len(self.rows))
                self.rows.append(Content.styled(pending_header, "$nyx-dim"))
                self.index_of.append(None)
                pending_header = None
            self.rows.append(Content(label))
            self.index_of.append(i)

    def compose(self) -> ComposeResult:
        hint = msg(self.hint_key) if self.hint_key else (
            msg("tui_choose_filter_hint") if self.filterable else msg("tui_confirm_hint")
        )
        with Vertical(id="modal-column"):
            if self.wordmark:
                yield Wordmark()
            box = Vertical(id="box")
            if self.title_text:
                box.border_title = self.title_text
            with box:
                for line in self.body:
                    yield Static(line, classes="body", markup=False)
                yield SpineList(self.rows, self.headers, spacers=self.spacers, dim_on_blur=False)
                if self.filterable:
                    with Horizontal(id="filter-row"):
                        yield Static("/ ", classes="input-prefix")
                        yield Input(
                            "",
                            placeholder=msg("tui_filter_placeholder"),
                            compact=True,
                            id="filter-input",
                        )
                    yield Static(msg("tui_pkg_none_filtered"), id="filter-empty", markup=False)
            yield make_hint(hint)

    def on_mount(self) -> None:
        options = self.query_one(SpineList)
        options.highlighted = self.start
        if self.start <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def action_select_current(self) -> None:
        options = self.query_one(SpineList)
        idx = options.highlighted
        if idx is not None and 0 <= idx < len(self.index_of) and self.index_of[idx] is not None:
            self.dismiss(self.index_of[idx])

    def action_start_filter(self) -> None:
        if not self.filterable or self._filtering:
            return
        self._filtering = True
        self.query_one("#box").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = ""
        inp.focus()

    def _stop_filter(self) -> None:
        self._filtering = False
        box = self.query_one("#box")
        box.remove_class("filtering")
        box.remove_class("filter-empty")
        self._build_filtered("")
        options = self.query_one(SpineList)
        options.set_items(self.rows, self.headers, self.start, spacers=self.spacers)
        options.focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._build_filtered(event.value)
        box = self.query_one("#box")
        options = self.query_one(SpineList)
        if not self.rows:
            box.add_class("filter-empty")
            options.set_items([], (), None)
        else:
            box.remove_class("filter-empty")
            options.set_items(self.rows, self.headers, spacers=self.spacers)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id != "filter-input":
            return
        self.action_select_current()

    def action_back(self) -> None:
        if self._filtering:
            self._stop_filter()
            return
        self.dismiss(None)

    def action_cursor(self, direction: str) -> None:
        if self._filtering and isinstance(self.focused, Input):
            getattr(self.query_one(SpineList), f"action_cursor_{direction}")()
            return
        super().action_cursor(direction)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        idx = self.index_of[event.option_index]
        if idx is not None:
            self.dismiss(idx)

    def pick(self, index: int) -> None:
        items = [i for i in self.index_of if i is not None]
        if index < len(items):
            self.dismiss(items[index])


_TAG_RE = re.compile(r"^(.*?)\s+\[([^\]]+)\]\s*$")
_SUPP_RE = re.compile(r"^(.*?)\s+\(([^)]+)\)$")
_LIVE_TAGS = {"running", "运行中"}


class ChecklistScreen(_ListModal):
    """Centered multi-select rounded modal; title & count embedded in border."""

    def __init__(self, title: str, entries: Sequence):
        super().__init__()
        self.title_text = title
        self.entries = list(entries)
        self._has_non_radio = any(not e.is_separator and not e.radio_group for e in self.entries)
        self._has_radio = any(not e.is_separator and e.radio_group for e in self.entries)
        self._has_notes = any(bool(getattr(e, "note", "")) for e in self.entries)
        self._tag_col = self._measure_tag_col()
        self._rows: List[Content] = []
        self._row_entry: List[Optional[int]] = []
        self._headers: List[int] = []
        self._spacers: List[int] = []
        for i, e in enumerate(self.entries):
            if e.is_separator:
                if self._rows:
                    self._spacers.append(len(self._rows))
                    self._rows.append(Content(""))
                    self._row_entry.append(None)
                self._headers.append(len(self._rows))
                self._rows.append(self._row(e))
                self._row_entry.append(None)
            else:
                self._rows.append(self._row(e))
                self._row_entry.append(i)
        self._entry_row = {e: r for r, e in enumerate(self._row_entry) if e is not None}
        bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("space", "toggle", show=False),
            Binding("enter", "submit", show=False),
            Binding("escape,q", "back", show=False),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
            Binding("question_mark", "keys", show=False),
        ]
        if self._has_non_radio:
            bindings.insert(2, Binding("a", "all(True)", show=False))
            bindings.insert(3, Binding("n", "all(False)", show=False))
        self._bindings = BindingsMap(bindings)

    def _measure_tag_col(self) -> int:
        from nyxuri.system.width import display_width

        widths = []
        for e in self.entries:
            if e.is_separator:
                continue
            label = plain(e.label)
            m = _TAG_RE.match(label)
            widths.append(display_width(m.group(1).strip() if m else label))
        return min(max(widths, default=0) + 2, 52)

    def action_keys(self) -> None:
        rows = [
            ("↑↓ / jk", msg("tui_km_move")),
            ("1-9", msg("tui_km_check")),
            ("space", msg("tui_km_check")),
            ("↵", msg("tui_km_confirm")),
        ]
        if self._has_non_radio:
            rows[2:2] = [("a", msg("tui_km_all")), ("n", msg("tui_km_none"))]
        rows.append(("esc / q", msg("tui_km_back")))
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), rows))

    def _row(self, entry) -> Content:
        from nyxuri.system.width import display_width

        if entry.is_separator:
            return Content.styled(plain(entry.label), "$nyx-dim")
        if entry.radio_group:
            mark = ("◈ ", "$accent") if entry.checked else ("◇ ", "$nyx-dim")
        else:
            mark = ("◉ ", "$success") if entry.checked else ("◯ ", "$nyx-dim")
        label = plain(entry.label)
        m = _TAG_RE.match(label)
        name, tag = (m.group(1).strip(), m.group(2).strip()) if m else (label, "")
        supp = ""
        sm = _SUPP_RE.match(name)
        if sm:
            name, supp = sm.group(1).strip(), sm.group(2).strip()
        suffix = f" ({supp})" if supp else ""
        parts: List[Any] = [mark, name]
        if suffix:
            parts.append((suffix, "$nyx-dim"))
        if tag:
            pad = " " * max(1, self._tag_col - display_width(name) - display_width(suffix))
            parts.append(pad)
            parts.append((tag.casefold(), "$foreground" if tag.casefold() in _LIVE_TAGS else "$nyx-dim"))
        return Content.assemble(*parts)

    def _selected_count(self) -> int:
        from nyxuri.system.ask import checked_keys

        return len(checked_keys(self.entries))

    def _refresh_count(self) -> None:
        self.query_one("#box").border_subtitle = msg("tui_check_count", self._selected_count())

    def _entry_at(self, row: Optional[int]) -> Optional[int]:
        if row is None or not (0 <= row < len(self._row_entry)):
            return None
        return self._row_entry[row]

    def _refresh_rows(self) -> None:
        options = self.query_one(SpineList)
        for r, e_idx in enumerate(self._row_entry):
            if e_idx is not None:
                options.set_row(r, self._row(self.entries[e_idx]))

    def _update_note(self, row: Optional[int]) -> None:
        if not self._has_notes:
            return
        note = ""
        e_idx = self._entry_at(row)
        if e_idx is not None:
            note = getattr(self.entries[e_idx], "note", "") or ""
        nw = self.query_one("#check-note", Static)
        nw.update(note)
        nw.set_class(bool(note), "has-note")

    def compose(self) -> ComposeResult:
        if self._has_radio and self._has_non_radio:
            hint = msg("tui_check_mixed_hint")
        elif self._has_non_radio:
            hint = msg("tui_check_hint")
        else:
            hint = msg("tui_check_radio_hint")
        with Vertical(id="modal-column"):
            box = Vertical(id="box")
            box.border_title = self.title_text
            box.border_subtitle = msg("tui_check_count", self._selected_count())
            with box:
                yield _ChecklistList(
                    self._rows,
                    self._headers,
                    spacers=self._spacers,
                    dim_on_blur=False,
                    id="check-list",
                )
                if self._has_notes:
                    yield Static("", id="check-note", markup=False)
            yield make_hint(hint)

    def on_mount(self) -> None:
        options = self.query_one(SpineList)
        first = next((r for r, e in enumerate(self._row_entry) if e is not None), None)
        options.highlighted = first
        if first is not None and first <= 2:
            options.scroll_home(animate=False)
        self._update_note(first)
        options.focus()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        self._update_note(event.option_index)

    def _flip_and_update(self, row: int) -> None:
        self._flip(row)
        self._refresh_count()

    def _flip(self, row: int) -> None:
        e_idx = self._entry_at(row)
        if e_idx is None:
            return
        target = self.entries[e_idx]
        if target.radio_group:
            for e in self.entries:
                if e.radio_group == target.radio_group:
                    e.checked = e is target
        else:
            target.checked = not target.checked
        self._refresh_rows()

    def action_toggle(self) -> None:
        row = self.query_one(SpineList).highlighted
        if row is not None:
            self._flip_and_update(row)

    def action_all(self, on: bool) -> None:
        for e in self.entries:
            if not e.is_separator and not e.radio_group:
                e.checked = on
        self._refresh_rows()
        self._refresh_count()

    def pick(self, index: int) -> None:
        selectable = [r for r, e in enumerate(self._row_entry) if e is not None]
        if index < len(selectable):
            self.query_one(SpineList).highlighted = selectable[index]
            self._flip_and_update(selectable[index])

    def _maybe_select_radio_on_enter(self) -> bool:
        e_idx = self._entry_at(self.query_one(SpineList).highlighted)
        if e_idx is not None:
            target = self.entries[e_idx]
            if not target.is_separator and target.radio_group and not target.checked:
                self._flip_and_update(self._entry_row[e_idx])
                return True
        return False

    def action_submit(self) -> None:
        from nyxuri.system.ask import checked_keys

        if self._maybe_select_radio_on_enter():
            return
        self.dismiss(checked_keys(self.entries))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        from nyxuri.system.ask import checked_keys

        e_idx = self._entry_at(event.option_index)
        if e_idx is not None:
            target = self.entries[e_idx]
            if not target.is_separator and target.radio_group and not target.checked:
                self._flip_and_update(self._entry_row[e_idx])
                return
        self.dismiss(checked_keys(self.entries))


class TextPromptScreen(ModalScreen):
    """Centered single-line rounded input modal; returns string, None (esc) or CANCEL."""

    def __init__(self, prompt: str, value: str = "", allow_empty: bool = True):
        super().__init__()
        self.prompt = prompt
        self.value = value
        self.allow_empty = allow_empty
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "back", show=False),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box", classes="is-compact")
            box.border_title = self.prompt
            with box:
                with Horizontal(classes="input-row"):
                    yield Static("│ ", classes="input-prefix")
                    yield Input(self.value, compact=True, id="text-input")
                yield Static(msg("tui_text_empty"), id="text-error", classes="error-line", markup=False)
            yield make_hint(msg("tui_text_hint"))

    def on_mount(self) -> None:
        self.query_one("#text-input", Input).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id == "text-input":
            self.query_one("#box").remove_class("has-error")

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if not self.allow_empty and not event.value.strip():
            self.query_one("#box").add_class("has-error")
            return
        self.dismiss(event.value)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)


class PasswordPromptScreen(ModalScreen):
    """Centered masked sudo password modal with in-place retry on failure."""

    MAX_ATTEMPTS = 3

    def __init__(self, verify_fn: Callable[[str], bool], title: str = "", prompt: str = ""):
        super().__init__()
        self.verify_fn = verify_fn
        self.title_text = title or msg("tui_sudo_title")
        self.prompt_text = prompt or msg("tui_sudo_prompt")
        self.attempts_left = self.MAX_ATTEMPTS
        self._verifying = False
        self._aborted = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "abort", show=False),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box", classes="is-compact")
            box.border_title = self.title_text
            with box:
                if self.prompt_text and self.prompt_text != self.title_text:
                    yield Static(self.prompt_text, classes="body", markup=False)
                with Horizontal(classes="input-row"):
                    yield Static("│ ", classes="input-prefix")
                    yield Input("", password=True, compact=True, id="password-input")
                yield Static(msg("tui_sudo_verifying"), id="password-status", classes="status-line", markup=False)
                yield Static("", id="password-error", classes="error-line", markup=False)
            yield make_hint(msg("tui_password_hint"))

    def on_mount(self) -> None:
        self.query_one("#password-input", Input).focus()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if self._verifying or self._aborted or not event.value:
            return
        password = event.value
        box = self.query_one("#box")
        box.remove_class("has-error")
        box.add_class("is-verifying")
        inp = self.query_one("#password-input", Input)
        inp.value = ""
        inp.disabled = True
        self._verifying = True
        self.run_worker(lambda: self._check(password), thread=True, exit_on_error=False)

    def _check(self, password: str) -> None:
        try:
            ok = bool(self.verify_fn(password))
        except Exception:
            ok = False
        finally:
            password = ""
        if not self._aborted:
            try:
                self.app.call_from_thread(self._on_verified, ok)
            except RuntimeError:
                pass

    def _on_verified(self, ok: bool) -> None:
        self._verifying = False
        if self._aborted:
            return
        box = self.query_one("#box")
        box.remove_class("is-verifying")
        if ok:
            self.dismiss(True)
            return
        self.attempts_left -= 1
        if self.attempts_left <= 0:
            self.dismiss(False)
            return
        box.add_class("has-error")
        self.query_one("#password-error", Static).update(
            msg("tui_sudo_wrong", self.attempts_left)
        )
        inp = self.query_one("#password-input", Input)
        inp.disabled = False
        inp.focus()

    def action_cancel(self) -> None:
        self._aborted = True
        self.dismiss(CANCEL)

    def action_abort(self) -> None:
        self._aborted = True
        self.dismiss(False)


class LoadingScreen(ModalScreen):
    """Centered compact loading modal while running a probe in a worker thread."""

    def __init__(self, title: str, work_fn: Callable[[], object]):
        super().__init__()
        self.title_text = title
        self.work_fn = work_fn
        self._aborted = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column", classes="is-dialog"):
            with Vertical(id="box", classes="is-compact"):
                with Horizontal(classes="loading-row"):
                    yield LoadingIndicator(id="loading-spinner")
                    yield Static(self.title_text, id="loading-label", markup=False)
            yield make_hint(msg("tui_loading_hint"))

    def on_mount(self) -> None:
        self.run_worker(self._run_work, thread=True, exit_on_error=False)

    def _run_work(self) -> None:
        try:
            res = self.work_fn()
            payload = ("ok", res)
        except Exception as exc:
            payload = ("err", exc)
        if not self._aborted:
            try:
                self.app.call_from_thread(self.dismiss, payload)
            except RuntimeError:
                pass

    def action_cancel(self) -> None:
        self._aborted = True
        self.dismiss(("cancel", None))


class TaskScreen(Screen):
    """Borderless vertical-spine execution screen: live phase/step tree without box chrome."""

    def __init__(self, title: str, runner_fn: Callable[["TaskScreen"], object], hold_on_output: bool = True):
        super().__init__()
        self.title_text = title
        self.runner_fn = runner_fn
        self.hold_on_output = hold_on_output
        self.hold_open = False
        self.has_output = False
        self.has_summary = False
        self.finished = False
        self.cancelled = False
        self.result_value: object = None
        self.active_proc = None
        self._frame = 0
        self._spin_timer = None
        self._started_at = time.monotonic()
        self._tail_lines: List[str] = []
        self._tail_title = ""
        self._last_blank = False
        self._phases: List[PhaseBlock] = []
        self._steps: dict[str, StepBlock] = {}
        self._active_step_key: Optional[str] = None
        self._flow_log: Optional[RichLog] = None
        self._auto_scroll = True
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="task-stage"):
            with Horizontal(id="task-head"):
                yield Static(f"{SPINNER[0]} ", id="task-spin", markup=False)
                yield Static(self.title_text, id="task-lead", markup=False)
                yield Static("0.0s", id="task-elapsed", markup=False)
            yield VerticalScroll(id="task-log", can_focus=False)
            yield Static("", id="task-tail-title", markup=False)
            yield Static("", id="task-tail-log", markup=False)
            yield make_hint(msg("tui_task_running_hint"), id="task-hint")

    def on_mount(self) -> None:
        self._started_at = time.monotonic()
        self._spin_timer = self.set_interval(0.1, self._spin)
        self.run_worker(self._run_worker, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        if self.finished:
            return
        self._frame = (self._frame + 1) % len(SPINNER)
        self.query_one("#task-spin", Static).update(f"{SPINNER[self._frame]} ")
        elapsed = max(0.0, time.monotonic() - self._started_at)
        self.query_one("#task-elapsed", Static).update(f"{elapsed:.1f}s")
        for phase in self._phases:
            if not phase.finished:
                phase.tick(self._frame)
        for step in self._steps.values():
            if step.status == "running":
                step.tick(self._frame)
        if self._tail_title:
            self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {self._tail_title}")

    def _run_worker(self) -> None:
        try:
            self.result_value = self.runner_fn(self)
        except Exception as exc:
            self.post_result("fail", str(exc))
            self.result_value = False
            ok = False
        else:
            ok = is_ok(self.result_value)
        if not self.cancelled:
            try:
                self.app.call_from_thread(self._on_finished, ok)
            except RuntimeError:
                pass

    def _sync_done_hint(self) -> None:
        if not self.is_attached:
            return
        log = self.query_one("#task-log", VerticalScroll)
        hint_key = "tui_task_done_hint" if log.max_scroll_y > 0 else "tui_task_done_short_hint"
        self.query_one("#task-hint", Static).update(hint_line(msg(hint_key)))
        if self._auto_scroll:
            log.scroll_end(animate=False)

    def _on_finished(self, ok: bool) -> None:
        self.finished = True
        if self._spin_timer is not None:
            self._spin_timer.stop()
        self.clear_tail()
        for phase in self._phases:
            if not phase.finished:
                phase.finish()
        for step in self._steps.values():
            if step.status == "running":
                step.finish("ok" if ok else "fail")
        elapsed = max(0.0, time.monotonic() - self._started_at)
        self.query_one("#task-head").add_class("is-done")
        mark = Text("✓ ", style="green") if ok else Text("✗ ", style="red")
        self.query_one("#task-lead", Static).update(Text.assemble(mark, self.title_text))
        self.query_one("#task-elapsed", Static).update(f"{elapsed:.1f}s")

        self.call_after_refresh(self._sync_done_hint)

        done_bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q,enter,space", "close_if_done", show=False),
            Binding("up,k", "scroll_log(-1)", show=False),
            Binding("down,j", "scroll_log(1)", show=False),
            Binding("pageup", "scroll_page(-1)", show=False),
            Binding("pagedown", "scroll_page(1)", show=False),
            Binding("home,g", "scroll_edge(-1)", show=False),
            Binding("end,G", "scroll_edge(1)", show=False),
        ]
        self._bindings = BindingsMap(done_bindings)
        self.refresh_bindings()
        if not self.hold_open and not (self.hold_on_output and self.has_output) and ok:
            self.dismiss(self.result_value)

    def _scroll_if_following(self) -> None:
        log = self.query_one("#task-log", VerticalScroll)
        if self._auto_scroll or log.scroll_y >= max(0, log.max_scroll_y - 2):
            self.call_after_refresh(log.scroll_end, animate=False)

    def _flow_log_write(self, renderable) -> None:
        if self._flow_log is None:
            self._flow_log = RichLog(
                classes="flow-log", wrap=True, markup=False, highlight=False, min_width=1
            )
            self.query_one("#task-log", VerticalScroll).mount(self._flow_log)
        self._flow_log.write(renderable)

    def start_phase(self, title: str, meta: str = "") -> PhaseBlock:
        self.finish_phase()
        self._active_step_key = None
        self.has_output = True
        self._flow_log = None
        phase = PhaseBlock(title, meta, first=not self._phases)
        self._phases.append(phase)
        self.query_one("#task-log", VerticalScroll).mount(phase)
        self._scroll_if_following()
        return phase

    def finish_phase(self, meta: Optional[str] = None) -> None:
        if self._phases and not self._phases[-1].finished:
            self._phases[-1].finish(meta)

    def start_step(self, key: str, title: str, tag: str = "") -> StepBlock:
        self.has_output = True
        self._flow_log = None
        step = StepBlock(title, tag, status="running")
        self._steps[key] = step
        self._active_step_key = key
        if self._phases and not self._phases[-1].finished:
            self._phases[-1].add_step(step)
        else:
            self.query_one("#task-log", VerticalScroll).mount(step)
        self._scroll_if_following()
        return step

    def step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        step = self._steps.get(key)
        if step is None:
            self.append_line(text)
            return
        self.has_output = True
        step.add_line(text, kind=kind, dim=dim)
        self._scroll_if_following()

    def step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        step = self._steps.get(key)
        if step is None:
            return
        self.has_output = True
        step.add_kv(k, v, kind=kind)
        self._scroll_if_following()

    def step_summary(self, key: str, text: str, *, kind: Optional[str] = None) -> None:
        step = self._steps.get(key)
        if step is None:
            self.append_result(kind, text)
            return
        self.has_output = True
        step.set_summary(text, kind=kind)
        self._scroll_if_following()

    def finish_step(
        self,
        key: str,
        status: str,
        summary: str = "",
        *,
        tag: Optional[str] = None,
        summary_kind: Optional[str] = None,
    ) -> None:
        step = self._steps.get(key)
        if step is None:
            if summary:
                self.append_result(status, summary)
            return
        self.has_output = True
        step.finish(status, summary, tag=tag, summary_kind=summary_kind)
        if self._active_step_key == key:
            self._active_step_key = None
        self._scroll_if_following()

    def add_summary(
        self,
        ok: bool,
        headline: str,
        rows: Sequence[tuple] = (),
        sections: Sequence[tuple] = (),
    ) -> None:
        self.finish_phase()
        self._active_step_key = None
        self.has_output = True
        self.has_summary = True
        self._flow_log = None
        self.query_one("#task-log", VerticalScroll).mount(SummaryBlock(ok, headline, rows, sections))
        self._scroll_if_following()

    def append_line(self, line: str) -> None:
        from nyxuri.tui.record import sanitize_line

        cleaned = sanitize_line(line)
        if self._active_step_key and self._active_step_key in self._steps:
            if cleaned:
                self.has_output = True
                self._steps[self._active_step_key].add_line(cleaned, dim=True)
                self._scroll_if_following()
            return
        if not cleaned:
            if self.has_output and not self._last_blank:
                self._flow_log_write(Text("", overflow="fold"))
                self._last_blank = True
            return
        self._last_blank = False
        self.has_output = True
        self._flow_log_write(format_log_text(cleaned, dim=False))
        self._scroll_if_following()

    def append_result(self, kind: Optional[str], text: str) -> None:
        self._last_blank = False
        self.has_output = True
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].add_line(text, kind=kind, dim=False)
            self._scroll_if_following()
            return
        rendered = Text.assemble(
            mark_text(kind),
            "  ",
            Text(text, style="bright_black" if kind == "skip" else "", overflow="fold"),
        )
        self._flow_log_write(rendered)
        self._scroll_if_following()

    def post_phase(self, title: str, meta: str = "") -> None:
        try:
            self.app.call_from_thread(self.start_phase, title, meta)
        except RuntimeError:
            pass

    def post_finish_phase(self, meta: Optional[str] = None) -> None:
        try:
            self.app.call_from_thread(self.finish_phase, meta)
        except RuntimeError:
            pass

    def post_step_start(self, key: str, title: str, tag: str = "") -> None:
        try:
            self.app.call_from_thread(self.start_step, key, title, tag)
        except RuntimeError:
            pass

    def post_step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        try:
            self.app.call_from_thread(self.step_line, key, text, kind=kind, dim=dim)
        except RuntimeError:
            pass

    def post_step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        try:
            self.app.call_from_thread(self.step_kv, key, k, v, kind=kind)
        except RuntimeError:
            pass

    def post_step_finish(
        self,
        key: str,
        status: str,
        summary: str = "",
        *,
        tag: Optional[str] = None,
        summary_kind: Optional[str] = None,
    ) -> None:
        try:
            self.app.call_from_thread(
                self.finish_step, key, status, summary, tag=tag, summary_kind=summary_kind
            )
        except RuntimeError:
            pass

    def post_summary(
        self,
        ok: bool,
        headline: str,
        rows: Sequence[tuple] = (),
        sections: Sequence[tuple] = (),
    ) -> None:
        try:
            self.app.call_from_thread(self.add_summary, ok, headline, list(rows), list(sections))
        except RuntimeError:
            pass

    def post_line(self, line: str) -> None:
        try:
            self.app.call_from_thread(self.append_line, line)
        except RuntimeError:
            pass

    def post_result(self, kind: Optional[str], text: str) -> None:
        try:
            self.app.call_from_thread(self.append_result, kind, text)
        except RuntimeError:
            pass

    def set_tail(self, title: str, lines: List[str]) -> None:
        width = min(74, max(20, (self.size.width if self.size and self.size.width else 80) - 10))
        self._tail_title = truncate_display(title, width)
        self._tail_lines = [truncate_display(item, width) for item in lines[-TAIL_LINES:]]
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].set_tail(self._tail_lines)
            return
        stage = self.query_one("#task-stage")
        stage.add_class("has-tail")
        self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {self._tail_title}")
        self.query_one("#task-tail-log", Static).update(
            "\n".join(f"→ {item}" for item in self._tail_lines)
        )

    def clear_tail(self) -> None:
        self._tail_title = ""
        self._tail_lines = []
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].clear_tail()
        self.query_one("#task-stage").remove_class("has-tail")

    def post_tail(self, title: str, lines: List[str]) -> None:
        try:
            self.app.call_from_thread(self.set_tail, title, lines)
        except RuntimeError:
            pass

    def post_clear_tail(self) -> None:
        try:
            self.app.call_from_thread(self.clear_tail)
        except RuntimeError:
            pass

    def action_close_if_done(self) -> None:
        if self.finished:
            self.dismiss(self.result_value)

    def action_scroll_log(self, delta: int) -> None:
        self._auto_scroll = False
        log = self.query_one("#task-log", VerticalScroll)
        if delta < 0:
            log.scroll_up(animate=False)
        else:
            log.scroll_down(animate=False)

    def action_scroll_page(self, delta: int) -> None:
        self._auto_scroll = False
        log = self.query_one("#task-log", VerticalScroll)
        if delta < 0:
            log.scroll_page_up(animate=False)
        else:
            log.scroll_page_down(animate=False)

    def action_scroll_edge(self, direction: int) -> None:
        self._auto_scroll = direction > 0
        log = self.query_one("#task-log", VerticalScroll)
        if direction < 0:
            log.scroll_home(animate=False)
        else:
            log.scroll_end(animate=False)

    def action_cancel(self) -> None:
        self.cancelled = True
        proc = self.active_proc
        if proc is not None and proc.poll() is None:
            proc.terminate()
            def _reap():
                try:
                    proc.wait(timeout=0.15)
                except Exception:
                    try:
                        proc.kill()
                    except OSError:
                        pass
            threading.Thread(target=_reap, daemon=True).start()
        self.dismiss(CANCEL)


class WelcomeScreen(Screen):
    """Borderless first-run onboarding with centered plush wordmark & left spine."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q", "quit_welcome", show=False),
        Binding("j,down", "cursor('down')", show=False),
        Binding("k,up", "cursor('up')", show=False),
        Binding("l,L", "toggle_lang", show=False),
        Binding("question_mark", "keys", show=False),
    ]

    _ACTIONS = ("express", "custom", "skip")

    def action_keys(self) -> None:
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), (
            ("↑↓ / jk", msg("tui_km_move")),
            ("↵", msg("tui_km_confirm")),
            ("l", msg("tui_km_lang")),
            ("q / esc", msg("tui_km_quit")),
        )))

    def __init__(self, on_pick: Callable[[str], None]):
        super().__init__()
        self.on_pick = on_pick
        self.busy = False
        self._env_line: str = self._build_env_line()

    def _build_env_line(self) -> str:
        from nyxuri.tui.flow import welcome_probe_line

        return welcome_probe_line()

    def _rows(self) -> List[Content]:
        from nyxuri.system.width import display_width

        total_w = 42
        if self.is_attached and self.app.size.width:
            avail = max(24, self.app.size.width - 6)
            total_w = min(42, avail)
        express_title = msg("tui_welcome_express")
        sub = "niri + noctalia"
        if display_width(express_title) + 2 + display_width(sub) <= total_w:
            pad = total_w - display_width(express_title) - display_width(sub)
            first = Content.assemble(express_title, " " * pad, (sub, "$nyx-dim"))
        else:
            first = Content(express_title)
        return [
            first,
            Content(msg("tui_welcome_custom")),
            Content.styled(msg("tui_welcome_skip"), "$nyx-dim"),
        ]

    def compose(self) -> ComposeResult:
        with Vertical(id="welcome-stage"):
            yield Static("", classes="optical-top")
            yield Wordmark()
            yield Static(self._env_line, id="welcome-env", markup=False)
            with Horizontal(id="welcome-list-center"):
                with Vertical(id="welcome-list-wrap"):
                    yield SpineList(self._rows(), dim_on_blur=False, id="welcome-list")
            yield Static("", classes="optical-bottom")
            with Horizontal(id="welcome-footer"):
                yield Static("", id="welcome-footer-spacer")
                yield Static(hint_line(msg("tui_welcome_hint")), id="welcome-footer-hint")

    def on_mount(self) -> None:
        options = self.query_one("#welcome-list", SpineList)
        options.highlighted = 0
        options.focus()

    def refresh_labels(self) -> None:
        self._env_line = self._build_env_line()
        self.query_one("#welcome-env", Static).update(self._env_line)
        options = self.query_one("#welcome-list", SpineList)
        cur = options.highlighted or 0
        options.set_items(self._rows(), (), cur)
        self.query_one("#welcome-footer-hint", Static).update(hint_line(msg("tui_welcome_hint")))
        options.focus()

    def action_toggle_lang(self) -> None:
        if self.busy:
            return
        from nyxuri.system.i18n import get_lang, set_lang

        nxt = "en" if get_lang() == "zh" else "zh"
        set_lang(nxt, persist=True)
        self.refresh_labels()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self.busy:
            return
        idx = event.option_index
        if 0 <= idx < len(self._ACTIONS):
            self.busy = True
            self.on_pick(self._ACTIONS[idx])

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)

    def action_quit_welcome(self) -> None:
        self.app.exit(0)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#welcome-list", SpineList), f"action_cursor_{direction}")()


class NyxuriApp(App):
    """Single persistent Textual application for Nyxuri."""

    CSS_PATH = Path(__file__).with_name("nyxuri.tcss")
    ENABLE_COMMAND_PALETTE = False
    HORIZONTAL_BREAKPOINTS = [(0, "-narrow"), (60, "-compact"), (88, "-wide")]
    VERTICAL_BREAKPOINTS = [(0, "-short"), (26, "-medium"), (34, "-tall")]
    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
    ]

    def __init__(self, initial_screen_factory: Optional[Callable[[], Screen]] = None):
        super().__init__(ansi_color=True)
        self.register_theme(THEME)
        self.theme = THEME.name
        self._initial_factory = initial_screen_factory
        self._workspace_screen = None
        self._menu_screen = None
        self._welcome_screen: Optional[WelcomeScreen] = None
        self.session = None
        self._pending_waits: set[threading.Event] = set()
        self._unmounting = False

    def on_mount(self) -> None:
        from nyxuri.state import store
        from nyxuri.system.i18n import sync_lang_from_state

        sync_lang_from_state()
        if self._initial_factory is not None:
            self.test_result = None
            self.push_screen(
                self._initial_factory(),
                lambda val: (setattr(self, "test_result", val), self.exit(val)),
            )
            return
        from nyxuri.tui.flow import Session
        from nyxuri.tui.workspace import WorkspaceScreen

        self.session = Session(app=self)
        self._workspace_screen = WorkspaceScreen(self.session)
        self._menu_screen = self._workspace_screen
        self.push_screen(self._workspace_screen)
        if self.session.pending_upgrade_flag is not None:
            flag = self.session.pending_upgrade_flag
            self.session.pending_upgrade_flag = None
            self._workspace_screen.busy = True
            self.run_worker(lambda: self._run_pending_upgrade(flag), thread=True, exit_on_error=False)
        elif not store.is_onboarded():
            self._welcome_screen = WelcomeScreen(self._dispatch_welcome)
            self.push_screen(self._welcome_screen)

    def _dispatch_welcome(self, action: str) -> None:
        self.run_worker(lambda: self._run_welcome_action(action), thread=True, exit_on_error=False)

    def _run_welcome_action(self, action: str) -> None:
        from nyxuri.system.env import log_msg
        from nyxuri.tui.flow import Cancelled, welcome_action

        done = False
        should_exit = False
        try:
            outcome = welcome_action(self.session, action)
            done = bool(outcome)
            should_exit = outcome == "exit"
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        except Exception as exc:
            log_msg("ERROR", f"TUI welcome action failed: {exc}")
            if not self._unmounting:
                try:
                    self.push_and_wait(
                        lambda: ConfirmScreen([str(exc)], [msg("tui_choice_confirm")], 0)
                    )
                except Exception:
                    pass
        finally:
            try:
                self.call_from_thread(self._finish_welcome, done, should_exit)
            except RuntimeError:
                pass

    def _finish_welcome(self, done: bool, should_exit: bool) -> None:
        if should_exit:
            self.exit(0)
            return
        if self._welcome_screen is not None:
            self._welcome_screen.busy = False
            if done and self._welcome_screen.is_attached:
                self._welcome_screen.dismiss(True)
                self._welcome_screen = None
            else:
                self._welcome_screen.refresh_labels()
        self._finish_dispatch()

    def _run_pending_upgrade(self, flag: str) -> None:
        from nyxuri.tui.flow import Cancelled, pending_upgrade

        try:
            pending_upgrade(self.session, flag)
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        finally:
            self.call_from_thread(self._finish_dispatch)

    def _finish_dispatch(self) -> None:
        if self._workspace_screen is not None:
            self._workspace_screen.busy = False
            self._workspace_screen.refresh_all()

    def push_and_wait(self, screen_factory: Callable[[], Screen]):
        """Push a screen/modal from a worker thread and block until it dismisses."""
        if self._unmounting:
            return CANCEL
        done = threading.Event()
        result: list = []
        self._pending_waits.add(done)

        def _push() -> None:
            if self._unmounting:
                done.set()
                return
            screen = screen_factory()
            self.push_screen(screen, lambda val: (result.append(val), done.set()))

        try:
            self.call_from_thread(_push)
        except RuntimeError:
            self._pending_waits.discard(done)
            return CANCEL
        done.wait()
        self._pending_waits.discard(done)
        if self._unmounting:
            return CANCEL
        return result[0] if result else None

    def on_unmount(self) -> None:
        self._unmounting = True
        for ev in list(self._pending_waits):
            ev.set()

    @contextmanager
    def suspend_from_worker(self):
        """Suspend the TUI cleanly from a worker thread for interactive children."""
        if self._unmounting or self._driver is None or not getattr(self._driver, "can_suspend", False):
            yield
            return
        entered = threading.Event()
        done = threading.Event()
        resumed = threading.Event()
        self._pending_waits.add(entered)
        self._pending_waits.add(done)
        self._pending_waits.add(resumed)

        def _hold() -> None:
            try:
                if self._unmounting:
                    return
                with self.suspend():
                    entered.set()
                    done.wait()
            except Exception:
                pass
            finally:
                entered.set()
                resumed.set()

        try:
            self.call_from_thread(_hold)
        except RuntimeError:
            self._pending_waits.discard(entered)
            self._pending_waits.discard(done)
            self._pending_waits.discard(resumed)
            yield
            return
        entered.wait()
        try:
            yield
        finally:
            done.set()
            resumed.wait()
            self._pending_waits.discard(entered)
            self._pending_waits.discard(done)
            self._pending_waits.discard(resumed)

    def action_cancel(self) -> None:
        self.exit(CANCEL)

    def run_persistent(self):
        return self.run(inline=False, mouse=True)
