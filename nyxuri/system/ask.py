"""The asking seam: every engine-side question goes through here.

Engine modules never draw a prompt themselves. They ask — confirm, select,
checklist, text, pause, run a command with progress — and whichever surface
is active answers. The default backend is the line-mode terminal base
(`nyxuri.ui.tui`, loaded lazily); the Textual TUI installs its own with
`set_backend()`. Pure standard library.
"""

import contextlib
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
    """Line-mode answers: the original terminal components, unchanged."""

    def interactive(self) -> bool:
        from nyxuri.ui.tui import stdin_fd
        return stdin_fd() is not None

    def confirm(
        self,
        prompt_key: str,
        default: str,
        destructive: bool,
        *,
        args: tuple = (),
        context: Sequence[str] = (),
    ) -> bool:
        from nyxuri.ui.tui import prompt_confirm
        return prompt_confirm(prompt_key, default, destructive=destructive, args=args)

    def select(self, menu: "Menu", initial_focus: int) -> int:
        from nyxuri.ui import tui
        return tui.Menu(menu.title_key, menu.items, hint_key=menu.hint_key,
                        compact=menu.compact).run(initial_focus)

    def checklist(self, chk: "CheckboxList", accept_defaults: bool) -> Optional[List[str]]:
        from nyxuri.ui import tui
        return tui.CheckboxList(chk.title_key, chk.entries, hint_key=chk.hint_key,
                                compact=chk.compact).run(accept_defaults)

    def text(self, prompt_key: str) -> Optional[str]:
        from nyxuri.system.i18n import msg
        from nyxuri.ui.tui import drain_stdin
        sys.stdout.write(msg(prompt_key))
        sys.stdout.flush()
        drain_stdin()
        line = sys.stdin.readline()
        return line.strip() if line else None

    def pause(self, message: Optional[str]) -> None:
        if message is None:
            from nyxuri.ui.tui import press_any_key
            press_any_key()
            return
        if sys.stdin.isatty():
            try:
                input(message)
            except EOFError:
                pass

    def drain(self) -> None:
        from nyxuri.ui.tui import drain_stdin
        drain_stdin()

    def banner(self) -> None:
        from nyxuri.ui.tui import show_logo
        show_logo()

    def next_steps(self, render_body: Callable[[], None]) -> None:
        from nyxuri.ui.tui import next_steps_menu
        next_steps_menu(render_body)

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
