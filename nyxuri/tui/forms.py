"""Dual-pane Form Studio: ultra-clean whole-axis & slot-axis switching."""

from typing import Callable, Dict, List, Optional, Set, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import Input, OptionList, Rule, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import pad_display, truncate_display
from nyxuri.tui.app import CANCEL, PointerList, make_hint


def _discover_form_apps() -> List[str]:
    from nyxuri.deploy import catalog
    from nyxuri.deploy.deploy import discover_config_items
    from nyxuri.deploy.forms import _is_deployable_app

    def _form_capable(uid: str) -> bool:
        try:
            m = catalog.load_plugin(uid)
            return not m.target and not m.merge and not m.is_runtime and not m.is_hook_only
        except Exception:
            return True

    official = [uid for uid in discover_config_items() if _form_capable(uid)]
    seen = set(official)
    extra = [
        uid for uid in catalog.plugin_ids()
        if uid not in seen and _is_deployable_app(uid) and _form_capable(uid)
    ]
    return official + sorted(extra)


def _active_forms_map() -> Dict[str, str]:
    from nyxuri.state import store

    out: Dict[str, str] = {}
    for uid, rec in store.all_plugins().items():
        form = rec.get("form")
        if isinstance(form, str) and form:
            out[uid] = form
    return out


class FormsScreen(Screen):
    """Dual-pane Form Studio: left app list, right whole-axis forms + expandable slot axes."""

    def __init__(
        self,
        initial_app: Optional[str] = None,
        on_action: Optional[Callable[[str, str, Optional[str], Optional[str]], object]] = None,
    ):
        super().__init__()
        self.on_action = on_action
        self.apps: List[str] = _discover_form_apps()
        self._active_map: Dict[str, str] = _active_forms_map()
        self._forms_cache: Dict[str, List[Tuple[str, str, bool]]] = {}
        self._slots_cache: Dict[str, dict] = {}
        self._slot_active_cache: Dict[Tuple[str, str], str] = {}
        self._meta_cache: Dict[Tuple[str, str], object] = {}
        self._expanded_slots: Set[Tuple[str, str]] = set()
        self._visible_apps: List[str] = list(self.apps)
        self._right_entries: List[dict] = []
        self._right_headers: List[int] = []
        self._active_pane: str = "items" if (initial_app and initial_app in self.apps) else "apps"
        self._current_app: Optional[str] = (
            initial_app if initial_app in self.apps else (self.apps[0] if self.apps else None)
        )
        self._filtering = False
        self._filter_query = ""
        self._busy = False
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("tab", "switch_pane", show=False),
            Binding("left,h", "pane_left", show=False),
            Binding("right,l", "pane_right", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("space", "activate_item", show=False),
            Binding("s", "save_form", show=False),
            Binding("e", "edit_form", show=False),
            Binding("x,delete", "delete_form", show=False),
            Binding("slash", "start_filter", show=False),
            Binding("question_mark", "keys", show=False),
        ])

    def action_keys(self) -> None:
        from nyxuri.tui.app import KeymapScreen

        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), (
            ("↑↓ / jk", msg("tui_km_move")),
            ("tab / ←→", msg("tui_km_panes")),
            ("↵ / space", msg("tui_km_apply")),
            ("s", msg("tui_km_save")),
            ("e", msg("tui_km_edit")),
            ("x", msg("tui_km_delete")),
            ("/", msg("tui_km_filter")),
            ("esc / q", msg("tui_km_back")),
        )))

    def _app_row(self, app: str) -> Content:
        active = self._active_map.get(app, "default")
        name_col = pad_display(truncate_display(app, 14), 14)
        tag = truncate_display(active, 11)
        style = "$accent" if active != "default" else "$nyx-dim"
        return Content.assemble(name_col, " ", (tag, style))

    def _get_forms(self, app: str) -> List[Tuple[str, str, bool]]:
        if app not in self._forms_cache:
            from nyxuri.deploy.forms import collect_forms

            try:
                self._forms_cache[app] = collect_forms(app)
            except Exception:
                self._forms_cache[app] = [("default", "official", True)]
        return self._forms_cache[app]

    def _get_slots(self, app: str) -> dict:
        if app not in self._slots_cache:
            from nyxuri.deploy.forms import list_slots

            try:
                self._slots_cache[app] = list_slots(app)
            except Exception:
                self._slots_cache[app] = {}
        return self._slots_cache[app]

    def _get_active_slot(self, app: str, slot: str, info: dict) -> str:
        key = (app, slot)
        if key not in self._slot_active_cache:
            from nyxuri.deploy.forms import get_active_slot

            try:
                self._slot_active_cache[key] = get_active_slot(app, slot)
            except Exception:
                self._slot_active_cache[key] = info.get("default", "default")
        return self._slot_active_cache[key]

    def _get_form_info(self, app: str, name: str):
        key = (app, name)
        if key not in self._meta_cache:
            from nyxuri.deploy.forms import get_form_info

            try:
                self._meta_cache[key] = get_form_info(app, name)
            except Exception:
                self._meta_cache[key] = None
        return self._meta_cache[key]

    def _build_right(self, app: Optional[str]) -> Tuple[List[Content], List[int]]:
        self._right_entries = []
        self._right_headers = []
        if not app:
            return [], []

        rows: List[Content] = []
        for name, source, is_active in self._get_forms(app):
            self._right_entries.append({
                "kind": "form",
                "app": app,
                "name": name,
                "source": source,
                "active": is_active,
            })
            mark = ("◉ ", "$success") if is_active else ("◯ ", "$nyx-dim")
            name_col = pad_display(truncate_display(name, 26), 26)
            src_tag = (msg(f"preset_src_{source}"), "$nyx-dim")
            rows.append(Content.assemble(mark, name_col, " ", src_tag))

        slots = self._get_slots(app)
        if slots:
            self._right_headers.append(len(rows))
            self._right_entries.append({"kind": "header"})
            rows.append(Content.styled(msg("tui_forms_slots_group"), "$nyx-dim"))
            for slot_name, info in slots.items():
                curr = self._get_active_slot(app, slot_name, info)
                expanded = (app, slot_name) in self._expanded_slots
                self._right_entries.append({
                    "kind": "slot",
                    "app": app,
                    "slot": slot_name,
                    "info": info,
                    "active": curr,
                })
                arrow = ("▾ ", "$accent") if expanded else ("▸ ", "$nyx-dim")
                slot_col = pad_display(truncate_display(slot_name, 24), 24)
                rows.append(Content.assemble(arrow, slot_col, " ", (curr, "$accent")))
                if expanded:
                    for var in info.get("variants", []):
                        is_var_active = var == curr
                        self._right_entries.append({
                            "kind": "variant",
                            "app": app,
                            "slot": slot_name,
                            "name": var,
                            "info": info,
                            "active": is_var_active,
                        })
                        vmark = ("  ◉ ", "$success") if is_var_active else ("  ◯ ", "$nyx-dim")
                        rows.append(Content.assemble(vmark, var))
        return rows, self._right_headers

    def _header_meta_text(self) -> str:
        if not self._current_app:
            return ""
        active = self._active_map.get(self._current_app, "default")
        return f"{self._current_app} · {active}"

    def compose(self) -> ComposeResult:
        app_rows = [self._app_row(a) for a in self._visible_apps]
        right_rows, right_headers = self._build_right(self._current_app)
        with Vertical(id="forms-column"):
            with Horizontal(classes="header-bar"):
                yield Static(f"nyxuri · {msg('tui_menu_forms')}", classes="header-title", markup=False)
                yield Static(self._header_meta_text(), id="forms-header-meta", classes="header-meta", markup=False)
            with Vertical(id="box"):
                with Horizontal(id="filter-row"):
                    yield Static("❯ ", classes="input-prefix")
                    yield Input("", placeholder=msg("tui_filter_placeholder"), compact=True, id="filter-input")
                with Horizontal(id="forms-panes"):
                    with Vertical(id="forms-apps-pane"):
                        yield Static(msg("tui_forms_pane_apps"), id="forms-apps-title", classes="pane-title", markup=False)
                        yield PointerList(app_rows, id="forms-apps")
                    yield Rule(orientation="vertical", id="forms-vrule", line_style="solid")
                    with Vertical(id="forms-detail-pane"):
                        yield Static(
                            self._current_app or msg("tui_forms_pane_items"),
                            id="forms-items-title",
                            classes="pane-title",
                            markup=False,
                        )
                        yield PointerList(right_rows, right_headers, id="forms-items")
                yield Rule(id="forms-hrule", line_style="solid")
                yield Static(msg("tui_forms_explain"), id="forms-meta", markup=False)
            yield make_hint(msg("tui_forms_hint"))

    def on_mount(self) -> None:
        apps_list = self.query_one("#forms-apps", PointerList)
        if self._current_app and self._current_app in self._visible_apps:
            apps_list.highlighted = self._visible_apps.index(self._current_app)
        self._sync_pane_styles()
        self._update_meta()
        if self._active_pane == "items" and self._right_entries:
            self.query_one("#forms-items", PointerList).focus()
        else:
            self._active_pane = "apps"
            self._sync_pane_styles()
            apps_list.focus()

    def _sync_pane_styles(self) -> None:
        apps_t = self.query_one("#forms-apps-title", Static)
        items_t = self.query_one("#forms-items-title", Static)
        if self._active_pane == "apps":
            apps_t.add_class("is-active")
            items_t.remove_class("is-active")
        else:
            apps_t.remove_class("is-active")
            items_t.add_class("is-active")

    def _focus_pane(self, pane: str) -> None:
        if pane == "items" and not self._right_entries:
            return
        self._active_pane = pane
        self._sync_pane_styles()
        target = "#forms-apps" if pane == "apps" else "#forms-items"
        self.query_one(target, PointerList).focus()

    def _refresh_right(self, focus_index: Optional[int] = None) -> None:
        rows, headers = self._build_right(self._current_app)
        items_list = self.query_one("#forms-items", PointerList)
        if focus_index is None:
            focus_index = next(
                (i for i, e in enumerate(self._right_entries) if e.get("kind") == "form" and e.get("active")),
                None,
            )
        items_list.set_items(rows, headers, focus_index)
        self.query_one("#forms-items-title", Static).update(self._current_app or msg("tui_forms_pane_items"))
        self.query_one("#forms-header-meta", Static).update(self._header_meta_text())
        self._update_meta()

    def _selected_right_entry(self) -> Optional[dict]:
        idx = self.query_one("#forms-items", PointerList).highlighted
        if idx is not None and 0 <= idx < len(self._right_entries):
            return self._right_entries[idx]
        return None

    def _update_meta(self) -> None:
        meta_w = self.query_one("#forms-meta", Static)
        entry = self._selected_right_entry()
        if not entry or entry.get("kind") == "header":
            meta_w.update(msg("tui_forms_explain"))
            return
        kind = entry["kind"]
        if kind == "form":
            info = self._get_form_info(entry["app"], entry["name"])
            if info is not None:
                meta_w.update(msg("tui_forms_meta_files", info.path, len(info.files)))
                return
        elif kind in ("slot", "variant"):
            target = (entry.get("info") or {}).get("target") or "—"
            meta_w.update(msg("tui_forms_meta_slot", entry["slot"], target))
            return
        meta_w.update("")

    def _rebuild_apps(self, focus_app: Optional[str] = None) -> None:
        needle = self._filter_query.strip().casefold()
        self._visible_apps = [a for a in self.apps if not needle or needle in a.casefold()]
        apps_list = self.query_one("#forms-apps", PointerList)
        if not self._visible_apps:
            self._current_app = None
            apps_list.set_items([], (), None)
            self._refresh_right(None)
            return
        target = focus_app if focus_app in self._visible_apps else self._visible_apps[0]
        self._current_app = target
        apps_list.set_items(
            [self._app_row(a) for a in self._visible_apps],
            (),
            self._visible_apps.index(target),
        )
        self._refresh_right()

    def reload_app_in_place(self, app: str) -> None:
        """Invalidate caches for one app and refresh both panes without leaving the screen."""
        self._busy = False
        self._active_map = _active_forms_map()
        self._forms_cache.pop(app, None)
        self._slots_cache.pop(app, None)
        for k in [k for k in self._slot_active_cache if k[0] == app]:
            self._slot_active_cache.pop(k, None)
        for k in [k for k in self._meta_cache if k[0] == app]:
            self._meta_cache.pop(k, None)

        apps_list = self.query_one("#forms-apps", PointerList)
        if app in self._visible_apps:
            apps_list.set_row(self._visible_apps.index(app), self._app_row(app))
        if self._current_app == app:
            cur_idx = self.query_one("#forms-items", PointerList).highlighted
            self._refresh_right(cur_idx)
        target = "#forms-apps" if self._active_pane == "apps" else "#forms-items"
        self.query_one(target, PointerList).focus()

    def on_descendant_focus(self, event) -> None:
        if event.widget.id == "forms-apps" and self._active_pane != "apps":
            self._active_pane = "apps"
            self._sync_pane_styles()
        elif event.widget.id == "forms-items" and self._active_pane != "items":
            self._active_pane = "items"
            self._sync_pane_styles()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "forms-apps":
            idx = event.option_index
            if 0 <= idx < len(self._visible_apps):
                uid = self._visible_apps[idx]
                if uid != self._current_app:
                    self._current_app = uid
                    self._refresh_right()
        elif event.option_list.id == "forms-items":
            self._update_meta()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self._busy:
            return
        if event.option_list.id == "forms-apps":
            self._focus_pane("items")
        elif event.option_list.id == "forms-items":
            self._activate_right_index(event.option_index)

    def _activate_right_index(self, idx: Optional[int]) -> None:
        if idx is None or not (0 <= idx < len(self._right_entries)):
            return
        entry = self._right_entries[idx]
        kind = entry.get("kind")
        if kind == "form":
            self._dispatch("apply", entry["app"], entry["name"], None)
        elif kind == "slot":
            key = (entry["app"], entry["slot"])
            if key in self._expanded_slots:
                self._expanded_slots.discard(key)
            else:
                self._expanded_slots.add(key)
            self._refresh_right(idx)
        elif kind == "variant":
            self._dispatch("slot", entry["app"], entry["slot"], entry["name"])

    def _dispatch(self, verb: str, app: str, target: Optional[str] = None, value: Optional[str] = None) -> None:
        if self.on_action is None:
            self.dismiss((verb, app, target, value))
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, app, target, value), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, app: str, target: Optional[str], value: Optional[str]) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            self.on_action(verb, app, target, value)
        except Cancelled:
            try:
                self.app.call_from_thread(self.dismiss, CANCEL)
            except RuntimeError:
                pass
            return
        try:
            self.app.call_from_thread(self.reload_app_in_place, app)
        except RuntimeError:
            pass

    def action_switch_pane(self) -> None:
        if self._filtering:
            return
        self._focus_pane("items" if self._active_pane == "apps" else "apps")

    def action_pane_left(self) -> None:
        if self._filtering:
            return
        if self._active_pane == "items":
            entry = self._selected_right_entry()
            if entry and entry.get("kind") == "variant":
                key = (entry["app"], entry["slot"])
                self._expanded_slots.discard(key)
                slot_idx = next(
                    (i for i, e in enumerate(self._right_entries)
                     if e.get("kind") == "slot" and e.get("slot") == entry["slot"]),
                    None,
                )
                self._refresh_right(slot_idx)
                return
            if entry and entry.get("kind") == "slot" and (entry["app"], entry["slot"]) in self._expanded_slots:
                self._expanded_slots.discard((entry["app"], entry["slot"]))
                self._refresh_right(self.query_one("#forms-items", PointerList).highlighted)
                return
            self._focus_pane("apps")

    def action_pane_right(self) -> None:
        if self._filtering:
            return
        if self._active_pane == "apps":
            self._focus_pane("items")
            return
        entry = self._selected_right_entry()
        if entry and entry.get("kind") == "slot" and (entry["app"], entry["slot"]) not in self._expanded_slots:
            self._expanded_slots.add((entry["app"], entry["slot"]))
            self._refresh_right(self.query_one("#forms-items", PointerList).highlighted)

    def action_cursor(self, direction: str) -> None:
        if self._filtering and isinstance(self.focused, Input):
            getattr(self.query_one("#forms-apps", PointerList), f"action_cursor_{direction}")()
            return
        target = "#forms-apps" if self._active_pane == "apps" else "#forms-items"
        getattr(self.query_one(target, PointerList), f"action_cursor_{direction}")()

    def action_activate_item(self) -> None:
        if self._busy or self._filtering:
            return
        if self._active_pane == "apps":
            self._focus_pane("items")
            return
        idx = self.query_one("#forms-items", PointerList).highlighted
        self._activate_right_index(idx)

    def action_save_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        self._dispatch("save", self._current_app, None, None)

    def _focused_user_form(self) -> Optional[Tuple[str, str]]:
        entry = self._selected_right_entry()
        if entry and entry.get("kind") == "form" and entry.get("source") == "user":
            return entry["app"], entry["name"]
        return None

    def action_edit_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            self.query_one("#forms-meta", Static).update(msg("tui_forms_need_user"))
            return
        self._dispatch("edit", pair[0], pair[1], None)

    def action_delete_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            self.query_one("#forms-meta", Static).update(msg("tui_forms_need_user"))
            return
        self._dispatch("delete", pair[0], pair[1], None)

    def action_start_filter(self) -> None:
        if self._filtering:
            return
        self._filtering = True
        self._active_pane = "apps"
        self._sync_pane_styles()
        self.query_one("#box").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = self._filter_query
        inp.focus()

    def _stop_filter(self) -> None:
        self._filtering = False
        self._filter_query = ""
        self.query_one("#box").remove_class("filtering")
        self._rebuild_apps(self._current_app)
        self.query_one("#forms-apps", PointerList).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._filter_query = event.value
        self._rebuild_apps(self._current_app)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id != "filter-input":
            return
        self._filtering = False
        self.query_one("#box").remove_class("filtering")
        if self._current_app:
            self._focus_pane("items")
        else:
            self.query_one("#forms-apps", PointerList).focus()

    def action_back(self) -> None:
        if self._filtering:
            self._stop_filter()
            return
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
