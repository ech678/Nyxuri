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


def phase_atomic_deployment(
    items_to_deploy: List[str],
    keep_preserved: bool = True,
    preserved_log: Optional[List[str]] = None,
    test_mode: bool = False,
    carry_policy: Optional[CarryPolicy] = None,
) -> List[str]:
    """Execute atomic copy for selected configuration plugins.

    Per-app manifest drives: the preserve list (files kept across deploys,
    e.g. niri/monitor.kdl), and the chmod globs (executable scripts). The
    Dunder __custom__ walk inside atomic_replace_item is untouched.

    ``carry_policy`` (issue #139) threads the engine layer's ownership
    verdict per plugin: baselines from the state store, the unknown-provenance
    stance, and the out-map of carried files. None = plain template swap.
    """
    env = get_env()
    config_dir = env.config_dir
    config_dir.mkdir(parents=True, exist_ok=True)
    recover_interrupted_swaps()

    failed_items: List[str] = []
    for item in items_to_deploy:
        # Manifest always loaded from the app root (not the preset dir):
        # preserve/chmod describe the app, independent of which variant ships.
        manifest = load_manifest(_item_src(item))

        if manifest.is_hook_only or manifest.is_runtime or manifest.merge or not manifest.is_deployable:
            continue

        item_src = _item_src(item)
        if is_single_file_target(manifest, item_src):
            # Single-file plugin (§4 target exception): one file inside the
            # plugin dir lands at ~/.config/<target>. Form axes are
            # directory affordances and do not apply.
            payload_rel = manifest.target.replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]
            src = item_src / payload_rel
            try:
                dest = living_path(manifest, config_dir)
            except ValueError as exc:
                failed_items.append(item)
                print(msg("log_deploy_config_failed", item), file=sys.stderr)
                log_msg("ERROR", f"Refused unsafe target for plugin '{item}': {exc}")
                continue
            if not src.is_file():
                failed_items.append(item)
                print(msg("log_deploy_config_failed", item), file=sys.stderr)
                log_msg("ERROR", f"Missing target file for plugin '{item}': {src}")
                continue
            # No form/base resolution applies; a concrete result keeps the
            # atomic call below bound (a stale loop iteration must never leak).
            result = FormSrcResult(src=src, reset_form=None)
        else:
            try:
                dest = living_path(manifest, config_dir)
            except ValueError as exc:
                failed_items.append(item)
                print(msg("log_deploy_config_failed", item), file=sys.stderr)
                log_msg("ERROR", f"Refused unsafe target for plugin '{item}': {exc}")
                continue

            # Resolve which source tree to deploy: default config, an official
            # form, or a user form — based on the plugin's state record.
            active = read_active_form(item)
            result = resolve_form_src(item, active, dest)
            for w in result.warnings:
                print(w)
            if result.src is None:
                # Form not found anywhere — freeze dest, do not fall back to
                # default (would silently wipe the user's config).
                log_msg("WARN", f"Form '{active}' for {item} not found; dest frozen, skipped")
                continue
            src = result.src
            # dest-missing reset: sanctioned write-before-deploy (dest is empty,
            # so a half-written state self-heals next run).
            if result.reset_form is not None:
                try:
                    write_active_form(item, result.reset_form)
                except Exception as e:
                    log_msg("ERROR", f"Failed to record form for {item}: {e}")

            if not src.exists():
                failed_items.append(item)
                print(msg("log_deploy_config_failed", item), file=sys.stderr)
                log_msg("ERROR", f"Missing config source: {src}")
                continue

        preserve = manifest.preserve if keep_preserved else None
        preserve_values = manifest.preserve_values if keep_preserved else None

        carry_kwargs = {}
        if carry_policy is not None:
            carry_kwargs = dict(
                carry=True,
                carry_baseline=carry_policy.baselines.get(item),
                carry_unknown=carry_policy.unknown,
                carried_out=carry_policy.carried.setdefault(item, {}),
            )

        if not atomic_replace_item(
            src,
            dest,
            preserved_log=preserved_log,
            test_mode=test_mode,
            preserve=preserve,
            preserve_values=preserve_values,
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

        disp_dest = display_path(dest)
        print(msg("log_deploy_config_item", disp_dest))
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
