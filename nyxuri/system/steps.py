"""Execution Steps → prose: the one wording source for every surface."""

from typing import Any, List, Sequence, Tuple

from nyxuri.system.env import Colors
from nyxuri.system.i18n import msg


def steps_succeeded(steps: Sequence[Any]) -> bool:
    return bool(steps) and all(
        step.ok and not getattr(step, "hook_failed", False) for step in steps
    )


def describe_steps(steps: Sequence[Any]) -> List[Tuple[str, str]]:
    """Execution Steps → (kind, prose) pairs; kind is ok / skip / fail.

    The one wording source for every surface: format_steps colors it for the
    line-mode CLI, the Textual TUI draws its own marks from `kind`.
    """
    out: List[Tuple[str, str]] = []
    for step in steps:
        head, *extra = step.detail.split("; ")
        kind = "ok"
        key = ""
        arg = ""
        if head == "enabled":
            key = "cli_step_enabled"
        elif head == "already-enabled":
            key, kind = "cli_step_already_enabled", "skip"
        elif head == "disabled":
            key = "cli_step_disabled"
        elif head == "already-disabled":
            key, kind = "cli_step_already_disabled", "skip"
        elif head == "hook-replayed":
            key, kind = "cli_step_hook_replayed", "skip"
        elif head.startswith("hook-failed: "):
            key, arg, kind = "cli_step_hook_failed", head.split(": ", 1)[1], "fail"
        elif head == "deploy-failed":
            key, kind = "cli_step_deploy_failed", "fail"
        elif head.startswith("missing-packages: "):
            key, arg, kind = "cli_step_missing_packages", head.split(": ", 1)[1], "fail"
        elif head.startswith("blocked-by-enabled-dependents: "):
            key, arg, kind = "cli_step_blocked", head.split(": ", 1)[1], "fail"
        elif head.startswith("invalid-form: "):
            key, arg, kind = "cli_step_invalid_form", head.split(": ", 1)[1], "fail"
        elif head.startswith("form-not-found: "):
            key, arg, kind = "cli_step_form_not_found", head.split(": ", 1)[1], "fail"
        else:
            key, kind = "cli_step_failed", "fail"
        if not step.ok:
            kind = "fail"
        notes = []
        hook_failures = []
        for part in extra:
            if part.startswith("hook-failed: "):
                hook_failures.append(part.split(": ", 1)[1])
            elif part.startswith("archived: "):
                notes.append(msg("cli_step_archived", part.split(": ", 1)[1]))
            elif part.startswith("foreign-left: "):
                notes.append(msg("cli_step_foreign", part.split(": ", 1)[1]))
            elif part.startswith("packages-left: "):
                notes.append(msg("cli_step_packages_left", part.split(": ", 1)[1]))
            elif part.startswith("drift-archived: "):
                notes.append(msg("cli_step_drift_archived", part.split(": ", 1)[1]))
        line = msg(key, step.plugin, arg) if arg else msg(key, step.plugin)
        if notes:
            line += " (" + "; ".join(notes) + ")"
        out.append((kind, line))
        for hook in hook_failures:
            out.append(("fail", msg("cli_step_hook_failed", step.plugin, hook)))
    return out


_STEP_MARKS = {
    "ok": (Colors.BOLD_GREEN, "[✓]"),
    "skip": (Colors.DIM, "[•]"),
    "fail": (Colors.BOLD_RED, "[✗]"),
}


def format_steps(steps: Sequence[Any]) -> List[str]:
    """Execution Steps → colored prose lines for the line-mode CLI."""
    out: List[str] = []
    for kind, line in describe_steps(steps):
        color, mark = _STEP_MARKS[kind]
        out.append(f"{color}{mark}{Colors.RESET} {line}")
    return out
