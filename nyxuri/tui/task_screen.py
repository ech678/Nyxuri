"""Streaming task/step execution screen."""

import subprocess
import threading
import time
from typing import Any, Callable, List, Optional, Sequence

from rich.text import Text
from textual import events
from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.content import Content
from textual.screen import Screen
from textual.widgets import RichLog, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE, truncate_display
from nyxuri.tui.record import is_ok
from nyxuri.tui.theme import CANCEL, TAIL_LINES, hint_line, make_hint
from nyxuri.tui.widgets import (
    SPINNER,
    PhaseBlock,
    StepBlock,
    SummaryBlock,
    format_log_text,
    mark_text,
)

class TaskScreen(Screen):
    """Borderless vertical-spine execution screen: live phase/step tree without box chrome."""

    def __init__(self, title: str, runner_fn: Callable[["TaskScreen"], object], hold_on_output: bool = True) -> None:
        super().__init__()
        self.title_text = title
        self.runner_fn = runner_fn
        self.hold_on_output = hold_on_output
        self.hold_open = False
        self.has_output = False
        self.has_summary = False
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
        self._phases: List[PhaseBlock] = []
        self._steps: dict[str, StepBlock] = {}
        self._active_step_key: Optional[str] = None
        self._flow_log: Optional[RichLog] = None
        self._auto_scroll = True
        self._pending_lines: List[str] = []
        self._pending_lines_lock = threading.Lock()
        self._draining_lines = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="task-stage"):
            with Horizontal(id="task-head"):
                yield Static(f"{SPINNER[0]} ", id="task-spin", markup=False)
                yield Static(self.title_text, id="task-lead", markup=False)
                yield Static("0.0s", id="task-elapsed", markup=False)
            yield VerticalScroll(id="task-log", can_focus=False)
            yield Static("", id="task-tail-title", markup=False)
            yield Static("", id="task-tail-log", markup=False)
            yield make_hint(msg("tui_task_running_hint"), id="task-hint")

    def on_mount(self) -> None:
        self._started_at = time.monotonic()
        self._spin_timer = self.set_interval(0.1, self._spin)
        self.run_worker(self._run_worker, thread=True, exit_on_error=False)

    def _spin(self) -> None:
        self._drain_pending_lines()
        if self.finished:
            return
        self._frame = (self._frame + 1) % len(SPINNER)
        self.query_one("#task-spin", Static).update(f"{SPINNER[self._frame]} ")
        elapsed = max(0.0, time.monotonic() - self._started_at)
        self.query_one("#task-elapsed", Static).update(f"{elapsed:.1f}s")
        for phase in self._phases:
            if not phase.finished:
                phase.tick(self._frame)
        for step in self._steps.values():
            if step.status == "running":
                step.tick(self._frame)
        if self._tail_title:
            self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {self._tail_title}")

    def _run_worker(self) -> None:
        try:
            self.result_value = self.runner_fn(self)
        except Exception as exc:  # boundary: isolate task runner callback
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

    def _sync_done_hint(self) -> None:
        if not self.is_attached:
            return
        log = self.query_one("#task-log", VerticalScroll)
        hint_key = "tui_task_done_hint" if log.max_scroll_y > 0 else "tui_task_done_short_hint"
        self.query_one("#task-hint", Static).update(hint_line(msg(hint_key)))
        if self._auto_scroll:
            log.scroll_end(animate=False)

    def _on_finished(self, ok: bool) -> None:
        self._drain_pending_lines()
        self.finished = True
        if self._spin_timer is not None:
            self._spin_timer.stop()
        self.clear_tail()
        for phase in self._phases:
            if not phase.finished:
                phase.finish()
        for step in self._steps.values():
            if step.status == "running":
                step.finish("ok" if ok else "fail")
        elapsed = max(0.0, time.monotonic() - self._started_at)
        self.query_one("#task-head").add_class("is-done")
        mark = Text("✓ ", style="green") if ok else Text("✗ ", style="red")
        self.query_one("#task-lead", Static).update(Text.assemble(mark, self.title_text))
        self.query_one("#task-elapsed", Static).update(f"{elapsed:.1f}s")

        self.call_after_refresh(self._sync_done_hint)

        done_bindings = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q,enter,space", "close_if_done", show=False),
            Binding("up,k", "scroll_log(-1)", show=False),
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

    def _scroll_if_following(self) -> None:
        log = self.query_one("#task-log", VerticalScroll)
        if self._auto_scroll or log.scroll_y >= max(0, log.max_scroll_y - 2):
            self.call_after_refresh(log.scroll_end, animate=False)

    def _flow_log_write(self, renderable: Any) -> None:
        if self._flow_log is None:
            self._flow_log = RichLog(
                classes="flow-log", wrap=True, markup=False, highlight=False, min_width=1
            )
            self.query_one("#task-log", VerticalScroll).mount(self._flow_log)
        self._flow_log.write(renderable)

    def _drain_pending_lines(self) -> None:
        with self._pending_lines_lock:
            if not self._pending_lines:
                return
            lines = self._pending_lines
            self._pending_lines = []
        self._draining_lines = True
        try:
            for line in lines:
                self.append_line(line)
        finally:
            self._draining_lines = False
        self._scroll_if_following()

    def start_phase(self, title: str, meta: str = "") -> PhaseBlock:
        self._drain_pending_lines()
        self.finish_phase()
        self._active_step_key = None
        self.has_output = True
        self._flow_log = None
        phase = PhaseBlock(title, meta, first=not self._phases)
        self._phases.append(phase)
        self.query_one("#task-log", VerticalScroll).mount(phase)
        self._scroll_if_following()
        return phase

    def finish_phase(self, meta: Optional[str] = None) -> None:
        if self._phases and not self._phases[-1].finished:
            self._phases[-1].finish(meta)

    def start_step(self, key: str, title: str, tag: str = "") -> StepBlock:
        self._drain_pending_lines()
        self.has_output = True
        self._flow_log = None
        step = StepBlock(title, tag, status="running")
        self._steps[key] = step
        self._active_step_key = key
        if self._phases and not self._phases[-1].finished:
            self._phases[-1].add_step(step)
        else:
            self.query_one("#task-log", VerticalScroll).mount(step)
        self._scroll_if_following()
        return step

    def step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        self._drain_pending_lines()
        step = self._steps.get(key)
        if step is None:
            self.append_line(text)
            return
        self.has_output = True
        step.add_line(text, kind=kind, dim=dim)
        self._scroll_if_following()

    def step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        self._drain_pending_lines()
        step = self._steps.get(key)
        if step is None:
            return
        self.has_output = True
        step.add_kv(k, v, kind=kind)
        self._scroll_if_following()

    def finish_step(
        self,
        key: str,
        status: str,
        summary: str = "",
        *,
        tag: Optional[str] = None,
        summary_kind: Optional[str] = None,
    ) -> None:
        self._drain_pending_lines()
        step = self._steps.get(key)
        if step is None:
            if summary:
                self.append_result(status, summary)
            return
        self.has_output = True
        step.finish(status, summary, tag=tag, summary_kind=summary_kind)
        if self._active_step_key == key:
            self._active_step_key = None
        self._scroll_if_following()

    def add_summary(
        self,
        ok: bool,
        headline: str,
        rows: Sequence[tuple] = (),
        sections: Sequence[tuple] = (),
    ) -> None:
        self._drain_pending_lines()
        self.finish_phase()
        self._active_step_key = None
        self.has_output = True
        self.has_summary = True
        self._flow_log = None
        self.query_one("#task-log", VerticalScroll).mount(SummaryBlock(ok, headline, rows, sections))
        self._scroll_if_following()

    def append_line(self, line: str) -> None:
        from nyxuri.tui.record import sanitize_line

        cleaned = sanitize_line(line)
        if self._active_step_key and self._active_step_key in self._steps:
            if cleaned:
                self.has_output = True
                self._steps[self._active_step_key].add_line(cleaned, dim=True)
                if not self._draining_lines:
                    self._scroll_if_following()
            return
        if not cleaned:
            if self.has_output and not self._last_blank:
                self._flow_log_write(Text("", overflow="fold"))
                self._last_blank = True
            return
        self._last_blank = False
        self.has_output = True
        self._flow_log_write(format_log_text(cleaned, dim=False))
        if not self._draining_lines:
            self._scroll_if_following()

    def append_result(self, kind: Optional[str], text: str) -> None:
        self._drain_pending_lines()
        self._last_blank = False
        self.has_output = True
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].add_line(text, kind=kind, dim=False)
            self._scroll_if_following()
            return
        rendered = Text.assemble(
            mark_text(kind),
            "  ",
            Text(text, style="bright_black" if kind == "skip" else "", overflow="fold"),
        )
        self._flow_log_write(rendered)
        self._scroll_if_following()

    def post_phase(self, title: str, meta: str = "") -> None:
        try:
            self.app.call_from_thread(self.start_phase, title, meta)
        except RuntimeError:
            pass

    def post_step_start(self, key: str, title: str, tag: str = "") -> None:
        try:
            self.app.call_from_thread(self.start_step, key, title, tag)
        except RuntimeError:
            pass

    def post_step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        try:
            self.app.call_from_thread(self.step_line, key, text, kind=kind, dim=dim)
        except RuntimeError:
            pass

    def post_step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        try:
            self.app.call_from_thread(self.step_kv, key, k, v, kind=kind)
        except RuntimeError:
            pass

    def post_step_finish(
        self,
        key: str,
        status: str,
        summary: str = "",
        *,
        tag: Optional[str] = None,
        summary_kind: Optional[str] = None,
    ) -> None:
        try:
            self.app.call_from_thread(
                self.finish_step, key, status, summary, tag=tag, summary_kind=summary_kind
            )
        except RuntimeError:
            pass

    def post_summary(
        self,
        ok: bool,
        headline: str,
        rows: Sequence[tuple] = (),
        sections: Sequence[tuple] = (),
    ) -> None:
        try:
            self.app.call_from_thread(self.add_summary, ok, headline, list(rows), list(sections))
        except RuntimeError:
            pass

    def post_line(self, line: str) -> None:
        with self._pending_lines_lock:
            self._pending_lines.append(line)

    def post_result(self, kind: Optional[str], text: str) -> None:
        try:
            self.app.call_from_thread(self.append_result, kind, text)
        except RuntimeError:
            pass

    def set_tail(self, title: str, lines: List[str]) -> None:
        self._drain_pending_lines()
        width = min(74, max(20, (self.size.width if self.size and self.size.width else 80) - 10))
        self._tail_title = truncate_display(title, width)
        self._tail_lines = [truncate_display(item, width) for item in lines[-TAIL_LINES:]]
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].set_tail(self._tail_lines)
            return
        stage = self.query_one("#task-stage")
        stage.add_class("has-tail")
        self.query_one("#task-tail-title", Static).update(f"{SPINNER[self._frame]} {self._tail_title}")
        self.query_one("#task-tail-log", Static).update(
            "\n".join(f"→ {item}" for item in self._tail_lines)
        )

    def clear_tail(self) -> None:
        self._drain_pending_lines()
        self._tail_title = ""
        self._tail_lines = []
        if self._active_step_key and self._active_step_key in self._steps:
            self._steps[self._active_step_key].clear_tail()
        self.query_one("#task-stage").remove_class("has-tail")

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
        self._auto_scroll = False
        log = self.query_one("#task-log", VerticalScroll)
        if delta < 0:
            log.scroll_up(animate=False)
        else:
            log.scroll_down(animate=False)

    def action_scroll_page(self, delta: int) -> None:
        self._auto_scroll = False
        log = self.query_one("#task-log", VerticalScroll)
        if delta < 0:
            log.scroll_page_up(animate=False)
        else:
            log.scroll_page_down(animate=False)

    def action_scroll_edge(self, direction: int) -> None:
        self._auto_scroll = direction > 0
        log = self.query_one("#task-log", VerticalScroll)
        if direction < 0:
            log.scroll_home(animate=False)
        else:
            log.scroll_end(animate=False)

    def action_cancel(self) -> None:
        self.cancelled = True
        proc = self.active_proc
        if proc is not None and proc.poll() is None:
            proc.terminate()
            def _reap() -> None:
                try:
                    proc.wait(timeout=0.15)
                except (OSError, subprocess.SubprocessError):
                    try:
                        proc.kill()
                    except OSError:
                        pass
            threading.Thread(target=_reap, daemon=True).start()
        self.dismiss(CANCEL)
