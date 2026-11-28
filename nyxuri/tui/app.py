"""Persistent centered Textual application and shared screen primitives."""

from contextlib import contextmanager
from dataclasses import replace
from pathlib import Path
import re
import threading
from typing import Callable, Iterable, List, Optional, Sequence

from rich.text import Text
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.content import Content
from textual.screen import ModalScreen, Screen
from textual.theme import BUILTIN_THEMES
from textual.widgets import Input, OptionList, RichLog, Static
from textual.widgets.option_list import Option

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE
from nyxuri.tui.record import sanitize_line

_BASE = BUILTIN_THEMES["ansi-dark"]
THEME = replace(
    _BASE,
    name="nyxuri",
    primary="ansi_magenta",
    accent="ansi_magenta",
    variables={**_BASE.variables, "nyx-dim": "ansi_bright_black"},
)

CANCEL = "cancel"
SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
TAIL_LINES = 8

_YES_NO = re.compile(r"\s*[\[(（][yY]/[nN][\])）]\s*[:：]?\s*$")


def plain(text: str) -> str:
    """Line-mode catalog text -> activity-area text: no ANSI, no ── rules, no ▸ / [y/N]."""
    text = ANSI_ESCAPE_RE.sub("", text).strip()
    text = text.strip("─ ").strip()
    text = _YES_NO.sub("", text.removeprefix("▸").strip())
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


class Wordmark(Vertical):
    """Head of a menu screen; centered inside the column."""

    def compose(self) -> ComposeResult:
        yield Static(WORDMARK, id="wordmark-art", markup=False)
        yield Static(_signature(), id="wordmark-line", markup=False)


class PointerList(OptionList):
    """OptionList whose focused row carries the ❯ pointer; header rows are inert."""

    def __init__(self, rows: Sequence[Content], headers: Iterable[int] = (), **kwargs):
        self._rows = list(rows)
        self._headers = set(headers)
        first = next((i for i in range(len(self._rows)) if i not in self._headers), None)
        super().__init__(*self._options(first), compact=True, **kwargs)

    def _options(self, focused: Optional[int]) -> List[Option]:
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
        self._rows = list(rows)
        self._headers = set(headers)
        if focus is None:
            focus = next((i for i in range(len(self._rows)) if i not in self._headers), None)
        self.clear_options()
        self.add_options(self._options(focus))
        if focus is not None:
            self.highlighted = focus

    def watch_highlighted(self, old: Optional[int], new: Optional[int]) -> None:
        for index, focused in ((old, False), (new, True)):
            if index is not None and index < len(self._rows):
                self.replace_option_prompt_at_index(index, self._prompt(index, focused))
        super().watch_highlighted(new)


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
        if event.character and event.character in "123456789":
            event.stop()
            self.pick(int(event.character) - 1)

    def pick(self, index: int) -> None:
        options = self.query_one(PointerList)
        if index < options.option_count:
            options.highlighted = index


class ConfirmScreen(_ListModal):
    """A centered boxed question; returns the chosen index, None (esc) or CANCEL."""

    def __init__(self, body: List[str], choices: List[str], default: int = 0):
        super().__init__()
        self.body = body
        self.choices = choices
        self.default = default

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Vertical(id="box"):
                for line in self.body:
                    yield Static(line, classes="body", markup=False)
                yield PointerList([Content(f"{i + 1}. {c}") for i, c in enumerate(self.choices)])
            yield Static(msg("tui_confirm_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        options.highlighted = self.default
        options.focus()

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
        hint_key: str = "tui_confirm_hint",
        wordmark: bool = False,
    ):
        super().__init__()
        self.title_text = title
        self.body = list(body)
        self.hint_key = hint_key
        self.wordmark = wordmark
        self.rows: List[Content] = []
        self.headers: List[int] = []
        self.index_of: List[Optional[int]] = []
        for i, (label, header) in enumerate(items):
            if header:
                self.headers.append(len(self.rows))
                self.rows.append(Content(header))
                self.index_of.append(None)
            self.rows.append(Content(label))
            self.index_of.append(i)
        self.start = self.index_of.index(focus) if focus in self.index_of else 0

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
                yield PointerList(self.rows, self.headers)
            yield Static(msg(self.hint_key), classes="hint", markup=False)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        options.highlighted = self.start
        if self.start <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        self.dismiss(self.index_of[event.option_index])

    def pick(self, index: int) -> None:
        items = [i for i in self.index_of if i is not None]
        if index < len(items):
            self.dismiss(items[index])


class ChecklistScreen(_ListModal):
    """Centered multi-select over ask.CheckboxEntry rows; returns checked keys, None or CANCEL."""

    BINDINGS = [
        *_ListModal.BINDINGS,
        Binding("space", "toggle", show=False),
        Binding("a", "all(True)", show=False),
        Binding("n", "all(False)", show=False),
    ]

    def __init__(self, title: str, entries: Sequence):
        super().__init__()
        self.title_text = title
        self.entries = list(entries)

    def _row(self, entry) -> Content:
        if entry.is_separator:
            return Content(plain(entry.label))
        return Content.assemble(("◉ " if entry.checked else "◯ "), plain(entry.label))

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            title = _boxed_title(self.title_text)
            if title:
                yield title
            with Vertical(id="box"):
                yield PointerList(
                    [self._row(e) for e in self.entries],
                    [i for i, e in enumerate(self.entries) if e.is_separator],
                )
            yield Static(msg("tui_check_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        first = next((i for i, e in enumerate(self.entries) if not e.is_separator), None)
        options.highlighted = first
        if first is not None and first <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def _flip(self, index: int) -> None:
        target = self.entries[index]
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
            self._flip(index)

    def action_all(self, on: bool) -> None:
        for e in self.entries:
            if not e.is_separator and not e.radio_group:
                e.checked = on
        options = self.query_one(PointerList)
        for i, e in enumerate(self.entries):
            if not e.is_separator:
                options.set_row(i, self._row(e))

    def pick(self, index: int) -> None:
        selectable = [i for i, e in enumerate(self.entries) if not e.is_separator]
        if index < len(selectable):
            self.query_one(PointerList).highlighted = selectable[index]
            self._flip(selectable[index])

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        from nyxuri.system.ask import checked_keys

        self.dismiss(checked_keys(self.entries))


class TextPromptScreen(ModalScreen):
    """Centered single-line text prompt; returns string, None (esc) or CANCEL."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape", "back", show=False),
    ]

    def __init__(self, prompt: str, value: str = ""):
        super().__init__()
        self.prompt = prompt
        self.value = value

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Vertical(id="box"):
                yield Static(self.prompt, classes="body", markup=False)
                yield Input(self.value, compact=True)
            yield Static(msg("tui_text_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        self.query_one(Input).focus()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        self.dismiss(event.value)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)


class PasswordPromptScreen(ModalScreen):
    """Centered masked sudo password modal with in-place retry on failure."""

    MAX_ATTEMPTS = 3

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape", "abort", show=False),
    ]

    def __init__(self, verify_fn: Callable[[str], bool], title: str = "", prompt: str = ""):
        super().__init__()
        self.verify_fn = verify_fn
        self.title_text = title or msg("tui_sudo_title")
        self.prompt_text = prompt or msg("tui_sudo_prompt")
        self.attempts_left = self.MAX_ATTEMPTS
        self._verifying = False
        self._aborted = False

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Static(self.title_text, classes="lead", markup=False)
            with Vertical(id="box"):
                yield Static(self.prompt_text, classes="body", markup=False)
                yield Input("", password=True, compact=True, id="password-input")
                yield Static("", id="password-error", classes="error-line", markup=False)
            yield Static(msg("tui_password_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        self.query_one("#password-input", Input).focus()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if self._verifying or self._aborted:
            return
        password = event.value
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
        if ok:
            self.dismiss(True)
            return
        self.attempts_left -= 1
        if self.attempts_left <= 0:
            self.dismiss(False)
            return
        self.query_one("#box").add_class("has-error")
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
    """Centered spinner modal while running a fast probe in a worker thread."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
    ]

    def __init__(self, title: str, work_fn: Callable[[], object]):
        super().__init__()
        self.title_text = title
        self.work_fn = work_fn
        self.frame = 0
        self._aborted = False

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            with Vertical(id="box"):
                yield Static(f"{SPINNER[0]} {self.title_text}", id="loading-label", classes="body", markup=False)
            yield Static(msg("tui_tail_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        self.set_interval(0.08, self._spin)
        self.run_worker(self._run_work, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        self.frame = (self.frame + 1) % len(SPINNER)
        self.query_one("#loading-label", Static).update(f"{SPINNER[self.frame]} {self.title_text}")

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

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q,enter,space", "close_if_done", show=False),
        Binding("up,k", "scroll_log(-1)", show=False),
        Binding("down,j", "scroll_log(1)", show=False),
        Binding("pageup", "scroll_page(-1)", show=False),
        Binding("pagedown", "scroll_page(1)", show=False),
    ]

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
        self._tail_lines: List[str] = []
        self._tail_title = ""

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Static(f"{SPINNER[0]} {self.title_text}", id="task-lead", classes="lead", markup=False)
            with Vertical(id="box"):
                yield RichLog(id="task-log", markup=False, highlight=False, wrap=True, auto_scroll=True)
                yield Static("", id="task-tail-title", markup=False)
                yield Static("", id="task-tail-log", markup=False)
            yield Static(msg("tui_tail_hint"), id="task-hint", classes="hint", markup=False)

    def on_mount(self) -> None:
        self._spin_timer = self.set_interval(0.08, self._spin)
        self.run_worker(self._run_worker, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        if self.finished:
            return
        self._frame = (self._frame + 1) % len(SPINNER)
        self.query_one("#task-lead", Static).update(f"{SPINNER[self._frame]} {self.title_text}")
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
            ok = self.result_value is None or self.result_value is True or self.result_value == 0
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
        mark = Text("✓ ", style="green") if ok else Text("✗ ", style="red")
        lead = Text.assemble(mark, self.title_text)
        self.query_one("#task-lead", Static).update(lead)
        self.query_one("#task-hint", Static).update(msg("tui_task_done_hint"))
        if not self.hold_open and not (self.hold_on_output and self.has_output) and ok:
            self.dismiss(self.result_value)

    def append_line(self, line: str) -> None:
        cleaned = sanitize_line(line)
        log = self.query_one("#task-log", RichLog)
        if not cleaned:
            if self.has_output:
                log.write("")
            return
        self.has_output = True
        log.write(Text.from_ansi(cleaned))

    def append_result(self, kind: Optional[str], text: str) -> None:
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
        self._tail_title = title
        self._tail_lines = lines[-TAIL_LINES:]
        box = self.query_one("#box")
        box.add_class("has-tail")
        self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {title}")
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
        if not self.finished:
            return
        log = self.query_one("#task-log", RichLog)
        if delta < 0:
            log.scroll_up(animate=False)
        else:
            log.scroll_down(animate=False)

    def action_scroll_page(self, delta: int) -> None:
        if not self.finished:
            return
        log = self.query_one("#task-log", RichLog)
        if delta < 0:
            log.scroll_page_up(animate=False)
        else:
            log.scroll_page_down(animate=False)

    def action_cancel(self) -> None:
        self.cancelled = True
        proc = self.active_proc
        if proc is not None and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=1)
            except Exception:
                proc.kill()
        self.dismiss(CANCEL)


class MainMenuScreen(Screen):
    """Persistent centered main menu screen."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,q", "quit_menu", show=False),
        Binding("j", "cursor('down')", show=False),
        Binding("k", "cursor('up')", show=False),
    ]

    def __init__(self, on_pick: Callable[[int], None]):
        super().__init__()
        from nyxuri.system.i18n import get_lang

        self.on_pick = on_pick
        self.rows: List[Content] = []
        self.headers: List[int] = []
        self.index_of: List[Optional[int]] = []
        self._focus_item = 0
        self._lang = get_lang()
        self.busy = False
        self._build_rows()

    def _build_rows(self) -> None:
        from nyxuri.tui.flow import menu_items

        items, _ = menu_items()
        self.rows = []
        self.headers = []
        self.index_of = []
        for i, (label, header) in enumerate(items):
            if header:
                self.headers.append(len(self.rows))
                self.rows.append(Content(header))
                self.index_of.append(None)
            self.rows.append(Content(label))
            self.index_of.append(i)

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Wordmark()
            with Vertical(id="box"):
                yield PointerList(self.rows, self.headers)
            yield Static(msg("tui_menu_hint"), id="menu-hint", classes="hint", markup=False)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        start = self.index_of.index(self._focus_item) if self._focus_item in self.index_of else 0
        options.highlighted = start
        if start <= 2:
            options.scroll_home(animate=False)
        options.focus()

    def refresh_labels(self) -> None:
        from nyxuri.system.i18n import get_lang

        options = self.query_one(PointerList)
        lang = get_lang()
        if lang != self._lang:
            self._lang = lang
            self._build_rows()
            start = self.index_of.index(self._focus_item) if self._focus_item in self.index_of else 0
            options.set_items(self.rows, self.headers, start)
            if start <= 2:
                options.scroll_home(animate=False)
            self.query_one("#menu-hint", Static).update(msg("tui_menu_hint"))
        options.focus()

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

    def action_quit_menu(self) -> None:
        self.app.exit(0)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one(PointerList), f"action_cursor_{direction}")()

    def on_key(self, event) -> None:
        if self.busy:
            return
        if event.character and event.character in "123456789":
            event.stop()
            items = [i for i in self.index_of if i is not None]
            pos = int(event.character) - 1
            if pos < len(items):
                self._focus_item = items[pos]
                self.busy = True
                self.on_pick(items[pos])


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
        if self._driver is None or not getattr(self._driver, "can_suspend", False):
            yield
            return
        entered = threading.Event()
        done = threading.Event()
        resumed = threading.Event()

        def _hold() -> None:
            try:
                with self.suspend():
                    entered.set()
                    done.wait()
            finally:
                resumed.set()

        self.call_later(_hold)
        entered.wait()
        try:
            yield
        finally:
            done.set()
            resumed.wait()

    def action_cancel(self) -> None:
        self.exit(CANCEL)

    def run_persistent(self):
        return self.run(inline=False, mouse=False)
