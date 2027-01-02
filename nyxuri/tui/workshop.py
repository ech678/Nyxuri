"""Plugin workshop: dual vertical-spine list + live inspector + inline filter."""

from typing import Any, Callable, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import Input, Static

from nyxuri.deploy import catalog
from nyxuri.system.compositors import COMPOSITORS, ordered_compositors
from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.repos_ui import (
    browse_row_content,
    is_entry_installed,
    load_browse_snapshot,
    load_installed_sources,
    load_repos_snapshot,
    localized_desc,
    repo_row_content,
)
from nyxuri.tui.theme import GLYPH_OFF, GLYPH_ON, PLUGINS_LEFT_W
from nyxuri.tui.widgets import FilterStrip, SpineList

from nyxuri.tui.workshop_actions import PluginsActionsMixin
from nyxuri.tui.workshop_detail import PluginsDetailMixin
from nyxuri.tui.workshop_model import PLUGIN_TABS, DetailInfo, detail_info, snapshot


class PluginsPane(PluginsDetailMixin, PluginsActionsMixin, Vertical):
    """Embeddable grouped pure-spine plugin workshop."""

    def __init__(
        self,
        *,
        focus: Optional[str] = None,
        cache: Optional[dict] = None,
        initial_tab: str = "all",
        on_action: Optional[Callable[[str, Any], None]] = None,
        on_open_forms: Optional[Callable[[str], None]] = None,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_busy: Optional[Callable[[str], None]] = None,
        on_clear_busy: Optional[Callable[[], None]] = None,
        on_hint: Optional[Callable[[str], None]] = None,
        **kwargs: Any,
    ) -> None:
        super().__init__(**kwargs)
        self.cache = cache if cache is not None else {}
        self.on_action = on_action
        self.on_open_forms = on_open_forms
        self.on_status = on_status
        self.on_busy = on_busy
        self.on_clear_busy = on_clear_busy
        self.on_hint = on_hint
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins: Dict[str, str] = self._load_origins(self.ids)
        self._residues: set[str] = self._load_residues(self.ids)
        self._sources: Dict[str, Dict[str, Any]] = load_installed_sources()
        self._updates: Dict[str, Dict[str, Any]] = dict(self.cache.get("updates") or {})
        self.audit: Dict[str, str] = dict(self.cache.get("audit") or {})
        raw_details = self.cache.get("details") or {}
        self.details: Dict[str, DetailInfo] = {
            k: v for k, v in raw_details.items() if isinstance(v, DetailInfo)
        }
        self._repos: List[Dict[str, Any]] = []
        self._official_available = False
        self._catalog_entries: List[Dict[str, Any]] = []
        self._has_audit = "audit" in self.cache
        self._audit_revision = 0
        self._active_tab = initial_tab if initial_tab in PLUGIN_TABS else "all"
        self._filtering = False
        self._filter_query = ""
        self._visible_ids: List[str] = []
        self._row_uids: List[Optional[str]] = []
        self._browse_entries: List[Dict[str, Any]] = []
        self._repo_items: List[Dict[str, Any]] = []
        self._forms_ok: Dict[str, bool] = {}
        ordered = self._grouped_ids(self.ids)
        self._focus_uid: Optional[str] = focus if focus in self.ids else (ordered[0] if ordered else None)
        self._focus_browse_id: Optional[str] = None
        self._focus_repo_slug: Optional[str] = None
        self._busy = False
        self._warn_text = ""
        self._refresh_repo_data()

    def _grouped_ids(self, ids: List[str]) -> List[str]:
        comp_order = {c.id: idx for idx, c in enumerate(ordered_compositors())}
        compositors = sorted(
            (u for u in ids if u in comp_order or (u in COMPOSITORS and not self._is_shell(u))),
            key=lambda u: (comp_order.get(u, 99), u),
        )
        comp_set = set(compositors)
        residues = [u for u in ids if u in self._residues and u not in comp_set]
        residue_set = set(residues)
        apps = [u for u in ids if not self._is_shell(u) and self.origins.get(u) != "third-party" and u not in comp_set and u not in residue_set]
        shell = [u for u in ids if self._is_shell(u) and u not in residue_set]
        third = [u for u in ids if self.origins.get(u) == "third-party" and u not in residue_set]
        return compositors + apps + shell + third + residues

    @staticmethod
    def _load_origins(ids: List[str]) -> Dict[str, str]:
        known = set(catalog.plugin_ids())
        return {uid: catalog.plugin_origin(uid) if uid in known else "" for uid in ids}

    @staticmethod
    def _load_residues(ids: List[str]) -> set[str]:
        known = set(catalog.plugin_ids())
        return {uid for uid in ids if uid not in known}

    def _is_shell(self, uid: str) -> bool:
        return self.origins.get(uid) == "shell" or uid.startswith("shell.")

    def _list_content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w >= 88:
                return PLUGINS_LEFT_W - 2
            pad = 2 if w < 60 else 4
            return max(28, min(92, w - pad) - 2)
        return PLUGINS_LEFT_W - 2

    def _refresh_repo_data(self) -> None:
        self._repos, self._official_available = load_repos_snapshot()
        if any(r.get("enabled") for r in self._repos):
            cat = load_browse_snapshot("")
            self._catalog_entries = list(cat.get("entries") or [])
        else:
            self._catalog_entries = []

    def _is_installed_tab(self) -> bool:
        return self._active_tab in ("all", "enabled", "attention")

    def _counts(self) -> Tuple[int, int, int, int, int]:
        total = len(self.ids)
        enabled = sum(1 for u in self.ids if (self.recs.get(u) or {}).get("state") == "enabled")
        attention = sum(1 for u in self.ids if self.audit.get(u) in ("Drifted", "Ghost"))
        browse_n = len(self._catalog_entries)
        repos_n = len(self._repos)
        return total, enabled, attention, browse_n, repos_n

    def _filter_items(self) -> List[Tuple[str, str, int]]:
        total, enabled, attention, browse_n, repos_n = self._counts()
        return [
            ("all", msg("tui_flt_all"), total),
            ("enabled", msg("tui_flt_on"), enabled),
            ("attention", msg("tui_flt_attention"), attention),
            ("browse", msg("tui_flt_browse"), browse_n),
            ("repos", msg("tui_flt_repos"), repos_n),
        ]

    def _filtered_ids(self) -> List[str]:
        needle = self._filter_query.strip().casefold()
        out: List[str] = []
        for uid in self.ids:
            if self._active_tab == "enabled":
                if (self.recs.get(uid) or {}).get("state") != "enabled":
                    continue
            elif self._active_tab == "attention":
                if self.audit.get(uid) not in ("Drifted", "Ghost"):
                    continue
            if needle:
                rec = self.recs.get(uid) or {}
                form = (rec.get("form") or "").casefold()
                info = self.details.get(uid)
                blob = info.search_blob if info else uid.casefold()
                if needle not in uid.casefold() and needle not in form and needle not in blob:
                    continue
            out.append(uid)
        return out

    def _row_content(self, uid: str) -> Content:
        rec = self.recs.get(uid) or {}
        on = rec.get("state") == "enabled"
        audit = self.audit.get(uid, "")
        mark_color = "$warning" if (on and audit == "Drifted") else ("$success" if on else "$nyx-dim")
        mark = (GLYPH_ON, mark_color) if on else (GLYPH_OFF, "$nyx-dim")
        raw_name = uid.removeprefix("shell.") if self._is_shell(uid) else uid
        raw_form = (rec.get("form") or "").strip() if on else ""
        show_form = bool(raw_form and raw_form != "default")

        badge: Optional[Tuple[str, str]] = None
        upd = self._updates.get(uid) or {}
        if uid in self._residues:
            badge = (msg("tui_state_residue"), "$warning")
        elif audit == "Drifted":
            badge = (msg("tui_ws_audit_drifted"), "$warning")
        elif audit == "Ghost":
            badge = (msg("tui_ws_audit_ghost"), "$warning")
        elif upd.get("has_update"):
            badge = ("↑", "$accent")

        total_w = self._list_content_width()
        badge_w = display_width(badge[0]) if badge is not None else 0
        right_parts: List[Any] = []
        right_w = 0
        if show_form:
            form_budget = max(5, min(14, total_w - 2 - (badge_w + 2 if badge_w else 0) - 2 - 6))
            form_txt = truncate_display(raw_form, form_budget)
            right_parts.append((form_txt, "$accent"))
            right_w += display_width(form_txt)
        if badge is not None:
            if right_parts:
                right_parts.append("  ")
                right_w += 2
            right_parts.append(badge)
            right_w += badge_w

        if right_parts:
            name_budget = max(6, total_w - 2 - right_w - 2)
            name_str = truncate_display(raw_name, name_budget)
            gap = max(2, total_w - 2 - display_width(name_str) - right_w)
            return Content.assemble(mark, " ", name_str, " " * gap, *right_parts)
        name_str = truncate_display(raw_name, max(8, total_w - 2))
        return Content.assemble(mark, " ", name_str)

    def compose(self) -> ComposeResult:
        yield Static("", classes="optical-top")
        with Vertical(id="plugins-wrap", classes="pane-frame"):
            yield FilterStrip(self._filter_items(), self._active_tab, id="plugins-filter")
            with Horizontal(classes="split-panes", id="plugins-split"):
                with Vertical(classes="left-pane", id="plugins-left"):
                    yield SpineList([], dim_on_blur=False, inspect_on_click=True, id="plugins-list")
                    yield Static(msg("tui_ws_empty"), id="plugins-empty", markup=False)
                    yield Static("", id="plugins-compact-detail", markup=False)
                    with Horizontal(id="filter-row"):
                        yield Static("/ ", classes="input-prefix")
                        yield Input("", placeholder=msg("tui_filter_placeholder"), compact=True, id="filter-input")
                with Vertical(classes="right-pane", id="plugins-inspector"):
                    with Vertical(id="plugins-inspector-body"):
                        with Horizontal(classes="insp-title-row"):
                            yield Static("", id="insp-title", classes="insp-title", markup=False)
                            yield Static("", id="insp-badge", classes="insp-badge")
                        yield Static("", id="insp-summary", classes="insp-summary", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-path"):
                            yield Static(msg("tui_insp_path"), classes="insp-key", markup=False)
                            yield Static("", id="insp-path", classes="insp-val", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-form"):
                            yield Static(msg("tui_insp_form"), classes="insp-key", markup=False)
                            yield Static("", id="insp-form", classes="insp-val", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-pkg"):
                            yield Static(msg("tui_insp_pkg"), classes="insp-key", markup=False)
                            yield Static("", id="insp-pkg", classes="insp-val-dim", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-dep"):
                            yield Static(msg("tui_insp_dep"), classes="insp-key", markup=False)
                            yield Static("", id="insp-dep", classes="insp-val-dim", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-origin"):
                            yield Static(msg("tui_insp_origin"), id="insp-key-origin", classes="insp-key", markup=False)
                            yield Static("", id="insp-origin", classes="insp-val-dim", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-extra"):
                            yield Static("", id="insp-key-extra", classes="insp-key", markup=False)
                            yield Static("", id="insp-extra", classes="insp-val-dim", markup=False)
                        with Horizontal(classes="insp-row", id="insp-row-state"):
                            yield Static(msg("tui_insp_state"), id="insp-key-state", classes="insp-key", markup=False)
                            yield Static("", id="insp-state", classes="insp-val", markup=False)
        yield Static("", classes="optical-bottom")

    def on_mount(self) -> None:
        self._populate_list(self._focus_uid)
        if not self._has_audit:
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def on_resize(self) -> None:
        if not self.is_mounted:
            return
        lst = self.query_one("#plugins-list", SpineList)
        w = self._list_content_width()
        if self._active_tab == "browse":
            for idx, entry in enumerate(self._browse_entries):
                lst.set_row(idx, browse_row_content(entry, w, installed=is_entry_installed(entry, self._sources)))
        elif self._active_tab == "repos":
            for idx, repo in enumerate(self._repo_items):
                lst.set_row(idx, repo_row_content(repo, w))
        elif self._row_uids:
            for idx, uid in enumerate(self._row_uids):
                if uid is not None:
                    lst.set_row(idx, self._row_content(uid))
        self._emit_hint()

    def focus_tab(self, tab: str) -> None:
        if tab in PLUGIN_TABS:
            self._active_tab = tab
            self._filter_query = ""
            if self.is_mounted:
                self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), tab)
                self._populate_list(self._focus_uid)

    def focus_primary(self, target_uid: Optional[str] = None) -> None:
        if target_uid and target_uid in self.ids:
            self._active_tab = "all"
            self._filter_query = ""
            self._focus_uid = target_uid
            self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), "all")
            self._populate_list(target_uid)
        if self.is_mounted:
            self.query_one("#plugins-list", SpineList).focus()
            self._emit_hint()

    def _filtered_browse_entries(self) -> List[Dict[str, Any]]:
        needle = self._filter_query.strip().casefold()
        if not needle:
            return list(self._catalog_entries)
        out: List[Dict[str, Any]] = []
        for entry in self._catalog_entries:
            hay = " ".join((
                str(entry.get("id") or ""),
                str(entry.get("name") or ""),
                localized_desc(entry.get("description")),
                str(entry.get("author") or ""),
                str(entry.get("category") or ""),
                " ".join(entry.get("tags") or []),
                str(entry.get("repo_slug") or ""),
            )).casefold()
            if needle in hay:
                out.append(entry)
        return out

    def _filtered_repos(self) -> List[Dict[str, Any]]:
        needle = self._filter_query.strip().casefold()
        if not needle:
            return list(self._repos)
        return [
            r for r in self._repos
            if needle in " ".join((str(r.get("slug") or ""), str(r.get("name") or ""), str(r.get("url") or ""))).casefold()
        ]

    def _populate_browse(self) -> None:
        self._row_uids = []
        self._repo_items = []
        self._browse_entries = self._filtered_browse_entries()
        left = self.query_one("#plugins-left")
        empty_w = self.query_one("#plugins-empty", Static)
        lst = self.query_one("#plugins-list", SpineList)
        has_enabled_repo = any(r.get("enabled") for r in self._repos)
        if not self._browse_entries:
            empty_w.update(msg("tui_browse_no_repos") if not has_enabled_repo else msg("tui_browse_empty"))
            left.add_class("ws-empty")
            lst.set_items([], (), None)
            self._update_browse_detail(None)
            return

        w = self._list_content_width()
        rows = [
            browse_row_content(e, w, installed=is_entry_installed(e, self._sources))
            for e in self._browse_entries
        ]
        target_idx = 0
        if self._focus_browse_id:
            for idx, e in enumerate(self._browse_entries):
                if e.get("id") == self._focus_browse_id:
                    target_idx = idx
                    break
        left.remove_class("ws-empty")
        lst.set_items(rows, (), target_idx)
        chosen = self._browse_entries[target_idx]
        self._focus_browse_id = chosen.get("id")
        self._update_browse_detail(chosen)

    def _populate_repos(self) -> None:
        self._row_uids = []
        self._browse_entries = []
        self._repo_items = self._filtered_repos()
        left = self.query_one("#plugins-left")
        empty_w = self.query_one("#plugins-empty", Static)
        lst = self.query_one("#plugins-list", SpineList)
        if not self._repo_items:
            empty_w.update(msg("tui_repo_empty"))
            left.add_class("ws-empty")
            lst.set_items([], (), None)
            self._update_repo_detail(None)
            return

        w = self._list_content_width()
        rows = [repo_row_content(r, w) for r in self._repo_items]
        target_idx = 0
        if self._focus_repo_slug:
            for idx, r in enumerate(self._repo_items):
                if r.get("slug") == self._focus_repo_slug:
                    target_idx = idx
                    break
        left.remove_class("ws-empty")
        lst.set_items(rows, (), target_idx)
        chosen = self._repo_items[target_idx]
        self._focus_repo_slug = chosen.get("slug")
        self._update_repo_detail(chosen)

    def _populate_list(self, focus_uid: Optional[str] = None) -> None:
        if self._active_tab == "browse":
            self._populate_browse()
            return
        if self._active_tab == "repos":
            self._populate_repos()
            return

        self._browse_entries = []
        self._repo_items = []
        filtered = self._filtered_ids()
        if self._active_tab == "attention" and not self._filter_query.strip():
            self.query_one("#plugins-empty", Static).update(msg("tui_attention_empty"))
        else:
            self.query_one("#plugins-empty", Static).update(msg("tui_ws_empty"))
        comp_order = {c.id: idx for idx, c in enumerate(ordered_compositors())}
        compositors = sorted(
            (u for u in filtered if u in comp_order or (u in COMPOSITORS and not self._is_shell(u))),
            key=lambda u: (comp_order.get(u, 99), u),
        )
        comp_set = set(compositors)
        residues = [u for u in filtered if u in self._residues and u not in comp_set]
        residue_set = set(residues)
        apps = [u for u in filtered if not self._is_shell(u) and self.origins.get(u) != "third-party" and u not in comp_set and u not in residue_set]
        shell = [u for u in filtered if self._is_shell(u) and u not in residue_set]
        third = [u for u in filtered if self.origins.get(u) == "third-party" and u not in residue_set]
        self._visible_ids = compositors + apps + shell + third + residues

        left = self.query_one("#plugins-left")
        lst = self.query_one("#plugins-list", SpineList)
        if not self._visible_ids:
            self._row_uids = []
            left.add_class("ws-empty")
            lst.set_items([], (), None)
            self._update_detail(None)
            return

        rows: List[Content] = []
        headers: List[int] = []
        spacers: List[int] = []
        row_uids: List[Optional[str]] = []
        for title, group in (
            (msg("tui_ws_group_compositors"), compositors),
            (msg("tui_ws_group_apps"), apps),
            (msg("tui_ws_origin_shell"), shell),
            (msg("tui_ws_origin_third_party"), third),
            (msg("tui_ws_group_residues"), residues),
        ):
            if not group:
                continue
            if rows:
                spacers.append(len(rows))
                rows.append(Content(""))
                row_uids.append(None)
            headers.append(len(rows))
            rows.append(Content.styled(title, "$nyx-dim"))
            row_uids.append(None)
            for uid in group:
                rows.append(self._row_content(uid))
                row_uids.append(uid)

        self._row_uids = row_uids
        left.remove_class("ws-empty")
        target = focus_uid if focus_uid in self._visible_ids else self._visible_ids[0]
        target_row = self._row_uids.index(target)
        lst.set_items(rows, headers, target_row, spacers=spacers)
        self._focus_uid = target
        self._update_detail(target)


    def _load_async(self) -> None:
        from nyxuri.deploy import engine

        revision = self._audit_revision
        if self._has_audit:
            audit = dict(self.audit)
        else:
            try:
                audit = engine.audit_plugins()
            except (OSError, ValueError, KeyError, TypeError, RuntimeError):
                audit = {}
        try:
            self.app.call_from_thread(self._apply_loaded, audit, revision)
        except RuntimeError:
            pass

    def _apply_loaded(self, audit: Dict[str, str], revision: int) -> None:
        if not self.is_attached or revision != self._audit_revision:
            return
        if self.on_clear_busy is not None:
            self.on_clear_busy()
        if self._has_audit and self.audit != audit:
            return
        self.audit = audit
        self._has_audit = True
        self.cache["audit"] = dict(audit)
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        if self._active_tab == "attention":
            self._populate_list(self._focus_uid)
        else:
            lst = self.query_one("#plugins-list", SpineList)
            for idx, uid in enumerate(self._row_uids):
                if uid is not None:
                    lst.set_row(idx, self._row_content(uid))
            self._update_detail(self._selected_uid())

    def reload_in_place(self, focus_uid: Optional[str] = None, *, re_audit: bool = True) -> None:
        self._busy = False
        self._warn_text = ""
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins = self._load_origins(self.ids)
        self._residues = self._load_residues(self.ids)
        self._sources = load_installed_sources()
        self._updates = dict(self.cache.get("updates") or {})
        self._refresh_repo_data()
        self._forms_ok.clear()
        if re_audit:
            self._audit_revision += 1
            self._has_audit = False
            self.cache.pop("audit", None)
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self._populate_list(focus_uid or self._focus_uid)
        if self.is_attached:
            self.query_one("#plugins-list", SpineList).focus()
        if re_audit and self._is_installed_tab():
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def _selected_uid(self) -> Optional[str]:
        if not self._is_installed_tab() or not self._row_uids:
            return None
        row_idx = self.query_one("#plugins-list", SpineList).highlighted
        if row_idx is not None and 0 <= row_idx < len(self._row_uids):
            return self._row_uids[row_idx]
        return None

    def _selected_entry(self) -> Optional[Dict[str, Any]]:
        if self._active_tab != "browse" or not self._browse_entries:
            return None
        row_idx = self.query_one("#plugins-list", SpineList).highlighted
        if row_idx is not None and 0 <= row_idx < len(self._browse_entries):
            return self._browse_entries[row_idx]
        return None

    def _selected_repo(self) -> Optional[Dict[str, Any]]:
        if self._active_tab != "repos" or not self._repo_items:
            return None
        row_idx = self.query_one("#plugins-list", SpineList).highlighted
        if row_idx is not None and 0 <= row_idx < len(self._repo_items):
            return self._repo_items[row_idx]
        return None

    def is_filtering(self) -> bool:
        return self._filtering

    def start_filter(self) -> None:
        if self._filtering:
            return
        self._filtering = True
        self.query_one("#plugins-left").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = self._filter_query
        inp.focus()

    def stop_filter(self) -> None:
        self._filtering = False
        self._filter_query = ""
        self.query_one("#plugins-left").remove_class("filtering")
        self._populate_list(self._focus_uid)
        self.query_one("#plugins-list", SpineList).focus()

