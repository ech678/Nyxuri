
import io
import os
import sys
from contextlib import redirect_stderr, redirect_stdout
from typing import Any, Callable, List, Optional, Sequence

from nyxuri.system.i18n import msg
from nyxuri.tui.screens import (
    CANCEL,
    ChooseScreen,
    ConfirmScreen,
    LoadingScreen,
    TaskScreen,
    TextPromptScreen,
)
from nyxuri.tui.backend import TuiBackend
from nyxuri.tui.record import Record, is_ok


class Cancelled(Exception):
    """Ctrl+C in a screen: unwind to the top and leave cleanly."""


class LoadingAborted(Exception):
    """Esc in LoadingScreen: abort only the current probe and stay in the TUI."""


def quiet_call(fn: Callable[..., Any], *args: Any) -> Any:
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        return fn(*args)


def _captured(fn: Callable[..., Any], *args: Any) -> tuple[int, List[str], List[str]]:
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        rc = fn(*args)
    code = rc if isinstance(rc, int) else 0
    return code, out.getvalue().splitlines(), err.getvalue().splitlines()


class _TaskStream:
    """Line-buffered stdout/stderr stand-in streaming into an active TaskScreen."""

    def __init__(self, task: TaskScreen) -> None:
        self.task = task
        self._pending = ""

    def write(self, text: str) -> int:
        if not text:
            return 0
        self._pending += text
        *lines, self._pending = self._pending.split("\n")
        for line in lines:
            self.task.post_line(line.split("\r")[-1])
        return len(text)

    def flush(self) -> None:
        if self._pending:
            self.task.post_line(self._pending.split("\r")[-1])
            self._pending = ""

    def isatty(self) -> bool:
        return False


class Session:
    def __init__(self, app: Any, record: Optional[Record] = None) -> None:
        from nyxuri.system.env import PENDING_UPGRADE_ENV

        self.app = app
        self.record = record or Record()
        self.backend = TuiBackend(self.record, app=app)
        self.workshop_cache: dict = {}
        self.pending_upgrade_flag: Optional[str] = os.environ.pop(PENDING_UPGRADE_ENV, None)

    def invalidate_workshop(self, clear_details: bool = False) -> None:
        self.workshop_cache.pop("audit", None)
        if clear_details:
            self.workshop_cache.pop("details", None)

    def ask(self, screen_factory: Callable[[], Any]) -> Any:
        answer = self.app.push_and_wait(screen_factory)
        if answer == CANCEL:
            raise Cancelled
        return answer

    def choose(
        self,
        title: str,
        labels: List[str],
        focus: int = 0,
        *,
        body: Sequence[str] = (),
    ) -> Optional[int]:
        return self.ask(lambda: ChooseScreen(title, [(label, None) for label in labels], focus, body=body))

    def confirm(
        self,
        body: List[str],
        choices: List[str],
        default: int = 0,
        context: Sequence[str] = (),
    ) -> Optional[int]:
        return self.ask(lambda: ConfirmScreen(body, choices, default, context=context))

    def text(self, prompt: str, value: str = "", *, allow_empty: bool = True) -> Optional[str]:
        answer = self.ask(lambda: TextPromptScreen(prompt, value, allow_empty=allow_empty))
        return answer.strip() if isinstance(answer, str) else None

    def loading(self, title: str, work_fn: Callable[[], object]) -> Any:
        status, payload = self.ask(lambda: LoadingScreen(title, work_fn))
        if status == "cancel":
            raise Cancelled
        if status == "abort":
            raise LoadingAborted
        if status == "err":
            raise payload
        return payload

    def run_task(
        self,
        title: str,
        fn: Callable[[TaskScreen], object],
        *,
        hold_on_output: bool = True,
    ) -> Any:
        res = self.app.push_and_wait(lambda: TaskScreen(title, fn, hold_on_output=hold_on_output))
        if res == CANCEL or self.backend.cancelled:
            self.backend.cancelled = False
            raise Cancelled
        return res

    def failure_task(self, title: str, key: str, label: str, message: str) -> None:
        def _fail(task: TaskScreen) -> bool:
            task.post_step_start(key, label)
            task.post_step_finish(key, "fail", message)
            task.has_summary = True
            task.hold_open = True
            return False

        self.run_task(title, _fail, hold_on_output=True)

    def _run_in_task(self, task: TaskScreen, fn: Callable[..., Any], *args: Any, **kwargs: Any) -> Any:
        from nyxuri.system import ask

        ask.set_backend(self.backend)
        self.backend.active_task = task
        stream = _TaskStream(task)
        orig_out, orig_err = sys.stdout, sys.stderr
        sys.stdout = stream
        sys.stderr = stream
        try:
            try:
                return fn(*args, **kwargs)
            except SystemExit as exc:
                return exc.code in (0, None)
        finally:
            stream.flush()
            sys.stdout = orig_out
            sys.stderr = orig_err
            self.backend.active_task = None
            ask.set_backend(None)


class _TaskReporter:
    """Adapter passed to pure-stdlib workflows for structured TaskScreen output."""

    def __init__(self, task: TaskScreen) -> None:
        self.task = task

    def phase(self, title: str, meta: str = "") -> None:
        self.task.post_phase(title, meta)

    def step_start(self, key: str, title: str, tag: str = "") -> None:
        self.task.post_step_start(key, title, tag)

    def step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        self.task.post_step_line(key, text, kind=kind, dim=dim)

    def step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        self.task.post_step_kv(key, k, v, kind=kind)

    def step_finish(self, key: str, status: str, summary: str = "", *, tag: Optional[str] = None) -> None:
        self.task.post_step_finish(key, status, summary, tag=tag)

    def summary(self, ok: bool, headline: str, rows: Any = (), sections: Any = ()) -> None:
        self.task.post_summary(ok, headline, rows, sections)


def _needs_root(uids: List[str]) -> bool:
    from nyxuri.host.workflows import _configs_need_root

    return _configs_need_root(uids)


def _unit_meta(uid: str) -> tuple:
    """Return (manifest_or_None, type_label, target_disp, short_tag)."""
    from nyxuri.deploy import catalog
    from nyxuri.deploy.manifest import living_path_display

    try:
        m = catalog.load_plugin(uid)
    except (OSError, ValueError, KeyError, TypeError):
        return None, msg("tui_type_config"), f"~/.config/{uid}", ""
    if m.is_runtime:
        return m, msg("tui_type_runtime"), "", "runtime"
    if m.is_hook_only:
        return m, msg("tui_type_hook_only"), "", "hook-only"
    where = living_path_display(m)
    if m.merge:
        return m, msg("tui_type_merge"), where, "merge"
    return m, msg("tui_type_config"), where, ""


def _call_with_hold(s: Session, task: TaskScreen, fn: Callable[..., Any], *args: Any, **kwargs: Any) -> Any:
    res = s._run_in_task(task, fn, *args, **kwargs)
    task.hold_open = True
    return res


def run_outcome_task(s: Session, title: str, fn: Callable[..., Any], *args: Any, **kwargs: Any) -> Any:
    s.backend.dismissed = False

    def _work(task: TaskScreen) -> Any:
        ok = s._run_in_task(task, fn, *args, **kwargs)
        good = is_ok(ok)
        if s.backend.dismissed:
            task.post_result("skip", msg("tui_cancelled"))
            return True
        if not task.has_summary and (not good or not task.has_output):
            task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
        task.hold_open = True
        return ok

    res = s.run_task(title, _work, hold_on_output=True)
    return res
