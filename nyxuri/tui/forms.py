"""Dual vertical-spine Form Studio: whole-axis & expandable slot-axis switching."""

from typing import Any, Callable, Dict, List, Optional, Set, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import Input, OptionList, Static

from nyxuri.system.compositors import COMPOSITORS, ordered_compositors
from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.screens import CANCEL
from nyxuri.tui.theme import FORMS_LEFT_W, SPLIT_GAP, STAGE_W
from nyxuri.tui.widgets import SpineList
from nyxuri.tui.forms_model import FormsCacheMixin, _active_forms_map, _discover_form_apps




class FormsPane(FormsCacheMixin, Vertical):
    """Embeddable optically-centered pure-spine Form Studio."""

    def __init__(
        self,
        *,
        initial_app: Optional[str] = None,
        on_action: Optional[Callable[[str, str, Optional[str], Optional[str]], object]] = None,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_hint: Optional[Callable[[str], None]] = None,
        **kwargs: Any,
    ) -> None:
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
        self._visible_apps: List[str] = self._ordered_apps(list(self.apps))
        self._right_entries: List[dict] = []
        self._right_headers: List[int] = []
        self._right_spacers: List[int] = []
        self._active_pane: str = "items" if (initial_app and initial_app in self.apps) else "apps"
        self._current_app: Optional[str] = (
            initial_app if initial_app in self.apps else (self._visible_apps[0] if self._visible_apps else None)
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
            return FORMS_LEFT_W - 2
        return FORMS_LEFT_W - 2

    def _right_content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(26, w - 4)
            if w < 88:
                return max(30, w - 4 - 26 - 4 - 2)
            return STAGE_W - FORMS_LEFT_W - SPLIT_GAP - 2
        return STAGE_W - FORMS_LEFT_W - SPLIT_GAP - 2

    def _left_head_text(self) -> str:
        if not self._visible_apps:
            return msg("tui_ws_group_apps")
        return f"{msg('tui_ws_group_apps')} {len(self._visible_apps)}"

    def _has_options(self, app: str) -> bool:
        return len(self._get_forms(app)) > 1 or bool(self._get_slots(app))

    def _ordered_apps(self, apps: List[str]) -> List[str]:
        comp_order = {c.id: idx for idx, c in enumerate(ordered_compositors())}
        switchable = sorted(
            (a for a in apps if self._has_options(a)),
            key=lambda a: (0 if a in COMPOSITORS else 1, comp_order.get(a, 99), a),
        )
        single = sorted(a for a in apps if not self._has_options(a))
        return switchable + single

    def _app_row(self, app: str) -> Content:
        active = self._active_map.get(app, "default")
        has_options = self._has_options(app)
        total_w = self._left_content_width()
        if active and active != "default":
            tag = truncate_display(active, max(6, total_w - 8))
            tag_w = display_width(tag)
            name = truncate_display(app, max(6, total_w - tag_w - 2))
            gap = max(2, total_w - display_width(name) - tag_w)
            return Content.assemble(name, " " * gap, (tag, "$accent"))
        name = truncate_display(app, total_w)
        return Content.styled(name, "$nyx-dim") if not has_options else Content(name)


    def compose(self) -> ComposeResult:
        self._visible_apps = self._ordered_apps(self._visible_apps)
        if self._current_app not in self._visible_apps:
            self._current_app = self._visible_apps[0] if self._visible_apps else None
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
                yield SpineList(right_rows, right_headers, spacers=right_spacers, inspect_on_click=True, id="forms-items")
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
            self._filtering = False
            self._filter_query = ""
            if self.is_mounted:
                self.query_one("#forms-left").remove_class("filtering")
            self._rebuild_apps(target_app)
            self._active_pane = "items"
        if self.is_mounted:
            target = "#forms-items" if (self._active_pane == "items" and self._right_entries) else "#forms-apps"
            self.query_one(target, SpineList).focus()
            self._sync_focus_styles()

    def footer_hint(self) -> str:
        if not self.is_mounted:
            return msg("tui_foot_forms")
        narrow = bool(self.is_attached and self.app.size.width and self.app.size.width < 60)
        if narrow:
            return "↵/s   ?"
        if self._active_pane == "items":
            entry = self._selected_right_entry()
            if entry:
                if entry.get("kind") == "form" and entry.get("source") == "user":
                    return msg("tui_foot_forms_user")
                if entry.get("kind") == "slot":
                    return msg("tui_foot_forms_slot")
                if entry.get("kind") in ("form", "variant"):
                    return msg("tui_foot_forms_apply")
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
        filtered = [a for a in self.apps if not needle or needle in a.casefold()]
        self._visible_apps = self._ordered_apps(filtered)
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

    def on_descendant_focus(self, event: Any) -> None:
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
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, app, target, value), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, app: str, target: Optional[str], value: Optional[str]) -> None:
        from nyxuri.tui.flows.core import Cancelled, LoadingAborted

        try:
            self.on_action(verb, app, target, value)
        except LoadingAborted:
            try:
                self.app.call_from_thread(self.reload_app_in_place, app)
            except RuntimeError:
                pass
            return
        except Cancelled:
            try:
                self.app.call_from_thread(self.app.exit, CANCEL)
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

    def _warn_need_user_form(self) -> None:
        entry = self._selected_right_entry() if self._active_pane == "items" else None
        key = (
            "tui_forms_need_user"
            if (entry and entry.get("kind") == "form" and entry.get("source") != "user")
            else "tui_forms_select_user_first"
        )
        text = msg(key)
        self.query_one("#forms-meta", Static).update(text)
        if self.on_status:
            self.on_status("warn", text)

    def edit_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            self._warn_need_user_form()
            return
        self._dispatch("edit", pair[0], pair[1], None)

    def delete_form(self) -> None:
        if self._busy or self._filtering or not self._current_app:
            return
        pair = self._focused_user_form()
        if pair is None:
            self._warn_need_user_form()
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
        if self._current_app:
            self._focus_pane("items")
        else:
            self.query_one("#forms-apps", SpineList).focus()

    def refresh_labels(self) -> None:
        self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
        self.query_one("#forms-left-head", Static).update(self._left_head_text())
        self._refresh_right(self.query_one("#forms-items", SpineList).highlighted)
