"""Plugin workshop user-action and event-handler mixin."""

from typing import Any, Dict

from textual.widgets import Input, OptionList

from nyxuri.system.i18n import msg
from nyxuri.tui.repos_ui import is_entry_installed
from nyxuri.tui.screens import CANCEL
from nyxuri.tui.widgets import FilterStrip, SpineList
from nyxuri.tui.workshop_model import PLUGIN_TABS


class PluginsActionsMixin:
    """Action dispatch, filter, tab cycling, and repo toggle handlers for PluginsPane."""

    def cycle_tab(self, delta: int) -> None:
        if self._filtering and isinstance(self.screen.focused, Input):
            return
        idx = (PLUGIN_TABS.index(self._active_tab) + delta) % len(PLUGIN_TABS)
        self._active_tab = PLUGIN_TABS[idx]
        self._refresh_repo_data()
        self.query_one("#plugins-left").set_class(bool(self._filtering or self._filter_query), "filtering")
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items(), self._active_tab)
        self._populate_list(self._focus_uid)
        self.query_one("#plugins-list", SpineList).focus()

    def refresh_audit(self) -> None:
        if self._busy:
            return
        if self._active_tab == "browse":
            if not any(r.get("enabled") for r in self._repos):
                if self.on_status:
                    self.on_status("warn", msg("tui_repo_sync_none"))
                return
            self._dispatch("repo_refresh_all", "")
            return
        if self._active_tab == "repos":
            repo = self._selected_repo()
            if repo:
                self._dispatch("repo_refresh", repo["slug"])
            else:
                self._dispatch("repo_refresh_all", "")
            return
        self._audit_revision += 1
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
            except (OSError, ValueError, KeyError, TypeError, RuntimeError) as exc:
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
            from nyxuri.tui.flows.repos import toggle_repo_inline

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
                if uid in getattr(self, "_residues", ()):
                    self._dispatch("clean_residue", uid)
                    return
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
        except (OSError, ValueError, KeyError, TypeError):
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
        if uid in getattr(self, "_residues", ()):
            self._dispatch("clean_residue", uid)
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
        if uid in getattr(self, "_residues", ()):
            if verb == "remove_plugin":
                self._dispatch("clean_residue", uid)
            return
        if verb == "sync_config":
            if self.origins.get(uid) == "official":
                self._dispatch("sync_config", uid)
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
            return
        self._busy = True
        self.run_worker(lambda: self._run_action(verb, payload), thread=True, exit_on_error=False)

    def _run_action(self, verb: str, payload: Any) -> None:
        from nyxuri.tui.flows.core import Cancelled, LoadingAborted

        try:
            self.on_action(verb, payload)
        except LoadingAborted:
            try:
                self.app.call_from_thread(self.reload_in_place, None, re_audit=False)
            except RuntimeError:
                pass
            return
        except Cancelled:
            try:
                self.app.call_from_thread(self.app.exit, CANCEL)
            except RuntimeError:
                pass
            return
        focus_uid = payload if isinstance(payload, str) and verb in ("on", "off", "use", "doctor", "sync_config") else None
        try:
            self.app.call_from_thread(self.reload_in_place, focus_uid, re_audit=verb in ("on", "off", "add", "add_entry", "update_plugin", "update_all", "remove_plugin", "sync_config", "clean_residue"))
        except RuntimeError:
            pass

    def active_tab(self) -> str:
        return self._active_tab

    def refresh_labels(self) -> None:
        self._refresh_repo_data()
        self.query_one("#plugins-filter", FilterStrip).update_items(self._filter_items())
        self.query_one("#filter-input", Input).placeholder = msg("tui_filter_placeholder")
        self._populate_list(self._focus_uid)
