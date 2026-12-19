"""Form and slot switching TUI flows."""

from typing import Callable, Dict, List, Optional

from nyxuri.system.i18n import msg
from nyxuri.tui.app import TaskScreen
from nyxuri.tui.flows.core import Session, _run_outcome_task, _unit_meta
from nyxuri.tui.record import is_ok


def _form_names(app: str, editable_only: bool = False) -> List[str]:
    from nyxuri.deploy.forms import collect_forms

    return [n for n, src, _ in collect_forms(app) if not editable_only or src == "user"]


def _run_form_step(s: Session, title: str, app: str, detail_kv: tuple[str, str], fn: Callable, *args):
    def _work(task: TaskScreen):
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
        edited = _run_outcome_task(s, msg("tui_step_edit", app, target), f.edit_form, app, target)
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


def forms(s: Session, initial_app: Optional[str] = None) -> None:
    if s.app is not None:
        from nyxuri.tui.forms import FormsScreen

        s.ask(
            lambda: FormsScreen(
                initial_app=initial_app,
                on_action=lambda verb, app, target, value: _form_action(s, verb, app, target, value),
            )
        )
        return
    from nyxuri.deploy.deploy import discover_config_items

    apps = discover_config_items()
    focus = 0
    while True:
        index = s.choose(msg("tui_forms_title"), apps, focus=focus)
        if index is None:
            return
        focus = index
        _forms_for_app(s, apps[index])


def _forms_for_app(s: Session, app: str) -> None:
    from nyxuri.deploy import forms as f

    while True:
        entries = f.collect_forms(app)
        rows = [f"{'◉' if active else '◯'} {name}  {msg('preset_src_' + src)}" for name, src, active in entries]
        actions = [("apply", n) for n, _, _ in entries]
        slots = f.list_slots(app)
        if slots:
            rows.append(msg("tui_forms_slots"))
            actions.append(("slots", ""))
        rows += [msg("tui_forms_save"), msg("tui_forms_edit"), msg("tui_forms_delete")]
        actions += [("save", ""), ("edit", ""), ("delete", "")]
        index = s.choose(f"{msg('tui_forms_title')} › {msg('tui_forms_of', app)}", rows)
        if index is None:
            return
        verb, name = actions[index]
        if verb == "apply":
            _run_outcome_task(s, msg("tui_step_use", app, name), f.apply_form, app, name)
            s.invalidate_workshop()
        elif verb == "slots":
            _slot(s, app, slots)
        elif verb == "save":
            new_name = s.text(msg("tui_forms_save_prompt"), allow_empty=False)
            if new_name:
                _run_outcome_task(s, msg("tui_step_save", app, new_name), f.save_form, app, new_name)
        else:
            names = _form_names(app, editable_only=True)
            if not names:
                s.run_task(
                    msg("tui_forms_of", app),
                    lambda task: task.post_result(None, msg("tui_forms_no_user")),
                    hold_on_output=True,
                )
                continue
            pick = s.choose(msg("tui_forms_pick"), names)
            if pick is None:
                continue
            target = names[pick]
            if verb == "edit":
                edited = _run_outcome_task(s, msg("tui_step_edit", app, target), f.edit_form, app, target)
                if is_ok(edited) and s.confirm(
                    [msg("tui_forms_edit_apply", app, target)],
                    [msg("tui_choice_yes"), msg("tui_choice_no")],
                ) == 0:
                    _run_outcome_task(s, msg("tui_step_use", app, target), f.apply_form, app, target)
                    s.invalidate_workshop()
                continue
            if s.confirm([msg("tui_forms_delete_body", app, target)],
                         [msg("tui_choice_cancel"), msg("tui_choice_delete")]) == 1:
                _run_outcome_task(s, msg("tui_step_delete", app, target), f.delete_form, app, target)


def _slot(s: Session, app: str, slots: Dict[str, dict]) -> None:
    from nyxuri.deploy import forms as f

    axes = list(slots)
    index = s.choose(f"{app} › {msg('tui_forms_slots')}", [f"{a}  {f.get_active_slot(app, a)}" for a in axes])
    if index is None:
        return
    axis = axes[index]
    variants = slots[axis].get("variants", [])
    current = f.get_active_slot(app, axis)
    pick = s.choose(f"{app} › {axis}", [f"{'◉' if v == current else '◯'} {v}" for v in variants])
    if pick is not None:
        _run_outcome_task(
            s,
            msg("tui_step_slot", app, axis, variants[pick]),
            f.use_form,
            app,
            axis,
            variants[pick],
        )
        s.invalidate_workshop()

