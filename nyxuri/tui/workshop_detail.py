"""Plugin workshop inspector/detail rendering mixin."""

from typing import Any, Dict, List, Optional, Tuple

from textual.content import Content
from textual.widgets import Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.repos_ui import (
    format_origin_text,
    format_timestamp,
    is_entry_installed,
    localized_desc,
)
from nyxuri.tui.workshop_model import DetailInfo, detail_info


class PluginsDetailMixin:
    """Inspector detail and footer-hint rendering for PluginsPane."""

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
                if not repo:
                    return f"a {msg('tui_ws_act_install')}   ?"
                return f"space {msg('tui_ws_act_off' if repo.get('enabled') else 'tui_ws_act_on')}   ?"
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
        if entry.get("support") == "experimental":
            badge_parts.extend([(msg("support_experimental"), "$warning"), "  "])
        elif entry.get("official"):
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

    def _render_detail_status(self, uid: str, info: DetailInfo) -> None:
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
            state_val, show_state = Content.styled(self._warn_text, "$warning"), True
        elif info.audit == "Drifted":
            state_val, show_state = Content.styled(f"! {msg('tui_ws_detail_drifted')}", "$warning"), True
        elif info.audit == "Ghost":
            state_val, show_state = Content.styled(f"! {msg('tui_ws_detail_ghost')}", "$warning"), True
        elif info.privilege:
            state_val, show_state = Content.styled(msg("tui_detail_privilege"), "$nyx-dim"), True
        self._set_insp_row("insp-row-state", "insp-state", state_val, show_state, key_id="insp-key-state", key_text=msg("tui_insp_state"))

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
        for sel, key in (("#insp-row-path Static.insp-key", "tui_insp_path"), ("#insp-row-form Static.insp-key", "tui_insp_form"), ("#insp-row-pkg Static.insp-key", "tui_insp_pkg"), ("#insp-row-dep Static.insp-key", "tui_insp_dep")):
            self.query_one(sel, Static).update(msg(key))
        info = self._get_detail_info(uid)
        rec = self.recs.get(uid) or {}
        on = rec.get("state") == "enabled"
        form = rec.get("form") or "default"
        title_w.update(uid)
        badge_parts: List[Any] = [(msg("tui_ws_origin_third_party"), "$accent"), "  "] if info.origin == "third-party" else []
        badge_parts.extend([("◉ ", "$success") if on else ("◯ ", "$nyx-dim"), (msg("tui_ws_act_on" if on else "tui_ws_act_off"), "$foreground" if on else "$nyx-dim")])
        badge_w.update(Content.assemble(*badge_parts))
        summary_w.update(info.summary)
        summary_w.display = bool(info.summary)
        self._set_insp_row("insp-row-path", "insp-path", info.path, bool(info.path))
        show_form_row = info.form_count > 1 or (on and form != "default")
        f_parts: List[Any] = []
        if show_form_row:
            for i, fname in enumerate(info.forms if info.forms else (form,)):
                if i:
                    f_parts.append("  ")
                f_parts.append((fname, ("$foreground bold" if on else "$foreground") if fname == form else "$nyx-dim"))
        self._set_insp_row("insp-row-form", "insp-form", Content.assemble(*f_parts) if show_form_row else "", show_form_row)
        self._set_insp_row("insp-row-pkg", "insp-pkg", info.packages, bool(info.packages))
        self._set_insp_row("insp-row-dep", "insp-dep", info.depends, bool(info.depends))
        origin_text = format_origin_text(self._sources.get(uid) or {}) if info.origin == "third-party" else ""
        self._set_insp_row("insp-row-origin", "insp-origin", origin_text, bool(origin_text), key_id="insp-key-origin", key_text=msg("tui_insp_origin"))
        self._render_detail_status(uid, info)
        compact_bits = [info.path or uid]
        if origin_text or info.packages:
            compact_bits.append(origin_text or info.packages)
        if self._warn_text:
            compact_bits.insert(0, self._warn_text)
        elif info.audit in ("Drifted", "Ghost"):
            compact_bits.insert(0, f"! {msg('tui_ws_audit_drifted' if info.audit == 'Drifted' else 'tui_ws_audit_ghost')}")
        compact_w.update("   ".join(b for b in compact_bits if b))
        self._emit_hint()
