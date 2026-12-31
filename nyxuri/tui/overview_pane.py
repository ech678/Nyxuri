"""Overview workspace pane for Nyxuri TUI."""

from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import pad_display, truncate_display
from nyxuri.tui.screens import CANCEL, Wordmark
from nyxuri.tui.widgets import SpineList

class OverviewPane(Vertical):
    """Centered plush wordmark + quiet 3-group vertical-spine overview."""

    def __init__(
        self,
        session: Any,
        *,
        on_navigate: Callable[..., None],
        on_status: Callable[[str, str], None],
        on_busy: Callable[[str], None],
        on_lang: Callable[[], None],
        **kwargs: Any,
    ) -> None:
        super().__init__(**kwargs)
        self.session = session
        self.on_navigate = on_navigate
        self.on_status = on_status
        self.on_busy = on_busy
        self.on_lang = on_lang
        self._theme_mode = ""
        self._shell_name = "noctalia"
        self._shell_running = False
        self._issues: List[Tuple[str, str]] = []  # (uid, "Drifted" | "Ghost")
        self._actions: List[Optional[Tuple[str, str]]] = []
        self._spacers: List[int] = []
        self._busy = False

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            avail = self.app.size.width - (4 if self.app.size.width < 60 else 6) - 2
            return max(26, min(42, avail))
        return 42

    def _build_rows(self) -> Tuple[List[Content], List[int]]:
        from nyxuri.system.i18n import get_lang
        from nyxuri.system.width import display_width

        rows: List[Content] = []
        self._actions = []
        self._spacers = []
        total_w = self._content_width()

        def _kv(label: str, right_parts: List[Any], right_w: int) -> Content:
            lw = min(18, max(8, total_w - right_w - 2))
            left = pad_display(truncate_display(label, lw), lw)
            gap = max(2, total_w - lw - right_w)
            return Content.assemble(left, " " * gap, *right_parts)

        def _spacer() -> None:
            self._spacers.append(len(rows))
            rows.append(Content(""))
            self._actions.append(None)

        # Group 1: quick live controls
        theme_disp = (
            msg("tui_theme_val_dark")
            if self._theme_mode == "dark"
            else (msg("tui_theme_val_light") if self._theme_mode == "light" else "—")
        )
        rows.append(_kv(msg("tui_ov_theme"), [(theme_disp, "$nyx-dim")], display_width(theme_disp)))
        self._actions.append(("theme", ""))

        shell_label = truncate_display(self._shell_name, max(8, total_w - 14))
        if self._shell_running:
            shell_parts: List[Any] = [("• ", "$success"), (shell_label, "$nyx-dim")]
            shell_w = 2 + display_width(shell_label)
        else:
            shell_parts = [(shell_label, "$nyx-dim")]
            shell_w = display_width(shell_label)
        rows.append(_kv(msg("tui_ov_shell"), shell_parts, shell_w))
        self._actions.append(("shell", ""))

        lang_disp = "中文" if get_lang() == "zh" else "EN"
        rows.append(_kv(msg("tui_ov_lang"), [(lang_disp, "$nyx-dim")], display_width(lang_disp)))
        self._actions.append(("lang", ""))

        _spacer()

        # Group 2: core actions
        for action_id, label_key in (
            ("update", "tui_ov_update"),
            ("install", "tui_ov_install"),
            ("doctor", "tui_ov_doctor"),
        ):
            rows.append(Content(msg(label_key)))
            self._actions.append((action_id, ""))

        # Group 3: attention items (only ! and status tag carry warning color)
        if self._issues:
            _spacer()
            for uid, status in self._issues[:6]:
                tag = msg("tui_ws_audit_drifted") if status == "Drifted" else msg("tui_ws_audit_ghost")
                tag_w = display_width(tag)
                max_uid_w = max(8, total_w - tag_w - 4)
                uid_disp = truncate_display(uid, max_uid_w)
                used = 2 + display_width(uid_disp)
                gap = max(2, total_w - used - tag_w)
                rows.append(Content.assemble(("! ", "$warning"), uid_disp, " " * gap, (tag, "$warning")))
                self._actions.append(("issue", uid))

        return rows, self._spacers

    def compose(self) -> ComposeResult:
        rows, spacers = self._build_rows()
        yield Static("", classes="optical-top")
        yield Wordmark()
        with Horizontal(id="overview-list-center"):
            with Vertical(id="overview-list-wrap"):
                yield SpineList(rows, spacers=spacers, dim_on_blur=False, id="overview-list")
        yield Static("", classes="optical-bottom")

    def on_mount(self) -> None:
        self.refresh_async()

    def on_resize(self) -> None:
        self._rerender()

    def focus_primary(self) -> None:
        if self.is_mounted:
            self.query_one("#overview-list", SpineList).focus()

    def refresh_async(self) -> None:
        self.run_worker(self._probe_worker, thread=True, exit_on_error=False)

    def _probe_worker(self) -> None:
        from nyxuri.tui.flows.install import probe_overview_state

        data = probe_overview_state()
        try:
            self.app.call_from_thread(self._apply_probe, data)
        except RuntimeError:
            pass

    def _apply_probe(self, data: dict) -> None:
        if not self.is_attached:
            return
        self._theme_mode = data.get("theme", "")
        self._shell_name = data.get("shell", "noctalia")
        self._shell_running = bool(data.get("shell_running"))
        self._issues = list(data.get("issues") or [])
        self._rerender()

    def _rerender(self) -> None:
        if not self.is_mounted:
            return
        lst = self.query_one("#overview-list", SpineList)
        cur = lst.highlighted or 0
        rows, spacers = self._build_rows()
        lst.set_items(rows, (), min(cur, len(rows) - 1), spacers=spacers)

    def refresh_labels(self) -> None:
        self._rerender()

    def cursor(self, direction: str) -> None:
        getattr(self.query_one("#overview-list", SpineList), f"action_cursor_{direction}")()

    def nudge(self, delta: int) -> bool:
        """Left/right on theme or language toggles inline; returns True if handled."""
        lst = self.query_one("#overview-list", SpineList)
        idx = lst.highlighted
        if idx is None or not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return False
        kind, _ = self._actions[idx]
        if kind == "theme":
            self._toggle_theme()
            return True
        if kind == "lang":
            self.on_lang()
            return True
        return False

    def activate_selected(self) -> None:
        if self._busy:
            return
        lst = self.query_one("#overview-list", SpineList)
        idx = lst.highlighted
        if idx is None or not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return
        self._run_action_item(*self._actions[idx])

    def _run_action_item(self, kind: str, payload: str) -> None:
        if kind == "theme":
            self._toggle_theme()
        elif kind == "lang":
            self.on_lang()
        elif kind == "issue":
            self.on_navigate("plugins", focus_uid=payload)
        elif kind == "shell":
            from nyxuri.tui.flows.ops import shell

            self._run_bg(lambda: shell(self.session))
        elif kind == "update":
            from nyxuri.tui.flows.upgrade import self_update

            self._run_bg(lambda: self_update(self.session))
        elif kind == "install":
            from nyxuri.tui.flows.install import install

            self._run_bg(lambda: install(self.session))
        elif kind == "doctor":
            self.on_navigate("system", sub="doctor")

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "overview-list" or self._busy:
            return
        idx = event.option_index
        if not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return
        self._run_action_item(*self._actions[idx])

    def _toggle_theme(self) -> None:
        if self._busy:
            return
        self._busy = True
        self.on_busy(msg("tui_switching"))

        def _work() -> None:
            from nyxuri.tui.flows.install import toggle_theme_inline

            ok, new_mode = toggle_theme_inline()
            try:
                self.app.call_from_thread(self._on_theme_done, ok, new_mode)
            except RuntimeError:
                pass

        self.run_worker(_work, thread=True, exit_on_error=False)

    def _on_theme_done(self, ok: bool, new_mode: str) -> None:
        self._busy = False
        if ok and new_mode in ("dark", "light"):
            self._theme_mode = new_mode
            self._rerender()
            label = msg("tui_theme_val_dark") if new_mode == "dark" else msg("tui_theme_val_light")
            self.on_status("ok", label)
        else:
            self.on_status("fail", msg("tui_failed"))

    def _run_bg(self, fn: Callable[[], None]) -> None:
        self._busy = True

        def _wrap() -> None:
            from nyxuri.tui.flows.core import Cancelled, LoadingAborted

            try:
                fn()
            except LoadingAborted:
                return
            except Cancelled:
                try:
                    self.app.call_from_thread(self.app.exit, CANCEL)
                except RuntimeError:
                    pass
                return
            finally:
                self._busy = False
            self.refresh_async()

        self.run_worker(_wrap, thread=True, exit_on_error=False)
