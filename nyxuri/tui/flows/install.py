"""Install preflight, overview probe, and quick-action TUI flows."""

from typing import Any

from nyxuri.system.i18n import msg
from nyxuri.system.steps import steps_succeeded
from nyxuri.tui.screens import TaskScreen
from nyxuri.tui.flows.core import (
    Session,
    _TaskReporter,
    _needs_root,
    run_outcome_task,
    quiet_call,
)
from nyxuri.tui.record import is_ok


def _ensure_nyxuri_shell_deps_tui(s: Session) -> bool:
    """Check and interactively install missing nyxuri-shell runtime packages in TUI."""
    from nyxuri.ops import install_shell_packages, missing_shell_packages

    missing = s.loading(msg("tui_loading_deps"), missing_shell_packages)
    if not missing:
        return True
    if s.confirm(
        [msg("tui_on_packages", " ".join(missing))],
        [msg("tui_choice_install"), msg("tui_choice_cancel")],
    ) != 0:
        return False
    if not s.backend.ensure_sudo():
        return False
    ok = run_outcome_task(
        s,
        msg("tui_pkg_install_step", " ".join(missing)),
        install_shell_packages,
        missing,
        automatic=True,
    )
    return is_ok(ok)


def _run_install_with_plan(s: Session, mode: str, plan: dict) -> bool:
    from nyxuri.host.workflows import install_configs_workflow

    def _work(task: TaskScreen) -> Any:
        kwargs = {
            "selection": plan["selection"],
            "reporter": _TaskReporter(task),
        }
        if plan.get("skip_packages"):
            kwargs["skip_packages"] = True
        if plan.get("auto_aur") is not None:
            kwargs["auto_aur"] = plan["auto_aur"]
        if plan.get("shell_target"):
            kwargs["shell_target"] = plan["shell_target"]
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
    return is_ok(res)


def probe_overview_state() -> dict:
    """Fast background probe for OverviewPane (theme, shell + qs-rs, audit & residues)."""
    from nyxuri import ops
    from nyxuri.host import theme as t

    try:
        theme_mode = t.mode_from_system()
    except (OSError, ValueError, RuntimeError):
        theme_mode = ""
    doc = ops.doctor_quick_snapshot()
    sh_snap = doc["shell"] if isinstance(doc.get("shell"), dict) else {}
    return {
        "theme": theme_mode,
        "compositor": str(doc.get("compositor") or ""),
        "shell": str(sh_snap.get("active") or "nyxuri-shell"),
        "shell_running": bool(sh_snap.get("running_name") != "none" and sh_snap.get("running_pid")),
        "qs_runtime": str(sh_snap.get("qs_runtime") or ""),
        "missing_shell_pkgs": list(sh_snap.get("missing_shell_pkgs") or []),
        "qs_rs_migration_needed": bool(sh_snap.get("qs_rs_migration_needed")),
        "shell_status": str(sh_snap.get("status") or "ok"),
        "enabled_count": int(doc.get("synced") or 0) + len(doc.get("drifted") or []),
        "drifted_count": len(doc.get("drifted") or []),
        "ghost_count": len(doc.get("ghosts") or []),
        "residue_count": len(doc.get("residues") or []),
        "issues": [
            *((u, "Drifted") for u in (doc.get("drifted") or [])),
            *((u, "Ghost") for u in (doc.get("ghosts") or [])),
            *((u, "Residue") for u in (doc.get("residues") or [])),
        ],
    }


def toggle_theme_inline() -> tuple[bool, str]:
    """Toggle dark/light theme quietly without opening TaskScreen."""
    from nyxuri.host import theme as t

    try:
        curr = t.mode_from_system()
        target = "light" if curr == "dark" else "dark"
        return quiet_call(t.sync, target) == 0, target
    except (OSError, ValueError, RuntimeError):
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
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return False, False, ""

    try:
        steps = quiet_call(engine.plugin_on, uid)
        ok = steps_succeeded(steps)
        s.invalidate_workshop()
        if ok:
            return True, True, msg("tui_toast_on", uid)
        return True, False, msg("tui_failed")
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return False, False, ""


def quick_form_apply(app: str, name: str) -> bool:
    """Apply a form quietly without opening TaskScreen."""
    from nyxuri.deploy import forms as f

    try:
        return is_ok(quiet_call(f.apply_form, app, name))
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return False


def quick_slot_apply(app: str, slot: str, variant: str) -> bool:
    """Apply a slot variant quietly without opening TaskScreen."""
    from nyxuri.deploy import forms as f

    try:
        return is_ok(quiet_call(f.use_form, app, slot, variant))
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        return False


def _run_wizard(s: Session, *, initial_step: int = 0) -> bool:
    from nyxuri.tui.wizard import SetupWizardScreen

    plan = s.ask(lambda: SetupWizardScreen(initial_step=initial_step))
    if not isinstance(plan, dict):
        return False
    if plan.get("needs_sudo") and not s.backend.ensure_sudo():
        return False
    return _run_install_with_plan(s, str(plan.get("mode") or "full"), plan)


def welcome_action(s: Session, action: str) -> Any:
    """Handle WelcomeScreen choice ('express' / 'custom' / 'skip')."""
    from nyxuri.state import store

    if action == "skip":
        store.mark_onboarded()
        return True

    initial_step = 2 if action == "express" else 0
    _run_wizard(s, initial_step=initial_step)
    return store.is_onboarded()


def install(s: Session) -> None:
    """Open the unified 3-step SetupWizardScreen."""
    _run_wizard(s, initial_step=0)
