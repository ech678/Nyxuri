import sys
from typing import Any, List

from nyxuri import ops
from nyxuri.host import doctor as host_doctor
from nyxuri.system.i18n import msg, text
from nyxuri.tui.flows.core import Session, _call_with_hold, run_outcome_task
from nyxuri.tui.flows.install import _ensure_nyxuri_shell_deps_tui


def _pkg_upgrade(s: Session) -> None:
    if s.confirm([msg("tui_pkg_upgrade_body")], [msg("tui_pkg_upgrade"), msg("tui_choice_cancel")]) != 0:
        return
    run_outcome_task(s, msg("tui_pkg_upgrade"), _pkg_run, "upgrade", [])


def _pkg_run(action: str, names: List[str]) -> int:
    from nyxuri.system import pkg

    try:
        argv = pkg.command(action, names, automatic=True)
    except ValueError as exc:
        print(str(exc))
        return 1
    return pkg.run(argv).returncode


def _shell_status_task() -> int:
    snapshot = ops.shell_snapshot()
    for line in ops.shell_status_lines(snapshot, tui_mode=True):
        print(line)
    return 0


def _shell_switch_task(target: str, bin_path: Any = None) -> int:
    ok, message = ops.shell_switch(target, bin_path)
    if ok:
        print(text(f"已切换外壳到: {target}", f"Shell set to: {target}") + (f" ({bin_path})" if bin_path else ""))
        print(f"[✓] {message}")
        return 0
    print(f"[✗] {message}", file=sys.stderr)
    return 1


def _shell_restart_task() -> int:
    ok, message = ops.shell_restart()
    if ok:
        print(f"[✓] {message}")
        return 0
    print(f"[✗] {message}", file=sys.stderr)
    return 1


def _doctor_task() -> int:
    report, error = ops.audit_report(None)
    if error is not None:
        print(msg("cli_unknown_plugin", error), file=sys.stderr)
        return 2
    for line in ops.audit_lines(report, tui_mode=True):
        print(line)
    host_doctor.run_doctor()
    return 0


def _dispatch_shell_action(s: Session, action: str) -> None:
    if action == "install_qs":
        _ensure_nyxuri_shell_deps_tui(s)
        return
    if action == "noctalia":
        run_outcome_task(s, msg("tui_shell_noctalia"), _shell_switch_task, "noctalia", None)
        return
    if action == "restart":
        run_outcome_task(s, msg("tui_shell_restart"), _shell_restart_task)
        return
    bin_path = None
    if action == "custom_bin":
        path = s.text(msg("tui_shell_bin_prompt"), allow_empty=False)
        if not path:
            return
        bin_path = path
    if not _ensure_nyxuri_shell_deps_tui(s):
        return
    if action == "nyxuri":
        running_name, running_pid = ops.shell_running()
        if running_name == "nyxuri-shell" and running_pid:
            if s.confirm(
                [text(
                    f"Nyxuri Shell 已在运行 (PID: {running_pid})。是否重启刷新界面？",
                    f"Nyxuri Shell is already running (PID: {running_pid}). Restart to refresh the UI?",
                )],
                [text("重启刷新", "Restart"), text("取消", "Cancel")],
            ) != 0:
                return
            run_outcome_task(s, msg("tui_shell_restart"), _shell_restart_task)
            return
    task_label = msg("tui_shell_bin") if action == "custom_bin" else msg("tui_shell_modal_nyxuri")
    run_outcome_task(s, task_label, _shell_switch_task, "nyxuri-shell", bin_path)


def shell(s: Session) -> None:
    """Open live Shell & qs-rs control modal and run the selected action."""
    if hasattr(s, "ask"):
        from nyxuri.tui.shell_modal import ShellModal

        action = s.ask(ShellModal)
        if not isinstance(action, str):
            return
        _dispatch_shell_action(s, action)
        return
    # Minimal fallback for headless FakeSession unit tests lacking push/ask.
    labels = [
        msg("tui_shell_status"),
        msg("tui_shell_noctalia"),
        msg("tui_shell_nyxuri"),
        msg("tui_shell_bin"),
        msg("tui_shell_restart"),
    ]
    index = s.choose(msg("tui_shell_title"), labels, focus=0, body=[msg("tui_shell_body")])
    if index is None:
        return
    if index == 0:
        run_outcome_task(s, labels[0], _shell_status_task)
    elif index == 1:
        _dispatch_shell_action(s, "noctalia")
    elif index == 2:
        _dispatch_shell_action(s, "nyxuri")
    elif index == 3:
        _dispatch_shell_action(s, "custom_bin")
    else:
        _dispatch_shell_action(s, "restart")


def doctor(s: Session) -> None:
    s.run_task(
        msg("tui_step_doctor_all"),
        lambda task: _call_with_hold(s, task, _doctor_task),
        hold_on_output=True,
    )


def bug(s: Session) -> None:
    run_outcome_task(s, msg("tui_step_bug"), lambda: host_doctor.generate_bug_report() is not None)
