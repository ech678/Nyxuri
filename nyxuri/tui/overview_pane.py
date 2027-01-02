"""Overview workspace pane for Nyxuri TUI."""

from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import OptionList, Static

from nyxuri.system.compositors import detect_preferred_wm
from nyxuri.system.i18n import get_lang, msg
from nyxuri.system.width import display_width, pad_display, truncate_display
from nyxuri.tui.screens import CANCEL, Wordmark
from nyxuri.tui.theme import GLYPH_ON, OVERVIEW_W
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
        self._compositor = ""
        self._shell_name = "nyxuri-shell"
        self._shell_running = False
        self._qs_runtime = ""
        self._missing_shell_pkgs: List[str] = []
        self._qs_rs_migration_needed = False
        self._shell_status = "ok"
        self._enabled_count = 0
        self._drifted_count = 0
        self._ghost_count = 0
        self._residue_count = 0
        self._issues: List[Tuple[str, str]] = []
        self._actions: List[Optional[Tuple[str, str]]] = []
        self._spacers: List[int] = []
        self._busy = False

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            avail = self.app.size.width - (4 if self.app.size.width < 60 else 6) - 2
            return max(26, min(OVERVIEW_W, avail))
        return OVERVIEW_W

    def _pulse_text(self) -> str:
        wm = self._compositor or detect_preferred_wm()
        if self._enabled_count <= 0:
            return msg("tui_ov_pulse_idle", wm)
        return msg("tui_ov_pulse", wm, self._enabled_count)

    def _build_attention_rows(self, rows: List[Content], total_w: int) -> None:
        def _att(label_style: str, label: str, tag: str, tag_style: str, action: Tuple[str, str]) -> None:
            tag_w = display_width(tag)
            lbl_disp = truncate_display(label, max(8, total_w - tag_w - 2))
            gap = max(2, total_w - display_width(lbl_disp) - tag_w)
            rows.append(Content.assemble((lbl_disp, label_style), " " * gap, (tag, tag_style)))
            self._actions.append(action)

        pending: List[Tuple[str, str, str, str, Tuple[str, str]]] = []
        if self._shell_name == "nyxuri-shell" and (self._qs_rs_migration_needed or "qs-rs-bin" in self._missing_shell_pkgs):
            lbl_key = "tui_ov_qs_migrate" if self._qs_rs_migration_needed else "tui_ov_qs_missing"
            pending.append(("$warning", msg(lbl_key), msg("tui_ov_qs_action"), "$warning", ("install_qs", "")))
        if self._shell_status == "error":
            pending.append(("$error", msg("tui_ov_shell_issue"), msg("tui_ov_shell_check"), "$error", ("shell", "")))

        bits: List[str] = []
        if self._drifted_count:
            bits.append(msg("tui_ov_issues_drift", self._drifted_count))
        if self._ghost_count:
            bits.append(msg("tui_ov_issues_ghost", self._ghost_count))
        if self._residue_count:
            bits.append(msg("tui_ov_issues_residue", self._residue_count))
        if bits:
            total_n = self._drifted_count + self._ghost_count + self._residue_count
            lbl = msg("tui_ov_issues_summary", total_n) if total_n else "  ".join(bits)
            pending.append(("$warning", lbl, msg("tui_ov_issues_action"), "$nyx-dim", ("attention", "")))

        if not pending:
            return
        self._spacers.append(len(rows))
        rows.append(Content(""))
        self._actions.append(None)
        for p in pending:
            _att(*p)

    def _build_rows(self) -> Tuple[List[Content], List[int]]:
        rows: List[Content] = []
        self._actions = []
        self._spacers = []
        total_w = self._content_width()

        def _kv(label: str, right_parts: List[Any], right_w: int) -> Content:
            lw = min(16, max(8, total_w - right_w - 2))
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

        shell_label = truncate_display(self._shell_name, max(10, total_w - 14))
        shell_color = "$warning" if (self._shell_name == "nyxuri-shell" and self._qs_rs_migration_needed) else "$nyx-dim"
        if self._shell_running:
            shell_parts: List[Any] = [(f"{GLYPH_ON} ", "$success"), (shell_label, shell_color)]
            shell_w = 2 + display_width(shell_label)
        else:
            shell_parts = [(shell_label, shell_color)]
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

        # Group 3: calm actionable attention summary
        self._build_attention_rows(rows, total_w)
        return rows, self._spacers

    def compose(self) -> ComposeResult:
        rows, spacers = self._build_rows()
        yield Static("", classes="optical-top")
        yield Wordmark()
        yield Static(self._pulse_text(), id="overview-pulse", markup=False)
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

    def apply_probe_data(self, data: dict) -> None:
        """Public seam for injecting probe state (used by developer preview mode)."""
        self._apply_probe(data)

    def _apply_probe(self, data: dict) -> None:
        if not self.is_attached:
            return
        self._theme_mode = data.get("theme", "")
        self._compositor = str(data.get("compositor") or "")
        self._shell_name = data.get("shell", "nyxuri-shell")
        self._shell_running = bool(data.get("shell_running"))
        self._qs_runtime = str(data.get("qs_runtime") or "")
        self._missing_shell_pkgs = list(data.get("missing_shell_pkgs") or [])
        self._qs_rs_migration_needed = bool(data.get("qs_rs_migration_needed"))
        self._shell_status = str(data.get("shell_status") or "ok")
        self._issues = list(data.get("issues") or [])
        self._enabled_count = int(data.get("enabled_count") or 0)
        self._drifted_count = int(data.get("drifted_count") if "drifted_count" in data else sum(1 for _, s in self._issues if s == "Drifted"))
        self._ghost_count = int(data.get("ghost_count") if "ghost_count" in data else sum(1 for _, s in self._issues if s == "Ghost"))
        self._residue_count = int(data.get("residue_count") if "residue_count" in data else sum(1 for _, s in self._issues if s == "Residue"))
        self._rerender()

    def _rerender(self) -> None:
        if not self.is_mounted:
            return
        self.query_one("#overview-pulse", Static).update(self._pulse_text())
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
        elif kind == "attention":
            self.on_navigate("plugins", initial_tab="attention")
        elif kind == "issue":
            self.on_navigate("plugins", focus_uid=payload)
        elif kind == "install_qs":
            from nyxuri.tui.flows.install import _ensure_nyxuri_shell_deps_tui

            self._run_bg(lambda: _ensure_nyxuri_shell_deps_tui(self.session))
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
