"""Main 4-workspace borderless TUI shell: Overview, Plugins, Forms, System."""

from typing import Any, Callable, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import ContentSwitcher, Input, OptionList, Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import pad_display, truncate_display
from nyxuri.tui.app import CANCEL, KeymapScreen, Wordmark
from nyxuri.tui.forms import FormsPane
from nyxuri.tui.system_pane import SystemPane
from nyxuri.tui.widgets import NavStrip, SpineList, ToastFooter
from nyxuri.tui.workshop import PluginsPane

TABS = ("overview", "plugins", "forms", "system")


class OverviewPane(Vertical):
    """Centered plush wordmark + quiet 3-group vertical-spine overview."""

    def __init__(
        self,
        session,
        *,
        on_navigate: Callable[..., None],
        on_status: Callable[[str, str], None],
        on_busy: Callable[[str], None],
        on_lang: Callable[[], None],
        **kwargs,
    ):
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

    def _build_rows(self) -> Tuple[List[Content], List[int]]:
        from nyxuri.system.i18n import get_lang

        rows: List[Content] = []
        self._actions = []
        self._spacers = []

        def _kv(label: str, val: str, *, accent: bool = False, warn: bool = False) -> Content:
            from nyxuri.system.width import display_width

            lw = 24
            left = pad_display(truncate_display(label, lw), lw)
            right_w = 24
            right = truncate_display(val, right_w)
            pad = " " * max(2, 54 - lw - display_width(right))
            style = "$warning" if warn else ("$accent" if accent else "$nyx-dim")
            return Content.assemble(left, pad, (right, style))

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
        rows.append(_kv(msg("tui_ov_theme"), theme_disp))
        self._actions.append(("theme", ""))

        shell_disp = self._shell_name
        if self._shell_running:
            shell_disp = f"{self._shell_name}  ●"
        rows.append(_kv(msg("tui_ov_shell"), shell_disp))
        self._actions.append(("shell", ""))

        lang_disp = "中文" if get_lang() == "zh" else "EN"
        rows.append(_kv(msg("tui_ov_lang"), lang_disp))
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

        # Group 3: attention items (shown only when audit finds drift/ghost)
        if self._issues:
            from nyxuri.system.width import display_width

            _spacer()
            for uid, status in self._issues[:6]:
                tag = msg("tui_ws_audit_drifted") if status == "Drifted" else msg("tui_ws_audit_ghost")
                left_label = f"! {uid}"
                left_col = pad_display(truncate_display(left_label, 24), 24)
                pad = " " * max(2, 54 - 24 - display_width(tag))
                rows.append(Content.assemble((left_col, "$warning"), pad, (tag, "$warning")))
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

    def focus_primary(self) -> None:
        if self.is_mounted:
            self.query_one("#overview-list", SpineList).focus()

    def refresh_async(self) -> None:
        self.run_worker(self._probe_worker, thread=True, exit_on_error=False)

    def _probe_worker(self) -> None:
        from nyxuri.tui.flow import probe_overview_state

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

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "overview-list" or self._busy:
            return
        idx = event.option_index
        if not (0 <= idx < len(self._actions)) or self._actions[idx] is None:
            return
        kind, payload = self._actions[idx]
        if kind == "theme":
            self._toggle_theme()
        elif kind == "lang":
            self.on_lang()
        elif kind == "issue":
            self.on_navigate("plugins", focus_uid=payload)
        elif kind == "shell":
            self._run_bg(lambda: __import__("nyxuri.tui.flow", fromlist=["shell"]).shell(self.session))
        elif kind == "update":
            self._run_bg(lambda: __import__("nyxuri.tui.flow", fromlist=["self_update"]).self_update(self.session))
        elif kind == "install":
            self._run_bg(lambda: __import__("nyxuri.tui.flow", fromlist=["install"]).install(self.session))
        elif kind == "doctor":
            self.on_navigate("system", sub="doctor")

    def _toggle_theme(self) -> None:
        if self._busy:
            return
        self._busy = True
        self.on_busy(msg("tui_switching"))

        def _work() -> None:
            from nyxuri.tui.flow import toggle_theme_inline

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
            from nyxuri.tui.flow import Cancelled

            try:
                fn()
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
        Binding("s", "pane_key('s')", show=False),
        Binding("e", "pane_key('e')", show=False),
        Binding("c", "pane_key('c')", show=False),
        Binding("n", "pane_key('n')", show=False),
        Binding("i", "pane_key('i')", show=False),
        Binding("v", "pane_key('v')", show=False),
        Binding("b", "pane_key('b')", show=False),
    ]

    def __init__(self, session):
        super().__init__()
        self.session = session
        self.active_tab = "overview"
        self.busy = False

    def _nav_items(self) -> List[Tuple[str, str]]:
        return [
            ("overview", msg("tui_nav_overview")),
            ("plugins", msg("tui_nav_plugins")),
            ("forms", msg("tui_nav_forms")),
            ("system", msg("tui_nav_system")),
        ]

    def _footer_hint_for(self, tab: str) -> str:
        if tab == "plugins":
            return msg("tui_foot_plugins")
        if tab == "forms":
            return msg("tui_foot_forms")
        if tab == "system":
            return msg("tui_foot_system")
        return "?"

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
                    on_action=self._plugin_action,
                    on_open_forms=lambda uid: self.switch_to("forms", initial_app=uid),
                    on_status=self.notify_toast,
                    on_busy=self.begin_inline,
                    id="tab-plugins",
                )
                yield FormsPane(
                    on_action=self._form_action,
                    on_status=self.notify_toast,
                    id="tab-forms",
                )
                yield SystemPane(
                    self.session,
                    on_status=self.notify_toast,
                    on_busy=self.begin_inline,
                    on_changed=self.refresh_all,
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

    def _plugin_action(self, verb: str, uid: str) -> None:
        from nyxuri.tui import flow

        if verb == "on":
            self.app.call_from_thread(self.begin_inline, uid)
            inline_done, ok, toast = flow.try_quick_plugin_on(self.session, uid)
            if inline_done:
                self.app.call_from_thread(self.notify_toast, "ok" if ok else "fail", toast)
                self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
                return
            flow._switch_on(self.session, uid)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "off":
            flow._switch_off(self.session, uid)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "use":
            self.app.call_from_thread(self.switch_to, "forms", initial_app=uid)
        elif verb == "doctor":
            flow._plugin_doctor(self.session, uid)
        elif verb == "add":
            flow.add_plugin(self.session)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)
        elif verb == "update_plugin":
            flow.update_plugin(self.session)
        elif verb == "remove_plugin":
            flow.remove_plugin(self.session)
            self.app.call_from_thread(self.query_one("#tab-overview", OverviewPane).refresh_async)

    def _form_action(self, verb: str, app_name: str, target: Optional[str], value: Optional[str]) -> None:
        from nyxuri.tui import flow

        if verb == "apply" and target:
            self.app.call_from_thread(self.begin_inline, f"{app_name} → {target}")
            ok = flow.quick_form_apply(app_name, target)
            self.session.invalidate_workshop()
            self.app.call_from_thread(
                self.notify_toast,
                "ok" if ok else "fail",
                f"{app_name} → {target}" if ok else msg("tui_failed"),
            )
            return
        if verb == "slot" and target and value:
            self.app.call_from_thread(self.begin_inline, f"{target} → {value}")
            ok = flow.quick_slot_apply(app_name, target, value)
            self.session.invalidate_workshop()
            self.app.call_from_thread(
                self.notify_toast,
                "ok" if ok else "fail",
                f"{target} → {value}" if ok else msg("tui_failed"),
            )
            return
        flow._form_action(self.session, verb, app_name, target, value)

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
        from nyxuri.system.i18n import get_lang, set_lang

        nxt = "en" if get_lang() == "zh" else "zh"
        set_lang(nxt, persist=True)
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
        if self.active_tab == "plugins":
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
            mapping = {
                "o": "on",
                "f": "off",
                "u": "use",
                "d": "doctor",
                "a": "add",
                "U": "update_plugin",
                "x": "remove_plugin",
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
        if self.active_tab == "system" and isinstance(self.focused, Input):
            self.query_one("#tab-system", SystemPane).focus_rail()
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
            rows.extend([
                ("space / ↵", msg("tui_km_toggle")),
                ("o / f", f"{msg('tui_km_enable')} / {msg('tui_km_disable')}"),
                ("u / d", f"{msg('tui_km_form')} / {msg('tui_km_info')}"),
                ("a / U / x", msg("tui_km_third")),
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
            rows.extend([
                ("tab / ←→", msg("tui_km_panes")),
                ("c / r / k / x", msg("tui_km_snap")),
                ("v / i / U", msg("tui_km_pkg")),
                ("n / b", msg("tui_km_clean_bug")),
            ])
        rows.append(("q", msg("tui_km_quit")))
        self.app.push_screen(KeymapScreen(msg("tui_keymap_title"), rows))

    def action_quit_app(self) -> None:
        if self._input_focused():
            return
        self.app.exit(0)

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)
