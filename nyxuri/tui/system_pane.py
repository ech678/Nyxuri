"""System pane: quiet left rail + 6 live dual-spine views (no nested menu tunnels)."""

from pathlib import Path
import re
from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import ContentSwitcher, Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.widgets import SpineList

_SNAP_TS_RE = re.compile(r"(?:snapshot|pre_rollback)_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})")


def _format_snap_row(path: Path) -> Tuple[str, str, int]:
    from nyxuri.state.backup import _read_snapshot_note

    m = _SNAP_TS_RE.search(path.name)
    if m:
        y, mo, d, h, mi, _ = m.groups()
        ts = f"{y}-{mo}-{d} {h}:{mi}"
    else:
        ts = truncate_display(path.name, 16)
    note = _read_snapshot_note(path)
    try:
        count = sum(
            1 for p in path.iterdir()
            if p.name != "note.txt" and not p.name.startswith(".")
        )
    except OSError:
        count = 0
    return ts, note, count


class SystemPane(Vertical):
    """Dual vertical-spine system workspace hosting 6 live tools."""

    SUBS = ("snap", "deps", "pkg", "clean", "doctor", "uninstall")

    def __init__(
        self,
        session,
        *,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_busy: Optional[Callable[[str], None]] = None,
        on_changed: Optional[Callable[[], None]] = None,
        on_sub_change: Optional[Callable[[str], None]] = None,
        **kwargs,
    ):
        super().__init__(**kwargs)
        self.session = session
        self.on_status = on_status
        self.on_busy = on_busy
        self.on_changed = on_changed
        self.on_sub_change = on_sub_change
        self._active_sub = "snap"
        self._pane_focus = "rail"  # "rail" or "content"
        # Snapshot state
        self._snaps: List[Path] = []
        # Deps state
        self._deps_loaded = False
        self._deps_loading = False
        self._deps_entries: List[Tuple[str, bool, bool]] = []  # (name, installed, checked)
        self._dep_row_map: List[Optional[int]] = []
        # Pkg state
        self._pkg_mode = "search"  # "search" | "installed"
        self._pkg_search_hits: List[Tuple[str, str]] = []  # (source, name)
        self._pkg_installed_names: List[str] = []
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
        self._doc_rows: List[Tuple[str, str, str]] = []  # (kind, label, detail)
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
                        yield SpineList([], id="sys-snap-list", classes="sys-list")
                        yield Static(msg("tui_snapshot_none"), id="sys-snap-empty", classes="sys-empty", markup=False)
                    # 2. Core dependencies
                    with Vertical(id="sys-view-deps"):
                        yield Static("", id="sys-deps-head", classes="pane-head", markup=False)
                        yield SpineList([], id="sys-deps-list", classes="sys-list")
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
                        yield SpineList([], id="sys-pkg-list", classes="sys-list")
                        yield Static(msg("tui_pkg_none"), id="sys-pkg-empty", classes="sys-empty", markup=False)
                    # 4. Cache clean
                    with Vertical(id="sys-view-clean"):
                        yield Static("", id="sys-clean-head", classes="pane-head", markup=False)
                        yield SpineList([], id="sys-clean-list", classes="sys-list")
                        yield Static(msg("tui_loading_components"), id="sys-clean-empty", classes="sys-empty", markup=False)
                    # 5. Doctor
                    with Vertical(id="sys-view-doctor"):
                        yield Static("", id="sys-doc-head", classes="pane-head")
                        yield SpineList([], id="sys-doc-list", classes="sys-list")
                        yield Static(msg("tui_auditing"), id="sys-doc-empty", classes="sys-empty", markup=False)
                    # 6. Uninstall
                    with Vertical(id="sys-view-uninstall"):
                        yield Static(msg("tui_uninstall_note"), id="sys-uninstall-head", classes="pane-head", markup=False)
                        yield SpineList([
                            Content(msg("tui_uninstall_pick")),
                            Content.styled(msg("tui_uninstall_purge"), "$error"),
                        ], id="sys-uninstall-list", classes="sys-list")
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
        if self._active_sub == "snap" and not self._snaps:
            return msg("tui_foot_sys_snap_empty")
        return msg(self._FOOTER_HINT_KEYS.get(self._active_sub, "tui_foot_system"))

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(28, w - 4)
            if w < 88:
                return max(36, w - 4 - 14 - 4 - 2)
            return 66
        return 66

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
            self._switch_sub(sub)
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

    def _switch_sub(self, sub: str) -> None:
        self._active_sub = sub
        self.query_one("#sys-switcher", ContentSwitcher).current = f"sys-view-{sub}"
        nav = self.query_one("#sys-nav", SpineList)
        idx = self.SUBS.index(sub)
        nav.set_active_index(idx)
        if nav.highlighted != idx:
            nav.highlighted = idx
        self._ensure_sub_loaded(sub)
        if self.on_sub_change is not None:
            self.on_sub_change(sub)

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

    def on_descendant_focus(self, event) -> None:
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
            self.snap_rollback(keep_custom=False)
        elif lid == "sys-deps-list":
            self.toggle_current_item()
        elif lid == "sys-pkg-list":
            self.pkg_activate(event.option_index)
        elif lid == "sys-clean-list":
            self.toggle_current_item()
        elif lid == "sys-doc-list":
            self.doctor_full()
        elif lid == "sys-uninstall-list":
            self.run_uninstall(event.option_index)

    # --- 1. Snapshots ---------------------------------------------------------

    def _load_snaps(self) -> None:
        from nyxuri.state.backup import get_all_backups

        try:
            self._snaps = list(reversed(get_all_backups()))
        except Exception:
            self._snaps = []
        self._render_snaps()

    def _render_snaps(self) -> None:
        view = self.query_one("#sys-view-snap")
        lst = self.query_one("#sys-snap-list", SpineList)
        if not self._snaps:
            view.add_class("is-empty")
            lst.set_items([], (), None)
            self.query_one("#sys-snap-head", Static).update("")
            if self.on_sub_change is not None:
                self.on_sub_change(self._active_sub)
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows: List[Content] = []
        for path in self._snaps:
            ts, note, count = _format_snap_row(path)
            cnt_col = msg("tui_snap_count", count)
            cnt_w = display_width(cnt_col)
            note_budget = cw - 16 - 4 - cnt_w
            if note and note_budget >= 8:
                note_str = truncate_display(note, note_budget)
                gap = max(2, cw - 16 - 2 - display_width(note_str) - cnt_w)
                parts: List[Any] = [ts, "  ", (note_str, "$nyx-dim"), " " * gap, (cnt_col, "$nyx-dim")]
            else:
                gap = " " * max(2, cw - 16 - cnt_w)
                parts = [ts, gap, (cnt_col, "$nyx-dim")]
            rows.append(Content.assemble(*parts))
        lst.set_items(rows, (), min(cur, len(rows) - 1))
        self._update_snap_meta(min(cur, len(rows) - 1))
        if self.on_sub_change is not None:
            self.on_sub_change(self._active_sub)

    def _update_snap_meta(self, idx: Optional[int]) -> None:
        from nyxuri.system.env import get_env

        head = self.query_one("#sys-snap-head", Static)
        if idx is None or not (0 <= idx < len(self._snaps)):
            head.update("")
            return
        home = str(get_env().home)
        p = str(self._snaps[idx])
        head.update("~" + p[len(home):] if p.startswith(home) else p)

    def _selected_snap_cli_index(self) -> Optional[str]:
        if not self._snaps:
            return None
        idx = self.query_one("#sys-snap-list", SpineList).highlighted
        if idx is None or not (0 <= idx < len(self._snaps)):
            return None
        # get_all_backups() is ascending; _snaps is reversed for newest-first display.
        return str(len(self._snaps) - idx)

    def snap_create(self) -> None:
        if self._busy:
            return
        self._run_bg(self._do_snap_create)

    def _do_snap_create(self) -> None:
        from nyxuri.state import backup_configs
        from nyxuri.tui.flow import _run_outcome_task

        note = self.session.text(msg("tui_snapshot_note"))
        if note is None:
            return
        _run_outcome_task(
            self.session,
            msg("snapshot_sub_create"),
            lambda n=note: bool(backup_configs(note=n, interactive=True)),
        )
        self._post_refresh(self._load_snaps)

    def snap_rollback(self, *, keep_custom: bool = False) -> None:
        if self._busy:
            return
        cli_idx = self._selected_snap_cli_index()
        if not cli_idx:
            return
        self._run_bg(lambda: self._do_snap_rollback(cli_idx, keep_custom))

    def _do_snap_rollback(self, cli_idx: str, keep_custom: bool) -> None:
        from nyxuri.state import rollback_configs
        from nyxuri.tui.flow import _run_outcome_task

        key = "tui_snapshot_rollback_keep" if keep_custom else "snapshot_sub_rollback"
        _run_outcome_task(self.session, msg(key), rollback_configs, cli_idx, keep_custom=keep_custom)
        self.session.invalidate_workshop()
        self._post_refresh(self._load_snaps)
        if self.on_changed:
            try:
                self.app.call_from_thread(self.on_changed)
            except RuntimeError:
                pass

    def snap_delete(self) -> None:
        if self._busy:
            return
        cli_idx = self._selected_snap_cli_index()
        if not cli_idx:
            return
        self._run_bg(lambda: self._do_snap_delete(cli_idx))

    def _do_snap_delete(self, cli_idx: str) -> None:
        from nyxuri.state import delete_backup
        from nyxuri.tui.flow import _run_outcome_task

        _run_outcome_task(self.session, msg("snapshot_sub_delete"), delete_backup, cli_idx)
        self._post_refresh(self._load_snaps)

    # --- 2. Core Dependencies -------------------------------------------------

    def _load_deps_worker(self) -> None:
        from nyxuri.system.env import CORE_DEPS
        from nyxuri.system.pkg import check_all_deps

        try:
            status_map = check_all_deps()
        except Exception:
            status_map = {}
        entries = [(d, bool(status_map.get(d)), not bool(status_map.get(d))) for d in CORE_DEPS]
        entries.sort(key=lambda e: e[1])
        try:
            self.app.call_from_thread(self._apply_deps, entries)
        except RuntimeError:
            pass

    def _apply_deps(self, entries: List[Tuple[str, bool, bool]]) -> None:
        if not self.is_attached:
            return
        self._deps_loading = False
        self._deps_loaded = True
        self._deps_entries = entries
        self._render_deps()

    def _render_deps(self) -> None:
        view = self.query_one("#sys-view-deps")
        lst = self.query_one("#sys-deps-list", SpineList)
        head = self.query_one("#sys-deps-head", Static)
        if not self._deps_entries:
            self._dep_row_map = []
            view.add_class("is-empty")
            lst.set_items([], (), None)
            head.update("")
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows: List[Content] = []
        spacers: List[int] = []
        row_map: List[Optional[int]] = []
        seen_missing = False
        inserted_spacer = False
        for idx, (name, installed, checked) in enumerate(self._deps_entries):
            if not installed:
                seen_missing = True
                mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
                rows.append(Content.assemble(mark, truncate_display(name, max(8, cw - 2))))
            else:
                if seen_missing and not inserted_spacer:
                    spacers.append(len(rows))
                    rows.append(Content(""))
                    row_map.append(None)
                    inserted_spacer = True
                rows.append(Content.assemble(("✓ ", "$success"), (truncate_display(name, max(8, cw - 2)), "$nyx-dim")))
            row_map.append(idx)
        self._dep_row_map = row_map
        lst.set_items(rows, (), min(cur, len(rows) - 1), spacers=spacers)
        selected = sum(1 for _, inst, c in self._deps_entries if not inst and c)
        missing = sum(1 for _, inst, _ in self._deps_entries if not inst)
        head.update(msg("tui_deps_all_ok") if missing == 0 else msg("tui_deps_meta", missing, selected))

    def _install_selected_deps(self) -> None:
        chosen = [name for name, _, c in self._deps_entries if c]
        if not chosen or self._busy:
            return

        def _work() -> None:
            from nyxuri.system.pkg import install_selected_deps
            from nyxuri.tui.flow import _run_outcome_task

            _run_outcome_task(self.session, msg("tui_step_deps"), install_selected_deps, chosen)
            self._deps_loaded = False
            self._post_refresh(lambda: self._ensure_sub_loaded("deps"))

        self._run_bg(_work)

    # --- 3. Packages ----------------------------------------------------------

    def toggle_pkg_mode(self) -> None:
        self._pkg_mode = "installed" if self._pkg_mode == "search" else "search"
        self.query_one("#pkg-tab-search").set_class(self._pkg_mode == "search", "is-active")
        self.query_one("#pkg-tab-installed").set_class(self._pkg_mode == "installed", "is-active")
        self.query_one("#pkg-search-row").display = self._pkg_mode == "search"
        if self._pkg_mode == "installed" and not self._pkg_loaded_installed:
            self._start_load_installed()
        else:
            self._render_pkg_list()

    def _start_load_installed(self) -> None:
        self._pkg_loading = True
        self.query_one("#sys-pkg-empty", Static).update(msg("tui_loading_installed"))
        self.query_one("#sys-view-pkg").add_class("is-empty")
        self.run_worker(self._load_installed_worker, thread=True, exit_on_error=False)

    def _load_installed_worker(self) -> None:
        from nyxuri.system import pkg
        from nyxuri.tui.flow import _captured

        _, names, _ = _captured(pkg.main, ["installed"])
        try:
            self.app.call_from_thread(self._apply_installed_pkgs, names)
        except RuntimeError:
            pass

    def _apply_installed_pkgs(self, names: List[str]) -> None:
        if not self.is_attached:
            return
        self._pkg_loading = False
        self._pkg_loaded_installed = True
        self._pkg_installed_names = names
        self._render_pkg_list()

    def _search_pkgs(self, query: str) -> None:
        query = query.strip()
        if not query or self._pkg_loading:
            return
        self._pkg_query = query
        self._pkg_loading = True
        self.query_one("#sys-pkg-empty", Static).update(msg("tui_loading_pkg"))
        self.query_one("#sys-view-pkg").add_class("is-empty")
        self.run_worker(lambda: self._search_pkgs_worker(query), thread=True, exit_on_error=False)

    def _search_pkgs_worker(self, query: str) -> None:
        from nyxuri.system import pkg
        from nyxuri.tui.flow import _captured

        _, repo_lines, _ = _captured(pkg.search, f"repo {query}")
        _, aur_lines, _ = _captured(pkg.search, f"aur {query}")
        found: List[Tuple[str, str]] = []
        for source, lines in (("repo", repo_lines), ("aur", aur_lines)):
            for line in lines:
                _, _, name = line.partition(" ")
                if name:
                    found.append((source, name))
        try:
            self.app.call_from_thread(self._apply_pkg_search, found)
        except RuntimeError:
            pass

    def _apply_pkg_search(self, hits: List[Tuple[str, str]]) -> None:
        if not self.is_attached:
            return
        self._pkg_loading = False
        self._pkg_search_hits = hits
        self._render_pkg_list()
        if hits:
            self.query_one("#sys-pkg-list", SpineList).focus()

    def _render_pkg_list(self) -> None:
        view = self.query_one("#sys-view-pkg")
        lst = self.query_one("#sys-pkg-list", SpineList)
        empty = self.query_one("#sys-pkg-empty", Static)
        count_w = self.query_one("#sys-pkg-count", Static)
        cw = self._content_width()
        if self._pkg_mode == "search":
            if not self._pkg_search_hits:
                empty.update(msg("tui_pkg_none") if self._pkg_query else msg("tui_pkg_search_idle"))
                view.add_class("is-empty")
                lst.set_items([], (), None)
                count_w.update("")
                return
            view.remove_class("is-empty")
            rows: List[Content] = []
            for src, name in self._pkg_search_hits:
                src_w = display_width(src)
                name_str = truncate_display(name, max(8, cw - src_w - 2))
                gap = max(2, cw - display_width(name_str) - src_w)
                rows.append(Content.assemble(name_str, " " * gap, (src, "$nyx-dim")))
            lst.set_items(rows, (), 0)
            count_w.update(msg("tui_pkg_count_meta", len(self._pkg_search_hits)))
        else:
            if not self._pkg_installed_names:
                empty.update(msg("tui_pkg_none"))
                view.add_class("is-empty")
                lst.set_items([], (), None)
                count_w.update("")
                return
            view.remove_class("is-empty")
            rows = [Content(truncate_display(name, cw)) for name in self._pkg_installed_names]
            lst.set_items(rows, (), 0)
            count_w.update(msg("tui_pkg_count_meta", len(self._pkg_installed_names)))

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "sys-pkg-input":
            self._search_pkgs(event.value)

    def on_click(self, event) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid == "pkg-tab-search" and self._pkg_mode != "search":
            self.toggle_pkg_mode()
        elif wid == "pkg-tab-installed" and self._pkg_mode != "installed":
            self.toggle_pkg_mode()

    def _current_pkg_target(self) -> Optional[Tuple[str, str]]:
        idx = self.query_one("#sys-pkg-list", SpineList).highlighted
        if idx is None:
            return None
        if self._pkg_mode == "search" and 0 <= idx < len(self._pkg_search_hits):
            return self._pkg_search_hits[idx]
        if self._pkg_mode == "installed" and 0 <= idx < len(self._pkg_installed_names):
            return "installed", self._pkg_installed_names[idx]
        return None

    def pkg_info(self) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        _, name = target

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flow import _call_with_hold

            self.session.run_task(
                msg("tui_pkg_info_step", name),
                lambda task: _call_with_hold(self.session, task, pkg.main, ["info", name]),
                hold_on_output=True,
            )

        self._run_bg(_work)

    def pkg_upgrade(self) -> None:
        if self._busy:
            return

        def _work() -> None:
            from nyxuri.tui.flow import _pkg_upgrade

            _pkg_upgrade(self.session)

        self._run_bg(_work)

    def pkg_activate(self, _idx: Optional[int] = None) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        src, name = target

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flow import _pkg_run, _run_outcome_task
            from nyxuri.tui.record import is_ok

            if src == "installed":
                if self.session.confirm(
                    [msg("tui_pkg_remove_body", name)],
                    [msg("tui_choice_cancel"), msg("tui_pkg_remove")],
                    default=0,
                ) != 1:
                    return
                res = _run_outcome_task(self.session, msg("tui_pkg_remove_step", name), _pkg_run, "remove", [name])
                if is_ok(res):
                    self._pkg_installed_names = [n for n in self._pkg_installed_names if n != name]
                    self._post_refresh(self._render_pkg_list)
            else:
                manager = pkg.preferred_manager()
                if src == "aur" and manager == "pacman":
                    if self.on_status:
                        self.app.call_from_thread(self.on_status, "warn", msg("tui_pkg_no_aur"))
                    return
                _run_outcome_task(
                    self.session,
                    msg("tui_pkg_install_step", name),
                    pkg.install,
                    [name],
                    source=src,
                    manager=manager,
                )

        self._run_bg(_work)

    # --- 4. Cache Cleaner -----------------------------------------------------

    def _load_clean_worker(self) -> None:
        from nyxuri.system import clean as c

        try:
            flat_roots = c.flatpak_cache_roots()
            measured = c._measured_roots(flat_roots)
            sizes = {p: c.du(p) for p in measured}
            tasks = c.build_tasks(sizes, flat_roots)
        except Exception:
            tasks = []
        try:
            self.app.call_from_thread(self._apply_clean, tasks)
        except RuntimeError:
            pass

    def _apply_clean(self, tasks: List[dict]) -> None:
        from nyxuri.system import clean as c

        if not self.is_attached:
            return
        self._clean_loading = False
        self._clean_loaded = True
        self._clean_tasks = tasks
        self._clean_checked = {t["key"] for t in tasks if t["key"] not in c.DEFAULT_OFF}
        self._render_clean()

    def _render_clean(self) -> None:
        from nyxuri.system import clean as c

        view = self.query_one("#sys-view-clean")
        lst = self.query_one("#sys-clean-list", SpineList)
        empty = self.query_one("#sys-clean-empty", Static)
        head = self.query_one("#sys-clean-head", Static)
        if not self._clean_tasks:
            empty.update(msg("tui_clean_empty"))
            view.add_class("is-empty")
            lst.set_items([], (), None)
            head.update("")
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows: List[Content] = []
        total_sel = 0
        for t in self._clean_tasks:
            checked = t["key"] in self._clean_checked
            size = int(t.get("size") or 0)
            if checked:
                total_sel += size
            mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
            if size:
                size_txt = c.human(size)
                size_w = display_width(size_txt)
                label_str = truncate_display(t["label"], max(10, cw - 2 - size_w - 2))
                gap = max(2, cw - 2 - display_width(label_str) - size_w)
                rows.append(Content.assemble(mark, label_str, " " * gap, (size_txt, "$nyx-dim")))
            else:
                label_str = truncate_display(t["label"], max(10, cw - 2))
                rows.append(Content.assemble(mark, label_str))
        lst.set_items(rows, (), min(cur, len(rows) - 1))
        head.update(msg("tui_clean_total", c.human(total_sel) if total_sel else "0 B"))

    def clean_run(self, *, dry: bool = False) -> None:
        if self._busy:
            return
        chosen = [t["key"] for t in self._clean_tasks if t["key"] in self._clean_checked]
        if not dry and not chosen:
            return

        def _work() -> None:
            from nyxuri.system import clean as c
            from nyxuri.tui.flow import _run_outcome_task

            c.DRY, c.ONLY_KEYS, c.WARN_COUNT, c.ACT_WARNED = False, None, 0, False
            args = ["-n"] if dry else ["--only", ",".join(chosen)]
            _run_outcome_task(self.session, msg("tui_clean_title"), c.main, args)
            if not dry:
                self._clean_loaded = False
                self._post_refresh(lambda: self._ensure_sub_loaded("clean"))

        self._run_bg(_work)

    # --- 5. Diagnostics -------------------------------------------------------

    def _start_load_doctor(self) -> None:
        self._doc_loading = True
        self.query_one("#sys-doc-empty", Static).update(msg("tui_auditing"))
        self.query_one("#sys-view-doctor").add_class("is-empty")
        self.run_worker(self._load_doctor_worker, thread=True, exit_on_error=False)

    def _load_doctor_worker(self) -> None:
        from nyxuri.deploy import engine
        from nyxuri.state import store

        rows: List[Tuple[str, str, str]] = []
        try:
            audit = engine.audit_plugins()
        except Exception:
            audit = {}
        synced = sum(1 for v in audit.values() if v == "Synced")
        drifted = [k for k, v in sorted(audit.items()) if v == "Drifted"]
        ghosts = [k for k, v in sorted(audit.items()) if v == "Ghost"]
        sum_parts: List[Any] = [(f"{synced} {msg('tui_ws_audit_synced')}", "$nyx-dim")]
        if drifted:
            sum_parts.extend(["   ", (msg("tui_doc_summary_drifted", len(drifted)), "$warning")])
        if ghosts:
            sum_parts.extend(["   ", (msg("tui_doc_summary_ghost", len(ghosts)), "$warning")])
        summary = Content.assemble(*sum_parts)
        if drifted or ghosts:
            for uid in drifted:
                rows.append(("warn", uid, msg("tui_ws_audit_drifted")))
            for uid in ghosts:
                rows.append(("warn", uid, msg("tui_ws_audit_ghost")))
        else:
            rows.append(("ok", msg("tui_doc_plugins"), f"{synced} {msg('tui_ws_audit_synced')}"))
        rows.append(("ok", msg("tui_ov_shell"), store.active_shell()))
        try:
            self.app.call_from_thread(self._apply_doctor, rows, summary)
        except RuntimeError:
            pass

    def _apply_doctor(self, rows: List[Tuple[str, str, str]], summary: Optional[Content] = None) -> None:
        if not self.is_attached:
            return
        self._doc_loading = False
        self._doc_loaded = True
        self._doc_rows = rows
        if summary is not None:
            self._doc_summary = summary
        self._render_doctor()

    def _render_doctor(self) -> None:
        view = self.query_one("#sys-view-doctor")
        lst = self.query_one("#sys-doc-list", SpineList)
        view.remove_class("is-empty")
        self.query_one("#sys-doc-head", Static).update(self._doc_summary)
        cw = self._content_width()
        rendered: List[Content] = []
        for k, lbl, det in self._doc_rows:
            mark = ("✓ ", "$success") if k == "ok" else ("! ", "$warning")
            det_w = display_width(det)
            lbl_str = truncate_display(lbl, max(8, cw - 2 - det_w - 2))
            gap = max(2, cw - 2 - display_width(lbl_str) - det_w)
            det_style = "$warning" if k == "warn" else "$nyx-dim"
            rendered.append(Content.assemble(mark, lbl_str, " " * gap, (det, det_style)))
        lst.set_items(rendered, (), 0)
        if self._active_sub == "doctor" and self._pane_focus == "content":
            lst.focus()

    def doctor_full(self) -> None:
        if self._busy:
            return
        self._run_bg(lambda: __import__("nyxuri.tui.flow", fromlist=["doctor"]).doctor(self.session))

    def doctor_bug(self) -> None:
        if self._busy:
            return
        self._run_bg(lambda: __import__("nyxuri.tui.flow", fromlist=["bug"]).bug(self.session))

    # --- 6. Uninstall ---------------------------------------------------------

    def run_uninstall(self, index: int) -> None:
        if self._busy or index not in (0, 1):
            return

        def _work() -> None:
            from nyxuri.state import uninstall_nyxuri
            from nyxuri.tui.flow import _run_outcome_task

            _run_outcome_task(self.session, msg("tui_uninstall_title"), uninstall_nyxuri, "" if index == 0 else "all")
            self.session.invalidate_workshop()
            if self.on_changed:
                try:
                    self.app.call_from_thread(self.on_changed)
                except RuntimeError:
                    pass

        self._run_bg(_work)

    # --- Shared actions delegated from WorkspaceScreen ------------------------

    def toggle_current_item(self) -> None:
        if self._active_sub == "deps":
            row_idx = self.query_one("#sys-deps-list", SpineList).highlighted
            if row_idx is None or not (0 <= row_idx < len(self._dep_row_map)):
                return
            idx = self._dep_row_map[row_idx]
            if idx is None or not (0 <= idx < len(self._deps_entries)):
                return
            n, inst, chk = self._deps_entries[idx]
            if inst:
                return
            self._deps_entries[idx] = (n, inst, not chk)
            self._render_deps()
        elif self._active_sub == "clean":
            idx = self.query_one("#sys-clean-list", SpineList).highlighted
            if idx is not None and 0 <= idx < len(self._clean_tasks):
                key = self._clean_tasks[idx]["key"]
                if key in self._clean_checked:
                    self._clean_checked.discard(key)
                else:
                    self._clean_checked.add(key)
                self._render_clean()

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
            self.snap_rollback(keep_custom=False)
        elif self._active_sub == "pkg":
            if isinstance(self.screen.focused, Input):
                return
            self.pkg_activate()
        elif self._active_sub == "doctor":
            self.doctor_full()
        elif self._active_sub == "uninstall":
            idx = self.query_one("#sys-uninstall-list", SpineList).highlighted
            if idx is not None:
                self.run_uninstall(idx)

    def dispatch_key(self, key: str) -> bool:
        """Handle sub-view specific single-letter keys; return True if consumed."""
        if isinstance(self.screen.focused, Input):
            return False
        if key == "tab":
            if self._active_sub == "pkg" and self._pane_focus == "content":
                self.toggle_pkg_mode()
                return True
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
                self.snap_rollback(keep_custom=False)
                return True
            if key == "k":
                self.snap_rollback(keep_custom=True)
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
                if self._pkg_mode != "search":
                    self.toggle_pkg_mode()
                self.query_one("#sys-pkg-input", Input).focus()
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

    def _run_bg(self, fn: Callable[[], None]) -> None:
        self._busy = True
        self.run_worker(lambda: self._bg_wrap(fn), thread=True, exit_on_error=False)

    def _bg_wrap(self, fn: Callable[[], None]) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            fn()
        except Cancelled:
            try:
                self.app.call_from_thread(self.app.exit, "cancel")
            except RuntimeError:
                pass
        finally:
            self._busy = False

    def _post_refresh(self, fn: Callable[[], None]) -> None:
        try:
            self.app.call_from_thread(fn)
        except RuntimeError:
            pass

    def refresh_labels(self) -> None:
        nav = self.query_one("#sys-nav", SpineList)
        nav.set_items(self._rail_rows(), (), nav.highlighted or 0)
        self.query_one("#pkg-tab-search", Static).update(msg("tui_pkg_mode_search"))
        self.query_one("#pkg-tab-installed", Static).update(msg("tui_pkg_mode_installed"))
        self.query_one("#sys-pkg-input", Input).placeholder = msg("tui_pkg_search_ph")
        self.query_one("#sys-uninstall-list", SpineList).set_items([
            Content(msg("tui_uninstall_pick")),
            Content.styled(msg("tui_uninstall_purge"), "$error"),
        ], (), 0)
        self.query_one("#sys-uninstall-head", Static).update(msg("tui_uninstall_note"))
        self.query_one("#sys-uninstall-meta", Static).update(msg("tui_uninstall_pick_desc"))
        self._load_snaps()
        if self._deps_loaded:
            self._render_deps()
        if self._pkg_search_hits or self._pkg_installed_names:
            self._render_pkg_list()
        if self._clean_loaded:
            self._render_clean()
        if self._doc_loaded:
            self._render_doctor()
