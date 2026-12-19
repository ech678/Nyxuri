"""Dual vertical-spine Form Studio: whole-axis & expandable slot-axis switching."""

from typing import Callable, Dict, List, Optional, Set, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.app import CANCEL, KeymapScreen, make_hint
from nyxuri.tui.widgets import SpineList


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


class FormsPane(Vertical):
    """Embeddable optically-centered pure-spine Form Studio."""

    def __init__(
        self,
        *,
        initial_app: Optional[str] = None,
        on_action: Optional[Callable[[str, str, Optional[str], Optional[str]], object]] = None,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_hint: Optional[Callable[[str], None]] = None,
        **kwargs,
    ):
        super().__init__(**kwargs)
        self.on_action = on_action
        self.on_status = on_status
        self.on_hint = on_hint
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
        self._right_spacers: List[int] = []
        self._active_pane: str = "items" if (initial_app and initial_app in self.apps) else "apps"
        self._current_app: Optional[str] = (
            initial_app if initial_app in self.apps else (self.apps[0] if self.apps else None)
        )
        self._filtering = False
        self._filter_query = ""
        self._busy = False

    def _left_content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(24, w - 4)
            if w < 88:
                return 24
            return 28
        return 28

    def _right_content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(26, w - 4)
            if w < 88:
                return max(30, w - 4 - 26 - 4 - 2)
            return 54
        return 54

    def _left_head_text(self) -> str:
        if not self._visible_apps:
            return msg("tui_ws_group_apps")
        return f"{msg('tui_ws_group_apps')} {len(self._visible_apps)}"

    def _app_row(self, app: str) -> Content:
        active = self._active_map.get(app, "default")
        has_options = len(self._get_forms(app)) > 1 or bool(self._get_slots(app))
        total_w = self._left_content_width()
        if active and active != "default":
            tag = truncate_display(active, max(6, total_w - 8))
            tag_w = display_width(tag)
            name = truncate_display(app, max(6, total_w - tag_w - 2))
            gap = max(2, total_w - display_width(name) - tag_w)
            return Content.assemble(name, " " * gap, (tag, "$accent"))
        name = truncate_display(app, total_w)
        return Content.styled(name, "$nyx-dim") if not has_options else Content(name)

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

    def _build_right(self, app: Optional[str]) -> Tuple[List[Content], List[int], List[int]]:
        self._right_entries = []
        self._right_headers = []
        self._right_spacers = []
        if not app:
            return [], [], []

        total_w = self._right_content_width()
        forms_list = self._get_forms(app)
        slots = self._get_slots(app)
        rows: List[Content] = []

        self._right_headers.append(len(rows))
        self._right_entries.append({"kind": "header"})
        rows.append(Content.styled(msg("tui_forms_forms_label"), "$nyx-dim"))

        for name, source, is_active in forms_list:
            self._right_entries.append({
                "kind": "form",
                "app": app,
                "name": name,
                "source": source,
                "active": is_active,
            })
            mark = ("◉ ", "$success") if is_active else ("◯ ", "$nyx-dim")
            if source == "user":
                tag = msg("preset_src_user")
                tag_w = display_width(tag)
                name_str = truncate_display(name, max(8, total_w - 2 - tag_w - 2))
                gap = max(2, total_w - 2 - display_width(name_str) - tag_w)
                rows.append(Content.assemble(mark, name_str, " " * gap, (tag, "$accent")))
            else:
                name_str = truncate_display(name, max(8, total_w - 2))
                rows.append(Content.assemble(mark, name_str))

        if slots:
            self._right_spacers.append(len(rows))
            self._right_entries.append({"kind": "spacer"})
            rows.append(Content(""))
            self._right_headers.append(len(rows))
            self._right_entries.append({"kind": "header"})
            rows.append(Content.styled(msg("tui_forms_slots_label"), "$nyx-dim"))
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
                val_txt = truncate_display(curr, max(6, total_w - 14))
                val_w = display_width(val_txt)
                slot_str = truncate_display(slot_name, max(8, total_w - 2 - val_w - 2))
                gap = max(2, total_w - 2 - display_width(slot_str) - val_w)
                val_style = "$nyx-dim" if expanded else "$accent"
                rows.append(Content.assemble(arrow, slot_str, " " * gap, (val_txt, val_style)))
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
                        rows.append(Content.assemble(vmark, truncate_display(var, max(8, total_w - 4))))
        elif len(forms_list) == 1:
            self._right_spacers.append(len(rows))
            self._right_entries.append({"kind": "spacer"})
            rows.append(Content(""))
            self._right_headers.append(len(rows))
            self._right_entries.append({"kind": "note"})
            rows.append(Content.styled(msg("tui_forms_only_default"), "$nyx-dim"))
        return rows, self._right_headers, self._right_spacers

    def compose(self) -> ComposeResult:
        app_rows = [self._app_row(a) for a in self._visible_apps]
        right_rows, right_headers, right_spacers = self._build_right(self._current_app)
        yield Static("", classes="optical-top")
        with Horizontal(classes="split-panes pane-frame", id="forms-panes"):
            with Vertical(classes="left-pane", id="forms-left"):
                yield Static(self._left_head_text(), id="forms-left-head", classes="pane-head", markup=False)
                yield SpineList(app_rows, persist_active=True, id="forms-apps")
                with Horizontal(id="filter-row"):
                    yield Static("/ ", classes="input-prefix")
                    yield Input("", placeholder=msg("tui_filter_placeholder"), compact=True, id="filter-input")
            with Vertical(classes="right-pane", id="forms-right"):
                yield Static("", id="forms-meta", classes="pane-head", markup=False)
                yield SpineList(right_rows, right_headers, spacers=right_spacers, id="forms-items")
        yield Static("", classes="optical-bottom")

    def on_mount(self) -> None:
        apps_list = self.query_one("#forms-apps", SpineList)
        if self._current_app and self._current_app in self._visible_apps:
            idx = self._visible_apps.index(self._current_app)
            apps_list.highlighted = idx
            apps_list.set_active_index(idx)
        self._update_meta()
        self._sync_focus_styles()

    def on_resize(self) -> None:
        if not self.is_mounted:
            return
        apps_list = self.query_one("#forms-apps", SpineList)
        for idx, app in enumerate(self._visible_apps):
            apps_list.set_row(idx, self._app_row(app))
        cur_idx = self.query_one("#forms-items", SpineList).highlighted
        self._refresh_right(cur_idx)

    def focus_primary(self, target_app: Optional[str] = None) -> None:
        if target_app and target_app in self.apps:
            self._filter_query = ""
            self._rebuild_apps(target_app)
            self._active_pane = "items"
        if self.is_mounted:
            target = "#forms-items" if (self._active_pane == "items" and self._right_entries) else "#forms-apps"
            self.query_one(target, SpineList).focus()
            self._sync_focus_styles()

    def footer_hint(self) -> str:
        if not self.is_mounted:
            return msg("tui_foot_forms")
        if self._active_pane == "items":
            entry = self._selected_right_entry()
            if entry:
                if entry.get("kind") == "form" and entry.get("source") == "user":
                    return msg("tui_foot_forms_user")
                if entry.get("kind") == "slot":
                    return msg("tui_foot_forms_slot")
        return msg("tui_foot_forms")

    def _emit_hint(self) -> None:
        if self.on_hint is not None:
            self.on_hint(self.footer_hint())

    def _sync_focus_styles(self) -> None:
        right = self.query_one("#forms-right")
        right.set_class(self._active_pane == "items", "is-focused")
        apps_list = self.query_one("#forms-apps", SpineList)
        if self._current_app and self._current_app in self._visible_apps:
            apps_list.set_active_index(self._visible_apps.index(self._current_app))
        self._emit_hint()

    def _focus_pane(self, pane: str) -> None:
        if pane == "items" and not self._right_entries:
            return
        self._active_pane = pane
        self._sync_focus_styles()
        target = "#forms-apps" if pane == "apps" else "#forms-items"
        self.query_one(target, SpineList).focus()

    def _refresh_right(self, focus_index: Optional[int] = None) -> None:
        rows, headers, spacers = self._build_right(self._current_app)
        items_list = self.query_one("#forms-items", SpineList)
        if focus_index is None:
            focus_index = next(
                (i for i, e in enumerate(self._right_entries) if e.get("kind") == "form" and e.get("active")),
                None,
            )
        items_list.set_items(rows, headers, focus_index, spacers=spacers)
        self._update_meta()

    def _selected_right_entry(self) -> Optional[dict]:
        idx = self.query_one("#forms-items", SpineList).highlighted
        if idx is not None and 0 <= idx < len(self._right_entries):
            return self._right_entries[idx]
        return None

    def _update_meta(self) -> None:
        meta_w = self.query_one("#forms-meta", Static)
        entry = self._selected_right_entry()
        if not entry or entry.get("kind") in ("header", "spacer", "note"):
            meta_w.update("")
            return
        kind = entry["kind"]
        if kind == "form":
            info = self._get_form_info(entry["app"], entry["name"])
            if info is not None:
                from nyxuri.system.env import get_env

                home = str(get_env().home)
                path = str(info.path)
                where = "~" + path[len(home):] if path.startswith(home) else path
                meta_w.update(msg("tui_forms_meta_files", where, len(info.files)) if info.files else where)
                self._emit_hint()
                return
        elif kind in ("slot", "variant"):
            target = (entry.get("info") or {}).get("target") or "—"
            meta_w.update(f"{entry['slot']}   {target}")
            self._emit_hint()
            return
        meta_w.update("")
        self._emit_hint()

    def _rebuild_apps(self, focus_app: Optional[str] = None) -> None:
        needle = self._filter_query.strip().casefold()
        self._visible_apps = [a for a in self.apps if not needle or needle in a.casefold()]
        self.query_one("#forms-left-head", Static).update(self._left_head_text())
        apps_list = self.query_one("#forms-apps", SpineList)
        if not self._visible_apps:
            self._current_app = None
            apps_list.set_items([], (), None)
            apps_list.set_active_index(None)
            self._refresh_right(None)
            return
        target = focus_app if focus_app in self._visible_apps else self._visible_apps[0]
        self._current_app = target
        target_idx = self._visible_apps.index(target)
        apps_list.set_items(
            [self._app_row(a) for a in self._visible_apps],
            (),
            target_idx,
        )
        apps_list.set_active_index(target_idx)
        self._refresh_right()

    def reload_app_in_place(self, app: str) -> None:
        self._busy = False
        self._active_map = _active_forms_map()
        self._forms_cache.pop(app, None)
        self._slots_cache.pop(app, None)
        for k in [k for k in self._slot_active_cache if k[0] == app]:
            self._slot_active_cache.pop(k, None)
        for k in [k for k in self._meta_cache if k[0] == app]:
            self._meta_cache.pop(k, None)

        apps_list = self.query_one("#forms-apps", SpineList)
        if app in self._visible_apps:
            apps_list.set_row(self._visible_apps.index(app), self._app_row(app))
        if self._current_app == app:
            cur_idx = self.query_one("#forms-items", SpineList).highlighted
            self._refresh_right(cur_idx)
        target = "#forms-apps" if self._active_pane == "apps" else "#forms-items"
        self.query_one(target, SpineList).focus()

    def on_descendant_focus(self, event) -> None:
        if event.widget.id == "forms-apps" and self._active_pane != "apps":
            self._active_pane = "apps"
            self._sync_focus_styles()
        elif event.widget.id == "forms-items" and self._active_pane != "items":
            self._active_pane = "items"
            self._sync_focus_styles()

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_list.id == "forms-apps":
            idx = event.option_index
            if 0 <= idx < len(self._visible_apps):
                uid = self._visible_apps[idx]
                if uid != self._current_app:
                    self._current_app = uid
                    self.query_one("#forms-apps", SpineList).set_active_index(idx)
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
            self.screen.dismiss((verb, app, target, value))
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, app, target, value), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, app: str, target: Optional[str], value: Optional[str]) -> None:
        from nyxuri.tui.flow import Cancelled

        try:
            self.on_action(verb, app, target, value)
        except Cancelled:
            try:
                self.app.call_from_thread(self.screen.dismiss, CANCEL)
            except RuntimeError:
                pass
            return
        try:
            self.app.call_from_thread(self.reload_app_in_place, app)
        except RuntimeError:
            pass

    def is_filtering(self) -> bool:
        return self._filtering

    def switch_pane(self) -> None:
        if self._filtering:
            return
        self._focus_pane("items" if self._active_pane == "apps" else "apps")

    def pane_left(self) -> None:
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
                self._refresh_right(self.query_one("#forms-items", SpineList).highlighted)
                return
            self._focus_pane("apps")

    def pane_right(self) -> None:
        if self._filtering:
            return
        if self._active_pane == "apps":
            self._focus_pane("items")
            return
        entry = self._selected_right_entry()
        if entry and entry.get("kind") == "slot" and (entry["app"], entry["slot"]) not in self._expanded_slots:
            self._expanded_slots.add((entry["app"], entry["slot"]))
            self._refresh_right(self.query_one("#forms-items", SpineList).highlighted)

    def cursor(self, direction: str) -> None:
        if self._filtering and isinstance(self.screen.focused, Input):
            getattr(self.query_one("#forms-apps", SpineList), f"action_cursor_{direction}")()
            return
        target = "#forms-apps" if self._active_pane == "apps" else "#forms-items"
        getattr(self.query_one(target, SpineList), f"action_cursor_{direction}")()

    def activate_item(self) -> None:
        if self._busy or self._filtering:
            return
        if self._active_pane == "apps":
            self._focus_pane("items")
            return
        idx = self.query_one("#forms-items", SpineList).highlighted
        self._activate_right_index(idx)

    def save_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        self._dispatch("save", self._current_app, None, None)

    def _focused_user_form(self) -> Optional[Tuple[str, str]]:
        entry = self._selected_right_entry()
        if entry and entry.get("kind") == "form" and entry.get("source") == "user":
            return entry["app"], entry["name"]
        return None

    def edit_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            text = msg("tui_forms_need_user")
            self.query_one("#forms-meta", Static).update(text)
            if self.on_status:
                self.on_status("warn", text)
            return
        self._dispatch("edit", pair[0], pair[1], None)

    def delete_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            text = msg("tui_forms_need_user")
            self.query_one("#forms-meta", Static).update(text)
            if self.on_status:
                self.on_status("warn", text)
            return
        self._dispatch("delete", pair[0], pair[1], None)

    def start_filter(self) -> None:
        if self._filtering:
            return
        self._filtering = True
        self._active_pane = "apps"
        self._sync_focus_styles()
        self.query_one("#forms-left").add_class("filtering")
        inp = self.query_one("#filter-input", Input)
        inp.value = self._filter_query
        inp.focus()

    def stop_filter(self) -> None:
        self._filtering = False
        self._filter_query = ""
        self.query_one("#forms-left").remove_class("filtering")
        self._rebuild_apps(self._current_app)
        self.query_one("#forms-apps", SpineList).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "filter-input":
            return
        self._filter_query = event.value
        self._rebuild_apps(self._current_app)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id != "filter-input":
            return
        self._filtering = False
        self.query_one("#forms-left").remove_class("filtering")
        if self._current_app:
            self._focus_pane("items")
        else:
            self.query_one("#forms-apps", SpineList).focus()

    def refresh_labels(self) -> None:
        self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
        self.query_one("#forms-left-head", Static).update(self._left_head_text())
        self._refresh_right(self.query_one("#forms-items", SpineList).highlighted)


class FormsScreen(Screen):
    """Standalone wrapper around FormsPane (keeps direct launch & tests clean)."""

    def __init__(
        self,
        initial_app: Optional[str] = None,
        on_action: Optional[Callable[[str, str, Optional[str], Optional[str]], object]] = None,
    ):
        super().__init__()
        self._initial_app = initial_app
        self._on_action = on_action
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

    def compose(self) -> ComposeResult:
        with Vertical(id="stage"):
            yield FormsPane(initial_app=self._initial_app, on_action=self._on_action, id="forms-pane")
            yield make_hint(msg("tui_forms_hint"))

    def on_mount(self) -> None:
        self.query_one("#forms-pane", FormsPane).focus_primary(self._initial_app)

    def _pane(self) -> FormsPane:
        return self.query_one("#forms-pane", FormsPane)

    def action_keys(self) -> None:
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

    def action_switch_pane(self) -> None:
        self._pane().switch_pane()

    def action_pane_left(self) -> None:
        self._pane().pane_left()

    def action_pane_right(self) -> None:
        self._pane().pane_right()

    def action_cursor(self, direction: str) -> None:
        self._pane().cursor(direction)

    def action_activate_item(self) -> None:
        self._pane().activate_item()

    def action_save_form(self) -> None:
        self._pane().save_form()

    def action_edit_form(self) -> None:
        self._pane().edit_form()

    def action_delete_form(self) -> None:
        self._pane().delete_form()

    def action_start_filter(self) -> None:
        self._pane().start_filter()

    def action_back(self) -> None:
        if self._pane().is_filtering():
            self._pane().stop_filter()
            return
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(CANCEL)
