"""Live Shell & qs-rs runtime control modal (replaces looping ChooseScreen)."""

from __future__ import annotations

import shutil
from typing import Any, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import ModalScreen
from textual.widgets import OptionList, Static

from nyxuri import ops
from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.theme import CANCEL, GLYPH_ON, make_hint, plain
from nyxuri.tui.widgets import SpineList


def _runtime_content(snap: Dict[str, Any]) -> Content:
    rt = str(snap.get("qs_runtime") or "missing")
    qs_bin = str(snap.get("qs_bin") or "")
    if rt == "qs-rs":
        return Content.assemble(("✓ ", "$success"), (f"qs-rs  {qs_bin}", "$foreground"))
    if rt == "quickshell":
        return Content.styled(msg("tui_shell_modal_qs_fallback"), "$warning")
    return Content.assemble(("✗ ", "$error"), (msg("tui_shell_modal_qs_missing"), "$error"))


def _live_content(snap: Dict[str, Any]) -> Content:
    rname = str(snap.get("running_name") or "none")
    rpid = snap.get("running_pid")
    if rname != "none" and rpid:
        runtime = snap.get("runtime")
        stage = str(runtime.get("stage") or "") if isinstance(runtime, dict) else ""
        extra = f"  {stage}" if stage else ""
        return Content.assemble((f"{GLYPH_ON} ", "$success"), (f"{rname} (PID {rpid}){extra}", "$foreground"))
    return Content.styled(msg("tui_shell_modal_not_running"), "$nyx-dim")


class ShellModal(ModalScreen):
    """Single-layer rounded floating modal displaying live shell & qs-rs status + actions."""

    def __init__(self, initial_snapshot: Optional[Dict[str, Any]] = None) -> None:
        super().__init__()
        self._snap: Dict[str, Any] = dict(initial_snapshot or {})
        self._actions: List[str] = []
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("r", "refresh_snap", show=False),
        ])

    def _action_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            box_w = min(64, w - (2 if w < 60 else 4))
            pad_x = 2 if w < 60 else 4
            return max(24, box_w - 2 - pad_x - 2)
        return 56

    def _build_actions(self) -> List[Content]:
        snap = self._snap
        active = str(snap.get("active") or "nyxuri-shell")
        running = str(snap.get("running_name") or "none")
        missing_pkgs = list(snap.get("missing_shell_pkgs") or [])
        has_noctalia = bool(shutil.which("noctalia"))
        total_w = self._action_width()
        self._actions = []
        rows: List[Content] = []

        def _row(action: str, label: str, tag: str = "", style: str = "$nyx-dim", mark: Optional[Tuple[str, str]] = None) -> None:
            self._actions.append(action)
            parts: List[Any] = []
            used = 0
            if mark is not None:
                parts.extend([mark, " "])
                used += 2
            tag = plain(tag).strip("[]") if tag else ""
            tag_w = display_width(tag) if tag else 0
            name = truncate_display(label, max(8, total_w - used - (tag_w + 2 if tag else 0)))
            parts.append(name)
            if tag:
                gap = max(2, total_w - used - display_width(name) - tag_w)
                parts.extend([" " * gap, (tag, style)])
            rows.append(Content.assemble(*parts))

        if missing_pkgs:
            install_label = msg("tui_shell_modal_install_qs")
            tag = "AUR" if missing_pkgs == ["qs-rs-bin"] else msg("tui_wiz_state_pkg_miss")
            _row("install_qs", install_label, tag, "$warning")

        running_lbl = plain(msg("running"))
        nyx_tag = running_lbl if running == "nyxuri-shell" else (msg("tui_shell_modal_current") if active == "nyxuri-shell" else "")
        _row("nyxuri", msg("tui_shell_modal_nyxuri"), nyx_tag, "$success" if running == "nyxuri-shell" else "$accent")

        noc_tag = (
            running_lbl if running == "noctalia"
            else (msg("tui_shell_modal_current") if active == "noctalia" else ("" if has_noctalia else msg("tui_shell_modal_missing")))
        )
        noc_style = "$success" if running == "noctalia" else ("$accent" if active == "noctalia" else "$nyx-dim")
        _row("noctalia", msg("tui_shell_modal_noctalia"), noc_tag, noc_style)

        if running != "none":
            _row("restart", msg("tui_shell_restart"), running, "$nyx-dim")
        _row("custom_bin", msg("tui_shell_bin"))
        return rows

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column", classes="is-shell-modal"):
            box = Vertical(id="box")
            box.border_title = msg("tui_shell_title")
            with box:
                with Vertical(id="shell-status-block"):
                    with Horizontal(classes="insp-row"):
                        yield Static(msg("tui_shell_modal_cfg"), classes="shell-kv-key", markup=False)
                        yield Static("—", id="shell-st-cfg", classes="insp-val", markup=False)
                    with Horizontal(classes="insp-row"):
                        yield Static(msg("tui_shell_modal_run"), classes="shell-kv-key", markup=False)
                        yield Static("—", id="shell-st-live", classes="insp-val")
                    with Horizontal(classes="insp-row"):
                        yield Static(msg("tui_shell_modal_rt"), classes="shell-kv-key", markup=False)
                        yield Static("—", id="shell-st-rt", classes="insp-val")
                    yield Static("", id="shell-st-issue", classes="shell-issue-line", markup=False)
                yield SpineList(self._build_actions(), dim_on_blur=False, id="shell-action-list")
            yield make_hint(msg("tui_shell_modal_hint"))

    def on_mount(self) -> None:
        if self._snap:
            self._apply_snap(self._snap)
        else:
            self.action_refresh_snap()
        self.query_one("#shell-action-list", SpineList).focus()

    def action_refresh_snap(self) -> None:
        self.run_worker(self._load_worker, thread=True, exit_on_error=False)

    def _load_worker(self) -> None:
        try:
            snap = ops.shell_snapshot()
        except (OSError, ValueError, RuntimeError):
            snap = {"active": ops.shell_active(), "running_name": "none", "running_pid": None, "qs_runtime": "missing", "missing_shell_pkgs": []}
        try:
            self.app.call_from_thread(self._apply_snap, snap)
        except RuntimeError:
            pass

    def _apply_snap(self, snap: Dict[str, Any]) -> None:
        if not self.is_attached:
            return
        self._snap = dict(snap)
        self.query_one("#shell-st-cfg", Static).update(str(snap.get("active") or "nyxuri-shell"))
        self.query_one("#shell-st-live", Static).update(_live_content(snap))
        self.query_one("#shell-st-rt", Static).update(_runtime_content(snap))
        issue_w = self.query_one("#shell-st-issue", Static)
        issues = snap.get("issues") or []
        first_msg = str(issues[0].get("message") or "") if issues and isinstance(issues[0], dict) else ""
        if first_msg:
            issue_w.update(first_msg)
            issue_w.display = True
        else:
            issue_w.update("")
            issue_w.display = False
        lst = self.query_one("#shell-action-list", SpineList)
        cur = lst.highlighted or 0
        rows = self._build_actions()
        lst.set_items(rows, (), min(cur, max(0, len(rows) - 1)))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "shell-action-list":
            return
        idx = event.option_index
        if 0 <= idx < len(self._actions):
            self.dismiss(self._actions[idx])

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#shell-action-list", SpineList), f"action_cursor_{direction}")()

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
