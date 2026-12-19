"""Plugin workshop: dual vertical-spine list + live inspector + inline filter."""

from dataclasses import dataclass
from typing import Any, Callable, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, pad_display, truncate_display
from nyxuri.tui.app import CANCEL, KeymapScreen, make_hint
from nyxuri.tui.repos_ui import (
    browse_row_content,
    format_origin_text,
    format_timestamp,
    is_entry_installed,
    load_browse_snapshot,
    load_installed_sources,
    load_repos_snapshot,
    localized_desc,
    repo_row_content,
)
from nyxuri.tui.widgets import FilterStrip, SpineList

PLUGIN_TABS = ("all", "enabled", "attention", "browse", "repos")

W_STATE = 2
W_PLUGIN = 20
W_FORM = 12


@dataclass(frozen=True)
class DetailInfo:
    uid: str
    origin: str
    summary: str
    path: str
    form_count: int
    packages: str
    depends: str
    privilege: bool
    audit: str
    search_blob: str
    forms: Tuple[str, ...] = ()


def snapshot(with_audit: bool = True) -> Tuple[List[str], Dict[str, dict], Dict[str, str]]:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store

    recs = store.all_plugins()
    ids = sorted(set(catalog.plugin_ids()) | set(recs))
    if not with_audit:
        return ids, recs, {}
    try:
        audit = engine.audit_plugins()
    except Exception:
        audit = {}
    return ids, recs, audit


def _origin_label(origin: str) -> Tuple[str, str]:
    if origin == "shell":
        return msg("tui_ws_origin_shell"), "$nyx-dim"
    if origin == "third-party":
        return msg("tui_ws_origin_third_party"), "$accent"
    if origin == "official":
        return msg("tui_ws_origin_official"), "$nyx-dim"
    return "—", "$nyx-dim"


def _audit_cell(audit: str) -> Content:
    if not audit or audit == "Synced":
        return Content("")
    if audit == "Ghost":
        return Content.styled(f"! {msg('tui_ws_audit_ghost')}", "$warning")
    return Content.styled(f"! {msg('tui_ws_audit_drifted')}", "$warning")


def _state_cell(on: bool, focused: bool = False) -> Content:
    mark = ("◉", "$success") if on else ("◯", "$nyx-dim")
    return Content.assemble(("│ ", "$accent" if focused else "$nyx-dim"), mark)


def _plugin_cell(uid: str, focused: bool = False) -> Content:
    text = truncate_display(uid, W_PLUGIN)
    return Content.styled(text, "$foreground bold") if focused else Content(text)


def row_cells(uid: str, rec: dict, audit: str, origin: str = "", focused: bool = False) -> tuple:
    """Build compact styled cells for a plugin row (no repeated off/official noise)."""
    on = rec.get("state") == "enabled"
    state_cell = _state_cell(on, focused=focused)
    plugin_cell = _plugin_cell(uid, focused=focused)
    form_raw = truncate_display(rec.get("form") or "default", W_FORM) if on else ""
    form_cell = Content.styled(form_raw, "$nyx-dim" if form_raw == "default" else "$accent") if form_raw else Content("")
    audit_cell = _audit_cell(audit)
    origin_text, origin_style = _origin_label(origin) if origin == "third-party" else ("", "$nyx-dim")
    origin_cell = Content.styled(origin_text, origin_style) if origin_text else Content("")
    return state_cell, plugin_cell, form_cell, audit_cell, origin_cell


def row(uid: str, rec: dict, audit: str) -> Content:
    """Compact single-line summary for a plugin (used by helpers/tests)."""
    on = rec.get("state") == "enabled"
    mark = ("◉ ", "$success") if on else ("◯ ", "$nyx-dim")
    form = truncate_display(rec.get("form") or "", 14) if on else ""
    parts: List[Any] = [mark, pad_display(truncate_display(uid, 18), 18)]
    if form:
        parts.extend(["  ", (pad_display(form, 14), "$nyx-dim" if form == "default" else "$accent")])
    if audit == "Drifted":
        parts.extend(["  ", (f"! {msg('tui_ws_audit_drifted')}", "$warning")])
    elif audit == "Ghost":
        parts.extend(["  ", (f"! {msg('tui_ws_audit_ghost')}", "$warning")])
    return Content.assemble(*parts)


def detail_info(uid: str, known_ids: Optional[set] = None, audit: str = "") -> DetailInfo:
    from nyxuri.deploy import catalog, forms
    from nyxuri.system.env import get_env

    summary = ""
    path = ""
    form_names: Tuple[str, ...] = ()
    form_count = 0
    packages = ""
    depends = ""
    privilege = False
    search_bits = [uid]

    ids = known_ids if known_ids is not None else set(catalog.plugin_ids())
    origin = catalog.plugin_origin(uid) if uid in ids else ""
    if origin:
        o_text, _ = _origin_label(origin)
        search_bits.append(o_text)

    if uid in ids:
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            m = None
        if m is not None:
            if m.label and m.label != uid:
                search_bits.append(m.label)
            if m.category:
                search_bits.append(m.category)
            try:
                form_names = tuple(name for name, _, _ in forms.collect_forms(uid))
                form_count = len(form_names)
            except Exception:
                form_names = ()
                form_count = 0
            summary = m.summary() or ""
            if summary:
                search_bits.append(summary)
            if m.runtime:
                path = msg("tui_ws_detail_runtime")
            else:
                conf = get_env().config_dir
                home = get_env().home
                dest = str(conf / (m.target or uid))
                path = "~" + dest[len(str(home)):] if dest.startswith(str(home)) else dest
            pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
            packages = ", ".join(pkgs)
            depends = ", ".join(m.dependencies)
            privilege = bool(m.requires_root or m.system_paths)

    return DetailInfo(
        uid=uid,
        origin=origin,
        summary=summary,
        path=path,
        form_count=form_count,
        packages=packages,
        depends=depends,
        privilege=privilege,
        audit=audit,
        search_blob=" ".join(search_bits).casefold(),
        forms=form_names,
    )


def detail(uid: str, known_ids: Optional[set] = None) -> str:
    info = detail_info(uid, known_ids)
    bits = [info.uid, info.path, info.packages, info.depends]
    return "   ".join(b for b in bits if b)


def build_detail_cache(ids: List[str]) -> Dict[str, DetailInfo]:
    from nyxuri.deploy import catalog

    known = set(catalog.plugin_ids())
    return {uid: detail_info(uid, known) for uid in ids}


class PluginsPane(Vertical):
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
        on_hint: Optional[Callable[[str], None]] = None,
        **kwargs,
    ):
        super().__init__(**kwargs)
        self.cache = cache if cache is not None else {}
        self.on_action = on_action
        self.on_open_forms = on_open_forms
        self.on_status = on_status
        self.on_busy = on_busy
        self.on_hint = on_hint
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins: Dict[str, str] = self._load_origins(self.ids)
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
        self._active_tab = initial_tab if initial_tab in PLUGIN_TABS else "all"
        self._filtering = False
        self._filter_query = ""
        self._visible_ids: List[str] = []
        self._row_uids: List[Optional[str]] = []
        self._browse_entries: List[Dict[str, Any]] = []
        self._repo_items: List[Dict[str, Any]] = []
        self._forms_ok: Dict[str, bool] = {}
        self._focus_uid: Optional[str] = focus if focus in self.ids else (self.ids[0] if self.ids else None)
        self._focus_browse_id: Optional[str] = None
        self._focus_repo_slug: Optional[str] = None
        self._busy = False
        self._warn_text = ""
        self._refresh_repo_data()

    @staticmethod
    def _load_origins(ids: List[str]) -> Dict[str, str]:
        from nyxuri.deploy import catalog

        known = set(catalog.plugin_ids())
        return {uid: catalog.plugin_origin(uid) if uid in known else "" for uid in ids}

    def _is_shell(self, uid: str) -> bool:
        return self.origins.get(uid) == "shell" or uid.startswith("shell.")

    def _list_content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w >= 88:
                return 42
            pad = 2 if w < 60 else 4
            return max(28, min(92, w - pad) - 2)
        return 42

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
        mark = ("◉", "$success") if on else ("◯", "$nyx-dim")
        raw_name = uid.removeprefix("shell.") if self._is_shell(uid) else uid
        raw_form = (rec.get("form") or "").strip() if on else ""
        show_form = bool(raw_form and raw_form != "default")

        badge: Optional[Tuple[str, str]] = None
        upd = self._updates.get(uid) or {}
        if audit == "Drifted":
            badge = (f"! {msg('tui_ws_audit_drifted')}", "$warning")
        elif audit == "Ghost":
            badge = (f"! {msg('tui_ws_audit_ghost')}", "$warning")
        elif upd.get("has_update"):
            badge = ("↑", "$accent")

        total_w = self._list_content_width()
        right_parts: List[Any] = []
        right_w = 0
        if show_form:
            form_txt = truncate_display(raw_form, 14)
            right_parts.append((form_txt, "$accent"))
            right_w += display_width(form_txt)
        if badge is not None:
            if right_parts:
                right_parts.append("  ")
                right_w += 2
            right_parts.append(badge)
            right_w += display_width(badge[0])

        if right_parts:
            name_budget = max(8, total_w - 2 - right_w - 2)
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
                    yield SpineList([], dim_on_blur=False, id="plugins-list")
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
        self.query_one("#plugins-empty", Static).update(msg("tui_ws_empty"))
        filtered = self._filtered_ids()
        apps = [u for u in filtered if not self._is_shell(u) and self.origins.get(u) != "third-party"]
        shell = [u for u in filtered if self._is_shell(u)]
        third = [u for u in filtered if self.origins.get(u) == "third-party"]
        self._visible_ids = apps + shell + third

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
            (msg("tui_ws_group_apps"), apps),
            (msg("tui_ws_origin_shell"), shell),
            (msg("tui_ws_origin_third_party"), third),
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

    def _get_detail_info(self, uid: str) -> DetailInfo:
        audit = self.audit.get(uid, "")
        cached = self.details.get(uid)
        if cached is None or cached.audit != audit:
            cached = detail_info(uid, audit=audit)
            self.details[uid] = cached
            self.cache.setdefault("details", {})[uid] = cached
        return cached

    def _can_use_forms(self, uid: str) -> bool:
        if uid not in self._forms_ok:
            self._forms_ok[uid] = self._supports_forms(uid)
        return self._forms_ok[uid]

    def footer_hint(self) -> str:
        if not self.is_mounted:
            return msg("tui_foot_plugins")
        narrow = bool(self.is_attached and self.app.size.width and self.app.size.width < 60)
        if self._active_tab == "browse":
            entry = self._selected_entry()
            if narrow:
                return f"space {msg('tui_ws_act_install')}   ?" if entry else msg("tui_foot_browse")
            parts: List[str] = []
            if entry and entry.get("compatible", True) and not is_entry_installed(entry, self._sources):
                parts.append(f"space {msg('tui_ws_act_install')}")
            if self._official_available:
                parts.append(f"o {msg('tui_ws_act_restore_official')}")
            parts.append(msg("tui_foot_browse"))
            return "   ".join(parts)
        if self._active_tab == "repos":
            repo = self._selected_repo()
            if narrow:
                return f"a {msg('tui_ws_act_install')}   ?" if not repo else f"space {msg('tui_ws_act_off' if repo.get('enabled') else 'tui_ws_act_on')}   ?"
            if not repo:
                parts = [f"a {msg('tui_ws_act_install')}"]
                if self._official_available:
                    parts.append(f"o {msg('tui_ws_act_restore_official')}")
                parts.append("?")
                return "   ".join(parts)
            parts = [msg("tui_foot_repos")]
            if self._official_available:
                parts.insert(0, f"o {msg('tui_ws_act_restore_official')}")
            return "   ".join(parts)

        uid = self._selected_uid()
        if not uid:
            return msg("tui_foot_plugins")
        rec = self.recs.get(uid) or {}
        on = rec.get("state") == "enabled"
        toggle_verb = msg("tui_ws_act_off" if on else "tui_ws_act_on")
        if narrow:
            return f"space {toggle_verb}   ?"
        parts = [f"space {toggle_verb}"]
        if self._can_use_forms(uid):
            parts.append(f"u {msg('tui_bind_form')}")
        parts.append(f"d {msg('tui_bind_info')}")
        if self.origins.get(uid) == "third-party":
            parts.append(f"U {msg('tui_ws_act_update')}")
            parts.append(f"x {msg('tui_ws_act_remove')}")
        if any(o == "third-party" for o in self.origins.values()):
            parts.append(f"c {msg('tui_ws_act_check')}")
        parts.append(msg("tui_foot_plugins"))
        return "   ".join(parts)

    def _emit_hint(self) -> None:
        if self.on_hint is not None:
            self.on_hint(self.footer_hint())

    def _set_insp_row(self, row_id: str, val_id: str, val: Any, show: bool, *, key_id: Optional[str] = None, key_text: str = "") -> None:
        self.query_one(f"#{row_id}").display = show
        if key_id and key_text:
            self.query_one(f"#{key_id}", Static).update(key_text)
        if show:
            self.query_one(f"#{val_id}", Static).update(val)

    def _hide_all_insp_rows(self) -> None:
        for rid in (
            "insp-row-path", "insp-row-form", "insp-row-pkg",
            "insp-row-dep", "insp-row-origin", "insp-row-extra", "insp-row-state",
        ):
            self.query_one(f"#{rid}").display = False

    def _update_browse_detail(self, entry: Optional[Dict[str, Any]]) -> None:
        title_w = self.query_one("#insp-title", Static)
        badge_w = self.query_one("#insp-badge", Static)
        summary_w = self.query_one("#insp-summary", Static)
        compact_w = self.query_one("#plugins-compact-detail", Static)
        self._hide_all_insp_rows()
        if not entry:
            title_w.update("")
            badge_w.update("")
            summary_w.update("")
            summary_w.display = False
            compact_w.update("")
            self._emit_hint()
            return

        pid = str(entry.get("id") or "")
        name = str(entry.get("name") or pid)
        installed = is_entry_installed(entry, self._sources)
        compatible = bool(entry.get("compatible", True))
        title_w.update(name)
        badge_parts: List[Any] = []
        if entry.get("official"):
            badge_parts.extend([(msg("tui_repo_official"), "$accent"), "  "])
        if not compatible:
            badge_parts.append((f"! {msg('tui_browse_incompatible')}", "$warning"))
        elif installed:
            badge_parts.extend([("◉ ", "$success"), (msg("tui_browse_installed"), "$foreground")])
        else:
            badge_parts.extend([("◯ ", "$nyx-dim"), (msg("tui_ws_act_install"), "$nyx-dim")])
        badge_w.update(Content.assemble(*badge_parts))

        desc = localized_desc(entry.get("description"))
        summary_w.update(desc)
        summary_w.display = bool(desc)

        repo_label = str(entry.get("repo_slug") or "")
        url_disp = str(entry.get("url") or "")
        if entry.get("subpath"):
            url_disp = f"{url_disp}#{entry['subpath']}" if url_disp else f"#{entry['subpath']}"
        self._set_insp_row("insp-row-path", "insp-path", repo_label, bool(repo_label))
        self.query_one("#insp-row-path Static.insp-key", Static).update(msg("tui_insp_repo"))
        self._set_insp_row("insp-row-form", "insp-form", str(entry.get("version") or ""), bool(entry.get("version")))
        self.query_one("#insp-row-form Static.insp-key", Static).update(msg("tui_insp_version"))
        self._set_insp_row("insp-row-pkg", "insp-pkg", str(entry.get("author") or ""), bool(entry.get("author")))
        self.query_one("#insp-row-pkg Static.insp-key", Static).update(msg("tui_insp_author"))
        self._set_insp_row("insp-row-dep", "insp-dep", str(entry.get("ref") or ""), bool(entry.get("ref")))
        self.query_one("#insp-row-dep Static.insp-key", Static).update(msg("tui_insp_ref"))
        self._set_insp_row("insp-row-origin", "insp-origin", url_disp, bool(url_disp), key_id="insp-key-origin", key_text=msg("tui_insp_url"))
        if not compatible and entry.get("error"):
            self._set_insp_row(
                "insp-row-state", "insp-state",
                Content.styled(f"! {entry['error']}", "$warning"),
                True, key_id="insp-key-state", key_text=msg("tui_insp_state"),
            )
        elif name != pid:
            self._set_insp_row(
                "insp-row-state", "insp-state",
                Content.styled(pid, "$nyx-dim"),
                True, key_id="insp-key-state", key_text="id",
            )
        compact_bits = [pid]
        if repo_label:
            compact_bits.append(repo_label)
        if installed:
            compact_bits.append(msg("tui_browse_installed"))
        compact_w.update("   ".join(compact_bits))
        self._emit_hint()

    def _update_repo_detail(self, repo: Optional[Dict[str, Any]]) -> None:
        title_w = self.query_one("#insp-title", Static)
        badge_w = self.query_one("#insp-badge", Static)
        summary_w = self.query_one("#insp-summary", Static)
        compact_w = self.query_one("#plugins-compact-detail", Static)
        self._hide_all_insp_rows()
        if not repo:
            title_w.update("")
            badge_w.update("")
            summary_w.update("")
            summary_w.display = False
            compact_w.update("")
            self._emit_hint()
            return

        slug = str(repo.get("slug") or "")
        name = str(repo.get("name") or slug)
        enabled = bool(repo.get("enabled", False))
        title_w.update(name)
        badge_parts: List[Any] = []
        if repo.get("official"):
            badge_parts.extend([(msg("tui_repo_official"), "$accent" if enabled else "$nyx-dim"), "  "])
        badge_parts.append(("◉ ", "$success") if enabled else ("◯ ", "$nyx-dim"))
        badge_parts.append((msg("tui_ws_act_on" if enabled else "tui_ws_act_off"), "$foreground" if enabled else "$nyx-dim"))
        badge_w.update(Content.assemble(*badge_parts))
        summary_w.update("")
        summary_w.display = False

        sync_text = (
            msg("tui_repo_local")
            if repo.get("kind") == "path"
            else (format_timestamp(repo.get("last_pulled", "")) or msg("tui_repo_never_synced"))
        )
        count_text = msg("tui_repo_cached_count", int(repo.get("plugin_count") or 0), int(repo.get("installed_count") or 0))
        self._set_insp_row("insp-row-path", "insp-path", slug, bool(slug))
        self.query_one("#insp-row-path Static.insp-key", Static).update(msg("tui_insp_repo"))
        self._set_insp_row("insp-row-form", "insp-form", str(repo.get("url") or ""), bool(repo.get("url")))
        self.query_one("#insp-row-form Static.insp-key", Static).update(msg("tui_insp_url"))
        self._set_insp_row("insp-row-pkg", "insp-pkg", str(repo.get("ref") or ""), bool(repo.get("ref")))
        self.query_one("#insp-row-pkg Static.insp-key", Static).update(msg("tui_insp_ref"))
        self._set_insp_row("insp-row-dep", "insp-dep", sync_text, True)
        self.query_one("#insp-row-dep Static.insp-key", Static).update(msg("tui_insp_sync"))
        self._set_insp_row("insp-row-origin", "insp-origin", count_text, True, key_id="insp-key-origin", key_text=msg("tui_insp_plugins"))
        compact_w.update(f"{slug}   {sync_text}   {count_text}")
        self._emit_hint()

    def _update_detail(self, uid: Optional[str]) -> None:
        title_w = self.query_one("#insp-title", Static)
        badge_w = self.query_one("#insp-badge", Static)
        summary_w = self.query_one("#insp-summary", Static)
        compact_w = self.query_one("#plugins-compact-detail", Static)
        self._hide_all_insp_rows()
        if not uid:
            title_w.update("")
            badge_w.update("")
            summary_w.update("")
            summary_w.display = False
            compact_w.update("")
            self._emit_hint()
            return

        # Restore installed inspector labels (Browse/Repos reuse these rows)
        self.query_one("#insp-row-path Static.insp-key", Static).update(msg("tui_insp_path"))
        self.query_one("#insp-row-form Static.insp-key", Static).update(msg("tui_insp_form"))
        self.query_one("#insp-row-pkg Static.insp-key", Static).update(msg("tui_insp_pkg"))
        self.query_one("#insp-row-dep Static.insp-key", Static).update(msg("tui_insp_dep"))

        info = self._get_detail_info(uid)
        rec = self.recs.get(uid) or {}
        on = rec.get("state") == "enabled"
        form = rec.get("form") or "default"

        title_w.update(uid)
        badge_parts: List[Any] = []
        if info.origin == "third-party":
            badge_parts.extend([(msg("tui_ws_origin_third_party"), "$accent"), "  "])
        badge_parts.append(("◉ ", "$success") if on else ("◯ ", "$nyx-dim"))
        badge_parts.append((msg("tui_ws_act_on" if on else "tui_ws_act_off"), "$foreground" if on else "$nyx-dim"))
        badge_w.update(Content.assemble(*badge_parts))
        summary_w.update(info.summary)
        summary_w.display = bool(info.summary)

        self._set_insp_row("insp-row-path", "insp-path", info.path, bool(info.path))
        show_form_row = info.form_count > 1 or (on and form != "default")
        if show_form_row:
            names = info.forms if info.forms else (form,)
            f_parts: List[Any] = []
            for i, fname in enumerate(names):
                if i:
                    f_parts.append("  ")
                if fname == form:
                    f_parts.append((fname, "$foreground bold" if on else "$foreground"))
                else:
                    f_parts.append((fname, "$nyx-dim"))
            form_val: Any = Content.assemble(*f_parts)
        else:
            form_val = ""
        self._set_insp_row("insp-row-form", "insp-form", form_val, show_form_row)
        self._set_insp_row("insp-row-pkg", "insp-pkg", info.packages, bool(info.packages))
        self._set_insp_row("insp-row-dep", "insp-dep", info.depends, bool(info.depends))

        origin_text = format_origin_text(self._sources.get(uid) or {}) if info.origin == "third-party" else ""
        self._set_insp_row("insp-row-origin", "insp-origin", origin_text, bool(origin_text), key_id="insp-key-origin", key_text=msg("tui_insp_origin"))

        upd = self._updates.get(uid) or {}
        if upd:
            if upd.get("error"):
                u_val: Any = Content.styled(f"! {upd['error']}", "$warning")
            elif upd.get("local_only"):
                u_val = Content.styled(msg("tui_repo_local_only"), "$nyx-dim")
            elif upd.get("has_update"):
                u_val = Content.styled(msg("tui_update_available_short", len(upd.get("diff_files") or [])), "$accent")
            else:
                u_val = Content.styled(msg("tui_update_status_ok"), "$nyx-dim")
            self._set_insp_row("insp-row-extra", "insp-extra", u_val, True, key_id="insp-key-extra", key_text=msg("tui_insp_update"))

        state_val: Any = ""
        show_state = False
        if self._warn_text:
            state_val = Content.styled(self._warn_text, "$warning")
            show_state = True
        elif info.audit == "Drifted":
            state_val = Content.styled(f"! {msg('tui_ws_detail_drifted')}", "$warning")
            show_state = True
        elif info.audit == "Ghost":
            state_val = Content.styled(f"! {msg('tui_ws_detail_ghost')}", "$warning")
            show_state = True
        elif info.privilege:
            state_val = Content.styled(msg("tui_detail_privilege"), "$nyx-dim")
            show_state = True
        self._set_insp_row("insp-row-state", "insp-state", state_val, show_state, key_id="insp-key-state", key_text=msg("tui_insp_state"))

        compact_bits = [info.path or uid]
        if origin_text:
            compact_bits.append(origin_text)
        elif info.packages:
            compact_bits.append(info.packages)
        if self._warn_text:
            compact_bits.insert(0, self._warn_text)
        elif info.audit == "Drifted":
            compact_bits.insert(0, f"! {msg('tui_ws_audit_drifted')}")
        elif info.audit == "Ghost":
            compact_bits.insert(0, f"! {msg('tui_ws_audit_ghost')}")
        compact_w.update("   ".join(b for b in compact_bits if b))
        self._emit_hint()

    def _load_async(self) -> None:
        from nyxuri.deploy import engine

        try:
            audit = engine.audit_plugins() if not self._has_audit else self.audit
        except Exception:
            audit = {}
        try:
            self.app.call_from_thread(self._apply_loaded, audit)
        except RuntimeError:
            pass

    def _apply_loaded(self, audit: Dict[str, str]) -> None:
        if not self.is_attached:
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
        self._sources = load_installed_sources()
        self._updates = dict(self.cache.get("updates") or {})
        self._refresh_repo_data()
        self._forms_ok.clear()
        if re_audit:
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

    def cycle_tab(self, delta: int) -> None:
        if self._filtering and isinstance(self.screen.focused, Input):
            return
        idx = (PLUGIN_TABS.index(self._active_tab) + delta) % len(PLUGIN_TABS)
        self._active_tab = PLUGIN_TABS[idx]
        self._refresh_repo_data()
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), self._active_tab)
        self._populate_list(self._focus_uid)
        self.query_one("#plugins-list", SpineList).focus()

    def refresh_audit(self) -> None:
        if self._busy:
            return
        if self._active_tab == "browse":
            self._dispatch("repo_refresh_all", "")
            return
        if self._active_tab == "repos":
            repo = self._selected_repo()
            if repo:
                self._dispatch("repo_refresh", repo["slug"])
            else:
                self._dispatch("repo_refresh_all", "")
            return
        self._has_audit = False
        self.cache.pop("audit", None)
        if self.on_busy:
            self.on_busy(msg("tui_auditing"))
        self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def check_updates_inline(self) -> None:
        if self._busy or not self._is_installed_tab():
            return
        self._busy = True
        if self.on_busy:
            self.on_busy(msg("tui_update_check_title"))

        def _work() -> None:
            from nyxuri.deploy import sources as lifecycle

            try:
                rows = lifecycle.check_updates("")
                mapped = {r["id"]: r for r in rows if r.get("id")}
                err = ""
            except Exception as exc:
                mapped = {}
                err = str(exc)
            try:
                self.app.call_from_thread(self._apply_updates, mapped, err)
            except RuntimeError:
                pass

        self.run_worker(_work, thread=True, exit_on_error=False)

    def _apply_updates(self, mapped: Dict[str, Dict[str, Any]], err: str) -> None:
        self._busy = False
        if not self.is_attached:
            return
        if err:
            if self.on_status:
                self.on_status("fail", err)
            return
        self._updates = mapped
        self.cache["updates"] = dict(mapped)
        count = sum(1 for r in mapped.values() if r.get("has_update"))
        lst = self.query_one("#plugins-list", SpineList)
        for idx, uid in enumerate(self._row_uids):
            if uid is not None:
                lst.set_row(idx, self._row_content(uid))
        self._update_detail(self._selected_uid())
        if self.on_status:
            self.on_status(
                "ok",
                msg("tui_update_check_found", count) if count else msg("tui_update_check_none"),
            )

    def _toggle_repo_fast(self, repo: Dict[str, Any]) -> None:
        if self._busy:
            return
        slug = str(repo.get("slug") or "")
        target_enabled = not bool(repo.get("enabled", False))
        self._focus_repo_slug = slug
        self._busy = True
        if self.on_busy:
            self.on_busy(slug)

        def _work() -> None:
            from nyxuri.tui.flow import toggle_repo_inline

            ok, text = toggle_repo_inline(slug, target_enabled)
            try:
                self.app.call_from_thread(self._on_repo_toggled, slug, ok, text)
            except RuntimeError:
                pass

        self.run_worker(_work, thread=True, exit_on_error=False)

    def _on_repo_toggled(self, slug: str, ok: bool, text: str) -> None:
        self._busy = False
        if not self.is_attached:
            return
        self._refresh_repo_data()
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self._populate_repos()
        if self.on_status:
            self.on_status("ok" if ok else "fail", text)

    def on_filter_strip_changed(self, event: FilterStrip.Changed) -> None:
        if event.control is not None and event.control.id != "plugins-filter":
            return
        self._active_tab = event.key
        self._refresh_repo_data()
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), event.key)
        self._populate_list(self._focus_uid)
        if not self._filtering:
            self.query_one("#plugins-list", SpineList).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._filter_query = event.value
        self._populate_list(self._focus_uid)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id != "filter-input":
            return
        self.query_one("#plugins-list", SpineList).focus()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id != "plugins-list":
            return
        self._warn_text = ""
        if self._active_tab == "browse":
            if 0 <= event.option_index < len(self._browse_entries):
                entry = self._browse_entries[event.option_index]
                self._focus_browse_id = entry.get("id")
                self._update_browse_detail(entry)
            return
        if self._active_tab == "repos":
            if 0 <= event.option_index < len(self._repo_items):
                repo = self._repo_items[event.option_index]
                self._focus_repo_slug = repo.get("slug")
                self._update_repo_detail(repo)
            return
        if 0 <= event.option_index < len(self._row_uids):
            uid = self._row_uids[event.option_index]
            if uid is not None:
                self._focus_uid = uid
                self._update_detail(uid)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "plugins-list" or self._busy:
            return
        if self._active_tab == "browse":
            if 0 <= event.option_index < len(self._browse_entries):
                self._activate_browse_entry(self._browse_entries[event.option_index])
            return
        if self._active_tab == "repos":
            if 0 <= event.option_index < len(self._repo_items):
                self._toggle_repo_fast(self._repo_items[event.option_index])
            return
        if 0 <= event.option_index < len(self._row_uids):
            uid = self._row_uids[event.option_index]
            if uid is not None:
                on = (self.recs.get(uid) or {}).get("state") == "enabled"
                self._dispatch("off" if on else "on", uid)

    def _activate_browse_entry(self, entry: Dict[str, Any]) -> None:
        if not entry.get("compatible", True):
            if self.on_status:
                self.on_status("warn", str(entry.get("error") or msg("tui_browse_incompatible")))
            return
        if is_entry_installed(entry, self._sources):
            pid = str(entry.get("id") or "")
            if pid in self.ids:
                self.focus_primary(pid)
            return
        self._dispatch("add_entry", dict(entry))

    @staticmethod
    def _supports_forms(uid: str) -> bool:
        from nyxuri.deploy import catalog

        try:
            m = catalog.load_plugin(uid)
        except Exception:
            return False
        return m.is_deployable and not m.is_runtime and not m.is_hook_only and not m.merge and not m.target

    def cursor(self, direction: str) -> None:
        getattr(self.query_one("#plugins-list", SpineList), f"action_cursor_{direction}")()

    def toggle_selected(self) -> None:
        if self._busy:
            return
        if self._active_tab == "browse":
            entry = self._selected_entry()
            if entry:
                self._activate_browse_entry(entry)
            return
        if self._active_tab == "repos":
            repo = self._selected_repo()
            if repo:
                self._toggle_repo_fast(repo)
            return
        uid = self._selected_uid()
        if not uid:
            return
        on = (self.recs.get(uid) or {}).get("state") == "enabled"
        self._dispatch("off" if on else "on", uid)

    def switch(self, verb: str) -> None:
        if self._busy:
            return
        if verb == "add":
            if self._active_tab == "repos":
                self._dispatch("repo_add", "")
            elif self._active_tab == "browse":
                entry = self._selected_entry()
                if entry:
                    self._activate_browse_entry(entry)
                else:
                    self._dispatch("add", "")
            else:
                self._dispatch("add", "")
            return
        if verb == "manual_add":
            self._dispatch("add", "")
            return
        if verb == "check_updates":
            self.check_updates_inline()
            return
        if verb == "update_all":
            self._dispatch("update_all", "")
            return
        if verb == "repo_refresh_all":
            self._dispatch("repo_refresh_all", "")
            return
        if verb == "restore_official":
            if self._official_available:
                self._dispatch("repo_restore_official", "")
            return
        if self._active_tab == "repos":
            repo = self._selected_repo()
            if not repo:
                return
            slug = str(repo.get("slug") or "")
            if verb == "edit_repo":
                self._dispatch("repo_edit", slug)
            elif verb == "remove_plugin":
                self._dispatch("repo_remove", slug)
            elif verb == "repo_refresh":
                self._dispatch("repo_refresh", slug)
            return
        if self._active_tab == "browse":
            return

        uid = self._selected_uid()
        if not uid:
            return
        if verb == "use":
            if not self._supports_forms(uid):
                self._warn_text = msg("tui_ws_no_forms", uid)
                self._update_detail(uid)
                if self.on_status:
                    self.on_status("warn", self._warn_text)
                return
            if self.on_open_forms is not None:
                self.on_open_forms(uid)
                return
        if verb in ("update_plugin", "remove_plugin") and self.origins.get(uid) != "third-party":
            self._warn_text = msg("tui_ws_not_third_party")
            self._update_detail(uid)
            return
        self._dispatch(verb, uid)

    def _dispatch(self, verb: str, payload: Any) -> None:
        focus_uid = payload if isinstance(payload, str) and payload in self.ids else None
        if focus_uid:
            self._focus_uid = focus_uid
        if self.on_action is None:
            self.screen.dismiss((verb, payload))
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, payload), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, payload: Any) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            self.on_action(verb, payload)
        except Cancelled:
            try:
                self.app.call_from_thread(self.screen.dismiss, CANCEL)
            except RuntimeError:
                pass
            return
        focus_uid = payload if isinstance(payload, str) and verb in ("on", "off", "use", "doctor") else None
        try:
            self.app.call_from_thread(self.reload_in_place, focus_uid, re_audit=verb in ("on", "off", "add", "add_entry", "update_plugin", "update_all", "remove_plugin"))
        except RuntimeError:
            pass

    def active_tab(self) -> str:
        return self._active_tab

    def refresh_labels(self) -> None:
        self._refresh_repo_data()
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
        self._populate_list(self._focus_uid)


class WorkshopScreen(Screen):
    """Standalone wrapper around PluginsPane (keeps direct launch & tests clean)."""

    def __init__(
        self,
        focus: Optional[str] = None,
        cache: Optional[dict] = None,
        initial_tab: str = "all",
        on_action: Optional[Callable[[str, Any], None]] = None,
    ):
        super().__init__()
        self._focus = focus
        self._cache = cache if cache is not None else {}
        self._initial_tab = initial_tab
        self._on_action = on_action
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("o", "key_o", show=False),
            Binding("f", "switch('off')", show=False),
            Binding("u", "switch('use')", show=False),
            Binding("d", "switch('doctor')", show=False),
            Binding("a", "switch('add')", show=False),
            Binding("i", "switch('manual_add')", show=False),
            Binding("e", "switch('edit_repo')", show=False),
            Binding("c", "switch('check_updates')", show=False),
            Binding("M", "switch('update_all')", show=False),
            Binding("U", "switch('update_plugin')", show=False),
            Binding("x", "switch('remove_plugin')", show=False),
            Binding("space", "toggle", show=False),
            Binding("slash", "start_filter", show=False),
            Binding("r", "refresh_audit", show=False),
            Binding("R", "switch('repo_refresh_all')", show=False),
            Binding("left,h", "tab_move(-1)", show=False),
            Binding("right,l", "tab_move(1)", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("question_mark", "keys", show=False),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="stage"):
            yield PluginsPane(
                focus=self._focus,
                cache=self._cache,
                initial_tab=self._initial_tab,
                on_action=self._on_action,
                id="plugins-pane",
            )
            yield make_hint(msg("tui_workshop_hint"))

    def on_mount(self) -> None:
        self.query_one("#plugins-pane", PluginsPane).focus_primary()

    def _pane(self) -> PluginsPane:
        return self.query_one("#plugins-pane", PluginsPane)

    def action_key_o(self) -> None:
        pane = self._pane()
        pane.switch("restore_official" if pane.active_tab() in ("browse", "repos") else "on")

    def action_keys(self) -> None:
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), (
            ("↑↓ / jk", msg("tui_km_move")),
            ("←→ / hl", msg("tui_km_tabs")),
            ("space / ↵", msg("tui_km_toggle")),
            ("o / f", f"{msg('tui_km_enable')} / {msg('tui_km_disable')}"),
            ("u", msg("tui_km_form")),
            ("d", msg("tui_km_info")),
            ("a / U / x", msg("tui_km_third")),
            ("/", msg("tui_km_filter")),
            ("r", msg("tui_km_refresh")),
            ("esc / q", msg("tui_km_back")),
        )))

    def action_switch(self, verb: str) -> None:
        self._pane().switch(verb)

    def action_toggle(self) -> None:
        self._pane().toggle_selected()

    def action_start_filter(self) -> None:
        self._pane().start_filter()

    def action_refresh_audit(self) -> None:
        self._pane().refresh_audit()

    def action_tab_move(self, delta: int) -> None:
        self._pane().cycle_tab(delta)

    def action_cursor(self, direction: str) -> None:
        self._pane().cursor(direction)

    def action_back(self) -> None:
        if self._pane().is_filtering():
            self._pane().stop_filter()
            return
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
