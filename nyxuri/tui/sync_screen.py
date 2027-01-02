"""Borderless dual-pane ConfigSyncScreen with live colored per-plugin diff preview."""

from __future__ import annotations

from typing import List, Optional, Tuple

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import OptionList, RichLog, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.theme import CANCEL, hint_line
from nyxuri.tui.widgets import SpineList


def _diff_text(line: str) -> Text:
    if line.startswith(("+++ ", "--- ")):
        return Text(line, style="bold", overflow="fold")
    if line.startswith("@@ "):
        return Text(line, style="bright_black", overflow="fold")
    if line.startswith("+"):
        return Text(line, style="green", overflow="fold")
    if line.startswith("-"):
        return Text(line, style="red", overflow="fold")
    return Text(line, style="bright_black", overflow="fold")


class ConfigSyncScreen(Screen):
    """Dual-pane config sync: pick changed plugins + strategy on left, live diff on right."""

    def __init__(
        self,
        diffs: List[Tuple[str, List[str], bool]],
        *,
        focus_uid: str = "",
        missing_deps: Optional[List[str]] = None,
    ) -> None:
        super().__init__()
        # Each diff item: (uid, diff_lines, is_drifted)
        self._diffs = list(diffs)
        self._missing_deps = list(missing_deps or [])
        self._checked: set[str] = (
            {focus_uid}
            if focus_uid and any(u == focus_uid for u, _, _ in self._diffs)
            else {u for u, _, _ in self._diffs}
        )
        self._adopt = False
        self._backup = True
        self._focus_uid = focus_uid if any(u == focus_uid for u, _, _ in self._diffs) else (
            self._diffs[0][0] if self._diffs else ""
        )
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("space", "toggle_current", show=False),
            Binding("m", "toggle_mode", show=False),
            Binding("b", "toggle_backup", show=False),
            Binding("a", "toggle_all", show=False),
            Binding("enter", "submit", show=False, priority=True),
            Binding("pageup", "scroll_diff(-1)", show=False),
            Binding("pagedown", "scroll_diff(1)", show=False),
        ])

    def _left_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(24, w - 4)
            return 34
        return 34

    def _row_content(self, uid: str, is_drifted: bool) -> Content:
        total_w = self._left_width()
        checked = uid in self._checked
        mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
        tag = msg("tui_sync_tag_drift" if is_drifted else "tui_sync_tag_update")
        tag_w = display_width(tag)
        name = truncate_display(uid, max(8, total_w - 2 - tag_w - 2))
        gap = max(2, total_w - 2 - display_width(name) - tag_w)
        return Content.assemble(mark, name, " " * gap, (tag, "$warning" if is_drifted else "$accent"))

    def _build_rows(self) -> List[Content]:
        return [self._row_content(uid, drifted) for uid, _lines, drifted in self._diffs]

    def _policy_text(self) -> Content:
        safe_mark = ("◈ ", "$accent") if not self._adopt else ("◇ ", "$nyx-dim")
        adopt_mark = ("◈ ", "$accent") if self._adopt else ("◇ ", "$nyx-dim")
        bk_mark = ("◉ ", "$success") if self._backup else ("◯ ", "$nyx-dim")
        return Content.assemble(
            safe_mark, (msg("tui_sync_mode_safe"), "$foreground" if not self._adopt else "$nyx-dim"),
            "\n",
            adopt_mark, (msg("tui_sync_mode_adopt"), "$foreground" if self._adopt else "$nyx-dim"),
            "\n",
            bk_mark, (msg("tui_sync_opt_backup"), "$foreground" if self._backup else "$nyx-dim"),
        )

    def _hint_text(self) -> str:
        return msg("tui_sync_hint", len(self._checked))

    def compose(self) -> ComposeResult:
        with Vertical(id="stage"):
            yield Static(msg("tui_sync_title"), id="sync-title", classes="pane-head", markup=False)
            with Horizontal(classes="split-panes pane-frame", id="sync-panes"):
                with Vertical(classes="left-pane", id="sync-left"):
                    yield Static(msg("tui_sync_sec_plugins"), classes="pane-head", markup=False)
                    yield SpineList(
                        self._build_rows(),
                        dim_on_blur=False,
                        click_toggles=True,
                        on_click_toggle=self._toggle_row,
                        id="sync-list",
                    )
                    yield Static(msg("tui_sync_sec_policy"), id="sync-policy-head", markup=False)
                    yield Static(self._policy_text(), id="sync-policy")
                with Vertical(classes="right-pane", id="sync-right"):
                    yield Static("", id="sync-diff-meta", classes="pane-head", markup=False)
                    yield RichLog(id="sync-diff-log", wrap=True, markup=False, highlight=False, min_width=1)
            yield Static(hint_line(self._hint_text()), id="sync-hint")

    def on_mount(self) -> None:
        if not self._diffs:
            self.query_one("#sync-diff-meta", Static).update(msg("tui_sync_empty"))
            return
        lst = self.query_one("#sync-list", SpineList)
        idx = next((i for i, (u, _, _) in enumerate(self._diffs) if u == self._focus_uid), 0)
        lst.highlighted = idx
        lst.focus()
        self._render_diff(idx)

    def _render_diff(self, idx: Optional[int]) -> None:
        meta_w = self.query_one("#sync-diff-meta", Static)
        log = self.query_one("#sync-diff-log", RichLog)
        log.clear()
        if idx is None or not (0 <= idx < len(self._diffs)):
            meta_w.update(msg("tui_sync_empty"))
            return
        uid, lines, _drifted = self._diffs[idx]
        self._focus_uid = uid
        meta_w.update(msg("tui_sync_diff_meta_named", uid, len(lines)))
        for line in lines[:400]:
            log.write(_diff_text(line))
        if len(lines) > 400:
            log.write(Text(f"… (+{len(lines) - 400} lines)", style="bright_black"))

    def _refresh_hints(self) -> None:
        self.query_one("#sync-policy", Static).update(self._policy_text())
        self.query_one("#sync-hint", Static).update(hint_line(self._hint_text()))

    def _toggle_row(self, idx: int) -> None:
        if not (0 <= idx < len(self._diffs)):
            return
        uid, _lines, drifted = self._diffs[idx]
        if uid in self._checked:
            self._checked.discard(uid)
        else:
            self._checked.add(uid)
        self.query_one("#sync-list", SpineList).set_row(idx, self._row_content(uid, drifted))
        self._refresh_hints()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "sync-list":
            self._render_diff(event.option_index)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#sync-list", SpineList), f"action_cursor_{direction}")()

    def action_toggle_current(self) -> None:
        row = self.query_one("#sync-list", SpineList).highlighted
        if row is not None:
            self._toggle_row(row)

    def action_toggle_all(self) -> None:
        if len(self._checked) == len(self._diffs):
            self._checked.clear()
        else:
            self._checked = {u for u, _, _ in self._diffs}
        lst = self.query_one("#sync-list", SpineList)
        for idx, (uid, _lines, drifted) in enumerate(self._diffs):
            lst.set_row(idx, self._row_content(uid, drifted))
        self._refresh_hints()

    def action_toggle_mode(self) -> None:
        self._adopt = not self._adopt
        self._refresh_hints()

    def action_toggle_backup(self) -> None:
        self._backup = not self._backup
        self._refresh_hints()

    def action_scroll_diff(self, delta: int) -> None:
        log = self.query_one("#sync-diff-log", RichLog)
        log.scroll_page_up(animate=False) if delta < 0 else log.scroll_page_down(animate=False)

    def action_submit(self) -> None:
        chosen = [u for u, _, _ in self._diffs if u in self._checked]
        if not chosen:
            return
        self.dismiss({
            "configs": chosen,
            "adopt": self._adopt,
            "backup": self._backup,
        })

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
