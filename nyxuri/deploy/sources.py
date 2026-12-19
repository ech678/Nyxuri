"""Third-party plugin lifecycle: add / remove / update.

Contract: plugin-model.md §5 + manifest-schema.md. The engine is
its own plugin manager — git is mere transport, the state store's ``sources``
key is the origin truth (never a sidecar inside the plugin directory), and
validation uses ``catalog.load_plugin``, so add and update stay consistent
with what the running engine accepts.
"""

import os
import shutil
import tomllib
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from nyxuri.system.env import get_env, log_msg, timed_run
from nyxuri.state import store
from nyxuri.deploy import catalog, engine

# One level of dot-separated labels minimum on each side: reverse-DNS shape
# (manifest-schema.md 身份字段 id 行). Official bare names stay unclaimable
# because they don't parse as reverse-DNS.
_REVERSE_DNS_MIN_LABELS = 2
_STAGING_NAME = "staging"
_TRASH_NAME = "trash"


# --- shape checks -------------------------------------------------------------


def is_valid_plugin_id(name: str) -> bool:
    """True iff ``name`` is a safe, non-reserved plugin id (bare or dotted)."""
    if not isinstance(name, str) or not name or name != name.strip():
        return False
    if name.startswith("shell."):
        return False
    from nyxuri.system.env import is_safe_leaf_name
    return is_safe_leaf_name(name)


# Backward compatibility alias
is_reverse_dns = is_valid_plugin_id


def _git_env() -> dict[str, str]:
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def _git(dir_: Path, *args: str, timeout: float = 60):
    """Run a git command inside ``dir_``; None on timeout (timed_run 契约)."""
    return timed_run(
        ["git", "-C", str(dir_), *args],
        timeout, capture_output=True, text=True, check=False, env=_git_env(),
    )


def _git_ok(dir_: Path, *args: str, timeout: float = 60) -> bool:
    res = _git(dir_, *args, timeout=timeout)
    return res is not None and res.returncode == 0


def _git_out(dir_: Path, *args: str, timeout: float = 60) -> str:
    res = _git(dir_, *args, timeout=timeout)
    return (res.stdout or "").strip() if res is not None and res.returncode == 0 else ""


# --- shared guards ------------------------------------------------------------


def require_third_party(plugin_id: str) -> Path:
    """Resolve a third-party plugin dir or raise ValueError with the reason."""
    src = catalog.plugin_dir(plugin_id)
    if src is None:
        raise KeyError(plugin_id)
    if catalog.plugin_origin(plugin_id) != "third-party":
        raise ValueError(f"'{plugin_id}' is not a third-party plugin")
    return src


def _data_plugins() -> Path:
    return get_env().data_dir / "plugins"


def _stage_dir(tag: str) -> Path:
    d = get_env().data_dir / _STAGING_NAME / tag
    d.mkdir(parents=True, exist_ok=True)
    return d


def _read_manifest_id(src: Path) -> str:
    """Pre-read just the id from a candidate plugin's manifest.

    Full validation happens through the loader after landing; this only
    decides WHERE to land. A missing/invalid manifest fails here honestly.
    """
    mpath = src / "manifest.toml"
    if not mpath.is_file():
        raise ValueError(f"no manifest.toml found at the top of '{src.name}'")
    try:
        with open(mpath, "rb") as f:
            data = tomllib.load(f)
    except tomllib.TOMLDecodeError as exc:
        raise ValueError(f"manifest.toml does not parse: {exc}") from exc
    pid = data.get("id")
    if not isinstance(pid, str) or not pid:
        raise ValueError("manifest must declare a non-empty string id")
    if data.get("schemaVersion") != 1:
        raise ValueError("manifest must declare schemaVersion = 1 (new-form only)")
    if not is_valid_plugin_id(pid):
        raise ValueError(
            f"plugin id '{pid}' is not a valid safe name "
            "('shell.' prefix is reserved)"
        )
    return pid


def _origin_probe(src: Path) -> tuple[str, str]:
    """(ref, commit) of a landed plugin tree; ('', '') when not a git tree."""
    if not (src / ".git").exists():
        return "", ""
    ref = _git_out(src, "rev-parse", "--abbrev-ref", "HEAD")
    commit = _git_out(src, "rev-parse", "HEAD")
    return ref, commit


def _invalidate() -> None:
    from nyxuri.deploy.manifest import invalidate_manifest_cache

    invalidate_manifest_cache()


# --- add ----------------------------------------------------------------------


def _normalize_subpath(subpath: str) -> str:
    """Validate and normalize a relative collection-repo plugin subpath."""
    from nyxuri.system.env import is_safe_leaf_name

    if "\\" in subpath:
        raise ValueError(f"unsafe subpath '{subpath}'")
    raw = subpath.strip().strip("/")
    if not raw:
        return ""
    parts = [p for p in raw.split("/") if p]
    if not parts or any(not is_safe_leaf_name(p) or p in (".git", ".github") for p in parts):
        raise ValueError(f"unsafe subpath '{subpath}'")
    return "/".join(parts)


def _split_source_spec(source: str, subpath: str = "") -> tuple[str, str]:
    """Split ``<git-url>#<subpath>`` unless explicit ``subpath`` or local path."""
    if subpath:
        return source, _normalize_subpath(subpath)
    if not Path(source).expanduser().exists() and "#" in source:
        url, raw_sub = source.rsplit("#", 1)
        if not url:
            raise ValueError(f"missing repository URL in '{source}'")
        return url, _normalize_subpath(raw_sub)
    return source, ""


def _resolve_safe_subpath(root: Path, subpath: str) -> Path:
    """Resolve ``root / subpath`` rejecting symlinks at every segment."""
    from nyxuri.system.env import assert_contained

    cur = root
    for part in subpath.split("/"):
        cur = cur / part
        if cur.is_symlink():
            raise ValueError(f"symlinked subpath segment rejected: '{subpath}'")
    resolved = assert_contained(cur, root)
    if not resolved.is_dir():
        raise ValueError(f"subpath '{subpath}' not found in source repository")
    return resolved


def add(source: str, *, subpath: str = "", ref: str = "") -> dict[str, str]:
    """Install a third-party plugin from a git URL (or ``url#subpath``) or local directory.

    clone/copy → staging → pre-read id → conflict check → land under
    ``~/.local/share/nyxuri/plugins/<id>/`` → validate through the loader →
    record origin. Never executes anything from the package. Returns
    ``{"id", "dir"}`` on success; raises ValueError with the user-facing
    reason on refusal. Default state is OFF — enabling is the caller's
    (``on`` / ``--enable``) business.
    """
    source_url, norm_subpath = _split_source_spec(source, subpath)
    req_ref = str(ref or "").strip()
    local = Path(source_url).expanduser()
    staged: Path | None = None
    try:
        resolved_ref = req_ref
        commit = ""
        if local.is_dir():
            origin_root = local.resolve()
            origin_url = str(origin_root)
            if origin_root.is_relative_to(_data_plugins()):
                raise ValueError("source is already inside the plugin data root")
            origin_src = _resolve_safe_subpath(origin_root, norm_subpath) if norm_subpath else origin_root
        else:
            origin_url = source_url
            stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
            staged = _stage_dir(f"add-{stamp}")
            clone_cmd = ["git", "clone", "--quiet"]
            if req_ref:
                clone_cmd.extend(["--branch", req_ref])
            clone_cmd.extend([origin_url, str(staged)])
            res = timed_run(
                clone_cmd,
                120, capture_output=True, text=True, check=False, env=_git_env(),
            )
            if res is None or res.returncode != 0:
                detail = (res.stderr or "").strip().splitlines()[-1:] if res else ["timed out"]
                raise ValueError(
                    f"git clone failed: {detail[0] if detail else 'unknown error'}"
                )
            probed_ref, commit = _origin_probe(staged)
            resolved_ref = req_ref or probed_ref
            origin_src = _resolve_safe_subpath(staged, norm_subpath) if norm_subpath else staged

        pid = _read_manifest_id(origin_src)
        if pid in catalog.plugin_ids():
            raise ValueError(
                f"plugin id '{pid}' already exists — third-party conflicts are "
                "refused, official plugins are never shadowed by install"
            )
        target = _data_plugins() / pid
        if target.exists():
            raise ValueError(f"target directory already exists: {target}")
        target.parent.mkdir(parents=True, exist_ok=True)
        if staged is not None and not norm_subpath:
            shutil.move(str(staged), str(target))
            staged = None  # moved, not to be cleaned
        else:
            shutil.copytree(
                origin_src, target,
                ignore=shutil.ignore_patterns(".git", "__pycache__"),
            )
        _invalidate()
        try:
            catalog.load_plugin(pid)
        except Exception as exc:
            shutil.rmtree(target, ignore_errors=True)
            _invalidate()
            raise ValueError(f"validation failed (the loader refused): {exc}") from exc
        if staged is None and not norm_subpath and not commit:
            probed_ref, commit = _origin_probe(target)
            resolved_ref = resolved_ref or probed_ref
        store.set_source(pid, url=origin_url, ref=resolved_ref, commit=commit, subpath=norm_subpath)
        _invalidate()
        return {"id": pid, "dir": str(target)}
    finally:
        if staged is not None and staged.exists():
            shutil.rmtree(staged, ignore_errors=True)


# --- remove -------------------------------------------------------------------


def remove(plugin_id: str) -> dict[str, Any]:
    """Remove a third-party plugin: off → withdraw → timestamp backup.

    The off operation withdraws exactly the files the state store
    recorded (living area back to white, customs to Vault). The plugin tree
    itself goes to a timestamped backup when it is not pristine git content
    (local install, or dirty worktree) — pristine trees just die. State
    traces (record, origin, form slots) are erased: removal leaves no debris.
    """
    src = require_third_party(plugin_id)
    rec = store.get_plugin(plugin_id)
    if rec and rec.get("state") == "enabled":
        steps = engine.plugin_off(plugin_id, cascade=False)
        if steps and not all(s.ok for s in steps):
            return {"id": plugin_id, "dir": None, "backup": None,
                    "off_failed": True}
    backup: Path | None = None
    origin = store.get_source(plugin_id) or {}
    is_subpath_git = bool(origin.get("subpath") and origin.get("commit"))
    is_git = (src / ".git").exists()
    dirty = is_git and bool(_git_out(src, "status", "--porcelain"))
    if is_subpath_git or (is_git and not dirty):
        shutil.rmtree(src)
    else:
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
        backup = get_env().data_dir / _TRASH_NAME / f"{plugin_id}-{stamp}"
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(src), str(backup))
        log_msg("WARN", f"non-pristine plugin tree backed up: {backup}")
    store.forget_plugin(plugin_id)
    _invalidate()
    return {"id": plugin_id, "dir": str(src),
            "backup": str(backup) if backup else None, "off_failed": False}


# --- update -------------------------------------------------------------------


def update(plugin_id: str) -> dict[str, Any]:
    """Update a third-party plugin: diff preview → ff-only → loader validation.

    Any post-pull validation failure rolls the tree back to the previous
    commit — the engine never redeploys an unvalidated blueprint. An enabled
    plugin is re-applied through the single activation pipeline afterwards.
    """
    src = require_third_party(plugin_id)
    origin = store.get_source(plugin_id)
    if not origin:
        raise ValueError(f"no origin record for '{plugin_id}' in state.json")
    subpath = _normalize_subpath(str(origin.get("subpath", "")))
    if subpath:
        old_commit = str(origin.get("commit", ""))
        url = str(origin.get("url", ""))
        ref = str(origin.get("ref", ""))
        if not old_commit or not url:
            raise ValueError(
                f"'{plugin_id}' was installed from a local directory (no git "
                "transport) — remove and re-add to refresh it"
            )
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
        staged_repo = _stage_dir(f"upd-{plugin_id}-{stamp}")
        try:
            clone_cmd = ["git", "clone", "--quiet"]
            if ref:
                clone_cmd.extend(["--branch", ref])
            clone_cmd.extend([url, str(staged_repo)])
            res = timed_run(
                clone_cmd, 120, capture_output=True, text=True, check=False, env=_git_env()
            )
            if res is None or res.returncode != 0:
                detail = (res.stderr or "").strip().splitlines()[-1:] if res else ["timed out"]
                raise ValueError(
                    f"git clone failed for '{plugin_id}': {detail[0] if detail else 'unknown error'}"
                )
            if not _git_ok(staged_repo, "merge-base", "--is-ancestor", old_commit, "HEAD"):
                raise ValueError(
                    f"origin/{ref or 'HEAD'} is not a fast-forward of the installed commit — "
                    "refusing; remove and re-add if you trust the new history"
                )
            _resolve_safe_subpath(staged_repo, subpath)
            new_commit = _git_out(staged_repo, "rev-parse", "HEAD")
            diff = _git_out(
                staged_repo, "--no-pager", "diff", "--name-status", old_commit, "HEAD", "--", subpath
            )
            return {
                "id": plugin_id,
                "dir": src,
                "ref": ref,
                "old_commit": old_commit,
                "new_commit": new_commit,
                "subpath": subpath,
                "staged_repo": staged_repo,
                "diff": diff,
                "remote": f"origin/{ref}" if ref else "HEAD",
            }
        except Exception:
            shutil.rmtree(staged_repo, ignore_errors=True)
            raise

    if not (src / ".git").exists():
        raise ValueError(
            f"'{plugin_id}' was installed from a local directory (no git "
            "transport) — remove and re-add to refresh it"
        )
    ref = origin.get("ref") or _git_out(src, "rev-parse", "--abbrev-ref", "HEAD")
    if not ref:
        raise ValueError(f"cannot determine the update ref for '{plugin_id}'")

    old_commit = _git_out(src, "rev-parse", "HEAD")
    if not _git_ok(src, "fetch", "--quiet", "origin", ref, timeout=120):
        raise ValueError(f"git fetch failed for '{plugin_id}' (origin/{ref})")
    remote = f"origin/{ref}"
    # 拒绝非 fast-forward: upstream history rewritten → the safe path is
    # remove + re-add, never a merge commit the engine cannot reason about.
    if not _git_ok(src, "merge-base", "--is-ancestor", "HEAD", remote):
        raise ValueError(
            f"origin/{ref} is not a fast-forward of the installed commit — "
            "refusing; remove and re-add if you trust the new history"
        )
    diff = _git_out(src, "--no-pager", "diff", "--name-status", "HEAD", remote)
    new_commit = _git_out(src, "rev-parse", remote)
    return {"id": plugin_id, "dir": src, "ref": ref, "old_commit": old_commit,
            "new_commit": new_commit, "diff": diff, "remote": remote}


def update_apply(plugin_id: str, preview: dict[str, Any]) -> dict[str, Any]:
    """Apply a previewed update: merge/replace, validate through the loader, redeploy."""
    src: Path = preview["dir"]
    old_commit: str = preview["old_commit"]
    subpath: str = preview.get("subpath", "")
    staged_repo: Path | None = preview.get("staged_repo")

    if subpath:
        if staged_repo is None or not staged_repo.is_dir():
            raise ValueError(f"missing staged repository for '{plugin_id}'")
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
        backup = get_env().data_dir / _STAGING_NAME / f"bak-{plugin_id}-{stamp}"
        try:
            sub_src = _resolve_safe_subpath(staged_repo, subpath)
            backup.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(src), str(backup))
            try:
                shutil.copytree(
                    sub_src, src,
                    ignore=shutil.ignore_patterns(".git", "__pycache__"),
                )
                _invalidate()
                catalog.load_plugin(plugin_id)
            except Exception as exc:
                shutil.rmtree(src, ignore_errors=True)
                shutil.move(str(backup), str(src))
                _invalidate()
                raise ValueError(
                    f"validation failed — rolled back to {old_commit[:8]}: {exc}"
                ) from exc
            origin = store.get_source(plugin_id) or {}
            store.set_source(
                plugin_id,
                url=str(origin.get("url", "")),
                ref=str(preview["ref"]),
                commit=str(preview.get("new_commit") or _git_out(staged_repo, "rev-parse", "HEAD")),
                subpath=subpath,
            )
            _invalidate()
        finally:
            if backup.exists():
                shutil.rmtree(backup, ignore_errors=True)
            if staged_repo.exists():
                shutil.rmtree(staged_repo, ignore_errors=True)
    else:
        remote: str = preview["remote"]
        if not _git_ok(src, "merge", "--ff-only", "--quiet", remote):
            raise ValueError(f"fast-forward merge failed for '{plugin_id}'")
        _invalidate()
        try:
            catalog.load_plugin(plugin_id)
        except Exception as exc:
            if not _git_ok(src, "reset", "--hard", old_commit):
                log_msg("ERROR", f"rollback also failed for '{plugin_id}'; manual fix needed")
                raise ValueError(f"validation failed AND rollback failed: {exc}") from exc
            _invalidate()
            raise ValueError(
                f"validation failed — rolled back to {old_commit[:8]}: {exc}"
            ) from exc
        origin = store.get_source(plugin_id) or {}
        store.set_source(
            plugin_id, url=str(origin.get("url", "")),
            ref=str(preview["ref"]), commit=_git_out(src, "rev-parse", "HEAD"),
        )
        _invalidate()
    redeployed = False
    rec = store.get_plugin(plugin_id)
    if rec and rec.get("state") == "enabled":
        from nyxuri.system.pkg import plugin_package_installer

        # form=None short-circuits at "already-enabled"; re-apply means
        # re-applying with the CURRENT form choice — the
        # single activation pipeline, never a private redeploy path.
        form = rec.get("form") or "default"
        engine.plugin_on(
            plugin_id, form=form, install_packages=plugin_package_installer
        )
        redeployed = True
    return {"id": plugin_id, "applied": True, "redeployed": redeployed}


# --- inspection & batch operations --------------------------------------------


def third_party_ids() -> list[str]:
    """Sorted list of installed third-party plugin ids."""
    return [
        pid for pid in catalog.plugin_ids()
        if catalog.plugin_origin(pid) == "third-party"
    ]


def describe_sources() -> dict[str, dict[str, Any]]:
    """Return enriched origin metadata for every installed third-party plugin."""
    raw_sources = store.all_sources()
    repo_by_url: dict[str, str] = {}
    try:
        from nyxuri.deploy import repos

        for r in repos.list_repos(include_disabled=True):
            u = str(r.get("url") or "").strip().rstrip("/")
            if u and u not in repo_by_url:
                repo_by_url[u] = r["slug"]
    except Exception:
        pass

    out: dict[str, dict[str, Any]] = {}
    for pid in third_party_ids():
        src = catalog.plugin_dir(pid)
        rec = dict(raw_sources.get(pid) or {})
        url = str(rec.get("url") or "")
        subpath = str(rec.get("subpath") or "")
        is_git = bool(src is not None and (src / ".git").exists())
        dirty = bool(is_git and _git_out(src, "status", "--porcelain"))
        commit = str(rec.get("commit") or "")
        if not commit and is_git and src is not None:
            commit = _git_out(src, "rev-parse", "HEAD")
        norm_url = url.strip().rstrip("/")
        is_subpath_git = bool(subpath and commit)
        out[pid] = {
            "id": pid,
            "url": url,
            "ref": str(rec.get("ref") or ""),
            "commit": commit,
            "subpath": subpath,
            "added": str(rec.get("added") or ""),
            "is_git": is_git or is_subpath_git,
            "dirty": dirty,
            "local_only": not (is_git or is_subpath_git),
            "repo_slug": repo_by_url.get(norm_url, ""),
        }
    return out


def check_updates(plugin_id: str = "") -> list[dict[str, Any]]:
    """Non-mutating update check for one or all installed third-party plugins."""
    if plugin_id:
        require_third_party(plugin_id)
        targets = [plugin_id]
    else:
        targets = third_party_ids()

    results: list[dict[str, Any]] = []
    for pid in targets:
        origin = store.get_source(pid) or {}
        src = catalog.plugin_dir(pid)
        subpath = str(origin.get("subpath") or "")
        is_git = bool(src is not None and (src / ".git").exists())
        is_subpath_git = bool(subpath and origin.get("commit") and origin.get("url"))
        if not (is_git or is_subpath_git):
            results.append(
                {
                    "id": pid,
                    "has_update": False,
                    "local_only": True,
                    "old_commit": str(origin.get("commit") or ""),
                    "new_commit": "",
                    "ref": str(origin.get("ref") or ""),
                    "subpath": subpath,
                    "url": str(origin.get("url") or ""),
                    "diff_files": [],
                    "error": "",
                }
            )
            continue

        preview: dict[str, Any] | None = None
        try:
            preview = update(pid)
            diff_text = str(preview.get("diff") or "").strip()
            diff_files = [ln for ln in diff_text.splitlines() if ln.strip()]
            results.append(
                {
                    "id": pid,
                    "has_update": bool(diff_files),
                    "local_only": False,
                    "old_commit": str(preview.get("old_commit") or ""),
                    "new_commit": str(preview.get("new_commit") or ""),
                    "ref": str(preview.get("ref") or ""),
                    "subpath": str(preview.get("subpath") or ""),
                    "url": str(origin.get("url") or ""),
                    "diff_files": diff_files,
                    "error": "",
                }
            )
        except (KeyError, ValueError, OSError) as exc:
            results.append(
                {
                    "id": pid,
                    "has_update": False,
                    "local_only": False,
                    "old_commit": str(origin.get("commit") or ""),
                    "new_commit": "",
                    "ref": str(origin.get("ref") or ""),
                    "subpath": subpath,
                    "url": str(origin.get("url") or ""),
                    "diff_files": [],
                    "error": str(exc),
                }
            )
        finally:
            if preview is not None:
                staged_repo = preview.get("staged_repo")
                if isinstance(staged_repo, Path) and staged_repo.exists():
                    shutil.rmtree(staged_repo, ignore_errors=True)
    return results


def update_all(*, only_ids: list[str] | None = None) -> list[dict[str, Any]]:
    """Update all git-managed third-party plugins; failures never block peers."""
    targets = list(only_ids) if only_ids is not None else third_party_ids()
    results: list[dict[str, Any]] = []
    for pid in targets:
        origin = store.get_source(pid) or {}
        src = catalog.plugin_dir(pid)
        subpath = str(origin.get("subpath") or "")
        is_git = bool(src is not None and (src / ".git").exists())
        is_subpath_git = bool(subpath and origin.get("commit") and origin.get("url"))
        if not (is_git or is_subpath_git):
            results.append({"id": pid, "status": "skipped", "reason": "local-only"})
            continue
        preview: dict[str, Any] | None = None
        try:
            preview = update(pid)
            diff_text = str(preview.get("diff") or "").strip()
            if not diff_text:
                staged_repo = preview.get("staged_repo")
                if isinstance(staged_repo, Path) and staged_repo.exists():
                    shutil.rmtree(staged_repo, ignore_errors=True)
                results.append({"id": pid, "status": "up-to-date", "ref": preview.get("ref", "")})
                continue
            preview_ref = str(preview.get("ref") or "")
            applied = update_apply(pid, preview)
            preview = None  # consumed (and cleaned) by update_apply
            results.append(
                {
                    "id": pid,
                    "status": "updated",
                    "ref": preview_ref,
                    "redeployed": bool(applied.get("redeployed", False)),
                }
            )
        except (KeyError, ValueError, OSError) as exc:
            if preview is not None:
                staged_repo = preview.get("staged_repo")
                if isinstance(staged_repo, Path) and staged_repo.exists():
                    shutil.rmtree(staged_repo, ignore_errors=True)
            results.append({"id": pid, "status": "error", "error": str(exc)})
    return results
