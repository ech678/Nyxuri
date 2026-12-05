"""The Textual answer to nyxuri.system.ask: centered modals & in-TUI task output.

Engine code runs inside a TaskScreen worker thread while NyxuriApp remains active
on the main thread. Questions raised on the ask seam push centered ModalScreens
on top of the active screen; external interactive programs ($EDITOR, sudo -v,
pagers) briefly suspend the app cleanly and resume right back into the TUI.
"""

import contextlib
import re
import subprocess
import time
from typing import List, Optional, Sequence

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE
from nyxuri.tui.app import (
    CANCEL,
    ChecklistScreen,
    ChooseScreen,
    ConfirmScreen,
    PasswordPromptScreen,
    TAIL_LINES,
    TextPromptScreen,
    plain,
)
from nyxuri.tui.record import Record

UNATTENDED = ("--noconfirm", "--no-confirm", "--noninteractive")
NEEDS_SUDO = ("sudo", "paru", "yay", "shelly")
_NOISY_PROGRESS_RE = re.compile(r"(?:\[[#\- ]{4,}\]|\b\d{1,3}%\s*$)")
_FLAG_TOKENS = frozenset({
    "--noconfirm", "--no-confirm", "--noninteractive", "--needed",
    "--system", "--if-not-exists", "--",
})


def _format_cmd_title(shown: Sequence[str]) -> str:
    """Turn raw package-manager argv into a clean human-readable step title."""
    if not shown:
        return ""
    tool = shown[0]
    rest = [tok for tok in shown[1:] if tok not in _FLAG_TOKENS]
    if tool in ("pacman", "paru", "yay"):
        op = ""
        pkgs = []
        for tok in rest:
            if tok.startswith("-"):
                if "Syu" in tok or "u" in tok:
                    op = "upgrade"
                elif "R" in tok:
                    op = "remove"
                elif "S" in tok and not op:
                    op = "install"
            else:
                pkgs.append(tok)
        label = ", ".join(pkgs[:5]) + ("…" if len(pkgs) > 5 else "")
        if op and label:
            return f"{tool} · {op} {label}"
        return f"{tool} · {op or label}".strip(" ·")
    if tool == "shelly":
        args = [t for t in rest if t not in ("standard", "aur", "all")]
        return f"{tool} · {' '.join(args[:5])}".strip(" ·")
    if tool == "flatpak":
        args = [t for t in rest if not t.startswith("http")]
        return f"{tool} · {' '.join(args[:4])}".strip(" ·")
    return " ".join(shown)


def _is_noisy_progress(line: str) -> bool:
    stripped = line.strip()
    if not stripped:
        return True
    return bool(_NOISY_PROGRESS_RE.search(stripped)) and (
        "[" in stripped or "MiB/s" in stripped or "KiB/s" in stripped or "B/s" in stripped
    )


def _label(text: str) -> str:
    return ANSI_ESCAPE_RE.sub("", text).strip()


class TuiBackend:
    def __init__(self, record: Optional[Record] = None, app=None):
        self.app = app
        self.record = record or Record()
        self.active_task = None
        self.cancelled = False
        self.dismissed = False
        self.sudo_ready = False
        self._sudo_at = 0.0
        self._cmd_seq = 0
        self._last_output: List[str] = []

    def _answer(self, screen_factory):
        self.dismissed = False
        if self.app is None:
            return None
        answer = self.app.push_and_wait(screen_factory)
        if answer == CANCEL:
            self.cancelled = True
        elif answer is None:
            self.dismissed = True
        return answer

    def interactive(self) -> bool:
        return True

    def owns_tty(self) -> bool:
        return False

    def suspend(self):
        if self.app is None:
            return contextlib.nullcontext()
        return self.app.suspend_from_worker()

    def _log_line(self, line: str) -> None:
        if self.active_task is not None:
            self.active_task.post_line(line)
        else:
            self.record.line(line)

    def _log_result(self, kind: Optional[str], text: str) -> None:
        if self.active_task is not None:
            self.active_task.post_result(kind, text)
        else:
            self.record.result(kind, text)

    def confirm(
        self,
        prompt_key: str,
        default: str,
        destructive: bool,
        *,
        args: tuple = (),
        context: Sequence[str] = (),
    ) -> bool:
        question = plain(msg(prompt_key, *args))
        ctx = [line.rstrip() for line in context if line is not None and line.strip()]
        if destructive:
            choices, yes, focus = [msg("tui_choice_cancel"), msg("tui_choice_confirm")], 1, 0
        else:
            choices, yes = [msg("tui_choice_yes"), msg("tui_choice_no")], 0
            focus = 0 if default.lower().startswith("y") else 1
        answer = self._answer(
            lambda: ConfirmScreen([question], choices, focus, context=ctx)
            if ctx
            else ConfirmScreen([question], choices, focus)
        )
        agreed = answer == yes
        self._log_line(f"? {question}")
        self._log_result(None, choices[answer] if isinstance(answer, int) else msg("tui_cancelled"))
        return agreed

    def select(self, menu, initial_focus: int) -> int:
        items = [(_label(i.label), plain(i.group_header) if i.group_header else None) for i in menu.items]
        answer = self._answer(lambda: ChooseScreen(plain(msg(menu.title_key)), items, initial_focus))
        last = len(menu.items) - 1
        return answer if isinstance(answer, int) else last

    def checklist(self, chk, accept_defaults: bool) -> Optional[List[str]]:
        if not any(not e.is_separator for e in chk.entries):
            return []
        answer = self._answer(lambda: ChecklistScreen(plain(msg(chk.title_key)), chk.entries))
        return answer if isinstance(answer, list) else None

    def text(self, prompt_key: str, *, allow_empty: bool = True) -> Optional[str]:
        answer = self._answer(lambda: TextPromptScreen(plain(msg(prompt_key)), allow_empty=allow_empty))
        return answer.strip() if isinstance(answer, str) and answer != CANCEL else None

    def pause(self, message: Optional[str]) -> None:
        """Keep the TaskScreen open so the user can read the output inside the TUI."""
        if self.active_task is not None:
            self.active_task.hold_open = True

    def drain(self) -> None:
        """Textual reads its own keys; nothing stale is left behind."""

    def banner(self) -> None:
        """The wordmark belongs to the main menu only."""

    def next_steps(self, render_body) -> None:
        if self.active_task is not None:
            self.active_task.hold_open = True
        render_body()

    def _probe_sudo(self) -> bool:
        try:
            return (
                subprocess.run(
                    ["sudo", "-n", "/bin/sh", "-c", ":"],
                    check=False,
                    capture_output=True,
                ).returncode
                == 0
            )
        except OSError:
            return False

    def _verify_sudo_password(self, password: str) -> bool:
        try:
            res = subprocess.run(
                ["sudo", "-S", "-p", "", "-v"],
                input=password + "\n",
                text=True,
                capture_output=True,
                check=False,
                timeout=15,
            )
            return res.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            return False

    def ensure_sudo(self) -> bool:
        """Verify sudo inside the TUI using a centered password modal when needed."""
        if self.sudo_ready and (self._sudo_at == 0.0 or (time.monotonic() - self._sudo_at) < 240.0):
            return True
        if self._probe_sudo():
            self.sudo_ready = True
            self._sudo_at = time.monotonic()
            return True
        self.sudo_ready = False
        self._sudo_at = 0.0
        if self.app is None:
            return False
        ok = self._answer(lambda: PasswordPromptScreen(self._verify_sudo_password))
        self.sudo_ready = bool(ok is True)
        if self.sudo_ready:
            self._sudo_at = time.monotonic()
        return self.sudo_ready

    def run(self, argv: List[str], timeout: int) -> subprocess.CompletedProcess:
        """Stream unattended package installs in the task box; suspend for interactive tools."""
        if not any(flag in argv for flag in UNATTENDED) or argv[0] not in (*NEEDS_SUDO, "flatpak"):
            with self.suspend():
                return subprocess.run(argv, check=False, text=True, timeout=timeout)
        if argv[0] in NEEDS_SUDO and not self.ensure_sudo():
            return subprocess.CompletedProcess(argv, 1)
        shown = argv[1:] if argv[0] == "sudo" else argv
        run_argv = ["sudo", "-n", *argv[1:]] if argv[0] == "sudo" else argv
        title = _format_cmd_title(shown)
        task = self.active_task
        own_step_key: Optional[str] = None
        if task is not None and hasattr(task, "post_step_start") and getattr(task, "_active_step_key", None) is None:
            self._cmd_seq += 1
            own_step_key = f"cmd-{self._cmd_seq}"
            task.post_step_start(own_step_key, title)

        self._last_output = []
        code, tail = self._stream_tail(title, run_argv, timeout)
        kept = [l for l in (self._last_output or tail) if not _is_noisy_progress(l)]

        if code == 130 and self.cancelled:
            if own_step_key and task is not None:
                task.post_step_finish(own_step_key, "fail", msg("tui_cancelled"))
            else:
                self._log_result("fail", msg("tui_cancelled"))
            return subprocess.CompletedProcess(argv, 130)
        if code:
            err_lines = kept[-TAIL_LINES:] or tail[-TAIL_LINES:]
            if own_step_key and task is not None:
                for line in err_lines:
                    task.post_step_line(own_step_key, line)
                task.post_step_finish(own_step_key, "fail", msg("tui_tail_failed", title, code))
            else:
                self._log_result("fail", msg("tui_tail_failed", title, code))
                for line in err_lines:
                    self._log_line(f"    {line}")
        else:
            if own_step_key and task is not None:
                for line in kept:
                    task.post_step_line(own_step_key, line)
                task.post_step_finish(own_step_key, "ok")
            elif task is not None and hasattr(task, "post_step_line") and getattr(task, "_active_step_key", None):
                active_key = task._active_step_key
                task.post_step_line(active_key, title, kind="ok", dim=False)
                for line in kept:
                    task.post_step_line(active_key, line)
            else:
                self._log_result("ok", title)
        return subprocess.CompletedProcess(argv, code)

    def _stream_tail(self, title: str, argv: List[str], timeout: int) -> tuple[int, List[str]]:
        import threading

        tail: List[str] = []
        collected: List[str] = []
        try:
            proc = subprocess.Popen(
                argv,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                errors="replace",
                bufsize=1,
            )
        except OSError as exc:
            return 127, [str(exc)]

        task = self.active_task
        if task is not None:
            task.active_proc = proc
            task.post_tail(title, tail)

        timed_out: List[bool] = []

        def expire() -> None:
            timed_out.append(True)
            proc.kill()

        timer = threading.Timer(timeout, expire)
        timer.start()
        try:
            if proc.stdout is not None:
                for raw in proc.stdout:
                    line = ANSI_ESCAPE_RE.sub("", raw.rstrip("\n").split("\r")[-1]).rstrip()
                    if line:
                        tail = (tail + [line])[-20:]
                        if not _is_noisy_progress(line):
                            if not collected or collected[-1] != line:
                                collected.append(line)
                        if task is not None:
                            task.post_tail(title, tail)
            code = proc.wait()
        finally:
            timer.cancel()
            if proc.stdout is not None:
                proc.stdout.close()
            if task is not None:
                task.active_proc = None
                task.post_clear_tail()

        self._last_output = collected
        if task is not None and task.cancelled:
            self.cancelled = True
            return 130, tail
        if timed_out:
            code = 124
        return (128 - code if code < 0 else code), tail
