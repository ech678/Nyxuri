"""Plugin repository subscription and sync TUI flows."""

from typing import Optional

from nyxuri.system.i18n import msg
from nyxuri.tui.app import TaskScreen
from nyxuri.tui.flows.core import Session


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

