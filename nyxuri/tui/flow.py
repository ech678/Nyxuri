"""Flows bridging NyxuriApp screens and engine operations.

The main menu reaches every CLI verb (VERBS maps each one to its entry).
Engine work runs inside TaskScreen worker threads with TuiBackend installed on
the ask seam so every prompt, confirmation, checklist, and output stays cleanly
inside the centered TUI.
"""

from contextlib import redirect_stderr, redirect_stdout
import io
import os
import subprocess
import sys
from typing import Callable, Dict, List, Optional, Sequence

from nyxuri.system import ask
from nyxuri.system.i18n import msg
from nyxuri.system.steps import describe_steps
from nyxuri.tui.app import (
    CANCEL,
    ChooseScreen,
    ConfirmScreen,
    LoadingScreen,
    NyxuriApp,
    TaskScreen,
    TextPromptScreen,
)
from nyxuri.tui.backend import TuiBackend
from nyxuri.tui.record import Record, is_ok
from nyxuri.tui.workshop import WorkshopScreen


class Cancelled(Exception):
    """Ctrl+C in a screen: unwind to the top and leave cleanly."""


class _TaskStream:
    """Line-buffered stdout/stderr stand-in streaming into an active TaskScreen."""

    def __init__(self, task: TaskScreen, encoding: str = "utf-8"):
        self.task = task
        self.encoding = encoding
        self._pending = ""

    def write(self, text: str) -> int:
        if not text:
            return 0
        self._pending += text
        *lines, self._pending = self._pending.split("\n")
        for line in lines:
            self.task.post_line(line.split("\r")[-1])
        return len(text)

    def flush(self) -> None:
        if self._pending:
            self.task.post_line(self._pending.split("\r")[-1])
            self._pending = ""

    def isatty(self) -> bool:
        return False


class Session:
    def __init__(self, record: Optional[Record] = None, app: Optional[NyxuriApp] = None):
        from nyxuri.system.env import PENDING_UPGRADE_ENV

        self.app = app
        self.record = record or Record()
        self.backend = TuiBackend(self.record, app=app)
        self.workshop_cache: dict = {}
        self.pending_upgrade_flag: Optional[str] = os.environ.pop(PENDING_UPGRADE_ENV, None)

    def invalidate_workshop(self, clear_details: bool = False) -> None:
        self.workshop_cache.pop("audit", None)
        if clear_details:
            self.workshop_cache.pop("details", None)

    def ask(self, screen_factory):
        if self.app is None:
            raise RuntimeError("Session.ask called without an active NyxuriApp")
        answer = self.app.push_and_wait(screen_factory)
        if answer == CANCEL:
            raise Cancelled
        return answer

    def choose(self, title: str, labels: List[str], focus: int = 0) -> Optional[int]:
        return self.ask(lambda: ChooseScreen(title, [(label, None) for label in labels], focus))

    def confirm(
        self,
        body: List[str],
        choices: List[str],
        default: int = 0,
        context: Sequence[str] = (),
    ) -> Optional[int]:
        return self.ask(lambda: ConfirmScreen(body, choices, default, context=context))

    def text(self, prompt: str, value: str = "", *, allow_empty: bool = True) -> Optional[str]:
        answer = self.ask(lambda: TextPromptScreen(prompt, value, allow_empty=allow_empty))
        return answer.strip() if isinstance(answer, str) else None

    def loading(self, title: str, work_fn: Callable[[], object]):
        status, payload = self.ask(lambda: LoadingScreen(title, work_fn))
        if status == "cancel":
            raise Cancelled
        if status == "err":
            raise payload
        return payload

    def run_task(
        self,
        title: str,
        fn: Callable[[TaskScreen], object],
        *,
        hold_on_output: bool = True,
    ):
        if self.app is None:
            return self.act(lambda: fn(_DummyTask(self.record)))
        res = self.app.push_and_wait(lambda: TaskScreen(title, fn, hold_on_output=hold_on_output))
        if res == CANCEL or self.backend.cancelled:
            self.backend.cancelled = False
            raise Cancelled
        return res

    def act(self, fn: Callable, *args, **kwargs):
        """Run engine code with TuiBackend installed and stdout/stderr routed cleanly."""
        if self.backend.active_task is not None or self.app is None:
            ask.set_backend(self.backend)
            try:
                if self.backend.active_task is not None:
                    try:
                        return fn(*args, **kwargs)
                    except SystemExit as exc:
                        return exc.code in (0, None)
                with self.record.passthrough():
                    try:
                        return fn(*args, **kwargs)
                    except SystemExit as exc:
                        return exc.code in (0, None)
            finally:
                ask.set_backend(None)
                if self.backend.cancelled:
                    self.backend.cancelled = False
                    raise Cancelled

        return self.run_task(
            kwargs.pop("_task_title", fn.__name__),
            lambda task: self._run_in_task(task, fn, *args, **kwargs),
        )

    def _run_in_task(self, task: TaskScreen, fn: Callable, *args, **kwargs):
        ask.set_backend(self.backend)
        self.backend.active_task = task
        stream = _TaskStream(task)
        orig_out, orig_err = sys.stdout, sys.stderr
        sys.stdout = stream
        sys.stderr = stream
        try:
            try:
                return fn(*args, **kwargs)
            except SystemExit as exc:
                return exc.code in (0, None)
        finally:
            stream.flush()
            sys.stdout = orig_out
            sys.stderr = orig_err
            self.backend.active_task = None
            ask.set_backend(None)

    def outcome(self, ok) -> None:
        good = is_ok(ok)
        text = msg("tui_done") if good else msg("tui_failed")
        kind = "ok" if good else "fail"
        if self.backend.active_task is not None:
            self.backend.active_task.post_result(kind, text)
        elif self.app is None:
            self.record.result(kind, text)

    def report(self, steps) -> None:
        for kind, line in describe_steps(steps):
            if self.backend.active_task is not None:
                self.backend.active_task.post_result(kind, line)
            else:
                self.record.result(kind, line)


class _DummyTask:
    def __init__(self, record: Record):
        self.record = record
        self.hold_open = False

    def post_line(self, line: str) -> None:
        self.record.line(line)

    def post_result(self, kind: Optional[str], text: str) -> None:
        self.record.result(kind, text)


def _needs_root(uids: List[str]) -> bool:
    from nyxuri.deploy import catalog

    for uid in uids:
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            continue
        if m.requires_root or m.system_paths:
            return True
    return False


# --- Plugins -------------------------------------------------------------------

def _switch_on(s: Session, uid: str) -> None:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store
    from nyxuri.system.pkg import plugin_package_installer

    enabled = {u for u, r in store.all_plugins().items() if r.get("state") == "enabled"}
    incoming = [u for u in engine.plan_on(uid) if u not in enabled]
    missing = [p for u in incoming for p in engine.missing_packages(catalog.load_plugin(u))]
    if missing:
        body = [msg("tui_on_packages", " ".join(missing))]
        if len(incoming) > 1:
            body.insert(0, msg("tui_on_closure", " → ".join(incoming)))
        if s.confirm(body, [msg("tui_choice_install"), msg("tui_choice_cancel")]) != 0:
            return

    def _work(task: TaskScreen):
        if _needs_root(incoming) and not s.backend.ensure_sudo():
            task.post_result("fail", msg("tui_sudo_aborted"))
            task.hold_open = True
            return False
        steps = s._run_in_task(task, engine.plugin_on, uid, install_packages=plugin_package_installer)
        for kind, line in describe_steps(steps):
            task.post_result(kind, line)
        task.hold_open = True
        return all(st.ok for st in steps) if steps else True

    if s.app is None:
        s.record.step(msg("tui_step_on", uid))
        s.report(s.act(engine.plugin_on, uid, install_packages=plugin_package_installer))
    else:
        s.run_task(msg("tui_step_on", uid), _work, hold_on_output=True)
    s.invalidate_workshop()


def _switch_off(s: Session, uid: str) -> None:
    from nyxuri.deploy import engine
    from nyxuri.deploy.engine import Step
    from nyxuri.state import store

    enabled = (store.get_plugin(uid) or {}).get("state") == "enabled"
    dependents = [u for u in engine.plan_off(uid) if u != uid]
    if not enabled and not dependents and s.app is not None:
        s.run_task(
            msg("tui_step_off", uid),
            lambda task: (
                [task.post_result(k, l) for k, l in describe_steps([Step(uid, True, "already-disabled")])],
                setattr(task, "hold_open", True),
                True,
            )[-1],
            hold_on_output=True,
        )
        return
    body = [msg("tui_off_body")]
    if dependents:
        body.append(msg("tui_off_cascade", ", ".join(dependents)))
    if s.confirm(body, [msg("tui_choice_cancel"), msg("tui_choice_off")], default=0) != 1:
        return

    affected = [uid, *dependents]

    def _work(task: TaskScreen):
        if _needs_root(affected) and not s.backend.ensure_sudo():
            task.post_result("fail", msg("tui_sudo_aborted"))
            task.hold_open = True
            return False
        steps = s._run_in_task(task, engine.plugin_off, uid, cascade=bool(dependents))
        for kind, line in describe_steps(steps):
            task.post_result(kind, line)
        task.hold_open = True
        return all(st.ok for st in steps) if steps else True

    if s.app is None:
        s.record.step(msg("tui_step_off", uid))
        s.report(s.act(engine.plugin_off, uid, cascade=bool(dependents)))
    else:
        s.run_task(msg("tui_step_off", uid), _work, hold_on_output=True)
    s.invalidate_workshop()


def _plugin_doctor(s: Session, uid: str) -> None:
    from nyxuri import cli

    s.run_task(
        msg("tui_step_doctor", uid),
        lambda task: _call_with_hold(s, task, cli._show_plugin_detail, uid),
        hold_on_output=True,
    )


def _call_with_hold(s: Session, task: TaskScreen, fn: Callable, *args, **kwargs):
    res = s._run_in_task(task, fn, *args, **kwargs)
    task.hold_open = True
    return res


def workshop(s: Session) -> None:
    handlers = {
        "on": _switch_on,
        "off": _switch_off,
        "use": forms,
        "doctor": _plugin_doctor,
    }
    if s.app is not None:
        s.ask(
            lambda: WorkshopScreen(
                cache=s.workshop_cache,
                on_action=lambda verb, uid: handlers[verb](s, uid),
            )
        )
        return
    focus = None
    while True:
        answer = s.ask(lambda: WorkshopScreen(focus, cache=s.workshop_cache))
        if answer is None:
            return
        verb, focus = answer
        handlers[verb](s, focus)


def _third_party() -> List[str]:
    from nyxuri.deploy import catalog, sources

    out = []
    for uid in catalog.plugin_ids():
        try:
            sources.require_third_party(uid)
        except (KeyError, ValueError):
            continue
        out.append(uid)
    return out


def _pick_third_party(s: Session, title: str) -> Optional[str]:
    ids = _third_party()
    if not ids:
        s.run_task(title, lambda task: task.post_result(None, msg("tui_no_third_party")), hold_on_output=True)
        return None
    index = s.choose(title, ids)
    return None if index is None else ids[index]


def add_plugin(s: Session) -> None:
    from nyxuri import cli

    source = s.text(msg("tui_add_prompt"), allow_empty=False)
    if not source:
        return
    enable_choice = s.confirm([msg("tui_add_enable")], [msg("tui_choice_yes"), msg("tui_choice_no")])
    if enable_choice is None:
        return
    enable = enable_choice == 0

    def _work(task: TaskScreen):
        ok = s._run_in_task(task, cli._cmd_add, [source, *(["--enable"] if enable else [])])
        good = is_ok(ok)
        task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
        task.hold_open = True
        return ok

    s.run_task(msg("tui_step_add", source), _work, hold_on_output=True)
    s.invalidate_workshop(clear_details=True)


def remove_plugin(s: Session) -> None:
    from nyxuri import cli

    uid = _pick_third_party(s, msg("tui_remove_title"))
    if uid:
        def _work(task: TaskScreen):
            ok = s._run_in_task(task, cli._cmd_remove, [uid])
            good = is_ok(ok)
            task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
            task.hold_open = True
            return ok

        s.run_task(msg("tui_step_remove", uid), _work, hold_on_output=True)
        s.invalidate_workshop(clear_details=True)


def update_plugin(s: Session) -> None:
    from nyxuri import cli

    uid = _pick_third_party(s, msg("tui_update_plugin_title"))
    if uid:
        def _work(task: TaskScreen):
            ok = s._run_in_task(task, cli._cmd_update_plugin, [uid])
            good = is_ok(ok)
            task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
            task.hold_open = True
            return ok

        s.run_task(msg("tui_step_update_plugin", uid), _work, hold_on_output=True)
        s.invalidate_workshop(clear_details=True)


# --- Forms (use) -----------------------------------------------------------------

def _form_names(app: str, editable_only: bool = False) -> List[str]:
    from nyxuri.deploy.forms import collect_forms

    return [n for n, src, _ in collect_forms(app) if not editable_only or src == "user"]


def _form_action(s: Session, verb: str, app: str, target: Optional[str], value: Optional[str]) -> None:
    from nyxuri.deploy import forms as f

    if verb == "apply" and target:
        _run_outcome_task(s, msg("tui_step_use", app, target), f.apply_form, app, target)
        s.invalidate_workshop()
    elif verb == "slot" and target and value:
        _run_outcome_task(s, msg("tui_step_slot", app, target, value), f.use_form, app, target, value)
        s.invalidate_workshop()
    elif verb == "save":
        new_name = s.text(msg("tui_forms_save_prompt"), allow_empty=False)
        if new_name:
            _run_outcome_task(s, msg("tui_step_save", app, new_name), f.save_form, app, new_name)
    elif verb == "edit" and target:
        edited = _run_outcome_task(s, msg("tui_step_edit", app, target), f.edit_form, app, target)
        if is_ok(edited) and s.confirm(
            [msg("tui_forms_edit_apply", app, target)],
            [msg("tui_choice_yes"), msg("tui_choice_no")],
        ) == 0:
            _run_outcome_task(s, msg("tui_step_use", app, target), f.apply_form, app, target)
            s.invalidate_workshop()
    elif verb == "delete" and target:
        if s.confirm(
            [msg("tui_forms_delete_body", app, target)],
            [msg("tui_choice_cancel"), msg("tui_choice_delete")],
            default=0,
        ) == 1:
            _run_outcome_task(s, msg("tui_step_delete", app, target), f.delete_form, app, target)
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


def _run_outcome_task(s: Session, title: str, fn: Callable, *args, **kwargs):
    s.backend.dismissed = False

    def _work(task: TaskScreen):
        ok = s._run_in_task(task, fn, *args, **kwargs)
        good = is_ok(ok)
        if s.backend.dismissed:
            task.post_result("skip", msg("tui_cancelled"))
            return True
        task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
        task.hold_open = True
        return ok

    res = s.run_task(title, _work, hold_on_output=True)
    return res


# --- Setup ----------------------------------------------------------------------

def install(s: Session) -> None:
    from nyxuri.ui.workflows import install_configs_workflow

    index = s.choose(msg("tui_install_title"), [msg("tui_install_full"), msg("tui_install_config")])
    if index is not None:
        mode = ("full", "config")[index]
        _run_outcome_task(s, msg("tui_install_title"), install_configs_workflow, mode)
        s.invalidate_workshop()


def _head_rev(repo_dir) -> str:
    head = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=repo_dir,
        capture_output=True,
        text=True,
        check=False,
    )
    return head.stdout.strip() if head.returncode == 0 else ""


def self_update(s: Session) -> None:
    from nyxuri.system.env import get_env
    from nyxuri.system.net import safe_git_pull

    env = get_env()
    did_reexec = [False]

    def _work(task: TaskScreen):
        from nyxuri.system.env import check_path_occlusion

        s._run_in_task(task, check_path_occlusion)
        old_head = _head_rev(env.repo_dir)
        pulled = s._run_in_task(task, safe_git_pull, env.repo_dir)
        if pulled is not True:
            good = pulled is None
            task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
            task.hold_open = True
            return pulled
        new_head = _head_rev(env.repo_dir)
        if old_head and new_head and old_head == new_head:
            task.post_result("ok", msg("tui_self_update_uptodate"))
            task.hold_open = True
            return True
        _resnap_head(env)
        task.post_result("ok", msg("tui_self_update_restart"))
        did_reexec[0] = True
        return True

    s.run_task(msg("tui_step_self_update"), _work, hold_on_output=False)
    if did_reexec[0] and s.app is not None:
        s.app.call_from_thread(s.app.exit, ("reexec", str(env.repo_dir)))


def _resnap_head(env) -> None:
    rev = _head_rev(env.repo_dir)
    if rev:
        from nyxuri.state.store import update_state

        update_state(last_update_head=rev)


def pending_upgrade(s: Session, flag: str) -> None:
    from nyxuri.ui.workflows import check_new_deps_post_update, offer_overwrite_upgrade

    def _work(task: TaskScreen):
        ok = s._run_in_task(task, offer_overwrite_upgrade, flag)
        s._run_in_task(task, check_new_deps_post_update)
        good = is_ok(ok)
        task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
        task.hold_open = True
        return ok

    s.run_task(msg("tui_step_after_update"), _work, hold_on_output=True)
    s.invalidate_workshop()


def deps(s: Session) -> None:
    from nyxuri.system.ask import CheckboxEntry, CheckboxList
    from nyxuri.system.env import CORE_DEPS
    from nyxuri.system.pkg import check_all_deps, install_selected_deps
    from nyxuri.system.width import pad_display

    status_map = s.loading(msg("tui_loading_deps"), check_all_deps)
    entries = []
    for dep in CORE_DEPS:
        is_inst = status_map[dep]
        status_tag = msg("installed") if is_inst else msg("missing")
        label = f"{pad_display(dep, 24)} {status_tag}"
        entries.append(CheckboxEntry(key=dep, label=label, checked=not is_inst))

    chk = CheckboxList("dep_menu_title", entries, hint_key="dep_menu_hint")
    chosen = s.backend.checklist(chk, False)
    if s.backend.cancelled:
        s.backend.cancelled = False
        raise Cancelled
    if not chosen:
        return
    _run_outcome_task(s, msg("tui_step_deps"), install_selected_deps, chosen)


def packages(s: Session) -> None:
    labels = [msg("tui_pkg_search"), msg("tui_pkg_installed"), msg("tui_pkg_upgrade")]
    while True:
        index = s.choose(msg("tui_pkg_title"), labels)
        if index is None:
            return
        if index == 0:
            _pkg_search(s)
        elif index == 1:
            _pkg_installed(s)
        else:
            _pkg_upgrade(s)


def _captured(fn, *args) -> tuple[int, List[str], List[str]]:
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        rc = fn(*args)
    code = rc if isinstance(rc, int) else 0
    return code, out.getvalue().splitlines(), err.getvalue().splitlines()


def _pkg_search(s: Session) -> None:
    from nyxuri.system import pkg

    query = s.text(msg("tui_pkg_search_prompt"), allow_empty=False)
    if not query:
        return

    def _search_both():
        _, repo_lines, _ = _captured(pkg.search, f"repo {query}")
        aur_rc, aur_lines, aur_err = _captured(pkg.search, f"aur {query}")
        found = []
        for source, lines in (("repo", repo_lines), ("aur", aur_lines)):
            for line in lines:
                _, _, name = line.partition(" ")
                if name:
                    found.append((source, name))
        return found, (aur_rc, aur_err)

    hits, (aur_rc, aur_err) = s.loading(msg("tui_loading_pkg"), _search_both)
    if not hits:
        def _empty(task: TaskScreen):
            if aur_rc and aur_err:
                task.post_result("warn", msg("tui_pkg_aur_warn", aur_err[-1]))
            task.post_result(None, msg("tui_pkg_none"))

        s.run_task(msg("tui_pkg_search_step", query), _empty, hold_on_output=True)
        return
    pick_focus = 0
    rows = [f"{n}  {src}" for src, n in hits]
    title = f"{msg('tui_pkg_title')} › {msg('tui_pkg_found', query, len(hits))}"
    while True:
        pick = s.choose(title, rows, focus=pick_focus)
        if pick is None:
            return
        pick_focus = pick
        source, name = hits[pick]
        act_focus = 0
        while True:
            action = s.choose(f"{msg('tui_pkg_title')} › {name}", [msg("tui_pkg_info"), msg("tui_pkg_install")], focus=act_focus)
            if action is None:
                break
            act_focus = action
            if action == 0:
                s.run_task(
                    msg("tui_pkg_info_step", name),
                    lambda task, n=name: _call_with_hold(s, task, pkg.main, ["info", n]),
                    hold_on_output=True,
                )
            elif action == 1:
                manager = pkg.preferred_manager()
                if source == "aur" and manager == "pacman":
                    s.run_task(
                        msg("tui_pkg_install_step", name),
                        lambda task: task.post_result("fail", msg("tui_pkg_no_aur")),
                        hold_on_output=True,
                    )
                    break
                _run_outcome_task(s, msg("tui_pkg_install_step", name), pkg.install, [name], source=source, manager=manager)
                break


def _pkg_installed(s: Session) -> None:
    from nyxuri.system import pkg

    query = s.text(msg("tui_pkg_filter_prompt"))
    if query is None:
        return
    _, names, _ = s.loading(msg("tui_loading_installed"), lambda: _captured(pkg.main, ["installed", *query.split()]))
    if not names:
        s.run_task(
            msg("tui_pkg_installed"),
            lambda task: task.post_result(None, msg("tui_pkg_none")),
            hold_on_output=True,
        )
        return
    pick_focus = 0
    while names:
        pick = s.choose(f"{msg('tui_pkg_title')} › {msg('tui_pkg_installed_count', len(names))}", names, focus=min(pick_focus, len(names) - 1))
        if pick is None:
            return
        pick_focus = pick
        name = names[pick]
        act_focus = 0
        while True:
            action = s.choose(f"{msg('tui_pkg_title')} › {name}", [msg("tui_pkg_info"), msg("tui_pkg_remove")], focus=act_focus)
            if action is None:
                break
            act_focus = action
            if action == 0:
                s.run_task(
                    msg("tui_pkg_info_step", name),
                    lambda task, n=name: _call_with_hold(s, task, pkg.main, ["info", n]),
                    hold_on_output=True,
                )
            elif action == 1:
                if s.confirm([msg("tui_pkg_remove_body", name)],
                             [msg("tui_choice_cancel"), msg("tui_pkg_remove")]) != 1:
                    continue
                res = _run_outcome_task(s, msg("tui_pkg_remove_step", name), _pkg_run, "remove", [name])
                if is_ok(res):
                    names.pop(pick)
                break


def _pkg_upgrade(s: Session) -> None:
    if s.confirm([msg("tui_pkg_upgrade_body")], [msg("tui_pkg_upgrade"), msg("tui_choice_cancel")]) != 0:
        return
    _run_outcome_task(s, msg("tui_pkg_upgrade"), _pkg_run, "upgrade", [])


def _pkg_run(action: str, names: List[str]) -> int:
    from nyxuri.system import pkg

    try:
        argv = pkg.command(action, names, automatic=True)
    except ValueError as exc:
        print(str(exc))
        return 1
    return pkg.run(argv).returncode


# --- Look -----------------------------------------------------------------------

def theme(s: Session) -> None:
    from nyxuri.system import theme as t

    subs = ["toggle", "dark", "light", "sync", "status"]
    labels = [
        msg("tui_theme_toggle"),
        msg("tui_theme_dark"),
        msg("tui_theme_light"),
        msg("tui_theme_sync"),
        msg("tui_theme_status"),
    ]
    focus = 0
    while True:
        index = s.choose(msg("tui_theme_title"), labels, focus=focus)
        if index is None:
            return
        focus = index
        sub = subs[index]
        if sub == "status":
            _run_outcome_task(s, labels[index], t.status)
        else:
            _run_outcome_task(s, labels[index], t.sync, sub)


def shell(s: Session) -> None:
    from nyxuri import cli

    labels = [
        msg("tui_shell_status"),
        msg("tui_shell_noctalia"),
        msg("tui_shell_nyxuri"),
        msg("tui_shell_bin"),
        msg("tui_shell_restart"),
    ]
    focus = 0
    while True:
        index = s.choose(msg("tui_shell_title"), labels, focus=focus)
        if index is None:
            return
        focus = index
        if index == 3:
            path = s.text(msg("tui_shell_bin_prompt"), allow_empty=False)
            if not path:
                continue
            args = ["set", "nyxuri-shell", path]
        else:
            args = [["status"], ["set", "noctalia"], ["set", "nyxuri-shell"], None, ["restart"]][index]
        _run_outcome_task(s, labels[index], cli._cmd_shell, args)


# --- Upkeep ---------------------------------------------------------------------

def clean(s: Session) -> None:
    from nyxuri.system import clean as c

    index = s.choose(msg("tui_clean_title"), [msg("tui_clean_run"), msg("tui_clean_dry")])
    if index is None:
        return
    c.DRY, c.ONLY_KEYS, c.WARN_COUNT, c.ACT_WARNED = False, None, 0, False
    _run_outcome_task(s, msg("tui_clean_title"), c.main, ["-n"] if index == 1 else [])


def snapshots(s: Session) -> None:
    from nyxuri.state import backup_configs, delete_backup, list_backups, rollback_configs

    labels = [
        msg("snapshot_sub_create"),
        msg("snapshot_sub_list"),
        msg("snapshot_sub_rollback"),
        msg("tui_snapshot_rollback_keep"),
        msg("snapshot_sub_delete"),
    ]
    while True:
        index = s.choose(msg("tui_snapshot_title"), labels)
        if index is None:
            return
        if index == 0:
            note = s.text(msg("tui_snapshot_note"))
            if note is None:
                continue
            _run_outcome_task(s, labels[0], lambda n=note: bool(backup_configs(note=n, interactive=True)))
            continue
        if index == 1:
            s.run_task(labels[1], lambda task: _call_with_hold(s, task, list_backups), hold_on_output=True)
        elif index in (2, 3):
            _run_outcome_task(s, labels[index], rollback_configs, "", keep_custom=index == 3)
            s.invalidate_workshop()
        else:
            _run_outcome_task(s, labels[index], delete_backup, "")


def uninstall(s: Session) -> None:
    from nyxuri.state import uninstall_nyxuri

    index = s.choose(msg("tui_uninstall_title"), [msg("tui_uninstall_pick"), msg("tui_uninstall_purge")])
    if index is None:
        return
    _run_outcome_task(s, msg("tui_uninstall_title"), uninstall_nyxuri, "" if index == 0 else "all")
    s.invalidate_workshop()


# --- Checks ---------------------------------------------------------------------

def doctor(s: Session) -> None:
    from nyxuri import cli

    s.run_task(
        msg("tui_step_doctor_all"),
        lambda task: _call_with_hold(s, task, cli._cmd_doctor, []),
        hold_on_output=True,
    )


def bug(s: Session) -> None:
    from nyxuri.system.doctor import generate_bug_report

    _run_outcome_task(s, msg("tui_step_bug"), lambda: generate_bug_report() is not None)


def language(s: Session) -> None:
    from nyxuri.system.i18n import get_lang, set_lang

    langs = ["zh", "en"]
    index = s.choose("语言 / Language", ["简体中文", "English"], langs.index(get_lang()))
    if index is not None:
        set_lang(langs[index])


# --- Main menu ------------------------------------------------------------------

MENU = (
    ("tui_group_plugins", (
        ("tui_workshop_title", workshop),
        ("tui_menu_forms", forms),
        ("tui_menu_add", add_plugin),
        ("tui_menu_update_plugin", update_plugin),
        ("tui_menu_remove", remove_plugin),
    )),
    ("tui_group_setup", (
        ("tui_menu_install", install),
        ("tui_menu_self_update", self_update),
        ("tui_menu_deps", deps),
        ("tui_menu_pkg", packages),
    )),
    ("tui_group_look", (
        ("tui_menu_theme", theme),
        ("tui_menu_shell", shell),
    )),
    ("tui_group_upkeep", (
        ("tui_menu_clean", clean),
        ("tui_menu_snapshot", snapshots),
        ("tui_menu_uninstall", uninstall),
    )),
    ("tui_group_checks", (
        ("tui_menu_doctor", doctor),
        ("tui_menu_bug", bug),
        ("tui_menu_language", language),
    )),
)

# Every CLI verb -> the menu entry that serves it (tui-design-system §6).
VERBS = {
    "list": workshop, "on": workshop, "off": workshop,
    "use": forms, "add": add_plugin, "remove": remove_plugin,
    "update": self_update, "install": install, "deps": deps, "pkg": packages,
    "theme": theme, "shell": shell,
    "clean": clean, "snapshot": snapshots, "rollback": snapshots, "uninstall": uninstall,
    "doctor": doctor, "bug": bug,
}
NOT_IN_TUI = {"help", "test", "enable", "disable"}


def menu_items():
    items, actions = [], []
    for group, entries in MENU:
        for i, (key, action) in enumerate(entries):
            items.append((msg(key), msg(group) if i == 0 else None))
            actions.append(action)
    return items, actions


def main_menu(s: Session) -> None:
    """Imperative menu loop (used when driving Session directly in tests)."""
    focus = 0
    while True:
        items, actions = menu_items()
        index = s.ask(lambda: ChooseScreen("", items, focus, wordmark=True))
        if index is None:
            return
        focus = index
        actions[index](s)


def run() -> int:
    from nyxuri.system.env import PENDING_UPGRADE_ENV
    from nyxuri.system.i18n import get_lang

    app = NyxuriApp()
    result = app.run_persistent()
    if isinstance(result, tuple) and len(result) == 2 and result[0] == "reexec":
        repo_dir = result[1]
        code = (
            "import sys; sys.path.insert(0, sys.argv[1]); "
            "from nyxuri.tui.__main__ import _main; sys.exit(_main())"
        )
        os.execve(
            sys.executable,
            [sys.executable, "-c", code, repo_dir],
            {**os.environ, PENDING_UPGRADE_ENV: "", "NYXURI_LANG": get_lang()},
        )
    if result == CANCEL:
        Record().result(None, msg("tui_cancelled"))
        return 130
    return 0
