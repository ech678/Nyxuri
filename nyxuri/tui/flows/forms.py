"""Form and slot switching TUI flows."""

from typing import Any, Callable, Optional

from nyxuri.system.i18n import msg
from nyxuri.tui.screens import TaskScreen
from nyxuri.tui.flows.core import Session, run_outcome_task, _unit_meta
from nyxuri.tui.record import is_ok


def _run_form_step(s: Session, title: str, app: str, detail_kv: tuple[str, str], fn: Callable[..., Any], *args: Any) -> Any:
    def _work(task: TaskScreen) -> Any:
        _, _, target_disp, _ = _unit_meta(app)
        key = f"form:{app}"
        task.post_step_start(key, app)
        ok = s._run_in_task(task, fn, *args)
        good = is_ok(ok)
        if target_disp:
            task.post_step_kv(key, msg("tui_kv_target"), target_disp)
        task.post_step_kv(key, detail_kv[0], detail_kv[1])
        task.post_step_finish(key, "ok" if good else "fail", title if not good else "")
        task.has_summary = True
        task.hold_open = True
        return ok

    return s.run_task(title, _work, hold_on_output=True)


def _form_action(s: Session, verb: str, app: str, target: Optional[str], value: Optional[str]) -> None:
    from nyxuri.deploy import forms as f

    if verb == "apply" and target:
        _run_form_step(s, msg("tui_step_use", app, target), app, (msg("tui_kv_form"), target), f.apply_form, app, target)
        s.invalidate_workshop()
    elif verb == "slot" and target and value:
        _run_form_step(s, msg("tui_step_slot", app, target, value), app, (target, value), f.use_form, app, target, value)
        s.invalidate_workshop()
    elif verb == "save":
        new_name = s.text(msg("tui_forms_save_prompt"), allow_empty=False)
        if new_name:
            _run_form_step(s, msg("tui_step_save", app, new_name), app, (msg("tui_kv_form"), new_name), f.save_form, app, new_name)
    elif verb == "edit" and target:
        edited = run_outcome_task(s, msg("tui_step_edit", app, target), f.edit_form, app, target)
        if is_ok(edited) and s.confirm(
            [msg("tui_forms_edit_apply", app, target)],
            [msg("tui_choice_yes"), msg("tui_choice_no")],
        ) == 0:
            _run_form_step(s, msg("tui_step_use", app, target), app, (msg("tui_kv_form"), target), f.apply_form, app, target)
            s.invalidate_workshop()
    elif verb == "delete" and target:
        if s.confirm(
            [msg("tui_forms_delete_body", app, target)],
            [msg("tui_choice_cancel"), msg("tui_choice_delete")],
            default=0,
        ) == 1:
            _run_form_step(s, msg("tui_step_delete", app, target), app, (msg("tui_kv_form"), target), f.delete_form, app, target)
            s.invalidate_workshop()
