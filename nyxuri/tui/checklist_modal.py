"""Multi-select checklist modal screen."""

import re
from typing import Any, List, Optional, Sequence

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Vertical
from textual.content import Content
from textual.widgets import OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.tui.modals import _ChecklistList, _ListModal
from nyxuri.tui.theme import KeymapScreen, make_hint, plain
from nyxuri.tui.widgets import SpineList

_TAG_RE = re.compile(r"^(.*?)\s+\[([^\]]+)\]\s*$")
_SUPP_RE = re.compile(r"^(.*?)\s+\(([^)]+)\)$")
_LIVE_TAGS = {"running", "运行中"}


class ChecklistScreen(_ListModal):
    """Centered multi-select rounded modal; title & count embedded in border."""

    def __init__(self, title: str, entries: Sequence[Any]) -> None:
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
        return min(max(widths, default=0) + 4, 54)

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

    def _row(self, entry: Any) -> Content:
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
        return sum(
            1
            for e in self.entries
            if not e.is_separator and e.checked and getattr(e, "count_in_summary", True)
        )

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
        first = next(
            (r for r, e in enumerate(self._row_entry) if e is not None and self.entries[e].radio_group and self.entries[e].checked),
            next((r for r, e in enumerate(self._row_entry) if e is not None), None),
        )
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
