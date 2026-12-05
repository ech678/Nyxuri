"""Interactive control panel and component selection."""

import os
import sys
from typing import List, Optional

from nyxuri.system.env import (
    PENDING_UPGRADE_ENV,
    PENDING_UPGRADE_MENU_ENV,
    exec_cli,
    get_env,
)
from nyxuri.system.compositors import COMPOSITORS, detect_preferred_wm
from nyxuri.deploy import (
    discover_config_items,
    discover_manifest_apps,
    discover_optional_apps,
)
from nyxuri.deploy.forms import (
    apply_form,
    collect_forms,
    delete_form,
    edit_form,
    save_form,
)
from nyxuri.deploy.deploy import wallpapers_pack_present
from nyxuri.system.pkg import DependencyProbe, is_dep_installed, run_dep_menu_loop
_ORIG_IS_DEP_INSTALLED = is_dep_installed
from nyxuri.system.doctor import generate_bug_report, run_doctor
from nyxuri.state import (
    backup_configs,
    delete_backup,
    list_backups,
    rollback_configs,
    uninstall_nyxuri,
)
from nyxuri.system.i18n import msg
from nyxuri.system.net import safe_git_pull
from nyxuri.system.ask import text_input
from nyxuri.system.ask import CheckboxEntry, CheckboxList, Menu, MenuItem
from nyxuri.ui.tui import FormSwitcher, press_any_key

def build_master_component_entries(is_update: bool = False, mode: str = "full") -> List[CheckboxEntry]:
    """Build CheckboxEntry items for choosing configs, wallpapers, and backup behavior."""
    manifests = dict(discover_manifest_apps())
    if is_update:
        items = discover_config_items()
    else:
        items = [name for name, m in manifests.items() if not m.is_merge and not m.is_runtime]
    entries: List[CheckboxEntry] = []
    probe_installed = (
        is_dep_installed
        if is_dep_installed is not _ORIG_IS_DEP_INSTALLED
        else DependencyProbe().installed
    )

    wm_items = [i for i in items if i in COMPOSITORS]
    app_items = [i for i in items if i not in COMPOSITORS]
    preferred_wm = detect_preferred_wm()

    # 1. Window Managers (Radio - Single Selection)
    if wm_items:
        entries.append(CheckboxEntry(key="sep_wm", label=msg("master_item_wm_section"), is_separator=True))
        desktop_env = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
        for wm in wm_items:
            m = manifests.get(wm)
            label = msg("master_item_config", wm)
            if m is not None and m.support == "community":
                label = f"{label} ({msg('support_community')})"
            elif m is not None and m.support == "experimental":
                label = f"{label} ({msg('support_experimental')})"
            is_running = (wm in desktop_env or desktop_env in wm) if desktop_env else False
            is_inst = probe_installed(wm)
            if is_running:
                label = f"{label}  {msg('running')}"
            elif is_inst:
                label = f"{label}  {msg('installed')}"
            else:
                label = f"{label}  {msg('missing')}"

            is_checked = (wm == preferred_wm)
            entries.append(CheckboxEntry(
                key=f"config_{wm}",
                label=label,
                checked=is_checked,
                radio_group="wm",
                note=m.summary() if m is not None else "",
            ))

    # 2. Desktop Apps & Components
    if app_items:
        entries.append(CheckboxEntry(key="sep_apps", label=msg("master_item_apps_section"), is_separator=True))
        optional_set = set(discover_optional_apps())
        for item in app_items:
            m = manifests.get(item)
            label = msg("master_item_config", item)
            if m is not None and m.support == "community":
                label = f"{label} ({msg('support_community')})"
            elif m is not None and m.support == "experimental":
                label = f"{label} ({msg('support_experimental')})"
            checked = True
            if item in optional_set:
                if m is not None:
                    # 已装判定用声明包名（仓库包优先，退 AUR；flatpak 另有通道）
                    probe = m.packages_repo[0] if m.packages_repo else (
                        m.packages_aur[0] if m.packages_aur else item)
                    is_inst = probe_installed(probe)
                    label = f"{label}  {msg('installed') if is_inst else msg('missing')}"
                    if not is_inst:
                        checked = False
            entries.append(CheckboxEntry(
                key=f"config_{item}",
                label=label,
                checked=checked,
                note=m.summary() if m is not None else "",
            ))

    if mode == "full" or is_update:
        # 2. Heavy assets (wallpapers)
        wp_checked = not wallpapers_pack_present()
        wp_status = msg("status_wallpapers_installed") if wallpapers_pack_present() else msg("status_wallpapers_missing")
        wp_m = manifests.get("wallpapers")
        entries.append(CheckboxEntry(
            key="assets_wallpapers",
            label=msg("master_item_asset", wp_status),
            checked=wp_checked,
            note=wp_m.summary() if wp_m is not None else "",
        ))

    # 3. Behavior: Backup
    entries.append(CheckboxEntry(key="sep_behavior", label=msg("master_item_behavior"), is_separator=True))
    entries.append(CheckboxEntry(
        key="behavior_backup",
        label=msg("master_item_backup"),
        checked=True,
        note=msg("master_note_backup"),
    ))
    return entries


def parse_master_selection(chosen_keys: List[str]) -> dict:
    """Convert selected checklist keys into the selection dictionary."""
    return {
        "configs": [k.removeprefix("config_") for k in chosen_keys if k.startswith("config_")],
        "wallpapers": "assets_wallpapers" in chosen_keys,
        "backup": "behavior_backup" in chosen_keys,
    }


def run_master_component_menu(is_update: bool = False, mode: str = "full") -> Optional[dict]:
    """Interactive checklist for choosing configs, wallpapers, and backup behavior."""
    entries = build_master_component_entries(is_update=is_update, mode=mode)
    chk = CheckboxList("master_menu_title", entries, hint_key="selective_hint")
    chosen_keys = chk.run()
    if chosen_keys is None:
        return None
    return parse_master_selection(chosen_keys)


def snapshot_menu_loop() -> None:
    """Snapshot management interactive submenu."""
    while True:
        items = [
            MenuItem(label=msg("snapshot_sub_create")),
            MenuItem(label=msg("snapshot_sub_list")),
            MenuItem(label=msg("snapshot_sub_delete"), style="warn"),
            MenuItem(label=msg("snapshot_sub_rollback")),
            MenuItem(label=msg("snapshot_sub_back"), style="subtle"),
        ]
        menu = Menu("snapshot_menu_title", items, hint_key="submenu_hint", compact=True)
        choice = menu.run()
        if choice == 0:
            note = text_input("snapshot_note_prompt") or ""
            backup_configs(note=note, interactive=True)
            press_any_key()
        elif choice == 1:
            list_backups()
            press_any_key()
        elif choice == 2:
            delete_backup("")
            press_any_key()
        elif choice == 3:
            rollback_configs("")
            press_any_key()
        elif choice == 4:
            break


def form_switcher_loop() -> None:
    """Interactive Form Studio. Left = plugins, right = forms + in-place actions."""
    if not sys.stdin.isatty():
        print(msg("interactive_terminal_required"), file=sys.stderr)
        return

    from nyxuri.deploy.forms import get_form_info
    from nyxuri.deploy.forms import list_slots, get_active_slot, use_form

    apps = discover_config_items()

    def on_action(action: str, app: str, name: str) -> Optional[str]:
        if action == "apply":
            ok = apply_form(app, name)
            return msg("preset_toast_applied", app, name) if ok else msg("preset_apply_failed", app, name)
        elif action == "apply_slot":
            slot, variant = name.split(":", 1)
            ok = use_form(app, slot, variant)
            return msg("preset_part_toast_applied", app, slot, variant) if ok else msg("preset_apply_failed", app, f"{slot}:{variant}")
        elif action == "save":
            ok = save_form(app, name)
            return msg("preset_toast_saved", app, name) if ok else None
        elif action == "delete":
            ok = delete_form(app, name)
            return msg("preset_toast_deleted", app, name) if ok else None
        elif action == "edit":
            edit_form(app, name)
            return msg("preset_edit_opened", app, name)
        return None

    FormSwitcher(
        apps=apps,
        forms_for=collect_forms,
        info_for=get_form_info,
        on_action=on_action,
        slots_for=list_slots,
        active_slot_for=get_active_slot,
    ).run()


def main_menu_loop() -> None:
    """Main Nyxuri control panel interactive loop."""
    from nyxuri.ui.workflows import install_configs_workflow

    env = get_env()
    while True:
        items = [
            # 部署
            MenuItem(label=msg("menu_opt1"), group_header=msg("menu_group_deploy")),
            MenuItem(label=msg("menu_opt_preset")),
            MenuItem(label=msg("menu_opt2")),
            # 管理
            MenuItem(label=msg("menu_opt3"), group_header=msg("menu_group_maint")),
            MenuItem(label=msg("menu_opt4")),
            MenuItem(label=msg("menu_opt7"), style="warn"),
            # 诊断
            MenuItem(label=msg("menu_opt5"), group_header=msg("menu_group_system")),
            MenuItem(label=msg("menu_opt6")),
            # 插件
            MenuItem(label=msg("menu_opt_workshop"), group_header=msg("menu_group_plugins")),
            # 退出
            MenuItem(label=msg("menu_opt0"), style="subtle"),
        ]
        menu = Menu("menu_title", items, hint_key="menu_hint")
        choice = menu.run()

        if choice == 0:
            install_configs_workflow("full")
        elif choice == 1:
            form_switcher_loop()
        elif choice == 2:
            run_dep_menu_loop()
            press_any_key()
        elif choice == 3:
            snapshot_menu_loop()
        elif choice == 4:
            update_result = safe_git_pull(env.repo_dir)
            if update_result is True:
                print(msg("updating_done"))
                press_any_key()
                # Re-exec first: the deploy offer must run on the freshly
                # pulled code, not on modules loaded before the pull.
                exec_cli(env, **{PENDING_UPGRADE_ENV: "",
                                 PENDING_UPGRADE_MENU_ENV: "1"})
            elif update_result is False:
                print(msg("updating_failed"), file=sys.stderr)
            press_any_key()
        elif choice == 5:
            uninstall_nyxuri("")
            press_any_key()
        elif choice == 6:
            run_doctor()
            press_any_key()
        elif choice == 7:
            generate_bug_report()
            press_any_key()
        elif choice == 8:
            from nyxuri.ui.tui import PluginWorkshop
            PluginWorkshop().run()
        elif choice == 9:
            sys.exit(0)

