"""Responsive split-stage editorial 3-step SetupWizardScreen."""

from __future__ import annotations

from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.content import Content
from textual.screen import Screen
from textual.widgets import ContentSwitcher, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.theme import (
    CANCEL,
    GLYPH_OFF,
    GLYPH_ON,
    RAIL_IDLE,
    WIZARD_COMPACT_W,
    WIZARD_LEFT_W,
    WIZARD_WIDE_W,
    KeymapScreen,
    plain,
)
from nyxuri.tui.widgets import SPINNER, SpineList
from nyxuri.tui.wizard_model import (
    ComponentMeta,
    WizardPreflight,
    WizardState,
    build_wizard_state,
    compute_wizard_preflight,
)


def _support_label(support: str) -> str:
    if support == "community":
        return msg("support_community")
    if support == "experimental":
        return msg("support_experimental")
    return ""


def _kv_block(parent: Vertical, key: str, val: str, style: str = "$foreground", *, gap_top: bool = False) -> None:
    row = Horizontal(classes="wiz-rev-line is-gap" if gap_top else "wiz-rev-line")
    parent.mount(row)
    row.mount(Static(key, classes="wiz-rev-key", markup=False))
    row.mount(Static(Content.styled(val, style), classes="wiz-rev-val"))


class SetupWizardScreen(Screen):
    """Dead-centered frameless left-spine 3-step setup flow with live split preview."""

    STEPS = ("core", "comps", "review")
    _WIDE_THRESHOLD = 92

    def __init__(
        self,
        *,
        initial_step: int = 0,
        state: Optional[WizardState] = None,
        state_factory: Optional[Callable[[], WizardState]] = None,
        preflight_fn: Optional[Callable[[WizardState], WizardPreflight]] = None,
    ) -> None:
        super().__init__()
        self._step_idx = max(0, min(2, initial_step))
        self._state = state
        self._state_factory = state_factory
        self._preflight_fn = preflight_fn
        self._preflight: Optional[WizardPreflight] = None
        self._preflight_rev = 0
        self._loading = state is None
        self._spin_frame = 0
        self._spin_timer = None
        self._s1_entries: List[Optional[Tuple[str, str]]] = []
        self._s2_entries: List[Optional[Tuple[str, Any]]] = []
        self._s3_choice = 0  # 0=start, 1=back
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape", "go_back_or_cancel", show=False),
            Binding("q", "quit_wizard", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("left,h", "prev_step_or_btn", show=False),
            Binding("right,l,tab", "next_step_or_btn", show=False),
            Binding("shift+tab", "prev_step_or_btn", show=False),
            Binding("space", "toggle_current", show=False),
            Binding("enter", "enter_current", show=False),
            Binding("a", "select_all", show=False),
            Binding("n", "select_core_only", show=False),
            Binding("1", "jump_step(0)", show=False),
            Binding("2", "jump_step(1)", show=False),
            Binding("question_mark", "keys", show=False),
        ])

    def _is_wide(self) -> bool:
        return bool(self.is_attached and self.app.size.width and self.app.size.width >= self._WIDE_THRESHOLD)

    def _stage_width(self) -> int:
        if self._is_wide():
            return WIZARD_WIDE_W
        if self.is_attached and self.app.size.width:
            avail = self.app.size.width - (2 if self.app.size.width < 60 else 4)
            return max(30, min(WIZARD_COMPACT_W, avail))
        return WIZARD_COMPACT_W

    def _list_width(self) -> int:
        if self._is_wide():
            return WIZARD_LEFT_W - 2
        return max(28, self._stage_width() - 2)

    def _step_label(self, idx: int) -> str:
        if idx == 0:
            return msg("tui_wiz_step_core")
        if idx == 1:
            return msg("tui_wiz_step_comps")
        return msg("tui_wiz_step_confirm")

    def _render_stepper_item(self, idx: int) -> Content:
        lbl = self._step_label(idx)
        if idx == self._step_idx:
            bar = "▔" * max(2, display_width(lbl))
            return Content.assemble((lbl, "$foreground bold"), "\n", (bar, "$accent"))
        return Content.assemble((lbl, "$nyx-dim"), "\n ")

    def _sync_header(self) -> None:
        self.query_one("#wiz-stage").set_class(self._is_wide(), "is-wide")
        for i in range(len(self.STEPS)):
            w = self.query_one(f"#wiz-step-{i}", Static)
            w.set_class(i == self._step_idx, "is-active")
            w.update(self._render_stepper_item(i))

    def compose(self) -> ComposeResult:
        with Vertical(id="wiz-stage"):
            with Horizontal(id="wiz-stepper"):
                for i in range(len(self.STEPS)):
                    cls = "wiz-step is-active" if i == self._step_idx else "wiz-step"
                    yield Static(self._render_stepper_item(i), id=f"wiz-step-{i}", classes=cls)
            yield Static("", id="wiz-compact-note", markup=False)
            yield Static("", id="wiz-loading", classes="wiz-loading", markup=False)
            with ContentSwitcher(initial=f"wiz-{self.STEPS[self._step_idx]}", id="wiz-switcher"):
                with Horizontal(id="wiz-core", classes="wiz-panel wiz-split"):
                    with Vertical(classes="wiz-left"):
                        yield SpineList([], dim_on_blur=False, inspect_on_click=True, id="wiz-s1-list")
                    yield Vertical(id="wiz-s1-preview", classes="wiz-preview")
                with Horizontal(id="wiz-comps", classes="wiz-panel wiz-split"):
                    with Vertical(classes="wiz-left"):
                        yield SpineList(
                            [],
                            dim_on_blur=False,
                            click_toggles=True,
                            on_click_toggle=self._toggle_s2_row,
                            id="wiz-s2-list",
                        )
                    yield Vertical(id="wiz-s2-preview", classes="wiz-preview")
                with Vertical(id="wiz-review", classes="wiz-panel"):
                    with VerticalScroll(id="wiz-s3-scroll", can_focus=False):
                        with Horizontal(id="wiz-s3-layout"):
                            yield Vertical(id="wiz-s3-body")
                            yield Vertical(id="wiz-s3-changes")
                    with Horizontal(id="wiz-s3-actions"):
                        yield Static("", id="wiz-btn-0", classes="wiz-btn is-focused", markup=False)
                        yield Static("", id="wiz-btn-1", classes="wiz-btn", markup=False)

    def on_mount(self) -> None:
        self._spin_timer = self.set_interval(0.1, self._tick_spin)
        self._sync_header()
        self._sync_s3_buttons()
        if self._state is None:
            self._show_loading(True)
            self.run_worker(self._init_state_worker, thread=True, exit_on_error=False)
        else:
            self._show_loading(False)
            self._render_all()
            self._enter_step(self._step_idx)

    def on_resize(self) -> None:
        if not self.is_mounted:
            return
        self._sync_header()
        if self._state is not None:
            self._render_all()
            if self._step_idx == 2 and self._preflight is not None:
                self._render_preflight_body(self._preflight)

    def _tick_spin(self) -> None:
        if not self._loading or not self.is_attached:
            return
        self._spin_frame = (self._spin_frame + 1) % len(SPINNER)
        self.query_one("#wiz-loading", Static).update(
            f"{SPINNER[self._spin_frame]} {msg('tui_wiz_checking')}"
        )

    def _show_loading(self, active: bool) -> None:
        self._loading = active
        self.query_one("#wiz-loading").display = active
        self.query_one("#wiz-switcher").display = not active
        if active:
            self.query_one("#wiz-loading", Static).update(
                f"{SPINNER[self._spin_frame]} {msg('tui_wiz_checking')}"
            )

    def _init_state_worker(self) -> None:
        factory = self._state_factory or build_wizard_state
        st = factory()
        try:
            self.app.call_from_thread(self._on_state_ready, st)
        except RuntimeError:
            pass

    def _on_state_ready(self, st: WizardState) -> None:
        if not self.is_attached:
            return
        self._state = st
        self._show_loading(False)
        self._render_all()
        self._enter_step(self._step_idx)

    def _render_all(self) -> None:
        self._render_step1()
        self._render_step2()

    def _render_step1(self) -> None:
        st = self._state
        if st is None:
            return
        rows: List[Content] = []
        headers: List[int] = []
        spacers: List[int] = []
        entries: List[Optional[Tuple[str, str]]] = []
        total_w = self._list_width()

        def _add_sec(title: str) -> None:
            if rows:
                spacers.append(len(rows))
                rows.append(Content(""))
                entries.append(None)
            headers.append(len(rows))
            rows.append(Content.styled(title, "$nyx-dim"))
            entries.append(None)

        def _add_radio(kind: str, val: str, label: str, tag: str = "", selected: bool = False, tag_style: str = "$nyx-dim") -> None:
            mark = ("◈ ", "$accent") if selected else ("◇ ", "$nyx-dim")
            tag_w = display_width(tag) if tag else 0
            name = truncate_display(label, max(8, total_w - 2 - (tag_w + 2 if tag else 0)))
            parts: List[Any] = [mark, name]
            if tag:
                gap = max(2, total_w - 2 - display_width(name) - tag_w)
                parts.extend([" " * gap, (tag, tag_style)])
            rows.append(Content.assemble(*parts))
            entries.append((kind, val))

        _add_sec(msg("tui_wiz_sec_wm"))
        running_lbl = plain(msg("running")).strip("[]")
        for comp in st.wms:
            sup = _support_label(comp.support)
            tag = plain(st.wm_states.get(comp.id, "")).strip("[]")
            if sup and tag != running_lbl:
                tag = sup
            tstyle = "$success" if tag == running_lbl else "$nyx-dim"
            _add_radio("wm", comp.id, comp.id, tag, selected=(st.wm == comp.id), tag_style=tstyle)

        _add_sec(msg("tui_wiz_sec_shell"))
        _add_radio("shell", "nyxuri-shell", "Nyxuri Shell", "qs-rs", selected=(st.shell == "nyxuri-shell"))
        _add_radio("shell", "noctalia", "Noctalia", "", selected=(st.shell == "noctalia"))

        _add_sec(msg("tui_wiz_sec_mode"))
        if st.has_pacman:
            _add_radio("mode", "full", msg("tui_wiz_mode_full"), "", selected=(st.mode == "full"))
        _add_radio("mode", "config", msg("tui_wiz_mode_config"), "", selected=(st.mode == "config"))

        self._s1_entries = entries
        lst = self.query_one("#wiz-s1-list", SpineList)
        cur = lst.highlighted
        focus_idx = cur if (cur is not None and 0 <= cur < len(entries) and entries[cur] is not None) else next(
            (i for i, e in enumerate(entries) if e == ("wm", st.wm)),
            None,
        )
        lst.set_items(rows, headers, focus_idx, spacers=spacers)
        self._update_s1_preview(focus_idx)

    def _s1_info(self, idx: Optional[int]) -> Tuple[str, str, str, str, Tuple[str, ...], str]:
        """Return (title, badge, badge_style, summary, pkgs, state) for focused Step 1 row."""
        st = self._state
        if st is None or idx is None or not (0 <= idx < len(self._s1_entries)):
            return "", "", "$nyx-dim", "", (), ""
        entry = self._s1_entries[idx]
        if entry is None:
            return "", "", "$nyx-dim", "", (), ""
        kind, val = entry
        if kind == "wm":
            comp = next((w for w in st.wms if w.id == val), None)
            sup = _support_label(comp.support) if comp else ""
            bstyle = "$warning" if sup else "$accent"
            badge = sup or msg("preset_src_official")
            return val, badge, bstyle, st.wm_summaries.get(val, ""), tuple(st.wm_packages.get(val, ())), st.wm_states.get(val, "")
        if kind == "shell":
            if val == "nyxuri-shell":
                return "Nyxuri Shell", "qs-rs", "$accent", msg("tui_wiz_shell_nyx_desc"), ("qs-rs-bin",), ""
            return "Noctalia", "", "$nyx-dim", msg("tui_wiz_shell_noc_desc"), ("noctalia",), ""
        if val == "full":
            return msg("tui_wiz_mode_full"), "", "$nyx-dim", msg("tui_wiz_mode_full_desc"), (), ""
        return msg("tui_wiz_mode_config"), "", "$nyx-dim", msg("tui_wiz_mode_cfg_desc"), (), ""

    def _update_s1_preview(self, idx: Optional[int]) -> None:
        st = self._state
        if st is None or not self.is_mounted:
            return
        title, badge, bstyle, summary, pkgs, state_txt = self._s1_info(idx)
        note = truncate_display(summary or title, max(20, self._stage_width()))
        if self._step_idx == 0:
            self.query_one("#wiz-compact-note", Static).update(note)
        box = self.query_one("#wiz-s1-preview", Vertical)
        box.remove_children()
        if not title:
            return
        head = Horizontal(classes="wiz-prev-head")
        box.mount(head)
        head.mount(Static(title, classes="wiz-prev-title", markup=False))
        if badge:
            head.mount(Static(Content.styled(badge, bstyle), classes="wiz-prev-badge"))
        if summary:
            box.mount(Static(summary, classes="wiz-prev-desc", markup=False))
        if pkgs:
            self._mount_prev_kv(box, msg("tui_insp_pkg"), "\n".join(pkgs))
        if state_txt:
            self._mount_prev_kv(box, msg("tui_wiz_status_lbl"), state_txt)
        box.mount(Static(msg("tui_wiz_cur_plan"), classes="wiz-prev-sec", markup=False))
        mode_lbl = msg("tui_wiz_mode_full" if st.mode == "full" else "tui_wiz_mode_config")
        shell_lbl = "nyxuri-shell   qs-rs" if st.shell == "nyxuri-shell" else "noctalia"
        for line in (st.wm, shell_lbl, mode_lbl):
            box.mount(Static(Content.assemble((RAIL_IDLE, "$nyx-dim"), (line, "$foreground")), classes="wiz-prev-plan"))

    @staticmethod
    def _mount_prev_kv(parent: Vertical, key: str, val: str, style: str = "$foreground") -> None:
        row = Horizontal(classes="wiz-prev-kv")
        parent.mount(row)
        row.mount(Static(key, classes="wiz-prev-k", markup=False))
        row.mount(Static(Content.styled(val, style), classes="wiz-prev-v"))

    def _render_step2(self) -> None:
        st = self._state
        if st is None:
            return
        rows: List[Content] = []
        headers: List[int] = []
        spacers: List[int] = []
        entries: List[Optional[Tuple[str, Any]]] = []
        total_w = self._list_width()

        def _sec(title: str, count: str = "") -> None:
            if rows:
                spacers.append(len(rows))
                rows.append(Content(""))
                entries.append(None)
            headers.append(len(rows))
            if count:
                hdr_w = total_w + 2
                cnt_w = display_width(count)
                t_disp = truncate_display(title, max(4, hdr_w - cnt_w - 2))
                gap = max(2, hdr_w - display_width(t_disp) - cnt_w)
                rows.append(Content.assemble((t_disp, "$nyx-dim"), " " * gap, (count, "$nyx-dim")))
            else:
                rows.append(Content.styled(title, "$nyx-dim"))
            entries.append(None)

        def _chk(comp: ComponentMeta) -> None:
            checked = st.wallpapers if comp.is_wallpaper else (comp.uid in st.selected_apps)
            mark = (f"{GLYPH_ON} ", "$success") if checked else (f"{GLYPH_OFF} ", "$nyx-dim")
            if comp.requires_root:
                tag, tstyle = "root", "$warning"
            elif comp.uses_aur and comp.state_kind != "enabled":
                tag, tstyle = "AUR", "$warning"
            elif comp.state_kind == "missing":
                tag, tstyle = msg("tui_wiz_state_pkg_miss"), "$nyx-dim"
            else:
                tag, tstyle = "", "$nyx-dim"
            if tag:
                tag_w = display_width(tag)
                name = truncate_display(comp.uid, max(8, total_w - 2 - tag_w - 2))
                gap = max(2, total_w - 2 - display_width(name) - tag_w)
                rows.append(Content.assemble(mark, name, " " * gap, (tag, tstyle)))
            else:
                rows.append(Content.assemble(mark, truncate_display(comp.uid, max(8, total_w - 2))))
            entries.append(("comp", comp))

        if st.core_apps:
            core_sel = sum(1 for c in st.core_apps if c.uid in st.selected_apps)
            _sec(msg("tui_wiz_sec_core_apps"), f"{core_sel}/{len(st.core_apps)}")
            for c in st.core_apps:
                _chk(c)
        if st.opt_apps:
            opt_sel = sum(1 for c in st.opt_apps if (st.wallpapers if c.is_wallpaper else c.uid in st.selected_apps))
            _sec(msg("tui_wiz_sec_opt_apps"), f"{opt_sel}/{len(st.opt_apps)}")
            for c in st.opt_apps:
                _chk(c)
        _sec(msg("tui_wiz_sec_opts"))
        mark = (f"{GLYPH_ON} ", "$success") if st.backup else (f"{GLYPH_OFF} ", "$nyx-dim")
        rows.append(Content.assemble(mark, truncate_display(msg("tui_wiz_opt_backup"), total_w - 2)))
        entries.append(("backup", None))

        self._s2_entries = entries
        lst = self.query_one("#wiz-s2-list", SpineList)
        cur = lst.highlighted
        focus_idx = cur if (cur is not None and 0 <= cur < len(entries) and entries[cur] is not None) else next(
            (i for i, e in enumerate(entries) if e is not None),
            None,
        )
        lst.set_items(rows, headers, focus_idx, spacers=spacers)
        self._update_s2_preview(focus_idx)

    def _update_s2_preview(self, idx: Optional[int]) -> None:
        st = self._state
        if st is None or not self.is_mounted:
            return
        box = self.query_one("#wiz-s2-preview", Vertical)
        box.remove_children()
        entry = self._s2_entries[idx] if (idx is not None and 0 <= idx < len(self._s2_entries)) else None
        if entry is None:
            return
        kind, payload = entry
        if kind == "backup":
            title = msg("tui_wiz_opt_backup")
            summary = msg("master_note_backup")
            if self._step_idx == 1:
                self.query_one("#wiz-compact-note", Static).update(truncate_display(summary, max(20, self._stage_width())))
            box.mount(Static(title, classes="wiz-prev-title", markup=False))
            box.mount(Static(summary, classes="wiz-prev-desc", markup=False))
        else:
            comp: ComponentMeta = payload
            sup = _support_label(comp.support)
            badge = sup or comp.state_label
            bstyle = "$warning" if sup else ("$success" if comp.state_kind in ("enabled", "installed", "downloaded") else "$nyx-dim")
            note = truncate_display(comp.summary or comp.target_path or comp.uid, max(20, self._stage_width()))
            if self._step_idx == 1:
                self.query_one("#wiz-compact-note", Static).update(note)
            head = Horizontal(classes="wiz-prev-head")
            box.mount(head)
            head.mount(Static(comp.uid, classes="wiz-prev-title", markup=False))
            if badge:
                head.mount(Static(Content.styled(badge, bstyle), classes="wiz-prev-badge"))
            if comp.summary:
                box.mount(Static(comp.summary, classes="wiz-prev-desc", markup=False))
            if comp.target_path:
                self._mount_prev_kv(box, msg("tui_insp_path"), comp.target_path)
            if comp.packages:
                self._mount_prev_kv(box, msg("tui_insp_pkg"), "\n".join(comp.packages))
            if comp.preserve:
                self._mount_prev_kv(box, msg("tui_wiz_preserve_lbl"), "\n".join(comp.preserve), "$nyx-dim")
            if comp.uses_aur:
                self._mount_prev_kv(box, msg("tui_wiz_source_lbl"), "AUR", "$warning")
            if comp.requires_root:
                self._mount_prev_kv(box, msg("tui_wiz_status_lbl"), msg("tui_wiz_tally_sudo"), "$warning")

        count = st.selected_component_count()
        box.mount(Static(msg("tui_wiz_tally", count), classes="wiz-prev-sec", markup=False))
        selected_metas = [c for c in (*st.core_apps, *st.opt_apps) if not c.is_wallpaper and c.uid in st.selected_apps]
        aur_uids = [c.uid for c in selected_metas if c.uses_aur]
        root_uids = [c.uid for c in selected_metas if c.requires_root]
        if aur_uids:
            box.mount(Static(Content.assemble((RAIL_IDLE, "$nyx-dim"), (f"{msg('tui_wiz_tally_aur')}  ", "$warning"), ", ".join(aur_uids)), classes="wiz-prev-plan"))
        if root_uids:
            box.mount(Static(Content.assemble((RAIL_IDLE, "$nyx-dim"), (f"{msg('tui_wiz_tally_sudo')}  ", "$warning"), ", ".join(root_uids)), classes="wiz-prev-plan"))
        snap_val = msg("tui_wiz_rev_snap_on" if st.backup else "tui_wiz_rev_snap_off")
        box.mount(
            Static(
                Content.assemble(
                    (RAIL_IDLE, "$nyx-dim"),
                    (f"{msg('tui_wiz_opt_backup')}  ", "$nyx-dim"),
                    (snap_val, "$foreground" if st.backup else "$nyx-dim"),
                ),
                classes="wiz-prev-plan",
            )
        )

    def _enter_step(self, step_idx: int) -> None:
        self._step_idx = max(0, min(2, step_idx))
        self._sync_header()
        self.query_one("#wiz-switcher", ContentSwitcher).current = f"wiz-{self.STEPS[self._step_idx]}"
        self.query_one("#wiz-compact-note").display = (not self._is_wide()) and self._step_idx < 2
        if self._step_idx == 0:
            lst = self.query_one("#wiz-s1-list", SpineList)
            self._update_s1_preview(lst.highlighted)
            lst.focus()
        elif self._step_idx == 1:
            self._render_step2()
            self.query_one("#wiz-s2-list", SpineList).focus()
        else:
            self._start_preflight()

    def _start_preflight(self) -> None:
        st = self._state
        if st is None:
            return
        self._preflight_rev += 1
        rev = self._preflight_rev
        body = self.query_one("#wiz-s3-body", Vertical)
        changes = self.query_one("#wiz-s3-changes", Vertical)
        body.remove_children()
        changes.remove_children()
        body.mount(Static(msg("tui_wiz_checking"), classes="wiz-rev-note", markup=False))
        self._s3_choice = 0
        self._sync_s3_buttons()
        self.run_worker(lambda: self._preflight_worker(st, rev), thread=True, exit_on_error=False)

    def _preflight_worker(self, st: WizardState, rev: int) -> None:
        fn = self._preflight_fn or compute_wizard_preflight
        pf = fn(st)
        try:
            self.app.call_from_thread(self._apply_preflight, pf, rev)
        except RuntimeError:
            pass

    def _apply_preflight(self, pf: WizardPreflight, rev: int) -> None:
        if not self.is_attached or rev != self._preflight_rev:
            return
        self._preflight = pf
        self._render_preflight_body(pf)

    def _render_preflight_body(self, pf: WizardPreflight) -> None:
        wide = self._is_wide()
        body = self.query_one("#wiz-s3-body", Vertical)
        changes = self.query_one("#wiz-s3-changes", Vertical)
        body.remove_children()
        changes.remove_children()
        self.query_one("#wiz-s3-layout").set_class(wide, "is-wide")

        body.mount(Static(msg("tui_wiz_scope_sec"), classes="wiz-rev-sec", markup=False))
        body_group = Vertical(classes="wiz-rev-group")
        body.mount(body_group)
        _kv_block(body_group, msg("tui_wiz_rev_desktop"), f"{pf.wm}   {pf.shell}", "$foreground bold")
        items = list(pf.configs) + (["wallpapers"] if pf.wallpapers else [])
        items_txt = ", ".join(items) if items else "—"
        if wide and len(items) > 0:
            _kv_block(body_group, msg("tui_wiz_rev_plugins"), f"{msg('tui_wiz_n_items', len(items))}\n{items_txt}")
        else:
            _kv_block(body_group, msg("tui_wiz_rev_plugins"), items_txt)
        snap_val = msg("tui_wiz_rev_snap_on" if pf.backup else "tui_wiz_rev_snap_off")
        _kv_block(body_group, msg("tui_wiz_opt_backup"), snap_val, "$foreground" if pf.backup else "$nyx-dim", gap_top=True)
        if pf.need_aur_bootstrap:
            _kv_block(body_group, msg("tui_wiz_tally_aur"), msg("tui_wiz_aur_note"), "$warning")
        if pf.needs_sudo:
            _kv_block(body_group, "sudo", msg("tui_wiz_sudo_note"), "$nyx-dim")

        if wide:
            changes.mount(Static(msg("tui_wiz_changes_sec"), classes="wiz-rev-sec", markup=False))
            target = Vertical(classes="wiz-rev-group")
            changes.mount(target)
        else:
            target = body_group
        def _pkg_group(label: str, pkgs: List[str], style: str = "$foreground", *, gap_top: bool = False) -> None:
            hdr_row = Horizontal(classes="wiz-rev-line is-gap" if gap_top else "wiz-rev-line")
            target.mount(hdr_row)
            hdr_row.mount(Static(Content.assemble((f"{label}  ", "$nyx-dim"), (str(len(pkgs)), style)), classes="wiz-rev-pkg-hdr"))
            for pkg_name in pkgs:
                target.mount(
                    Static(
                        Content.assemble(("  ", "$nyx-dim"), (pkg_name, style)),
                        classes="wiz-rev-pkg-item",
                    )
                )

        if pf.skip_packages:
            _kv_block(target, msg("tui_wiz_sec_mode"), msg("tui_wiz_mode_config"), "$nyx-dim", gap_top=not wide)
        elif not pf.repo_pkgs and not pf.aur_pkgs and not pf.flatpak_pkgs:
            _kv_block(target, msg("tui_wiz_rev_pkgs_repo"), msg("tui_wiz_rev_pkgs_none"), "$success", gap_top=not wide)
        elif wide:
            if pf.repo_pkgs:
                _pkg_group(msg("tui_wiz_rev_pkgs_repo"), pf.repo_pkgs)
            if pf.aur_pkgs:
                _pkg_group(msg("tui_wiz_rev_pkgs_aur"), pf.aur_pkgs, "$warning", gap_top=bool(pf.repo_pkgs))
            if pf.flatpak_pkgs:
                _pkg_group(msg("tui_wiz_rev_pkgs_flatpak"), pf.flatpak_pkgs, gap_top=bool(pf.repo_pkgs or pf.aur_pkgs))
        else:
            if pf.repo_pkgs:
                _kv_block(target, msg("tui_wiz_rev_pkgs_repo"), ", ".join(pf.repo_pkgs), gap_top=True)
            if pf.aur_pkgs:
                _kv_block(target, msg("tui_wiz_rev_pkgs_aur"), ", ".join(pf.aur_pkgs))
            if pf.flatpak_pkgs:
                _kv_block(target, msg("tui_wiz_rev_pkgs_flatpak"), ", ".join(pf.flatpak_pkgs))

    def _sync_s3_buttons(self) -> None:
        labels = (msg("tui_wiz_btn_start"), msg("tui_wiz_btn_back"))
        for i, lbl in enumerate(labels):
            w = self.query_one(f"#wiz-btn-{i}", Static)
            w.set_class(i == self._s3_choice, "is-focused")
            w.update(lbl)

    def _toggle_s2_row(self, row: int) -> None:
        st = self._state
        if st is None or not (0 <= row < len(self._s2_entries)):
            return
        entry = self._s2_entries[row]
        if entry is None:
            return
        kind, payload = entry
        if kind == "backup":
            st.backup = not st.backup
        else:
            comp: ComponentMeta = payload
            if comp.is_wallpaper:
                st.wallpapers = not st.wallpapers
            elif comp.uid in st.selected_apps:
                st.selected_apps.discard(comp.uid)
            else:
                st.selected_apps.add(comp.uid)
        self._render_step2()

    def _apply_s1_row(self, row: Optional[int]) -> None:
        st = self._state
        if st is None or row is None or not (0 <= row < len(self._s1_entries)):
            return
        entry = self._s1_entries[row]
        if entry is None:
            return
        kind, val = entry
        if kind == "wm":
            st.wm = val
        elif kind == "shell":
            st.shell = val
            if val == "noctalia":
                st.selected_apps.add("noctalia")
        elif kind == "mode":
            st.mode = val
        self._render_step1()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "wiz-s1-list":
            self._update_s1_preview(event.option_index)
        elif event.option_list.id == "wiz-s2-list":
            self._update_s2_preview(event.option_index)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id == "wiz-s1-list":
            self._apply_s1_row(event.option_index)

    def on_click(self, event: Any) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid.startswith("wiz-btn-"):
            idx = int(wid.rsplit("-", 1)[-1])
            self._s3_choice = idx
            self._sync_s3_buttons()
            self._activate_s3_choice()
        elif wid.startswith("wiz-step-") and not self._loading:
            try:
                target = int(wid.rsplit("-", 1)[-1])
            except ValueError:
                return
            self._enter_step(target)

    def _activate_s3_choice(self) -> None:
        if self._s3_choice == 1:
            self._enter_step(1)
            return
        st, pf = self._state, self._preflight
        if st is None or pf is None:
            return
        if not pf.configs and not pf.wallpapers:
            self._enter_step(1)
            self.query_one("#wiz-compact-note", Static).update(msg("tui_wiz_need_one"))
            self.query_one("#wiz-compact-note").display = True
            return
        self.dismiss({
            "selection": st.to_selection(),
            "mode": st.mode,
            "skip_packages": pf.skip_packages,
            "auto_aur": True if pf.need_aur_bootstrap else None,
            "needs_sudo": pf.needs_sudo,
            "shell_target": st.shell,
        })

    def action_keys(self) -> None:
        rows = [
            ("↑↓ / jk", msg("tui_km_move")),
            ("←→ / tab", msg("tui_km_tabs")),
        ]
        if self._step_idx == 1:
            rows.extend([
                ("space", msg("tui_km_check")),
                ("a / n", f"{msg('tui_km_all')} / {msg('tui_wiz_sec_core_apps')}"),
            ])
        elif self._step_idx == 0:
            rows.append(("↵ / space", msg("tui_km_confirm")))
        else:
            rows.extend([("1 / 2", msg("tui_km_pages")), ("↵", msg("tui_km_confirm"))])
        rows.append(("esc", msg("tui_km_back")))
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), rows))

    def action_jump_step(self, idx: int) -> None:
        if not self._loading and self._step_idx == 2 and idx in (0, 1):
            self._enter_step(idx)

    def action_cursor(self, direction: str) -> None:
        if self._loading:
            return
        if self._step_idx == 0:
            getattr(self.query_one("#wiz-s1-list", SpineList), f"action_cursor_{direction}")()
        elif self._step_idx == 1:
            getattr(self.query_one("#wiz-s2-list", SpineList), f"action_cursor_{direction}")()
        else:
            sc = self.query_one("#wiz-s3-scroll", VerticalScroll)
            sc.scroll_up(animate=False) if direction == "up" else sc.scroll_down(animate=False)

    def action_toggle_current(self) -> None:
        if self._loading:
            return
        if self._step_idx == 0:
            self._apply_s1_row(self.query_one("#wiz-s1-list", SpineList).highlighted)
        elif self._step_idx == 1:
            row = self.query_one("#wiz-s2-list", SpineList).highlighted
            if row is not None:
                self._toggle_s2_row(row)

    def action_enter_current(self) -> None:
        if self._loading:
            return
        if self._step_idx == 0:
            self._apply_s1_row(self.query_one("#wiz-s1-list", SpineList).highlighted)
        elif self._step_idx == 1:
            row = self.query_one("#wiz-s2-list", SpineList).highlighted
            if row is not None:
                self._toggle_s2_row(row)
        else:
            self._activate_s3_choice()

    def action_prev_step_or_btn(self) -> None:
        if self._loading:
            return
        if self._step_idx == 2:
            self._s3_choice = (self._s3_choice - 1) % 2
            self._sync_s3_buttons()
            return
        if self._step_idx > 0:
            self._enter_step(self._step_idx - 1)

    def action_next_step_or_btn(self) -> None:
        if self._loading:
            return
        if self._step_idx == 2:
            self._s3_choice = (self._s3_choice + 1) % 2
            self._sync_s3_buttons()
            return
        self._enter_step(self._step_idx + 1)

    def action_select_all(self) -> None:
        st = self._state
        if st is None or self._step_idx != 1:
            return
        for c in (*st.core_apps, *st.opt_apps):
            if c.is_wallpaper:
                st.wallpapers = True
            else:
                st.selected_apps.add(c.uid)
        self._render_step2()

    def action_select_core_only(self) -> None:
        st = self._state
        if st is None or self._step_idx != 1:
            return
        st.selected_apps = {c.uid for c in st.core_apps if c.uid != "noctalia" or st.shell == "noctalia"}
        st.wallpapers = False
        self._render_step2()

    def action_go_back_or_cancel(self) -> None:
        if self._step_idx > 0:
            self._enter_step(self._step_idx - 1)
            return
        self.dismiss(None)

    def action_quit_wizard(self) -> None:
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
