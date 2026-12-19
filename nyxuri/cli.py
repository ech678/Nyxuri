"""Command routing and process entry point."""

import json
import os
import subprocess
import sys
from typing import List

from nyxuri.system.env import (
    CLI_CMD,
    Colors,
    PENDING_UPGRADE_ENV,
    PENDING_UPGRADE_MENU_ENV,
    PROJECT_NAME,
    acquire_lock,
    check_path_occlusion,
    ensure_nyxuri_symlink,
    exec_cli,
    get_env,
    init_logger,
)
from nyxuri.system.i18n import msg, text
from nyxuri.deploy import test_deploy
from nyxuri.deploy.forms import (
    apply_form,
    delete_form,
    edit_form,
    list_forms,
    save_form,
)
from nyxuri.deploy import repos as repo_mgr
from nyxuri.deploy import sources as lifecycle
from nyxuri.system.pkg import run_dep_menu_loop
from nyxuri.system.doctor import generate_bug_report, run_doctor
from nyxuri.state import store
from nyxuri.deploy import catalog, engine
from nyxuri.state import (
    backup_configs,
    delete_backup,
    list_backups,
    rollback_configs,
    uninstall_nyxuri,
)
from nyxuri.system import ask, shell as bridge
from nyxuri.system.net import safe_git_checkout_ref, safe_git_pull
from nyxuri.system.ask import prompt_confirm
from nyxuri.system.width import pad_display
from nyxuri.deploy.workflows import (
    check_new_deps_post_update,
    install_configs_workflow,
    offer_overwrite_upgrade,
)

def print_help(file=None) -> None:
    """Print standard CLI help and commands overview."""
    if file is None:
        file = sys.stdout
    print(msg("cli_help", PROJECT_NAME, CLI_CMD), file=file)


def exit_usage(usage: str) -> None:
    """Report invalid arguments and exit without entering the interactive flow."""
    print(msg("err_invalid_args", usage), file=sys.stderr)
    sys.exit(2)


# --- KM3 core verbs (plugin-model.md §5) ----------------------------------------
#
# Four canonical verbs — list / on / off / doctor — are the market-facing
# surface; every switch flip routes through engine, and this
# layer only adds disclosure, prose and exit codes. The legacy alias table
# was executed at KM3.5: old names are plain unknown commands.


def _package_installer(plugin_id: str, missing: List[str]) -> bool:
    """Thin alias: the shared package installer lives in pkg (CLI and
    TUI must inject the exact same package-manager behavior)."""
    from nyxuri.system.pkg import plugin_package_installer

    return plugin_package_installer(plugin_id, missing)


def _report_steps(steps) -> int:
    """Turn execution Steps into bilingual prose; 0 only if every plugin won."""
    from nyxuri.system.steps import format_steps

    lines = format_steps(steps)
    for line in lines:
        print(line)
    return 0 if steps and all(s.ok for s in steps) else (1 if steps else 0)


def _cmd_on(sub_args: List[str]) -> int:
    """nyxuri on <plugin> [--form <name>] — disclose, then apply."""
    usage = f"{CLI_CMD} on <plugin> [--form <name>]"
    rest = list(sub_args)
    plugin = rest.pop(0) if rest and not rest[0].startswith("-") else ""
    if not plugin:
        exit_usage(usage)
    form = None
    while rest:
        cur = rest.pop(0)
        if cur == "--form":
            form = rest.pop(0) if rest else ""
            if not form:
                exit_usage(usage)
        else:
            exit_usage(usage)
    try:
        plan = engine.plan_on(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    enabled = {u for u, rec in store.all_plugins().items() if rec.get("state") == "enabled"}
    incoming = [u for u in plan if u not in enabled]
    if incoming:
        print(msg("cli_plan_on", " → ".join(incoming)))
        from nyxuri.deploy.manifest import living_path

        env = get_env()
        for uid in incoming:
            if catalog.plugin_origin(uid) != "third-party":
                continue
            m = catalog.load_plugin(uid)
            if m.is_runtime or m.is_hook_only:
                continue
            dest = living_path(m, env.config_dir)
            disp = f"~/{dest.relative_to(env.home).as_posix()}" if dest.is_relative_to(env.home) else str(dest)
            print(f"  → {uid}: {disp}")
    need_install: List[str] = []
    pkg_lines: List[str] = []
    for uid in incoming or [plugin]:
        missing = engine.missing_packages(catalog.load_plugin(uid))
        if missing:
            need_install.extend(missing)
            line = msg("cli_plan_packages", uid, ", ".join(missing))
            pkg_lines.append(line)
            print(line)
    if need_install and not prompt_confirm("cli_confirm_install", "y", context=pkg_lines):
        print(msg("cli_aborted"), file=sys.stderr)
        return 1
    return _report_steps(
        engine.plugin_on(plugin, form=form, install_packages=_package_installer)
    )


def _cmd_off(sub_args: List[str]) -> int:
    """nyxuri off <plugin> [--cascade] — guard, disclose, then deactivate."""
    usage = f"{CLI_CMD} off <plugin> [--cascade]"
    rest = list(sub_args)
    plugin = rest.pop(0) if rest and not rest[0].startswith("-") else ""
    if not plugin:
        exit_usage(usage)
    cascade = False
    while rest:
        cur = rest.pop(0)
        if cur == "--cascade":
            cascade = True
        else:
            exit_usage(usage)
    try:
        plan = engine.plan_off(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    dependents = [u for u in plan if u != plugin]
    if dependents and not cascade:
        print(msg("cli_off_blocked", plugin, ", ".join(dependents)), file=sys.stderr)
        return 1
    if dependents:
        print(msg("cli_plan_off_cascade", ", ".join(dependents)))
    return _report_steps(engine.plugin_off(plugin, cascade=cascade))


def _cmd_add(sub_args: List[str]) -> int:
    """nyxuri add <git-url[#subpath]|local-dir|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable] — install a third-party plugin."""
    usage = f"{CLI_CMD} add <git-url[#subpath]|local-dir|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]"
    rest = list(sub_args)
    source = rest.pop(0) if rest and not rest[0].startswith("-") else ""
    enable = False
    subpath = ""
    ref = ""
    while rest:
        cur = rest.pop(0)
        if cur == "--enable":
            enable = True
        elif cur == "--path":
            subpath = rest.pop(0) if rest else ""
            if not subpath:
                exit_usage(usage)
        elif cur == "--ref":
            ref = rest.pop(0) if rest else ""
            if not ref:
                exit_usage(usage)
        else:
            exit_usage(usage)
    if not source:
        exit_usage(usage)
    if not subpath:
        try:
            resolved = repo_mgr.resolve_install_spec(source)
        except ValueError as exc:
            print(msg("cli_add_refused", source, str(exc)), file=sys.stderr)
            return 2
        if resolved is not None:
            source = resolved["url"]
            subpath = resolved["subpath"]
            ref = ref or resolved["ref"]
    try:
        result = lifecycle.add(source, subpath=subpath, ref=ref)
    except ValueError as exc:
        print(msg("cli_add_refused", source, str(exc)), file=sys.stderr)
        return 2
    print(msg("cli_add_done", result["id"], result["dir"]))
    if enable:
        print(msg("cli_add_enabling", result["id"]))
        return _cmd_on([result["id"]])
    print(msg("cli_add_off_hint" if ask.owns_tty() else "tui_add_off_hint", result["id"]))
    return 0


def _cmd_remove(sub_args: List[str]) -> int:
    """nyxuri remove <plugin> [-y] — uninstall a third-party plugin."""
    usage = f"{CLI_CMD} remove <plugin> [-y]"
    rest = list(sub_args)
    plugin = rest.pop(0) if rest and not rest[0].startswith("-") else ""
    yes = False
    while rest:
        cur = rest.pop(0)
        if cur in ("-y", "--yes"):
            yes = True
        else:
            exit_usage(usage)
    if not plugin:
        exit_usage(usage)
    try:
        lifecycle.require_third_party(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    except ValueError as exc:
        print(msg("cli_remove_official", plugin, str(exc)), file=sys.stderr)
        return 2
    if not yes and sys.stdin.isatty():
        if not prompt_confirm("cli_confirm_remove", "n", destructive=True, args=(plugin,)):
            print(msg("cli_aborted"), file=sys.stderr)
            return 1
    result = lifecycle.remove(plugin)
    if result.get("off_failed"):
        print(msg("cli_remove_off_failed", plugin), file=sys.stderr)
        return 1
    print(msg("cli_remove_done", plugin))
    if result.get("backup"):
        print(msg("cli_remove_backup", result["backup"]))
    return 0


def _state_cell(state: str, width: int) -> str:
    """Plugin state as a width-fixed colored cell."""
    if state == "enabled":
        text, color = state, Colors.BOLD_GREEN
    elif state == "disabled":
        text, color = state, Colors.DIM
    else:
        text, color = "-", Colors.DIM
    return f"{color}{text.ljust(width)}{Colors.RESET}"


def _cmd_list(sub_args: List[str]) -> int:
    """nyxuri list [plugin] [--json] — the whole blueprint, or one plugin in detail."""
    usage = f"{CLI_CMD} list [plugin] [--json]"
    as_json = False
    positional: List[str] = []
    for cur in sub_args:
        if cur == "--json":
            as_json = True
        elif cur.startswith("-"):
            exit_usage(usage)
        else:
            positional.append(cur)
    if len(positional) > 1:
        exit_usage(usage)
    if as_json:
        recs = store.all_plugins()
        tp_sources = lifecycle.describe_sources()
        ids = [positional[0]] if positional else sorted(set(catalog.plugin_ids()) | set(recs))
        if positional and positional[0] not in catalog.plugin_ids() and positional[0] not in recs:
            print(msg("cli_unknown_plugin", positional[0]), file=sys.stderr)
            return 2
        items = []
        for uid in ids:
            rec = recs.get(uid) or {}
            origin = catalog.plugin_origin(uid)
            pdir = catalog.plugin_dir(uid)
            label = uid
            category = ""
            if pdir is not None:
                try:
                    m = catalog.load_plugin(uid)
                    label = m.label or uid
                    category = m.category or ""
                except (KeyError, ValueError, OSError):
                    pass
            items.append({
                "id": uid,
                "origin": origin,
                "state": rec.get("state", ""),
                "form": rec.get("form", ""),
                "label": label,
                "category": category,
                "dir": str(pdir) if pdir is not None else "",
                "source": tp_sources.get(uid),
            })
        print(json.dumps({"plugins": items}, ensure_ascii=False, indent=2))
        return 0
    if positional:
        return _show_plugin_detail(positional[0])
    recs = store.all_plugins()
    ids = sorted(set(catalog.plugin_ids()) | set(recs))
    if not ids:
        print(msg("cli_list_none"))
        return 0
    header = (
        f"  {pad_display(msg('cli_list_col_plugin'), 24)}"
        f"{pad_display(msg('cli_list_col_state'), 12)}"
        f"{msg('cli_list_col_form')}"
    )
    print(f"{Colors.BOLD}{header}{Colors.RESET}")
    for uid in ids:
        rec = recs.get(uid) or {}
        print(f"  {uid:<24}{_state_cell(rec.get('state', ''), 12)}{rec.get('form', '-')}")
    return 0


def _show_plugin_detail(plugin: str) -> int:
    """One plugin: manifest declarations joined with its state record."""
    known = plugin in catalog.plugin_ids()
    if not known and plugin not in store.all_plugins():
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    print(f"{Colors.BOLD}{plugin}{Colors.RESET}")
    declaration = None
    if known:
        try:
            declaration = catalog.load_plugin(plugin)
        except (KeyError, ValueError, OSError) as exc:
            print(f"  {msg('cli_detail_manifest_unreadable', str(exc))}", file=sys.stderr)
    if declaration is not None:
        m = declaration
        if m.label:
            print(f"  {msg('cli_detail_label')}: {m.label}")
        if m.category:
            print(f"  {msg('cli_detail_category')}: {m.category}")
        if m.runtime:
            print(f"  {msg('cli_detail_runtime')}")
        else:
            print(f"  {msg('cli_detail_target')}: {get_env().config_dir / (m.target or plugin)}")
        if m.dependencies:
            print(f"  {msg('cli_detail_dependencies')}: {', '.join(m.dependencies)}")
        pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
        if pkgs:
            print(f"  {msg('cli_detail_packages')}: {', '.join(pkgs)}")
        if m.requires_root or m.system_paths:
            paths = f" ({', '.join(m.system_paths)})" if m.system_paths else ""
            print(f"  {msg('cli_detail_privilege')}: root{paths}")
    rec = store.get_plugin(plugin)
    if rec:
        print(f"  {msg('cli_detail_state')}: {rec.get('state', '-')}")
        print(f"  {msg('cli_detail_form')}: {rec.get('form', '-')}")
        if rec.get("vault"):
            print(f"  {msg('cli_detail_vault')}: {rec['vault']}")
        if rec.get("updated"):
            print(f"  {msg('cli_detail_updated')}: {rec['updated']}")
    else:
        print(f"  {msg('cli_detail_never_switched')}")
    try:
        audit = engine.audit_plugins(plugin)
    except KeyError:
        audit = {}
    if audit.get(plugin):
        print(f"  {msg('cli_detail_audit')}: {audit[plugin]}")
    return 0


def _print_audit(report: dict) -> None:
    """Three-state status table (Synced / Drifted / Ghost)."""
    if not report:
        print(msg("cli_audit_clean"))
        return
    print(msg("cli_audit_header"))
    marks = {
        engine.STATE_SYNCED: (Colors.BOLD_GREEN, "[✓]"),
        engine.STATE_DRIFTED: (Colors.BOLD_YELLOW, "[!]"),
        engine.STATE_GHOST: (Colors.BOLD_RED, "[✗]"),
    }
    for uid in sorted(report):
        color, mark = marks.get(report[uid], (Colors.DIM, "[•]"))
        print(f"  {color}{mark}{Colors.RESET} {uid:<24}{report[uid]}")
    # The three states are verdicts with an action now (#139): drift is a
    # protected user change, a ghost is an adoptable plugin — say so.
    if engine.STATE_DRIFTED in report.values():
        print(msg("cli_audit_drifted_hint" if ask.owns_tty() else "tui_audit_drifted_hint"))
    if engine.STATE_GHOST in report.values():
        print(msg("cli_audit_ghost_hint" if ask.owns_tty() else "tui_audit_ghost_hint"))


def _cmd_doctor(sub_args: List[str]) -> int:
    """nyxuri doctor [plugin] — status check first, system checkup as the annex."""
    if len(sub_args) > 1:
        exit_usage(f"{CLI_CMD} doctor [plugin]")
    plugin = sub_args[0] if sub_args else None
    try:
        report = engine.audit_plugins(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    _print_audit(report)
    if plugin is None:
        run_doctor()
    return 0


def _cmd_install(sub_args: List[str]) -> int:
    mode = sub_args[0] if sub_args else "full"
    if len(sub_args) > 1 or mode not in ("full", "config"):
        exit_usage(f"{CLI_CMD} install [full|config]")
    return 0 if install_configs_workflow(mode) else 1


def _cmd_snapshot(sub_args: List[str]) -> int:
    if sub_args and sub_args[0] == "list":
        if len(sub_args) > 1:
            exit_usage(f"{CLI_CMD} snapshot list")
        list_backups()
        return 0
    if sub_args and sub_args[0] in ("delete", "rm"):
        if len(sub_args) > 2:
            exit_usage(f"{CLI_CMD} snapshot delete [index]")
        target = sub_args[1] if len(sub_args) > 1 else ""
        return 0 if delete_backup(target) else 1
    note = " ".join(sub_args)
    return 0 if backup_configs(note=note, interactive=False) else 1


def _cmd_rollback(sub_args: List[str]) -> int:
    usage = f"{CLI_CMD} rollback [index] [--keep-custom]"
    keep_custom = False
    target = ""
    for arg in sub_args:
        if arg == "--keep-custom":
            keep_custom = True
        elif not target and not arg.startswith("-"):
            target = arg
        else:
            exit_usage(usage)
    return 0 if rollback_configs(target, keep_custom=keep_custom) else 1


def _cmd_uninstall(sub_args: List[str]) -> int:
    target = sub_args[0] if sub_args else ""
    valid = ("", "standard", "restore", "purge", "--all", "all",
             "--safe", "safe", "1", "--restore", "2", "--purge", "3")
    if len(sub_args) > 1 or target not in valid:
        exit_usage(f"{CLI_CMD} uninstall [--all|standard|restore|purge]")
    return 0 if uninstall_nyxuri(target) else 1


def _cmd_deps(sub_args: List[str]) -> int:
    if sub_args and (len(sub_args) > 1 or sub_args[0].lower() != "core"):
        exit_usage(f"{CLI_CMD} deps [core]")
    return 0 if run_dep_menu_loop() else 1


def _cmd_bug(sub_args: List[str]) -> int:
    if sub_args:
        exit_usage(f"{CLI_CMD} bug")
    generate_bug_report()
    return 0


def _cmd_test(sub_args: List[str]) -> int:
    if sub_args:
        exit_usage(f"{CLI_CMD} test")
    return 0 if test_deploy() else 1


def _cmd_use(sub_args: List[str]) -> int:
    """nyxuri use <plugin> [list|<name>|save <name>|edit <name>|delete <name>|slots|slot <axis> <name>]

    The form verb (R0-2): whole-config axis when the value names a variant,
    slot axis via the explicit ``slot`` subaction.
    """
    usage = f"{CLI_CMD} use <plugin> [list|<name>|save <name>|edit <name>|delete <name>|slots|slot <axis> <name>]"
    if len(sub_args) < 2:
        exit_usage(usage)
    app = sub_args[0]
    action = sub_args[1]
    name = sub_args[2] if len(sub_args) > 2 else ""
    if action == "list":
        if len(sub_args) > 2:
            exit_usage(f"{CLI_CMD} use {app} list")
        list_forms(app)
        return 0
    if action == "slots":
        if len(sub_args) > 2:
            exit_usage(f"{CLI_CMD} use {app} slots")
        from nyxuri.deploy.forms import list_slots
        from nyxuri.state.store import get_form_slots
        slots = list_slots(app)
        if not slots:
            print(f"[!] {app} 暂无可用槽位轴")
            return 0
        current_slots = get_form_slots(app)
        print(f"\n── {app} 槽位轴 ──\n")
        for slot, info in slots.items():
            curr = current_slots.get(slot, info.get("default", "default"))
            print(f"  [{slot}] 目标: {info.get('target', '')} (当前: {curr})")
            for var in info.get("variants", []):
                mark = "*" if var == curr else " "
                print(f"    {mark} {var}")
        print()
        return 0
    if action == "slot":
        if len(sub_args) != 4:
            exit_usage(f"{CLI_CMD} use {app} slot <axis> <name>")
        slot = sub_args[2]
        part_name = sub_args[3]
        from nyxuri.deploy.forms import use_form
        if use_form(app, slot, part_name):
            print(f"[✓] 已切换 {app} 槽位 [{slot}]: {part_name}")
            return 0
        else:
            print(f"[✗] 切换 {app} 槽位 [{slot}]: {part_name} 失败")
            return 1
    if action in ("save", "edit", "delete"):
        if not name or len(sub_args) > 3:
            exit_usage(f"{CLI_CMD} use {app} {action} <name>")
        fn = {"save": save_form, "edit": edit_form, "delete": delete_form}[action]
        return 0 if fn(app, name) else 1
    # bare value = switch the whole-config axis
    if len(sub_args) > 2 or not _is_safe_component_arg(action):
        exit_usage(usage)
    return 0 if apply_form(app, action) else 1


def _is_safe_component_arg(value: str) -> bool:
    """Reject option-shaped tokens before they reach the form engine."""
    return not value.startswith("-")


def _cmd_theme(sub_args: List[str]) -> int:
    sub = sub_args[0] if sub_args else "toggle"
    if len(sub_args) > 1 or sub not in ("toggle", "dark", "light", "sync", "status"):
        exit_usage(f"{CLI_CMD} theme [toggle|dark|light|sync|status]")
    from nyxuri.system.theme import status, sync
    if sub == "status":
        return status()
    return sync(sub)


_SHELL_EXPERIMENTAL_NOTE = (
    "[EXPERIMENTAL] Nyxuri Shell is under active development: expect bugs and an "
    "unfinished look. Not recommended for daily use yet."
)


def _install_shell_packages(missing: List[str], *, automatic: bool) -> bool:
    """Install nyxuri-shell packages via repo manager, with AUR fallback when available."""
    from nyxuri.system import pkg

    mgr = pkg.preferred_manager()
    if pkg.install(missing, source="repo", manager=mgr, automatic=automatic):
        return True
    aur_mgr = pkg.aur_helper_usable()
    if aur_mgr and aur_mgr != "pacman":
        return pkg.install(missing, source="aur", manager=aur_mgr, automatic=automatic)
    return False


def _ensure_nyxuri_shell_deps_cli(yes: bool, *, include_optional: bool = False) -> bool:
    """Check and interactively install missing nyxuri-shell packages in CLI mode."""
    from nyxuri.system.shell import missing_nyxuri_shell_packages

    missing = missing_nyxuri_shell_packages(include_optional=True) if include_optional else missing_nyxuri_shell_packages()
    if not missing:
        return True
    line = msg("cli_plan_packages", "nyxuri-shell", ", ".join(missing))
    print(line)
    if not yes and not prompt_confirm("cli_confirm_install", "y", context=[line]):
        print(msg("cli_aborted"), file=sys.stderr)
        return False
    if not _install_shell_packages(missing, automatic=yes):
        print(f"[✗] {text('安装 Nyxuri Shell 依赖失败', 'Failed to install Nyxuri Shell dependencies')}: {' '.join(missing)}", file=sys.stderr)
        return False
    return True


def _cmd_shell(sub_args: List[str]) -> int:
    yes = False
    cleaned_args: List[str] = []
    for arg in sub_args:
        if arg in ("-y", "--yes"):
            yes = True
        else:
            cleaned_args.append(arg)
    sub_args = cleaned_args
    sub = sub_args[0] if sub_args else "status"
    usage = f"{CLI_CMD} shell [get|set <noctalia|nyxuri-shell> [bin_path]|switch [<noctalia|nyxuri-shell> [bin_path]]|restart|deps|status] [-y] [EXPERIMENTAL]"
    from nyxuri.state.store import active_shell, nyxuri_shell_bin
    from nyxuri.system.shell import (normalize_shell_name, probe_running_shell,
                                     probe_nyxuri_shell_runtime, read_shell_log_tail,
                                     resolve_custom_bin, shell_log_path,
                                     hot_switch_shell, restart_shell)
    tui_mode = not ask.owns_tty()
    exp_note = text(
        "[实验性] Nyxuri Shell 仍在积极开发中，界面与功能尚未定型，暂不建议作为主力日常使用。",
        _SHELL_EXPERIMENTAL_NOTE,
    ) if tui_mode else _SHELL_EXPERIMENTAL_NOTE
    if sub == "get":
        if len(sub_args) > 1:
            exit_usage(usage)
        print(active_shell())
        return 0
    elif sub == "status":
        if len(sub_args) > 1:
            exit_usage(usage)
        current = active_shell()
        cbin = nyxuri_shell_bin()
        if current == "nyxuri-shell":
            print(exp_note)
        effective_bin = resolve_custom_bin(cbin)
        running_name, running_pid = probe_running_shell()
        runtime = probe_nyxuri_shell_runtime(running_pid) if running_name == "nyxuri-shell" and running_pid else None
        if tui_mode:
            print(text(f"当前外壳: {current}", f"Active Shell: {current}"))
            run_desc = (f"PID {running_pid}" if running_pid else text("未运行", "not running"))
            print(text(f"运行实例: {running_name} ({run_desc})", f"Running Instance: {running_name} ({run_desc})"))
            if current in ("nyxuri-shell", "custom") or cbin:
                print(text(f"Nyxuri Shell 程序: {cbin or effective_bin or '<未设置>'}",
                           f"Nyxuri Shell Binary: {cbin or effective_bin or '<unset>'}"))
                if effective_bin and os.path.isfile(effective_bin) and os.access(effective_bin, os.X_OK):
                    print(text("Nyxuri Shell 状态: 就绪", "Nyxuri Shell Status: Ready"))
                else:
                    print(text("Nyxuri Shell 状态: 不可执行（将回退到 Noctalia）",
                               "Nyxuri Shell Status: Not executable (will fallback to Noctalia)"))
            if runtime:
                stage = runtime.get("stage", "unknown")
                print(text(f"启动阶段: {stage}", f"Startup Stage: {stage}"))
                failure_reason = str(runtime.get("failure_reason") or "").strip()
                if failure_reason:
                    print(text(f"启动失败原因: {failure_reason}", f"Failure Reason: {failure_reason}"))
                units = runtime.get("units") or {}
                if "loaded" in units and "declared" in units:
                    print(text(f"已装载单元: {units['loaded']}/{units['declared']}",
                               f"Loaded Units: {units['loaded']}/{units['declared']}"))
                tripped = runtime.get("tripped_units") or []
                if tripped:
                    summary = ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped)
                    print(text(f"熔断单元: {summary}", f"Tripped Units: {summary}"))
            elif current in ("nyxuri-shell", "custom") and running_name == "none":
                tail = read_shell_log_tail("nyxuri-shell", max_lines=3)
                if tail:
                    print(text(f"最近会话日志 ({shell_log_path('nyxuri-shell')}): {tail[-1]}",
                               f"Last Session Log ({shell_log_path('nyxuri-shell')}): {tail[-1]}"))
        else:
            print(f"Active Shell: {current}")
            print(f"Running Instance: {running_name}" + (f" (PID: {running_pid})" if running_pid else " (not running)"))
            if current in ("nyxuri-shell", "custom") or cbin:
                print(f"Nyxuri Shell Binary: {cbin or effective_bin or '<unset>'}")
                if effective_bin and os.path.isfile(effective_bin) and os.access(effective_bin, os.X_OK):
                    print("Nyxuri Shell Status: Ready")
                else:
                    print("Nyxuri Shell Status: Not executable (will fallback to Noctalia)")
            if runtime:
                print(f"Startup Stage: {runtime.get('stage', 'unknown')}")
                failure_reason = str(runtime.get("failure_reason") or "").strip()
                if failure_reason:
                    print(f"Failure Reason: {failure_reason}")
                units = runtime.get("units") or {}
                if "loaded" in units and "declared" in units:
                    print(f"Loaded Units: {units['loaded']}/{units['declared']}")
                tripped = runtime.get("tripped_units") or []
                if tripped:
                    summary = ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped)
                    print(f"Tripped Units: {summary}")
            elif current in ("nyxuri-shell", "custom") and running_name == "none":
                tail = read_shell_log_tail("nyxuri-shell", max_lines=3)
                if tail:
                    print(f"Last Session Log ({shell_log_path('nyxuri-shell')}): {tail[-1]}")
        return 0
    elif sub == "deps":
        if len(sub_args) > 1:
            exit_usage(usage)
        from nyxuri.system.shell import missing_nyxuri_shell_packages
        if not missing_nyxuri_shell_packages(include_optional=True):
            print(f"[✓] {text('Nyxuri Shell 运行依赖已全部安装', 'Nyxuri Shell runtime dependencies are already installed')}")
            return 0
        return 0 if _ensure_nyxuri_shell_deps_cli(yes, include_optional=True) else 1
    elif sub == "restart":
        if len(sub_args) > 1:
            exit_usage(usage)
        running_name, _ = probe_running_shell()
        if running_name == "nyxuri-shell":
            print(exp_note)
        if not tui_mode and (running_name == "nyxuri-shell" or active_shell() == "nyxuri-shell"):
            if not _ensure_nyxuri_shell_deps_cli(yes):
                return 1
        success, message = restart_shell()
        if success:
            print(f"[✓] {message}")
            return 0
        print(f"[✗] {message}", file=sys.stderr)
        return 1
    elif sub in ("set", "switch"):
        if sub == "switch" and len(sub_args) == 1:
            current = active_shell()
            target = "noctalia" if current in ("nyxuri-shell", "custom") else "nyxuri-shell"
            bin_path = None
        else:
            if len(sub_args) < 2 or len(sub_args) > 3:
                exit_usage(usage)
            raw_target = sub_args[1].lower()
            target = normalize_shell_name(raw_target)
            if target not in ("noctalia", "nyxuri-shell"):
                exit_usage(usage)
            bin_path = sub_args[2] if len(sub_args) > 2 else None

        if target == "nyxuri-shell":
            print(exp_note)
            if not tui_mode and not _ensure_nyxuri_shell_deps_cli(yes):
                return 1

        success, message = hot_switch_shell(target, bin_path)
        if success:
            if tui_mode:
                print(text(f"已切换外壳到: {target}", f"Shell set to: {target}") + (f" ({bin_path})" if bin_path else ""))
            else:
                action_verb = "switched" if sub == "switch" else "set"
                print(f"Shell {action_verb} to: {target}" + (f" ({bin_path})" if bin_path else ""))
            print(f"[✓] {message}")
            return 0
        else:
            print(f"[✗] {message}", file=sys.stderr)
            return 1
    else:
        exit_usage(usage)


def _cmd_update_plugin(sub_args: List[str]) -> int:
    """nyxuri update <plugin> [-y] — third-party plugin update (参数分派)."""
    usage = f"{CLI_CMD} update <plugin> [-y]"
    rest = list(sub_args)
    plugin = rest.pop(0) if rest and not rest[0].startswith("-") else ""
    yes = False
    while rest:
        cur = rest.pop(0)
        if cur in ("-y", "--yes"):
            yes = True
        else:
            exit_usage(usage)
    if not plugin:
        exit_usage(usage)
    try:
        preview = lifecycle.update(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    except ValueError as exc:
        print(msg("cli_update_refused", plugin, str(exc)), file=sys.stderr)
        return 1
    print(msg("cli_update_preview", plugin, preview["ref"]))
    diff = preview.get("diff") or ""
    if diff:
        print(diff)
    else:
        print(msg("cli_update_no_diff"))
        return 0
    if not yes and sys.stdin.isatty():
        ctx = [msg("cli_update_preview", plugin, preview["ref"]), *diff.splitlines()]
        if not prompt_confirm("cli_confirm_update", "y", context=ctx):
            print(msg("cli_aborted"), file=sys.stderr)
            return 1
    try:
        applied = lifecycle.update_apply(plugin, preview)
    except ValueError as exc:
        print(msg("cli_update_refused", plugin, str(exc)), file=sys.stderr)
        return 1
    print(msg("cli_update_done", plugin))
    if applied.get("redeployed"):
        print(msg("cli_update_redeployed", plugin))
    else:
        print(msg("cli_update_disabled_hint" if ask.owns_tty() else "tui_update_disabled_hint", plugin))
    return 0


def _cmd_repo(sub_args: List[str]) -> int:
    """nyxuri repo <list|add|edit|remove|enable|disable|refresh|browse> — manage plugin repositories."""
    usage = (
        f"{CLI_CMD} repo <list [--json] | "
        "add <slug> [<git-url|local-dir>] [--name <label>] [--ref <branch>] [--disabled] | "
        "edit <slug> [--name <label>] [--url <url>] [--ref <branch>] | "
        "remove <slug> | enable <slug> | disable <slug> | "
        "refresh [slug] [--force] [--json] | "
        "browse [query] [--repo <slug>] [--refresh] [--force] [--json]>"
    )
    if not sub_args:
        exit_usage(usage)
    sub = sub_args[0].lower()
    rest = list(sub_args[1:])

    if sub == "list":
        as_json = False
        for cur in rest:
            if cur == "--json":
                as_json = True
            else:
                exit_usage(f"{CLI_CMD} repo list [--json]")
        items = repo_mgr.list_repos(include_disabled=True)
        if as_json:
            print(json.dumps({
                "repos": items,
                "official_available": repo_mgr.official_repo_available(),
            }, ensure_ascii=False, indent=2))
            return 0
        if not items:
            print(msg("cli_repo_none"))
            return 0
        for r in items:
            state = msg("cli_repo_state_enabled") if r["enabled"] else msg("cli_repo_state_disabled")
            tag = f" [{msg('cli_repo_official_badge')}]" if r["official"] else ""
            ref = f" ({r['ref']})" if r.get("ref") else ""
            cached = f" · {r['plugin_count']} plugins" if r["cached"] else ""
            print(f"  {r['slug']:<16} {state:<10} {r['kind']:<5} {r['url']}{ref}{tag}{cached}")
        return 0

    if sub == "add":
        add_usage = f"{CLI_CMD} repo add <slug> [<git-url|local-dir>] [--name <label>] [--ref <branch>] [--disabled]"
        slug = rest.pop(0) if rest and not rest[0].startswith("-") else ""
        url = rest.pop(0) if rest and not rest[0].startswith("-") else ""
        name = ""
        ref = ""
        enabled = True
        while rest:
            cur = rest.pop(0)
            if cur == "--name":
                name = rest.pop(0) if rest else ""
                if not name:
                    exit_usage(add_usage)
            elif cur == "--ref":
                ref = rest.pop(0) if rest else ""
                if not ref:
                    exit_usage(add_usage)
            elif cur == "--disabled":
                enabled = False
            else:
                exit_usage(add_usage)
        if not slug:
            exit_usage(add_usage)
        try:
            rec = repo_mgr.add_repo(slug, url, name=name, ref=ref, enabled=enabled)
        except ValueError as exc:
            print(msg("cli_repo_error", str(exc)), file=sys.stderr)
            return 2
        print(msg("cli_repo_added", rec["slug"], rec["url"]))
        return 0

    if sub == "edit":
        edit_usage = f"{CLI_CMD} repo edit <slug> [--name <label>] [--url <url>] [--ref <branch>]"
        slug = rest.pop(0) if rest and not rest[0].startswith("-") else ""
        name = None
        url = None
        ref = None
        while rest:
            cur = rest.pop(0)
            if cur == "--name":
                if not rest:
                    exit_usage(edit_usage)
                name = rest.pop(0)
            elif cur == "--url":
                if not rest:
                    exit_usage(edit_usage)
                url = rest.pop(0)
            elif cur == "--ref":
                if not rest:
                    exit_usage(edit_usage)
                ref = rest.pop(0)
            else:
                exit_usage(edit_usage)
        if not slug or (name is None and url is None and ref is None):
            exit_usage(edit_usage)
        try:
            rec = repo_mgr.edit_repo(slug, name=name, url=url, ref=ref)
        except KeyError:
            print(msg("cli_repo_unknown", slug), file=sys.stderr)
            return 2
        except ValueError as exc:
            print(msg("cli_repo_error", str(exc)), file=sys.stderr)
            return 2
        print(msg("cli_repo_updated", rec["slug"]))
        return 0

    if sub == "remove":
        if len(rest) != 1 or rest[0].startswith("-"):
            exit_usage(f"{CLI_CMD} repo remove <slug>")
        slug = rest[0]
        try:
            repo_mgr.remove_repo(slug)
        except KeyError:
            print(msg("cli_repo_unknown", slug), file=sys.stderr)
            return 2
        print(msg("cli_repo_removed", slug))
        return 0

    if sub in ("enable", "disable"):
        if len(rest) != 1 or rest[0].startswith("-"):
            exit_usage(f"{CLI_CMD} repo {sub} <slug>")
        slug = rest[0]
        enabled = sub == "enable"
        try:
            repo_mgr.set_repo_enabled(slug, enabled)
        except KeyError:
            print(msg("cli_repo_unknown", slug), file=sys.stderr)
            return 2
        print(msg("cli_repo_enabled" if enabled else "cli_repo_disabled", slug))
        return 0

    if sub == "refresh":
        ref_usage = f"{CLI_CMD} repo refresh [slug] [--force] [--json]"
        slug = ""
        force = False
        as_json = False
        while rest:
            cur = rest.pop(0)
            if cur == "--force":
                force = True
            elif cur == "--json":
                as_json = True
            elif not cur.startswith("-") and not slug:
                slug = cur
            else:
                exit_usage(ref_usage)
        if slug:
            try:
                results = [repo_mgr.refresh_repo(slug, force=force)]
            except KeyError:
                print(msg("cli_repo_unknown", slug), file=sys.stderr)
                return 2
            except (ValueError, OSError) as exc:
                results = [{"slug": slug, "ok": False, "error": str(exc)}]
        else:
            results = repo_mgr.refresh_all(force=force)
        ok = all(r.get("ok") for r in results)
        if as_json:
            print(json.dumps({"results": results}, ensure_ascii=False, indent=2))
            return 0 if ok else 1
        if not results:
            print(msg("cli_repo_none_enabled"))
            return 0
        for r in results:
            if r.get("ok"):
                if r.get("skipped"):
                    print(msg("cli_repo_refresh_fresh", r["slug"]))
                else:
                    print(msg("cli_repo_refresh_done", r["slug"]))
            else:
                print(msg("cli_repo_refresh_failed", r["slug"], r.get("error", "")), file=sys.stderr)
        return 0 if ok else 1

    if sub == "browse":
        br_usage = f"{CLI_CMD} repo browse [query] [--repo <slug>] [--refresh] [--force] [--json]"
        query = ""
        repo_slug = ""
        do_refresh = False
        force = False
        as_json = False
        while rest:
            cur = rest.pop(0)
            if cur == "--repo":
                repo_slug = rest.pop(0) if rest else ""
                if not repo_slug:
                    exit_usage(br_usage)
            elif cur == "--refresh":
                do_refresh = True
            elif cur == "--force":
                force = True
            elif cur == "--json":
                as_json = True
            elif not cur.startswith("-") and not query:
                query = cur
            else:
                exit_usage(br_usage)
        try:
            payload = repo_mgr.browse_catalog(
                repo_slug=repo_slug, query=query, refresh=do_refresh, force=force
            )
        except KeyError:
            print(msg("cli_repo_unknown", repo_slug), file=sys.stderr)
            return 2
        if as_json:
            print(json.dumps(payload, ensure_ascii=False, indent=2))
            return 0
        for err in payload.get("errors") or []:
            print(msg("cli_repo_refresh_failed", err["slug"], err["error"]), file=sys.stderr)
        entries = payload.get("entries") or []
        if not entries:
            print(msg("cli_repo_browse_empty"))
            return 0
        for e in entries:
            mark = "[✓]" if e.get("installed") else ("[!]" if not e.get("compatible", True) else "[ ]")
            ver = f" v{e['version']}" if e.get("version") else ""
            sub_info = f" ({e['repo_slug']}{'/' + e['subpath'] if e.get('subpath') else ''})"
            print(f"  {mark} {e['id']}{ver}{sub_info} — {e.get('name', e['id'])}")
        return 0

    exit_usage(usage)


def _cmd_update_check(sub_args: List[str]) -> int:
    """nyxuri update --check [plugin] [--json] — non-mutating update check."""
    usage = f"{CLI_CMD} update --check [<plugin>] [--json]"
    plugin = ""
    as_json = False
    for cur in sub_args:
        if cur == "--check":
            continue
        elif cur == "--json":
            as_json = True
        elif not cur.startswith("-") and not plugin:
            plugin = cur
        else:
            exit_usage(usage)
    try:
        results = lifecycle.check_updates(plugin)
    except KeyError:
        print(msg("cli_unknown_plugin", plugin), file=sys.stderr)
        return 2
    except ValueError as exc:
        print(msg("cli_update_refused", plugin, str(exc)), file=sys.stderr)
        return 1
    if as_json:
        print(json.dumps({"updates": results}, ensure_ascii=False, indent=2))
        return 0
    if not results:
        print(msg("cli_update_none_third_party"))
        return 0
    for r in results:
        if r.get("error"):
            print(f"  [!] {r['id']}: {r['error']}", file=sys.stderr)
        elif r.get("local_only"):
            print(f"  [-] {r['id']}: {msg('cli_update_local_only')}")
        elif r.get("has_update"):
            old_c = (r.get("old_commit") or "")[:7]
            new_c = (r.get("new_commit") or "")[:7]
            span = f"{old_c}..{new_c}" if old_c and new_c else f"{len(r.get('diff_files') or [])} files"
            print(f"  [↑] {r['id']}: {msg('cli_update_available', span)}")
        else:
            print(f"  [✓] {r['id']}: {msg('cli_update_no_diff')}")
    return 0


def _cmd_update_all(sub_args: List[str]) -> int:
    """nyxuri update --all [-y] [--json] — update all git-managed third-party plugins."""
    usage = f"{CLI_CMD} update --all [-y] [--json]"
    yes = False
    as_json = False
    for cur in sub_args:
        if cur == "--all":
            continue
        elif cur in ("-y", "--yes"):
            yes = True
        elif cur == "--json":
            as_json = True
        else:
            exit_usage(usage)
    if not yes and not as_json and sys.stdin.isatty():
        if not prompt_confirm("cli_confirm_update_all", "y"):
            print(msg("cli_aborted"), file=sys.stderr)
            return 1
    results = lifecycle.update_all()
    has_err = any(r.get("status") == "error" for r in results)
    if as_json:
        print(json.dumps({"results": results}, ensure_ascii=False, indent=2))
        return 1 if has_err else 0
    if not results:
        print(msg("cli_update_none_third_party"))
        return 0
    for r in results:
        st = r.get("status")
        if st == "updated":
            print(f"  [✓] {r['id']}: {msg('cli_update_done', r['id'])}")
        elif st == "up-to-date":
            print(f"  [=] {r['id']}: {msg('cli_update_no_diff')}")
        elif st == "skipped":
            print(f"  [-] {r['id']}: {msg('cli_update_local_only')}")
        else:
            print(f"  [✗] {r['id']}: {r.get('error', '')}", file=sys.stderr)
    return 1 if has_err else 0


def _cmd_update(sub_args: List[str]) -> int:
    if "--check" in sub_args:
        return _cmd_update_check(sub_args)
    if "--all" in sub_args:
        return _cmd_update_all(sub_args)
    # 参数分派（S1-0 裁决）: a positional token that names a REGISTERED
    # plugin routes to the third-party lifecycle; anything else (bare
    # flags, --to values, unknown tokens) keeps the engine self-update
    # untouched. `update --to kitty` stays an engine checkout.
    skip_next = False
    for cur in sub_args:
        if skip_next:
            skip_next = False
            continue
        if cur == "--to":
            skip_next = True
            continue
        if not cur.startswith("-") and catalog.plugin_dir(cur) is not None:
            return _cmd_update_plugin(sub_args)
    usage = f"{CLI_CMD} update [--force|--no-deploy] [--to <tag|commit>]"
    flag = ""
    to_ref = ""
    it = iter(sub_args)
    for cur in it:
        if cur == "--to":
            to_ref = next(it, "")
            if not to_ref or to_ref.startswith("-"):
                exit_usage(usage)
        elif cur in ("--force", "--deploy", "--no-deploy"):
            if flag:
                exit_usage(usage)
            flag = cur
        else:
            exit_usage(usage)
    env = get_env()
    check_path_occlusion()
    if to_ref:
        update_result = safe_git_checkout_ref(env.repo_dir, to_ref)
    else:
        update_result = safe_git_pull(env.repo_dir)
    if update_result is True:
        head = subprocess.run(
            ["git", "rev-parse", "HEAD"], cwd=env.repo_dir,
            capture_output=True, text=True, check=False,
        )
        if head.returncode == 0 and head.stdout.strip():
            from nyxuri.state.store import update_state
            update_state(last_update_head=head.stdout.strip())
        # KM5: the linear migrations module was liquidated — state.json is the
        # only truth and the nyxniri-era tombstones are years past their sweep.
        # Hand the deploy over to a fresh process so it runs on the updated
        # engine code instead of the modules loaded before the pull.
        if not exec_cli(env, **{PENDING_UPGRADE_ENV: flag}):
            return 1
    if update_result is False:
        print(msg("updating_failed"), file=sys.stderr)
        return 1
    return 0


def _cmd_clean(sub_args: List[str]) -> int:
    from nyxuri.system.clean import main as clean
    return clean(sub_args)


def _cmd_pkg(sub_args: List[str]) -> int:
    from nyxuri.system.pkg import main as packages
    return packages(sub_args)


def _cmd_help(sub_args: List[str]) -> int:
    if sub_args:
        exit_usage(f"{CLI_CMD} help")
    print_help()
    return 0


COMMANDS = {
    "on":        (_cmd_on,        f"{CLI_CMD} on <plugin> [--form <name>]"),
    "enable":    (_cmd_on,        f"{CLI_CMD} on <plugin> [--form <name>]"),
    "off":       (_cmd_off,       f"{CLI_CMD} off <plugin> [--cascade]"),
    "disable":   (_cmd_off,       f"{CLI_CMD} off <plugin> [--cascade]"),
    "use":       (_cmd_use,       f"{CLI_CMD} use <plugin> [list|<name>|save <name>|edit <name>|delete <name>|slots|slot <axis> <name>]"),
    "add":       (_cmd_add,       f"{CLI_CMD} add <git-url[#subpath]|local-dir|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]"),
    "remove":    (_cmd_remove,    f"{CLI_CMD} remove <plugin> [-y]"),
    "repo":      (_cmd_repo,      f"{CLI_CMD} repo <list|add|edit|remove|enable|disable|refresh|browse>"),
    "list":      (_cmd_list,      f"{CLI_CMD} list [plugin] [--json]"),
    "pkg":       (_cmd_pkg,       f"{CLI_CMD} pkg <install|upgrade|remove|search|info|installed>"),
    "clean":     (_cmd_clean,     f"{CLI_CMD} clean [-n] [--only <tasks>]"),
    "install":   (_cmd_install,   f"{CLI_CMD} install [full|config]"),
    "snapshot":  (_cmd_snapshot,  f"{CLI_CMD} snapshot [note|list|delete [index]]"),
    "rollback":  (_cmd_rollback,  f"{CLI_CMD} rollback [index] [--keep-custom]"),
    "uninstall": (_cmd_uninstall, f"{CLI_CMD} uninstall [--all|standard|restore|purge]"),
    "doctor":    (_cmd_doctor,    f"{CLI_CMD} doctor [plugin]"),
    "deps":      (_cmd_deps,      f"{CLI_CMD} deps [core]"),
    "bug":       (_cmd_bug,       f"{CLI_CMD} bug"),
    "test":      (_cmd_test,      f"{CLI_CMD} test"),
    "theme":     (_cmd_theme,     f"{CLI_CMD} theme [toggle|dark|light|sync|status]"),
    "shell":     (_cmd_shell,     f"{CLI_CMD} shell [get|set <noctalia|nyxuri-shell> [bin_path]|switch [<noctalia|nyxuri-shell> [bin_path]]|restart|status] [EXPERIMENTAL]"),
    "update":    (_cmd_update,    f"{CLI_CMD} update [<plugin> [-y] | --check [<plugin>] | --all [-y] | --force|--no-deploy] [--to <tag|commit>]"),
    "help":      (_cmd_help,      f"{CLI_CMD} help"),
}


def main() -> None:
    """Main CLI entrypoint."""
    if os.geteuid() == 0 or os.getuid() == 0:
        print(msg("err_root_denied"), file=sys.stderr)
        sys.exit(1)

    # These tools own no deployment state; fzf probes, clean previews, and
    # read-only JSON queries stay lock-free so Shell UI queries never collide
    # with concurrent mutations.
    args = sys.argv[1:]
    readonly_query = bool(args) and (
        args[0] in ("pkg", "clean")
        or (args[0] == "list" and "--json" in args[1:])
        or (args[0] == "update" and "--check" in args[1:])
        or (
            args[0] == "repo"
            and len(args) >= 2
            and args[1] in ("list", "browse")
            and "--refresh" not in args[2:]
        )
    )
    if readonly_query:
        sys.exit(COMMANDS[args[0]][0](args[1:]))

    acquire_lock()
    init_logger()
    get_env()
    try:
        from nyxuri.deploy.atomic import recover_interrupted_swaps

        recover_interrupted_swaps()
    except Exception:
        pass
    # The event delivery is the outer layer's job (plugin-model.md §6): wire
    # the Shell bridge once so every verb (CLI, TUI, installer menus) that
    # lands a plugin update notifies the running shell over its own IPC.
    bridge.wire()
    ensure_nyxuri_symlink()

    # Post-update handoff: a previous run pulled new code and re-execed into
    # us, so the deploy offer runs on the updated engine instead of the stale
    # modules the old process had loaded before the pull.
    pending_flag = os.environ.pop(PENDING_UPGRADE_ENV, None)
    pending_from_menu = os.environ.pop(PENDING_UPGRADE_MENU_ENV, None)

    args = sys.argv[1:]
    if args:
        cmd = args[0].lower()
        sub_args = args[1:]

        entry = COMMANDS.get(cmd)
        if entry:
            sys.exit(entry[0](sub_args))

        print(msg("err_unknown_command", args[0]), file=sys.stderr)
        print_help(file=sys.stderr)
        sys.exit(2)

    if pending_flag is not None:
        deploy_ok = offer_overwrite_upgrade(pending_flag)
        check_new_deps_post_update()
        print(msg("updating_done"))
        if not sys.stdin.isatty():
            sys.exit(0 if deploy_ok else 1)
        if not pending_from_menu:
            sys.exit(0 if deploy_ok else 1)

    # Interactive flow
    if not sys.stdin.isatty():
        sys.exit(0 if install_configs_workflow("full") else 1)
    sys.exit(_launch_tui())


def _launch_tui() -> int:
    """T2 M3 handoff: bare `nyxuri` IS the Textual panel. python-textual is a
    soft dependency — when missing, ask once and install it through the pkg
    machinery, then enter the panel in place; a decline or failed install
    falls back to the line-mode verbs (the old full-screen menus stay retired)."""
    from nyxuri.tui import ensure_textual

    try:
        ensure_textual()
    except ImportError:
        if not _bootstrap_textual(ensure_textual):
            print(msg("tui_textual_fallback"))
            print_help()
            return 1
    from nyxuri.tui import main as tui_main

    return tui_main()


def _bootstrap_textual(ensure_textual) -> bool:
    """One-shot offer to install python-textual; True only once it imports."""
    from nyxuri.system.ask import prompt_confirm

    if not prompt_confirm("tui_textual_install_prompt", "y"):
        return False
    from nyxuri.system.pkg import install

    print(msg("tui_textual_installing"))
    if not install(["python-textual"]):
        print(msg("tui_textual_install_failed"))
        return False
    try:
        ensure_textual()
    except ImportError:
        print(msg("tui_textual_install_failed"))
        return False
    return True


if __name__ == "__main__":
    main()
