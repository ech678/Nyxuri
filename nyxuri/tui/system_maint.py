"""System pane maintenance mixins: snapshots, dependencies, and package browser."""

from pathlib import Path
import re
import subprocess
from typing import Any, List, Optional, Tuple

from textual.content import Content
from textual.widgets import Input, Static

from nyxuri import ops
from nyxuri.host.shell import (
    NYXURI_SHELL_AUR_PACKAGES,
    NYXURI_SHELL_OPTIONAL_PACKAGES,
    NYXURI_SHELL_REQUIRED_PACKAGES,
    missing_nyxuri_shell_packages,
)
from nyxuri.system.env import CORE_DEPS
from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.widgets import SpineList

_SNAP_TS_RE = re.compile(r"(?:snapshot|pre_rollback)_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})")


def _format_snap_row(path: Path) -> Tuple[str, str, int]:
    from nyxuri.host.backup import _read_snapshot_note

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


class SystemMaintMixin:
    """Snapshot, core dependency, and package manager subviews for SystemPane."""

    # --- 1. Snapshots ---------------------------------------------------------

    def _load_snaps(self) -> None:
        from nyxuri.host.backup import get_all_backups

        try:
            self._snaps = list(reversed(get_all_backups()))
        except (OSError, ValueError, RuntimeError):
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
        path = self._snaps[idx]
        ts, note, count = _format_snap_row(path)
        home = str(get_env().home)
        p = str(path)
        short_p = "~" + p[len(home):] if p.startswith(home) else p
        bits = [msg("tui_snap_count", count)]
        if note:
            bits.append(note)
        bits.append(short_p)
        head.update("   ".join(bits))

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
        self.run_bg(self._do_snap_create)

    def _do_snap_create(self) -> None:
        from nyxuri.host import backup_configs
        from nyxuri.tui.flows.core import run_outcome_task

        note = self.session.text(msg("tui_snapshot_note"))
        if note is None:
            return
        run_outcome_task(
            self.session,
            msg("snapshot_sub_create"),
            lambda n=note: bool(backup_configs(note=n, interactive=True)),
        )
        self.post_refresh(self._load_snaps)

    def snap_rollback(self, *, keep_custom: Optional[bool] = None) -> None:
        if self._busy:
            return
        cli_idx = self._selected_snap_cli_index()
        if not cli_idx:
            return
        snap_idx = self.query_one("#sys-snap-list", SpineList).highlighted
        label = _format_snap_row(self._snaps[snap_idx])[0] if (snap_idx is not None and 0 <= snap_idx < len(self._snaps)) else cli_idx
        self.run_bg(lambda: self._do_snap_rollback(cli_idx, keep_custom, label))

    def _do_snap_rollback(self, cli_idx: str, keep_custom: Optional[bool], label: str = "") -> None:
        from nyxuri.host import rollback_configs
        from nyxuri.tui.flows.core import run_outcome_task

        if keep_custom is None:
            choice = self.session.confirm(
                [msg("tui_snap_rollback_confirm", label or cli_idx)],
                [msg("tui_choice_cancel"), msg("tui_choice_restore"), msg("tui_choice_restore_keep")],
                default=0,
            )
            if choice not in (1, 2):
                return
            keep_custom = choice == 2
        key = "tui_snapshot_rollback_keep" if keep_custom else "snapshot_sub_rollback"
        run_outcome_task(self.session, msg(key), rollback_configs, cli_idx, keep_custom=keep_custom)
        self.session.invalidate_workshop()
        self.post_refresh(self._load_snaps)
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
        self.run_bg(lambda: self._do_snap_delete(cli_idx))

    def _do_snap_delete(self, cli_idx: str) -> None:
        from nyxuri.host import delete_backup
        from nyxuri.tui.flows.core import run_outcome_task

        run_outcome_task(self.session, msg("snapshot_sub_delete"), delete_backup, cli_idx)
        self.post_refresh(self._load_snaps)

    # --- 2. Core Dependencies -------------------------------------------------

    def _load_deps_worker(self) -> None:
        from nyxuri.system.pkg import check_all_deps

        entries: List[Tuple[str, bool, bool, str, str]] = []
        try:
            missing_shell = set(missing_nyxuri_shell_packages(include_optional=True))
        except (OSError, ValueError, RuntimeError):
            missing_shell = set()
        aur_set = set(NYXURI_SHELL_AUR_PACKAGES)
        opt_set = set(NYXURI_SHELL_OPTIONAL_PACKAGES)
        for name in (*NYXURI_SHELL_REQUIRED_PACKAGES, *NYXURI_SHELL_OPTIONAL_PACKAGES):
            inst = name not in missing_shell
            tag = msg("tui_deps_tag_aur") if name in aur_set else (msg("tui_deps_tag_opt") if name in opt_set else "")
            entries.append((name, inst, (not inst and name not in opt_set), "shell", tag))

        try:
            status_map = check_all_deps()
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
            status_map = {}
        core_rows = [
            (d, bool(status_map.get(d)), not bool(status_map.get(d)), "core", msg("tui_deps_tag_aur") if d == "mpvpaper" else "")
            for d in CORE_DEPS
        ]
        core_rows.sort(key=lambda e: e[1])
        entries.extend(core_rows)
        try:
            self.app.call_from_thread(self._apply_deps, entries)
        except RuntimeError:
            pass

    def _apply_deps(self, entries: List[Tuple[str, bool, bool, str, str]]) -> None:
        if not self.is_attached:
            return
        self._deps_loading = False
        self._deps_loaded = True
        self._deps_entries = entries
        self._render_deps()

    def _dep_row_content(self, idx: int, cw: int) -> Content:
        name, installed, checked, _group, tag = self._deps_entries[idx]
        tag_w = display_width(tag) if tag else 0
        budget = max(8, cw - 2 - (tag_w + 2 if tag else 0))
        name_str = truncate_display(name, budget)
        parts: List[Any]
        if not installed:
            mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
            parts = [mark, name_str]
        else:
            parts = [("✓ ", "$success"), (name_str, "$nyx-dim")]
        if tag:
            gap = max(2, cw - 2 - display_width(name_str) - tag_w)
            parts.extend([" " * gap, (tag, "$warning" if (not installed and tag == msg("tui_deps_tag_aur")) else "$nyx-dim")])
        return Content.assemble(*parts)

    def _update_deps_head(self) -> None:
        head = self.query_one("#sys-deps-head", Static)
        selected = sum(1 for _n, inst, c, _g, _t in self._deps_entries if not inst and c)
        missing = sum(1 for _n, inst, _c, _g, _t in self._deps_entries if not inst)
        head.update(msg("tui_deps_all_ok") if missing == 0 else msg("tui_deps_meta", missing, selected))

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
        headers: List[int] = []
        spacers: List[int] = []
        row_map: List[Optional[int]] = []
        for group_key, title_key in (("shell", "tui_deps_sec_shell"), ("core", "tui_deps_sec_core")):
            g_indices = [i for i, e in enumerate(self._deps_entries) if e[3] == group_key]
            if not g_indices:
                continue
            if rows:
                spacers.append(len(rows))
                rows.append(Content(""))
                row_map.append(None)
            headers.append(len(rows))
            rows.append(Content.styled(msg(title_key), "$nyx-dim"))
            row_map.append(None)
            for idx in g_indices:
                rows.append(self._dep_row_content(idx, cw))
                row_map.append(idx)
        self._dep_row_map = row_map
        first_sel = next((r for r, i in enumerate(row_map) if i is not None), 0)
        target = min(cur, len(rows) - 1) if (0 <= cur < len(row_map) and row_map[cur] is not None) else first_sel
        lst.set_items(rows, headers, target, spacers=spacers)
        self._update_deps_head()

    def _install_selected_deps(self) -> None:
        shell_chosen = [n for n, inst, c, g, _t in self._deps_entries if not inst and c and g == "shell"]
        core_chosen = [n for n, inst, c, g, _t in self._deps_entries if not inst and c and g == "core"]
        if self._busy:
            return
        if not shell_chosen and not core_chosen:
            missing = sum(1 for _n, inst, _c, _g, _t in self._deps_entries if not inst)
            self._toast("ok" if missing == 0 else "warn", msg("tui_deps_all_ok" if missing == 0 else "tui_deps_none_selected"))
            return

        def _work() -> None:
            from nyxuri.system.pkg import install_selected_deps
            from nyxuri.tui.flows.core import run_outcome_task

            if shell_chosen:
                run_outcome_task(self.session, msg("tui_deps_sec_shell"), ops.install_shell_packages, shell_chosen, automatic=True)
            if core_chosen:
                run_outcome_task(self.session, msg("tui_step_deps"), install_selected_deps, core_chosen)
            self._deps_loaded = False
            self.post_refresh(lambda: self._ensure_sub_loaded("deps"))

        self.run_bg(_work)

    # --- 3. Packages ----------------------------------------------------------

    def toggle_pkg_mode(self) -> None:
        self._pkg_mode = "installed" if self._pkg_mode == "search" else "search"
        self.query_one("#pkg-tab-search").set_class(self._pkg_mode == "search", "is-active")
        self.query_one("#pkg-tab-installed").set_class(self._pkg_mode == "installed", "is-active")
        inp = self.query_one("#sys-pkg-input", Input)
        if self._pkg_mode == "search":
            self._pkg_filtering_installed = False
            self.query_one("#pkg-search-row").display = True
            inp.placeholder = msg("tui_pkg_search_ph")
            inp.value = self._pkg_query
        else:
            self.query_one("#pkg-search-row").display = self._pkg_filtering_installed
            inp.placeholder = msg("tui_pkg_filter_ph")
            inp.value = self._pkg_installed_filter
        if self._pkg_mode == "installed" and not self._pkg_loaded_installed:
            self._start_load_installed()
        else:
            self._render_pkg_list()

    def is_pkg_filtering(self) -> bool:
        return self._pkg_mode == "installed" and self._pkg_filtering_installed

    def stop_pkg_filter(self) -> None:
        self._pkg_filtering_installed = False
        self._pkg_installed_filter = ""
        inp = self.query_one("#sys-pkg-input", Input)
        inp.value = ""
        self.query_one("#pkg-search-row").display = False
        self._render_pkg_list()
        self.query_one("#sys-pkg-list", SpineList).focus()

    def _start_load_installed(self) -> None:
        self._pkg_loading = True
        self.query_one("#sys-pkg-empty", Static).update(msg("tui_loading_installed"))
        self.query_one("#sys-view-pkg").add_class("is-empty")
        self.run_worker(self._load_installed_worker, thread=True, exit_on_error=False)

    def _load_installed_worker(self) -> None:
        from nyxuri.system import pkg
        from nyxuri.tui.flows.core import _captured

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
        if self._pkg_loading:
            return
        if not query:
            self._toast("warn", msg("tui_pkg_empty_query"))
            return
        self._pkg_query = query
        self._pkg_loading = True
        self.query_one("#sys-pkg-empty", Static).update(msg("tui_loading_pkg"))
        self.query_one("#sys-view-pkg").add_class("is-empty")
        self.run_worker(lambda: self._search_pkgs_worker(query), thread=True, exit_on_error=False)

    def _search_pkgs_worker(self, query: str) -> None:
        from nyxuri.system import pkg
        from nyxuri.tui.flows.core import _captured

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
            needle = self._pkg_installed_filter.strip().casefold()
            self._pkg_visible_installed = [
                n for n in self._pkg_installed_names if not needle or needle in n.casefold()
            ]
            if not self._pkg_visible_installed:
                empty.update(msg("tui_pkg_none_filtered") if needle else msg("tui_pkg_none"))
                view.add_class("is-empty")
                lst.set_items([], (), None)
                count_w.update("")
                return
            view.remove_class("is-empty")
            rows = [Content(truncate_display(name, cw)) for name in self._pkg_visible_installed]
            lst.set_items(rows, (), 0)
            count_w.update(msg("tui_pkg_count_meta", len(self._pkg_visible_installed)))

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id == "sys-pkg-input" and self._pkg_mode == "installed":
            self._pkg_installed_filter = event.value
            self._render_pkg_list()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "sys-pkg-input":
            if self._pkg_mode == "installed":
                self.query_one("#sys-pkg-list", SpineList).focus()
            else:
                self._search_pkgs(event.value)

    def on_click(self, event: Any) -> None:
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
        if self._pkg_mode == "installed" and 0 <= idx < len(self._pkg_visible_installed):
            return "installed", self._pkg_visible_installed[idx]
        return None

    def pkg_info(self) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        _, name = target

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flows.core import _call_with_hold

            self.session.run_task(
                msg("tui_pkg_info_step", name),
                lambda task: _call_with_hold(self.session, task, pkg.main, ["info", name]),
                hold_on_output=True,
            )

        self.run_bg(_work)

    def pkg_upgrade(self) -> None:
        if self._busy:
            return

        def _work() -> None:
            from nyxuri.tui.flows.ops import _pkg_upgrade

            _pkg_upgrade(self.session)

        self.run_bg(_work)

    def pkg_activate(self, _idx: Optional[int] = None) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        src, name = target

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flows.core import run_outcome_task
            from nyxuri.tui.flows.ops import _pkg_run
            from nyxuri.tui.record import is_ok

            if src == "installed":
                if self.session.confirm(
                    [msg("tui_pkg_remove_body", name)],
                    [msg("tui_choice_cancel"), msg("tui_pkg_remove")],
                    default=0,
                ) != 1:
                    return
                res = run_outcome_task(self.session, msg("tui_pkg_remove_step", name), _pkg_run, "remove", [name])
                if is_ok(res):
                    self._pkg_installed_names = [n for n in self._pkg_installed_names if n != name]
                    self.post_refresh(self._render_pkg_list)
            else:
                manager = pkg.preferred_manager()
                if src == "aur" and manager == "pacman":
                    if self.on_status:
                        self.app.call_from_thread(self.on_status, "warn", msg("tui_pkg_no_aur"))
                    return
                run_outcome_task(
                    self.session,
                    msg("tui_pkg_install_step", name),
                    pkg.install,
                    [name],
                    source=src,
                    manager=manager,
                )

        self.run_bg(_work)
