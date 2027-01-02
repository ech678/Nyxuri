"""System pane diagnostic mixins: cache cleanup, system doctor, and uninstall."""

import subprocess
from typing import Any, List, Optional, Tuple

from textual.content import Content
from textual.widgets import Static

from nyxuri import ops
from nyxuri.deploy import catalog
from nyxuri.deploy.deploy import discover_config_items
from nyxuri.host.uninstall import _build_uninstall_entries, uninstall_nyxuri
from nyxuri.state import store
from nyxuri.system import ask
from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.theme import plain
from nyxuri.tui.widgets import SpineList


class SystemDiagMixin:
    """Cleanup, doctor, and uninstall subviews for SystemPane."""

    # --- 4. Cache Cleaner -----------------------------------------------------

    def _load_clean_worker(self) -> None:
        from nyxuri.system import clean as c

        try:
            flat_roots = c.flatpak_cache_roots()
            measured = c.measured_roots(flat_roots)
            sizes = {p: c.du(p) for p in measured}
            tasks = c.build_tasks(sizes, flat_roots)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
            tasks = []
        try:
            self.app.call_from_thread(self._apply_clean, tasks)
        except RuntimeError:
            pass

    def _apply_clean(self, tasks: List[dict]) -> None:
        from nyxuri.system import clean as c

        if not self.is_attached:
            return
        self._clean_loading = False
        self._clean_loaded = True
        self._clean_tasks = tasks
        self._clean_checked = {t["key"] for t in tasks if t["key"] not in c.DEFAULT_OFF}
        self._render_clean()

    def _clean_row_content(self, t: dict, cw: int) -> Content:
        from nyxuri.system import clean as c

        checked = t["key"] in self._clean_checked
        size = int(t.get("size") or 0)
        mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
        if size:
            size_txt = c.human(size)
            size_w = display_width(size_txt)
            label_str = truncate_display(t["label"], max(10, cw - 2 - size_w - 2))
            gap = max(2, cw - 2 - display_width(label_str) - size_w)
            return Content.assemble(mark, label_str, " " * gap, (size_txt, "$nyx-dim"))
        label_str = truncate_display(t["label"], max(10, cw - 2))
        return Content.assemble(mark, label_str)

    def _update_clean_head(self) -> None:
        from nyxuri.system import clean as c

        total_sel = sum(int(t.get("size") or 0) for t in self._clean_tasks if t["key"] in self._clean_checked)
        self.query_one("#sys-clean-head", Static).update(msg("tui_clean_total", c.human(total_sel) if total_sel else "0 B"))

    def _render_clean(self) -> None:
        view = self.query_one("#sys-view-clean")
        lst = self.query_one("#sys-clean-list", SpineList)
        empty = self.query_one("#sys-clean-empty", Static)
        head = self.query_one("#sys-clean-head", Static)
        if not self._clean_tasks:
            empty.update(msg("tui_clean_empty"))
            view.add_class("is-empty")
            lst.set_items([], (), None)
            head.update("")
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows = [self._clean_row_content(t, cw) for t in self._clean_tasks]
        lst.set_items(rows, (), min(cur, len(rows) - 1))
        self._update_clean_head()

    def clean_run(self, *, dry: bool = False) -> None:
        if self._busy:
            return
        chosen = [t["key"] for t in self._clean_tasks if t["key"] in self._clean_checked]
        if not dry and not chosen:
            self._toast("warn", msg("tui_clean_none_selected"))
            return
        total_sel = sum(int(t.get("size") or 0) for t in self._clean_tasks if t["key"] in self._clean_checked)

        def _work() -> None:
            from nyxuri.system import clean as c
            from nyxuri.tui.flows.core import run_outcome_task

            if not dry:
                size_txt = c.human(total_sel) if total_sel else "0 B"
                if self.session.confirm(
                    [msg("tui_clean_confirm_body", len(chosen), size_txt)],
                    [msg("tui_choice_cancel"), msg("tui_choice_clean")],
                    default=0,
                ) != 1:
                    return
            c.reset_state()
            args = ["-n"] if dry else ["--only", ",".join(chosen)]
            run_outcome_task(self.session, msg("tui_clean_title"), c.main, args)
            if not dry:
                self._clean_loaded = False
                self.post_refresh(lambda: self._ensure_sub_loaded("clean"))

        self.run_bg(_work)

    # --- 5. Diagnostics -------------------------------------------------------

    def _start_load_doctor(self) -> None:
        self._doc_loading = True
        self.query_one("#sys-doc-empty", Static).update(msg("tui_auditing"))
        self.query_one("#sys-view-doctor").add_class("is-empty")
        self.run_worker(self._load_doctor_worker, thread=True, exit_on_error=False)

    def _load_doctor_worker(self) -> None:
        doc = ops.doctor_quick_snapshot()
        sh_snap = doc["shell"] if isinstance(doc.get("shell"), dict) else {}
        synced = int(doc.get("synced") or 0)
        drifted = list(doc.get("drifted") or [])
        ghosts = list(doc.get("ghosts") or [])
        residues = list(doc.get("residues") or [])
        core_missing = list(doc.get("core_missing") or [])

        sum_parts: List[Any] = []
        has_issues = bool(
            drifted or ghosts or residues or core_missing
            or sh_snap.get("status") != "ok" or sh_snap.get("missing_shell_pkgs")
        )
        if synced > 0:
            sum_parts.append((f"{synced} {msg('tui_ws_audit_synced')}", "$nyx-dim"))
        elif not has_issues:
            sum_parts.append((msg("tui_doc_all_ok"), "$success"))

        def _sep() -> None:
            if sum_parts:
                sum_parts.append("   ")

        if drifted:
            _sep()
            sum_parts.append((msg("tui_doc_summary_drifted", len(drifted)), "$warning"))
        if ghosts:
            _sep()
            sum_parts.append((msg("tui_doc_summary_ghost", len(ghosts)), "$warning"))
        if residues:
            _sep()
            sum_parts.append((msg("tui_doc_summary_residue", len(residues)), "$warning"))
        if has_issues:
            _sep()
            sum_parts.append((msg("tui_doc_fix_hint"), "$nyx-dim"))
        summary = Content.assemble(*sum_parts)

        rows: List[Tuple[str, str, str, str]] = []
        comp = str(doc.get("compositor") or "")
        rows.append(
            ("ok", msg("tui_doc_comp"), comp, "")
            if comp
            else ("warn", msg("tui_doc_comp"), msg("tui_doc_comp_none"), "full")
        )

        sh_name = str(sh_snap.get("active") or "nyxuri-shell")
        sh_run = str(sh_snap.get("running_name") or "none")
        sh_status = str(sh_snap.get("status") or "ok")
        sh_det = f"{sh_name} ({plain(msg('running')).strip('[]') if sh_run == sh_name else sh_run})"
        rows.append(("ok" if sh_status == "ok" else "warn", msg("tui_ov_shell"), sh_det, "shell"))

        if sh_name == "nyxuri-shell":
            rt = str(sh_snap.get("qs_runtime") or "missing")
            if rt == "qs-rs":
                rows.append(("ok", msg("tui_doc_shell_rt"), "qs-rs", "shell"))
            elif rt == "quickshell":
                rows.append(("warn", msg("tui_doc_shell_rt"), msg("tui_shell_modal_qs_fallback"), "install_qs"))
            else:
                rows.append(("warn", msg("tui_doc_shell_rt"), msg("tui_shell_modal_qs_missing"), "install_qs"))
            sh_miss = list(sh_snap.get("missing_shell_pkgs") or [])
            if sh_miss:
                rows.append(("warn", msg("tui_doc_shell_deps"), ", ".join(sh_miss), "install_qs"))

        if core_missing:
            rows.append(("warn", msg("tui_doc_core_deps"), msg("tui_doc_missing_n", len(core_missing)), "deps"))
        else:
            rows.append(("ok", msg("tui_doc_core_deps"), msg("tui_doc_all_ok"), ""))

        for uid in drifted:
            rows.append(("warn", uid, msg("tui_ws_audit_drifted"), "plugins"))
        for uid in ghosts:
            rows.append(("warn", uid, msg("tui_ws_audit_ghost"), "plugins"))
        for uid in residues:
            rows.append(("warn", uid, msg("tui_state_residue"), "plugins"))

        try:
            self.app.call_from_thread(self._apply_doctor, rows, summary)
        except RuntimeError:
            pass

    def _apply_doctor(self, rows: List[Tuple[str, str, str, str]], summary: Optional[Content] = None) -> None:
        if not self.is_attached:
            return
        self._doc_loading = False
        self._doc_loaded = True
        self._doc_rows = rows
        if summary is not None:
            self._doc_summary = summary
        self._render_doctor()

    def _render_doctor(self) -> None:
        view = self.query_one("#sys-view-doctor")
        lst = self.query_one("#sys-doc-list", SpineList)
        view.remove_class("is-empty")
        self.query_one("#sys-doc-head", Static).update(self._doc_summary)
        cw = self._content_width()
        rendered: List[Content] = []
        for k, lbl, det, _act in self._doc_rows:
            mark = ("✓ ", "$success") if k == "ok" else ("· ", "$warning")
            det_w = display_width(det)
            lbl_str = truncate_display(lbl, max(8, cw - 2 - det_w - 2))
            gap = max(2, cw - 2 - display_width(lbl_str) - det_w)
            det_style = "$warning" if k == "warn" else "$nyx-dim"
            rendered.append(Content.assemble(mark, lbl_str, " " * gap, (det, det_style)))
        lst.set_items(rendered, (), 0)
        if self._active_sub == "doctor" and self._pane_focus == "content":
            lst.focus()

    def doctor_activate(self) -> None:
        if self._busy or not self._doc_rows:
            return
        idx = self.query_one("#sys-doc-list", SpineList).highlighted
        if idx is None or not (0 <= idx < len(self._doc_rows)):
            self.doctor_full()
            return
        action = self._doc_rows[idx][3]
        if action == "install_qs":
            from nyxuri.tui.flows.install import _ensure_nyxuri_shell_deps_tui

            def _fix_qs() -> None:
                _ensure_nyxuri_shell_deps_tui(self.session)
                self._doc_loaded = False
                self.post_refresh(self._start_load_doctor)

            self.run_bg(_fix_qs)
        elif action == "shell":
            from nyxuri.tui.flows.ops import shell

            def _fix_shell() -> None:
                shell(self.session)
                self._doc_loaded = False
                self.post_refresh(self._start_load_doctor)

            self.run_bg(_fix_shell)
        elif action == "deps":
            self._switch_sub("deps", immediate=True)
            self._focus_content()
        elif action == "plugins":
            ws = self.screen
            if hasattr(ws, "switch_to"):
                ws.switch_to("plugins", initial_tab="attention")
        else:
            self.doctor_full()

    def doctor_full(self) -> None:
        if self._busy:
            return
        from nyxuri.tui.flows.ops import doctor

        self.run_bg(lambda: doctor(self.session))

    def doctor_bug(self) -> None:
        if self._busy:
            return
        from nyxuri.tui.flows.ops import bug

        self.run_bg(lambda: bug(self.session))

    # --- 6. Uninstall ---------------------------------------------------------

    def _collect_uninstall_targets(self) -> Tuple[List[str], List[str], List[Any]]:
        items = discover_config_items()
        enabled_hooked: List[str] = []
        for uid in catalog.plugin_ids():
            if (store.get_plugin(uid) or {}).get("state") != "enabled":
                continue
            try:
                m = catalog.load_plugin(uid)
            except (OSError, ValueError, KeyError, TypeError):
                continue
            if m.post_install or m.post_remove:
                enabled_hooked.append(uid)
        return items, enabled_hooked, _build_uninstall_entries(items, enabled_hooked)

    def run_uninstall(self, index: int) -> None:
        if self._busy or index not in (0, 1):
            return

        def _work() -> None:
            from nyxuri.tui.flows.core import Cancelled, run_outcome_task

            _items, hooked, entries = self._collect_uninstall_targets()
            if index == 1:
                chosen_keys = [e.key for e in entries if not e.is_separator]
                ctx = [msg("tui_uninstall_no_pkgs"), msg("tui_uninstall_no_archive_note")]
            else:
                chk = ask.CheckboxList("uninstall_title", entries)
                picked = self.session.backend.checklist(chk)
                if self.session.backend.cancelled:
                    self.session.backend.cancelled = False
                    raise Cancelled
                if not picked:
                    return
                chosen_keys = list(picked)
                ctx = [msg("tui_uninstall_no_pkgs"), msg("tui_uninstall_archive_note")]

            need_sudo = any(
                f"plugin:{uid}" in chosen_keys and (
                    catalog.load_plugin(uid).requires_root or bool(catalog.load_plugin(uid).system_paths)
                )
                for uid in hooked
            )
            if need_sudo:
                ctx.append(msg("tui_uninstall_sudo_note"))

            if self.session.confirm(
                [msg("tui_uninstall_confirm_body", len(chosen_keys))],
                [msg("tui_choice_cancel"), msg("tui_uninstall_confirm_go")],
                default=0,
                context=ctx,
            ) != 1:
                return
            if need_sudo and not self.session.backend.ensure_sudo():
                return

            run_outcome_task(
                self.session,
                msg("tui_uninstall_title"),
                lambda: uninstall_nyxuri(
                    "" if index == 0 else "all",
                    selected_override=(set(chosen_keys), index == 0),
                ),
            )
            self.session.invalidate_workshop()
            if self.on_changed:
                try:
                    self.app.call_from_thread(self.on_changed)
                except RuntimeError:
                    pass

        self.run_bg(_work)
