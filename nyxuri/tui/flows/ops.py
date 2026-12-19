"""System operations TUI flows: packages, theme, shell, clean, snapshots, diagnostics."""

from contextlib import redirect_stderr, redirect_stdout
import io
from typing import List

from nyxuri.system.i18n import msg
from nyxuri.tui.app import TaskScreen
from nyxuri.tui.flows.core import Cancelled, Session, _call_with_hold, _run_outcome_task
from nyxuri.tui.flows.install import _ensure_nyxuri_shell_deps_tui
from nyxuri.tui.record import is_ok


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

