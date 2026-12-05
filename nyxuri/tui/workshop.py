"""Plugin workshop: tabbed & filterable DataTable + structured detail panel."""

from dataclasses import dataclass
from typing import Callable, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import DataTable, Input, Rule, Static, Tab, Tabs

from nyxuri.system.i18n import msg
from nyxuri.system.width import truncate_display
from nyxuri.tui.app import CANCEL, make_hint

W_STATE = 9
W_PLUGIN = 22
W_FORM = 14
W_AUDIT = 10
W_ORIGIN = 10


@dataclass(frozen=True)
class DetailInfo:
    title: str
    path: str
    extra: str
    search_blob: str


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
    if not audit:
        return Content.styled("—", "$nyx-dim")
    if audit == "Synced":
        return Content.styled(f"✓ {msg('tui_ws_audit_synced')}", "$nyx-dim")
    if audit == "Ghost":
        return Content.styled(f"! {msg('tui_ws_audit_ghost')}", "$warning")
    return Content.styled(f"! {msg('tui_ws_audit_drifted')}", "$warning")


def _state_cell(on: bool, focused: bool = False) -> Content:
    ptr = ("❯ ", "$accent") if focused else "  "
    mark = (
        (f"◉ {msg('tui_ws_state_on')}", "$success")
        if on
        else (f"◯ {msg('tui_ws_state_off')}", "$nyx-dim")
    )
    return Content.assemble(ptr, mark)


def _plugin_cell(uid: str, focused: bool = False) -> Content:
    text = truncate_display(uid, W_PLUGIN)
    return Content.styled(text, "$accent") if focused else Content(text)


def row_cells(uid: str, rec: dict, audit: str, origin: str = "", focused: bool = False) -> tuple:
    """Build styled DataTable cells for a plugin row."""
    on = rec.get("state") == "enabled"
    state_cell = _state_cell(on, focused=focused)
    plugin_cell = _plugin_cell(uid, focused=focused)
    form_raw = truncate_display(rec.get("form") or "—", W_FORM)
    form_cell = Content(form_raw) if on else Content.styled(form_raw, "$nyx-dim")
    audit_cell = _audit_cell(audit)
    origin_text, origin_style = _origin_label(origin)
    origin_cell = Content.styled(truncate_display(origin_text, W_ORIGIN), origin_style)
    return state_cell, plugin_cell, form_cell, audit_cell, origin_cell


def row(uid: str, rec: dict, audit: str) -> Content:
    """Compact single-line summary for a plugin (used by detail/testing helpers)."""
    state_c, plugin_c, form_c, audit_c, _ = row_cells(uid, rec, audit)
    return Content.assemble(state_c, "  ", plugin_c, "  ", form_c, "  ", audit_c)


def detail_info(uid: str, known_ids: Optional[set] = None, audit: str = "") -> DetailInfo:
    from nyxuri.deploy import catalog, forms
    from nyxuri.system.env import get_env

    title_bits = [uid]
    path_bits: List[str] = []
    extra_bits: List[str] = []
    search_bits = [uid]

    ids = known_ids if known_ids is not None else set(catalog.plugin_ids())
    origin = catalog.plugin_origin(uid) if uid in ids else ""
    if origin:
        o_text, _ = _origin_label(origin)
        title_bits.append(o_text)
        search_bits.append(o_text)

    if uid in ids:
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            m = None
        if m is not None:
            if m.label and m.label != uid:
                title_bits.append(m.label)
                search_bits.append(m.label)
            if m.support == "community":
                title_bits.append(msg("support_community"))
            elif m.support == "experimental":
                title_bits.append(msg("support_experimental"))
            if m.category:
                title_bits.append(m.category)
                search_bits.append(m.category)
            try:
                form_count = len(forms.collect_forms(uid))
            except Exception:
                form_count = 0
            if form_count > 1:
                title_bits.append(msg("tui_ws_detail_forms", form_count))
            summary = m.summary()
            if summary:
                path_bits.append(summary)
                search_bits.append(summary)
            if m.runtime:
                path_bits.append(msg("tui_ws_detail_runtime"))
            else:
                conf = get_env().config_dir
                home = get_env().home
                dest = str(conf / (m.target or uid))
                where = "~" + dest[len(str(home)):] if dest.startswith(str(home)) else dest
                path_bits.append(msg("tui_ws_detail_target", where))

            pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
            if m.requires_root or m.system_paths:
                extra_bits.append(msg("tui_detail_privilege"))
            if pkgs:
                extra_bits.append(msg("tui_detail_packages", ", ".join(pkgs)))
            if m.dependencies:
                extra_bits.append(msg("tui_detail_depends", ", ".join(m.dependencies)))

    if audit == "Drifted":
        path_bits.append(msg("tui_ws_detail_drifted"))
    elif audit == "Ghost":
        path_bits.append(msg("tui_ws_detail_ghost"))

    return DetailInfo(
        title=" · ".join(title_bits),
        path=" · ".join(path_bits),
        extra=" · ".join(extra_bits),
        search_blob=" ".join(search_bits).casefold(),
    )


def detail(uid: str, known_ids: Optional[set] = None) -> str:
    info = detail_info(uid, known_ids)
    return " · ".join(bit for bit in (info.title, info.extra) if bit)


def build_detail_cache(ids: List[str]) -> Dict[str, DetailInfo]:
    from nyxuri.deploy import catalog

    known = set(catalog.plugin_ids())
    return {uid: detail_info(uid, known) for uid in ids}


class WorkshopScreen(Screen):
    """Centered plugin workshop with filter tabs, search, DataTable, and structured detail panel."""

    def __init__(
        self,
        focus: Optional[str] = None,
        cache: Optional[dict] = None,
        on_action: Optional[Callable[[str, str], None]] = None,
    ):
        super().__init__()
        self.cache = cache if cache is not None else {}
        self.on_action = on_action
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins: Dict[str, str] = self._load_origins(self.ids)
        self.audit: Dict[str, str] = dict(self.cache.get("audit") or {})
        raw_details = self.cache.get("details") or {}
        self.details: Dict[str, DetailInfo] = {
            k: v for k, v in raw_details.items() if isinstance(v, DetailInfo)
        }
        self._has_audit = "audit" in self.cache
        self._active_tab = "ws-all"
        self._filtering = False
        self._filter_query = ""
        self._visible_ids: List[str] = []
        self._focus_uid: Optional[str] = focus if focus in self.ids else (self.ids[0] if self.ids else None)
        self._rendered_focus_uid: Optional[str] = None
        self._busy = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", msg("tui_bind_back")),
            Binding("o", "switch('on')", msg("tui_bind_on")),
            Binding("f", "switch('off')", msg("tui_bind_off")),
            Binding("u", "switch('use')", msg("tui_bind_form")),
            Binding("d", "switch('doctor')", msg("tui_bind_info")),
            Binding("slash", "start_filter", msg("tui_bind_filter")),
            Binding("r", "refresh_audit", msg("tui_bind_refresh")),
            Binding("left,h", "tab_move(-1)", show=False),
            Binding("right,l", "tab_move(1)", show=False),
            Binding("j", "cursor('down')", show=False),
            Binding("k", "cursor('up')", show=False),
            Binding("question_mark", "keys", show=False),
        ])

    def action_keys(self) -> None:
        from nyxuri.tui.app import KeymapScreen

        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), (
            ("↑↓ / jk", msg("tui_km_move")),
            ("←→ / hl", msg("tui_km_tabs")),
            ("↵", msg("tui_km_toggle")),
            ("o", msg("tui_km_enable")),
            ("f", msg("tui_km_disable")),
            ("u", msg("tui_km_form")),
            ("d", msg("tui_km_info")),
            ("/", msg("tui_km_filter")),
            ("r", msg("tui_km_refresh")),
            ("esc / q", msg("tui_km_back")),
        )))

    @staticmethod
    def _load_origins(ids: List[str]) -> Dict[str, str]:
        from nyxuri.deploy import catalog

        known = set(catalog.plugin_ids())
        return {uid: catalog.plugin_origin(uid) if uid in known else "" for uid in ids}

    def _counts(self) -> Tuple[int, int, int, int]:
        total = len(self.ids)
        enabled = sum(1 for u in self.ids if (self.recs.get(u) or {}).get("state") == "enabled")
        attention = sum(1 for u in self.ids if self.audit.get(u) in ("Drifted", "Ghost"))
        shell = sum(1 for u in self.ids if self.origins.get(u) == "shell" or u.startswith("shell."))
        return total, enabled, attention, shell

    def _summary_text(self) -> str:
        total, enabled, attention, _ = self._counts()
        if not self._has_audit:
            return msg("tui_workshop_auditing", total, enabled)
        return msg("tui_workshop_summary", total, enabled, attention)

    def _filtered_ids(self) -> List[str]:
        needle = self._filter_query.strip().casefold()
        out: List[str] = []
        for uid in self.ids:
            if self._active_tab == "ws-enabled":
                if (self.recs.get(uid) or {}).get("state") != "enabled":
                    continue
            elif self._active_tab == "ws-attention":
                if self.audit.get(uid) not in ("Drifted", "Ghost"):
                    continue
            elif self._active_tab == "ws-shell":
                if self.origins.get(uid) != "shell" and not uid.startswith("shell."):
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

    def compose(self) -> ComposeResult:
        total, enabled, attention, shell = self._counts()
        tabs = [
            Tab(msg("tui_ws_tab_all", total), id="ws-all"),
            Tab(msg("tui_ws_tab_enabled", enabled), id="ws-enabled"),
            Tab(msg("tui_ws_tab_attention", attention), id="ws-attention"),
            Tab(msg("tui_ws_tab_shell", shell), id="ws-shell"),
        ]
        with Vertical(id="workshop-column"):
            with Horizontal(classes="header-bar"):
                yield Static(f"nyxuri · {msg('tui_workshop_title')}", classes="header-title", markup=False)
                yield Static(self._summary_text(), id="workshop-summary", classes="header-meta", markup=False)
            with Vertical(id="box"):
                yield Tabs(*tabs, active=self._active_tab, id="workshop-tabs")
                with Horizontal(id="filter-row"):
                    yield Static("❯ ", classes="input-prefix")
                    yield Input("", placeholder=msg("tui_filter_placeholder"), compact=True, id="filter-input")
                yield DataTable(
                    id="workshop-table",
                    cursor_type="row",
                    show_row_labels=False,
                    cursor_foreground_priority="renderable",
                )
                yield Static(msg("tui_ws_empty"), id="workshop-empty", markup=False)
                yield Rule(id="detail-rule", line_style="solid")
                with Vertical(id="detail-panel"):
                    yield Static("", id="detail-title", markup=False)
                    yield Static("", id="detail-path", markup=False)
                    yield Static("", id="detail-extra", markup=False)
            yield make_hint(msg("tui_workshop_hint"))

    def on_mount(self) -> None:
        table = self.query_one("#workshop-table", DataTable)
        cols = self.size.width if self.size and self.size.width else 100
        plugin_w = 16 if cols < 88 else W_PLUGIN
        form_w = 11 if cols < 88 else W_FORM
        table.add_column(msg("tui_ws_col_state"), width=W_STATE, key="state")
        table.add_column(msg("tui_ws_col_plugin"), width=plugin_w, key="plugin")
        table.add_column(msg("tui_ws_col_form"), width=form_w, key="form")
        table.add_column(msg("tui_ws_col_audit"), width=W_AUDIT, key="audit")
        table.add_column(msg("tui_ws_col_origin"), width=W_ORIGIN, key="origin")
        self._populate_table(self._focus_uid)
        table.focus()
        if not self._has_audit:
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def _populate_table(self, focus_uid: Optional[str] = None) -> None:
        self._visible_ids = self._filtered_ids()
        box = self.query_one("#box")
        table = self.query_one("#workshop-table", DataTable)
        table.clear(columns=False)
        self._rendered_focus_uid = None
        if not self._visible_ids:
            box.add_class("ws-empty")
            self._update_detail(None)
            return
        box.remove_class("ws-empty")
        target_uid = focus_uid if focus_uid in self._visible_ids else self._visible_ids[0]
        for uid in self._visible_ids:
            cells = row_cells(
                uid,
                self.recs.get(uid) or {},
                self.audit.get(uid, ""),
                self.origins.get(uid, ""),
                focused=(uid == target_uid),
            )
            table.add_row(*cells, key=uid)
        target_row = self._visible_ids.index(target_uid)
        table.move_cursor(row=target_row, animate=False)
        self._focus_uid = target_uid
        self._rendered_focus_uid = target_uid
        self._update_detail(target_uid)

    def _refresh_tab_labels(self) -> None:
        total, enabled, attention, shell = self._counts()
        tabs = self.query_one("#workshop-tabs", Tabs)
        tabs.get_tab("ws-all").label = msg("tui_ws_tab_all", total)
        tabs.get_tab("ws-enabled").label = msg("tui_ws_tab_enabled", enabled)
        tabs.get_tab("ws-attention").label = msg("tui_ws_tab_attention", attention)
        tabs.get_tab("ws-shell").label = msg("tui_ws_tab_shell", shell)

    def _get_detail_info(self, uid: str) -> DetailInfo:
        cached = self.details.get(uid)
        if cached is None:
            cached = detail_info(uid, audit=self.audit.get(uid, ""))
            self.details[uid] = cached
            self.cache.setdefault("details", {})[uid] = cached
            return cached
        audit = self.audit.get(uid, "")
        if (audit == "Drifted" and msg("tui_ws_detail_drifted") not in cached.path) or (
            audit == "Ghost" and msg("tui_ws_detail_ghost") not in cached.path
        ) or (audit not in ("Drifted", "Ghost") and (
            msg("tui_ws_detail_drifted") in cached.path or msg("tui_ws_detail_ghost") in cached.path
        )):
            cached = detail_info(uid, audit=audit)
            self.details[uid] = cached
            self.cache.setdefault("details", {})[uid] = cached
        return cached

    def _update_detail(self, uid: Optional[str]) -> None:
        title_w = self.query_one("#detail-title", Static)
        path_w = self.query_one("#detail-path", Static)
        extra_w = self.query_one("#detail-extra", Static)
        if not uid:
            title_w.update("")
            path_w.update("")
            extra_w.update("")
            extra_w.display = False
            return
        info = self._get_detail_info(uid)
        title_w.update(info.title)
        path_w.update(info.path)
        extra_w.update(info.extra)
        extra_w.display = bool(info.extra)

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
        self._refresh_tab_labels()
        self.query_one("#workshop-summary", Static).update(self._summary_text())
        if self._active_tab == "ws-attention":
            self._populate_table(self._focus_uid)
        else:
            table = self.query_one("#workshop-table", DataTable)
            for uid in self._visible_ids:
                table.update_cell(uid, "audit", _audit_cell(self.audit.get(uid, "")), update_width=False)
            self._update_detail(self._selected_uid())

    def reload_in_place(self, focus_uid: Optional[str] = None) -> None:
        """Reload store snapshot and re-run audit without destroying the screen."""
        self._busy = False
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins = self._load_origins(self.ids)
        self._has_audit = False
        self.cache.pop("audit", None)
        self._refresh_tab_labels()
        self.query_one("#workshop-summary", Static).update(self._summary_text())
        self._populate_table(focus_uid or self._focus_uid)
        self.query_one("#workshop-table", DataTable).focus()
        self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def _selected_uid(self) -> Optional[str]:
        if not self._visible_ids:
            return None
        row_idx = self.query_one("#workshop-table", DataTable).cursor_row
        if 0 <= row_idx < len(self._visible_ids):
            return self._visible_ids[row_idx]
        return None

    def action_refresh_audit(self) -> None:
        if self._busy:
            return
        self._has_audit = False
        self.cache.pop("audit", None)
        self.query_one("#workshop-summary", Static).update(self._summary_text())
        self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def on_tabs_tab_activated(self, event: Tabs.TabActivated) -> None:
        if event.tabs.id != "workshop-tabs" or event.tab is None:
            return
        self._active_tab = event.tab.id or "ws-all"
        self._populate_table(self._focus_uid)
        if not self._filtering:
            self.query_one("#workshop-table", DataTable).focus()

    def action_tab_move(self, delta: int) -> None:
        if self._filtering and isinstance(self.focused, Input):
            return
        tabs = self.query_one("#workshop-tabs", Tabs)
        if delta < 0:
            tabs.action_previous_tab()
        else:
            tabs.action_next_tab()

    def action_start_filter(self) -> None:
        if self._filtering:
            return
        self._filtering = True
        self.query_one("#box").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = self._filter_query
        inp.focus()

    def _stop_filter(self) -> None:
        self._filtering = False
        self._filter_query = ""
        self.query_one("#box").remove_class("filtering")
        self._populate_table(self._focus_uid)
        self.query_one("#workshop-table", DataTable).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._filter_query = event.value
        self._populate_table(self._focus_uid)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id != "filter-input":
            return
        self.query_one("#workshop-table", DataTable).focus()

    def _sync_cursor_cells(self, uid: str) -> None:
        prev = self._rendered_focus_uid
        if prev == uid:
            return
        table = self.query_one("#workshop-table", DataTable)
        visible = set(self._visible_ids)
        if prev and prev in visible:
            on_prev = (self.recs.get(prev) or {}).get("state") == "enabled"
            table.update_cell(prev, "state", _state_cell(on_prev, focused=False), update_width=False)
            table.update_cell(prev, "plugin", _plugin_cell(prev, focused=False), update_width=False)
        if uid in visible:
            on_curr = (self.recs.get(uid) or {}).get("state") == "enabled"
            table.update_cell(uid, "state", _state_cell(on_curr, focused=True), update_width=False)
            table.update_cell(uid, "plugin", _plugin_cell(uid, focused=True), update_width=False)
            self._rendered_focus_uid = uid

    def on_data_table_row_highlighted(self, event: DataTable.RowHighlighted) -> None:
        if 0 <= event.cursor_row < len(self._visible_ids):
            uid = self._visible_ids[event.cursor_row]
            self._focus_uid = uid
            self._sync_cursor_cells(uid)
            self._update_detail(uid)

    def on_data_table_row_selected(self, event: DataTable.RowSelected) -> None:
        if self._busy or not (0 <= event.cursor_row < len(self._visible_ids)):
            return
        uid = self._visible_ids[event.cursor_row]
        on = (self.recs.get(uid) or {}).get("state") == "enabled"
        self._dispatch("off" if on else "on", uid)

    @staticmethod
    def _supports_forms(uid: str) -> bool:
        from nyxuri.deploy import catalog

        try:
            m = catalog.load_plugin(uid)
        except Exception:
            return False
        return m.is_deployable and not m.is_runtime and not m.is_hook_only and not m.merge and not m.target

    def action_switch(self, verb: str) -> None:
        if self._busy:
            return
        uid = self._selected_uid()
        if not uid:
            return
        if verb == "use" and not self._supports_forms(uid):
            extra_w = self.query_one("#detail-extra", Static)
            extra_w.update(msg("tui_ws_no_forms", uid))
            extra_w.display = True
            return
        self._dispatch(verb, uid)

    def _dispatch(self, verb: str, uid: str) -> None:
        self._focus_uid = uid
        if self.on_action is None:
            self.dismiss((verb, uid))
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, uid), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, uid: str) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            self.on_action(verb, uid)
        except Cancelled:
            try:
                self.app.call_from_thread(self.dismiss, CANCEL)
            except RuntimeError:
                pass
            return
        try:
            self.app.call_from_thread(self.reload_in_place, uid)
        except RuntimeError:
            pass

    def action_cursor(self, direction: str) -> None:
        if self._filtering and isinstance(self.focused, Input):
            getattr(self.query_one("#workshop-table", DataTable), f"action_cursor_{direction}")()
            return
        getattr(self.query_one("#workshop-table", DataTable), f"action_cursor_{direction}")()

    def action_back(self) -> None:
        if self._filtering:
            self._stop_filter()
            return
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
