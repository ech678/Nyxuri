"""Deploy orchestrator — config discovery, atomic-deploy phase, completion
screen, fisher uninstall, and the deploy/test entry points.

Coordinates the deploy/ siblings: atomic (swap+preserve), templates (render),
assets (wallpapers), manifest (app discovery), forms
(active variant). The host layer injects post-install services through the
``post_install`` hook; modules/state/deps are lazy-imported to avoid cycles.
"""

import sys
from pathlib import Path
from typing import Dict, List, Optional

from nyxuri.system.env import Colors, get_env, log_msg, timed_run
from nyxuri.system import env as _system_env
from nyxuri.system.i18n import msg
from nyxuri.system.pkg import get_missing_deps
from nyxuri.system import ask
from nyxuri.system.ask import banner as show_logo
from nyxuri.system.steps import steps_succeeded

from nyxuri.deploy.apply import _item_src, phase_atomic_deployment
from nyxuri.deploy.atomic import CarryPolicy
from nyxuri.deploy.manifest import (
    discover_deployable_apps,
    is_single_file_target,
    load_manifest,
    living_path,
)
from nyxuri.deploy.templates import render_templates

_CONFIG_ITEMS_CACHE: List[str] = []
USER_HOOK_TIMEOUT = 30


def clear_config_items_cache() -> None:
    global _CONFIG_ITEMS_CACHE
    _CONFIG_ITEMS_CACHE = []


def discover_config_items() -> List[str]:
    """Deployable config app names (manifest-only dirs like nautilus/ are excluded)."""
    global _CONFIG_ITEMS_CACHE
    if _CONFIG_ITEMS_CACHE:
        return _CONFIG_ITEMS_CACHE
    # Honest empty when nothing is discoverable (broken/unreadable plugins/);
    # install.sh's engine_is_complete guards plugins/ exists before we run,
    # so a real empty here is an edge case — downstream degrades to "0 configs".
    _CONFIG_ITEMS_CACHE = discover_deployable_apps()
    return _CONFIG_ITEMS_CACHE


def config_item_dest(item: str) -> Path:
    """Living-space path for a plugin: ``~/.config/<target>`` for single-file
    plugins, else ``~/.config/<item>`` (plugin-model.md §4 target exception)."""
    m = load_manifest(_item_src(item))
    return living_path(m, get_env().config_dir)


def config_item_src(item: str) -> Path:
    """Blueprint payload path for a plugin: the target file itself for
    single-file plugins, else the plugin directory."""
    src = _item_src(item)
    m = load_manifest(src)
    if not is_single_file_target(m, src):
        return src
    return src / m.target.replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]


WALLPAPER_VIDEO_SUFFIXES = frozenset({".mp4", ".webm"})


def wallpapers_pack_present() -> bool:
    """Whether the external wallpaper pack lives in the shared living area.

    Validated by requiring at least one deployed video file. The pack is
    user-domain content (installed via the plugin's ``install-pack`` script),
    never state-tracked.
    """
    video_dir = _system_env.get_pics_dir() / "Wallpapers" / "video"
    try:
        return video_dir.is_dir() and any(
            path.is_file() and path.suffix.lower() in WALLPAPER_VIDEO_SUFFIXES
            for path in video_dir.rglob("*")
        )
    except OSError:
        return False


def run_user_hooks() -> List[str]:
    """Run user-owned scripts and return non-blocking diagnostics."""
    hooks_dir = get_env().nyx_dir / "hooks"
    if not hooks_dir.is_dir():
        return []

    diagnostics: List[str] = []
    hooks = sorted(
        (path for path in hooks_dir.glob("*.sh") if path.is_file()),
        key=lambda path: path.name,
    )
    for hook in hooks:
        if not ask.owns_tty():
            result = timed_run(
                ["bash", str(hook)], USER_HOOK_TIMEOUT, check=False, capture_output=True, text=True
            )
            if result is not None:
                if result.stdout:
                    sys.stdout.write(result.stdout)
                if result.stderr:
                    sys.stderr.write(result.stderr)
        else:
            result = timed_run(["bash", str(hook)], USER_HOOK_TIMEOUT, check=False)
        if result is None:
            log_msg("WARN", f"User deploy hook {hook.name} timed out after {USER_HOOK_TIMEOUT}s")
            diagnostic = msg("user_hook_timeout", hook.name, USER_HOOK_TIMEOUT)
            print(diagnostic, file=sys.stderr)
            diagnostics.append(diagnostic)
        elif result.returncode != 0:
            log_msg("WARN", f"User deploy hook {hook.name} exited with {result.returncode}")
            diagnostic = msg("user_hook_failed", hook.name, result.returncode)
            print(diagnostic, file=sys.stderr)
            diagnostics.append(diagnostic)
    return diagnostics


def render_completion_screen(
    mode: str = "install",
    chosen_items: Optional[List[str]] = None,
    preserved_lines: Optional[List[str]] = None,
    wallpaper_ok: Optional[bool] = None,
    failed_items: Optional[List[str]] = None,
    hook_diagnostics: Optional[List[str]] = None,
    notice_lines: Optional[List[str]] = None,
    carried_groups: Optional[Dict[str, List[str]]] = None,
    skipped_items: Optional[List[str]] = None,
) -> None:
    """Render completion state, including non-blocking hook diagnostics.

    ``carried_groups`` (#139): carried files keyed by verdict — "modified"
    (user edits, template has newer), "user" (user-placed), "unknown"
    (unregistered plugin). Different verdicts, different sections: one bucket
    would read as "all of this is yours" and erode trust in the report.
    """
    if chosen_items is None:
        chosen_items = discover_config_items()
    if preserved_lines is None:
        preserved_lines = []
    if failed_items is None:
        failed_items = []
    if hook_diagnostics is None:
        hook_diagnostics = []
    if notice_lines is None:
        notice_lines = []
    if carried_groups is None:
        carried_groups = {}
    skipped = list(skipped_items or [])
    all_skipped = bool(chosen_items) and not failed_items and len(skipped) >= len(chosen_items)

    title_key = (
        "summary_title_failed" if failed_items
        else "summary_title_update" if mode == "update"
        else "summary_title_test" if mode == "test"
        else "tui_summary_noop" if all_skipped
        else "summary_title_install"
    )
    missing_deps = get_missing_deps() if mode == "full" else []

    def _render_body():
        title_color = Colors.BOLD_RED if failed_items else (Colors.BOLD_YELLOW if all_skipped else Colors.BOLD_GREEN)
        sys.stdout.write(f"  {title_color}{msg(title_key)}{Colors.RESET}\n\n")
        sys.stdout.write(f"  {Colors.BOLD_WHITE}{msg('summary_section_details')}{Colors.RESET}\n")

        if failed_items:
            sys.stdout.write(f"    {Colors.BOLD_RED}[✗]{Colors.RESET} {msg('summary_item_configs_failed', ', '.join(failed_items))}\n")
        elif all_skipped:
            sys.stdout.write(f"    {Colors.BOLD_YELLOW}[!]{Colors.RESET} {msg('summary_item_configs_already_enabled', len(skipped))}\n")
        elif chosen_items and skipped:
            installed_count = max(len(chosen_items) - len(skipped), 0)
            sys.stdout.write(f"    {Colors.BOLD_GREEN}[✓]{Colors.RESET} {msg('summary_item_configs_mixed', installed_count, len(skipped))}\n")
        elif chosen_items or mode == "test":
            sys.stdout.write(f"    {Colors.BOLD_GREEN}[✓]{Colors.RESET} {msg('summary_item_configs_ok', len(chosen_items))}\n")
        else:
            sys.stdout.write(f"    {Colors.BOLD_YELLOW}[!]{Colors.RESET} {msg('summary_item_configs_skip')}\n")

        if mode in ("full", "update", "test"):
            if wallpaper_ok:
                wallpaper_key, wallpaper_color, wallpaper_icon = "summary_item_wallpapers_existing", Colors.BOLD_GREEN, "[✓]"
            elif wallpaper_ok is False:
                wallpaper_key, wallpaper_color, wallpaper_icon = "summary_item_wallpapers_failed", Colors.BOLD_RED, "[✗]"
            elif wallpapers_pack_present():
                wallpaper_key, wallpaper_color, wallpaper_icon = "summary_item_wallpapers_existing", Colors.BOLD_GREEN, "[✓]"
            else:
                wallpaper_key, wallpaper_color, wallpaper_icon = "summary_item_wallpapers_skip", Colors.BOLD_YELLOW, "[!]"
            sys.stdout.write(f"    {wallpaper_color}{wallpaper_icon}{Colors.RESET} {msg(wallpaper_key)}\n")

        if mode == "full":
            if not missing_deps:
                sys.stdout.write(f"    {Colors.BOLD_GREEN}[✓]{Colors.RESET} {msg('summary_item_deps_ok')}\n")
            else:
                sys.stdout.write(f"    {Colors.BOLD_YELLOW}[!]{Colors.RESET} {msg('summary_item_deps_skip')}\n")

        if hook_diagnostics:
            sys.stdout.write(f"\n  {Colors.BOLD_WHITE}{msg('summary_section_hooks')}{Colors.RESET}\n")
            for diagnostic in hook_diagnostics:
                sys.stdout.write(f"    {diagnostic}\n")

        if preserved_lines:
            sys.stdout.write(f"\n  {Colors.BOLD_WHITE}{msg('summary_section_preserved')}{Colors.RESET}\n")
            for pline in sorted(set(preserved_lines)):
                sys.stdout.write(f"    {pline}\n")

        if carried_groups:
            section_keys = (
                ("modified", "summary_section_modified"),
                ("user", "summary_section_user_files"),
                ("unknown", "summary_section_unknown"),
            )
            for kind, key in section_keys:
                lines = carried_groups.get(kind) or []
                if not lines:
                    continue
                sys.stdout.write(f"\n  {Colors.BOLD_WHITE}{msg(key)}{Colors.RESET}\n")
                for cline in sorted(set(lines)):
                    sys.stdout.write(f"    {cline}\n")

        effective_notices = list(notice_lines)
        if skipped and not failed_items:
            hint = msg("summary_already_enabled_hint")
            if hint not in effective_notices:
                effective_notices.append(hint)
        if effective_notices:
            sys.stdout.write(f"\n  {Colors.BOLD_WHITE}{msg('summary_section_notice')}{Colors.RESET}\n")
            for nline in effective_notices:
                sys.stdout.write(f"    {nline}\n")

    if not sys.stdin.isatty() or mode == "test":
        sys.stdout.write(Colors.CLEAR_SCREEN)
        show_logo()
        _render_body()
        sys.stdout.write(f"\n  {Colors.BOLD_WHITE}{msg('summary_section_next')}{Colors.RESET}\n")
        sys.stdout.write(f"    {msg('summary_next_start')}\n")
        sys.stdout.write(f"    {msg('summary_next_panel')}\n\n")
        return

    ask.next_steps(_render_body)

def deploy_selected_configs(
    items_to_deploy: Optional[List[str]] = None,
    preserved_log: Optional[List[str]] = None,
    carry_policy: Optional[CarryPolicy] = None,
    post_install=None,
) -> List[str]:
    """Deploy selected dotfile items with template rendering.

    ``carry_policy`` (#139) forwards the ownership-carry directive; None keeps
    the plain template-swap semantics (rollback/force paths).
    """
    if items_to_deploy is None:
        items_to_deploy = discover_config_items()
    if preserved_log is None:
        preserved_log = []

    print(msg("copying_configs"))
    failed_items = phase_atomic_deployment(
        items_to_deploy, keep_preserved=True, preserved_log=preserved_log, carry_policy=carry_policy
    )
    if failed_items:
        print(msg("deploy_failed", ", ".join(failed_items)), file=sys.stderr)
        return failed_items
    for item in items_to_deploy:
        render_templates(only_app=item)
    if post_install is not None:
        post_install()
    print(msg("copy_done"))
    return []

def enable_wallpapers_plugin() -> Optional[bool]:
    """Best-effort ``on wallpapers`` for deploy flows: True / False / None
    (skipped). The pack itself is user-domain (install-pack script); only
    the blueprint fallback goes through the engine."""
    try:
        from nyxuri.deploy import engine
        steps = engine.plugin_on("wallpapers")
        return steps_succeeded(steps)
    except Exception as exc:
        log_msg("WARN", f"wallpapers plugin enable failed: {exc}")
        return False


def enable_theme_plugin() -> Optional[bool]:
    """Best-effort ``on theme`` for deploy flows: the shared template pool is
    load-bearing for both shells' gtk/niri/palette renders (KM4/P5 neutral
    pool). No-clobber merge — user-edited templates survive redeploys."""
    try:
        from nyxuri.deploy import engine
        steps = engine.plugin_on("theme")
        return steps_succeeded(steps)
    except Exception as exc:
        log_msg("WARN", f"theme plugin enable failed: {exc}")
        return False


def _carry_baselines(items: List[str]) -> Dict[str, Optional[Dict[str, str]]]:
    """State baselines for ``nyxuri test``'s update-grade carry."""
    try:
        from nyxuri.deploy import engine
        return engine.carry_baselines(items)
    except Exception:
        return {}


def test_deploy(post_install=None) -> bool:
    """Developer test command: fast idempotent re-deploy in current environment."""
    print(msg("test_start"))

    preserved_log: List[str] = []
    items = discover_config_items()
    failed_items = phase_atomic_deployment(
        items, keep_preserved=True, preserved_log=preserved_log, test_mode=True,
        # `nyxuri test` means "make it match the repo" (hardware-neutrality
        # scrub included): adoption semantics, not update-grade carry.
        carry_policy=CarryPolicy(baselines=_carry_baselines(items), unknown=False),
    )
    if failed_items:
        print(msg("deploy_failed", ", ".join(failed_items)), file=sys.stderr)
        render_completion_screen(mode="test", chosen_items=items, preserved_lines=preserved_log, failed_items=failed_items)
        return False
    render_templates()
    if post_install is not None:
        post_install()
    wallpaper_ok = enable_wallpapers_plugin()
    enable_theme_plugin()
    render_completion_screen(
        mode="test",
        chosen_items=items,
        preserved_lines=preserved_log,
        wallpaper_ok=wallpaper_ok,
    )
    return True
