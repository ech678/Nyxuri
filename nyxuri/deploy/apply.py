import sys
from pathlib import Path
from typing import List, Optional

from nyxuri.system.env import get_env, log_msg
from nyxuri.system.i18n import msg

from nyxuri.deploy.atomic import (
    CarryPolicy,
    apply_manifest_chmod,
    atomic_replace_item,
    recover_interrupted_swaps,
)
from nyxuri.deploy.forms import (
    FormSrcResult,
    read_active_form,
    replay_active_forms,
    resolve_form_src,
    write_active_form,
)
from nyxuri.deploy.manifest import (
    ModuleManifest,
    REPO_META_NAMES,
    display_path,
    is_single_file_target,
    living_path,
    load_manifest,
    payload_matches,
)


def _item_src(item: str) -> Path:
    """Blueprint source for a plugin id: official root first, then the
    third-party data root (S1). Root ownership lives in the catalog;
    deployment only ever needs the resolved path."""
    from nyxuri.deploy import catalog

    root = catalog.plugin_root(item)
    return root if root is not None else get_env().plugins_src / item


def _resolve_deploy_item(
    item: str,
    manifest: ModuleManifest,
    config_dir: Path,
) -> Optional[tuple[Path, FormSrcResult]]:
    item_src = _item_src(item)
    try:
        dest = living_path(manifest, config_dir)
    except ValueError as exc:
        print(msg("log_deploy_config_failed", item), file=sys.stderr)
        log_msg("ERROR", f"Refused unsafe target for plugin '{item}': {exc}")
        return None
    if is_single_file_target(manifest, item_src):
        payload_rel = manifest.target.replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]
        src = item_src / payload_rel
        if not src.is_file():
            print(msg("log_deploy_config_failed", item), file=sys.stderr)
            log_msg("ERROR", f"Missing target file for plugin '{item}': {src}")
            return None
        return dest, FormSrcResult(src=src, reset_form=None)
    active = read_active_form(item)
    result = resolve_form_src(item, active, dest)
    for w in result.warnings:
        print(w)
    if result.src is None:
        log_msg("WARN", f"Form '{active}' for {item} not found; dest frozen, skipped")
        return dest, result
    if result.reset_form is not None:
        try:
            write_active_form(item, result.reset_form)
        except (OSError, ValueError) as e:
            log_msg("ERROR", f"Failed to record form for {item}: {e}")
    if not result.src.exists():
        print(msg("log_deploy_config_failed", item), file=sys.stderr)
        log_msg("ERROR", f"Missing config source: {result.src}")
        return None
    return dest, result


def phase_atomic_deployment(
    items_to_deploy: List[str],
    keep_preserved: bool = True,
    preserved_log: Optional[List[str]] = None,
    test_mode: bool = False,
    carry_policy: Optional[CarryPolicy] = None,
) -> List[str]:
    """Execute atomic copy for selected configuration plugins."""
    config_dir = get_env().config_dir
    config_dir.mkdir(parents=True, exist_ok=True)
    recover_interrupted_swaps()
    failed_items: List[str] = []
    for item in items_to_deploy:
        manifest = load_manifest(_item_src(item))
        if manifest.is_hook_only or manifest.is_runtime or manifest.merge or not manifest.is_deployable:
            continue
        resolved = _resolve_deploy_item(item, manifest, config_dir)
        if resolved is None:
            failed_items.append(item)
            continue
        dest, result = resolved
        if result.src is None:
            continue
        carry_kwargs = (
            dict(
                carry=True,
                carry_baseline=carry_policy.baselines.get(item),
                carry_unknown=carry_policy.unknown,
                carried_out=carry_policy.carried.setdefault(item, {}),
            )
            if carry_policy is not None
            else {}
        )
        if not atomic_replace_item(
            result.src,
            dest,
            preserved_log=preserved_log,
            test_mode=test_mode,
            preserve=manifest.preserve if keep_preserved else None,
            preserve_values=manifest.preserve_values if keep_preserved else None,
            base_src=result.base_src,
            base_include=result.base_include,
            base_exclude=result.base_exclude,
            payload_whitelist=manifest.payload or None,
            **carry_kwargs,
        ):
            failed_items.append(item)
            print(msg("log_deploy_config_failed", item), file=sys.stderr)
            continue
        apply_manifest_chmod(dest, manifest)
        replay_failures = replay_active_forms(item, manifest)
        if replay_failures:
            failed_items.append(item)
            print(msg("log_form_replay_failed", item, ", ".join(replay_failures)), file=sys.stderr)
        print(msg("log_deploy_config_item", display_path(dest)))
        log_rel = dest.relative_to(config_dir).as_posix() if dest.is_relative_to(config_dir) else str(dest)
        log_msg("INFO", f"Deployed config {log_rel} (plugin {item})")
    return failed_items


def merge_deploy_plugin(item: str, manifest: ModuleManifest) -> Optional[List[str]]:
    """No-clobber merge for shared living areas (manifest ``merge = true``).

    Blueprint files land in the living area only when missing — existing
    files (the user's own content, an external pack) are never touched and
    nothing is ever deleted. Returns the laid relative paths, or None on
    failure. Form axes and Vault semantics do not apply to merge
    plugins; the engine snapshots exactly these laid files.
    """
    import shutil

    env = get_env()
    src_root = _item_src(item)
    dest = living_path(manifest, env.config_dir)
    laid: List[str] = []
    try:
        for path in sorted(src_root.rglob("*")):
            rel = path.relative_to(src_root)
            if path.is_dir() or path.is_symlink() or any(part in REPO_META_NAMES for part in rel.parts):
                continue
            rel_posix = rel.as_posix()
            if manifest.payload and not payload_matches(rel_posix, manifest.payload):
                continue
            target = dest / rel
            if target.exists() or target.is_symlink():
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target, follow_symlinks=False)
            laid.append(rel_posix)
        apply_manifest_chmod(dest, manifest)
    except OSError as exc:
        log_msg("ERROR", f"Merge deploy failed for '{item}': {exc}")
        return None
    return laid
