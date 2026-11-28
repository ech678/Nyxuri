"""One inline run: the shared base every activity area is built on."""

from dataclasses import replace
from pathlib import Path
import re
from typing import Iterable, List, Optional, Sequence

from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.content import Content
from textual.theme import BUILTIN_THEMES
from textual.widgets import Input, OptionList, Static
from textual.widgets.option_list import Option

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE

_BASE = BUILTIN_THEMES["ansi-dark"]
THEME = replace(
    _BASE,
    name="nyxuri",
    primary="ansi_magenta",
    accent="ansi_magenta",
    variables={**_BASE.variables, "nyx-dim": "ansi_bright_black"},
)

CANCEL = "cancel"

_YES_NO = re.compile(r"\s*[\[(（][yY]/[nN][\])）]\s*[:：]?\s*$")


def plain(text: str) -> str:
    """Line-mode catalog text → activity-area text: no ANSI, no ── rules, no ▸ / [y/N]."""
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
    """Head of a menu screen; part of the activity area, so every redraw keeps it."""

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
        return [Option(self._prompt(i, i == focused), disabled=i in self._headers)
                for i in range(len(self._rows))]

    def _prompt(self, index: int, focused: bool) -> Content:
        if index in self._headers:
            return self._rows[index]
        return Content.assemble("❯ " if focused else "  ", self._rows[index])

    def set_row(self, index: int, row: Content) -> None:
        self._rows[index] = row
        self.replace_option_prompt_at_index(index, self._prompt(index, index == self.highlighted))

    def watch_highlighted(self, old: Optional[int], new: Optional[int]) -> None:
        for index, focused in ((old, False), (new, True)):
            if index is not None and index < len(self._rows):
                self.replace_option_prompt_at_index(index, self._prompt(index, focused))
        super().watch_highlighted(new)


class InlineApp(App):
    CSS_PATH = Path(__file__).with_name("nyxuri.tcss")
    INLINE_PADDING = 0
    ENABLE_COMMAND_PALETTE = False
    HORIZONTAL_BREAKPOINTS = [(0, "-narrow"), (60, "-wide")]
    VERTICAL_BREAKPOINTS = [(0, "-short"), (20, "-tall")]
    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True, system=True),
        Binding("escape,q", "back", show=False),
        Binding("j", "cursor('down')", show=False),
        Binding("k", "cursor('up')", show=False),
    ]

    def __init__(self):
        super().__init__(ansi_color=True)
        self.register_theme(THEME)
        self.theme = THEME.name

    def run_inline(self):
        return self.run(inline=True, mouse=False)

    def action_cancel(self) -> None:
        self.exit(CANCEL)

    def action_back(self) -> None:
        self.exit(None)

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


class Confirm(InlineApp):
    """A boxed question; returns the chosen index, None (esc) or CANCEL."""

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
        self.exit(event.option_index)

    def pick(self, index: int) -> None:
        if index < len(self.choices):
            self.exit(index)


def _boxed_title(title: str):
    return Static(title, classes="lead", markup=False) if title else None


class Choose(InlineApp):
    """Single choice over (label, group header) items; returns an item index, None or CANCEL."""

    def __init__(self, title: str, items: Sequence[tuple], focus: int = 0,
                 body: Sequence[str] = (), hint_key: str = "tui_confirm_hint", wordmark: bool = False):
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
        options.focus()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        self.exit(self.index_of[event.option_index])

    def pick(self, index: int) -> None:
        items = [i for i in self.index_of if i is not None]
        if index < len(items):
            self.exit(items[index])


class Checklist(InlineApp):
    """Multiple choice over ask.CheckboxEntry rows; returns checked keys, None or CANCEL."""

    BINDINGS = [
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
                yield PointerList([self._row(e) for e in self.entries],
                                  [i for i, e in enumerate(self.entries) if e.is_separator])
            yield Static(msg("tui_check_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        options = self.query_one(PointerList)
        options.highlighted = next((i for i, e in enumerate(self.entries) if not e.is_separator), None)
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
        self.exit(checked_keys(self.entries))


class TextPrompt(InlineApp):
    """One line of text; returns the string, None (esc) or CANCEL."""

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
        self.exit(event.value)

    def action_cursor(self, direction: str) -> None:
        pass

    def on_key(self, event) -> None:
        pass


SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
TAIL_LINES = 8


class Tail(InlineApp):
    """Run a non-interactive program with an 8-line log tail; returns (code, tail) or CANCEL."""

    def __init__(self, title: str, argv: Sequence[str], timeout: int):
        super().__init__()
        self.title_text = title
        self.argv = list(argv)
        self.timeout = timeout
        self.tail: List[str] = []
        self.frame = 0
        self.proc = None

    def compose(self) -> ComposeResult:
        with Vertical(id="column"):
            yield Static("", id="tail-title", classes="lead", markup=False)
            yield Static("", id="tail-log", classes="detail", markup=False)
            yield Static(msg("tui_tail_hint"), classes="hint", markup=False)

    def on_mount(self) -> None:
        self._spin()
        self.set_interval(0.08, self._spin)
        self.run_worker(self._pump, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        self.frame = (self.frame + 1) % len(SPINNER)
        self.query_one("#tail-title", Static).update(f"{SPINNER[self.frame]} {self.title_text}")

    def _push(self, line: str) -> None:
        self.tail = (self.tail + [line])[-20:]
        self.query_one("#tail-log", Static).update(
            "\n".join(f"→ {l}" for l in self.tail[-TAIL_LINES:]))

    def _post(self, fn, *args) -> None:
        try:
            self.call_from_thread(fn, *args)
        except RuntimeError:
            pass

    def _pump(self) -> None:
        import subprocess
        import threading

        try:
            self.proc = subprocess.Popen(
                self.argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, errors="replace", bufsize=1,
            )
        except OSError as exc:
            self._post(self.exit, (127, [str(exc)]))
            return
        timed_out = []

        def expire():
            timed_out.append(True)
            self.proc.kill()

        timer = threading.Timer(self.timeout, expire)
        timer.start()
        try:
            for raw in self.proc.stdout:
                line = ANSI_ESCAPE_RE.sub("", raw.rstrip("\n").split("\r")[-1]).rstrip()
                if line:
                    self._post(self._push, line)
            code = self.proc.wait()
        finally:
            timer.cancel()
            self.proc.stdout.close()
        if timed_out:
            code = 124
        self._post(self.exit, (128 - code if code < 0 else code, list(self.tail)))

    def action_cancel(self) -> None:
        if self.proc is not None and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=2)
            except Exception:
                self.proc.kill()
        self.exit(CANCEL)

    def action_back(self) -> None:
        pass

    def action_cursor(self, direction: str) -> None:
        pass

    def on_key(self, event) -> None:
        pass
