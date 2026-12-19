"""Shared TUI flow primitives: Session, TaskScreen adapters, and submenu helpers."""

import os
import sys
from typing import Callable, List, Optional, Sequence

from nyxuri.system import ask
from nyxuri.system.i18n import msg
from nyxuri.system.steps import describe_steps
from nyxuri.tui.app import (
    CANCEL,
    ChooseScreen,
    ConfirmScreen,
    LoadingScreen,
    NyxuriApp,
    TaskScreen,
    TextPromptScreen,
)
from nyxuri.tui.backend import TuiBackend
from nyxuri.tui.record import Record, is_ok


class Cancelled(Exception):
    """Ctrl+C in a screen: unwind to the top and leave cleanly."""


class _TaskStream:
    """Line-buffered stdout/stderr stand-in streaming into an active TaskScreen."""

    def __init__(self, task: TaskScreen, encoding: str = "utf-8"):
        self.task = task
        self.encoding = encoding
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
    def __init__(self, record: Optional[Record] = None, app: Optional[NyxuriApp] = None):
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

    def ask(self, screen_factory):
        if self.app is None:
            raise RuntimeError("Session.ask called without an active NyxuriApp")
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

    def loading(self, title: str, work_fn: Callable[[], object]):
        status, payload = self.ask(lambda: LoadingScreen(title, work_fn))
        if status == "cancel":
            raise Cancelled
        if status == "err":
            raise payload
        return payload

    def run_task(
        self,
        title: str,
        fn: Callable[[TaskScreen], object],
        *,
        hold_on_output: bool = True,
    ):
        if self.app is None:
            return self.act(lambda: fn(_DummyTask(self.record)))
        res = self.app.push_and_wait(lambda: TaskScreen(title, fn, hold_on_output=hold_on_output))
        if res == CANCEL or self.backend.cancelled:
            self.backend.cancelled = False
            raise Cancelled
        return res

    def act(self, fn: Callable, *args, **kwargs):
        """Run engine code with TuiBackend installed and stdout/stderr routed cleanly."""
        if self.backend.active_task is not None or self.app is None:
            ask.set_backend(self.backend)
            try:
                if self.backend.active_task is not None:
                    try:
                        return fn(*args, **kwargs)
                    except SystemExit as exc:
                        return exc.code in (0, None)
                with self.record.passthrough():
                    try:
                        return fn(*args, **kwargs)
                    except SystemExit as exc:
                        return exc.code in (0, None)
            finally:
                ask.set_backend(None)
                if self.backend.cancelled:
                    self.backend.cancelled = False
                    raise Cancelled

        return self.run_task(
            kwargs.pop("_task_title", fn.__name__),
            lambda task: self._run_in_task(task, fn, *args, **kwargs),
        )

    def _run_in_task(self, task: TaskScreen, fn: Callable, *args, **kwargs):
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

    def outcome(self, ok) -> None:
        good = is_ok(ok)
        text = msg("tui_done") if good else msg("tui_failed")
        kind = "ok" if good else "fail"
        if self.backend.active_task is not None:
            self.backend.active_task.post_result(kind, text)
        elif self.app is None:
            self.record.result(kind, text)

    def report(self, steps) -> None:
        for kind, line in describe_steps(steps):
            if self.backend.active_task is not None:
                self.backend.active_task.post_result(kind, line)
            else:
                self.record.result(kind, line)


class _DummyTask:
    def __init__(self, record: Record):
        self.record = record
        self.hold_open = False
        self.has_output = False
        self.has_summary = False

    def post_line(self, line: str) -> None:
        self.has_output = True
        self.record.line(line)

    def post_result(self, kind: Optional[str], text: str) -> None:
        self.has_output = True
        self.record.result(kind, text)

    def post_phase(self, title: str, meta: str = "") -> None:
        self.has_output = True
        self.record.step(title)

    def post_step_start(self, key: str, title: str, tag: str = "") -> None:
        self.has_output = True

    def post_step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        self.has_output = True
        self.record.line(f"  {text}")

    def post_step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        self.has_output = True
        self.record.line(f"  {k}: {v}")

    def post_step_finish(self, key: str, status: str, summary: str = "", *, tag: Optional[str] = None) -> None:
        self.has_output = True
        if summary:
            self.record.result(status, summary)

    def post_summary(self, ok: bool, headline: str, rows=(), sections=()) -> None:
        self.has_summary = True
        self.record.result("ok" if ok else "fail", headline)


class _TaskReporter:
    """Adapter passed to pure-stdlib workflows for structured TaskScreen output."""

    def __init__(self, task: TaskScreen):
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

    def summary(self, ok: bool, headline: str, rows=(), sections=()) -> None:
        self.task.post_summary(ok, headline, rows, sections)


def _needs_root(uids: List[str]) -> bool:
    from nyxuri.deploy import catalog

    for uid in uids:
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            continue
        if m.requires_root or m.system_paths:
            return True
    return False


def _unit_meta(uid: str) -> tuple:
    """Return (manifest_or_None, type_label, target_disp, short_tag)."""
    from nyxuri.deploy import catalog
    from nyxuri.system.env import get_env

    try:
        m = catalog.load_plugin(uid)
    except Exception:
        return None, msg("tui_type_config"), f"~/.config/{uid}", ""
    if m.is_runtime:
        return m, msg("tui_type_runtime"), "", "runtime"
    if m.is_hook_only:
        return m, msg("tui_type_hook_only"), "", "hook-only"
    env = get_env()
    dest = str(env.config_dir / (m.target or uid))
    home = str(env.home)
    where = "~" + dest[len(home):] if dest.startswith(home) else dest
    if m.merge:
        return m, msg("tui_type_merge"), where, "merge"
    return m, msg("tui_type_config"), where, ""


def _call_with_hold(s: Session, task: TaskScreen, fn: Callable, *args, **kwargs):
    res = s._run_in_task(task, fn, *args, **kwargs)
    task.hold_open = True
    return res


def _run_outcome_task(s: Session, title: str, fn: Callable, *args, **kwargs):
    s.backend.dismissed = False

    def _work(task: TaskScreen):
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


def _submenu(s: Session, title_key: str, items_spec: Sequence[tuple], *, body_key: str = "") -> None:
    labels = [msg(k) for k, _ in items_spec]
    body = [msg(body_key)] if body_key else ()
    focus = 0
    while True:
        index = s.choose(msg(title_key), labels, focus=focus, body=body)
        if index is None:
            return
        focus = index
        items_spec[index][1](s)

