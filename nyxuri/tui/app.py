from contextlib import contextmanager
from pathlib import Path
import threading
from typing import Any, Callable, Optional

from textual.app import App
from textual.binding import Binding
from textual.screen import Screen

from nyxuri.system.i18n import msg
from nyxuri.tui.screens import (
    CANCEL,
    THEME,
    WORDMARK,
    ChooseScreen,
    ChecklistScreen,
    ConfirmScreen,
    LoadingScreen,
    PasswordPromptScreen,
    TaskScreen,
    TextPromptScreen,
    WelcomeScreen,
)

class NyxuriApp(App):
    """Single persistent Textual application for Nyxuri."""

    CSS_PATH = Path(__file__).with_name("nyxuri.tcss")
    ENABLE_COMMAND_PALETTE = False
    HORIZONTAL_BREAKPOINTS = [(0, "-narrow"), (60, "-compact"), (88, "-wide")]
    VERTICAL_BREAKPOINTS = [(0, "-short"), (26, "-medium"), (34, "-tall")]
    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
    ]

    def __init__(self, initial_screen_factory: Optional[Callable[[], Screen]] = None) -> None:
        super().__init__(ansi_color=True)
        self.register_theme(THEME)
        self.theme = THEME.name
        self._initial_factory = initial_screen_factory
        self._workspace_screen = None
        self._welcome_screen: Optional[WelcomeScreen] = None
        self.session = None
        self._pending_waits: set[threading.Event] = set()
        self._unmounting = False

    def on_mount(self) -> None:
        from nyxuri.state import store

        store.apply_saved_lang()
        if self._initial_factory is not None:
            self.test_result = None
            self.push_screen(
                self._initial_factory(),
                lambda val: (setattr(self, "test_result", val), self.exit(val)),
            )
            return
        from nyxuri.tui.flows.core import Session
        from nyxuri.tui.workspace import WorkspaceScreen

        self.session = Session(app=self)
        self._workspace_screen = WorkspaceScreen(self.session)
        self.push_screen(self._workspace_screen)
        if self.session.pending_upgrade_flag is not None:
            flag = self.session.pending_upgrade_flag
            self.session.pending_upgrade_flag = None
            self._workspace_screen.busy = True
            self.run_worker(lambda: self._run_pending_upgrade(flag), thread=True, exit_on_error=False)
        elif not store.is_onboarded():
            self._welcome_screen = WelcomeScreen(self._dispatch_welcome)
            self.push_screen(self._welcome_screen)

    def _dispatch_welcome(self, action: str) -> None:
        self.run_worker(lambda: self._run_welcome_action(action), thread=True, exit_on_error=False)

    def _run_welcome_action(self, action: str) -> None:
        from nyxuri.system.env import log_msg
        from nyxuri.tui.flows.core import Cancelled, LoadingAborted
        from nyxuri.tui.flows.install import welcome_action

        done = False
        should_exit = False
        try:
            outcome = welcome_action(self.session, action)
            done = bool(outcome)
            should_exit = outcome == "exit"
        except LoadingAborted:
            return
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        except Exception as exc:  # boundary: isolate welcome action callback
            log_msg("ERROR", f"TUI welcome action failed: {exc}")
            if not self._unmounting:
                try:
                    self.push_and_wait(
                        lambda: ConfirmScreen([str(exc)], [msg("tui_choice_confirm")], 0)
                    )
                except (RuntimeError, ValueError, LookupError):
                    pass
        finally:
            try:
                self.call_from_thread(self._finish_welcome, done, should_exit)
            except RuntimeError:
                pass

    def _finish_welcome(self, done: bool, should_exit: bool) -> None:
        if should_exit:
            self.exit(0)
            return
        if self._welcome_screen is not None:
            self._welcome_screen.busy = False
            if done and self._welcome_screen.is_attached:
                self._welcome_screen.dismiss(True)
                self._welcome_screen = None
            else:
                self._welcome_screen.refresh_labels()
        self._finish_dispatch()

    def _run_pending_upgrade(self, flag: str) -> None:
        from nyxuri.tui.flows.core import Cancelled
        from nyxuri.tui.flows.upgrade import pending_upgrade

        try:
            pending_upgrade(self.session, flag)
        except Cancelled:
            self.call_from_thread(self.exit, CANCEL)
            return
        finally:
            self.call_from_thread(self._finish_dispatch)

    def _finish_dispatch(self) -> None:
        if self._workspace_screen is not None:
            self._workspace_screen.busy = False
            self._workspace_screen.refresh_all()

    def push_and_wait(self, screen_factory: Callable[[], Screen]) -> Any:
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
    def suspend_from_worker(self) -> Any:
        """Suspend the TUI cleanly from a worker thread for interactive children."""
        if self._unmounting or self._driver is None or not getattr(self._driver, "can_suspend", False):
            yield
            return
        entered = threading.Event()
        done = threading.Event()
        resumed = threading.Event()
        self._pending_waits.add(entered)
        self._pending_waits.add(done)
        self._pending_waits.add(resumed)

        def _hold() -> None:
            try:
                if self._unmounting:
                    return
                with self.suspend():
                    entered.set()
                    done.wait()
            except (RuntimeError, OSError):
                pass
            finally:
                entered.set()
                resumed.set()

        try:
            self.call_from_thread(_hold)
        except RuntimeError:
            self._pending_waits.discard(entered)
            self._pending_waits.discard(done)
            self._pending_waits.discard(resumed)
            yield
            return
        entered.wait()
        try:
            yield
        finally:
            done.set()
            resumed.wait()
            self._pending_waits.discard(entered)
            self._pending_waits.discard(done)
            self._pending_waits.discard(resumed)

    def action_cancel(self) -> None:
        self.exit(CANCEL)

    def run_persistent(self) -> Any:
        return self.run(inline=False, mouse=True)
