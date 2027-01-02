"""System pane: quiet left rail + 6 live dual-spine views (no nested menu tunnels)."""

from pathlib import Path
from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import ContentSwitcher, Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.tui.screens import CANCEL
from nyxuri.tui.theme import SPLIT_GAP, STAGE_W, SYS_RAIL_W
from nyxuri.tui.widgets import SpineList
from nyxuri.tui.system_diag import SystemDiagMixin
from nyxuri.tui.system_maint import SystemMaintMixin


class SystemPane(SystemMaintMixin, SystemDiagMixin, Vertical):
    """Dual vertical-spine system workspace hosting 6 live tools."""

    SUBS = ("snap", "deps", "pkg", "clean", "doctor", "uninstall")

    def __init__(
        self,
        session: Any,
        *,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_changed: Optional[Callable[[], None]] = None,
        on_sub_change: Optional[Callable[[str], None]] = None,
        **kwargs: Any,
    ) -> None:
        super().__init__(**kwargs)
        self.session = session
        self.on_status = on_status
        self.on_changed = on_changed
        self.on_sub_change = on_sub_change
        self._active_sub = "snap"
        self._pane_focus = "rail"  # "rail" or "content"
        self._load_timer = None
        # Snapshot state
        self._snaps: List[Path] = []
        # Deps state: (name, installed, checked, group, tag)
        self._deps_loaded = False
        self._deps_loading = False
        self._deps_entries: List[Tuple[str, bool, bool, str, str]] = []
        self._dep_row_map: List[Optional[int]] = []
        # Pkg state
        self._pkg_mode = "search"  # "search" | "installed"
        self._pkg_search_hits: List[Tuple[str, str]] = []  # (source, name)
        self._pkg_installed_names: List[str] = []
        self._pkg_visible_installed: List[str] = []
        self._pkg_installed_filter = ""
        self._pkg_filtering_installed = False
        self._pkg_loaded_installed = False
        self._pkg_loading = False
        self._pkg_query = ""
        # Clean state
        self._clean_loaded = False
        self._clean_loading = False
        self._clean_tasks: List[dict] = []
        self._clean_checked: set[str] = set()
        # Doctor state
        self._doc_loaded = False
        self._doc_loading = False
        self._doc_summary: Content = Content("")
        self._doc_rows: List[Tuple[str, str, str, str]] = []  # (kind, label, detail, action)
        self._busy = False

    def _rail_rows(self) -> List[Content]:
        labels = [
            msg("tui_sys_snap"),
            msg("tui_sys_deps"),
            msg("tui_sys_pkg"),
            msg("tui_sys_clean"),
            msg("tui_sys_doctor"),
            msg("tui_sys_uninstall"),
        ]
        return [Content(label) for label in labels]

    def compose(self) -> ComposeResult:
        yield Static("", classes="optical-top")
        with Horizontal(classes="split-panes pane-frame", id="sys-panes"):
            with Vertical(id="sys-rail"):
                yield SpineList(self._rail_rows(), persist_active=True, id="sys-nav")
            with Vertical(classes="right-pane", id="sys-content"):
                with ContentSwitcher(initial="sys-view-snap", id="sys-switcher"):
                    # 1. Snapshots
                    with Vertical(id="sys-view-snap"):
                        yield Static("", id="sys-snap-head", classes="pane-head", markup=False)
                        yield SpineList([], inspect_on_click=True, id="sys-snap-list", classes="sys-list")
                        yield Static(msg("tui_snapshot_none"), id="sys-snap-empty", classes="sys-empty", markup=False)
                    # 2. Core dependencies
                    with Vertical(id="sys-view-deps"):
                        yield Static("", id="sys-deps-head", classes="pane-head", markup=False)
                        yield SpineList(
                            [],
                            click_toggles=True,
                            on_click_toggle=self.toggle_item_at,
                            id="sys-deps-list",
                            classes="sys-list",
                        )
                        yield Static(msg("tui_loading_deps"), id="sys-deps-empty", classes="sys-empty", markup=False)
                    # 3. Packages
                    with Vertical(id="sys-view-pkg"):
                        with Horizontal(classes="sys-sub-bar"):
                            yield Static(msg("tui_pkg_mode_search"), id="pkg-tab-search", classes="sys-mode-tab is-active", markup=False)
                            yield Static(msg("tui_pkg_mode_installed"), id="pkg-tab-installed", classes="sys-mode-tab", markup=False)
                            yield Static("", id="sys-pkg-count", markup=False)
                        with Horizontal(classes="sys-search-row", id="pkg-search-row"):
                            yield Static("/ ", classes="input-prefix")
                            yield Input("", placeholder=msg("tui_pkg_search_ph"), compact=True, id="sys-pkg-input")
                        yield SpineList([], inspect_on_click=True, id="sys-pkg-list", classes="sys-list")
                        yield Static(msg("tui_pkg_none"), id="sys-pkg-empty", classes="sys-empty", markup=False)
                    # 4. Cache clean
                    with Vertical(id="sys-view-clean"):
                        yield Static("", id="sys-clean-head", classes="pane-head", markup=False)
                        yield SpineList(
                            [],
                            click_toggles=True,
                            on_click_toggle=self.toggle_item_at,
                            id="sys-clean-list",
                            classes="sys-list",
                        )
                        yield Static(msg("tui_loading_components"), id="sys-clean-empty", classes="sys-empty", markup=False)
                    # 5. Doctor
                    with Vertical(id="sys-view-doctor"):
                        yield Static("", id="sys-doc-head", classes="pane-head")
                        yield SpineList([], inspect_on_click=True, id="sys-doc-list", classes="sys-list")
                        yield Static(msg("tui_auditing"), id="sys-doc-empty", classes="sys-empty", markup=False)
                    # 6. Uninstall
                    with Vertical(id="sys-view-uninstall"):
                        yield Static(msg("tui_uninstall_note"), id="sys-uninstall-head", classes="pane-head", markup=False)
                        yield SpineList([
                            Content(msg("tui_uninstall_pick")),
                            Content.styled(msg("tui_uninstall_purge"), "$error"),
                        ], inspect_on_click=True, id="sys-uninstall-list", classes="sys-list")
                        yield Static(msg("tui_uninstall_pick_desc"), id="sys-uninstall-meta", markup=False)
        yield Static("", classes="optical-bottom")

    _FOOTER_HINT_KEYS = {
        "snap": "tui_foot_sys_snap",
        "deps": "tui_foot_sys_deps",
        "pkg": "tui_foot_sys_pkg",
        "clean": "tui_foot_sys_clean",
        "doctor": "tui_foot_sys_doctor",
        "uninstall": "tui_foot_sys_uninstall",
    }

    def footer_hint(self) -> str:
        narrow = bool(self.is_attached and self.app.size.width and self.app.size.width < 60)
        if self._active_sub == "snap" and not self._snaps:
            return msg("tui_foot_sys_snap_empty")
        if narrow:
            narrow_hints = {
                "snap": "c/r/x   ?",
                "deps": "space/↵   ?",
                "pkg": "v / i U   ?",
                "clean": "space/↵ n   ?",
                "doctor": "r ↵ b   ?",
                "uninstall": "↵   ?",
            }
            return narrow_hints.get(self._active_sub, "?")
        return msg(self._FOOTER_HINT_KEYS.get(self._active_sub, "tui_foot_system"))

    def _toast(self, kind: str, text: str) -> None:
        if self.on_status is not None and self.is_attached:
            self.on_status(kind, text)

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(28, w - 4)
            if w < 88:
                return max(36, w - 4 - 14 - 4 - 2)
            return STAGE_W - SYS_RAIL_W - SPLIT_GAP - 2
        return STAGE_W - SYS_RAIL_W - SPLIT_GAP - 2

    def on_mount(self) -> None:
        self.query_one("#sys-nav", SpineList).set_active_index(self.SUBS.index(self._active_sub))
        self._load_snaps()
        self._sync_focus_styles()

    def on_resize(self) -> None:
        if not self.is_mounted:
            return
        if self._active_sub == "snap" and self._snaps:
            self._render_snaps()
        elif self._active_sub == "deps" and self._deps_loaded:
            self._render_deps()
        elif self._active_sub == "pkg" and (self._pkg_search_hits or self._pkg_installed_names):
            self._render_pkg_list()
        elif self._active_sub == "clean" and self._clean_loaded:
            self._render_clean()
        elif self._active_sub == "doctor" and self._doc_loaded:
            self._render_doctor()

    def focus_primary(self, sub: Optional[str] = None) -> None:
        if sub and sub in self.SUBS:
            self._switch_sub(sub, immediate=True)
        if not self.is_mounted:
            return
        if self._pane_focus == "content":
            self._focus_content()
        else:
            self.query_one("#sys-nav", SpineList).focus()
        self._sync_focus_styles()

    def _sync_focus_styles(self) -> None:
        if not self.is_mounted:
            return
        self.query_one("#sys-content").set_class(self._pane_focus == "content", "is-focused")

    def _cancel_load_timer(self) -> None:
        if self._load_timer is not None:
            self._load_timer.stop()
            self._load_timer = None

    def _switch_sub(self, sub: str, *, immediate: bool = False) -> None:
        self._active_sub = sub
        self.query_one("#sys-switcher", ContentSwitcher).current = f"sys-view-{sub}"
        nav = self.query_one("#sys-nav", SpineList)
        idx = self.SUBS.index(sub)
        nav.set_active_index(idx)
        if nav.highlighted != idx:
            nav.highlighted = idx
        self._cancel_load_timer()
        if immediate:
            self._ensure_sub_loaded(sub)
        else:
            self._load_timer = self.set_timer(0.12, lambda s=sub: self._load_if_active(s))
        if self.on_sub_change is not None:
            self.on_sub_change(sub)

    def _load_if_active(self, sub: str) -> None:
        self._load_timer = None
        if self.is_attached and self._active_sub == sub:
            self._ensure_sub_loaded(sub)

    def _ensure_sub_loaded(self, sub: str) -> None:
        if sub == "snap":
            self._load_snaps()
        elif sub == "deps" and not self._deps_loaded and not self._deps_loading:
            self._deps_loading = True
            self.query_one("#sys-view-deps").add_class("is-empty")
            self.run_worker(self._load_deps_worker, thread=True, exit_on_error=False)
        elif sub == "pkg":
            if self._pkg_mode == "installed" and not self._pkg_loaded_installed and not self._pkg_loading:
                self._start_load_installed()
            else:
                self._render_pkg_list()
        elif sub == "clean" and not self._clean_loaded and not self._clean_loading:
            self._clean_loading = True
            self.query_one("#sys-view-clean").add_class("is-empty")
            self.run_worker(self._load_clean_worker, thread=True, exit_on_error=False)
        elif sub == "doctor" and not self._doc_loaded and not self._doc_loading:
            self._start_load_doctor()

    def _focus_content(self) -> None:
        self._pane_focus = "content"
        self._sync_focus_styles()
        if self._active_sub == "pkg" and self._pkg_mode == "search" and not self._pkg_search_hits:
            self.query_one("#sys-pkg-input", Input).focus()
            return
        list_id = {
            "snap": "#sys-snap-list",
            "deps": "#sys-deps-list",
            "pkg": "#sys-pkg-list",
            "clean": "#sys-clean-list",
            "doctor": "#sys-doc-list",
            "uninstall": "#sys-uninstall-list",
        }[self._active_sub]
        self.query_one(list_id, SpineList).focus()

    def focus_rail(self) -> None:
        self._pane_focus = "rail"
        self._sync_focus_styles()
        self.query_one("#sys-nav", SpineList).focus()

    def on_descendant_focus(self, event: Any) -> None:
        if event.widget.id == "sys-nav":
            self._pane_focus = "rail"
        elif event.widget.id in (
            "sys-snap-list", "sys-deps-list", "sys-pkg-list",
            "sys-pkg-input", "sys-clean-list", "sys-doc-list", "sys-uninstall-list",
        ):
            self._pane_focus = "content"
        self._sync_focus_styles()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "sys-nav":
            if 0 <= event.option_index < len(self.SUBS):
                sub = self.SUBS[event.option_index]
                if sub != self._active_sub:
                    self._switch_sub(sub)
        elif event.option_list.id == "sys-snap-list":
            self._update_snap_meta(event.option_index)
        elif event.option_list.id == "sys-uninstall-list":
            desc_key = "tui_uninstall_purge_desc" if event.option_index == 1 else "tui_uninstall_pick_desc"
            self.query_one("#sys-uninstall-meta", Static).update(msg(desc_key))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self._busy:
            return
        lid = event.option_list.id
        if lid == "sys-nav":
            self._focus_content()
        elif lid == "sys-snap-list":
            self.snap_rollback()
        elif lid == "sys-deps-list":
            self._install_selected_deps()
        elif lid == "sys-pkg-list":
            self.pkg_activate(event.option_index)
        elif lid == "sys-clean-list":
            self.clean_run(dry=False)
        elif lid == "sys-doc-list":
            self.doctor_activate()
        elif lid == "sys-uninstall-list":
            self.run_uninstall(event.option_index)


    # --- Shared actions delegated from WorkspaceScreen ------------------------

    def toggle_item_at(self, row_idx: Optional[int]) -> None:
        if row_idx is None:
            return
        cw = self._content_width()
        if self._active_sub == "deps":
            if not (0 <= row_idx < len(self._dep_row_map)):
                return
            idx = self._dep_row_map[row_idx]
            if idx is None or not (0 <= idx < len(self._deps_entries)):
                return
            entry = self._deps_entries[idx]
            if entry[1]:
                return
            self._deps_entries[idx] = (entry[0], entry[1], not entry[2], entry[3], entry[4])
            self.query_one("#sys-deps-list", SpineList).set_row(row_idx, self._dep_row_content(idx, cw))
            self._update_deps_head()
        elif self._active_sub == "clean":
            if 0 <= row_idx < len(self._clean_tasks):
                task = self._clean_tasks[row_idx]
                key = task["key"]
                if key in self._clean_checked:
                    self._clean_checked.discard(key)
                else:
                    self._clean_checked.add(key)
                self.query_one("#sys-clean-list", SpineList).set_row(row_idx, self._clean_row_content(task, cw))
                self._update_clean_head()

    def toggle_current_item(self) -> None:
        if self._active_sub == "deps":
            self.toggle_item_at(self.query_one("#sys-deps-list", SpineList).highlighted)
        elif self._active_sub == "clean":
            self.toggle_item_at(self.query_one("#sys-clean-list", SpineList).highlighted)

    def cursor(self, direction: str) -> None:
        if self._pane_focus == "rail":
            getattr(self.query_one("#sys-nav", SpineList), f"action_cursor_{direction}")()
            return
        lid = {
            "snap": "#sys-snap-list",
            "deps": "#sys-deps-list",
            "pkg": "#sys-pkg-list",
            "clean": "#sys-clean-list",
            "doctor": "#sys-doc-list",
            "uninstall": "#sys-uninstall-list",
        }[self._active_sub]
        getattr(self.query_one(lid, SpineList), f"action_cursor_{direction}")()

    def handle_enter(self) -> None:
        if self._pane_focus == "rail":
            self._focus_content()
            return
        if self._active_sub == "deps":
            self._install_selected_deps()
        elif self._active_sub == "clean":
            self.clean_run(dry=False)
        elif self._active_sub == "snap":
            self.snap_rollback()
        elif self._active_sub == "pkg":
            if isinstance(self.screen.focused, Input):
                return
            self.pkg_activate()
        elif self._active_sub == "doctor":
            self.doctor_activate()
        elif self._active_sub == "uninstall":
            idx = self.query_one("#sys-uninstall-list", SpineList).highlighted
            if idx is not None:
                self.run_uninstall(idx)

    def dispatch_key(self, key: str) -> bool:
        """Handle sub-view specific single-letter keys; return True if consumed."""
        if isinstance(self.screen.focused, Input):
            return False
        if key == "tab":
            if self._pane_focus == "rail":
                self._focus_content()
            else:
                self.focus_rail()
            return True
        if self._active_sub == "snap":
            if key == "c":
                self.snap_create()
                return True
            if key == "r":
                self.snap_rollback()
                return True
            if key == "x":
                self.snap_delete()
                return True
        elif self._active_sub == "clean":
            if key == "n":
                self.clean_run(dry=True)
                return True
            if key == "r":
                self._clean_loaded = False
                self._ensure_sub_loaded("clean")
                return True
        elif self._active_sub == "pkg":
            if key == "v":
                self.toggle_pkg_mode()
                return True
            if key == "slash":
                inp = self.query_one("#sys-pkg-input", Input)
                if self._pkg_mode == "installed":
                    self._pkg_filtering_installed = True
                    self.query_one("#pkg-search-row").display = True
                    inp.placeholder = msg("tui_pkg_filter_ph")
                    inp.value = self._pkg_installed_filter
                inp.focus()
                return True
            if key == "i":
                self.pkg_info()
                return True
            if key == "U":
                self.pkg_upgrade()
                return True
        elif self._active_sub == "doctor":
            if key == "r":
                self._doc_loaded = False
                self._start_load_doctor()
                return True
            if key == "b":
                self.doctor_bug()
                return True
            if key == "f":
                self.doctor_full()
                return True
        return False

    def run_bg(self, fn: Callable[[], None]) -> None:
        self._busy = True
        self.run_worker(lambda: self._bg_wrap(fn), thread=True, exit_on_error=False)

    def _bg_wrap(self, fn: Callable[[], None]) -> None:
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
        finally:
            self._busy = False

    def post_refresh(self, fn: Callable[[], None]) -> None:
        try:
            self.app.call_from_thread(fn)
        except RuntimeError:
            pass

    def refresh_labels(self) -> None:
        active_idx = self.SUBS.index(self._active_sub)
        nav = self.query_one("#sys-nav", SpineList)
        nav.set_items(self._rail_rows(), (), active_idx)
        nav.set_active_index(active_idx)
        self.query_one("#pkg-tab-search", Static).update(msg("tui_pkg_mode_search"))
        self.query_one("#pkg-tab-installed", Static).update(msg("tui_pkg_mode_installed"))
        self.query_one("#sys-pkg-input", Input).placeholder = msg(
            "tui_pkg_filter_ph" if self._pkg_mode == "installed" else "tui_pkg_search_ph"
        )
        self.query_one("#sys-snap-empty", Static).update(msg("tui_snapshot_none"))
        if not self._deps_loaded:
            self.query_one("#sys-deps-empty", Static).update(msg("tui_loading_deps"))
        if not self._clean_loaded:
            self.query_one("#sys-clean-empty", Static).update(msg("tui_loading_components"))
        else:
            self.query_one("#sys-clean-empty", Static).update(msg("tui_clean_empty"))
        if not self._doc_loaded:
            self.query_one("#sys-doc-empty", Static).update(msg("tui_auditing"))
        if not self._pkg_search_hits and self._pkg_mode == "search":
            self.query_one("#sys-pkg-empty", Static).update(
                msg("tui_pkg_none") if self._pkg_query else msg("tui_pkg_search_idle")
            )
        uninstall_list = self.query_one("#sys-uninstall-list", SpineList)
        u_idx = uninstall_list.highlighted if uninstall_list.highlighted in (0, 1) else 0
        uninstall_list.set_items([
            Content(msg("tui_uninstall_pick")),
            Content.styled(msg("tui_uninstall_purge"), "$error"),
        ], (), u_idx)
        self.query_one("#sys-uninstall-head", Static).update(msg("tui_uninstall_note"))
        desc_key = "tui_uninstall_purge_desc" if u_idx == 1 else "tui_uninstall_pick_desc"
        self.query_one("#sys-uninstall-meta", Static).update(msg(desc_key))
        if self._active_sub == "snap":
            self._load_snaps()
        elif self._snaps:
            self._render_snaps()
        if self._deps_loaded:
            self._render_deps()
        if self._pkg_search_hits or self._pkg_installed_names:
            self._render_pkg_list()
        if self._clean_loaded:
            self._render_clean()
        if self._doc_loaded:
            self._render_doctor()
