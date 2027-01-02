"""Main 4-workspace borderless TUI shell: Overview, Plugins, Forms, System."""

from typing import Any, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.screen import Screen
from textual.widgets import ContentSwitcher, Input

from nyxuri.state import store
from nyxuri.system.i18n import msg
from nyxuri.tui.screens import CANCEL, KeymapScreen
from nyxuri.tui.overview_pane import OverviewPane
from nyxuri.tui.forms import FormsPane
from nyxuri.tui.system_pane import SystemPane
from nyxuri.tui.widgets import NavStrip, ToastFooter
from nyxuri.tui.workshop import PluginsPane

TABS = ("overview", "plugins", "forms", "system")

WORKSPACE_VERBS = {
    "list": "plugins",
    "on": "plugins",
    "off": "plugins",
    "use": "forms",
    "repo": "plugins",
    "add": "plugins",
    "remove": "plugins",
    "update": "overview",
    "install": "overview",
    "deps": "system",
    "pkg": "system",
    "theme": "overview",
    "shell": "overview",
    "clean": "system",
    "snapshot": "system",
    "rollback": "system",
    "uninstall": "system",
    "doctor": "system",
    "bug": "system",
}
NON_TUI_VERBS = frozenset({"help", "test", "preview", "enable", "disable", "tool"})




class WorkspaceScreen(Screen):
    """Top-level borderless 4-workspace TUI shell."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("q", "quit_app", show=False),
        Binding("escape", "escape_action", show=False),
        Binding("bracketleft", "cycle_ws(-1)", show=False),
        Binding("bracketright", "cycle_ws(1)", show=False),
        Binding("1", "goto_ws('overview')", show=False),
        Binding("2", "goto_ws('plugins')", show=False),
        Binding("3", "goto_ws('forms')", show=False),
        Binding("4", "goto_ws('system')", show=False),
        Binding("L", "toggle_lang", show=False),
        Binding("question_mark", "keys", show=False),
        # Navigation / contextual keys routed to active pane
        Binding("j,down", "cursor('down')", show=False),
        Binding("k,up", "cursor('up')", show=False),
        Binding("h,left", "dir(-1)", show=False),
        Binding("l,right", "dir(1)", show=False),
        Binding("tab", "pane_tab", show=False),
        Binding("space", "pane_space", show=False),
        Binding("enter", "pane_enter", show=False),
        Binding("slash", "pane_slash", show=False),
        Binding("o", "pane_key('o')", show=False),
        Binding("f", "pane_key('f')", show=False),
        Binding("u", "pane_key('u')", show=False),
        Binding("d", "pane_key('d')", show=False),
        Binding("a", "pane_key('a')", show=False),
        Binding("U", "pane_key('U')", show=False),
        Binding("x", "pane_key('x')", show=False),
        Binding("r", "pane_key('r')", show=False),
        Binding("R", "pane_key('R')", show=False),
        Binding("M", "pane_key('M')", show=False),
        Binding("s", "pane_key('s')", show=False),
        Binding("e", "pane_key('e')", show=False),
        Binding("c", "pane_key('c')", show=False),
        Binding("n", "pane_key('n')", show=False),
        Binding("i", "pane_key('i')", show=False),
        Binding("v", "pane_key('v')", show=False),
        Binding("b", "pane_key('b')", show=False),
    ]

    def __init__(self, session: Any) -> None:
        super().__init__()
        self.session = session
        self.active_tab = "overview"
        self.busy = False
        self._plugins_stale = False

    def _nav_items(self) -> List[Tuple[str, str]]:
        return [
            ("overview", msg("tui_nav_overview")),
            ("plugins", msg("tui_nav_plugins")),
            ("forms", msg("tui_nav_forms")),
            ("system", msg("tui_nav_system")),
        ]

    def _footer_hint_for(self, tab: str) -> str:
        if tab == "plugins":
            if self.is_attached:
                try:
                    return self.query_one("#tab-plugins", PluginsPane).footer_hint()
                except (LookupError, RuntimeError, ValueError, AttributeError):
                    pass
            return msg("tui_foot_plugins")
        if tab == "forms":
            if self.is_attached:
                try:
                    return self.query_one("#tab-forms", FormsPane).footer_hint()
                except (LookupError, RuntimeError, ValueError, AttributeError):
                    pass
            return msg("tui_foot_forms")
        if tab == "system":
            if self.is_attached:
                try:
                    return self.query_one("#tab-system", SystemPane).footer_hint()
                except (LookupError, RuntimeError, ValueError, AttributeError):
                    pass
            return msg("tui_foot_system")
        narrow = bool(self.is_attached and self.app.size.width and self.app.size.width < 60)
        return msg("tui_foot_overview_narrow" if narrow else "tui_foot_overview")

    def _sync_footer_hint(self, text: Optional[str] = None) -> None:
        if self.is_attached:
            hint = text if text is not None else self._footer_hint_for(self.active_tab)
            self.query_one("#toast-footer", ToastFooter).set_hint(hint)

    def compose(self) -> ComposeResult:
        with Vertical(id="stage"):
            yield NavStrip(self._nav_items(), self.active_tab, id="top-nav")
            with ContentSwitcher(initial="tab-overview", id="ws-switcher"):
                yield OverviewPane(
                    self.session,
                    on_navigate=self.switch_to,
                    on_status=self.notify_toast,
                    on_busy=self.begin_inline,
                    on_lang=self.action_toggle_lang,
                    id="tab-overview",
                )
                yield PluginsPane(
                    cache=self.session.workshop_cache,
                    on_action=self.plugin_action,
                    on_open_forms=lambda uid: self.switch_to("forms", initial_app=uid),
                    on_status=self.notify_toast,
                    on_busy=self.begin_inline,
                    on_clear_busy=self.cancel_inline,
                    on_hint=lambda h: self._sync_footer_hint(h) if self.active_tab == "plugins" else None,
                    id="tab-plugins",
                )
                yield FormsPane(
                    on_action=self.form_action,
                    on_status=self.notify_toast,
                    on_hint=lambda h: self._sync_footer_hint(h) if self.active_tab == "forms" else None,
                    id="tab-forms",
                )
                yield SystemPane(
                    self.session,
                    on_status=self.notify_toast,
                    on_changed=self.refresh_all,
                    on_sub_change=lambda _sub: self._sync_footer_hint() if self.active_tab == "system" else None,
                    id="tab-system",
                )
            yield ToastFooter(self._footer_hint_for(self.active_tab), id="toast-footer")

    def on_mount(self) -> None:
        self.query_one("#tab-overview", OverviewPane).focus_primary()

    def _input_focused(self) -> bool:
        return isinstance(self.focused, Input)

    def notify_toast(self, kind: str, text: str) -> None:
        if self.is_attached:
            self.query_one("#toast-footer", ToastFooter).show_toast(kind, text)

    def begin_inline(self, label: str) -> None:
        if self.is_attached:
            self.query_one("#toast-footer", ToastFooter).begin_inline(label)

    def cancel_inline(self) -> None:
        if self.is_attached:
            self.query_one("#toast-footer", ToastFooter).cancel_inline()

    def switch_to(self, tab: str, *, focus_uid: Optional[str] = None, initial_app: Optional[str] = None, sub: Optional[str] = None, initial_tab: Optional[str] = None) -> None:
        if tab not in TABS:
            return
        self.active_tab = tab
        self.query_one("#top-nav", NavStrip).set_active(tab)
        self.query_one("#ws-switcher", ContentSwitcher).current = f"tab-{tab}"
        self.query_one("#toast-footer", ToastFooter).set_hint(self._footer_hint_for(tab))
        if tab == "overview":
            pane = self.query_one("#tab-overview", OverviewPane)
            pane.focus_primary()
        elif tab == "plugins":
            pane = self.query_one("#tab-plugins", PluginsPane)
            if initial_tab:
                pane.focus_tab(initial_tab)
            if self._plugins_stale:
                self._plugins_stale = False
                pane.reload_in_place(focus_uid, re_audit=False)
            pane.focus_primary(focus_uid)
        elif tab == "forms":
            pane = self.query_one("#tab-forms", FormsPane)
            pane.focus_primary(initial_app)
        elif tab == "system":
            pane = self.query_one("#tab-system", SystemPane)
            pane.focus_primary(sub)

    def refresh_all(self) -> None:
        if not self.is_attached:
            return
        self.query_one("#top-nav", NavStrip).set_labels(self._nav_items())
        self.query_one("#toast-footer", ToastFooter).set_hint(self._footer_hint_for(self.active_tab))
        self.query_one("#tab-overview", OverviewPane).refresh_labels()
        self.query_one("#tab-overview", OverviewPane).refresh_async()
        self.query_one("#tab-plugins", PluginsPane).refresh_labels()
        self.query_one("#tab-forms", FormsPane).refresh_labels()
        self.query_one("#tab-system", SystemPane).refresh_labels()

    def _plugin_extra_action(self, verb: str, uid: str) -> None:
        from nyxuri.tui.flows.repos import (
            add_repo,
            edit_repo,
            refresh_repos,
            remove_repo,
            restore_official_repo,
        )

        if verb == "repo_add":
            add_repo(self.session)
        elif verb == "repo_edit":
            edit_repo(self.session, uid)
        elif verb == "repo_remove":
            remove_repo(self.session, uid)
        elif verb == "repo_restore_official":
            if restore_official_repo(self.session):
                self.app.call_from_thread(self.notify_toast, "ok", msg("tui_repo_restored_official"))
        elif verb == "repo_refresh":
            refresh_repos(self.session, uid)
        elif verb == "repo_refresh_all":
            refresh_repos(self.session)
        elif verb == "sync_config":
            from nyxuri.tui.flows.upgrade import sync_configs

            sync_configs(self.session, focus_uid=uid)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "clean_residue":
            if self.session.confirm(
                [msg("tui_ws_residue_confirm", uid)],
                [msg("tui_choice_cancel"), msg("tui_ws_act_clean_residue")],
                default=0,
            ) == 1:
                store.forget_plugin(uid)
                self.session.invalidate_workshop(clear_details=True)
                self.app.call_from_thread(self.notify_toast, "ok", msg("tui_ws_residue_cleaned", uid))
                self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)

    def plugin_action(self, verb: str, payload: Any) -> None:
        from nyxuri.tui.flows.install import try_quick_plugin_on
        from nyxuri.tui.flows.plugins import (
            _plugin_doctor,
            _switch_off,
            _switch_on,
            add_plugin,
            remove_plugin,
            update_all_plugins,
            update_plugin,
        )

        uid = payload if isinstance(payload, str) else ""
        if verb == "on":
            self.app.call_from_thread(self.begin_inline, uid)
            inline_done, ok, toast = try_quick_plugin_on(self.session, uid)
            if inline_done:
                self.app.call_from_thread(self.notify_toast, "ok" if ok else "fail", toast)
                self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
                return
            self.app.call_from_thread(self.cancel_inline)
            _switch_on(self.session, uid)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "off":
            _switch_off(self.session, uid)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "use":
            self.app.call_from_thread(self.switch_to, "forms", initial_app=uid)
        elif verb == "doctor":
            _plugin_doctor(self.session, uid)
        elif verb == "add":
            add_plugin(self.session)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "add_entry" and isinstance(payload, dict):
            add_plugin(
                self.session,
                source=str(payload.get("url") or ""),
                subpath=str(payload.get("subpath") or ""),
                ref=str(payload.get("ref") or ""),
                repo_label=str(payload.get("repo_slug") or ""),
            )
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "update_plugin":
            update_plugin(self.session, uid=uid or None)
        elif verb == "update_all":
            update_all_plugins(self.session)
        elif verb == "remove_plugin":
            remove_plugin(self.session, uid=uid or None)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        else:
            self._plugin_extra_action(verb, uid)

    def form_action(self, verb: str, app_name: str, target: Optional[str], value: Optional[str]) -> None:
        from nyxuri.tui.flows.forms import _form_action
        from nyxuri.tui.flows.install import quick_form_apply, quick_slot_apply

        if verb == "apply" and target:
            self.app.call_from_thread(self.begin_inline, f"{app_name} → {target}")
            ok = quick_form_apply(app_name, target)
            self.session.invalidate_workshop()
            if ok:
                self._plugins_stale = True
            self.app.call_from_thread(
                self.notify_toast,
                "ok" if ok else "fail",
                f"{app_name} → {target}" if ok else msg("tui_failed"),
            )
            return
        if verb == "slot" and target and value:
            self.app.call_from_thread(self.begin_inline, f"{target} → {value}")
            ok = quick_slot_apply(app_name, target, value)
            self.session.invalidate_workshop()
            if ok:
                self._plugins_stale = True
            self.app.call_from_thread(
                self.notify_toast,
                "ok" if ok else "fail",
                f"{target} → {value}" if ok else msg("tui_failed"),
            )
            return
        _form_action(self.session, verb, app_name, target, value)
        self._plugins_stale = True

    def on_nav_strip_changed(self, event: NavStrip.Changed) -> None:
        self.switch_to(event.key)

    def action_goto_ws(self, tab: str) -> None:
        if self._input_focused():
            return
        self.switch_to(tab)

    def action_cycle_ws(self, delta: int) -> None:
        if self._input_focused():
            return
        idx = (TABS.index(self.active_tab) + delta) % len(TABS)
        self.switch_to(TABS[idx])

    def action_toggle_lang(self) -> None:
        if self._input_focused():
            return
        from nyxuri.state.store import set_saved_lang
        from nyxuri.system.i18n import get_lang, set_lang

        nxt = "en" if get_lang() == "zh" else "zh"
        set_lang(nxt)
        set_saved_lang(nxt)
        self.refresh_all()
        self.notify_toast("ok", "中文" if nxt == "zh" else "English")

    def action_cursor(self, direction: str) -> None:
        if self.active_tab == "overview":
            self.query_one("#tab-overview", OverviewPane).cursor(direction)
        elif self.active_tab == "plugins":
            self.query_one("#tab-plugins", PluginsPane).cursor(direction)
        elif self.active_tab == "forms":
            self.query_one("#tab-forms", FormsPane).cursor(direction)
        elif self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).cursor(direction)

    def action_dir(self, delta: int) -> None:
        if self._input_focused():
            return
        if self.active_tab == "overview":
            self.query_one("#tab-overview", OverviewPane).nudge(delta)
        elif self.active_tab == "plugins":
            self.query_one("#tab-plugins", PluginsPane).cycle_tab(delta)
        elif self.active_tab == "forms":
            pane = self.query_one("#tab-forms", FormsPane)
            pane.pane_left() if delta < 0 else pane.pane_right()
        elif self.active_tab == "system":
            pane = self.query_one("#tab-system", SystemPane)
            pane.focus_rail() if delta < 0 else pane._focus_content()

    def action_pane_tab(self) -> None:
        if self._input_focused():
            return
        if self.active_tab == "forms":
            self.query_one("#tab-forms", FormsPane).switch_pane()
        elif self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).dispatch_key("tab")
        else:
            self.action_cycle_ws(1)

    def action_pane_space(self) -> None:
        if self._input_focused():
            return
        if self.active_tab == "overview":
            self.query_one("#tab-overview", OverviewPane).activate_selected()
        elif self.active_tab == "plugins":
            self.query_one("#tab-plugins", PluginsPane).toggle_selected()
        elif self.active_tab == "forms":
            self.query_one("#tab-forms", FormsPane).activate_item()
        elif self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).toggle_current_item()

    def action_pane_enter(self) -> None:
        if self._input_focused():
            return
        if self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).handle_enter()

    def action_pane_slash(self) -> None:
        if self._input_focused():
            return
        if self.active_tab == "plugins":
            self.query_one("#tab-plugins", PluginsPane).start_filter()
        elif self.active_tab == "forms":
            self.query_one("#tab-forms", FormsPane).start_filter()
        elif self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).dispatch_key("slash")

    def action_pane_key(self, key: str) -> None:
        if self._input_focused():
            return
        if self.active_tab == "plugins":
            pane = self.query_one("#tab-plugins", PluginsPane)
            tab = pane.active_tab()
            if key == "o" and tab in ("browse", "repos"):
                pane.switch("restore_official")
                return
            mapping = {
                "o": "on",
                "f": "off",
                "u": "use",
                "d": "doctor",
                "a": "add",
                "i": "manual_add",
                "e": "edit_repo",
                "s": "sync_config",
                "c": "check_updates",
                "M": "update_all",
                "U": "update_plugin",
                "x": "remove_plugin",
                "R": "repo_refresh_all",
            }
            if key in mapping:
                pane.switch(mapping[key])
            elif key == "r":
                pane.refresh_audit()
        elif self.active_tab == "forms":
            pane = self.query_one("#tab-forms", FormsPane)
            if key == "s":
                pane.save_form()
            elif key == "e":
                pane.edit_form()
            elif key == "x":
                pane.delete_form()
        elif self.active_tab == "system":
            self.query_one("#tab-system", SystemPane).dispatch_key(key)

    def action_escape_action(self) -> None:
        if self.active_tab == "plugins":
            pane = self.query_one("#tab-plugins", PluginsPane)
            if pane.is_filtering():
                pane.stop_filter()
                return
        if self.active_tab == "forms":
            pane = self.query_one("#tab-forms", FormsPane)
            if pane.is_filtering():
                pane.stop_filter()
                return
        if self.active_tab == "system":
            sp = self.query_one("#tab-system", SystemPane)
            if sp.is_pkg_filtering():
                sp.stop_pkg_filter()
                return
            if isinstance(self.focused, Input):
                sp.focus_rail()
                return
        if self.active_tab != "overview":
            self.switch_to("overview")
            return
        self.app.exit(0)

    def action_keys(self) -> None:
        if self._input_focused():
            return
        rows = [
            ("1-4 / [ ]", msg("tui_km_pages")),
            ("↑↓ / jk", msg("tui_km_move")),
            ("←→ / hl", msg("tui_km_tabs")),
            ("L", msg("tui_km_lang")),
        ]
        if self.active_tab == "plugins":
            tab = self.query_one("#tab-plugins", PluginsPane).active_tab()
            if tab == "browse":
                rows.extend([
                    ("space / a / i / r / o", msg("tui_km_browse")),
                    ("/", msg("tui_km_filter")),
                ])
            elif tab == "repos":
                rows.extend([
                    ("space / a / e / x / r / R", msg("tui_km_repos")),
                    ("o", msg("tui_ws_act_restore_official")),
                    ("/", msg("tui_km_filter")),
                ])
            else:
                rows.extend([
                    ("space / ↵", msg("tui_km_toggle")),
                    ("o / f", f"{msg('tui_km_enable')} / {msg('tui_km_disable')}"),
                    ("u / d", f"{msg('tui_km_form')} / {msg('tui_km_info')}"),
                    ("a / c / U / M / x", msg("tui_km_third")),
                    ("/ / r", f"{msg('tui_km_filter')} / {msg('tui_km_refresh')}"),
                ])
        elif self.active_tab == "forms":
            rows.extend([
                ("tab / ←→", msg("tui_km_panes")),
                ("↵ / space", msg("tui_km_apply")),
                ("s / e / x", f"{msg('tui_km_save')} / {msg('tui_km_edit')} / {msg('tui_km_delete')}"),
                ("/", msg("tui_km_filter")),
            ])
        elif self.active_tab == "system":
            sub = self.query_one("#tab-system", SystemPane)._active_sub
            rows.append(("tab / ←→", msg("tui_km_panes")))
            if sub == "snap":
                rows.append(("c / r / x", msg("tui_km_snap")))
            elif sub == "deps":
                rows.append(("space / ↵", msg("tui_km_deps_action")))
            elif sub == "pkg":
                rows.append(("v / / / i / U", msg("tui_km_pkg")))
            elif sub == "clean":
                rows.append(("space / ↵", msg("tui_km_clean_action")))
                rows.append(("n / r", msg("tui_km_clean")))
            elif sub == "doctor":
                rows.append(("r / ↵,f / b", msg("tui_km_doctor")))
            elif sub == "uninstall":
                rows.append(("↵", msg("tui_km_confirm")))
        rows.append(("q", msg("tui_km_quit")))
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), rows))

    def action_quit_app(self) -> None:
        if self._input_focused():
            return
        self.app.exit(0)

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)
