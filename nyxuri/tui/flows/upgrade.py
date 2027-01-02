"""Self-update and pending-upgrade reconciliation TUI flows."""

import os
from typing import Any, List, Optional

from nyxuri.deploy.source_utils import git_output
from nyxuri.system.i18n import msg
from nyxuri.system.proc import run_cmd
from nyxuri.tui.screens import TaskScreen
from nyxuri.tui.flows.core import Session, _TaskReporter


def _head_rev(repo_dir: Any) -> str:
    head = run_cmd(
        ["git", "rev-parse", "HEAD"],
        cwd=repo_dir,
        capture_output=True,
        text=True,
        check=False,
    )
    return head.stdout.strip() if head.returncode == 0 else ""


def _git_out(repo_dir: Any, args: List[str], timeout: int = 15) -> tuple[int, str]:
    res = git_output(args, cwd=repo_dir, timeout=timeout, env={"LC_ALL": "C"})
    if res.timed_out or res.error:
        return 1, res.error
    return res.returncode, res.stdout.strip()


def _probe_self_update(env: Any) -> dict:
    """Inspect upstream update state before pulling anything."""
    import shutil
    from nyxuri.state import store

    if env.run_mode == "system":
        cur = env.version
        latest = ""
        if shutil.which("pacman"):
            res = run_cmd(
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


def _handle_uptodate_self_update(s: Session, info: dict) -> None:
    data = s.loading(msg("tui_loading_update"), _collect_upgrade_state)
    if data["diffs"]:
        sync_configs(s, precomputed=data)
        return

    def _uptodate(task: TaskScreen) -> bool:
        task.post_step_start("upd-ok", msg("tui_step_self_update"), tag=info.get("cur_sha", ""))
        task.post_step_finish("upd-ok", "skip", msg("tui_self_update_uptodate"))
        task.has_summary = True
        task.hold_open = True
        return True

    s.run_task(msg("tui_step_self_update"), _uptodate, hold_on_output=True)


def _confirm_self_update(s: Session, info: dict) -> bool:
    ctx = [msg("tui_update_preview_head", info["cur_sha"], info["new_sha"], info["total"])]
    ctx.append(msg("tui_update_affected", ", ".join(info["affected"])) if info["affected"] else msg("tui_update_unaffected"))
    if info["dirty"]:
        if info["mode"] == "repo":
            def _dirty_repo(task: TaskScreen) -> bool:
                task.post_step_start("upd-dirty", msg("tui_step_self_update"))
                task.post_step_finish("upd-dirty", "warn", msg("tui_update_dirty_repo"))
                task.has_summary = True
                task.hold_open = True
                return True

            s.run_task(msg("tui_step_self_update"), _dirty_repo, hold_on_output=True)
            return False
        ctx.append(msg("tui_update_dirty_cache"))
    ctx.extend(f"  {c}" for c in info["commits"])
    return s.confirm([msg("tui_update_confirm_body")], [msg("tui_choice_apply"), msg("tui_choice_cancel")], default=0, context=ctx) == 0


def self_update(s: Session) -> None:
    from nyxuri.system.env import check_path_occlusion, get_env
    from nyxuri.system.net import safe_git_pull

    env = get_env()
    info = s.loading(msg("tui_loading_update"), lambda: _probe_self_update(env))
    if info.get("mode") == "system":
        def _sys_info(task: TaskScreen) -> bool:
            task.post_step_start("upd-sys", msg("tui_update_system_title"))
            detail = msg("tui_update_system_avail", info["current"], info["latest"]) if info.get("latest") else msg("tui_update_system_none", info["current"])
            task.post_step_finish("upd-sys", "warn" if info.get("latest") else "skip", detail)
            task.has_summary = True
            task.hold_open = True
            return True

        s.run_task(msg("tui_step_self_update"), _sys_info, hold_on_output=True)
        return
    if not info.get("ok"):
        s.failure_task(msg("tui_step_self_update"), "upd-err", msg("tui_step_self_update"), info.get("error") or msg("updating_failed"))
        return
    if info.get("up_to_date"):
        _handle_uptodate_self_update(s, info)
        return
    if not _confirm_self_update(s, info):
        return
    did_reexec = [False]

    def _work(task: TaskScreen) -> object:
        s._run_in_task(task, check_path_occlusion)
        old_head = _head_rev(env.repo_dir)
        pulled = s._run_in_task(task, safe_git_pull, env.repo_dir)
        if pulled is not True:
            task.post_result("ok" if pulled is None else "fail", msg("tui_done") if pulled is None else msg("tui_failed"))
            task.hold_open = True
            return pulled
        if old_head and _head_rev(env.repo_dir) == old_head:
            task.post_result("ok", msg("tui_self_update_uptodate"))
            task.hold_open = True
            return True
        _resnap_head(env)
        task.post_result("ok", msg("tui_self_update_restart"))
        did_reexec[0] = True
        return True

    s.run_task(msg("tui_step_self_update"), _work, hold_on_output=False)
    if did_reexec[0]:
        s.app.call_from_thread(s.app.exit, ("reexec", str(env.repo_dir)))


def _resnap_head(env: Any) -> None:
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
    except (OSError, ValueError, KeyError, TypeError):
        pass
    res = run_cmd(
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
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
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


def sync_configs(s: Session, *, focus_uid: str = "", precomputed: Optional[dict] = None) -> bool:
    """Open dual-pane ConfigSyncScreen with live colored diff preview and apply."""
    from nyxuri.deploy.atomic import CarryPolicy
    from nyxuri.host.workflows import _apply_upgrade_batch, _update_carry_policy
    from nyxuri.system.pkg import install_selected_deps
    from nyxuri.tui.sync_screen import ConfigSyncScreen

    data = precomputed if precomputed is not None else s.loading(msg("tui_loading_update"), _collect_upgrade_state)
    diffs = list(data.get("diffs") or [])
    if not diffs:
        s.run_task(
            msg("tui_sync_title"),
            lambda task: (task.post_step_start("sync", msg("tui_sync_title")), task.post_step_finish("sync", "skip", msg("tui_sync_empty")), setattr(task, "has_summary", True), setattr(task, "hold_open", True), True)[-1],
            hold_on_output=True,
        )
        return False

    missing_deps = list(data.get("missing_deps") or []) if not focus_uid else []
    plan = s.ask(lambda: ConfigSyncScreen(diffs, focus_uid=focus_uid, missing_deps=missing_deps))
    if not isinstance(plan, dict) or not plan.get("configs"):
        return False
    chosen = list(plan["configs"])
    adopt = bool(plan.get("adopt"))
    do_backup = bool(plan.get("backup", True))
    mode_lbl = msg("tui_sync_mode_adopt" if adopt else "tui_sync_mode_safe")
    ctx = [", ".join(chosen)]
    if missing_deps:
        ctx.append(msg("tui_upgrade_new_deps", ", ".join(missing_deps)))
    if s.confirm(
        [msg("tui_sync_confirm", mode_lbl, len(chosen))],
        [msg("tui_sync_btn_go"), msg("tui_choice_cancel")],
        default=0,
        context=ctx,
    ) != 0:
        return False
    if missing_deps and not s.backend.ensure_sudo():
        return False

    policy = CarryPolicy(baselines={}, unknown=False, carried={}) if adopt else _update_carry_policy(chosen)

    def _work(task: TaskScreen) -> Any:
        ok = s._run_in_task(
            task,
            _apply_upgrade_batch,
            chosen,
            policy,
            do_backup=do_backup,
            do_wallpapers=False,
            enable_theme=False,
            reporter=_TaskReporter(task),
            pass_items=True,
        )
        if missing_deps:
            task.post_phase(msg("tui_phase_deps"))
            s._run_in_task(task, install_selected_deps, missing_deps, auto_aur=True)
        task.has_summary = True
        task.hold_open = True
        return ok

    s.run_task(msg("tui_sync_title"), _work, hold_on_output=True)
    s.invalidate_workshop()
    return True


def pending_upgrade(s: Session, flag: str) -> None:
    from nyxuri.host.workflows import check_new_deps_post_update, offer_overwrite_upgrade

    if flag in ("--force", "--no-deploy"):
        def _work_flag(task: TaskScreen) -> Any:
            ok = s._run_in_task(task, offer_overwrite_upgrade, flag, reporter=_TaskReporter(task))
            s._run_in_task(task, check_new_deps_post_update)
            task.has_summary = True
            task.hold_open = True
            return ok

        s.run_task(msg("tui_step_after_update"), _work_flag, hold_on_output=True)
        s.invalidate_workshop()
        return

    sync_configs(s)
