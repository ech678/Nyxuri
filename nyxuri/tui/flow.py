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

    def choose(
        self,
        title: str,
        labels: List[str],
        focus: int = 0,
        *,
        body: Sequence[str] = (),
    ) -> Optional[int]:
        return self.ask(lambda: ChooseScreen(title, [(label, None) for label in labels], focus, body=body))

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
        self.has_output = False
        self.has_summary = False

    def post_line(self, line: str) -> None:
        self.has_output = True
        self.record.line(line)

    def post_result(self, kind: Optional[str], text: str) -> None:
        self.has_output = True
        self.record.result(kind, text)

    def post_phase(self, title: str, meta: str = "") -> None:
        self.has_output = True
        self.record.step(title)

    def post_step_start(self, key: str, title: str, tag: str = "") -> None:
        self.has_output = True

    def post_step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        self.has_output = True
        self.record.line(f"  {text}")

    def post_step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        self.has_output = True
        self.record.line(f"  {k}: {v}")

    def post_step_finish(self, key: str, status: str, summary: str = "", *, tag: Optional[str] = None) -> None:
        self.has_output = True
        if summary:
            self.record.result(status, summary)

    def post_summary(self, ok: bool, headline: str, rows=(), sections=()) -> None:
        self.has_summary = True
        self.record.result("ok" if ok else "fail", headline)


class _TaskReporter:
    """Adapter passed to pure-stdlib workflows for structured TaskScreen output."""

    def __init__(self, task: TaskScreen):
        self.task = task

    def phase(self, title: str, meta: str = "") -> None:
        self.task.post_phase(title, meta)

    def step_start(self, key: str, title: str, tag: str = "") -> None:
        self.task.post_step_start(key, title, tag)

    def step_line(self, key: str, text: str, *, kind: Optional[str] = None, dim: bool = True) -> None:
        self.task.post_step_line(key, text, kind=kind, dim=dim)

    def step_kv(self, key: str, k: str, v: str, *, kind: Optional[str] = None) -> None:
        self.task.post_step_kv(key, k, v, kind=kind)

    def step_finish(self, key: str, status: str, summary: str = "", *, tag: Optional[str] = None) -> None:
        self.task.post_step_finish(key, status, summary, tag=tag)

    def summary(self, ok: bool, headline: str, rows=(), sections=()) -> None:
        self.task.post_summary(ok, headline, rows, sections)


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


def _unit_meta(uid: str) -> tuple:
    """Return (manifest_or_None, type_label, target_disp, short_tag)."""
    from nyxuri.deploy import catalog
    from nyxuri.system.env import get_env

    try:
        m = catalog.load_plugin(uid)
    except Exception:
        return None, msg("tui_type_config"), f"~/.config/{uid}", ""
    if m.is_runtime:
        return m, msg("tui_type_runtime"), "", "runtime"
    if m.is_hook_only:
        return m, msg("tui_type_hook_only"), "", "hook-only"
    env = get_env()
    dest = str(env.config_dir / (m.target or uid))
    home = str(env.home)
    where = "~" + dest[len(home):] if dest.startswith(home) else dest
    if m.merge:
        return m, msg("tui_type_merge"), where, "merge"
    return m, msg("tui_type_config"), where, ""


# --- Plugins -------------------------------------------------------------------

def _render_unit_steps(
    task: TaskScreen,
    uid: str,
    steps,
    *,
    action: str,
) -> bool:
    """Render engine.plugin_on / plugin_off Steps cleanly inside a StepBlock."""
    from nyxuri.state import store

    described = describe_steps(steps)
    all_ok = bool(steps) and all(st.ok for st in steps)
    m, type_label, target_disp, short_tag = _unit_meta(uid)
    rec = store.get_plugin(uid) or {}
    form = str(rec.get("form") or "default")
    tag = short_tag or (form if action == "on" else "")
    key = f"unit:{uid}"
    if key not in getattr(task, "_steps", {}):
        task.post_step_start(key, uid, tag=tag)

    primary_kind, primary_line = described[0] if described else ("ok" if all_ok else "fail", "")
    status = "fail" if (not all_ok or primary_kind == "fail") else ("skip" if primary_kind == "skip" else "ok")
    if primary_line:
        task.post_step_line(key, primary_line, kind=primary_kind, dim=False)
    for extra_kind, extra_line in described[1:]:
        task.post_step_line(key, extra_line, kind=extra_kind, dim=False)

    if target_disp:
        if action == "on" and isinstance(rec.get("files"), dict) and rec["files"]:
            target_text = f"{target_disp} ({msg('tui_deployed_files', len(rec['files']))})"
        else:
            target_text = target_disp
        task.post_step_kv(key, msg("tui_kv_target"), target_text)
    if action == "on" and m is not None and not m.is_runtime and not m.is_hook_only and not m.merge and form != "default":
        task.post_step_kv(key, msg("tui_kv_form"), form)
    if action == "off" and rec.get("vault"):
        task.post_step_kv(key, msg("tui_kv_vault"), str(rec["vault"]))

    task.post_step_finish(key, status, tag=tag)
    task.has_summary = True
    task.hold_open = True
    return all_ok if steps else True


def _switch_on(s: Session, uid: str) -> None:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store
    from nyxuri.system.pkg import plugin_package_installer

    enabled = {u for u, r in store.all_plugins().items() if r.get("state") == "enabled"}
    incoming = [u for u in engine.plan_on(uid) if u not in enabled]
    missing = [p for u in incoming for p in engine.missing_packages(catalog.load_plugin(u))]
    if missing:
        ctx = [msg("tui_on_closure", " → ".join(incoming))] if len(incoming) > 1 else []
        if s.confirm([msg("tui_on_packages", " ".join(missing))], [msg("tui_choice_install"), msg("tui_choice_cancel")], context=ctx) != 0:
            return
    if s.app is not None and _needs_root(incoming) and not s.backend.ensure_sudo():
        return

    def _work(task: TaskScreen):
        _, _, _, short_tag = _unit_meta(uid)
        if missing:
            task.post_phase(msg("tui_phase_packages"))
        steps_key = f"unit:{uid}"
        if not missing:
            task.post_step_start(steps_key, uid, tag=short_tag)
        steps = s._run_in_task(task, engine.plugin_on, uid, install_packages=plugin_package_installer)
        if missing:
            task.post_phase(msg("tui_phase_unit"))
            task.post_step_start(steps_key, uid, tag=short_tag)
        return _render_unit_steps(task, uid, steps, action="on")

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
            lambda task: _render_unit_steps(task, uid, [Step(uid, True, "already-disabled")], action="off"),
            hold_on_output=True,
        )
        return
    m, _, target_disp, _ = _unit_meta(uid)
    if m is not None and m.is_runtime:
        body = [msg("tui_off_runtime_body", uid)]
    elif m is not None and m.is_hook_only:
        body = [msg("tui_off_hook_only_body", uid)]
    elif m is not None and m.merge:
        body = [msg("tui_off_merge_body", uid, target_disp)]
    else:
        body = [msg("tui_off_config_body", uid, target_disp)]
    ctx = [msg("tui_off_cascade", ", ".join(dependents))] if dependents else []
    if s.confirm(body, [msg("tui_choice_cancel"), msg("tui_choice_off")], default=0, context=ctx) != 1:
        return

    affected = [uid, *dependents]
    if s.app is not None and _needs_root(affected) and not s.backend.ensure_sudo():
        return

    def _work(task: TaskScreen):
        _, _, _, short_tag = _unit_meta(uid)
        task.post_step_start(f"unit:{uid}", uid, tag=short_tag)
        steps = s._run_in_task(task, engine.plugin_off, uid, cascade=bool(dependents))
        return _render_unit_steps(task, uid, steps, action="off")

    if s.app is None:
        s.record.step(msg("tui_step_off", uid))
        s.report(s.act(engine.plugin_off, uid, cascade=bool(dependents)))
    else:
        s.run_task(msg("tui_step_off", uid), _work, hold_on_output=True)
    s.invalidate_workshop()


def _plugin_doctor(s: Session, uid: str) -> None:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store

    def _work(task: TaskScreen):
        m, type_label, target_disp, short_tag = _unit_meta(uid)
        key = f"info:{uid}"
        task.post_step_start(key, uid, tag=short_tag)
        if m is None and uid not in store.all_plugins():
            task.post_step_finish(key, "fail", msg("cli_unknown_plugin", uid))
            task.has_summary = True
            task.hold_open = True
            return False
        if m is not None:
            if m.label:
                task.post_step_kv(key, msg("cli_detail_label"), m.label)
            if m.category:
                task.post_step_kv(key, msg("cli_detail_category"), m.category)
            task.post_step_kv(key, msg("tui_kv_type"), type_label)
            if target_disp:
                task.post_step_kv(key, msg("tui_kv_target"), target_disp)
            if m.dependencies:
                task.post_step_kv(key, msg("cli_detail_dependencies"), ", ".join(m.dependencies))
            pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
            if pkgs:
                task.post_step_kv(key, msg("cli_detail_packages"), ", ".join(pkgs))
            if m.requires_root or m.system_paths:
                paths = f" ({', '.join(m.system_paths)})" if m.system_paths else ""
                task.post_step_kv(key, msg("cli_detail_privilege"), f"root{paths}")
        rec = store.get_plugin(uid)
        if rec:
            task.post_step_kv(key, msg("cli_detail_state"), str(rec.get("state", "-")))
            task.post_step_kv(key, msg("cli_detail_form"), str(rec.get("form", "-")))
            if rec.get("vault"):
                task.post_step_kv(key, msg("cli_detail_vault"), str(rec["vault"]))
            if rec.get("updated"):
                task.post_step_kv(key, msg("cli_detail_updated"), str(rec["updated"]))
        else:
            task.post_step_kv(key, msg("cli_detail_state"), msg("cli_detail_never_switched"))
        try:
            audit = engine.audit_plugins(uid)
        except KeyError:
            audit = {}
        verdict = audit.get(uid)
        audit_kind = {"Synced": "ok", "Drifted": "warn", "Ghost": "fail"}.get(verdict or "")
        if verdict:
            task.post_step_kv(key, msg("cli_detail_audit"), verdict, kind=audit_kind)
        task.post_step_finish(key, audit_kind or "ok")
        task.has_summary = True
        task.hold_open = True
        return True

    s.run_task(msg("tui_step_doctor", uid), _work, hold_on_output=True)


def _call_with_hold(s: Session, task: TaskScreen, fn: Callable, *args, **kwargs):
    res = s._run_in_task(task, fn, *args, **kwargs)
    task.hold_open = True
    return res


def _workshop_handlers(s: Session) -> dict:
    return {
        "on": lambda uid: _switch_on(s, uid),
        "off": lambda uid: _switch_off(s, uid),
        "use": lambda uid: forms(s, uid),
        "doctor": lambda uid: _plugin_doctor(s, uid),
        "add": lambda _uid: add_plugin(s),
        "add_entry": lambda entry: add_plugin(
            s,
            source=str(entry.get("url") or ""),
            subpath=str(entry.get("subpath") or ""),
            ref=str(entry.get("ref") or ""),
            repo_label=str(entry.get("repo_slug") or ""),
        ) if isinstance(entry, dict) else None,
        "update_plugin": lambda uid: update_plugin(s, uid or None),
        "remove_plugin": lambda uid: remove_plugin(s, uid or None),
        "update_all": lambda _uid: update_all_plugins(s),
        "repo_add": lambda _uid: add_repo(s),
        "repo_edit": lambda slug: edit_repo(s, slug),
        "repo_remove": lambda slug: remove_repo(s, slug),
        "repo_restore_official": lambda _uid: restore_official_repo(s),
        "repo_refresh": lambda slug: refresh_repos(s, slug),
        "repo_refresh_all": lambda _uid: refresh_repos(s),
    }


def workshop(s: Session) -> None:
    handlers = _workshop_handlers(s)
    if s.app is not None:
        s.ask(
            lambda: WorkshopScreen(
                cache=s.workshop_cache,
                on_action=lambda verb, uid: handlers[verb](uid),
            )
        )
        return
    focus = None
    while True:
        answer = s.ask(lambda: WorkshopScreen(focus, cache=s.workshop_cache))
        if answer is None:
            return
        verb, focus = answer
        handlers[verb](focus)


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


def add_plugin(
    s: Session,
    source: Optional[str] = None,
    *,
    subpath: str = "",
    ref: str = "",
    repo_label: str = "",
) -> Optional[str]:
    from nyxuri.deploy import engine, repos as repo_mgr, sources as lifecycle
    from nyxuri.system.pkg import plugin_package_installer

    manual = source is None
    if manual:
        raw_source = s.text(msg("tui_add_prompt"), allow_empty=False)
        if not raw_source:
            return None
        source = raw_source.strip()
        if not subpath and not ref:
            raw_ref = s.text(msg("tui_add_ref_prompt"), allow_empty=True)
            if raw_ref is None:
                return None
            ref = raw_ref.strip()
    source_str = str(source or "").strip()
    if not source_str:
        return None
    resolved_url = source_str
    resolved_subpath = str(subpath or "").strip()
    resolved_ref = str(ref or "").strip()
    if not resolved_subpath:
        try:
            resolved = repo_mgr.resolve_install_spec(source_str)
        except ValueError as exc:
            def _bad_spec(task: TaskScreen):
                task.post_step_start("add", source_str)
                task.post_step_finish("add", "fail", msg("cli_add_refused", source_str, str(exc)))
                task.has_summary = True
                task.hold_open = True
                return False

            s.run_task(msg("tui_step_add", source_str), _bad_spec, hold_on_output=True)
            return None
        if resolved is not None:
            resolved_url = resolved["url"]
            resolved_subpath = resolved["subpath"]
            resolved_ref = resolved_ref or resolved["ref"]
            repo_label = repo_label or resolved.get("repo_slug", "")

    enable_choice = s.confirm([msg("tui_add_enable")], [msg("tui_choice_yes"), msg("tui_choice_no")])
    if enable_choice is None:
        return None
    enable = enable_choice == 0

    display_src = f"{resolved_url}#{resolved_subpath}" if resolved_subpath else resolved_url
    if repo_label:
        display_src = f"{repo_label} ({display_src})"
    installed_id: List[Optional[str]] = [None]

    def _work(task: TaskScreen):
        task.post_step_start("add", display_src)
        try:
            res = s._run_in_task(
                task,
                lifecycle.add,
                resolved_url,
                subpath=resolved_subpath,
                ref=resolved_ref,
            )
        except ValueError as exc:
            task.post_step_finish("add", "fail", msg("cli_add_refused", source_str, str(exc)))
            task.has_summary = True
            task.hold_open = True
            return False
        pid = res["id"]
        installed_id[0] = pid
        task.post_step_kv("add", msg("tui_kv_target"), res["dir"])
        task.post_step_finish("add", "ok", msg("cli_add_done", pid, res["dir"]))
        ok = True
        if enable:
            if _needs_root([pid]) and not s.backend.ensure_sudo():
                task.post_result("fail", msg("tui_sudo_aborted"))
                task.has_summary = True
                task.hold_open = True
                return False
            task.post_step_start(f"unit:{pid}", pid)
            steps = s._run_in_task(task, engine.plugin_on, pid, install_packages=plugin_package_installer)
            ok = _render_unit_steps(task, pid, steps, action="on")
        else:
            task.post_step_kv("add", msg("tui_kv_next"), msg("tui_add_off_hint"))
        task.has_summary = True
        task.hold_open = True
        return ok

    s.run_task(msg("tui_step_add", source_str), _work, hold_on_output=True)
    s.invalidate_workshop(clear_details=True)
    s.workshop_cache.pop("updates", None)
    return installed_id[0]


def remove_plugin(s: Session, uid: Optional[str] = None) -> None:
    from nyxuri.deploy import sources as lifecycle

    if not uid:
        uid = _pick_third_party(s, msg("tui_remove_title"))
    if not uid:
        return
    if s.confirm([msg("tui_remove_confirm", uid)], [msg("tui_choice_cancel"), msg("tui_choice_delete")], default=0) != 1:
        return

    def _work(task: TaskScreen):
        task.post_step_start("remove", uid)
        res = s._run_in_task(task, lifecycle.remove, uid)
        if res.get("off_failed"):
            task.post_step_finish("remove", "fail", msg("cli_remove_off_failed", uid))
            task.has_summary = True
            task.hold_open = True
            return False
        if res.get("backup"):
            task.post_step_kv("remove", msg("tui_kv_vault"), str(res["backup"]))
        task.post_step_finish("remove", "ok", msg("cli_remove_done", uid))
        task.has_summary = True
        task.hold_open = True
        return True

    s.run_task(msg("tui_step_remove", uid), _work, hold_on_output=True)
    s.invalidate_workshop(clear_details=True)
    updates = s.workshop_cache.get("updates")
    if isinstance(updates, dict):
        updates.pop(uid, None)


def _cleanup_staged_preview(preview: Optional[dict]) -> None:
    from pathlib import Path
    import shutil

    if not isinstance(preview, dict):
        return
    staged = preview.get("staged_repo")
    if isinstance(staged, Path) and staged.exists():
        shutil.rmtree(staged, ignore_errors=True)


def update_plugin(s: Session, uid: Optional[str] = None) -> None:
    from nyxuri.deploy import sources as lifecycle

    if not uid:
        uid = _pick_third_party(s, msg("tui_update_plugin_title"))
    if not uid:
        return
    try:
        preview = s.loading(msg("tui_loading_update"), lambda: lifecycle.update(uid))
    except (KeyError, ValueError) as exc:
        def _err(task: TaskScreen):
            task.post_step_start("upd-err", uid)
            task.post_step_finish("upd-err", "fail", str(exc))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(msg("tui_step_update_plugin", uid), _err, hold_on_output=True)
        return

    diff = preview.get("diff") or ""
    if not diff:
        _cleanup_staged_preview(preview)
        updates = s.workshop_cache.get("updates")
        if isinstance(updates, dict):
            updates[uid] = {
                "id": uid,
                "has_update": False,
                "local_only": False,
                "diff_files": [],
                "error": "",
                "ref": preview.get("ref", ""),
            }

        def _uptodate(task: TaskScreen):
            task.post_step_start("upd", uid, tag=preview.get("ref", ""))
            task.post_step_finish("upd", "skip", msg("tui_update_uptodate", uid))
            task.has_summary = True
            task.hold_open = True
            return True

        s.run_task(msg("tui_step_update_plugin", uid), _uptodate, hold_on_output=True)
        return

    ctx = [msg("cli_update_preview", uid, preview["ref"]), *diff.splitlines()]
    if s.confirm([msg("tui_update_diff_confirm", uid)], [msg("tui_choice_apply"), msg("tui_choice_cancel")], default=0, context=ctx) != 0:
        _cleanup_staged_preview(preview)
        return

    def _work(task: TaskScreen):
        task.post_step_start("upd", uid, tag=preview.get("ref", ""))
        try:
            applied = s._run_in_task(task, lifecycle.update_apply, uid, preview)
        except ValueError as exc:
            task.post_step_finish("upd", "fail", msg("cli_update_refused", uid, str(exc)))
            task.has_summary = True
            task.hold_open = True
            return False
        for line in diff.splitlines():
            task.post_step_line("upd", line)
        note = msg("cli_update_redeployed", uid) if applied.get("redeployed") else msg("tui_update_disabled_hint")
        task.post_step_kv("upd", msg("tui_kv_next"), note)
        task.post_step_finish("upd", "ok", msg("cli_update_done", uid))
        task.has_summary = True
        task.hold_open = True
        return True

    s.run_task(msg("tui_step_update_plugin", uid), _work, hold_on_output=True)
    s.invalidate_workshop(clear_details=True)
    updates = s.workshop_cache.get("updates")
    if isinstance(updates, dict):
        updates.pop(uid, None)


def check_plugin_updates(s: Session, plugin_id: str = "") -> Dict[str, dict]:
    """Run non-mutating update check and cache results in session.workshop_cache."""
    from nyxuri.deploy import sources as lifecycle

    if s.app is not None:
        rows = s.loading(msg("tui_update_check_title"), lambda: lifecycle.check_updates(plugin_id))
    else:
        rows = lifecycle.check_updates(plugin_id)
    mapped: Dict[str, dict] = {}
    existing = s.workshop_cache.get("updates")
    if plugin_id and isinstance(existing, dict):
        mapped.update(existing)
    for row in rows:
        pid = row.get("id")
        if pid:
            mapped[pid] = row
    s.workshop_cache["updates"] = mapped
    return mapped


def update_all_plugins(s: Session) -> None:
    """Confirm and batch-update all git-managed third-party plugins."""
    from nyxuri.deploy import sources as lifecycle

    ids = _third_party()
    if not ids:
        s.run_task(
            msg("tui_update_all_title"),
            lambda task: task.post_result(None, msg("tui_no_third_party")),
            hold_on_output=True,
        )
        return
    if s.confirm([msg("tui_update_all_confirm")], [msg("tui_choice_apply"), msg("tui_choice_cancel")], default=0) != 0:
        return

    def _work(task: TaskScreen):
        results = s._run_in_task(task, lifecycle.update_all)
        all_ok = True
        for row in results:
            pid = row.get("id", "")
            status = row.get("status", "")
            key = f"upd:{pid}"
            task.post_step_start(key, pid, tag=row.get("ref", ""))
            if status == "updated":
                note = msg("cli_update_redeployed", pid) if row.get("redeployed") else msg("tui_update_status_updated")
                task.post_step_finish(key, "ok", note)
            elif status == "up-to-date":
                task.post_step_finish(key, "skip", msg("tui_update_status_ok"))
            elif status == "skipped":
                task.post_step_finish(key, "skip", msg("tui_update_status_skipped"))
            else:
                all_ok = False
                task.post_step_finish(key, "fail", str(row.get("error") or msg("tui_failed")))
        task.has_summary = True
        task.hold_open = True
        return all_ok

    s.run_task(msg("tui_update_all_title"), _work, hold_on_output=True)
    s.invalidate_workshop(clear_details=True)
    s.workshop_cache.pop("updates", None)


# --- Repositories --------------------------------------------------------------

def toggle_repo_inline(slug: str, enabled: bool) -> tuple[bool, str]:
    """Fast-path enable/disable for a plugin repository."""
    from nyxuri.deploy import repos as repo_mgr

    try:
        repo_mgr.set_repo_enabled(slug, enabled)
    except (KeyError, ValueError, OSError) as exc:
        return False, str(exc) or msg("tui_repo_toggle_failed")
    key = "cli_repo_enabled" if enabled else "cli_repo_disabled"
    from nyxuri.tui.app import plain

    return True, plain(msg(key, slug))


def add_repo(s: Session) -> Optional[str]:
    from nyxuri.deploy import repos as repo_mgr
    from nyxuri.tui.repos_ui import RepoFormScreen

    if s.app is not None:
        data = s.ask(lambda: RepoFormScreen(mode="add"))
        if not isinstance(data, dict):
            return None
        slug = data["slug"]
        url = data["url"]
        name = data["name"]
        ref = data["ref"]
        enabled = bool(data.get("enabled", True))
    else:
        slug = s.text(msg("tui_repo_slug"), allow_empty=False)
        if not slug:
            return None
        url = s.text(msg("tui_repo_url"), allow_empty=slug == repo_mgr.OFFICIAL_SLUG)
        if url is None:
            return None
        name = ""
        ref = ""
        enabled = True

    try:
        rec = repo_mgr.add_repo(slug, url, name=name, ref=ref, enabled=enabled)
    except (KeyError, ValueError, OSError) as exc:
        def _err(task: TaskScreen):
            task.post_step_start("repo-add", slug)
            task.post_step_finish("repo-add", "fail", str(exc))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(msg("tui_add_repo_title"), _err, hold_on_output=True)
        return None
    return rec["slug"]


def edit_repo(s: Session, slug: str) -> bool:
    from nyxuri.deploy import repos as repo_mgr
    from nyxuri.tui.repos_ui import RepoFormScreen

    try:
        current = repo_mgr.get_repo_info(slug)
    except KeyError:
        return False
    if s.app is not None:
        data = s.ask(lambda: RepoFormScreen(mode="edit", repo=current))
        if not isinstance(data, dict):
            return False
        name = data["name"]
        url = data["url"]
        ref = data["ref"]
    else:
        url = s.text(msg("tui_repo_url"), value=current.get("url", ""), allow_empty=False)
        if url is None:
            return False
        name = current.get("name", slug)
        ref = current.get("ref", "")

    try:
        repo_mgr.edit_repo(slug, name=name, url=url, ref=ref)
    except (KeyError, ValueError, OSError) as exc:
        def _err(task: TaskScreen):
            task.post_step_start("repo-edit", slug)
            task.post_step_finish("repo-edit", "fail", str(exc))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(msg("tui_edit_repo_title", slug), _err, hold_on_output=True)
        return False
    return True


def remove_repo(s: Session, slug: str) -> bool:
    from nyxuri.deploy import repos as repo_mgr

    if s.confirm(
        [msg("tui_repo_remove_confirm", slug)],
        [msg("tui_choice_cancel"), msg("tui_choice_delete")],
        default=0,
    ) != 1:
        return False
    try:
        repo_mgr.remove_repo(slug)
    except (KeyError, ValueError, OSError) as exc:
        def _err(task: TaskScreen):
            task.post_step_start("repo-rm", slug)
            task.post_step_finish("repo-rm", "fail", str(exc))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(slug, _err, hold_on_output=True)
        return False
    return True


def restore_official_repo(s: Session) -> bool:
    from nyxuri.deploy import repos as repo_mgr

    try:
        repo_mgr.add_repo(repo_mgr.OFFICIAL_SLUG, enabled=False)
    except (ValueError, OSError) as exc:
        def _err(task: TaskScreen):
            task.post_step_start("repo-official", repo_mgr.OFFICIAL_SLUG)
            task.post_step_finish("repo-official", "fail", str(exc))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(msg("tui_ws_act_restore_official"), _err, hold_on_output=True)
        return False
    return True


def refresh_repos(s: Session, slug: str = "", *, force: bool = False) -> None:
    from nyxuri.deploy import repos as repo_mgr
    from nyxuri.tui.app import plain

    title = msg("tui_repo_sync_title", slug) if slug else msg("tui_repo_sync_all_title")

    def _work(task: TaskScreen):
        if slug:
            key = f"repo:{slug}"
            task.post_step_start(key, slug)
            try:
                res = s._run_in_task(task, repo_mgr.refresh_repo, slug, force=force)
            except (KeyError, ValueError, OSError) as exc:
                task.post_step_finish(key, "fail", str(exc))
                task.has_summary = True
                task.hold_open = True
                return False
            if res.get("skipped"):
                task.post_step_finish(key, "skip", plain(msg("cli_repo_refresh_fresh", slug)))
            else:
                task.post_step_finish(key, "ok", plain(msg("cli_repo_refresh_done", slug)))
            task.has_summary = True
            task.hold_open = True
            return True

        results = s._run_in_task(task, repo_mgr.refresh_all, force=force, include_disabled=False)
        if not results:
            task.post_result("skip", msg("tui_repo_sync_none"))
            task.has_summary = True
            task.hold_open = True
            return True
        all_ok = True
        for row in results:
            rslug = row.get("slug", "")
            key = f"repo:{rslug}"
            task.post_step_start(key, rslug)
            if not row.get("ok"):
                all_ok = False
                task.post_step_finish(key, "fail", str(row.get("error") or msg("tui_failed")))
            elif row.get("skipped"):
                task.post_step_finish(key, "skip", plain(msg("cli_repo_refresh_fresh", rslug)))
            else:
                task.post_step_finish(key, "ok", plain(msg("cli_repo_refresh_done", rslug)))
        task.has_summary = True
        task.hold_open = True
        return all_ok

    s.run_task(title, _work, hold_on_output=True)


def repos_menu(s: Session) -> None:
    """Open the Repositories view directly (or submenu when headless)."""
    from nyxuri.deploy import repos as repo_mgr

    if s.app is not None:
        handlers = _workshop_handlers(s)
        s.ask(
            lambda: WorkshopScreen(
                cache=s.workshop_cache,
                initial_tab="repos",
                on_action=lambda verb, uid: handlers[verb](uid),
            )
        )
        return

    def _manage_existing(sess: Session) -> None:
        entries = repo_mgr.list_repos(include_disabled=True)
        if not entries:
            sess.run_task(
                msg("tui_menu_repos"),
                lambda task: task.post_result(None, msg("tui_repo_empty")),
                hold_on_output=True,
            )
            return
        labels = [f"{'◉' if r['enabled'] else '◯'} {r['slug']}" for r in entries]
        idx = sess.choose(msg("tui_repo_submenu_manage"), labels)
        if idx is None:
            return
        slug = entries[idx]["slug"]
        enabled = bool(entries[idx]["enabled"])
        _submenu(sess, "tui_menu_repos", (
            ("tui_ws_act_off" if enabled else "tui_ws_act_on", lambda ss: toggle_repo_inline(slug, not enabled)),
            ("tui_ws_act_edit", lambda ss: edit_repo(ss, slug)),
            ("tui_ws_act_sync", lambda ss: refresh_repos(ss, slug)),
            ("tui_ws_act_remove", lambda ss: remove_repo(ss, slug)),
        ))

    _submenu(s, "tui_menu_repos", (
        ("tui_repo_submenu_manage", _manage_existing),
        ("tui_repo_submenu_add", add_repo),
        ("tui_repo_submenu_sync_all", lambda ss: refresh_repos(ss)),
        ("tui_repo_submenu_restore", restore_official_repo),
    ))


# --- Forms (use) -----------------------------------------------------------------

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


def _run_outcome_task(s: Session, title: str, fn: Callable, *args, **kwargs):
    s.backend.dismissed = False

    def _work(task: TaskScreen):
        ok = s._run_in_task(task, fn, *args, **kwargs)
        good = is_ok(ok)
        if s.backend.dismissed:
            task.post_result("skip", msg("tui_cancelled"))
            return True
        if not task.has_summary and (not good or not task.has_output):
            task.post_result("ok" if good else "fail", msg("tui_done") if good else msg("tui_failed"))
        task.hold_open = True
        return ok

    res = s.run_task(title, _work, hold_on_output=True)
    return res


# --- Setup ----------------------------------------------------------------------

def _build_preflight_context(
    selection: dict,
    *,
    is_update: bool,
    mode: str,
) -> dict:
    """Compute all package/AUR/mpvpaper/sudo requirements upfront before TaskScreen."""
    from nyxuri.deploy import catalog, engine
    from nyxuri.system.compositors import COMPOSITORS, detect_preferred_wm
    from nyxuri.system.pkg import (
        aur_helper_usable,
        get_missing_deps,
        probe_mpvpaper_leak,
    )
    from nyxuri.deploy.workflows import _configs_need_root

    chosen_configs = list(selection.get("configs") or [])
    do_wallpapers = bool(selection.get("wallpapers"))

    selected_wms = [c for c in chosen_configs if c in COMPOSITORS]
    if len(selected_wms) > 1:
        preferred = detect_preferred_wm()
        chosen_wm = preferred if preferred in selected_wms else selected_wms[0]
        chosen_configs = [c for c in chosen_configs if c not in COMPOSITORS or c == chosen_wm]
        selection["configs"] = chosen_configs

    skip_packages = mode == "config"
    missing_core: List[str] = []
    plugin_missing: List[str] = []
    needs_aur = False
    mpv_leak_ver: Optional[str] = None

    if not skip_packages:
        if mode == "full" and not is_update:
            missing_core = get_missing_deps()
            if "mpvpaper" in missing_core:
                needs_aur = True
            mpv_leak_ver = probe_mpvpaper_leak()
        known = set(catalog.plugin_ids())
        check_uids = [u for u in chosen_configs if u in known]
        if "theme" in known and "theme" not in check_uids:
            check_uids.append("theme")
        if do_wallpapers and "wallpapers" in known and "wallpapers" not in check_uids:
            check_uids.append("wallpapers")
        for uid in check_uids:
            try:
                m = catalog.load_plugin(uid)
                miss = engine.missing_packages(m)
                if miss:
                    plugin_missing.extend(miss)
                    if any(p in m.packages_aur for p in miss):
                        needs_aur = True
            except Exception:
                continue

    need_aur_bootstrap = bool(needs_aur and not aur_helper_usable())
    needs_sudo = (
        (not skip_packages and (bool(missing_core) or bool(plugin_missing) or need_aur_bootstrap or mode == "full" and not is_update))
        or _configs_need_root(chosen_configs)
    )
    return {
        "selection": selection,
        "skip_packages": skip_packages,
        "missing_core": missing_core,
        "plugin_missing": list(dict.fromkeys(plugin_missing)),
        "need_aur_bootstrap": need_aur_bootstrap,
        "mpv_leak_ver": mpv_leak_ver,
        "needs_sudo": needs_sudo,
    }


def _confirm_preflight(s: Session, info: dict, *, is_update: bool, mode: str) -> Optional[dict]:
    selection = info["selection"]
    chosen_configs = selection["configs"]
    do_wallpapers = selection["wallpapers"]
    preview = ", ".join(chosen_configs[:4]) + ("…" if len(chosen_configs) > 4 else "")

    ctx = [msg("tui_preflight_title")]
    if chosen_configs:
        ctx.append(msg("tui_preflight_configs", len(chosen_configs), preview))
    if do_wallpapers:
        ctx.append(msg("tui_preflight_wallpapers"))
    if info["skip_packages"]:
        ctx.append(msg("tui_preflight_skip_pkg"))
    elif mode == "full" and not is_update:
        ctx.append(msg("tui_preflight_deps"))
    if info["plugin_missing"]:
        pkgs_preview = ", ".join(info["plugin_missing"][:5]) + ("…" if len(info["plugin_missing"]) > 5 else "")
        ctx.append(msg("tui_on_packages", pkgs_preview))
    if info["need_aur_bootstrap"]:
        ctx.append(msg("tui_preflight_aur"))
    if selection["backup"]:
        ctx.append(msg("tui_preflight_backup"))
    if info["needs_sudo"]:
        ctx.append(msg("tui_preflight_sudo"))

    if s.confirm(
        [msg("tui_preflight_body")],
        [msg("tui_preflight_start"), msg("tui_choice_cancel")],
        default=0,
        context=ctx,
    ) != 0:
        return None

    upgrade_mpvpaper = False
    if info["mpv_leak_ver"]:
        choice = s.confirm(
            [msg("tui_preflight_mpvpaper", info["mpv_leak_ver"])],
            [msg("tui_preflight_mpvpaper_yes"), msg("tui_choice_no")],
            default=1,
        )
        if choice is None:
            return None
        upgrade_mpvpaper = choice == 0

    if info["needs_sudo"] and not s.backend.ensure_sudo():
        return None

    return {
        "selection": selection,
        "skip_packages": info["skip_packages"],
        "auto_aur": True if info["need_aur_bootstrap"] else None,
        "upgrade_mpvpaper": upgrade_mpvpaper,
    }


def _preflight_selection(s: Session, *, is_update: bool, mode: str) -> Optional[dict]:
    """Run checklist + structured preflight confirmation + upfront sudo before TaskScreen."""
    from nyxuri.system.ask import CheckboxList
    from nyxuri.deploy.workflows import build_master_component_entries, parse_master_selection

    entries = s.loading(
        msg("tui_loading_components"),
        lambda: build_master_component_entries(is_update=is_update, mode=mode),
    )
    chk = CheckboxList("master_menu_title", entries, hint_key="selective_hint")
    chosen_keys = s.backend.checklist(chk, False)
    if s.backend.cancelled:
        s.backend.cancelled = False
        raise Cancelled
    if not chosen_keys:
        return None
    selection = parse_master_selection(chosen_keys)
    if not selection["configs"] and not selection["wallpapers"]:
        return None

    info = s.loading(
        msg("tui_loading_components"),
        lambda: _build_preflight_context(selection, is_update=is_update, mode=mode),
    )
    return _confirm_preflight(s, info, is_update=is_update, mode=mode)


def _ensure_nyxuri_shell_deps_tui(s: Session) -> bool:
    """Check and interactively install missing nyxuri-shell runtime packages in TUI."""
    from nyxuri import cli
    from nyxuri.system.shell import missing_nyxuri_shell_packages

    missing = s.loading(msg("tui_loading_deps"), missing_nyxuri_shell_packages)
    if not missing:
        return True
    if s.confirm(
        [msg("tui_on_packages", " ".join(missing))],
        [msg("tui_choice_install"), msg("tui_choice_cancel")],
    ) != 0:
        return False
    if s.app is not None and not s.backend.ensure_sudo():
        return False
    ok = _run_outcome_task(
        s,
        msg("tui_pkg_install_step", " ".join(missing)),
        cli._install_shell_packages,
        missing,
        automatic=True,
    )
    return is_ok(ok)


def _run_install_with_plan(s: Session, mode: str, plan: dict) -> bool:
    from nyxuri.deploy.workflows import install_configs_workflow

    def _work(task: TaskScreen):
        kwargs = {
            "selection": plan["selection"],
            "reporter": _TaskReporter(task),
        }
        if plan.get("skip_packages"):
            kwargs["skip_packages"] = True
        if plan.get("auto_aur") is not None:
            kwargs["auto_aur"] = plan["auto_aur"]
        if plan.get("upgrade_mpvpaper"):
            kwargs["upgrade_mpvpaper"] = True
        ok = s._run_in_task(
            task,
            install_configs_workflow,
            mode,
            **kwargs,
        )
        task.has_summary = True
        task.hold_open = True
        return ok

    res = s.run_task(msg("tui_install_title"), _work, hold_on_output=True)
    s.invalidate_workshop()
    if is_ok(res) and mode == "full" and not plan.get("skip_packages"):
        from nyxuri.state.store import active_shell
        if active_shell() == "nyxuri-shell":
            _ensure_nyxuri_shell_deps_tui(s)
    return is_ok(res)


def _express_selection() -> dict:
    from nyxuri.system.compositors import get_main_wm
    from nyxuri.deploy.workflows import build_master_component_entries, parse_master_selection

    entries = build_master_component_entries(is_update=False, mode="full")
    main_wm = f"config_{get_main_wm()}"
    has_main_wm = any(e.key == main_wm for e in entries)
    chosen_keys: List[str] = []
    for e in entries:
        if e.is_separator:
            continue
        if e.radio_group == "wm" and has_main_wm:
            if e.key == main_wm:
                chosen_keys.append(e.key)
            continue
        if e.checked:
            chosen_keys.append(e.key)
    return parse_master_selection(chosen_keys)


def welcome_probe_line() -> str:
    """Ultra-concise 1-line local environment summary for WelcomeScreen."""
    import shutil
    from nyxuri.system.compositors import COMPOSITORS
    from nyxuri.system.env import get_env
    from nyxuri.system.pkg import aur_helper

    bits: List[str] = []
    if shutil.which("pacman"):
        bits.append("Arch")
        helper = aur_helper()
        if helper:
            bits.append(helper)
    else:
        bits.append(msg("tui_env_nonarch"))

    conf = get_env().config_dir
    probe_names = sorted(set(COMPOSITORS.keys()) | {"kitty", "fish", "noctalia"})
    existing = [name for name in probe_names if (conf / name).exists()]
    if existing:
        preview = ", ".join(existing[:3]) + ("…" if len(existing) > 3 else "")
        bits.append(msg("tui_env_existing", preview))
    return "   ".join(bits)


def welcome_probe_lines() -> List[str]:
    """Compat wrapper returning the concise welcome probe line."""
    return [welcome_probe_line()]


def probe_overview_state() -> dict:
    """Fast background probe for OverviewPane (theme, running shell, audit issues)."""
    from nyxuri.deploy import engine
    from nyxuri.state import store
    from nyxuri.system import shell as sh
    from nyxuri.system import theme as t

    try:
        theme_mode = t._mode_from_system()
    except Exception:
        theme_mode = ""
    shell_name = store.active_shell()
    try:
        running_name, running_pid = sh.probe_running_shell()
        shell_running = bool(running_name and running_pid)
    except Exception:
        shell_running = False
    try:
        audit = engine.audit_plugins()
        issues = sorted(
            (uid, st) for uid, st in audit.items() if st in ("Drifted", "Ghost")
        )
    except Exception:
        issues = []
    return {
        "theme": theme_mode,
        "shell": shell_name,
        "shell_running": shell_running,
        "issues": issues,
    }


def toggle_theme_inline() -> tuple[bool, str]:
    """Toggle dark/light theme quietly without opening TaskScreen."""
    from nyxuri.system import theme as t

    try:
        curr = t._mode_from_system()
        target = "light" if curr == "dark" else "dark"
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            rc = t.sync(target)
        return rc == 0, target
    except Exception:
        return False, ""


def try_quick_plugin_on(s: Session, uid: str) -> tuple[bool, bool, str]:
    """Enable a single plugin inline when no package installs, cascade, or root needed.

    Returns (handled_inline, ok, toast_text).
    """
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store

    try:
        enabled = {u for u, r in store.all_plugins().items() if r.get("state") == "enabled"}
        incoming = [u for u in engine.plan_on(uid) if u not in enabled]
        if len(incoming) > 1 or _needs_root(incoming):
            return False, False, ""
        missing = [p for u in incoming for p in engine.missing_packages(catalog.load_plugin(u))]
        if missing:
            return False, False, ""
    except Exception:
        return False, False, ""

    try:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            steps = engine.plugin_on(uid)
        ok = bool(steps) and all(st.ok for st in steps)
        s.invalidate_workshop()
        if ok:
            return True, True, msg("tui_toast_on", uid)
        return True, False, msg("tui_failed")
    except Exception:
        return False, False, ""


def quick_form_apply(app: str, name: str) -> bool:
    """Apply a form quietly without opening TaskScreen."""
    from nyxuri.deploy import forms as f

    try:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            res = f.apply_form(app, name)
        return is_ok(res)
    except Exception:
        return False


def quick_slot_apply(app: str, slot: str, variant: str) -> bool:
    """Apply a slot variant quietly without opening TaskScreen."""
    from nyxuri.deploy import forms as f

    try:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            res = f.use_form(app, slot, variant)
        return is_ok(res)
    except Exception:
        return False


def welcome_action(s: Session, action: str):
    """Handle WelcomeScreen choice ('express' / 'custom' / 'skip')."""
    from nyxuri.state import store

    if action == "skip":
        store.mark_onboarded()
        return True

    if action == "express":
        import shutil
        mode = "full" if shutil.which("pacman") else "config"
        plan = s.loading(
            msg("tui_loading_components"),
            lambda: _build_preflight_context(_express_selection(), is_update=False, mode=mode),
        )
        confirmed = _confirm_preflight(s, plan, is_update=False, mode=mode)
        if confirmed is None:
            return False
        ok = _run_install_with_plan(s, mode, confirmed)
    else:
        install(s)
        ok = store.is_onboarded()

    if not store.is_onboarded():
        return False

    after = s.choose(
        msg("tui_welcome_done_title"),
        [msg("tui_welcome_exit"), msg("tui_welcome_go_panel")],
        body=[msg("tui_welcome_done_body")],
    )
    if after == 0:
        return "exit"
    return True


def install(s: Session) -> None:
    import shutil
    from nyxuri.deploy.workflows import install_configs_workflow

    index = s.choose(
        msg("tui_install_title"),
        [msg("tui_install_full"), msg("tui_install_config")],
        body=[msg("tui_install_body")],
    )
    if index is None:
        return
    mode = ("full", "config")[index]
    if s.app is None:
        _run_outcome_task(s, msg("tui_install_title"), install_configs_workflow, mode)
        s.invalidate_workshop()
        return

    if mode == "full" and not shutil.which("pacman"):
        def _unsupported(task: TaskScreen):
            task.post_step_start("distro", msg("tui_install_title"))
            task.post_step_line("distro", msg("distro_unsupported_hint"))
            task.post_step_finish("distro", "fail", msg("distro_unsupported"))
            task.has_summary = True
            task.hold_open = True
            return False

        s.run_task(msg("tui_install_title"), _unsupported, hold_on_output=True)
        return

    plan = _preflight_selection(s, is_update=False, mode=mode)
    if plan is None:
        return
    _run_install_with_plan(s, mode, plan)


def _head_rev(repo_dir) -> str:
    head = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=repo_dir,
        capture_output=True,
        text=True,
        check=False,
    )
    return head.stdout.strip() if head.returncode == 0 else ""


def _git_out(repo_dir, args: List[str], timeout: int = 15) -> tuple[int, str]:
    env = {**os.environ, "LC_ALL": "C"}
    try:
        res = subprocess.run(
            ["git", *args],
            cwd=repo_dir,
            capture_output=True,
            text=True,
            check=False,
            env=env,
            timeout=timeout,
        )
        return res.returncode, res.stdout.strip()
    except (OSError, subprocess.TimeoutExpired) as exc:
        return 1, str(exc)


def _probe_self_update(env) -> dict:
    """Inspect upstream update state before pulling anything."""
    import shutil
    from nyxuri.state import store

    if env.run_mode == "system":
        cur = env.version
        latest = ""
        if shutil.which("pacman"):
            res = subprocess.run(
                ["pacman", "-Qu", "nyxuri-git"],
                capture_output=True,
                text=True,
                check=False,
                env={**os.environ, "LC_ALL": "C"},
                timeout=10,
            )
            if res.returncode == 0 and res.stdout.strip():
                latest = res.stdout.strip().splitlines()[0]
        return {"mode": "system", "current": cur, "latest": latest}

    if not shutil.which("git") or not (env.repo_dir / ".git").is_dir():
        return {"mode": env.run_mode, "ok": False, "error": msg("git_required")}

    _, dirty_out = _git_out(env.repo_dir, ["status", "--porcelain"])
    dirty = bool(dirty_out)
    _, cur_sha = _git_out(env.repo_dir, ["rev-parse", "--short", "HEAD"])

    rc_up, _ = _git_out(env.repo_dir, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"])
    remote_ref = "@{u}" if rc_up == 0 else "origin/main"
    if rc_up == 0:
        rc_fetch, fetch_err = _git_out(
            env.repo_dir,
            ["-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=15", "fetch", "--quiet"],
            timeout=30,
        )
    else:
        rc_fetch, fetch_err = _git_out(
            env.repo_dir,
            ["-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=15", "fetch", "--quiet", "--depth", "1", "origin", "main"],
            timeout=30,
        )
    if rc_fetch != 0:
        return {"mode": env.run_mode, "ok": False, "error": fetch_err or msg("updating_failed")}

    _, new_sha = _git_out(env.repo_dir, ["rev-parse", "--short", remote_ref])
    _, cnt_raw = _git_out(env.repo_dir, ["rev-list", "--count", f"HEAD..{remote_ref}"])
    total = int(cnt_raw) if cnt_raw.isdigit() else 0
    _, log_raw = _git_out(env.repo_dir, ["log", "--oneline", "-n", "10", f"HEAD..{remote_ref}"])
    commits = [l for l in log_raw.splitlines() if l.strip()]
    _, diff_files_raw = _git_out(env.repo_dir, ["diff", "--name-only", f"HEAD..{remote_ref}"])
    enabled = {u for u, r in store.all_plugins().items() if r.get("state") == "enabled"}
    affected = sorted({
        parts[1]
        for line in diff_files_raw.splitlines()
        for parts in (line.strip().split("/"),)
        if len(parts) >= 2 and parts[0] == "plugins" and parts[1] in enabled
    })
    return {
        "mode": env.run_mode,
        "ok": True,
        "dirty": dirty,
        "cur_sha": cur_sha or env.version,
        "new_sha": new_sha or "HEAD",
        "total": total,
        "commits": commits,
        "affected": affected,
        "up_to_date": total == 0,
    }


def self_update(s: Session) -> None:
    from nyxuri.system.env import get_env
    from nyxuri.system.net import safe_git_pull

    env = get_env()
    did_reexec = [False]

    if s.app is not None:
        info = s.loading(msg("tui_loading_update"), lambda: _probe_self_update(env))
        if info.get("mode") == "system":
            def _sys_info(task: TaskScreen):
                task.post_step_start("upd-sys", msg("tui_update_system_title"))
                if info.get("latest"):
                    task.post_step_finish("upd-sys", "warn", msg("tui_update_system_avail", info["current"], info["latest"]))
                else:
                    task.post_step_finish("upd-sys", "skip", msg("tui_update_system_none", info["current"]))
                task.has_summary = True
                task.hold_open = True
                return True

            s.run_task(msg("tui_step_self_update"), _sys_info, hold_on_output=True)
            return

        if not info.get("ok"):
            def _probe_err(task: TaskScreen):
                task.post_step_start("upd-err", msg("tui_step_self_update"))
                task.post_step_finish("upd-err", "fail", info.get("error") or msg("updating_failed"))
                task.has_summary = True
                task.hold_open = True
                return False

            s.run_task(msg("tui_step_self_update"), _probe_err, hold_on_output=True)
            return

        if info.get("up_to_date"):
            def _uptodate(task: TaskScreen):
                task.post_step_start("upd-ok", msg("tui_step_self_update"), tag=info.get("cur_sha", ""))
                task.post_step_finish("upd-ok", "skip", msg("tui_self_update_uptodate"))
                task.has_summary = True
                task.hold_open = True
                return True

            s.run_task(msg("tui_step_self_update"), _uptodate, hold_on_output=True)
            return

        ctx = [msg("tui_update_preview_head", info["cur_sha"], info["new_sha"], info["total"])]
        if info["affected"]:
            ctx.append(msg("tui_update_affected", ", ".join(info["affected"])))
        else:
            ctx.append(msg("tui_update_unaffected"))
        if info["dirty"]:
            if info["mode"] == "repo":
                def _dirty_repo(task: TaskScreen):
                    task.post_step_start("upd-dirty", msg("tui_step_self_update"))
                    task.post_step_finish("upd-dirty", "warn", msg("tui_update_dirty_repo"))
                    task.has_summary = True
                    task.hold_open = True
                    return True

                s.run_task(msg("tui_step_self_update"), _dirty_repo, hold_on_output=True)
                return
            ctx.append(msg("tui_update_dirty_cache"))
        for c in info["commits"]:
            ctx.append(f"  {c}")

        if s.confirm(
            [msg("tui_update_confirm_body")],
            [msg("tui_choice_apply"), msg("tui_choice_cancel")],
            default=0,
            context=ctx,
        ) != 0:
            return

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


def _filtered_plugin_diff(uid: str) -> List[str]:
    """Diff template vs live dir excluding __custom__ and manifest preserve paths."""
    from nyxuri.deploy import catalog, config_item_dest, config_item_src

    src = config_item_src(uid)
    dest = config_item_dest(uid)
    if not src.exists() or not dest.exists():
        return []
    excludes = ["-x", "*__custom__*", "-x", "manifest.toml", "-x", "hooks", "-x", "__forms__"]
    try:
        m = catalog.load_plugin(uid)
        for p in m.preserve:
            excludes.extend(["-x", os.path.basename(p.rstrip("/"))])
    except Exception:
        pass
    res = subprocess.run(
        ["diff", "-urN", *excludes, str(dest), str(src)],
        capture_output=True,
        text=True,
        check=False,
    )
    return [line for line in res.stdout.splitlines() if not line.startswith("Only in " + str(dest))]


def _collect_upgrade_state() -> dict:
    from nyxuri.deploy import discover_config_items, engine
    from nyxuri.state import store
    from nyxuri.system.pkg import get_missing_deps

    recs = store.all_plugins()
    enabled = [u for u, r in recs.items() if r.get("state") == "enabled"]
    all_items = discover_config_items()
    candidates = [u for u in all_items if u in enabled] if enabled else list(all_items)
    try:
        audit = engine.audit_plugins()
    except Exception:
        audit = {}

    diffs = []
    for uid in candidates:
        lines = _filtered_plugin_diff(uid)
        if lines:
            diffs.append((uid, lines, audit.get(uid) == "Drifted"))

    return {
        "enabled": enabled,
        "all_items": all_items,
        "diffs": diffs,
        "audit": audit,
        "missing_deps": get_missing_deps(),
    }


def _show_upgrade_diffs(s: Session, precomputed: Optional[dict] = None) -> None:
    data = precomputed if precomputed is not None else s.loading(msg("tui_loading_update"), _collect_upgrade_state)
    diffs = data["diffs"]

    def _work(task: TaskScreen):
        if not diffs:
            task.post_step_start("diff", msg("tui_step_diff"))
            task.post_step_finish("diff", "skip", msg("tui_upgrade_no_diff"))
        else:
            task.post_phase(msg("tui_upgrade_diff_title"))
            for item, lines, _ in diffs:
                key = f"diff:{item}"
                task.post_step_start(key, item)
                for line in lines:
                    task.post_step_line(key, line, dim=False)
                task.post_step_finish(key, "warn", f"{len(lines)} lines")
        task.has_summary = True
        task.hold_open = True
        return True

    s.run_task(msg("tui_upgrade_diff_title"), _work, hold_on_output=True)


def _select_upgrade_plugins(s: Session, data: dict) -> Optional[dict]:
    from nyxuri.system.ask import CheckboxEntry, CheckboxList
    from nyxuri.deploy.workflows import parse_master_selection

    changed_ids = [uid for uid, _, _ in data["diffs"]]
    changed_set = set(changed_ids)
    enabled_set = set(data["enabled"])
    audit = data["audit"]

    entries: List[CheckboxEntry] = []
    if changed_ids:
        entries.append(CheckboxEntry("sep_changed", msg("tui_upgrade_group_changed"), is_separator=True))
        for uid in changed_ids:
            tag = msg("tui_upgrade_tag_drifted") if audit.get(uid) == "Drifted" else msg("tui_upgrade_tag_updated")
            entries.append(CheckboxEntry(f"config_{uid}", f"{uid}  {tag}", checked=True))

    others = [u for u in data["all_items"] if u not in changed_set]
    if others:
        entries.append(CheckboxEntry("sep_other", msg("tui_upgrade_group_other"), is_separator=True))
        for uid in others:
            checked = uid in enabled_set and not changed_ids
            entries.append(CheckboxEntry(f"config_{uid}", uid, checked=checked))

    entries.append(CheckboxEntry("sep_opt", msg("master_item_behavior"), is_separator=True))
    entries.append(CheckboxEntry("behavior_backup", msg("master_item_backup"), checked=True))

    chk = CheckboxList("tui_upgrade_select_title", entries, hint_key="selective_hint")
    chosen = s.backend.checklist(chk, False)
    if s.backend.cancelled:
        s.backend.cancelled = False
        raise Cancelled
    if not chosen:
        return None
    sel = parse_master_selection(chosen)
    if not sel["configs"]:
        return None

    missing_deps = data["missing_deps"]
    ctx = [msg("tui_preflight_title")]
    preview = ", ".join(sel["configs"][:4]) + ("…" if len(sel["configs"]) > 4 else "")
    ctx.append(msg("tui_preflight_configs", len(sel["configs"]), preview))
    if sel["backup"]:
        ctx.append(msg("tui_preflight_backup"))
    if missing_deps:
        ctx.append(msg("tui_upgrade_new_deps", ", ".join(missing_deps)))
        ctx.append(msg("tui_preflight_sudo"))

    if s.confirm(
        [msg("tui_preflight_body")],
        [msg("tui_preflight_start"), msg("tui_choice_cancel")],
        default=0,
        context=ctx,
    ) != 0:
        return None
    if missing_deps and not s.backend.ensure_sudo():
        return None
    return sel


def pending_upgrade(s: Session, flag: str) -> None:
    from nyxuri.system.pkg import install_selected_deps
    from nyxuri.deploy.workflows import check_new_deps_post_update, offer_overwrite_upgrade

    if flag in ("--force", "--deploy", "--no-deploy") or s.app is None:
        def _work_flag(task: TaskScreen):
            ok = s._run_in_task(task, offer_overwrite_upgrade, flag, reporter=_TaskReporter(task))
            s._run_in_task(task, check_new_deps_post_update)
            task.has_summary = True
            task.hold_open = True
            return ok

        s.run_task(msg("tui_step_after_update"), _work_flag, hold_on_output=True)
        s.invalidate_workshop()
        return

    data = s.loading(msg("tui_loading_update"), _collect_upgrade_state)
    changed_count = len(data["diffs"])
    body = [
        msg("tui_upgrade_body_changed", changed_count)
        if changed_count
        else msg("tui_upgrade_body_clean")
    ]
    while True:
        choice = s.choose(
            msg("tui_upgrade_ask_title"),
            [msg("tui_upgrade_apply_opt"), msg("tui_upgrade_diff_opt"), msg("tui_upgrade_skip_opt")],
            body=body,
        )
        if choice is None or choice == 2:
            return
        if choice == 1:
            _show_upgrade_diffs(s, precomputed=data)
            continue
        selection = _select_upgrade_plugins(s, data)
        if selection is None:
            continue
        missing_deps = data["missing_deps"]

        def _work(task: TaskScreen):
            ok = s._run_in_task(
                task,
                offer_overwrite_upgrade,
                "",
                selection=selection,
                reporter=_TaskReporter(task),
            )
            if missing_deps:
                task.post_phase(msg("tui_phase_deps"))
                s._run_in_task(task, install_selected_deps, missing_deps, auto_aur=True)
            task.has_summary = True
            task.hold_open = True
            return ok

        s.run_task(msg("tui_step_after_update"), _work, hold_on_output=True)
        s.invalidate_workshop()
        return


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

    _, names, _ = s.loading(msg("tui_loading_installed"), lambda: _captured(pkg.main, ["installed"]))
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
    from nyxuri.state.store import active_shell
    from nyxuri.system.i18n import text
    from nyxuri.system.shell import probe_running_shell

    labels = [
        msg("tui_shell_status"),
        msg("tui_shell_noctalia"),
        msg("tui_shell_nyxuri"),
        msg("tui_shell_bin"),
        msg("tui_shell_restart"),
    ]
    focus = 0
    while True:
        index = s.choose(msg("tui_shell_title"), labels, focus=focus, body=[msg("tui_shell_body")])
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
        needs_nyxuri_deps = index in (2, 3) or (index == 4 and active_shell() == "nyxuri-shell")
        if needs_nyxuri_deps and not _ensure_nyxuri_shell_deps_tui(s):
            continue
        task_label = labels[index]
        if index == 2:
            running_name, running_pid = probe_running_shell()
            if running_name == "nyxuri-shell" and running_pid:
                if s.confirm(
                    [text(
                        f"Nyxuri Shell 已在运行 (PID: {running_pid})。若桌面未显示或刚从息屏恢复，可重启刷新界面。",
                        f"Nyxuri Shell is already running (PID: {running_pid}). Restart to refresh the UI?",
                    )],
                    [text("重启刷新", "Restart"), text("取消", "Cancel")],
                ) != 0:
                    continue
                args = ["restart"]
                task_label = msg("tui_shell_restart")
        _run_outcome_task(s, task_label, cli._cmd_shell, args)


# --- Upkeep ---------------------------------------------------------------------

def clean(s: Session) -> None:
    from nyxuri.system import clean as c
    from nyxuri.system.ask import CheckboxEntry, CheckboxList
    from nyxuri.system.width import pad_display, truncate_display

    index = s.choose(msg("tui_clean_title"), [msg("tui_clean_run"), msg("tui_clean_dry")])
    if index is None:
        return
    c.DRY, c.ONLY_KEYS, c.WARN_COUNT, c.ACT_WARNED = False, None, 0, False
    if index == 1 or s.app is None:
        _run_outcome_task(s, msg("tui_clean_title"), c.main, ["-n"] if index == 1 else [])
        return

    def _scan_clean():
        flat_roots = c.flatpak_cache_roots()
        measured = c._measured_roots(flat_roots)
        sizes = {p: c.du(p) for p in measured}
        return c.build_tasks(sizes, flat_roots)

    tasks = s.loading(msg("tui_loading_components"), _scan_clean)
    if not tasks:
        s.run_task(
            msg("tui_clean_title"),
            lambda task: (task.post_result("skip", c.t("没有可清理的项目。", "Nothing to clean.")), setattr(task, "has_summary", True), setattr(task, "hold_open", True))[-1],
            hold_on_output=True,
        )
        return
    entries = [
        CheckboxEntry(
            key=x["key"],
            label=(
                f"{pad_display(truncate_display(x['label'], 29), 30)} "
                f"{pad_display(c.human(x['size']) if x['size'] else '—', 10)} "
                f"{x['target']}"
            ),
            checked=x["key"] not in c.DEFAULT_OFF,
        )
        for x in tasks
    ]
    chosen = s.backend.checklist(CheckboxList("clean_menu_title", entries, hint_key="clean_menu_hint"), False)
    if s.backend.cancelled:
        s.backend.cancelled = False
        raise Cancelled
    if not chosen:
        return
    _run_outcome_task(s, msg("tui_clean_title"), c.main, ["--only", ",".join(chosen)])


def snapshots(s: Session) -> None:
    from nyxuri.state import backup_configs, delete_backup, list_backups, rollback_configs
    from nyxuri.state.backup import _snapshot_label, get_all_backups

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
            backups = get_all_backups()
            if not backups:
                s.run_task(
                    msg("tui_snapshot_empty_title"),
                    lambda task: (task.post_result("skip", msg("tui_snapshot_none")), setattr(task, "has_summary", True), setattr(task, "hold_open", True))[-1],
                    hold_on_output=True,
                )
                continue
            pick = s.choose(msg("tui_snapshot_pick"), [_snapshot_label(i, b) for i, b in enumerate(backups, 1)])
            if pick is None:
                continue
            _run_outcome_task(s, labels[index], rollback_configs, str(pick + 1), keep_custom=index == 3)
            s.invalidate_workshop()
        else:
            backups = get_all_backups()
            if not backups:
                s.run_task(
                    msg("tui_snapshot_empty_title"),
                    lambda task: (task.post_result("skip", msg("tui_snapshot_none")), setattr(task, "has_summary", True), setattr(task, "hold_open", True))[-1],
                    hold_on_output=True,
                )
                continue
            if s.app is None:
                _run_outcome_task(s, labels[index], delete_backup, "")
                continue
            pick = s.choose(msg("tui_snapshot_pick"), [_snapshot_label(i, b) for i, b in enumerate(backups, 1)])
            if pick is None:
                continue
            _run_outcome_task(s, labels[index], delete_backup, str(pick + 1))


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
        set_lang(langs[index], persist=True)


# --- Submenus & Main menu -------------------------------------------------------

def _submenu(s: Session, title_key: str, items_spec: Sequence[tuple], *, body_key: str = "") -> None:
    labels = [msg(k) for k, _ in items_spec]
    body = [msg(body_key)] if body_key else ()
    focus = 0
    while True:
        index = s.choose(msg(title_key), labels, focus=focus, body=body)
        if index is None:
            return
        focus = index
        items_spec[index][1](s)


def third_party(s: Session) -> None:
    _submenu(s, "tui_menu_third_party", (
        ("tui_menu_add", add_plugin),
        ("tui_menu_update_plugin", update_plugin),
        ("tui_menu_update_all", update_all_plugins),
        ("tui_menu_remove", remove_plugin),
    ))


def look(s: Session) -> None:
    _submenu(s, "tui_menu_look", (
        ("tui_menu_theme", theme),
        ("tui_menu_shell", shell),
    ))


def software(s: Session) -> None:
    _submenu(s, "tui_menu_software", (
        ("tui_menu_deps", deps),
        ("tui_menu_pkg", packages),
    ))


def upkeep(s: Session) -> None:
    _submenu(s, "tui_menu_upkeep", (
        ("tui_menu_snapshot", snapshots),
        ("tui_menu_clean", clean),
        ("tui_menu_uninstall", uninstall),
    ))


def checks(s: Session) -> None:
    _submenu(s, "tui_menu_checks", (
        ("tui_menu_doctor", doctor),
        ("tui_menu_bug", bug),
    ))


MENU = (
    ("tui_group_plugins", (
        ("tui_workshop_title", workshop),
        ("tui_menu_forms", forms),
        ("tui_menu_repos", repos_menu),
        ("tui_menu_third_party", third_party),
    )),
    ("tui_group_look", (
        ("tui_menu_look", look),
    )),
    ("tui_group_setup", (
        ("tui_menu_install", install),
        ("tui_menu_self_update", self_update),
        ("tui_menu_software", software),
    )),
    ("tui_group_upkeep", (
        ("tui_menu_upkeep", upkeep),
    )),
    ("tui_group_checks", (
        ("tui_menu_checks", checks),
        ("tui_menu_language", language),
    )),
)

# Every CLI verb -> the menu entry that serves it (tui-design-system §6).
VERBS = {
    "list": workshop, "on": workshop, "off": workshop,
    "use": forms, "repo": repos_menu, "add": third_party, "remove": third_party,
    "update": self_update, "install": install, "deps": software, "pkg": software,
    "theme": look, "shell": look,
    "clean": upkeep, "snapshot": upkeep, "rollback": upkeep, "uninstall": upkeep,
    "doctor": checks, "bug": checks,
}
NOT_IN_TUI = {"help", "test", "enable", "disable"}


def menu_items():
    from nyxuri.state import store

    onboarded = store.is_onboarded()
    items, actions = [], []
    for group, entries in MENU:
        for i, (key, action) in enumerate(entries):
            label_key = "tui_menu_install_repair" if (key == "tui_menu_install" and onboarded) else key
            items.append((msg(label_key), msg(group) if i == 0 else None))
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
