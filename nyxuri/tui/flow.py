"""Flows facade bridging NyxuriApp screens, menu dispatch, and engine operations.

Domain flows live under :mod:`nyxuri.tui.flows`; this module owns the main menu
table, CLI-verb mapping, and re-exports the public/test entry points.
"""

import os
import sys

from nyxuri.system.i18n import msg
from nyxuri.tui.app import CANCEL, ChooseScreen, NyxuriApp
from nyxuri.tui.record import Record

from nyxuri.tui.flows.core import (
    Cancelled,
    Session,
    _DummyTask,
    _TaskReporter,
    _TaskStream,
    _call_with_hold,
    _needs_root,
    _run_outcome_task,
    _submenu,
    _unit_meta,
)
from nyxuri.tui.flows.forms import (
    _form_action,
    _form_names,
    _forms_for_app,
    _run_form_step,
    _slot,
    forms,
)
from nyxuri.tui.flows.install import (
    _build_preflight_context,
    _confirm_preflight,
    _ensure_nyxuri_shell_deps_tui,
    _express_selection,
    _preflight_selection,
    _run_install_with_plan,
    install,
    probe_overview_state,
    quick_form_apply,
    quick_slot_apply,
    toggle_theme_inline,
    try_quick_plugin_on,
    welcome_action,
    welcome_probe_line,
)
from nyxuri.tui.flows.ops import (
    _captured,
    _pkg_installed,
    _pkg_run,
    _pkg_search,
    _pkg_upgrade,
    bug,
    clean,
    deps,
    doctor,
    language,
    packages,
    shell,
    snapshots,
    theme,
    uninstall,
)
from nyxuri.tui.flows.plugins import (
    _cleanup_staged_preview,
    _pick_third_party,
    _plugin_doctor,
    _render_unit_steps,
    _switch_off,
    _switch_on,
    _third_party,
    _workshop_handlers,
    add_plugin,
    remove_plugin,
    repos_menu,
    update_all_plugins,
    update_plugin,
    workshop,
)
from nyxuri.tui.flows.repos import (
    add_repo,
    edit_repo,
    refresh_repos,
    remove_repo,
    restore_official_repo,
    toggle_repo_inline,
)
from nyxuri.tui.flows.upgrade import (
    _collect_upgrade_state,
    _filtered_plugin_diff,
    _git_out,
    _head_rev,
    _probe_self_update,
    _resnap_head,
    _select_upgrade_plugins,
    _show_upgrade_diffs,
    pending_upgrade,
    self_update,
)


# --- Submenus & Main menu -------------------------------------------------------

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
