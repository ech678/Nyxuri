
import datetime
import json
import sys
from pathlib import Path

from nyxuri.system.env import (
    CLI_CMD,
    PROJECT_NAME,
    get_env,
    get_pics_dir,
    log_msg,
    copy_path,
    remove_path,
    is_nyxuri_cli_symlink,
    clear_nyxuri_cli_symlink_marker,
)
from nyxuri.system.fs import unlink_path
from nyxuri.system.i18n import msg
from nyxuri.system.steps import steps_succeeded
from nyxuri.system import ask
from nyxuri.system.ask import CheckboxEntry, CheckboxList, prompt_confirm
from nyxuri.system.ask import drain as drain_stdin
from nyxuri.host.backup import get_all_backups
from nyxuri.state import store
from nyxuri.deploy import catalog, engine
from nyxuri.deploy.deploy import config_item_dest, discover_config_items


def _rm_report(path: Path) -> None:
    """Remove a path and print a result line ([✓] removed / [!] skipped)."""
    if path.is_symlink() or path.exists():
        remove_path(path)
        print(msg("uninstall_removed", str(path)))
    else:
        print(msg("uninstall_skipped", str(path)))


def _build_uninstall_entries(items: list[str], enabled_hooked: list[str]) -> list[CheckboxEntry]:
    entries = [
        CheckboxEntry(key="__sep_user__", label=msg("uninstall_group_user"), is_separator=True),
        CheckboxEntry(key="configs", label=msg("uninstall_item_configs", len(items)), checked=True),
        CheckboxEntry(key="nyx_dir", label=msg("uninstall_item_nyx_dir"), checked=False),
        CheckboxEntry(key="archives", label=msg("uninstall_item_archives"), checked=False),
        CheckboxEntry(key="wallpapers", label=msg("uninstall_item_wallpapers", get_pics_dir()), checked=False),
        CheckboxEntry(key="__sep_self__", label=msg("uninstall_group_self"), is_separator=True),
        CheckboxEntry(key="cli", label=msg("uninstall_item_cli"), checked=True),
        CheckboxEntry(key="state", label=msg("uninstall_item_state"), checked=False),
        CheckboxEntry(key="cache", label=msg("uninstall_item_cache"), checked=False),
    ]
    plugin_entries = [
        CheckboxEntry(key=f"plugin:{uid}", label=msg("uninstall_item_plugin", uid), checked=True)
        for uid in enabled_hooked
    ]
    if plugin_entries:
        entries.append(CheckboxEntry(key="__sep_mod__", label=msg("uninstall_group_plugins"), is_separator=True))
        entries.extend(plugin_entries)
    return entries


def _resolve_uninstall_selection(mode: str, entries: list[CheckboxEntry]) -> tuple[set[str], bool] | None:
    all_keys = [e.key for e in entries if not e.is_separator]
    default_keys = [e.key for e in entries if not e.is_separator and e.checked]
    if mode == "all":
        if ask.interactive():
            print(msg("purge_warning"))
            if not prompt_confirm("purge_prompt", "n", destructive=True, context=[msg("purge_warning")]):
                print(msg("purge_cancelled"))
                return None
            print(msg("purge_start"))
        return set(all_keys), False
    if not sys.stdin.isatty():
        return set(default_keys), True
    chosen = CheckboxList("uninstall_title", entries).run()
    if chosen is None:
        print(msg("log_uninstall_cancelled"))
        return None
    return set(chosen), True


def _uninstall_configs(env: object, items: list[str], archive_configs: bool) -> None:
    archive_dir = None
    if archive_configs:
        timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        base_name = f"{PROJECT_NAME}_archive_{timestamp}"
        archive_dir = env.config_dir / base_name  # type: ignore[attr-defined]
        suffix = 1
        while True:
            try:
                archive_dir.mkdir(parents=True, exist_ok=False)
                break
            except FileExistsError:
                archive_dir = env.config_dir / f"{base_name}_{suffix}"  # type: ignore[attr-defined]
                suffix += 1
    for item in items:
        p = config_item_dest(item)
        if not (p.exists() or p.is_symlink()):
            continue
        if store.get_plugin(item) is None and archive_dir is None:
            print(msg("uninstall_skip_unmanaged", item))
            continue
        if archive_dir is not None:
            copy_path(p, archive_dir / item)
        remove_path(p)
        print(msg("log_remove_item", item))
    if archive_dir is not None:
        print(msg("uninstall_archived", str(archive_dir)))


def _uninstall_wallpapers() -> None:
    wp_dir = get_pics_dir() / "Wallpapers"
    removed = False
    marker = wp_dir / ".nyxuri-managed.json"
    if marker.exists():
        try:
            names = json.loads(marker.read_text(encoding="utf-8"))
            if isinstance(names, list):
                for name in names:
                    if isinstance(name, str) and name not in ("", ".", ".."):
                        target = wp_dir / name
                        if target.parent == wp_dir and (target.exists() or target.is_symlink()):
                            remove_path(target)
                            removed = True
            unlink_path(marker, missing_ok=True)
        except (OSError, ValueError, TypeError):
            pass
    print(msg("uninstall_removed" if removed else "uninstall_skipped", str(wp_dir)))


def _uninstall_cli_bins(env: object) -> None:
    target_bin = env.home / ".local/bin" / CLI_CMD  # type: ignore[attr-defined]
    if is_nyxuri_cli_symlink(target_bin):
        unlink_path(target_bin, missing_ok=True)
        clear_nyxuri_cli_symlink_marker()
        print(msg("uninstall_removed", str(target_bin)))
    else:
        print(msg("uninstall_skipped", str(target_bin)))
    shell_bin = env.home / ".local/bin" / "nyxuri-shell"  # type: ignore[attr-defined]
    if shell_bin.is_symlink():
        try:
            resolved = str(shell_bin.resolve(strict=False))
        except (OSError, ValueError):
            resolved = ""
        if resolved.endswith("/shell/nyxuri-shell"):
            unlink_path(shell_bin, missing_ok=True)
            print(msg("uninstall_removed", str(shell_bin)))


def _disable_hook_plugins(enabled_hooked: list[str], selected: set[str]) -> bool:
    need_sudo = False
    for uid in enabled_hooked:
        if f"plugin:{uid}" in selected:
            try:
                m = catalog.load_plugin(uid)
                if m.requires_root or m.system_paths:
                    need_sudo = True
            except (OSError, ValueError, KeyError, TypeError):
                pass
    if need_sudo and not ask.ensure_sudo():
        print(msg("err_sudo_aborted"))
        return False
    for uid in enabled_hooked:
        if f"plugin:{uid}" not in selected:
            continue
        try:
            steps = engine.plugin_off(uid, cascade=True)
            if steps and not steps_succeeded(steps):
                log_msg("WARN", f"plugin off reported failure: {uid}")
                print(msg("uninstall_failed", uid))
                return False
            print(msg("uninstall_module_done", uid))
        except (OSError, ValueError, RuntimeError) as e:
            log_msg("WARN", f"plugin off failed for {uid}: {e}")
            print(msg("uninstall_failed", uid))
            return False
    return True


def uninstall_nyxuri(
    mode: str = "",
    *,
    selected_override: tuple[set[str], bool] | None = None,
) -> bool:
    env = get_env()
    items = discover_config_items()
    if mode in ("all", "--all"):
        mode = "all"
    elif mode != "":
        print(msg("err_invalid_args", f"{CLI_CMD} uninstall [--all]"), file=sys.stderr)
        return False
    enabled_hooked: list[str] = []
    for uid in catalog.plugin_ids():
        if (store.get_plugin(uid) or {}).get("state") != "enabled":
            continue
        try:
            m = catalog.load_plugin(uid)
        except (OSError, ValueError, KeyError, TypeError):
            continue
        if m.post_install or m.post_remove:
            enabled_hooked.append(uid)
    selection = (
        selected_override
        if selected_override is not None
        else _resolve_uninstall_selection(mode, _build_uninstall_entries(items, enabled_hooked))
    )
    if selection is None:
        return False
    selected, archive_configs = selection
    existing_archives = sorted(env.config_dir.glob(f"{PROJECT_NAME}_archive_*"))
    drain_stdin()
    if not _disable_hook_plugins(enabled_hooked, selected):
        return False
    if "configs" in selected:
        _uninstall_configs(env, items, archive_configs)
    if "nyx_dir" in selected:
        for backup in get_all_backups():
            remove_path(backup)
        _rm_report(env.nyx_dir)
    if "archives" in selected:
        for p in existing_archives:
            _rm_report(p)
    if "wallpapers" in selected:
        _uninstall_wallpapers()
    if "cli" in selected:
        _uninstall_cli_bins(env)
    if "state" in selected:
        _rm_report(env.state_dir)
    if "cache" in selected:
        _rm_report(env.cache_dir)
    if env.run_mode == "system":
        print(msg("uninstall_system_hint"))
    print(msg("uninstall_done"))
    log_msg("INFO", f"Uninstall completed (selected: {sorted(selected)})")
    return True
