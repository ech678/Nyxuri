
from contextlib import redirect_stderr, redirect_stdout
import io
from typing import List

from nyxuri.system.i18n import msg
from nyxuri.tui.flows.core import Session, _call_with_hold, _run_outcome_task
from nyxuri.tui.flows.install import _ensure_nyxuri_shell_deps_tui


def _captured(fn, *args) -> tuple[int, List[str], List[str]]:
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        rc = fn(*args)
    code = rc if isinstance(rc, int) else 0
    return code, out.getvalue().splitlines(), err.getvalue().splitlines()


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
