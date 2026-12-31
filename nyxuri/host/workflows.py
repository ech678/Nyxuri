"""Install and update orchestration with pre-flight checks."""

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Dict, List, Optional

from nyxuri.system.compositors import COMPOSITORS, detect_preferred_wm, get_compositor
from nyxuri.system.env import get_env, log_msg
from nyxuri.system.steps import describe_steps, steps_succeeded
from nyxuri.deploy import (
    config_item_dest,
    config_item_src,
    deploy_selected_configs,
    discover_config_items,
    discover_manifest_apps,
    discover_optional_apps,
    render_completion_screen,
    run_user_hooks,
)
from nyxuri.deploy.deploy import (
    enable_theme_plugin,
    enable_wallpapers_plugin,
    test_deploy as _deploy_test,
    wallpapers_pack_present,
)
from nyxuri.system.pkg import (
    DependencyProbe,
    get_missing_deps,
    install_selected_deps,
)
from nyxuri.host.plugin_packages import plugin_package_installer
from nyxuri.host.backup import backup_configs
from nyxuri.state import store
from nyxuri.deploy import atomic, catalog, engine
from nyxuri.system.i18n import msg
from nyxuri.system import ask
from nyxuri.system.ask import CheckboxEntry, CheckboxList, Menu, MenuItem, prompt_confirm
from nyxuri.system.steps import format_steps
from nyxuri.deploy.atomic import CarryPolicy


def _auto_backup() -> Optional[Path]:
    return backup_configs(note="auto_snapshot_before_deploy", interactive=False)


def _snapshot_notice(snapshot: Optional[Path]) -> List[str]:
    return [msg("deploy_snapshot_saved", str(snapshot))] if snapshot else []


def _swap_journal_targets() -> Dict[str, List[str]]:
    import json

    targets: Dict[str, List[str]] = {}
    root = get_env().state_dir / "swap-journal"
    try:
        journals = sorted(root.glob("*.json"))
    except OSError:
        return targets
    for journal in journals:
        try:
            record = json.loads(journal.read_text(encoding="utf-8"))
            dest = Path(str(record["dest"]))
        except (OSError, ValueError, KeyError, TypeError):
            continue
        if dest.name:
            targets.setdefault(dest.name, []).append(str(dest))
    return targets


def recover_startup_swaps() -> List[str]:
    targets = _swap_journal_targets()
    log_path = str(get_env().state_dir / "install.log")
    try:
        recovered = atomic.recover_interrupted_swaps()
    except Exception as exc:
        detail = str(exc) or type(exc).__name__
        log_msg("ERROR", f"interrupted swap recovery failed: {detail}")
        return [msg("startup_recovery_failed", detail, log_path)]
    if not recovered:
        return []
    paths: List[str] = []
    for name in recovered:
        mapped = targets.get(name) or []
        paths.extend(mapped or [name])
    joined = ", ".join(dict.fromkeys(paths))
    log_msg("WARN", f"recovered interrupted swap(s): {joined}")
    return [msg("startup_recovery_recovered", joined, log_path)]


def sync_gateway_scripts() -> None:
    """Deploy the engine-owned gateway scripts (session-shell / shell-action).

    No plugin payload carries them, so no ``plugin_on`` transaction does
    either: every deploy path has to call this itself. Never blocks a deploy.
    """
    try:
        from nyxuri.host.shell import ensure_compositor_gateway_scripts
        ensure_compositor_gateway_scripts()
    except Exception as e:
        log_msg("WARN", f"Gateway scripts sync failed during deploy: {e}")


def phase_post_install_services() -> None:
    """Run built-in post-deployment work (gateway scripts sync and theme sync).

    Plugin activation is user policy, not a deploy side effect: enabled plugins
    replay their declared hooks via ``engine.replay_enabled_hooks()``
    in the workflow; the retired module direct-calls are gone (KM3).
    """
    sync_gateway_scripts()

    try:
        from nyxuri.host.theme import sync
        sync()
        print(msg("log_gtk_theme_init"))
    except Exception as e:
        log_msg("WARN", f"Theme sync failed during deploy: {e}")


def test_deploy() -> bool:
    """Developer test command: fast idempotent re-deploy in current environment."""
    return _deploy_test(post_install=phase_post_install_services)


def build_master_component_entries(is_update: bool = False, mode: str = "full") -> List[CheckboxEntry]:
    """Build CheckboxEntry items for choosing configs, wallpapers, and backup behavior."""
    manifests = dict(discover_manifest_apps())
    if is_update:
        items = discover_config_items()
    else:
        items = [name for name, m in manifests.items() if not m.is_merge and not m.is_runtime]
    entries: List[CheckboxEntry] = []
    probe_installed = DependencyProbe().installed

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
    chk = CheckboxList("master_menu_title", entries)
    chosen_keys = chk.run()
    if chosen_keys is None:
        return None
    return parse_master_selection(chosen_keys)


def _configs_need_root(chosen_configs: List[str]) -> bool:
    known = set(catalog.plugin_ids())
    for uid in chosen_configs:
        if uid not in known:
            continue
        try:
            m = catalog.load_plugin(uid)
        except Exception:
            continue
        if m.requires_root or m.system_paths:
            return True
    return False


def _phase_preflight_check(
    mode: str,
    chosen_configs: List[str],
    do_wallpapers: bool,
    do_backup: bool,
) -> None:
    """Pre-flight checklist & upfront sudo access validation."""
    needs_sudo = mode == "full" or _configs_need_root(chosen_configs)

    print(msg("preflight_express_summary"))
    print(msg("preflight_comp_config", len(chosen_configs)))
    if do_wallpapers:
        print(msg("preflight_comp_assets"))
    if mode == "full":
        print(msg("preflight_comp_deps"))
    if do_backup:
        print(msg("preflight_comp_backup"))

    if needs_sudo:
        sys.stdout.write(msg("preflight_sudo_prompt") + "\n")
        sys.stdout.flush()
        if not ask.owns_tty():
            if not ask.ensure_sudo():
                print(msg("err_sudo_aborted"))
                sys.exit(1)
        else:
            try:
                res = subprocess.run(["sudo", "-n", "/bin/sh", "-c", ":"], check=False)
                if res.returncode != 0:
                    if sys.stdin.isatty():
                        res = subprocess.run(["sudo", "-v"], check=False)
                    else:
                        res = subprocess.run(["sudo", "-n", "-v"], check=False)
            except FileNotFoundError:
                print(msg("err_sudo_missing"), file=sys.stderr)
                sys.exit(1)
            if res.returncode != 0:
                print(msg("err_sudo_aborted"))
                sys.exit(1)
        log_msg("INFO", "Sudo access verified upfront during pre-flight.")


def finish_successful_deploy(mode: str, **completion_args) -> None:
    """Run user hooks once, then render the matching completion screen."""
    completion_args["hook_diagnostics"] = run_user_hooks()
    render_completion_screen(mode, **completion_args)


def _update_carry_policy(items: List[str]) -> "CarryPolicy":
    """Update-grade ownership carry (#139): state baselines, 宁可错保.

    ``unknown=True``: a plugin without an enabled record (Ghost) has every
    dest entry carried — the update must never guess wrong about files it
    cannot attribute. Adoption paths (install/``on``) use ``unknown=False``.
    """
    return CarryPolicy(baselines=engine.carry_baselines(items), unknown=True)


def _resnapshot_after_deploy(items: List[str], policy: Optional[CarryPolicy]) -> None:
    """Re-baseline enabled plugins after an out-of-band deploy + hook replay."""
    if policy is None:
        engine.resnapshot_plugins(items, carried={})
    else:
        engine.resnapshot_plugins(items, carried=policy.carried)


def _ghost_notices(items: List[str], policy: Optional[CarryPolicy]) -> List[str]:
    """Per-plugin notices for deployed-but-unregistered (Ghost) plugins (#139)."""
    baselines = policy.baselines if policy is not None else engine.carry_baselines(items)
    notices = []
    for item in items:
        if baselines.get(item) is not None:
            continue
        try:
            dest = config_item_dest(item)
        except Exception:
            continue
        if dest.exists() or dest.is_symlink():
            notices.append(msg("update_ghost_hint", item))
    return notices


def _carried_groups(items: List[str], policy: Optional[CarryPolicy]) -> Dict[str, List[str]]:
    """Carried display paths grouped by kind, for the completion screen.

    Report credibility (#139 field report): "your changes", "your files" and
    "unknown origin" are different verdicts — they must not share one bucket.
    """
    if policy is None:
        return {}
    config_dir = get_env().config_dir
    groups: Dict[str, List[str]] = {}
    for item in items:
        for rel, kind in policy.carried.get(item, {}).items():
            dest = config_item_dest(item)
            disp = rel if dest == config_dir / rel else f"{item}/{rel}"
            groups.setdefault(kind, []).append(f"~/.config/{disp}")
    return groups


def _emit_summary(
    reporter,
    *,
    mode: str,
    chosen_items: Optional[List[str]] = None,
    preserved_lines: Optional[List[str]] = None,
    wallpaper_ok: Optional[bool] = None,
    failed_items: Optional[List[str]] = None,
    hook_diagnostics: Optional[List[str]] = None,
    notice_lines: Optional[List[str]] = None,
    carried_groups: Optional[Dict[str, List[str]]] = None,
    skipped_items: Optional[List[str]] = None,
) -> None:
    """Emit structured summary data to a TUI TaskScreen reporter."""
    if chosen_items is None:
        chosen_items = discover_config_items()
    failed = list(failed_items or [])
    skipped = list(skipped_items or [])
    all_skipped = bool(chosen_items) and not failed and len(skipped) >= len(chosen_items)
    ok = not failed
    headline = (
        msg("tui_summary_failed")
        if failed
        else (
            msg("tui_summary_update_ok")
            if mode == "update"
            else (msg("tui_summary_noop") if all_skipped else msg("tui_summary_ok"))
        )
    )

    rows = []
    if failed:
        rows.append((msg("tui_kv_configs"), msg("summary_item_configs_failed", ", ".join(failed)).split(":", 1)[-1].strip(), "fail"))
    elif all_skipped:
        rows.append((msg("tui_kv_configs"), msg("summary_item_configs_already_enabled", len(skipped)).split(":", 1)[-1].strip(), "warn"))
    elif chosen_items and skipped:
        installed_count = max(len(chosen_items) - len(skipped), 0)
        rows.append((msg("tui_kv_configs"), msg("summary_item_configs_mixed", installed_count, len(skipped)).split(":", 1)[-1].strip(), "ok"))
    elif chosen_items:
        rows.append((msg("tui_kv_configs"), msg("summary_item_configs_ok", len(chosen_items)).split(":", 1)[-1].strip(), "ok"))
    else:
        rows.append((msg("tui_kv_configs"), msg("summary_item_configs_skip").split(":", 1)[-1].strip(), "warn"))

    if mode in ("full", "update"):
        if wallpaper_ok:
            wp_val, wp_kind = msg("summary_item_wallpapers_existing").split(":", 1)[-1].strip(), "ok"
        elif wallpaper_ok is False:
            wp_val, wp_kind = msg("summary_item_wallpapers_failed").split(":", 1)[-1].strip(), "fail"
        elif wallpapers_pack_present():
            wp_val, wp_kind = msg("summary_item_wallpapers_existing").split(":", 1)[-1].strip(), "ok"
        else:
            wp_val, wp_kind = msg("summary_item_wallpapers_skip").split(":", 1)[-1].strip(), "warn"
        rows.append((msg("tui_kv_wallpapers"), wp_val, wp_kind))

    if mode == "full":
        missing_deps = get_missing_deps()
        if not missing_deps:
            rows.append((msg("tui_kv_deps"), msg("summary_item_deps_ok").split(":", 1)[-1].strip(), "ok"))
        else:
            rows.append((msg("tui_kv_deps"), msg("summary_item_deps_skip").split(":", 1)[-1].strip(), "warn"))

    sections = []
    if hook_diagnostics:
        sections.append((msg("summary_section_hooks"), list(hook_diagnostics)))
    if preserved_lines:
        sections.append((msg("summary_section_preserved"), sorted(set(preserved_lines))))
    if carried_groups:
        for kind, key in (
            ("modified", "summary_section_modified"),
            ("user", "summary_section_user_files"),
            ("unknown", "summary_section_unknown"),
        ):
            lines = carried_groups.get(kind) or []
            if lines:
                sections.append((msg(key), sorted(set(lines))))
    effective_notices = list(notice_lines or [])
    if skipped and not failed:
        hint = msg("summary_already_enabled_hint")
        if hint not in effective_notices:
            effective_notices.append(hint)
    if effective_notices:
        sections.append((msg("summary_section_notice"), effective_notices))
    if ok:
        comps = [c for c in (chosen_items or []) if c in COMPOSITORS]
        wm = comps[0] if comps else detect_preferred_wm()
        start_cmd = get_compositor(wm).start_cmd or wm
        rows.append((msg("tui_kv_next"), msg("tui_summary_next_hint", start_cmd), None))

    reporter.summary(ok, headline, rows, sections)


def _plugin_tag(uid: str) -> str:
    try:
        m = catalog.load_plugin(uid)
        if m.is_runtime:
            return "runtime"
        if m.is_hook_only:
            return "hook-only"
        if m.merge:
            return "merge"
    except Exception:
        pass
    rec = store.get_plugin(uid) or {}
    return str(rec.get("form") or "default")


def _enable_plugin_with_reporter(reporter, uid: str, *, pkg_installer=plugin_package_installer) -> List[engine.Step]:
    key = f"plugin:{uid}"
    reporter.step_start(key, uid, tag=_plugin_tag(uid))
    steps_res = engine.plugin_on(uid, install_packages=pkg_installer)
    described = describe_steps(steps_res)
    all_ok = steps_succeeded(steps_res)
    if not described:
        reporter.step_finish(key, "ok" if all_ok else "fail")
        return steps_res
    kinds = [k for k, _ in described]
    if not all_ok or "fail" in kinds:
        status = "fail"
    elif all(k == "skip" for k in kinds):
        status = "skip"
    else:
        status = "ok"
    primary = described[0][1]
    if status == "skip":
        reporter.step_finish(key, "skip", tag=primary.removeprefix(f"{uid}: ").strip())
    else:
        for kind, line in described[1:]:
            reporter.step_line(key, line, kind=kind)
        reporter.step_finish(key, status, primary if status == "fail" else "")
    return steps_res


def install_configs_workflow(
    mode: str = "full",
    *,
    selection: Optional[dict] = None,
    reporter=None,
    skip_packages: bool = False,
    auto_aur: Optional[bool] = None,
    upgrade_mpvpaper: Optional[bool] = None,
) -> bool:
    """Full execution pipeline for dotfiles, dependencies, wallpapers, and hooks."""
    if mode == "full" and not shutil.which("pacman"):
        print(msg("distro_unsupported"))
        print(msg("distro_unsupported_hint"))
        return False
    if selection is not None:
        chosen_configs = list(selection.get("configs") or [])
        do_wallpapers = bool(selection.get("wallpapers"))
        do_backup = bool(selection.get("backup"))
    elif sys.stdin.isatty():
        chosen_dict = run_master_component_menu(is_update=False, mode=mode)
        if not chosen_dict:
            print(msg("install_cancelled"))
            return True

        chosen_configs = chosen_dict["configs"]
        do_wallpapers = chosen_dict["wallpapers"]
        do_backup = chosen_dict["backup"]

        if not chosen_configs and not do_wallpapers:
            print(msg("install_cancelled"))
            return True
    else:
        all_items = discover_config_items()
        preferred_wm = detect_preferred_wm()
        chosen_configs = [
            item for item in all_items
            if item not in COMPOSITORS or item == preferred_wm
        ]
        do_wallpapers = not wallpapers_pack_present()
        do_backup = False

    # Safety: ensure at most one WM is selected
    selected_wms = [c for c in chosen_configs if c in COMPOSITORS]
    if len(selected_wms) > 1:
        preferred = detect_preferred_wm()
        chosen_wm = preferred if preferred in selected_wms else selected_wms[0]
        chosen_configs = [c for c in chosen_configs if c not in COMPOSITORS or c == chosen_wm]

    if selection is None:
        _phase_preflight_check(mode, chosen_configs, do_wallpapers, do_backup)

    # Step counting
    steps = 1
    if mode == "full":
        steps += 1  # deps
    steps += 1  # component deployment
    cur_step = 0

    # 1. Deps
    if mode == "full" and not skip_packages:
        cur_step += 1
        if reporter is not None:
            reporter.phase(msg("tui_phase_deps"))
            reporter.step_start("deps", msg("tui_step_checking_deps"))
            missing = get_missing_deps()
            if not missing:
                reporter.step_finish("deps", "ok", msg("tui_step_deps_ready"))
            else:
                ok_deps = install_selected_deps(
                    missing, auto_aur=auto_aur, upgrade_mpvpaper=upgrade_mpvpaper
                )
                reporter.step_finish(
                    "deps",
                    "ok" if ok_deps else "fail",
                    msg("tui_step_deps_installed", len(missing)) if ok_deps else msg("tui_step_deps_failed"),
                )
                if not ok_deps:
                    return False
        else:
            print(msg("install_step_deps", f"{cur_step}/{steps}"))
            missing = get_missing_deps()
            if missing and not install_selected_deps(missing):
                return False

    # 2. Deploy plugins (single activation pipeline)
    cur_step += 1
    if do_backup:
        if reporter is not None:
            reporter.phase(msg("tui_phase_snapshot"))
            reporter.step_start("snapshot", msg("tui_step_snapshot_creating"))
            snap = backup_configs(note="auto_snapshot_before_deploy", interactive=False)
            reporter.step_finish(
                "snapshot",
                "ok" if snap else "warn",
                f"{msg('tui_step_snapshot_saved')}: {snap}" if snap else msg("tui_step_snapshot_skipped"),
            )
        else:
            print(msg("install_step_configs", f"{cur_step}/{steps}"))
            snap = backup_configs(note="auto_snapshot_before_deploy", interactive=False)
            if snap:
                print(msg("deploy_snapshot_saved", str(snap)))
    elif reporter is None:
        print(msg("install_step_configs", f"{cur_step}/{steps}"))

    known_plugins = set(catalog.plugin_ids())
    plugins_to_enable = [uid for uid in chosen_configs if uid in known_plugins]
    for uid in chosen_configs:
        if uid not in known_plugins:
            log_msg("WARN", f"unknown plugin skipped: {uid}")
    # Optional blueprint assists: only when their plugin is actually present
    # in this install (manifest-only supplies may have retired the directory).
    if do_wallpapers and "wallpapers" in known_plugins and "wallpapers" not in plugins_to_enable:
        plugins_to_enable.append("wallpapers")
    if "theme" in known_plugins and "theme" not in plugins_to_enable:
        plugins_to_enable.append("theme")

    if reporter is not None:
        reporter.phase(msg("tui_phase_plugins", len(plugins_to_enable)))

    failed_items: List[str] = []
    skipped_items: List[str] = []
    wallpaper_ok: Optional[bool] = None
    if skip_packages:
        pkg_installer = None
    elif auto_aur is not None:
        pkg_installer = lambda uid_arg, miss: plugin_package_installer(uid_arg, miss, auto_aur=auto_aur)
    else:
        pkg_installer = plugin_package_installer

    for uid in plugins_to_enable:
        if reporter is not None:
            steps_res = _enable_plugin_with_reporter(reporter, uid, pkg_installer=pkg_installer)
        else:
            steps_res = engine.plugin_on(uid, install_packages=pkg_installer)
            for line in format_steps(steps_res):
                print(f"  {line}")
        if not steps_succeeded(steps_res):
            failed_items.append(uid)
        elif uid in chosen_configs and any(st.detail == "already-enabled" for st in steps_res):
            skipped_items.append(uid)
        if uid == "wallpapers":
            wallpaper_ok = steps_succeeded(steps_res)

    if not failed_items and plugins_to_enable:
        store.mark_onboarded()

    # The compositor templates launch the shell through the gateway scripts,
    # and no plugin transaction above deploys them. Synced before the failure
    # check: the plugins that did enable still point at them.
    sync_gateway_scripts()

    if reporter is not None:
        hook_diags: List[str] = []
        if not failed_items:
            hooks_dir = get_env().nyx_dir / "hooks"
            has_user_hooks = hooks_dir.is_dir() and any(p.is_file() for p in hooks_dir.glob("*.sh"))
            if has_user_hooks:
                reporter.phase(msg("tui_phase_hooks"))
                reporter.step_start("user-hooks", msg("tui_phase_hooks"))
                hook_diags = run_user_hooks()
                reporter.step_finish(
                    "user-hooks",
                    "warn" if hook_diags else "ok",
                    msg("tui_step_user_hooks_warn") if hook_diags else msg("tui_step_user_hooks_ok"),
                )
        _emit_summary(
            reporter,
            mode=mode,
            chosen_items=chosen_configs,
            preserved_lines=[],
            wallpaper_ok=wallpaper_ok,
            failed_items=failed_items,
            hook_diagnostics=hook_diags,
            skipped_items=skipped_items,
        )
        return not failed_items

    if failed_items:
        render_completion_screen(
            mode=mode,
            chosen_items=chosen_configs,
            preserved_lines=[],
            wallpaper_ok=wallpaper_ok,
            failed_items=failed_items,
            skipped_items=skipped_items,
        )
        return False

    # Completion
    finish_successful_deploy(
        mode=mode,
        chosen_items=chosen_configs,
        preserved_lines=[],
        wallpaper_ok=wallpaper_ok,
        skipped_items=skipped_items,
    )
    return True


def offer_overwrite_upgrade(
    flag: str = "",
    *,
    selection: Optional[dict] = None,
    reporter=None,
) -> bool:
    """Handle update flow: ask to deploy changes, view diff, or code update only.

    Every deploy path rides the ownership carry (#139): user-modified and
    user-placed files are carried, never clobbered. ``--force`` is the one
    template-wins verb for DRIFT — the template claims its payload names and
    re-baselines state ("I reviewed the drift, adopt the template side")
    — but it is not a purge: user-placed extras are still carried.
    """
    if flag == "--force":
        # Force = adopt: no baselines, payload names claimed, extras carried.
        items = discover_config_items()
        force_policy = CarryPolicy(baselines={}, unknown=False, carried={})
        if reporter is not None:
            reporter.phase(msg("tui_phase_upgrade", len(items)))
            reporter.step_start("upgrade-deploy", msg("tui_phase_upgrade", len(items)))
        snapshot = _auto_backup()
        snapshot_notices = _snapshot_notice(snapshot)
        failed_items = deploy_selected_configs(
            items_to_deploy=items,
            carry_policy=force_policy,
            post_install=phase_post_install_services,
        )
        if reporter is not None:
            reporter.step_finish("upgrade-deploy", "fail" if failed_items else "ok")
        if failed_items:
            if reporter is not None:
                _emit_summary(
                    reporter,
                    mode="update",
                    failed_items=failed_items,
                    notice_lines=snapshot_notices,
                )
            else:
                render_completion_screen(
                    "update", failed_items=failed_items, notice_lines=snapshot_notices
                )
            return False
        wallpaper_ok = enable_wallpapers_plugin()
        enable_theme_plugin()
        engine.replay_enabled_hooks()
        # Re-baseline every deployed plugin so the drift the user just
        # reviewed clears instead of haunting doctor forever.
        _resnapshot_after_deploy(items, force_policy)
        if reporter is not None:
            hook_diags = run_user_hooks()
            _emit_summary(
                reporter,
                mode="update",
                wallpaper_ok=wallpaper_ok,
                hook_diagnostics=hook_diags,
                notice_lines=snapshot_notices,
            )
        else:
            finish_successful_deploy(
                "update", wallpaper_ok=wallpaper_ok, notice_lines=snapshot_notices
            )
        return True
    elif flag == "--no-deploy":
        return True

    if selection is not None:
        chosen = selection
    elif not sys.stdin.isatty():
        # Updates must always create a protected snapshot before replacing
        # configuration; a failed update must have a concrete rollback point.
        items = discover_config_items()
        carry_policy = _update_carry_policy(items)
        preserved: List[str] = []
        snapshot = _auto_backup()
        snapshot_notices = _snapshot_notice(snapshot)
        failed_items = deploy_selected_configs(
            preserved_log=preserved,
            carry_policy=carry_policy,
            post_install=phase_post_install_services,
        )
        if failed_items:
            render_completion_screen(
                "update", failed_items=failed_items, notice_lines=snapshot_notices
            )
            return False
        wallpaper_ok = enable_wallpapers_plugin()
        enable_theme_plugin()
        engine.replay_enabled_hooks()
        _resnapshot_after_deploy(items, carry_policy)
        finish_successful_deploy(
            "update",
            preserved_lines=preserved,
            wallpaper_ok=wallpaper_ok,
            notice_lines=[*_ghost_notices(items, carry_policy), *snapshot_notices],
            carried_groups=_carried_groups(items, carry_policy),
        )
        return True
    else:
        # Interactive choice menu
        items = [
            MenuItem(label=msg("overwrite_opt1")),
            MenuItem(label=msg("overwrite_opt2")),
            MenuItem(label=msg("overwrite_opt3")),
        ]
        menu = Menu("overwrite_title", items)
        choice = menu.run()
        if choice == 0:
            chosen = run_master_component_menu(is_update=True, mode="full")
        elif choice == 1:
            chosen = None
            print(msg("diff_viewer_title"))
            config_items = discover_config_items()
            diff_cmds = []
            for it in config_items:
                src = config_item_src(it)
                dest = config_item_dest(it)
                if src.exists() and dest.exists():
                    diff_cmds.append(["diff", "-urN", "--color=always", str(dest), str(src)])
            if diff_cmds:
                with ask.suspend():
                    if shutil.which("less"):
                        pager = subprocess.Popen(["less", "-R"], stdin=subprocess.PIPE, text=True)
                        for cmd in diff_cmds:
                            if pager.poll() is not None:
                                break
                            subprocess.run(cmd, stdout=pager.stdin, stderr=subprocess.STDOUT, check=False)
                        if pager.stdin:
                            try:
                                pager.stdin.close()
                            except (BrokenPipeError, OSError):
                                pass
                        pager.wait()
                    else:
                        for cmd in diff_cmds:
                            subprocess.run(cmd, check=False)
            return True
        else:
            print(msg("log_config_deploy_skipped"))
            return True

    if not chosen:
        return True
    if not chosen["configs"] and not chosen["wallpapers"]:
        if reporter is None:
            print(msg("log_no_components_selected"))
        return True

    carry_policy = _update_carry_policy(chosen["configs"])
    preserved = []
    snapshot = None
    snapshot_notices: List[str] = []
    if chosen["configs"]:
        if reporter is not None:
            reporter.phase(msg("tui_phase_upgrade", len(chosen["configs"])))
            reporter.step_start("upgrade-deploy", msg("tui_phase_upgrade", len(chosen["configs"])))
        else:
            print(msg("upgrading_selected"))
        if chosen["backup"]:
            snapshot = _auto_backup()
            snapshot_notices = _snapshot_notice(snapshot)
        failed_items = deploy_selected_configs(
            items_to_deploy=chosen["configs"],
            preserved_log=preserved,
            carry_policy=carry_policy,
            post_install=phase_post_install_services,
        )
        if reporter is not None:
            reporter.step_finish("upgrade-deploy", "fail" if failed_items else "ok")
        if failed_items:
            if reporter is not None:
                _emit_summary(
                    reporter,
                    mode="update",
                    chosen_items=chosen["configs"],
                    preserved_lines=preserved,
                    failed_items=failed_items,
                    notice_lines=snapshot_notices,
                )
            else:
                render_completion_screen(
                    "update",
                    chosen_items=chosen["configs"],
                    preserved_lines=preserved,
                    failed_items=failed_items,
                    notice_lines=snapshot_notices,
                )
            return False
    wallpaper_ok = None
    if chosen["wallpapers"]:
        wallpaper_ok = enable_wallpapers_plugin()
    engine.replay_enabled_hooks()
    _resnapshot_after_deploy(chosen["configs"], carry_policy)
    if reporter is not None:
        hook_diags = run_user_hooks()
        _emit_summary(
            reporter,
            mode="update",
            chosen_items=chosen["configs"],
            preserved_lines=preserved,
            wallpaper_ok=wallpaper_ok,
            hook_diagnostics=hook_diags,
            notice_lines=[*_ghost_notices(chosen["configs"], carry_policy), *snapshot_notices],
            carried_groups=_carried_groups(chosen["configs"], carry_policy),
        )
    else:
        finish_successful_deploy(
            "update",
            chosen_items=chosen["configs"],
            preserved_lines=preserved,
            wallpaper_ok=wallpaper_ok,
            notice_lines=[*_ghost_notices(chosen["configs"], carry_policy), *snapshot_notices],
            carried_groups=_carried_groups(chosen["configs"], carry_policy),
        )
    return True


def check_new_deps_post_update() -> None:
    """Check for newly introduced core dependencies after a repository update."""
    missing = get_missing_deps()
    if not missing:
        return
    print(msg("new_deps_detected", " ".join(missing)))
    if not sys.stdin.isatty():
        log_msg("INFO", f"Auto-installing new deps non-interactively: {' '.join(missing)}")
        install_selected_deps(missing)
        return
    if prompt_confirm("prompt_install_missing_deps", "y", context=[msg("new_deps_detected", " ".join(missing))]):
        install_selected_deps(missing)
    elif ask.owns_tty():
        print(msg("deps_install_skipped"))
