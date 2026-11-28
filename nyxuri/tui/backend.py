"""The Textual answer to nyxuri.system.ask: one inline run per engine question.

Engine code always runs between two inline runs, so the terminal is free
when a question arrives; each answer is its own short run, and the decision
is written into the record afterwards. Ctrl+C answers the safe way (no /
cancel) and marks the session so the flow exits 130 once the engine returns.
"""

import subprocess
from typing import List, Optional

from nyxuri.system.i18n import msg
from nyxuri.system.width import ANSI_ESCAPE_RE
from nyxuri.tui.app import CANCEL, Checklist, Choose, Confirm, Tail, TextPrompt, plain
from nyxuri.tui.record import Record

UNATTENDED = ("--noconfirm", "--no-confirm", "--noninteractive")
NEEDS_SUDO = ("sudo", "paru", "yay")


def _label(text: str) -> str:
    return ANSI_ESCAPE_RE.sub("", text).strip()


class TuiBackend:
    def __init__(self, record: Record):
        self.record = record
        self.cancelled = False
        self.sudo_ready = False

    def _answer(self, app):
        answer = app.run_inline()
        if answer == CANCEL:
            self.cancelled = True
        return answer

    def interactive(self) -> bool:
        return True

    def confirm(self, prompt_key: str, default: str, destructive: bool) -> bool:
        question = plain(msg(prompt_key))
        if destructive:
            choices, yes, focus = [msg("tui_choice_cancel"), msg("tui_choice_confirm")], 1, 0
        else:
            choices, yes = [msg("tui_choice_yes"), msg("tui_choice_no")], 0
            focus = 0 if default.lower().startswith("y") else 1
        answer = self._answer(Confirm([question], choices, focus))
        agreed = answer == yes
        self.record.line(f"? {question}")
        self.record.result(None, choices[answer] if isinstance(answer, int) else msg("tui_cancelled"))
        return agreed

    def select(self, menu, initial_focus: int) -> int:
        items = [(_label(i.label), plain(i.group_header) if i.group_header else None) for i in menu.items]
        answer = self._answer(Choose(plain(msg(menu.title_key)), items, initial_focus))
        last = len(menu.items) - 1
        return answer if isinstance(answer, int) else last

    def checklist(self, chk, accept_defaults: bool) -> Optional[List[str]]:
        if not any(not e.is_separator for e in chk.entries):
            return []
        answer = self._answer(Checklist(plain(msg(chk.title_key)), chk.entries))
        return answer if isinstance(answer, list) else None

    def text(self, prompt_key: str) -> Optional[str]:
        answer = self._answer(TextPrompt(plain(msg(prompt_key))))
        return answer.strip() if isinstance(answer, str) and answer != CANCEL else None

    def pause(self, message: Optional[str]) -> None:
        """The record stays in history; there is nothing to hold."""

    def drain(self) -> None:
        """Textual reads its own keys; nothing stale is left behind."""

    def banner(self) -> None:
        """The wordmark belongs to the main menu's activity area only."""

    def next_steps(self, render_body) -> None:
        render_body()

    def _sudo(self) -> bool:
        if self.sudo_ready:
            return True
        self.record.line(msg("tui_sudo_once"))
        ok = subprocess.run(["sudo", "-v"], check=False).returncode == 0
        self.sudo_ready = ok
        return ok

    def run(self, argv: List[str], timeout: int) -> subprocess.CompletedProcess:
        """Unattended package commands get a log tail; anything else owns the terminal."""
        if not any(flag in argv for flag in UNATTENDED) or argv[0] not in (*NEEDS_SUDO, "flatpak"):
            return subprocess.run(argv, check=False, text=True, timeout=timeout)
        if argv[0] in NEEDS_SUDO and not self._sudo():
            return subprocess.CompletedProcess(argv, 1)
        shown = argv[1:] if argv[0] == "sudo" else argv
        run_argv = ["sudo", "-n", *argv[1:]] if argv[0] == "sudo" else argv
        answer = self._answer(Tail(" ".join(shown), run_argv, timeout))
        if answer == CANCEL:
            self.record.result("fail", msg("tui_cancelled"))
            return subprocess.CompletedProcess(argv, 130)
        code, tail = answer
        if code:
            self.record.result("fail", msg("tui_tail_failed", " ".join(shown), code))
            for line in tail[-8:]:
                self.record.line(f"    {line}")
        else:
            self.record.result("ok", " ".join(shown))
        return subprocess.CompletedProcess(argv, code)
