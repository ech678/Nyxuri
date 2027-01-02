"""Editorial onboarding welcome screen."""

from typing import Callable, List, Optional

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import OptionList, Static

from nyxuri.system.compositors import detect_preferred_wm
from nyxuri.system.i18n import msg
from nyxuri.system.width import truncate_display
from nyxuri.tui.theme import CANCEL, WELCOME_W, KeymapScreen, Wordmark
from nyxuri.tui.widgets import SpineList


class WelcomeScreen(Screen):
    """Centered borderless launch poster: wordmark, README slogan, clean spine choices."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q", "quit_welcome", show=False),
        Binding("j,down", "cursor('down')", show=False),
        Binding("k,up", "cursor('up')", show=False),
        Binding("l,L", "toggle_lang", show=False),
        Binding("question_mark", "keys", show=False),
    ]

    _ITEMS = (
        ("express", "tui_welcome_express", "tui_welcome_express_desc"),
        ("custom", "tui_welcome_custom", "tui_welcome_custom_desc"),
        ("skip", "tui_welcome_skip", "tui_welcome_skip_desc"),
    )

    def __init__(self, on_pick: Callable[[str], None]) -> None:
        super().__init__()
        self.on_pick = on_pick
        self.busy = False
        self._active_action = "express"
        self._entry_actions: List[Optional[str]] = []

    def action_keys(self) -> None:
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), (
            ("↑↓ / jk", msg("tui_km_move")),
            ("↵", msg("tui_km_confirm")),
            ("l", msg("tui_km_lang")),
            ("q / esc", msg("tui_km_quit")),
        )))

    def _is_short(self) -> bool:
        return bool(self.is_attached and self.app.size.height and self.app.size.height < 26)

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            avail = max(26, self.app.size.width - 8)
            return min(WELCOME_W, avail)
        return WELCOME_W

    def _build_rows(self) -> tuple[List[Content], List[int], List[Optional[str]]]:
        total_w = self._content_width()
        short = self._is_short()
        wm = detect_preferred_wm()
        rows: List[Content] = []
        spacers: List[int] = []
        actions: List[Optional[str]] = []

        for idx, (action, title_key, desc_key) in enumerate(self._ITEMS):
            if idx and not short:
                spacers.append(len(rows))
                rows.append(Content(""))
                actions.append(None)

            title_disp = truncate_display(msg(title_key), total_w)
            head_title = (title_disp, "$nyx-dim") if (action == "skip" and self._active_action != "skip") else title_disp
            if short:
                rows.append(Content.assemble(head_title))
            else:
                desc_raw = msg(desc_key, wm) if action == "express" else msg(desc_key)
                desc_disp = truncate_display(desc_raw, total_w)
                rows.append(Content.assemble(head_title, "\n", (desc_disp, "$nyx-dim")))
            actions.append(action)

        return rows, spacers, actions

    def _refresh_list(self, keep_action: Optional[str] = None) -> None:
        if not self.is_mounted:
            return
        if keep_action:
            self._active_action = keep_action
        rows, spacers, actions = self._build_rows()
        self._entry_actions = actions
        target_row = next((i for i, a in enumerate(actions) if a == self._active_action), 0)
        lst = self.query_one("#welcome-list", SpineList)
        lst.set_items(rows, (), target_row, spacers=spacers)

    def _sync_active_rows(self) -> None:
        if not self.is_mounted:
            return
        rows, _spacers, actions = self._build_rows()
        lst = self.query_one("#welcome-list", SpineList)
        if len(actions) != len(self._entry_actions):
            self._refresh_list(self._active_action)
            return
        for i, row in enumerate(rows):
            if actions[i] is not None:
                lst.set_row(i, row)

    def compose(self) -> ComposeResult:
        rows, spacers, actions = self._build_rows()
        self._entry_actions = actions
        with Vertical(id="welcome-stage"):
            yield Wordmark()
            yield Static(msg("tui_welcome_tagline"), id="welcome-tagline", markup=False)
            yield Static(msg("tui_welcome_yukkuri"), id="welcome-yukkuri", markup=False)
            with Horizontal(id="welcome-list-center"):
                with Vertical(id="welcome-list-wrap"):
                    yield SpineList(rows, spacers=spacers, dim_on_blur=False, id="welcome-list")

    def on_mount(self) -> None:
        options = self.query_one("#welcome-list", SpineList)
        options.highlighted = 0
        options.focus()

    def on_resize(self) -> None:
        self._refresh_list(self._active_action)

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id != "welcome-list":
            return
        idx = event.option_index
        if 0 <= idx < len(self._entry_actions) and self._entry_actions[idx]:
            nxt = self._entry_actions[idx]
            if nxt != self._active_action:
                self._active_action = nxt
                self._sync_active_rows()

    def refresh_labels(self) -> None:
        self.query_one("#welcome-tagline", Static).update(msg("tui_welcome_tagline"))
        self.query_one("#welcome-yukkuri", Static).update(msg("tui_welcome_yukkuri"))
        self._refresh_list(self._active_action)
        self.query_one("#welcome-list", SpineList).focus()

    def action_toggle_lang(self) -> None:
        if self.busy:
            return
        from nyxuri.state.store import set_saved_lang
        from nyxuri.system.i18n import get_lang, set_lang

        nxt = "en" if get_lang() == "zh" else "zh"
        set_lang(nxt)
        set_saved_lang(nxt)
        self.refresh_labels()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self.busy:
            return
        idx = event.option_index
        if 0 <= idx < len(self._entry_actions) and self._entry_actions[idx]:
            self.busy = True
            self.on_pick(self._entry_actions[idx])

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)

    def action_quit_welcome(self) -> None:
        self.app.exit(0)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#welcome-list", SpineList), f"action_cursor_{direction}")()
