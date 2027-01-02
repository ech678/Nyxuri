"""Centered modal screens: confirm, choose, text/password prompts, and loading."""

from typing import Any, Callable, List, Optional, Sequence

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import ModalScreen
from textual.widgets import Input, LoadingIndicator, OptionList, RichLog, Static

from nyxuri.system.i18n import msg
from nyxuri.tui.theme import CANCEL, KeymapScreen, make_hint
from nyxuri.tui.widgets import SpineList

class _ChecklistList(SpineList):
    """SpineList for checklists: clicking a row toggles it instead of submitting."""

    def __init__(self, *args: Any, **kwargs: Any) -> None:
        super().__init__(*args, click_toggles=True, on_click_toggle=self._toggle_row, **kwargs)

    def _toggle_row(self, row: int) -> None:
        screen = self.screen
        if hasattr(screen, "_flip_and_update"):
            screen._flip_and_update(row)


class _ListModal(ModalScreen):
    """Shared navigation bindings for centered list modals."""

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one(SpineList), f"action_cursor_{direction}")()

    def on_key(self, event: Any) -> None:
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
        *,
        title: str = "",
    ) -> None:
        super().__init__()
        self.body = body
        self.choices = choices
        self.title_text = title or msg("tui_confirm_title")
        self.default = max(0, min(default, len(choices) - 1)) if choices else 0
        self.selected = self.default
        self.context = [line.rstrip() for line in context if line is not None]
        self._destructive = (
            len(self.choices) >= 2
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

    def _choice_classes(self, idx: int) -> str:
        cls = "confirm-choice"
        if idx == self.selected:
            cls += " is-focused"
            if self._destructive and idx == 1:
                cls += " is-danger"
        return cls

    def _sync_choices(self) -> None:
        for i in range(len(self.choices)):
            w = self.query_one(f"#confirm-choice-{i}", Static)
            is_foc = i == self.selected
            w.set_class(is_foc, "is-focused")
            w.set_class(is_foc and self._destructive and i == 1, "is-danger")

    def compose(self) -> ComposeResult:
        box_classes = "is-destructive" if self._destructive else ""
        with Vertical(id="modal-column", classes="is-dialog"):
            box = Vertical(id="box", classes=box_classes)
            box.border_title = self.title_text
            with box:
                for line in self.body:
                    yield Static(line, classes="body confirm-question", markup=False)
                if self.context:
                    if len(self.context) > 3:
                        yield RichLog(id="confirm-context", min_width=1, markup=False, highlight=False, wrap=True)
                    else:
                        for line in self.context:
                            yield Static(line, classes="confirm-context-line", markup=False)
                with Horizontal(id="confirm-actions"):
                    for i, label in enumerate(self.choices):
                        yield Static(label, id=f"confirm-choice-{i}", classes=self._choice_classes(i), markup=False)
            yield make_hint(msg("tui_confirm_scroll_hint" if len(self.context) > 3 else "tui_confirm_hint"))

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

    def on_click(self, event: Any) -> None:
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


class ChooseScreen(_ListModal):
    """Centered single-choice rounded modal; returns index, None or CANCEL."""

    def __init__(
        self,
        title: str,
        items: Sequence[tuple],
        focus: int = 0,
        body: Sequence[str] = (),
        filterable: bool = True,
    ) -> None:
        super().__init__()
        self.title_text = title
        self.body = list(body)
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
        hint = msg("tui_choose_filter_hint") if self.filterable else msg("tui_choose_hint")
        with Vertical(id="modal-column"):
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


class TextPromptScreen(ModalScreen):
    """Centered single-line rounded input modal; returns string, None (esc) or CANCEL."""

    def __init__(self, prompt: str, value: str = "", allow_empty: bool = True) -> None:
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

    def __init__(self, verify_fn: Callable[[str], bool]) -> None:
        super().__init__()
        self.verify_fn = verify_fn
        self.title_text = msg("tui_sudo_title")
        self.prompt_text = msg("tui_sudo_prompt")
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
        except Exception:  # boundary: isolate sudo verification callback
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

    def __init__(self, title: str, work_fn: Callable[[], object]) -> None:
        super().__init__()
        self.title_text = title
        self.work_fn = work_fn
        self._aborted = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "abort", show=False),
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
        except Exception as exc:  # boundary: isolate background worker callback
            payload = ("err", exc)
        if not self._aborted:
            try:
                self.app.call_from_thread(self.dismiss, payload)
            except RuntimeError:
                pass

    def action_cancel(self) -> None:
        self._aborted = True
        self.dismiss(("cancel", None))

    def action_abort(self) -> None:
        self._aborted = True
        self.dismiss(("abort", None))
