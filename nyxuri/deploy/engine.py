"""Engine — deployment pipeline and plugin lifecycle orchestration.

Composes catalog discovery with the deploy machinery, state store,
Vault archives, and the plugin-changed event port. Every interface
(CLI verbs, TUI, Shell settings) routes activation state through
:func:`plugin_on` / :func:`plugin_off`.

Activation shape:
    resolve order → preflight packages → vault restore → atomic swap
    → persist record in state.json → dispatch event

Deactivation reverses it:
    reverse-dependency guard → vault archive → managed wipe to white living area
    → update state.json → dispatch event.

Runtime plugins declare payload-less existence (living area absent, no vault):
    update state.json → dispatch event (host loads/unloads domain).
"""

import os
import shutil
import subprocess
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Dict, List, Optional

from nyxuri.state import store
from nyxuri.system.fs import remove_tree, unlink_path
from nyxuri.system.proc import run_cmd
from nyxuri.deploy import catalog
from nyxuri.deploy.catalog import resolve_order
from nyxuri.system.env import (
    assert_contained,
    get_env,
    is_safe_leaf_name,
    log_msg,
    remove_path,
    safe_child,
)
from nyxuri.system.pkg import DependencyProbe
from nyxuri.deploy.atomic import CarryPolicy, hash_file
from nyxuri.deploy.apply import phase_atomic_deployment, merge_deploy_plugin
from nyxuri.deploy.manifest import (
    ModuleManifest,
    REPO_META_NAMES,
    is_single_file_target,
    living_path,
    payload_matches,
)
from nyxuri.deploy.forms import _find_form_src, read_active_form, write_active_form
from nyxuri.deploy.templates import render_templates

STATE_SYNCED = "Synced"
STATE_DRIFTED = "Drifted"
STATE_GHOST = "Ghost"

_DRIFT_DIRNAME = ".drift"

EventSink = Callable[[str, str], None]


@dataclass
class _EngineState:
    event_sink: Optional[EventSink] = None


_STATE = _EngineState()


@dataclass(frozen=True)
class Step:
    """One plugin's activation outcome; CLI turns these into prose."""

    plugin: str
    ok: bool
    detail: str = ""
    hook_failed: bool = False


# --- plugin-changed event port ----------------------------------------------


def set_event_sink(sink: Optional[EventSink]) -> None:
    """Inject the plugin-changed delivery (outer layer's job, e.g. Shell IPC)."""
    _STATE.event_sink = sink


def get_event_sink() -> Optional[EventSink]:
    return _STATE.event_sink


def reset_event_sink() -> None:
    set_event_sink(None)


def _emit(plugin_id: str, state: str) -> None:
    """Deliver one plugin-changed event; a failing sink never fails the plugin."""
    if _STATE.event_sink is None:
        return
    try:
        _STATE.event_sink(plugin_id, state)
    except Exception as exc:  # boundary: isolate external event sink callback
        log_msg("WARN", f"plugin-changed sink failed for {plugin_id}: {exc}")


# --- shared helpers ---------------------------------------------------------


def vault_dir(plugin_id: str) -> Path:
    """Flat file-mirror archive root for one plugin (plugin-model.md §7.3)."""
    parts = plugin_id.split(".")
    if not all(is_safe_leaf_name(p) for p in parts):
        raise ValueError(f"unsafe plugin id for vault: '{plugin_id}'")
    v_root = get_env().state_dir / "vault"
    candidate = v_root / plugin_id
    return assert_contained(candidate, v_root)


def _plugin_dest(plugin_id: str, manifest: ModuleManifest) -> Path:
    return living_path(manifest, get_env().config_dir)


def _remaining_rels(dest: Path) -> set:
    return {
        p.relative_to(dest).as_posix()
        for p in dest.rglob("*")
        if p.is_file() or p.is_symlink()
    }


def _blueprint_rels(manifest: ModuleManifest) -> List[str]:
    """The plugin's payload file names (manifest.toml and hooks/ excluded).

    For merge plugins these names ARE ownership: whatever matches them in the
    shared living area is ours to withdraw, nothing else.
    """
    root = catalog.plugin_dir(manifest.id)
    if root is None:
        return []
    out: List[str] = []
    for path in sorted(root.rglob("*")):
        if path.is_dir():
            continue
        rel = path.relative_to(root)
        if any(part in REPO_META_NAMES for part in rel.parts):
            continue
        rel_posix = rel.as_posix()
        if manifest.payload and not payload_matches(rel_posix, manifest.payload):
            continue
        out.append(rel_posix)
    return out


def _merge_managed_view(dest: Path, manifest: ModuleManifest) -> Dict[str, str]:
    """Hashes of blueprint-named files present in a merge plugin's shared area."""
    view: Dict[str, str] = {}
    if not dest.is_dir() or dest.is_symlink():
        return view
    for rel in _blueprint_rels(manifest):
        p = dest / rel
        if p.is_file() and not p.is_symlink():
            view[rel] = hash_file(p)
    return view


def _enabled_set() -> set:
    return {uid for uid, rec in store.all_plugins().items() if rec.get("state") == "enabled"}


def _is_user_owned(rel: str, manifest: ModuleManifest) -> bool:
    """Dunder-protocol and manifest-preserve files belong to the user.

    A preserve entry may name a DIRECTORY (#139 field report): the whole
    tree is runtime-managed (e.g. fish/functions — Fisher's territory), so
    every path under it is user-owned by prefix.
    """
    if "__custom__" in rel:
        return True
    for entry in manifest.preserve:
        if rel == entry or rel.startswith(entry + "/"):
            return True
    return False


def carry_baselines(plugin_ids: List[str]) -> Dict[str, Optional[Dict[str, str]]]:
    """State ``files`` maps for enabled plugins among ``plugin_ids`` (#139).

    The baseline is what the engine last laid: a dest file hashing equal to
    its baseline entry is untouched and follows the new template; anything
    else is the user's and is carried. Plugins without an enabled record map
    to None (Ghost — provenance unknown).
    """
    out: Dict[str, Optional[Dict[str, str]]] = {}
    for uid in plugin_ids:
        rec = store.get_plugin(uid)
        files = (rec or {}).get("files")
        out[uid] = dict(files) if rec and rec.get("state") == "enabled" and isinstance(files, dict) else None
    return out


def resnapshot_plugins(plugin_ids: List[str],
                     carried: Optional[Dict[str, Dict[str, str]]] = None) -> None:
    """Re-baseline state snapshots after an out-of-band deploy (update path).

    The store record means "hashes of what the engine last laid". After an update
    the laid truth changed under the enabled records, so every deployed
    enabled plugin is re-recorded from its living area — minus the files the
    swap carried as user-owned. A carried file must never enter the
    snapshot: it would read as engine-laid and be clobbered by the next
    template change. Ownership only ever grows through ``on`` (adoption),
    never through an update.
    """
    carried = carried or {}
    for uid in plugin_ids:
        rec = store.get_plugin(uid)
        if not rec or rec.get("state") != "enabled":
            continue
        try:
            manifest = catalog.load_plugin(uid)
        except KeyError:
            continue
        if manifest.is_runtime or manifest.is_hook_only or manifest.merge:
            continue
        dest = _plugin_dest(uid, manifest)
        if not (dest.exists() or dest.is_symlink()):
            continue
        files = snapshot_files(dest, manifest)
        for rel in carried.get(uid, {}):
            files.pop(rel, None)
        store.set_plugin(
            uid,
            state="enabled",
            form=(rec.get("form") or "default"),
            files=files,
            vault=None,
        )


def snapshot_files(dest: Path, manifest: ModuleManifest) -> Dict[str, str]:
    """``{rel path: sha256}`` of managed files under dest (user-owned excluded).

    Symlinks are recorded as ``link:<target>`` — their identity is the link
    itself (e.g. a slot axis whose target encodes the active variant), not
    the linked content. The result feeds both the store ``files`` snapshot
    and the ``Drifted`` half of :func:`audit_plugins`.
    """
    if dest.is_symlink():
        return {}
    if dest.is_file():
        if _is_user_owned(dest.name, manifest):
            return {}
        return {dest.name: hash_file(dest)}
    out: Dict[str, str] = {}
    if not dest.is_dir():
        return out
    for root, dirs, files in os.walk(dest):
        for name in files:
            p = Path(root) / name
            rel = p.relative_to(dest).as_posix()
            if _is_user_owned(rel, manifest):
                continue
            out[rel] = "link:" + os.readlink(p) if p.is_symlink() else hash_file(p)
    return out


def missing_packages(manifest: ModuleManifest) -> List[str]:
    """Declared system packages absent from the machine (repo+AUR via the
    pacman database, Flatpak via its app list). Empty = preflight green."""
    probe = DependencyProbe()
    missing = [
        name
        for name in (*manifest.packages_repo, *manifest.packages_aur)
        if not probe.installed(name)
    ]
    missing.extend(app for app in manifest.packages_flatpak if app not in probe.flatpaks)
    return missing


def _active_form_name(plugin_id: str) -> str:
    try:
        return read_active_form(plugin_id)
    except (OSError, ValueError):
        return "default"


# --- dependency plans (catalog resolution) -----------------------------------


def _enable_closure(plugin_id: str) -> List[str]:
    """The plugin plus its transitive dependencies, dependency-first order."""
    graph = catalog.dependency_graph()
    if plugin_id not in graph:
        raise KeyError(f"unknown plugin: {plugin_id}")
    wanted = set()
    stack = [plugin_id]
    while stack:
        cur = stack.pop()
        if cur in wanted:
            continue
        wanted.add(cur)
        for dep in graph.get(cur, ()):
            if dep not in graph:
                log_msg("WARN", f"'{cur}' declares undeclared dependency '{dep}' — ignored")
                continue
            stack.append(dep)
    sub = {u: [d for d in graph.get(u, ()) if d in wanted] for u in wanted if u in graph}
    return resolve_order(sub)


def _disable_plan(plugin_id: str) -> List[str]:
    """The plugin plus its ENABLED transitive dependents, dependents-first.

    The target always comes last: flipping it off is only safe once
    everything that declares it as a dependency has been switched off.
    """
    graph = catalog.dependency_graph()
    if plugin_id not in graph:
        raise KeyError(f"unknown plugin: {plugin_id}")
    reverse: Dict[str, set] = {}
    for u, deps in graph.items():
        for d in deps:
            reverse.setdefault(d, set()).add(u)
    enabled = _enabled_set()
    wanted = set()
    stack = [plugin_id]
    while stack:
        cur = stack.pop()
        if cur in wanted:
            continue
        wanted.add(cur)
        stack.extend(reverse.get(cur, ()))
    nodes = {plugin_id} | {u for u in wanted if u in enabled}
    sub = {u: [d for d in graph.get(u, ()) if d in nodes] for u in nodes}
    return list(reversed(resolve_order(sub)))


# --- read-only plans (disclosure only — writes go through the verbs) --------


def replay_enabled_hooks() -> List[Step]:
    """Re-run the on-side hooks of every enabled plugin.

    Deploy pipelines use this after a base deploy: hook products inside a
    living area re-enter that plugin's snapshot when the plugin is next switched,
    and side-domain effects (skins, renders) are replayed idempotently.
    Fresh machines with an empty state store get a no-op — activation belongs to
    an explicit ``on``.
    """
    results: List[Step] = []
    for uid in sorted(_enabled_set()):
        try:
            manifest = catalog.load_plugin(uid)
        except KeyError:
            continue
        if not manifest.post_install:
            continue
        ok = run_plugin_hook(uid, manifest, manifest.post_install)
        results.append(Step(uid, ok, "hook-replayed" if ok else f"hook-failed: {manifest.post_install}"))
    return results


def plan_on(plugin_id: str) -> List[str]:
    """The enable closure (plugin plus dependencies, dependency-first).

    Disclosure input for the outer layers ("what would this switch turn on");
    computing it touches nothing and writes nothing.
    """
    return _enable_closure(plugin_id)


def plan_off(plugin_id: str) -> List[str]:
    """The disable plan: the plugin plus its ENABLED dependents (they first).

    Every member besides ``plugin_id`` is a dependent that would block
    deactivation unless the caller opts into ``cascade``.
    """
    return _disable_plan(plugin_id)


# --- vault in/out ------------------------------------------------------------


def _move_into_vault(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists() or dst.is_symlink():
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%f")
        aside = get_env().state_dir / "recovered" / "vault" / stamp / dst.name
        try:
            aside.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(dst), str(aside))
            log_msg("WARN", f"superseded vault entry archived at {aside}")
        except OSError as exc:
            log_msg("WARN", f"cannot park previous vault entry {dst}: {exc}")
            remove_path(dst)
    shutil.move(str(src), str(dst))


def _vault_archive(plugin_id: str, dest: Path, manifest: ModuleManifest) -> List[str]:
    """Move user-owned files (Dunder + manifest preserve) into the Vault.

    The vault stays a flat directory mirror of the plugin's living area —
    no database, no compression (plugin-model.md §7.3). Returns archived
    relative paths (``/``-suffixed for directories).
    """
    moved: List[str] = []
    if not (dest.is_dir() and not dest.is_symlink()):
        return moved
    for root, dirs, files in os.walk(dest):
        keep = []
        for name in sorted(dirs):
            if "__custom__" in name:
                src = Path(root) / name
                rel = src.relative_to(dest).as_posix()
                _move_into_vault(src, vault_dir(plugin_id) / rel)
                moved.append(rel + "/")
            else:
                keep.append(name)
        dirs[:] = keep
        for name in sorted(files):
            if "__custom__" in name:
                src = Path(root) / name
                rel = src.relative_to(dest).as_posix()
                _move_into_vault(src, vault_dir(plugin_id) / rel)
                moved.append(rel)
    for rel in manifest.preserve:
        if not rel or os.path.isabs(rel):
            continue
        src = dest / rel
        if src.exists() or src.is_symlink():
            _move_into_vault(src, vault_dir(plugin_id) / rel)
            moved.append(rel)
    return moved


def _vault_restore(plugin_id: str, dest: Path) -> int:
    """Move archived user files back into the living area (Vault Out).

    Entries land in ``dest`` BEFORE the atomic swap so the Dunder walk and
    the manifest-preserve injection treat them like any living file. The
    archive is consumed (moved, not copied): a file the user deleted from
    the living area must not resurrect on the next enable.
    """
    vault = vault_dir(plugin_id)
    if not vault.is_dir():
        return 0
    count = 0
    dest.mkdir(parents=True, exist_ok=True)
    for entry in sorted(vault.iterdir()):
        if entry.name == _DRIFT_DIRNAME:
            continue
        target = dest / entry.name
        if target.exists() or target.is_symlink():
            remove_path(target)
        shutil.move(str(entry), str(target))
        count += 1
    if vault.is_dir() and not any(vault.iterdir()):
        vault.rmdir()
    return count


# --- the living-area wipe ----------------------------------------------------


def _prune_empty_dirs(root: Path) -> None:
    for dirpath, _dirs, _files in os.walk(root, topdown=False):
        p = Path(dirpath)
        if p == root:
            continue
        try:
            p.rmdir()  # succeeds only when empty
        except OSError:
            pass


def _archive_drift(plugin_id: str, dest: Path, rel: str) -> None:
    """Move a user-modified managed file into the drift archive before the wipe.

    ``off`` must not silently destroy edits the user made to engine-laid
    files: a managed file whose current hash differs from the recorded
    baseline is the user's content now, so it is preserved under
    ``<vault>/.drift/<stamp>/<rel>`` instead of being unlinked. The stamp
    keeps successive edit→off cycles from overwriting each other's archive.
    """
    src = dest / rel
    if not (src.exists() or src.is_symlink()):
        return
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%f")
    try:
        _move_into_vault(src, vault_dir(plugin_id) / _DRIFT_DIRNAME / stamp / rel)
    except OSError as exc:
        log_msg("WARN", f"cannot archive drifted file {rel} for {plugin_id}: {exc}")


def _wipe_single_file(
    plugin_id: str,
    dest: Path,
    rec: Optional[dict],
    drifted_out: Optional[List[str]],
) -> List[str]:
    baselines = (rec or {}).get("files") or {}
    expected = baselines.get(dest.name)
    if not expected:
        return [dest.name]
    if dest.is_file() and hash_file(dest) != expected:
        _archive_drift(plugin_id, dest.parent, dest.name)
        if drifted_out is not None:
            drifted_out.append(dest.name)
        return []
    remove_path(dest)
    return []


def _wipe_untracked_dir(dest: Path, manifest: ModuleManifest) -> List[str]:
    blueprint = set(_blueprint_rels(manifest))
    withdrawn: set[str] = set()
    for p in list(dest.rglob("*")):
        if not (p.is_file() or p.is_symlink()):
            continue
        rel = p.relative_to(dest).as_posix()
        if rel in blueprint:
            unlink_path(p, missing_ok=True)
            withdrawn.add(rel)
    _prune_empty_dirs(dest)
    remaining: set[str] = set()
    if dest.is_dir():
        if not any(dest.iterdir()):
            remove_path(dest)
        else:
            remaining = _remaining_rels(dest)
    return sorted(remaining - withdrawn)


def _wipe_managed_dir(
    plugin_id: str,
    dest: Path,
    managed: set[str],
    baselines: dict,
    drifted_out: Optional[List[str]],
) -> List[str]:
    remaining = _remaining_rels(dest)
    for rel in sorted(managed):
        p = dest / rel
        if p.is_symlink() or p.is_file():
            expected = baselines.get(rel)
            if expected and p.is_file() and hash_file(p) != expected:
                _archive_drift(plugin_id, dest, rel)
                if drifted_out is not None:
                    drifted_out.append(rel)
                continue
            unlink_path(p, missing_ok=True)
        elif p.is_dir():
            remove_tree(p, ignore_errors=True)
    _prune_empty_dirs(dest)
    if dest.is_dir() and not any(dest.iterdir()):
        remove_path(dest)
    return sorted(remaining - managed)


def _wipe_plugin(
    plugin_id: str,
    dest: Path,
    rec: Optional[dict],
    manifest: ModuleManifest,
    drifted_out: Optional[List[str]] = None,
) -> List[str]:
    """Remove the plugin's managed files; return foreign survivors, if any."""
    if not (dest.exists() or dest.is_symlink()):
        return []
    if dest.is_file() or dest.is_symlink():
        return _wipe_single_file(plugin_id, dest, rec, drifted_out)
    if manifest.merge:
        managed = set((rec or {}).get("files") or {})
        return _wipe_managed_dir(plugin_id, dest, managed, {}, None)
    if rec is None or not (rec.get("files") or {}):
        return _wipe_untracked_dir(dest, manifest)
    baselines = rec["files"] if isinstance(rec.get("files"), dict) else {}
    return _wipe_managed_dir(plugin_id, dest, set(rec["files"]), baselines, drifted_out)


# --- plugin lifecycle hooks (declared side effects, plugin-owned) -----------------


def _hook_script(plugin_id: str, spec: str) -> Optional[Path]:
    """Resolve ``<blueprint>/<plugin>/hooks/<spec>``; None when absent/malformed."""
    root = catalog.plugin_dir(plugin_id)
    if root is None or not spec:
        return None
    script = safe_child(root / "hooks", spec)
    return script if script is not None and script.is_file() else None


def run_plugin_hook(plugin_id: str, manifest: ModuleManifest, spec: str) -> bool:
    """Execute a declared plugin hook: ``<plugin>/hooks/<spec>`` in its blueprint.

    Hooks are the plugin's own behavior (KM3 contract, plugin-model.md §4) —
    executable files living in the blueprint, never engine business code.
    The engine injects identity context (``NYXURI_UNIT`` / ``_SRC`` /
    ``_DEST``) and never interprets the hook's internals; a failing hook
    degrades to WARN and the caller surfaces it in the step detail.
    """
    script = _hook_script(plugin_id, spec)
    if script is None:
        log_msg("WARN", f"plugin '{plugin_id}' declares a missing hook: {spec}")
        return False
    if not os.access(script, os.X_OK):
        log_msg("WARN", f"hook for '{plugin_id}' is not executable: {script}")
        return False
    plugin_src = catalog.plugin_dir(plugin_id)
    hook_env = {
        **os.environ,
        # Blueprint is source-absolute read-only: hooks importing engine code
        # must never drop __pycache__ into the source tree (P0 invariant).
        "PYTHONDONTWRITEBYTECODE": "1",
        "NYXURI_UNIT": plugin_id,
        "NYXURI_UNIT_SRC": str(plugin_src or ""),
        "NYXURI_UNIT_DEST": "" if (manifest.is_runtime or manifest.is_hook_only) else str(_plugin_dest(plugin_id, manifest)),
    }
    root = Path(__file__).resolve().parent.parent.parent
    hook_env["PYTHONPATH"] = str(root) + (
        os.pathsep + hook_env["PYTHONPATH"] if hook_env.get("PYTHONPATH") else ""
    )
    try:
        # Hooks own their runtime (network fetches, schema compilers) — no
        # timeout here; the hook itself is the declared plugin boundary.
        # When stdout is captured by a TUI, stream hook output through
        # sys.stdout so raw fd 1/2 writes never corrupt the terminal screen.
        if sys.stdout is not sys.__stdout__:
            proc = subprocess.Popen(
                [str(script)],
                env=hook_env,
                cwd=str(script.parent.parent),
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                errors="replace",
                bufsize=1,
            )
            if proc.stdout is not None:
                for line in proc.stdout:
                    sys.stdout.write(line)
                proc.stdout.close()
            return proc.wait() == 0
        result = run_cmd(
            [str(script)], env=hook_env, cwd=str(script.parent.parent), check=False
        )
        return result.returncode == 0
    except (OSError, subprocess.SubprocessError) as exc:
        log_msg("WARN", f"hook '{spec}' failed for '{plugin_id}': {exc}")
        return False


# --- lifecycle verbs (plugin_on / plugin_off) ---------------------------------


def _ensure_packages(
    plugin_id: str,
    manifest: ModuleManifest,
    missing: List[str],
    install_packages: Optional[Callable[[str, List[str]], bool]],
) -> bool:
    installed = False
    if install_packages is not None:
        try:
            installed = bool(install_packages(plugin_id, list(missing)))
        except Exception as exc:  # boundary: isolate injected package installer callback
            log_msg("WARN", f"package installer failed for {plugin_id}: {exc}")
    return installed and not missing_packages(manifest)


def _deploy_one_plugin(
    uid: str,
    plugin_id: str,
    manifest: ModuleManifest,
    dest: Path,
    form: Optional[str],
) -> tuple[Optional[Step], Dict[str, str], List[str]]:
    if manifest.is_runtime or manifest.is_hook_only:
        return None, {}, []
    if form is not None and uid == plugin_id and not manifest.merge:
        if _find_form_src(uid, form) is None:
            return Step(uid, False, "form-not-found: " + str(form)), {}, []
    if not is_single_file_target(manifest, catalog.plugin_dir(uid)) and not manifest.merge:
        _vault_restore(uid, dest)
    if form is not None and uid == plugin_id and not manifest.merge:
        write_active_form(uid, form)
    if manifest.merge:
        laid = merge_deploy_plugin(uid, manifest)
        if laid is None:
            return Step(uid, False, "deploy-failed"), {}, []
        render_templates(only_app=uid)
        previous = (store.get_plugin(uid) or {}).get("files")
        files = dict(previous) if isinstance(previous, dict) else {}
        files.update({rel: hash_file(dest / rel) for rel in laid})
        return None, files, []
    rec = store.get_plugin(uid)
    baseline = (
        dict(rec["files"])
        if rec and rec.get("state") == "enabled" and isinstance(rec.get("files"), dict)
        else None
    )
    policy = CarryPolicy(baselines={uid: baseline}, unknown=False, carried={uid: {}})
    if uid in phase_atomic_deployment([uid], carry_policy=policy):
        return Step(uid, False, "deploy-failed"), {}, []
    render_templates(only_app=uid)
    return None, snapshot_files(dest, manifest), list(policy.carried.get(uid, {}))


def _enable_one_plugin(
    uid: str,
    plugin_id: str,
    form: Optional[str],
    install_packages: Optional[Callable[[str, List[str]], bool]],
) -> Step:
    manifest = catalog.load_plugin(uid)
    missing = missing_packages(manifest)
    if missing and not _ensure_packages(uid, manifest, missing, install_packages):
        return Step(uid, False, "missing-packages: " + ", ".join(missing))
    dest = _plugin_dest(uid, manifest)
    err, files, carried_rels = _deploy_one_plugin(uid, plugin_id, manifest, dest, form)
    if err is not None:
        return err
    hook_note = ""
    hook_failed = False
    if manifest.post_install and not run_plugin_hook(uid, manifest, manifest.post_install):
        hook_note = f"; hook-failed: {manifest.post_install}"
        hook_failed = True
    if not manifest.is_runtime and not manifest.is_hook_only and not manifest.merge:
        files = snapshot_files(dest, manifest)
        for rel in carried_rels:
            files.pop(rel, None)
    store.set_plugin(uid, state="enabled", form=_active_form_name(uid), files=files, vault=None)
    _emit(uid, "enabled")
    return Step(uid, True, "enabled" + hook_note, hook_failed=hook_failed)


def plugin_on(
    plugin_id: str,
    *,
    form: Optional[str] = None,
    install_packages: Optional[Callable[[str, List[str]], bool]] = None,
) -> List[Step]:
    """Enable a plugin: resolve -> preflight -> vault out -> swap -> store -> event."""
    plan = _enable_closure(plugin_id)
    enabled = _enabled_set()
    if plugin_id in enabled and form is None:
        manifest = catalog.load_plugin(plugin_id)
        results: List[Step] = [Step(plugin_id, True, "already-enabled")]
        missing = missing_packages(manifest)
        if missing and not _ensure_packages(plugin_id, manifest, missing, install_packages):
            return [Step(plugin_id, False, "missing-packages: " + ", ".join(missing))]
        if manifest.post_install:
            replayed = run_plugin_hook(plugin_id, manifest, manifest.post_install)
            results.append(
                Step(
                    plugin_id,
                    replayed,
                    "hook-replayed" if replayed else f"hook-failed: {manifest.post_install}",
                    hook_failed=not replayed,
                )
            )
        return results
    if form is not None and not is_safe_leaf_name(form):
        return [Step(plugin_id, False, "invalid-form: " + str(form))]
    results = []
    for uid in plan:
        if uid in enabled and uid != plugin_id:
            continue
        step = _enable_one_plugin(uid, plugin_id, form, install_packages)
        results.append(step)
        if not step.ok:
            return results
    return results


def plugin_off(plugin_id: str, *, cascade: bool = False) -> List[Step]:
    """Disable a plugin: guard → vault in → managed wipe → post_remove → store.

    Enabled dependents block deactivation unless ``cascade`` is set, in
    which case they are switched off first (dependents-first order). The
    report keeps the package asymmetry honest: declared packages stay on
    the machine, only the plugin's config presence is withdrawn. A declared
    ``post_remove`` hook cleans effects that live outside the living area
    (running after the wipe, before state is updated).
    """
    plan = _disable_plan(plugin_id)
    dependents = [uid for uid in plan if uid != plugin_id]
    if dependents and not cascade:
        return [
            Step(plugin_id, False, "blocked-by-enabled-dependents: " + ", ".join(dependents))
        ]
    results: List[Step] = []
    for uid in plan:
        rec = store.get_plugin(uid)
        manifest = catalog.load_plugin(uid)
        dest = _plugin_dest(uid, manifest)
        runtime = manifest.is_runtime
        declaration_only = manifest.is_hook_only
        if uid not in _enabled_set() and not (dest.exists() or dest.is_symlink()):
            results.append(Step(uid, True, "already-disabled"))
            continue
        # Runtime and declaration-only units have no living area: nothing to
        # archive, nothing to wipe — disabling is recording state in state.json
        # and firing the event the running host reacts to (§6).
        archived = [] if (manifest.merge or runtime or declaration_only) else _vault_archive(uid, dest, manifest)
        drifted: List[str] = []
        foreign = [] if (runtime or declaration_only) else _wipe_plugin(uid, dest, rec, manifest,
                                                                        drifted_out=drifted)
        detail = "disabled"
        hook_failed = False
        if manifest.post_remove and not run_plugin_hook(uid, manifest, manifest.post_remove):
            detail += f"; hook-failed: {manifest.post_remove}"
            hook_failed = True
        if archived:
            detail += f"; archived: {len(archived)}"
        if drifted:
            detail += f"; drift-archived: {len(drifted)}"
        if foreign:
            detail += "; foreign-left: " + ", ".join(foreign)
        pkgs = (
            *manifest.packages_repo,
            *manifest.packages_aur,
            *manifest.packages_flatpak,
        )
        if pkgs:
            detail += "; packages-left: " + ", ".join(pkgs)
        store.set_plugin(
            uid,
            state="disabled",
            form=(rec or {}).get("form") or "default",
            files={},
            # the archive path is named only when something was actually
            # archived (R0-2 amended rule: no phantom vault pointers)
            vault=str(vault_dir(uid)) if (archived or drifted) else None,
        )
        _emit(uid, "disabled")
        results.append(Step(uid, True, detail, hook_failed=hook_failed))
    return results


# --- doctor reconciliation (read-only) ---------------------------------------


def audit_plugins(plugin_id: Optional[str] = None) -> Dict[str, str]:
    """Reconcile declarations vs the living machine: ``Synced`` / ``Drifted``
    / ``Ghost`` per plugin (plugin-model.md §3). Read-only, never writes.

    Only plugins with something to reconcile are reported: a state record or
    living files. Never-switched white plugins are absent from the report.
    """
    known = catalog.plugin_ids()
    plugins_map = store.all_plugins()
    if plugin_id is not None:
        if plugin_id not in known and plugin_id not in plugins_map:
            raise KeyError(f"unknown plugin: {plugin_id}")
        candidates = [plugin_id]
    else:
        candidates = sorted(set(known) | set(plugins_map))
    report: Dict[str, str] = {}
    for uid in candidates:
        if catalog.plugin_dir(uid) is None:
            # Store residue whose declaration is gone from the blueprint:
            # nothing to reconcile — the record itself is the ghost.
            report[uid] = STATE_GHOST
            continue
        try:
            manifest = catalog.load_plugin(uid)
        except (KeyError, ValueError, OSError) as exc:
            log_msg("WARN", f"audit: skipping unloadable plugin {uid}: {exc}")
            report[uid] = STATE_GHOST
            continue
        rec = plugins_map.get(uid)
        if manifest.is_runtime or manifest.is_hook_only:
            # Nothing on disk belongs to a runtime or declaration-only unit —
            # the state record is the whole existence, so there is nothing
            # to drift or ghost.
            if rec is not None:
                report[uid] = STATE_SYNCED
            continue
        dest = _plugin_dest(uid, manifest)
        if rec is not None and rec.get("state") == "enabled":
            if manifest.merge:
                synced = _merge_managed_view(dest, manifest) == (rec.get("files") or {})
            else:
                # Per-record verdict (#139): a managed entry counts as synced
                # only when dest still hashes to it. Entries are judged one by
                # one so carried user files (deliberately outside the
                # snapshot) never masquerade as drift — a missing or tampered
                # managed file still does.
                snap = {} if dest.is_symlink() else snapshot_files(dest, manifest)
                synced = all(snap.get(rel) == h for rel, h in (rec.get("files") or {}).items())
            report[uid] = STATE_SYNCED if synced else STATE_DRIFTED
        elif manifest.merge:
            # Shared living area: the directory existing is the user's own
            # content, not residue. Only blueprint-named leftovers are Ghost.
            if _merge_managed_view(dest, manifest):
                report[uid] = STATE_GHOST
            elif rec is not None:
                report[uid] = STATE_SYNCED
        elif dest.exists() or dest.is_symlink():
            report[uid] = STATE_GHOST
        elif rec is not None:
            report[uid] = STATE_SYNCED
    return report


#  carries no test helpers of its own)
