"""Self-update and pending-upgrade reconciliation TUI flows."""

import os
import subprocess
from typing import List, Optional

from nyxuri.system.i18n import msg
from nyxuri.tui.app import TaskScreen
from nyxuri.tui.flows.core import Cancelled, Session, _TaskReporter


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

