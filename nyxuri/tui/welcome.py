"""Onboarding welcome screen."""

from typing import Any, Callable, List, Optional, Sequence

from textual import events
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.tui.theme import CANCEL, WORDMARK, KeymapScreen, Wordmark, hint_line, make_hint
from nyxuri.tui.widgets import SpineList

def welcome_probe_line() -> str:
    """Ultra-concise 1-line local environment summary for WelcomeScreen."""
    import shutil
    from nyxuri.system.compositors import COMPOSITORS
    from nyxuri.system.env import get_env
    from nyxuri.system.pkg import aur_helper

    bits: List[str] = []
    if shutil.which("pacman"):
        bits.append("Arch")
        helper = aur_helper()
        if helper:
            bits.append(helper)
    else:
        bits.append(msg("tui_env_nonarch"))

    conf = get_env().config_dir
    probe_names = sorted(set(COMPOSITORS.keys()) | {"kitty", "fish", "noctalia"})
    existing = [name for name in probe_names if (conf / name).exists()]
    if existing:
        preview = ", ".join(existing[:3]) + ("…" if len(existing) > 3 else "")
        bits.append(msg("tui_env_existing", preview))
    return "   ".join(bits)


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

    def __init__(self, on_pick: Callable[[str], None]) -> None:
        super().__init__()
        self.on_pick = on_pick
        self.busy = False
        self._env_line: str = self._build_env_line()

    def _build_env_line(self) -> str:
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
        if 0 <= idx < len(self._ACTIONS):
            self.busy = True
            self.on_pick(self._ACTIONS[idx])

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)

    def action_quit_welcome(self) -> None:
        self.app.exit(0)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#welcome-list", SpineList), f"action_cursor_{direction}")()
