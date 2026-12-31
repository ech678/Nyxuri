"""Main 4-workspace borderless TUI shell: Overview, Plugins, Forms, System."""

from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import ContentSwitcher, Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import pad_display, truncate_display
from nyxuri.tui.screens import CANCEL, KeymapScreen, Wordmark
from nyxuri.tui.forms import FormsPane
from nyxuri.tui.system_pane import SystemPane
from nyxuri.tui.widgets import NavStrip, SpineList, ToastFooter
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
NON_TUI_VERBS = frozenset({"help", "test", "enable", "disable", "tool"})


class OverviewPane(Vertical):
    """Centered plush wordmark + quiet 3-group vertical-spine overview."""

    def __init__(
        self,
        session: Any,
        *,
        on_navigate: Callable[..., None],
        on_status: Callable[[str, str], None],
        on_busy: Callable[[str], None],
        on_lang: Callable[[], None],
        **kwargs: Any,
    ) -> None:
        super().__init__(**kwargs)
        self.session = session
        self.on_navigate = on_navigate
        self.on_status = on_status
        self.on_busy = on_busy
        self.on_lang = on_lang
        self._theme_mode = ""
        self._shell_name = "noctalia"
        self._shell_running = False
        self._issues: List[Tuple[str, str]] = []  # (uid, "Drifted" | "Ghost")
        self._actions: List[Optional[Tuple[str, str]]] = []
        self._spacers: List[int] = []
        self._busy = False

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            avail = self.app.size.width - (4 if self.app.size.width < 60 else 6) - 2
            return max(26, min(42, avail))
        return 42

    def _build_rows(self) -> Tuple[List[Content], List[int]]:
        from nyxuri.system.i18n import get_lang
        from nyxuri.system.width import display_width

        rows: List[Content] = []
        self._actions = []
        self._spacers = []
        total_w = self._content_width()

        def _kv(label: str, right_parts: List[Any], right_w: int) -> Content:
            lw = min(18, max(8, total_w - right_w - 2))
            left = pad_display(truncate_display(label, lw), lw)
            gap = max(2, total_w - lw - right_w)
            return Content.assemble(left, " " * gap, *right_parts)

        def _spacer() -> None:
            self._spacers.append(len(rows))
            rows.append(Content(""))
            self._actions.append(None)

        # Group 1: quick live controls
        theme_disp = (
            msg("tui_theme_val_dark")
            if self._theme_mode == "dark"
            else (msg("tui_theme_val_light") if self._theme_mode == "light" else "—")
        )
        rows.append(_kv(msg("tui_ov_theme"), [(theme_disp, "$nyx-dim")], display_width(theme_disp)))
        self._actions.append(("theme", ""))

        shell_label = truncate_display(self._shell_name, max(8, total_w - 14))
        if self._shell_running:
            shell_parts: List[Any] = [("• ", "$success"), (shell_label, "$nyx-dim")]
            shell_w = 2 + display_width(shell_label)
        else:
            shell_parts = [(shell_label, "$nyx-dim")]
            shell_w = display_width(shell_label)
        rows.append(_kv(msg("tui_ov_shell"), shell_parts, shell_w))
        self._actions.append(("shell", ""))

        lang_disp = "中文" if get_lang() == "zh" else "EN"
        rows.append(_kv(msg("tui_ov_lang"), [(lang_disp, "$nyx-dim")], display_width(lang_disp)))
        self._actions.append(("lang", ""))

        _spacer()

        # Group 2: core actions
        for action_id, label_key in (
            ("update", "tui_ov_update"),
            ("install", "tui_ov_install"),
            ("doctor", "tui_ov_doctor"),
        ):
            rows.append(Content(msg(label_key)))
            self._actions.append((action_id, ""))

        # Group 3: attention items (only ! and status tag carry warning color)
        if self._issues:
            _spacer()
            for uid, status in self._issues[:6]:
                tag = msg("tui_ws_audit_drifted") if status == "Drifted" else msg("tui_ws_audit_ghost")
                tag_w = display_width(tag)
                max_uid_w = max(8, total_w - tag_w - 4)
                uid_disp = truncate_display(uid, max_uid_w)
                used = 2 + display_width(uid_disp)
                gap = max(2, total_w - used - tag_w)
                rows.append(Content.assemble(("! ", "$warning"), uid_disp, " " * gap, (tag, "$warning")))
                self._actions.append(("issue", uid))

        return rows, self._spacers

    def compose(self) -> ComposeResult:
        rows, spacers = self._build_rows()
        yield Static("", classes="optical-top")
        yield Wordmark()
        with Horizontal(id="overview-list-center"):
            with Vertical(id="overview-list-wrap"):
                yield SpineList(rows, spacers=spacers, dim_on_blur=False, id="overview-list")
        yield Static("", classes="optical-bottom")

    def on_mount(self) -> None:
        self.refresh_async()

    def on_resize(self) -> None:
        self._rerender()

    def focus_primary(self) -> None:
        if self.is_mounted:
            self.query_one("#overview-list", SpineList).focus()

    def refresh_async(self) -> None:
        self.run_worker(self._probe_worker, thread=True, exit_on_error=False)

    def _probe_worker(self) -> None:
        from nyxuri.tui.flows.install import probe_overview_state

        data = probe_overview_state()
        try:
            self.app.call_from_thread(self._apply_probe, data)
        except RuntimeError:
            pass

    def _apply_probe(self, data: dict) -> None:
        if not self.is_attached:
            return
        self._theme_mode = data.get("theme", "")
        self._shell_name = data.get("shell", "noctalia")
        self._shell_running = bool(data.get("shell_running"))
        self._issues = list(data.get("issues") or [])
        self._rerender()

    def _rerender(self) -> None:
        if not self.is_mounted:
            return
        lst = self.query_one("#overview-list", SpineList)
        cur = lst.highlighted or 0
        rows, spacers = self._build_rows()
        lst.set_items(rows, (), min(cur, len(rows) - 1), spacers=spacers)

    def refresh_labels(self) -> None:
        self._rerender()

    def cursor(self, direction: str) -> None:
        getattr(self.query_one("#overview-list", SpineList), f"action_cursor_{direction}")()

    def nudge(self, delta: int) -> bool:
        """Left/right on theme or language toggles inline; returns True if handled."""
        lst = self.query_one("#overview-list", SpineList)
        idx = lst.highlighted
        if idx is None or not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return False
        kind, _ = self._actions[idx]
        if kind == "theme":
            self._toggle_theme()
            return True
        if kind == "lang":
            self.on_lang()
            return True
        return False

    def activate_selected(self) -> None:
        if self._busy:
            return
        lst = self.query_one("#overview-list", SpineList)
        idx = lst.highlighted
        if idx is None or not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return
        self._run_action_item(*self._actions[idx])

    def _run_action_item(self, kind: str, payload: str) -> None:
        if kind == "theme":
            self._toggle_theme()
        elif kind == "lang":
            self.on_lang()
        elif kind == "issue":
            self.on_navigate("plugins", focus_uid=payload)
        elif kind == "shell":
            from nyxuri.tui.flows.ops import shell

            self._run_bg(lambda: shell(self.session))
        elif kind == "update":
            from nyxuri.tui.flows.upgrade import self_update

            self._run_bg(lambda: self_update(self.session))
        elif kind == "install":
            from nyxuri.tui.flows.install import install

            self._run_bg(lambda: install(self.session))
        elif kind == "doctor":
            self.on_navigate("system", sub="doctor")

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "overview-list" or self._busy:
            return
        idx = event.option_index
        if not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return
        self._run_action_item(*self._actions[idx])

    def _toggle_theme(self) -> None:
        if self._busy:
            return
        self._busy = True
        self.on_busy(msg("tui_switching"))

        def _work() -> None:
            from nyxuri.tui.flows.install import toggle_theme_inline

            ok, new_mode = toggle_theme_inline()
            try:
                self.app.call_from_thread(self._on_theme_done, ok, new_mode)
            except RuntimeError:
                pass

        self.run_worker(_work, thread=True, exit_on_error=False)

    def _on_theme_done(self, ok: bool, new_mode: str) -> None:
        self._busy = False
        if ok and new_mode in ("dark", "light"):
            self._theme_mode = new_mode
            self._rerender()
            label = msg("tui_theme_val_dark") if new_mode == "dark" else msg("tui_theme_val_light")
            self.on_status("ok", label)
        else:
            self.on_status("fail", msg("tui_failed"))

    def _run_bg(self, fn: Callable[[], None]) -> None:
        self._busy = True

        def _wrap() -> None:
            from nyxuri.tui.flows.core import Cancelled, LoadingAborted

            try:
                fn()
            except LoadingAborted:
                return
            except Cancelled:
                try:
                    self.app.call_from_thread(self.app.exit, CANCEL)
                except RuntimeError:
                    pass
                return
            finally:
                self._busy = False
            self.refresh_async()

        self.run_worker(_wrap, thread=True, exit_on_error=False)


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
        return "?"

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

    def switch_to(self, tab: str, *, focus_uid: Optional[str] = None, initial_app: Optional[str] = None, sub: Optional[str] = None) -> None:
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
        from nyxuri.tui.flows.repos import (
            add_repo,
            edit_repo,
            refresh_repos,
            remove_repo,
            restore_official_repo,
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
        elif verb == "repo_add":
            add_repo(self.session)
        elif verb == "repo_edit":
            edit_repo(self.session, uid)
        elif verb == "repo_remove":
            remove_repo(self.session, uid)
        elif verb == "repo_restore_official":
            ok = restore_official_repo(self.session)
            if ok:
                self.app.call_from_thread(self.notify_toast, "ok", msg("tui_repo_restored_official"))
        elif verb == "repo_refresh":
            refresh_repos(self.session, uid)
        elif verb == "repo_refresh_all":
            refresh_repos(self.session)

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
