"""Plugin workshop and third-party plugin lifecycle TUI flows."""

from typing import List, Optional

from nyxuri.system.i18n import msg
from nyxuri.system.steps import describe_steps
from nyxuri.tui.app import TaskScreen
from nyxuri.tui.flows.core import Session, _needs_root, _submenu, _unit_meta
from nyxuri.tui.flows.forms import forms
from nyxuri.tui.flows.repos import (
    add_repo,
    edit_repo,
    refresh_repos,
    remove_repo,
    restore_official_repo,
    toggle_repo_inline,
)
from nyxuri.tui.workshop import WorkshopScreen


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

