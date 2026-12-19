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
from nyxuri.tui.widgets import FilterStrip, SpineList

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
                form_count = len(forms.collect_forms(uid))
            except Exception:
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
    """Embeddable dual vertical-spine plugin workshop."""

    def __init__(
        self,
        *,
        focus: Optional[str] = None,
        cache: Optional[dict] = None,
        on_action: Optional[Callable[[str, str], None]] = None,
        on_open_forms: Optional[Callable[[str], None]] = None,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_busy: Optional[Callable[[str], None]] = None,
        **kwargs,
    ):
        super().__init__(**kwargs)
        self.cache = cache if cache is not None else {}
        self.on_action = on_action
        self.on_open_forms = on_open_forms
        self.on_status = on_status
        self.on_busy = on_busy
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins: Dict[str, str] = self._load_origins(self.ids)
        self.audit: Dict[str, str] = dict(self.cache.get("audit") or {})
        raw_details = self.cache.get("details") or {}
        self.details: Dict[str, DetailInfo] = {
            k: v for k, v in raw_details.items() if isinstance(v, DetailInfo)
        }
        self._has_audit = "audit" in self.cache
        self._active_tab = "all"
        self._filtering = False
        self._filter_query = ""
        self._visible_ids: List[str] = []
        self._focus_uid: Optional[str] = focus if focus in self.ids else (self.ids[0] if self.ids else None)
        self._busy = False
        self._warn_text = ""

    @staticmethod
    def _load_origins(ids: List[str]) -> Dict[str, str]:
        from nyxuri.deploy import catalog

        known = set(catalog.plugin_ids())
        return {uid: catalog.plugin_origin(uid) if uid in known else "" for uid in ids}

    def _counts(self) -> Tuple[int, int, int, int, int]:
        total = len(self.ids)
        enabled = sum(1 for u in self.ids if (self.recs.get(u) or {}).get("state") == "enabled")
        attention = sum(1 for u in self.ids if self.audit.get(u) in ("Drifted", "Ghost"))
        shell = sum(1 for u in self.ids if self.origins.get(u) == "shell" or u.startswith("shell."))
        third = sum(1 for u in self.ids if self.origins.get(u) == "third-party")
        return total, enabled, attention, shell, third

    def _filter_items(self) -> List[Tuple[str, str, int]]:
        total, enabled, attention, shell, third = self._counts()
        return [
            ("all", msg("tui_flt_all"), total),
            ("enabled", msg("tui_flt_on"), enabled),
            ("attention", msg("tui_flt_attention"), attention),
            ("shell", "Shell", shell),
            ("third", msg("tui_flt_third"), third),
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
            elif self._active_tab == "shell":
                if self.origins.get(uid) != "shell" and not uid.startswith("shell."):
                    continue
            elif self._active_tab == "third":
                if self.origins.get(uid) != "third-party":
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
        origin = self.origins.get(uid, "")
        mark = ("◉", "$success") if on else ("◯", "$nyx-dim")
        raw_form = (rec.get("form") or "").strip() if on else ""
        show_form = bool(raw_form and raw_form != "default")
        name_w = 22
        form_w = 12
        name_str = pad_display(truncate_display(uid, name_w), name_w)
        parts: List[Any] = [mark, " ", name_str]
        badge: Optional[Tuple[str, str]] = None
        if audit == "Drifted":
            badge = (f"! {msg('tui_ws_audit_drifted')}", "$warning")
        elif audit == "Ghost":
            badge = (f"! {msg('tui_ws_audit_ghost')}", "$warning")
        elif origin == "third-party":
            badge = (msg("tui_ws_origin_third_party"), "$accent")
        if show_form:
            form_str = pad_display(truncate_display(raw_form, form_w), form_w)
            parts.extend(["  ", (form_str, "$accent")])
        elif badge is not None:
            parts.extend(["  ", " " * form_w])
        if badge is not None:
            parts.extend(["  ", badge])
        return Content.assemble(*parts)

    def compose(self) -> ComposeResult:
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
                    with Horizontal(classes="insp-row", id="insp-row-state"):
                        yield Static(msg("tui_insp_state"), classes="insp-key", markup=False)
                        yield Static("", id="insp-state", classes="insp-val", markup=False)
                    yield Static("", id="insp-actions", classes="insp-actions")

    def on_mount(self) -> None:
        self._populate_list(self._focus_uid)
        if not self._has_audit:
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def focus_primary(self, target_uid: Optional[str] = None) -> None:
        if target_uid and target_uid in self.ids:
            self._active_tab = "all"
            self._filter_query = ""
            self._focus_uid = target_uid
            self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), "all")
            self._populate_list(target_uid)
        if self.is_mounted:
            self.query_one("#plugins-list", SpineList).focus()

    def _populate_list(self, focus_uid: Optional[str] = None) -> None:
        self._visible_ids = self._filtered_ids()
        left = self.query_one("#plugins-left")
        lst = self.query_one("#plugins-list", SpineList)
        if not self._visible_ids:
            left.add_class("ws-empty")
            lst.set_items([], (), None)
            self._update_detail(None)
            return
        left.remove_class("ws-empty")
        target = focus_uid if focus_uid in self._visible_ids else self._visible_ids[0]
        target_idx = self._visible_ids.index(target)
        rows = [self._row_content(uid) for uid in self._visible_ids]
        lst.set_items(rows, (), target_idx)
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

    def _update_detail(self, uid: Optional[str]) -> None:
        title_w = self.query_one("#insp-title", Static)
        badge_w = self.query_one("#insp-badge", Static)
        summary_w = self.query_one("#insp-summary", Static)
        compact_w = self.query_one("#plugins-compact-detail", Static)
        actions_w = self.query_one("#insp-actions", Static)
        row_ids = ("insp-row-path", "insp-row-form", "insp-row-pkg", "insp-row-dep", "insp-row-state")
        if not uid:
            title_w.update("")
            badge_w.update("")
            summary_w.update("")
            summary_w.display = False
            compact_w.update("")
            actions_w.update("")
            for rid in row_ids:
                self.query_one(f"#{rid}").display = False
            return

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

        def _set_row(row_id: str, val_id: str, val: Any, show: bool) -> None:
            self.query_one(f"#{row_id}").display = show
            if show:
                self.query_one(f"#{val_id}", Static).update(val)

        _set_row("insp-row-path", "insp-path", info.path, bool(info.path))
        form_txt = f"{form} / {info.form_count}" if info.form_count > 1 else form
        _set_row("insp-row-form", "insp-form", form_txt, on or info.form_count > 1)
        _set_row("insp-row-pkg", "insp-pkg", info.packages, bool(info.packages))
        _set_row("insp-row-dep", "insp-dep", info.depends, bool(info.depends))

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
        _set_row("insp-row-state", "insp-state", state_val, show_state)

        act_rows: List[Tuple[str, str]] = [
            ("space", msg("tui_ws_act_off" if on else "tui_ws_act_on")),
        ]
        if self._supports_forms(uid):
            act_rows.append(("u", msg("tui_bind_form")))
        act_rows.append(("d", msg("tui_bind_info")))
        if info.origin == "third-party":
            act_rows.append(("U", msg("tui_ws_act_update")))
            act_rows.append(("x", msg("tui_ws_act_remove")))
        else:
            act_rows.append(("a", msg("tui_ws_act_add")))
        act_parts: List[Any] = []
        for i, (k, label) in enumerate(act_rows):
            if i:
                act_parts.append("\n")
            act_parts.append((pad_display(k, 8), "$foreground"))
            act_parts.append((label, "$nyx-dim"))
        actions_w.update(Content.assemble(*act_parts))

        compact_bits = [info.path or uid]
        if info.packages:
            compact_bits.append(info.packages)
        if self._warn_text:
            compact_bits.insert(0, self._warn_text)
        elif info.audit == "Drifted":
            compact_bits.insert(0, f"! {msg('tui_ws_audit_drifted')}")
        elif info.audit == "Ghost":
            compact_bits.insert(0, f"! {msg('tui_ws_audit_ghost')}")
        compact_w.update("   ".join(b for b in compact_bits if b))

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
            for idx, uid in enumerate(self._visible_ids):
                lst.set_row(idx, self._row_content(uid))
            self._update_detail(self._selected_uid())

    def reload_in_place(self, focus_uid: Optional[str] = None, *, re_audit: bool = True) -> None:
        self._busy = False
        self._warn_text = ""
        self.ids, self.recs, _ = snapshot(with_audit=False)
        self.origins = self._load_origins(self.ids)
        if re_audit:
            self._has_audit = False
            self.cache.pop("audit", None)
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self._populate_list(focus_uid or self._focus_uid)
        if self.is_attached:
            self.query_one("#plugins-list", SpineList).focus()
        if re_audit:
            self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def _selected_uid(self) -> Optional[str]:
        if not self._visible_ids:
            return None
        row_idx = self.query_one("#plugins-list", SpineList).highlighted
        if row_idx is not None and 0 <= row_idx < len(self._visible_ids):
            return self._visible_ids[row_idx]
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
        keys = ("all", "enabled", "attention", "shell", "third")
        idx = (keys.index(self._active_tab) + delta) % len(keys)
        self._active_tab = keys[idx]
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), self._active_tab)
        self._populate_list(self._focus_uid)
        self.query_one("#plugins-list", SpineList).focus()

    def refresh_audit(self) -> None:
        if self._busy:
            return
        self._has_audit = False
        self.cache.pop("audit", None)
        if self.on_busy:
            self.on_busy(msg("tui_auditing"))
        self.run_worker(self._load_async, thread=True, exit_on_error=False)

    def on_filter_strip_changed(self, event: FilterStrip.Changed) -> None:
        if event.control is not None and event.control.id != "plugins-filter":
            return
        self._active_tab = event.key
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
        if 0 <= event.option_index < len(self._visible_ids):
            uid = self._visible_ids[event.option_index]
            self._focus_uid = uid
            self._update_detail(uid)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "plugins-list" or self._busy:
            return
        if 0 <= event.option_index < len(self._visible_ids):
            uid = self._visible_ids[event.option_index]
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

    def cursor(self, direction: str) -> None:
        getattr(self.query_one("#plugins-list", SpineList), f"action_cursor_{direction}")()

    def toggle_selected(self) -> None:
        uid = self._selected_uid()
        if not uid or self._busy:
            return
        on = (self.recs.get(uid) or {}).get("state") == "enabled"
        self._dispatch("off" if on else "on", uid)

    def switch(self, verb: str) -> None:
        if self._busy:
            return
        if verb == "add":
            self._dispatch("add", "")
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

    def _dispatch(self, verb: str, uid: str) -> None:
        if uid:
            self._focus_uid = uid
        if self.on_action is None:
            self.screen.dismiss((verb, uid))
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, uid), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, uid: str) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            self.on_action(verb, uid)
        except Cancelled:
            try:
                self.app.call_from_thread(self.screen.dismiss, CANCEL)
            except RuntimeError:
                pass
            return
        try:
            self.app.call_from_thread(self.reload_in_place, uid or None)
        except RuntimeError:
            pass

    def refresh_labels(self) -> None:
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self.query_one("#plugins-empty", Static).update(msg("tui_ws_empty"))
        self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
        self._populate_list(self._focus_uid)


class WorkshopScreen(Screen):
    """Standalone wrapper around PluginsPane (keeps direct launch & tests clean)."""

    def __init__(
        self,
        focus: Optional[str] = None,
        cache: Optional[dict] = None,
        on_action: Optional[Callable[[str, str], None]] = None,
    ):
        super().__init__()
        self._focus = focus
        self._cache = cache if cache is not None else {}
        self._on_action = on_action
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("o", "switch('on')", show=False),
            Binding("f", "switch('off')", show=False),
            Binding("u", "switch('use')", show=False),
            Binding("d", "switch('doctor')", show=False),
            Binding("a", "switch('add')", show=False),
            Binding("U", "switch('update_plugin')", show=False),
            Binding("x", "switch('remove_plugin')", show=False),
            Binding("space", "toggle", show=False),
            Binding("slash", "start_filter", show=False),
            Binding("r", "refresh_audit", show=False),
            Binding("left,h", "tab_move(-1)", show=False),
            Binding("right,l", "tab_move(1)", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("question_mark", "keys", show=False),
        ])

    def compose(self) -> ComposeResult:
        with Vertical(id="stage"):
            yield PluginsPane(focus=self._focus, cache=self._cache, on_action=self._on_action, id="plugins-pane")
            yield make_hint(msg("tui_workshop_hint"))

    def on_mount(self) -> None:
        self.query_one("#plugins-pane", PluginsPane).focus_primary()

    def _pane(self) -> PluginsPane:
        return self.query_one("#plugins-pane", PluginsPane)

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
