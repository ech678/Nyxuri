"""The asking seam: every engine-side question goes through here.

Engine modules never draw a prompt themselves. They ask — confirm, select,
checklist, text, pause, run a command with progress — and whichever surface
is active answers. The default backend is the plain line-mode fallback in
this module; the Textual TUI installs its own with `set_backend()`. Pure
standard library.
"""

import contextlib
import os
import subprocess
import sys
from dataclasses import dataclass
from typing import Any, Callable, List, Optional, Sequence

from nyxuri.system.env import get_env_var


@dataclass
class MenuItem:
    label: str
    action: Any = None
    style: str = "normal"
    group_header: Optional[str] = None


@dataclass
class CheckboxEntry:
    key: str
    label: str
    checked: bool = False
    is_separator: bool = False
    radio_group: Optional[str] = None
    note: str = ""


def checked_keys(entries: Sequence[CheckboxEntry]) -> List[str]:
    """Keys of checked entries; a radio group contributes its first checked key."""
    seen = set()
    out: List[str] = []
    for e in entries:
        if e.is_separator or not e.checked:
            continue
        if e.radio_group:
            if e.radio_group in seen:
                continue
            seen.add(e.radio_group)
        out.append(e.key)
    return out


class LineBackend:
    """Line-mode answers — plain CLI semantics, no interactive screens.

    The full-screen surface is Textual (`nyxuri/tui/`). Without it, selection
    questions resolve non-interactively: menus take the cancel slot (the last
    item), checklists take their checked defaults — exactly what pipes get —
    and y/n questions are a plain readline confirm.
    """

    _hinted = False

    @classmethod
    def _absence_hint(cls) -> None:
        """Once per process on a tty: say why no picker appeared."""
        if cls._hinted or not sys.stdin.isatty():
            return
        cls._hinted = True
        from nyxuri.system.i18n import msg

        print(msg("tui_textual_fallback"))

    def interactive(self) -> bool:
        try:
            return bool(sys.stdin.isatty()) and sys.stdin.fileno() >= 0
        except (ValueError, OSError, AttributeError):
            return False

    def confirm(
        self,
        prompt_key: str,
        default: str,
        destructive: bool,
        *,
        args: tuple = (),
        context: Sequence[str] = (),
    ) -> bool:
        from nyxuri.system.i18n import msg

        sys.stdout.write(msg(prompt_key, *args))
        sys.stdout.flush()
        try:
            if not sys.stdin.isatty():
                return default.lower().startswith("y")
            line = input().strip().lower()
        except (EOFError, OSError):
            line = ""
        if not line:
            return default.lower().startswith("y")
        return line in ("y", "yes")

    def select(self, menu: "Menu", initial_focus: int) -> int:
        self._absence_hint()
        return len(menu.items) - 1

    def checklist(self, chk: "CheckboxList", accept_defaults: bool) -> Optional[List[str]]:
        self._absence_hint()
        return checked_keys(chk.entries)

    def text(self, prompt_key: str) -> Optional[str]:
        from nyxuri.system.i18n import msg

        sys.stdout.write(msg(prompt_key))
        sys.stdout.flush()
        try:
            line = sys.stdin.readline()
        except OSError:
            return None
        return line.strip() if line else None

    def pause(self, message: Optional[str]) -> None:
        if not sys.stdin.isatty():
            return
        try:
            input(message if message is not None else msg("press_any_key"))
        except EOFError:
            pass

    def drain(self) -> None:
        """Discard typeahead bytes before handing the terminal to sudo and friends."""
        import select

        try:
            fd = sys.stdin.fileno()
        except (ValueError, OSError, AttributeError):
            return
        try:
            while select.select([fd], [], [], 0)[0]:
                if not os.read(fd, 4096):
                    break
        except OSError:
            return

    def banner(self) -> None:
        """The wordmark belongs to the Textual panel; line mode prints nothing."""

    def next_steps(self, render_body: Callable[[], None]) -> None:
        render_body()

    def run(self, argv: List[str], timeout: int) -> subprocess.CompletedProcess:
        return subprocess.run(argv, check=False, capture_output=False, text=True, timeout=timeout)

    def owns_tty(self) -> bool:
        return True

    def suspend(self):
        return contextlib.nullcontext()

    def ensure_sudo(self) -> bool:
        return True


_BACKEND: Any = None


def get_backend():
    global _BACKEND
    if _BACKEND is None:
        _BACKEND = LineBackend()
    return _BACKEND


def set_backend(backend) -> None:
    """Install a surface's backend; None restores the line-mode default."""
    global _BACKEND
    _BACKEND = backend


def interactive() -> bool:
    """Whether someone can answer a question right now."""
    return get_backend().interactive()


def prompt_confirm(
    prompt_key: str,
    default: str = "y",
    destructive: bool = False,
    *,
    args: tuple = (),
    context: Sequence[str] = (),
) -> bool:
    """Yes / no. Destructive questions are asked even under NYXURI_AUTO_YES."""
    if get_env_var("AUTO_YES", "0") == "1" and not destructive:
        return True
    kwargs = {}
    if args:
        kwargs["args"] = args
    if context:
        kwargs["context"] = context
    return get_backend().confirm(prompt_key, default, destructive, **kwargs)


class Menu:
    """Single choice. run() returns the chosen index; cancel = the last item."""

    def __init__(self, title_key: str, items: List[MenuItem], hint_key: str = "menu_hint", compact: bool = False):
        self.title_key = title_key
        self.items = items
        self.hint_key = hint_key
        self.compact = compact

    def run(self, initial_focus: int = 0) -> int:
        return get_backend().select(self, initial_focus)


class CheckboxList:
    """Multiple choice. run() returns the checked keys, or None on cancel."""

    def __init__(self, title_key: str, entries: List[CheckboxEntry], hint_key: str = "selective_hint", compact: bool = False):
        self.title_key = title_key
        self.entries = entries
        self.hint_key = hint_key
        self.compact = compact

    def run(self, accept_defaults: bool = False) -> Optional[List[str]]:
        return get_backend().checklist(self, accept_defaults)


def text_input(prompt_key: str) -> Optional[str]:
    """One line of text; None on cancel or end of input."""
    return get_backend().text(prompt_key)


def pause(message: Optional[str] = None) -> None:
    """Hold the screen until the user is done reading (no-op where history stays)."""
    get_backend().pause(message)


def drain() -> None:
    """Discard stale keystrokes before handing the terminal to sudo and friends."""
    get_backend().drain()


def banner() -> None:
    get_backend().banner()


def next_steps(render_body: Callable[[], None]) -> None:
    """Show a finished run's summary and the closing choices."""
    get_backend().next_steps(render_body)


def run_command(argv: List[str], timeout: int) -> subprocess.CompletedProcess:
    """Run an external program in front of the user (pacman, AUR helpers, flatpak)."""
    return get_backend().run(argv, timeout)


def owns_tty() -> bool:
    """Whether engine code directly owns stdin/termios (False when a TUI manages it)."""
    return get_backend().owns_tty()


def suspend():
    """Temporarily yield terminal control to an interactive child ($EDITOR, sudo -v, pager)."""
    return get_backend().suspend()


def ensure_sudo() -> bool:
    """Verify sudo credentials on the active backend (TUI password modal or CLI)."""
    return get_backend().ensure_sudo()
