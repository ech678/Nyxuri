"""Install and update orchestration with pre-flight checks."""

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

from nyxuri.system.compositors import COMPOSITORS, detect_preferred_wm, get_compositor, ordered_compositors
from nyxuri.system.env import get_env, log_msg
from nyxuri.system.proc import run_cmd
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
    AUR_DEPS,
    DependencyProbe,
    aur_helper_usable,
    ensure_aur_helper,
    get_missing_deps,
    install as pkg_install,
    install_selected_deps,
    preferred_manager,
)
from nyxuri.host.plugin_packages import plugin_package_installer
from nyxuri.host.shell import (
    NYXURI_SHELL_AUR_PACKAGES,
    missing_nyxuri_shell_packages,
)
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
    except (OSError, ValueError, RuntimeError, KeyError, TypeError) as exc:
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
    except (OSError, RuntimeError, ValueError) as e:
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
    except (OSError, RuntimeError, ValueError) as e:
        log_msg("WARN", f"Theme sync failed during deploy: {e}")


def test_deploy() -> bool:
    """Developer test command: fast idempotent re-deploy in current environment."""
    return _deploy_test(post_install=phase_post_install_services)


def _support_suffix(manifest: object) -> str:
    support = getattr(manifest, "support", "official")
    if support == "community":
        return f" ({msg('support_community')})"
    if support == "experimental":
        return f" ({msg('support_experimental')})"
    return ""


def _build_wm_entries(
    wm_items: List[str],
    manifests: dict,
    preferred_wm: str,
    probe_installed: object,
) -> List[CheckboxEntry]:
    entries = [CheckboxEntry(key="sep_wm", label=msg("master_item_wm_section"), is_separator=True)]
    desktop_env = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    order = {c.id: idx for idx, c in enumerate(ordered_compositors())}
    sorted_wms = sorted(wm_items, key=lambda wm: (order.get(wm, 99), wm))
    for wm in sorted_wms:
        m = manifests.get(wm)
        label = msg("master_item_config", wm) + (_support_suffix(m) if m is not None else "")
        is_running = (wm in desktop_env or desktop_env in wm) if desktop_env else False
        state_key = "running" if is_running else ("installed" if probe_installed(wm) else "missing")  # type: ignore[operator]
        entries.append(CheckboxEntry(
            key=f"config_{wm}",
            label=f"{label}  {msg(state_key)}",
            checked=(wm == preferred_wm),
            radio_group="wm",
            note=m.summary() if m is not None else "",
        ))
    return entries


def _build_app_entries(
    app_items: List[str],
    manifests: dict,
    probe_installed: object,
) -> List[CheckboxEntry]:
    entries = [CheckboxEntry(key="sep_apps", label=msg("master_item_apps_section"), is_separator=True)]
    optional_set = set(discover_optional_apps())
    plugins_state = store.all_plugins()
    for item in app_items:
        m = manifests.get(item)
        label = msg("master_item_config", item) + (_support_suffix(m) if m is not None else "")
        enabled = (plugins_state.get(item) or {}).get("state") == "enabled"
        probe = item
        if m is not None:
            probe = m.packages_repo[0] if m.packages_repo else (m.packages_aur[0] if m.packages_aur else item)
        is_inst = bool(probe_installed(probe))  # type: ignore[operator]
        if enabled:
            state_txt = msg("tui_state_enabled")
            checked = True
        elif item in optional_set:
            state_txt = msg("installed") if is_inst else msg("missing")
            checked = is_inst
        else:
            state_txt = msg("installed") if is_inst else msg("missing")
            checked = True
        entries.append(CheckboxEntry(
            key=f"config_{item}",
            label=f"{label}  {state_txt}",
            checked=checked,
            note=m.summary() if m is not None else "",
        ))
    return entries


def build_master_component_entries(is_update: bool = False, mode: str = "full") -> List[CheckboxEntry]:
    """Build CheckboxEntry items for choosing configs, wallpapers, and backup behavior."""
    manifests = dict(discover_manifest_apps())
    items = discover_config_items() if is_update else [n for n, m in manifests.items() if not m.is_merge and not m.is_runtime]
    probe_installed = DependencyProbe().installed
    wm_items = [i for i in items if i in COMPOSITORS]
    app_items = [i for i in items if i not in COMPOSITORS]
    entries: List[CheckboxEntry] = []
    if wm_items:
        entries.extend(_build_wm_entries(wm_items, manifests, detect_preferred_wm(), probe_installed))
    if app_items:
        entries.extend(_build_app_entries(app_items, manifests, probe_installed))
    if mode == "full" or is_update:
        wp_present = wallpapers_pack_present()
        wp_status = msg("status_wallpapers_installed") if wp_present else msg("status_wallpapers_missing")
        wp_m = manifests.get("wallpapers")
        entries.append(CheckboxEntry(
            key="assets_wallpapers",
            label=msg("master_item_asset", wp_status),
            checked=not wp_present,
            note=wp_m.summary() if wp_m is not None else "",
        ))
    entries.append(CheckboxEntry(key="sep_behavior", label=msg("master_item_behavior"), is_separator=True))
    entries.append(CheckboxEntry(
        key="behavior_backup",
        label=msg("master_item_backup"),
        checked=True,
        note=msg("master_note_backup"),
        count_in_summary=False,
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
        except (OSError, ValueError, KeyError, TypeError):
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
                res = run_cmd(["sudo", "-n", "/bin/sh", "-c", ":"], check=False)
                if res.returncode != 0:
                    if sys.stdin.isatty():
                        res = run_cmd(["sudo", "-v"], check=False)
                    else:
                        res = run_cmd(["sudo", "-n", "-v"], check=False)
            except FileNotFoundError:
                print(msg("err_sudo_missing"), file=sys.stderr)
                sys.exit(1)
            if res.returncode != 0:
                print(msg("err_sudo_aborted"))
                sys.exit(1)
        log_msg("INFO", "Sudo access verified upfront during pre-flight.")


def finish_successful_deploy(mode: str, **completion_args: Any) -> None:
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
        except (OSError, ValueError, KeyError, TypeError):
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


def _summary_rows(
    mode: str,
    chosen_items: List[str],
    failed: List[str],
    skipped: List[str],
    all_skipped: bool,
    wallpaper_ok: Optional[bool],
) -> List[tuple[str, str, Optional[str]]]:
    rows: List[tuple[str, str, Optional[str]]] = []
    if failed:
        cfg_val, cfg_kind = msg("summary_item_configs_failed", ", ".join(failed)), "fail"
    elif all_skipped:
        cfg_val, cfg_kind = msg("summary_item_configs_already_enabled", len(skipped)), "warn"
    elif chosen_items and skipped:
        cfg_val, cfg_kind = msg("summary_item_configs_mixed", max(len(chosen_items) - len(skipped), 0), len(skipped)), "ok"
    elif chosen_items:
        cfg_val, cfg_kind = msg("summary_item_configs_ok", len(chosen_items)), "ok"
    else:
        cfg_val, cfg_kind = msg("summary_item_configs_skip"), "warn"
    rows.append((msg("tui_kv_configs"), cfg_val.split(":", 1)[-1].strip(), cfg_kind))
    if mode in ("full", "update"):
        if wallpaper_ok or (wallpaper_ok is not False and wallpapers_pack_present()):
            wp_val, wp_kind = msg("summary_item_wallpapers_existing"), "ok"
        elif wallpaper_ok is False:
            wp_val, wp_kind = msg("summary_item_wallpapers_failed"), "fail"
        else:
            wp_val, wp_kind = msg("summary_item_wallpapers_skip"), "warn"
        rows.append((msg("tui_kv_wallpapers"), wp_val.split(":", 1)[-1].strip(), wp_kind))
    if mode == "full":
        dk, kind = ("summary_item_deps_ok", "ok") if not get_missing_deps() else ("summary_item_deps_skip", "warn")
        rows.append((msg("tui_kv_deps"), msg(dk).split(":", 1)[-1].strip(), kind))
    return rows


def _emit_summary(
    reporter: object,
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
    items = discover_config_items() if chosen_items is None else chosen_items
    failed = list(failed_items or [])
    skipped = list(skipped_items or [])
    all_skipped = bool(items) and not failed and len(skipped) >= len(items)
    ok = not failed
    headline = msg(
        "tui_summary_failed" if failed
        else ("tui_summary_update_ok" if mode == "update" else ("tui_summary_noop" if all_skipped else "tui_summary_ok"))
    )
    rows = _summary_rows(mode, items, failed, skipped, all_skipped, wallpaper_ok)
    sections = []
    if hook_diagnostics:
        sections.append((msg("summary_section_hooks"), list(hook_diagnostics)))
    if preserved_lines:
        sections.append((msg("summary_section_preserved"), sorted(set(preserved_lines))))
    if carried_groups:
        for kind, key in (("modified", "summary_section_modified"), ("user", "summary_section_user_files"), ("unknown", "summary_section_unknown")):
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
        comps = [c for c in items if c in COMPOSITORS]
        wm = comps[0] if comps else detect_preferred_wm()
        rows.append((msg("tui_kv_next"), msg("tui_summary_next_hint", get_compositor(wm).start_cmd or wm), None))
    reporter.summary(ok, headline, rows, sections)  # type: ignore[attr-defined]


def _plugin_tag(uid: str) -> str:
    try:
        m = catalog.load_plugin(uid)
        if m.is_runtime:
            return "runtime"
        if m.is_hook_only:
            return "hook-only"
        if m.merge:
            return "merge"
    except (OSError, ValueError, KeyError, TypeError):
        pass
    rec = store.get_plugin(uid) or {}
    return str(rec.get("form") or "default")


def _enable_plugin_with_reporter(reporter: Any, uid: str, *, pkg_installer: Any = plugin_package_installer) -> List[engine.Step]:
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


def _resolve_install_selection(mode: str, selection: Optional[dict]) -> Optional[tuple[List[str], bool, bool]]:
    if selection is not None:
        configs = list(selection.get("configs") or [])
        do_wp, do_bk = bool(selection.get("wallpapers")), bool(selection.get("backup"))
    elif sys.stdin.isatty():
        chosen = run_master_component_menu(is_update=False, mode=mode)
        if not chosen or (not chosen["configs"] and not chosen["wallpapers"]):
            print(msg("install_cancelled"))
            return None
        configs, do_wp, do_bk = chosen["configs"], chosen["wallpapers"], chosen["backup"]
    else:
        preferred = detect_preferred_wm()
        configs = [item for item in discover_config_items() if item not in COMPOSITORS or item == preferred]
        do_wp, do_bk = not wallpapers_pack_present(), False
    selected_wms = [c for c in configs if c in COMPOSITORS]
    if len(selected_wms) > 1:
        preferred = detect_preferred_wm()
        chosen_wm = preferred if preferred in selected_wms else selected_wms[0]
        configs = [c for c in configs if c not in COMPOSITORS or c == chosen_wm]
    return configs, do_wp, do_bk


def _install_deps_step(
    reporter: object,
    cur_step: int,
    steps: int,
    auto_aur: Optional[bool],
) -> bool:
    if reporter is None:
        print(msg("install_step_deps", f"{cur_step}/{steps}"))
        missing = get_missing_deps()
        return not missing or bool(install_selected_deps(missing))
    reporter.phase(msg("tui_phase_deps"))  # type: ignore[attr-defined]
    reporter.step_start("deps", msg("tui_step_checking_deps"))  # type: ignore[attr-defined]
    missing = get_missing_deps()
    if not missing:
        reporter.step_finish("deps", "ok", msg("tui_step_deps_ready"))  # type: ignore[attr-defined]
        return True
    ok_deps = install_selected_deps(missing, auto_aur=auto_aur)
    reporter.step_finish(  # type: ignore[attr-defined]
        "deps",
        "ok" if ok_deps else "fail",
        msg("tui_step_deps_installed", len(missing)) if ok_deps else msg("tui_step_deps_failed"),
    )
    return bool(ok_deps)


def _run_install_plugins(
    plugins_to_enable: List[str],
    chosen_configs: List[str],
    reporter: object,
    skip_packages: bool,
    auto_aur: Optional[bool],
) -> tuple[List[str], List[str], Optional[bool]]:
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
    return failed_items, skipped_items, wallpaper_ok


def _install_shell_deps_step(reporter: object, shell_target: str, skip_packages: bool) -> bool:
    if shell_target != "nyxuri-shell" or skip_packages:
        return True
    missing = missing_nyxuri_shell_packages()
    if not missing:
        return True
    if reporter is not None:
        reporter.phase(msg("tui_phase_shell_deps"))  # type: ignore[attr-defined]
        reporter.step_start("shell-deps", ", ".join(missing))  # type: ignore[attr-defined]
    aur_set = set(NYXURI_SHELL_AUR_PACKAGES)
    repo_pkgs = [p for p in missing if p not in aur_set]
    aur_pkgs = [p for p in missing if p in aur_set]
    ok = True
    if repo_pkgs:
        mgr = preferred_manager()
        if not pkg_install(repo_pkgs, source="repo", manager=mgr, automatic=True):
            aur_mgr = aur_helper_usable()
            ok = bool(aur_mgr and aur_mgr != "pacman" and pkg_install(repo_pkgs, source="aur", manager=aur_mgr, automatic=True))
    if aur_pkgs:
        aur_mgr = aur_helper_usable()
        if not aur_mgr or aur_mgr == "pacman":
            aur_mgr = ensure_aur_helper(auto_confirm=True)
        ok = bool(aur_mgr and aur_mgr != "pacman" and pkg_install(aur_pkgs, source="aur", manager=aur_mgr, automatic=True)) and ok
    if reporter is not None:
        reporter.step_finish("shell-deps", "ok" if ok else "fail", msg("tui_step_deps_installed", len(missing)) if ok else msg("tui_step_deps_failed"))  # type: ignore[attr-defined]
    return ok


def install_configs_workflow(
    mode: str = "full",
    *,
    selection: Optional[dict] = None,
    reporter: object = None,
    skip_packages: bool = False,
    auto_aur: Optional[bool] = None,
    shell_target: Optional[str] = None,
) -> bool:
    """Full execution pipeline for dotfiles, dependencies, wallpapers, and hooks."""
    if mode == "full" and not shutil.which("pacman"):
        print(msg("distro_unsupported"))
        print(msg("distro_unsupported_hint"))
        return False
    resolved = _resolve_install_selection(mode, selection)
    if resolved is None:
        return True
    chosen_configs, do_wallpapers, do_backup = resolved
    if selection is None:
        _phase_preflight_check(mode, chosen_configs, do_wallpapers, do_backup)
    steps = 2 + (1 if mode == "full" else 0)
    cur_step = 0
    if mode == "full" and not skip_packages:
        cur_step += 1
        if not _install_deps_step(reporter, cur_step, steps, auto_aur):
            return False
    if shell_target == "nyxuri-shell" and not _install_shell_deps_step(reporter, shell_target, skip_packages):
        return False
    cur_step += 1
    if do_backup:
        if reporter is not None:
            reporter.phase(msg("tui_phase_snapshot"))  # type: ignore[attr-defined]
            reporter.step_start("snapshot", msg("tui_step_snapshot_creating"))  # type: ignore[attr-defined]
            snap = backup_configs(note="auto_snapshot_before_deploy", interactive=False)
            reporter.step_finish("snapshot", "ok" if snap else "warn", f"{msg('tui_step_snapshot_saved')}: {snap}" if snap else msg("tui_step_snapshot_skipped"))  # type: ignore[attr-defined]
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
    for extra in (("wallpapers",) if do_wallpapers else ()) + ("theme",):
        if extra in known_plugins and extra not in plugins_to_enable:
            plugins_to_enable.append(extra)
    if reporter is not None:
        reporter.phase(msg("tui_phase_plugins", len(plugins_to_enable)))  # type: ignore[attr-defined]
    failed_items, skipped_items, wallpaper_ok = _run_install_plugins(
        plugins_to_enable, chosen_configs, reporter, skip_packages, auto_aur,
    )
    if not failed_items and plugins_to_enable:
        store.mark_onboarded()
    if not failed_items and shell_target in ("nyxuri-shell", "noctalia"):
        store.set_shell(shell_target)
    sync_gateway_scripts()
    if reporter is not None:
        hook_diags: List[str] = []
        hooks_dir = get_env().nyx_dir / "hooks"
        if not failed_items and hooks_dir.is_dir() and any(p.is_file() for p in hooks_dir.glob("*.sh")):
            reporter.phase(msg("tui_phase_hooks"))  # type: ignore[attr-defined]
            reporter.step_start("user-hooks", msg("tui_phase_hooks"))  # type: ignore[attr-defined]
            hook_diags = run_user_hooks()
            reporter.step_finish("user-hooks", "warn" if hook_diags else "ok", msg("tui_step_user_hooks_warn") if hook_diags else msg("tui_step_user_hooks_ok"))  # type: ignore[attr-defined]
        _emit_summary(reporter, mode=mode, chosen_items=chosen_configs, preserved_lines=[], wallpaper_ok=wallpaper_ok, failed_items=failed_items, hook_diagnostics=hook_diags, skipped_items=skipped_items)
        return not failed_items
    if failed_items:
        render_completion_screen(mode=mode, chosen_items=chosen_configs, preserved_lines=[], wallpaper_ok=wallpaper_ok, failed_items=failed_items, skipped_items=skipped_items)
        return False
    finish_successful_deploy(mode=mode, chosen_items=chosen_configs, preserved_lines=[], wallpaper_ok=wallpaper_ok, skipped_items=skipped_items)
    return True


def _show_upgrade_diff() -> None:
    print(msg("diff_viewer_title"))
    diff_cmds = [
        ["diff", "-urN", "--color=always", str(config_item_dest(it)), str(config_item_src(it))]
        for it in discover_config_items()
        if config_item_src(it).exists() and config_item_dest(it).exists()
    ]
    if not diff_cmds:
        return
    with ask.suspend():
        if shutil.which("less"):
            pager = subprocess.Popen(["less", "-R"], stdin=subprocess.PIPE, text=True)
            for cmd in diff_cmds:
                if pager.poll() is not None:
                    break
                run_cmd(cmd, stdout=pager.stdin, stderr=subprocess.STDOUT, check=False)
            if pager.stdin:
                try:
                    pager.stdin.close()
                except (BrokenPipeError, OSError):
                    pass
            pager.wait()
        else:
            for cmd in diff_cmds:
                run_cmd(cmd, check=False)


def _apply_upgrade_batch(
    items: List[str],
    carry_policy: CarryPolicy,
    *,
    do_backup: bool,
    do_wallpapers: bool,
    enable_theme: bool,
    reporter: object,
    pass_items: bool,
) -> bool:
    preserved: List[str] = []
    if items:
        if reporter is not None:
            reporter.phase(msg("tui_phase_upgrade", len(items)))  # type: ignore[attr-defined]
            reporter.step_start("upgrade-deploy", msg("tui_phase_upgrade", len(items)))  # type: ignore[attr-defined]
        elif pass_items:
            print(msg("upgrading_selected"))
        snapshot_notices: List[str] = _snapshot_notice(_auto_backup()) if do_backup else []
        kwargs: dict = {"carry_policy": carry_policy, "post_install": phase_post_install_services}
        if pass_items:
            kwargs["items_to_deploy"] = items
            kwargs["preserved_log"] = preserved
        failed_items = deploy_selected_configs(**kwargs)
        if reporter is not None:
            reporter.step_finish("upgrade-deploy", "fail" if failed_items else "ok")  # type: ignore[attr-defined]
        if failed_items:
            if reporter is not None:
                _emit_summary(reporter, mode="update", chosen_items=items if pass_items else None, preserved_lines=preserved if pass_items else None, failed_items=failed_items, notice_lines=snapshot_notices)
            else:
                render_completion_screen("update", chosen_items=items if pass_items else None, preserved_lines=preserved if pass_items else None, failed_items=failed_items, notice_lines=snapshot_notices)
            return False
    else:
        snapshot_notices = []
    wp_ok = enable_wallpapers_plugin() if do_wallpapers else None
    if enable_theme:
        enable_theme_plugin()
    engine.replay_enabled_hooks()
    _resnapshot_after_deploy(items, carry_policy)
    notice_lines = _ghost_notices(items, carry_policy) if not (enable_theme and not pass_items and not carry_policy.unknown) else None
    if snapshot_notices:
        notice_lines = [*snapshot_notices, *(notice_lines or [])]
    carried_groups = _carried_groups(items, carry_policy) if (notice_lines is not None and not (enable_theme and not pass_items and not carry_policy.unknown)) else None
    if reporter is not None:
        _emit_summary(reporter, mode="update", chosen_items=items if pass_items else None, preserved_lines=preserved if pass_items else None, wallpaper_ok=wp_ok, hook_diagnostics=run_user_hooks(), notice_lines=notice_lines, carried_groups=carried_groups)
    else:
        finish_successful_deploy("update", chosen_items=items if pass_items else None, preserved_lines=preserved if pass_items else None, wallpaper_ok=wp_ok, notice_lines=notice_lines, carried_groups=carried_groups)
    return True


def offer_overwrite_upgrade(
    flag: str = "",
    *,
    selection: Optional[dict] = None,
    reporter: object = None,
) -> bool:
    """Handle update flow: ask to deploy changes, view diff, or code update only."""
    if flag == "--force":
        items = discover_config_items()
        return _apply_upgrade_batch(
            items, CarryPolicy(baselines={}, unknown=False, carried={}),
            do_backup=True, do_wallpapers=True, enable_theme=True, reporter=reporter, pass_items=False,
        )
    if flag == "--no-deploy":
        return True
    if selection is not None:
        chosen = selection
    elif not sys.stdin.isatty():
        items = discover_config_items()
        return _apply_upgrade_batch(
            items, _update_carry_policy(items),
            do_backup=True, do_wallpapers=True, enable_theme=True, reporter=None, pass_items=True,
        )
    else:
        choice = Menu("overwrite_title", [MenuItem(label=msg("overwrite_opt1")), MenuItem(label=msg("overwrite_opt2")), MenuItem(label=msg("overwrite_opt3"))]).run()
        if choice == 0:
            chosen = run_master_component_menu(is_update=True, mode="full")
        elif choice == 1:
            _show_upgrade_diff()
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
    return _apply_upgrade_batch(
        chosen["configs"], _update_carry_policy(chosen["configs"]),
        do_backup=bool(chosen["backup"]), do_wallpapers=bool(chosen["wallpapers"]),
        enable_theme=False, reporter=reporter, pass_items=True,
    )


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
