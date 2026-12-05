"""Persistent centered Textual application and shared screen primitives."""

from contextlib import contextmanager
from dataclasses import replace
from pathlib import Path
import re
import threading
import time
from typing import Callable, Iterable, List, Optional, Sequence

from rich.text import Text
from textual import events
from textual.app import App, ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import ModalScreen, Screen
from textual.theme import BUILTIN_THEMES
from textual.widgets import (
    Footer,
    Input,
    LoadingIndicator,
    OptionList,
    RichLog,
    Static,
)
from textual.widgets.option_list import Option

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE, truncate_display
from nyxuri.tui.record import is_ok, sanitize_line

_BASE = BUILTIN_THEMES["ansi-dark"]
THEME = replace(
    _BASE,
    name="nyxuri",
    primary="ansi_magenta",
    accent="ansi_magenta",
    variables={
        **_BASE.variables,
        "nyx-dim": "ansi_bright_black",
        "footer-background": "ansi_default",
        "footer-foreground": "ansi_default",
        "footer-item-background": "ansi_default",
        "footer-key-foreground": "ansi_magenta",
        "footer-key-background": "ansi_default",
        "footer-description-foreground": "ansi_bright_black",
        "footer-description-background": "ansi_default",
        "block-cursor-foreground": "ansi_black",
        "block-cursor-background": "ansi_magenta",
    },
)

CANCEL = "cancel"
SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
TAIL_LINES = 8

_YES_NO = re.compile(r"\s*[\[(（][yY]/[nN][\])）]\s*[:：]?\s*$")


def plain(text: str) -> str:
    """Line-mode catalog text -> activity-area text: no ANSI, no ── rules, no ▸ / :: / [y/N]."""
    text = ANSI_ESCAPE_RE.sub("", text).strip()
    text = text.strip("─ ").strip()
    text = text.removeprefix("::").removeprefix("▸").strip()
    text = _YES_NO.sub("", text)
    return text.rstrip(":：").strip()


WORDMARK = "\n".join((
    "███╗   ██╗██╗   ██╗██╗  ██╗    ██╗   ██╗██████╗ ██╗",
    "████╗  ██║╚██╗ ██╔╝╚██╗██╔╝    ██║   ██║██╔══██╗██║",
    "██╔██╗ ██║ ╚████╔╝  ╚███╔╝     ██║   ██║██████╔╝██║",
    "██║╚██╗██║  ╚██╔╝   ██╔██╗     ██║   ██║██╔══██╗██║",
    "██║ ╚████║   ██║   ██╔╝ ██╗    ╚██████╔╝██║  ██║██║",
    "╚═╝  ╚═══╝   ╚═╝   ╚═╝  ╚═╝     ╚═════╝ ╚═╝  ╚═╝╚═╝",
))


def _signature() -> str:
    from nyxuri.system.env import get_env

    env = get_env()
    home, conf = str(env.home), str(env.config_dir)
    where = "~" + conf[len(home):] if conf.startswith(home) else conf
    return f"nyxuri {env.version.removeprefix('v')} · {where}"


def make_footer() -> Footer:
    """Transparent, compact Footer driven by active screen BINDINGS."""
    return Footer(compact=True, show_command_palette=False)


class Wordmark(Vertical):
    """Head of the main menu screen; centered inside the column."""

    def compose(self) -> ComposeResult:
        yield Static(WORDMARK, id="wordmark-art", markup=False)
        yield Static(_signature(), id="wordmark-line", markup=False)


class PointerList(OptionList):
    """OptionList whose focused row carries the ❯ pointer; header rows are inert."""

    def __init__(self, rows: Sequence[Content], headers: Iterable[int] = (), **kwargs):
        self._rows = list(rows)
        self._headers = set(headers)
        first = next((i for i in range(len(self._rows)) if i not in self._headers), None)
        super().__init__(*self._build_options(first), compact=True, **kwargs)

    def _build_options(self, focused: Optional[int]) -> List[Option]:
        return [
            Option(self._prompt(i, i == focused), disabled=i in self._headers)
            for i in range(len(self._rows))
        ]

    def _prompt(self, index: int, focused: bool) -> Content:
        if index in self._headers:
            return self._rows[index]
        return Content.assemble("❯ " if focused else "  ", self._rows[index])

    def set_row(self, index: int, row: Content) -> None:
        self._rows[index] = row
        self.replace_option_prompt_at_index(index, self._prompt(index, index == self.highlighted))

    def set_items(self, rows: Sequence[Content], headers: Iterable[int] = (), focus: Optional[int] = None) -> None:
        self.clear_options()
        self._rows = list(rows)
        self._headers = set(headers)
        if focus is None:
            focus = next((i for i in range(len(self._rows)) if i not in self._headers), None)
        self.add_options(self._build_options(focus))
        if focus is not None:
            self.highlighted = focus

    def watch_highlighted(self, old: Optional[int], new: Optional[int]) -> None:
        for index, focused in ((old, False), (new, True)):
            if index is not None and index < len(self._rows) and index < self.option_count:
                self.replace_option_prompt_at_index(index, self._prompt(index, focused))
        super().watch_highlighted(new)
        if new is not None and (new - 1) in self._headers:
            target = 0 if new <= 2 else new - 1
            if self.scroll_y > target:
                self.scroll_to(y=target, animate=False)


class _ChecklistList(PointerList):
    """PointerList for checklists: clicking a row toggles it instead of submitting."""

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


def _boxed_title(title: str):
    return Static(title, classes="lead", markup=False) if title else None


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
        getattr(self.query_one(PointerList), f"action_cursor_{direction}")()

    def on_key(self, event) -> None:
        if isinstance(self.focused, Input):
            return
        if event.character and event.character in "123456789":
            event.stop()
            self.pick(int(event.character) - 1)

    def pick(self, index: int) -> None:
        options = self.query_one(PointerList)
        if index < options.option_count:
            options.highlighted = index


class ConfirmScreen(_ListModal):
    """A centered boxed question; returns the chosen index, None (esc) or CANCEL."""

    def __init__(
        self,
        body: List[str],
        choices: List[str],
        default: int = 0,
        context: Sequence[str] = (),
    ):
        super().__init__()
        self.body = body
        self.choices = choices
        self.default = max(0, min(default, len(choices) - 1)) if choices else 0
        self.context = [line.rstrip() for line in context if line is not None]
        self._destructive = (
            len(self.choices) == 2
            and self.default == 0
            and self.choices[0] == msg("tui_choice_cancel")
        )
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", msg("tui_bind_back")),
            Binding("enter", "select_current", msg("tui_bind_confirm")),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
            Binding("pageup", "scroll_context(-1)", show=False),
            Binding("pagedown", "scroll_context(1)", show=False),
        ])

    def compose(self) -> ComposeResult:
        box_classes = "is-destructive" if self._destructive else ""
        with Vertical(id="column"):
            with Vertical(id="box", classes=box_classes):
                if len(self.context) > 3:
                    yield RichLog(id="confirm-context", markup=False, highlight=False, wrap=True)
                else:
                    for line in self.context:
                        yield Static(line, classes="confirm-context-line", markup=False)
                for line in self.body:
                    yield Static(line, classes="body", markup=False)
                yield PointerList([Content(f"{i + 1}. {c}") for i, c in enumerate(self.choices)])
        yield make_footer()

    def on_mount(self) -> None:
        if len(self.context) > 3:
            ctx_log = self.query_one("#confirm-context", RichLog)
            for line in self.context:
                ctx_log.write(Text.from_ansi(line))
        options = self.query_one(PointerList)
        options.highlighted = self.default
        options.focus()

    def action_select_current(self) -> None:
        idx = self.query_one(PointerList).highlighted
        if idx is not None and idx < len(self.choices):
            self.dismiss(idx)

    def action_scroll_context(self, delta: int) -> None:
        if len(self.context) <= 3:
            return
        ctx_log = self.query_one("#confirm-context", RichLog)
        if delta < 0:
            ctx_log.scroll_page_up(animate=False)
        else:
            ctx_log.scroll_page_down(animate=False)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        self.dismiss(event.option_index)

    def pick(self, index: int) -> None:
        if index < len(self.choices):
            self.dismiss(index)


class ChooseScreen(_ListModal):
    """Centered single choice over (label, group header) items; returns index, None or CANCEL."""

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
            Binding("escape,q", "back", msg("tui_bind_back")),
            Binding("enter", "select_current", msg("tui_bind_open"), show=True),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
            Binding("up", "cursor('up')", show=False),
            Binding("down", "cursor('down')", show=False),
        ]
        if self.filterable:
            bindings.insert(2, Binding("slash", "start_filter", msg("tui_bind_filter")))
        self._bindings = BindingsMap(bindings)

    def _build_filtered(self, query: str) -> None:
        needle = query.strip().casefold()
        self.rows = []
        self.headers = []
        self.index_of = []
        pending_header: Optional[str] = None
        for i, (label, header) in enumerate(self._all_items):
            if header:
                pending_header = header
            if needle and needle not in label.casefold():
                continue
            if pending_header:
                self.headers.append(len(self.rows))
                self.rows.append(Content.styled(pending_header, "$nyx-dim"))
                self.index_of.append(None)
                pending_header = None
            self.rows.append(Content(label))
            self.index_of.append(i)

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            if self.wordmark:
                yield Wordmark()
            title = _boxed_title(self.title_text)
            if title:
                yield title
            with Vertical(id="box"):
                for line in self.body:
                    yield Static(line, classes="body", markup=False)
                if self.filterable:
                    with Horizontal(id="filter-row"):
                        yield Static("❯ ", classes="input-prefix")
                        yield Input(
                            "",
                            placeholder=msg("tui_filter_placeholder"),
                            compact=True,
                            id="filter-input",
                        )
                    yield Static(msg("tui_pkg_none_filtered"), id="filter-empty", markup=False)
                yield PointerList(self.rows, self.headers)
        yield make_footer()

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        options.highlighted = self.start
        if self.start <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def action_select_current(self) -> None:
        options = self.query_one(PointerList)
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
        options = self.query_one(PointerList)
        options.set_items(self.rows, self.headers, self.start)
        options.focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._build_filtered(event.value)
        box = self.query_one("#box")
        options = self.query_one(PointerList)
        if not self.rows:
            box.add_class("filter-empty")
            options.set_items([], (), None)
        else:
            box.remove_class("filter-empty")
            options.set_items(self.rows, self.headers)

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
            getattr(self.query_one(PointerList), f"action_cursor_{direction}")()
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


class ChecklistScreen(_ListModal):
    """Centered multi-select over ask.CheckboxEntry rows; returns checked keys, None or CANCEL."""

    def __init__(self, title: str, entries: Sequence):
        super().__init__()
        self.title_text = title
        self.entries = list(entries)
        has_non_radio = any(not e.is_separator and not e.radio_group for e in self.entries)
        bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("space", "toggle", msg("tui_bind_toggle")),
            Binding("enter", "submit", msg("tui_bind_confirm")),
            Binding("escape,q", "back", msg("tui_bind_back")),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
        ]
        if has_non_radio:
            bindings.insert(2, Binding("a", "all(True)", msg("tui_bind_all")))
            bindings.insert(3, Binding("n", "all(False)", msg("tui_bind_none")))
        self._bindings = BindingsMap(bindings)

    def _row(self, entry) -> Content:
        if entry.is_separator:
            return Content.styled(plain(entry.label), "$nyx-dim")
        if entry.radio_group:
            mark = ("◈ ", "$accent") if entry.checked else ("◇ ", "$nyx-dim")
        else:
            mark = ("◉ ", "$success") if entry.checked else ("◯ ", "$nyx-dim")
        return Content.assemble(mark, plain(entry.label))

    def _selected_count(self) -> int:
        from nyxuri.system.ask import checked_keys

        return len(checked_keys(self.entries))

    def _refresh_count(self) -> None:
        self.query_one("#check-count", Static).update(msg("tui_check_count", self._selected_count()))

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Horizontal(id="check-head"):
                yield Static(self.title_text, classes="header-title", markup=False)
                yield Static("", classes="header-meta", markup=False)
                yield Static(msg("tui_check_count", self._selected_count()), id="check-count", markup=False)
            with Vertical(id="box"):
                yield _ChecklistList(
                    [self._row(e) for e in self.entries],
                    [i for i, e in enumerate(self.entries) if e.is_separator],
                )
        yield make_footer()

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        first = next((i for i, e in enumerate(self.entries) if not e.is_separator), None)
        options.highlighted = first
        if first is not None and first <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def _flip_and_update(self, index: int) -> None:
        self._flip(index)
        self._refresh_count()

    def _flip(self, index: int) -> None:
        target = self.entries[index]
        if target.is_separator:
            return
        if target.radio_group:
            for e in self.entries:
                if e.radio_group == target.radio_group:
                    e.checked = e is target
        else:
            target.checked = not target.checked
        options = self.query_one(PointerList)
        for i, e in enumerate(self.entries):
            if not e.is_separator:
                options.set_row(i, self._row(e))

    def action_toggle(self) -> None:
        index = self.query_one(PointerList).highlighted
        if index is not None:
            self._flip_and_update(index)

    def action_all(self, on: bool) -> None:
        for e in self.entries:
            if not e.is_separator and not e.radio_group:
                e.checked = on
        options = self.query_one(PointerList)
        for i, e in enumerate(self.entries):
            if not e.is_separator:
                options.set_row(i, self._row(e))
        self._refresh_count()

    def pick(self, index: int) -> None:
        selectable = [i for i, e in enumerate(self.entries) if not e.is_separator]
        if index < len(selectable):
            self.query_one(PointerList).highlighted = selectable[index]
            self._flip_and_update(selectable[index])

    def action_submit(self) -> None:
        from nyxuri.system.ask import checked_keys

        self.dismiss(checked_keys(self.entries))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        from nyxuri.system.ask import checked_keys

        self.dismiss(checked_keys(self.entries))


class TextPromptScreen(ModalScreen):
    """Centered single-line text prompt; returns string, None (esc) or CANCEL."""

    def __init__(self, prompt: str, value: str = "", allow_empty: bool = True):
        super().__init__()
        self.prompt = prompt
        self.value = value
        self.allow_empty = allow_empty
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "back", msg("tui_bind_back")),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Vertical(id="box"):
                yield Static(self.prompt, classes="body", markup=False)
                with Horizontal(classes="input-row"):
                    yield Static("❯ ", classes="input-prefix")
                    yield Input(self.value, compact=True, id="text-input")
                yield Static(msg("tui_text_empty"), id="text-error", classes="error-line", markup=False)
        yield make_footer()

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
            Binding("escape", "abort", msg("tui_choice_cancel")),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Static(self.title_text, classes="lead", markup=False)
            with Vertical(id="box"):
                yield Static(self.prompt_text, classes="body", markup=False)
                with Horizontal(classes="input-row"):
                    yield Static("❯ ", classes="input-prefix")
                    yield Input("", password=True, compact=True, id="password-input")
                yield Static(msg("tui_sudo_verifying"), id="password-status", classes="status-line", markup=False)
                yield Static("", id="password-error", classes="error-line", markup=False)
        yield make_footer()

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
    """Centered LoadingIndicator modal while running a fast probe in a worker thread."""

    def __init__(self, title: str, work_fn: Callable[[], object]):
        super().__init__()
        self.title_text = title
        self.work_fn = work_fn
        self._aborted = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", msg("tui_bind_abort"), priority=True),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Vertical(id="box"):
                with Horizontal(classes="loading-row"):
                    yield LoadingIndicator(id="loading-spinner")
                    yield Static(self.title_text, id="loading-label", markup=False)
        yield make_footer()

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
    """Centered execution & output screen: keeps engine work inside the TUI."""

    def __init__(self, title: str, runner_fn: Callable[["TaskScreen"], object], hold_on_output: bool = True):
        super().__init__()
        self.title_text = title
        self.runner_fn = runner_fn
        self.hold_on_output = hold_on_output
        self.hold_open = False
        self.has_output = False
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
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", msg("tui_bind_abort"), priority=True),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Horizontal(id="task-head"):
                yield LoadingIndicator(id="task-spinner")
                yield Static(self.title_text, id="task-lead", classes="lead", markup=False)
                yield Static("", id="task-elapsed", markup=False)
            with Vertical(id="box"):
                yield RichLog(id="task-log", markup=False, highlight=False, wrap=True, auto_scroll=True)
                yield Static("", id="task-tail-title", markup=False)
                yield Static("", id="task-tail-log", markup=False)
        yield make_footer()

    def on_mount(self) -> None:
        self._started_at = time.monotonic()
        self._spin_timer = self.set_interval(0.1, self._spin)
        self.run_worker(self._run_worker, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        if self.finished:
            return
        if self._tail_title:
            self._frame = (self._frame + 1) % len(SPINNER)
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

    def _on_finished(self, ok: bool) -> None:
        self.finished = True
        if self._spin_timer is not None:
            self._spin_timer.stop()
        self.clear_tail()
        elapsed = max(0.0, time.monotonic() - self._started_at)
        head = self.query_one("#task-head")
        head.add_class("is-done")
        self.query_one("#box").add_class("is-done")
        mark = Text("✓ ", style="green") if ok else Text("✗ ", style="red")
        self.query_one("#task-lead", Static).update(Text.assemble(mark, self.title_text))
        self.query_one("#task-elapsed", Static).update(msg("tui_task_elapsed", elapsed))

        done_bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q,enter,space", "close_if_done", msg("tui_bind_back")),
            Binding("up,k", "scroll_log(-1)", msg("tui_bind_scroll")),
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

    def append_line(self, line: str) -> None:
        cleaned = sanitize_line(line)
        log = self.query_one("#task-log", RichLog)
        if not cleaned:
            if self.has_output and not self._last_blank:
                log.write("")
                self._last_blank = True
            return
        self._last_blank = False
        self.has_output = True
        log.write(Text.from_ansi(cleaned))

    def append_result(self, kind: Optional[str], text: str) -> None:
        self._last_blank = False
        self.has_output = True
        if kind == "ok":
            line = Text.assemble("  └ ", ("✓", "green"), f" {text}")
        elif kind == "fail":
            line = Text.assemble("  └ ", ("✗", "red"), f" {text}")
        elif kind == "warn":
            line = Text.assemble("  └ ", ("!", "yellow"), f" {text}")
        elif kind == "skip":
            line = Text.assemble("  └ ", (text, "bright_black"))
        else:
            line = Text(f"  └ {text}")
        self.query_one("#task-log", RichLog).write(line)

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
        width = min(66, max(20, (self.size.width if self.size and self.size.width else 72) - 8))
        self._tail_title = truncate_display(title, width)
        self._tail_lines = [truncate_display(item, width) for item in lines[-TAIL_LINES:]]
        box = self.query_one("#box")
        box.add_class("has-tail")
        self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {self._tail_title}")
        self.query_one("#task-tail-log", Static).update(
            "\n".join(f"→ {item}" for item in self._tail_lines)
        )

    def clear_tail(self) -> None:
        self._tail_title = ""
        self._tail_lines = []
        self.query_one("#box").remove_class("has-tail")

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
        log = self.query_one("#task-log", RichLog)
        if delta < 0:
            log.scroll_up(animate=False)
        else:
            log.scroll_down(animate=False)

    def action_scroll_page(self, delta: int) -> None:
        log = self.query_one("#task-log", RichLog)
        if delta < 0:
            log.scroll_page_up(animate=False)
        else:
            log.scroll_page_down(animate=False)

    def action_scroll_edge(self, direction: int) -> None:
        log = self.query_one("#task-log", RichLog)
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


class MainMenuScreen(Screen):
    """Persistent centered main menu screen with flat grouped list and / quick filter."""

    def __init__(self, on_pick: Callable[[int], None]):
        super().__init__()
        from nyxuri.system.i18n import get_lang

        self.on_pick = on_pick
        self.rows: List[Content] = []
        self.headers: List[int] = []
        self.index_of: List[Optional[int]] = []
        self._focus_item = 0
        self._lang = get_lang()
        self._filtering = False
        self._filter_query = ""
        self.busy = False
        self._build_rows()
        self._apply_bindings()

    def _apply_bindings(self) -> None:
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back_or_quit", msg("tui_bind_quit")),
            Binding("enter", "open_selected", msg("tui_bind_open")),
            Binding("slash", "start_filter", msg("tui_bind_filter")),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
        ])

    def _build_rows(self) -> None:
        from nyxuri.tui.flow import MENU

        needle = self._filter_query.strip().casefold()
        self.rows = []
        self.headers = []
        self.index_of = []
        global_idx = 0
        for group_key, entries in MENU:
            group_title = msg(group_key)
            matched = []
            for key, _action in entries:
                label = msg(key)
                if not needle or needle in label.casefold():
                    matched.append((global_idx, label))
                global_idx += 1
            if not matched:
                continue
            self.headers.append(len(self.rows))
            self.rows.append(Content.styled(group_title, "$nyx-dim"))
            self.index_of.append(None)
            for idx, label in matched:
                self.rows.append(Content(label))
                self.index_of.append(idx)

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Wordmark()
            yield Static("", id="menu-status", markup=False)
            with Vertical(id="box"):
                with Horizontal(id="filter-row"):
                    yield Static("❯ ", classes="input-prefix")
                    yield Input("", placeholder=msg("tui_filter_placeholder"), compact=True, id="filter-input")
                yield Static(msg("tui_pkg_none_filtered"), id="filter-empty", markup=False)
                yield PointerList(self.rows, self.headers)
        yield make_footer()

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        start = self.index_of.index(self._focus_item) if self._focus_item in self.index_of else 0
        options.highlighted = start
        if start <= 2:
            options.scroll_home(animate=False)
        options.focus()
        self.run_worker(self._load_status, thread=True, exit_on_error=False)

    def _load_status(self) -> None:
        try:
            from nyxuri.deploy import engine
            from nyxuri.state import store

            recs = store.all_plugins()
            enabled = sum(1 for r in recs.values() if r.get("state") == "enabled")
            audit = engine.audit_plugins()
            attention = sum(1 for v in audit.values() if v != "Synced")
            text = msg("tui_menu_status", enabled, attention)
        except Exception:
            text = ""
        try:
            self.app.call_from_thread(self._apply_status, text)
        except RuntimeError:
            pass

    def _apply_status(self, text: str) -> None:
        if self.is_attached:
            self.query_one("#menu-status", Static).update(text)

    def _rebuild_list(self, focus_global: Optional[int] = None) -> None:
        self._build_rows()
        box = self.query_one("#box")
        options = self.query_one(PointerList)
        if not self.rows:
            box.add_class("filter-empty")
            options.set_items([], (), None)
            return
        box.remove_class("filter-empty")
        start = focus_global if focus_global in self.index_of else None
        row_idx = self.index_of.index(start) if start is not None else None
        options.set_items(self.rows, self.headers, row_idx)
        if row_idx is None or row_idx <= 2:
            options.scroll_home(animate=False)

    def refresh_labels(self) -> None:
        from nyxuri.system.i18n import get_lang

        lang = get_lang()
        if lang != self._lang:
            self._lang = lang
            self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
            self.query_one("#filter-empty", Static).update(msg("tui_pkg_none_filtered"))
            self._rebuild_list(self._focus_item)
            self._apply_bindings()
            self.refresh_bindings()
        self.run_worker(self._load_status, thread=True, exit_on_error=False)
        self.query_one(PointerList).focus()

    def action_start_filter(self) -> None:
        if self._filtering:
            return
        self._filtering = True
        self.query_one("#box").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = ""
        inp.focus()

    def _stop_filter(self) -> None:
        self._filtering = False
        self._filter_query = ""
        box = self.query_one("#box")
        box.remove_class("filtering")
        box.remove_class("filter-empty")
        self._rebuild_list(self._focus_item)
        self.query_one(PointerList).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._filter_query = event.value
        self._rebuild_list()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "filter-input":
            self.action_open_selected()

    def action_open_selected(self) -> None:
        if self.busy:
            return
        options = self.query_one(PointerList)
        pos = options.highlighted
        if pos is None or pos >= len(self.index_of):
            return
        idx = self.index_of[pos]
        if idx is not None:
            self._focus_item = idx
            self.busy = True
            self.on_pick(idx)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self.busy:
            return
        idx = self.index_of[event.option_index]
        if idx is not None:
            self._focus_item = idx
            self.busy = True
            self.on_pick(idx)

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)

    def action_back_or_quit(self) -> None:
        if self._filtering:
            self._stop_filter()
            return
        self.app.exit(0)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one(PointerList), f"action_cursor_{direction}")()

    def on_key(self, event) -> None:
        if self.busy or isinstance(self.focused, Input):
            return
        if event.character and event.character in "123456789":
            event.stop()
            items = [i for i in self.index_of if i is not None]
            pos = int(event.character) - 1
            if pos < len(items):
                idx = items[pos]
                self._focus_item = idx
                row_idx = self.index_of.index(idx)
                self.query_one(PointerList).highlighted = row_idx
                self.busy = True
                self.on_pick(idx)


class NyxuriApp(App):
    """Single persistent centered Textual application for Nyxuri."""

    CSS_PATH = Path(__file__).with_name("nyxuri.tcss")
    ENABLE_COMMAND_PALETTE = False
    HORIZONTAL_BREAKPOINTS = [(0, "-narrow"), (60, "-wide")]
    VERTICAL_BREAKPOINTS = [(0, "-short"), (26, "-medium"), (34, "-tall")]
    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
    ]

    def __init__(self, initial_screen_factory: Optional[Callable[[], Screen]] = None):
        super().__init__(ansi_color=True)
        self.register_theme(THEME)
        self.theme = THEME.name
        self._initial_factory = initial_screen_factory
        self._menu_screen: Optional[MainMenuScreen] = None
        self.session = None
        self._pending_waits: set[threading.Event] = set()
        self._unmounting = False

    def on_mount(self) -> None:
        if self._initial_factory is not None:
            self.test_result = None
            self.push_screen(
                self._initial_factory(),
                lambda val: (setattr(self, "test_result", val), self.exit(val)),
            )
            return
        from nyxuri.tui.flow import Session

        self.session = Session(app=self)
        self._menu_screen = MainMenuScreen(self._dispatch_menu)
        self.push_screen(self._menu_screen)
        if self.session.pending_upgrade_flag is not None:
            flag = self.session.pending_upgrade_flag
            self.session.pending_upgrade_flag = None
            self._menu_screen.busy = True
            self.run_worker(lambda: self._run_pending_upgrade(flag), thread=True, exit_on_error=False)

    def _run_pending_upgrade(self, flag: str) -> None:
        from nyxuri.tui.flow import Cancelled, pending_upgrade

        try:
            pending_upgrade(self.session, flag)
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        finally:
            self.call_from_thread(self._finish_dispatch)

    def _dispatch_menu(self, index: int) -> None:
        self.run_worker(lambda: self._run_menu_action(index), thread=True, exit_on_error=False)

    def _run_menu_action(self, index: int) -> None:
        from nyxuri.system.env import log_msg
        from nyxuri.tui.flow import Cancelled, menu_items

        _, actions = menu_items()
        try:
            actions[index](self.session)
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        except Exception as exc:
            log_msg("ERROR", f"TUI menu action failed: {exc}")
            if not self._unmounting:
                try:
                    self.push_and_wait(
                        lambda: ConfirmScreen([str(exc)], [msg("tui_choice_confirm")], 0)
                    )
                except Exception:
                    pass
        finally:
            try:
                self.call_from_thread(self._finish_dispatch)
            except RuntimeError:
                pass

    def _finish_dispatch(self) -> None:
        if self._menu_screen is not None:
            self._menu_screen.busy = False
            self._menu_screen.refresh_labels()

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
