"""System pane diagnostic mixins: cache cleanup, system doctor, and uninstall."""

import subprocess
from typing import Any, List, Optional, Tuple

from textual.content import Content
from textual.widgets import Static

from nyxuri.system.i18n import msg
from nyxuri.system.width import display_width, truncate_display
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
        from nyxuri.deploy import engine
        from nyxuri.state import store

        rows: List[Tuple[str, str, str]] = []
        try:
            audit = engine.audit_plugins()
        except (OSError, ValueError, KeyError, TypeError, RuntimeError):
            audit = {}
        synced = sum(1 for v in audit.values() if v == "Synced")
        drifted = [k for k, v in sorted(audit.items()) if v == "Drifted"]
        ghosts = [k for k, v in sorted(audit.items()) if v == "Ghost"]
        sum_parts: List[Any] = [(f"{synced} {msg('tui_ws_audit_synced')}", "$nyx-dim")]
        if drifted:
            sum_parts.extend(["   ", (msg("tui_doc_summary_drifted", len(drifted)), "$warning")])
        if ghosts:
            sum_parts.extend(["   ", (msg("tui_doc_summary_ghost", len(ghosts)), "$warning")])
        summary = Content.assemble(*sum_parts)
        if drifted or ghosts:
            for uid in drifted:
                rows.append(("warn", uid, msg("tui_ws_audit_drifted")))
            for uid in ghosts:
                rows.append(("warn", uid, msg("tui_ws_audit_ghost")))
        else:
            rows.append(("ok", msg("tui_doc_plugins"), f"{synced} {msg('tui_ws_audit_synced')}"))
        rows.append(("ok", msg("tui_ov_shell"), store.active_shell()))
        try:
            self.app.call_from_thread(self._apply_doctor, rows, summary)
        except RuntimeError:
            pass

    def _apply_doctor(self, rows: List[Tuple[str, str, str]], summary: Optional[Content] = None) -> None:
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
        for k, lbl, det in self._doc_rows:
            mark = ("✓ ", "$success") if k == "ok" else ("! ", "$warning")
            det_w = display_width(det)
            lbl_str = truncate_display(lbl, max(8, cw - 2 - det_w - 2))
            gap = max(2, cw - 2 - display_width(lbl_str) - det_w)
            det_style = "$warning" if k == "warn" else "$nyx-dim"
            rendered.append(Content.assemble(mark, lbl_str, " " * gap, (det, det_style)))
        lst.set_items(rendered, (), 0)
        if self._active_sub == "doctor" and self._pane_focus == "content":
            lst.focus()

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

    def run_uninstall(self, index: int) -> None:
        if self._busy or index not in (0, 1):
            return

        def _work() -> None:
            from nyxuri.host import uninstall_nyxuri
            from nyxuri.tui.flows.core import run_outcome_task

            run_outcome_task(self.session, msg("tui_uninstall_title"), uninstall_nyxuri, "" if index == 0 else "all")
            self.session.invalidate_workshop()
            if self.on_changed:
                try:
                    self.app.call_from_thread(self.on_changed)
                except RuntimeError:
                    pass

        self.run_bg(_work)
