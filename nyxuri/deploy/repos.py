"""Plugin repository (registry) management: subscribe, cache, discover.

Contract: plugin-model.md §5 + manifest-schema.md. Repositories are kept
under ``state.json["repos"]`` (separate from ``state.json["sources"]`` which
tracks installed plugin origins). Cached git mirrors live in
``data_dir/repos/<slug>/`` — never inside ``env.cache_dir`` because in
standalone mode ``cache_dir`` IS ``repo_dir``.

The built-in ``official`` repository is an **optional preset** (default
disabled, never auto-fetched, freely disableable, editable, removable, and
restorable). Removing a repository drops only the subscription and mirror
cache — already-installed plugins stay intact under ``data_dir/plugins/``.
"""

from __future__ import annotations

import fcntl
import os
import re
import shutil
import time
import tomllib
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

from nyxuri.deploy import catalog
from nyxuri.deploy.sources import is_valid_plugin_id
from nyxuri.state import store
from nyxuri.system.env import assert_contained, get_env, is_safe_leaf_name, log_msg, timed_run

OFFICIAL_SLUG = "official"
OFFICIAL_REPO: dict[str, Any] = {
    "slug": OFFICIAL_SLUG,
    "name": "Official Community Plugins",
    "url": "https://github.com/ech678/nyxuri-plugins",
    "kind": "git",
    "ref": "",
    "enabled": False,  # optional preset only — never forced or auto-fetched
    "official": True,
}

REPO_TTL_SECONDS = 300.0
_SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,31}$")
_SKIP_DIRS = frozenset({".git", ".github", "__pycache__"})
_SCHEMA_VERSION = 1
_RESERVED_PREFIXES = ("shell.", "nyxuri.")


# --- paths & locks ------------------------------------------------------------


def repos_root() -> Path:
    return get_env().data_dir / "repos"


def repo_cache_dir(slug: str) -> Path:
    return repos_root() / slug


def _stamp_path(slug: str) -> Path:
    return repos_root() / f"{slug}.pulled"


def _safe_rmtree(path: Path | None) -> None:
    """Delete ``path`` strictly if it is a proper descendant of ``repos_root()``."""
    if path is None:
        return
    try:
        root = repos_root().resolve()
        target = path.resolve()
    except OSError:
        return
    if target == root or not target.is_relative_to(root):
        log_msg("ERROR", f"refusing to rmtree path outside repos root: {target}")
        return
    if target.exists():
        shutil.rmtree(target, ignore_errors=True)


@contextmanager
def _repos_lock():
    root = repos_root()
    root.mkdir(parents=True, exist_ok=True)
    handle = None
    try:
        handle = open(root / ".repos.lock", "a+")
        fcntl.flock(handle, fcntl.LOCK_EX)
    except OSError:
        if handle is not None:
            handle.close()
        handle = None
    try:
        yield
    finally:
        if handle is not None:
            handle.close()


# --- validation & git helpers -------------------------------------------------


def is_valid_slug(slug: str) -> bool:
    return isinstance(slug, str) and bool(_SLUG_RE.match(slug))


def _normalize_url(url: str) -> str:
    raw = str(url or "").strip()
    if not raw:
        raise ValueError("repository URL or path is required")
    local = Path(raw).expanduser()
    if local.exists():
        return str(local.resolve())
    parsed = urlparse(raw)
    if parsed.scheme in ("http", "https") and (parsed.username or parsed.password):
        raise ValueError("repository URL must not contain credentials")
    if parsed.password is not None:
        raise ValueError("repository URL must not contain credentials")
    return raw.rstrip("/")


def _infer_kind(url: str, explicit: str = "") -> str:
    if explicit:
        if explicit not in ("git", "path"):
            raise ValueError(f"invalid repository kind '{explicit}' (must be 'git' or 'path')")
        return explicit
    local = Path(url).expanduser()
    if local.is_dir():
        return "path"
    return "git"


def _git_env() -> dict[str, str]:
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def _git(dir_: Path, *args: str, timeout: float = 60):
    return timed_run(
        ["git", "-C", str(dir_), *args],
        timeout,
        capture_output=True,
        text=True,
        check=False,
        env=_git_env(),
    )


def _git_out(dir_: Path, *args: str, timeout: float = 60) -> str:
    res = _git(dir_, *args, timeout=timeout)
    return (res.stdout or "").strip() if res is not None and res.returncode == 0 else ""


def _git_err(res) -> str:
    if res is None:
        return "timed out"
    lines = (res.stderr or res.stdout or "").strip().splitlines()
    return lines[-1] if lines else "unknown git error"


def _is_fresh(slug: str, ttl: float = REPO_TTL_SECONDS) -> bool:
    if ttl <= 0:
        return False
    stamp = _stamp_path(slug)
    try:
        age = time.time() - stamp.stat().st_mtime
    except OSError:
        return False
    return 0 <= age < ttl


def _touch_stamp(slug: str) -> None:
    stamp = _stamp_path(slug)
    try:
        stamp.parent.mkdir(parents=True, exist_ok=True)
        stamp.write_bytes(b"")
        now = time.time()
        os.utime(stamp, (now, now))
    except OSError:
        pass


def _purge_cache(slug: str) -> None:
    if not is_valid_slug(slug):
        return
    _safe_rmtree(repo_cache_dir(slug))
    _stamp_path(slug).unlink(missing_ok=True)


def _last_pulled_iso(slug: str) -> str:
    stamp = _stamp_path(slug)
    try:
        mtime = stamp.stat().st_mtime
    except OSError:
        return ""
    return datetime.fromtimestamp(mtime, tz=timezone.utc).isoformat(timespec="seconds")


def _same_url(a: str, b: str) -> bool:
    return a.strip().rstrip("/") == b.strip().rstrip("/")


def _effective_url(repo: dict[str, Any]) -> str:
    return str(repo.get("url") or "").strip()


# --- repository registry CRUD -------------------------------------------------


def _raw_repo_map() -> dict[str, dict[str, Any]]:
    """Merge optional official preset (read-only) with persisted repos."""
    persisted = store.all_repos()
    out: dict[str, dict[str, Any]] = {}
    if OFFICIAL_SLUG not in persisted and not store.is_official_repo_removed():
        out[OFFICIAL_SLUG] = dict(OFFICIAL_REPO)
    for slug in sorted(persisted):
        rec = dict(persisted[slug])
        rec["slug"] = slug
        rec.setdefault("name", slug)
        rec.setdefault("kind", "git")
        rec.setdefault("ref", "")
        rec.setdefault("enabled", True)
        rec["official"] = slug == OFFICIAL_SLUG
        out[slug] = rec
    return out


def _require_repo(slug: str) -> dict[str, Any]:
    repos = _raw_repo_map()
    if slug not in repos:
        raise KeyError(slug)
    return repos[slug]


def _enrich_repo(repo: dict[str, Any]) -> dict[str, Any]:
    slug = repo["slug"]
    kind = repo.get("kind", "git")
    cdir = Path(repo["url"]).expanduser() if kind == "path" else repo_cache_dir(slug)
    cached = cdir.is_dir()
    plugin_count = 0
    installed_count = 0
    if cached:
        try:
            entries = discover_repo(slug, _repo_override=repo)
            plugin_count = len(entries)
            installed_ids = set(catalog.plugin_ids())
            installed_count = sum(1 for e in entries if e["id"] in installed_ids)
        except Exception:
            pass
    return {
        "slug": slug,
        "name": repo.get("name") or slug,
        "url": repo.get("url", ""),
        "kind": kind,
        "ref": repo.get("ref", ""),
        "enabled": bool(repo.get("enabled", False)),
        "official": bool(repo.get("official", False)),
        "persisted": store.get_repo(slug) is not None,
        "added": repo.get("added", ""),
        "updated": repo.get("updated", ""),
        "cache_dir": str(cdir),
        "cached": cached,
        "last_pulled": _last_pulled_iso(slug) if kind == "git" else "",
        "plugin_count": plugin_count,
        "installed_count": installed_count,
    }


def list_repos(*, include_disabled: bool = True) -> list[dict[str, Any]]:
    """List repositories ordered with official first, then slug ascending."""
    raw = _raw_repo_map()
    slugs = sorted(raw, key=lambda s: (0 if s == OFFICIAL_SLUG else 1, s))
    out: list[dict[str, Any]] = []
    for slug in slugs:
        repo = raw[slug]
        if not include_disabled and not repo.get("enabled", False):
            continue
        out.append(_enrich_repo(repo))
    return out


def get_repo_info(slug: str) -> dict[str, Any]:
    return _enrich_repo(_require_repo(slug))


def official_repo_available() -> bool:
    """True when the official preset is absent (deleted) and can be restored."""
    return OFFICIAL_SLUG not in _raw_repo_map()


def add_repo(
    slug: str,
    url: str = "",
    *,
    name: str = "",
    ref: str = "",
    kind: str = "",
    enabled: bool = True,
) -> dict[str, Any]:
    slug = str(slug or "").strip()
    if not is_valid_slug(slug):
        raise ValueError(
            f"invalid repository slug '{slug}': use 1-32 lowercase letters, digits, or hyphens"
        )
    if not url and slug == OFFICIAL_SLUG:
        url = OFFICIAL_REPO["url"]
        name = name or OFFICIAL_REPO["name"]
    norm_url = _normalize_url(url)
    repo_kind = _infer_kind(norm_url, kind)
    if repo_kind == "path" and not Path(norm_url).is_dir():
        raise ValueError(f"local repository directory not found: {norm_url}")

    persisted = store.all_repos()
    if slug in persisted:
        raise ValueError(f"repository '{slug}' already exists")
    for other_slug, other in persisted.items():
        if _same_url(str(other.get("url", "")), norm_url):
            raise ValueError(f"repository '{other_slug}' already uses URL '{norm_url}'")

    # Restoring the official preset clears its dismissed tombstone.
    if slug == OFFICIAL_SLUG:
        store.set_official_repo_removed(False)

    rec = store.set_repo(
        slug,
        url=norm_url,
        name=name.strip() or slug,
        kind=repo_kind,
        ref=ref.strip(),
        enabled=bool(enabled),
    )
    rec["slug"] = slug
    rec["official"] = slug == OFFICIAL_SLUG
    return _enrich_repo(rec)


def edit_repo(
    slug: str,
    *,
    name: str | None = None,
    url: str | None = None,
    ref: str | None = None,
) -> dict[str, Any]:
    current = _require_repo(slug)
    new_name = current.get("name", slug) if name is None else (name.strip() or slug)
    new_url = current.get("url", "") if url is None else _normalize_url(url)
    new_ref = current.get("ref", "") if ref is None else ref.strip()
    new_kind = _infer_kind(new_url) if url is not None else current.get("kind", "git")

    url_changed = not _same_url(new_url, current.get("url", ""))
    if url_changed:
        for other_slug, other in _raw_repo_map().items():
            if other_slug != slug and _same_url(str(other.get("url", "")), new_url):
                raise ValueError(f"repository '{other_slug}' already uses URL '{new_url}'")
        _purge_cache(slug)

    if slug == OFFICIAL_SLUG:
        store.set_official_repo_removed(False)

    rec = store.set_repo(
        slug,
        url=new_url,
        name=new_name,
        kind=new_kind,
        ref=new_ref,
        enabled=bool(current.get("enabled", False)),
        added=current.get("added") or None,
    )
    rec["slug"] = slug
    rec["official"] = slug == OFFICIAL_SLUG
    return _enrich_repo(rec)


def set_repo_enabled(slug: str, enabled: bool) -> dict[str, Any]:
    current = _require_repo(slug)
    if slug == OFFICIAL_SLUG:
        store.set_official_repo_removed(False)
    rec = store.set_repo(
        slug,
        url=current.get("url", ""),
        name=current.get("name", slug),
        kind=current.get("kind", "git"),
        ref=current.get("ref", ""),
        enabled=bool(enabled),
        added=current.get("added") or None,
    )
    rec["slug"] = slug
    rec["official"] = slug == OFFICIAL_SLUG
    return _enrich_repo(rec)


def remove_repo(slug: str, *, purge_cache: bool = True) -> dict[str, Any]:
    current = _require_repo(slug)
    store.remove_repo(slug)
    if slug == OFFICIAL_SLUG:
        store.set_official_repo_removed(True)
    if purge_cache:
        _purge_cache(slug)
    return {
        "slug": slug,
        "name": current.get("name", slug),
        "removed": True,
        "official": slug == OFFICIAL_SLUG,
        "cache_purged": purge_cache,
    }


# --- cache sync ---------------------------------------------------------------


def refresh_repo(slug: str, *, force: bool = False, ttl: float = REPO_TTL_SECONDS) -> dict[str, Any]:
    repo = _require_repo(slug)
    kind = repo.get("kind", "git")
    url = _effective_url(repo)
    ref = str(repo.get("ref", "")).strip()

    if kind == "path":
        p = Path(url).expanduser()
        if not p.is_dir():
            raise ValueError(f"local repository directory not found: {p}")
        return {
            "slug": slug,
            "ok": True,
            "kind": "path",
            "skipped": False,
            "fresh": True,
            "commit": "",
            "cache_dir": str(p),
        }

    with _repos_lock():
        cdir = repo_cache_dir(slug)
        if cdir.is_dir():
            origin = _git_out(cdir, "remote", "get-url", "origin")
            if not origin or not _same_url(origin, url):
                log_msg("INFO", f"repo '{slug}' origin changed ({origin!r} -> {url!r}); re-cloning")
                _purge_cache(slug)

        if cdir.is_dir() and (cdir / ".git").exists():
            if not force and _is_fresh(slug, ttl=ttl):
                return {
                    "slug": slug,
                    "ok": True,
                    "kind": "git",
                    "skipped": True,
                    "fresh": True,
                    "commit": _git_out(cdir, "rev-parse", "HEAD"),
                    "cache_dir": str(cdir),
                }
            target_ref = ref or _git_out(cdir, "rev-parse", "--abbrev-ref", "HEAD")
            fetch_args = ["fetch", "--quiet", "origin"]
            if target_ref and target_ref != "HEAD":
                fetch_args.append(target_ref)
            res = _git(cdir, *fetch_args, timeout=120)
            if res is None or res.returncode != 0:
                raise ValueError(f"git fetch failed for repo '{slug}': {_git_err(res)}")
            if target_ref and target_ref != "HEAD":
                merge_res = _git(cdir, "merge", "--ff-only", "--quiet", f"origin/{target_ref}")
                if merge_res is None or merge_res.returncode != 0:
                    reset_res = _git(cdir, "reset", "--hard", f"origin/{target_ref}")
                    if reset_res is None or reset_res.returncode != 0:
                        raise ValueError(f"failed to advance repo '{slug}': {_git_err(merge_res)}")
            else:
                reset_res = _git(cdir, "reset", "--hard", "FETCH_HEAD")
                if reset_res is None or reset_res.returncode != 0:
                    raise ValueError(f"failed to advance repo '{slug}': {_git_err(reset_res)}")
            _touch_stamp(slug)
            now_iso = datetime.now(timezone.utc).isoformat(timespec="seconds")
            if store.get_repo(slug) is not None:
                store.set_repo(
                    slug,
                    url=url,
                    name=repo.get("name", slug),
                    kind=kind,
                    ref=ref,
                    enabled=bool(repo.get("enabled", False)),
                    updated=now_iso,
                    added=repo.get("added") or None,
                )
            return {
                "slug": slug,
                "ok": True,
                "kind": "git",
                "skipped": False,
                "fresh": False,
                "commit": _git_out(cdir, "rev-parse", "HEAD"),
                "cache_dir": str(cdir),
            }

        # Initial clone into staging directory then atomic move.
        repos_root().mkdir(parents=True, exist_ok=True)
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
        staging: Path | None = repos_root() / f".stage-{slug}-{stamp}"
        try:
            cmd = ["git", "clone", "--quiet", "--depth", "1"]
            if ref:
                cmd.extend(["--branch", ref])
            cmd.extend([url, str(staging)])
            res = timed_run(
                cmd, 120, capture_output=True, text=True, check=False, env=_git_env()
            )
            if res is None or res.returncode != 0:
                raise ValueError(f"git clone failed for repo '{slug}': {_git_err(res)}")
            _safe_rmtree(cdir)
            shutil.move(str(staging), str(cdir))
            staging = None  # moved — never touch in finally
            _touch_stamp(slug)
            now_iso = datetime.now(timezone.utc).isoformat(timespec="seconds")
            if store.get_repo(slug) is not None:
                store.set_repo(
                    slug,
                    url=url,
                    name=repo.get("name", slug),
                    kind=kind,
                    ref=ref,
                    enabled=bool(repo.get("enabled", False)),
                    updated=now_iso,
                    added=repo.get("added") or None,
                )
            return {
                "slug": slug,
                "ok": True,
                "kind": "git",
                "skipped": False,
                "fresh": False,
                "commit": _git_out(cdir, "rev-parse", "HEAD"),
                "cache_dir": str(cdir),
            }
        finally:
            _safe_rmtree(staging)


def refresh_all(*, force: bool = False, include_disabled: bool = False) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    for slug, repo in sorted(_raw_repo_map().items(), key=lambda kv: (0 if kv[0] == OFFICIAL_SLUG else 1, kv[0])):
        if not include_disabled and not repo.get("enabled", False):
            continue
        try:
            results.append(refresh_repo(slug, force=force))
        except (KeyError, ValueError, OSError) as exc:
            results.append({"slug": slug, "ok": False, "error": str(exc)})
    return results


# --- catalog discovery --------------------------------------------------------


def _str_list(value: Any) -> list[str]:
    if not isinstance(value, list):
        return []
    return [str(v).strip() for v in value if isinstance(v, str) and v.strip()]


def _safe_subpath(subpath: str) -> str:
    raw = str(subpath or "").strip().strip("/")
    if not raw:
        return ""
    if "\\" in raw:
        return ""
    parts = [p for p in raw.split("/") if p]
    if not parts or any(not is_safe_leaf_name(p) or p in (".git", ".github") for p in parts):
        return ""
    return "/".join(parts)


def _check_compat(data: dict[str, Any], pid: str) -> tuple[bool, str]:
    if data.get("schemaVersion") != _SCHEMA_VERSION:
        return False, f"unsupported schemaVersion: {data.get('schemaVersion')}"
    if not is_valid_plugin_id(pid) or pid.startswith(_RESERVED_PREFIXES):
        return False, f"invalid or reserved plugin id '{pid}'"
    if data.get("post_install") or data.get("post_remove"):
        return False, "lifecycle hooks are not accepted in third-party plugins"
    return True, ""


def _entry_from_manifest(
    mpath: Path,
    repo: dict[str, Any],
    *,
    subpath: str = "",
) -> dict[str, Any] | None:
    try:
        with open(mpath, "rb") as fh:
            data = tomllib.load(fh)
    except (OSError, tomllib.TOMLDecodeError) as exc:
        log_msg("WARN", f"failed to parse manifest {mpath}: {exc}")
        return None
    pid = str(data.get("id") or "").strip()
    if not pid:
        return None
    compatible, error = _check_compat(data, pid)
    raw_desc = data.get("description", "")
    description = raw_desc if isinstance(raw_desc, (str, dict)) else ""
    label = data.get("label") or pid
    kinds = _str_list(data.get("kinds"))
    category = str(data.get("category") or "").strip()
    tags = _str_list(data.get("tags"))
    support = str(data.get("support") or ("official" if repo.get("official") else "community"))
    return {
        "id": pid,
        "name": str(label),
        "description": description,
        "category": category,
        "tags": tags,
        "kinds": kinds,
        "version": str(data.get("version") or ""),
        "author": str(data.get("author") or ""),
        "url": repo.get("url", ""),
        "subpath": subpath,
        "ref": str(repo.get("ref") or ""),
        "support": support,
        "deprecated": False,
        "compatible": compatible,
        "error": error,
        "repo_slug": repo["slug"],
        "repo_name": repo.get("name", repo["slug"]),
        "official": bool(repo.get("official", False)),
        "repo_kind": repo.get("kind", "git"),
    }


def _split_source(raw_source: str, explicit_subpath: str = "") -> tuple[str, str, str]:
    """Split ``url#subpath`` (unless explicit subpath given) and validate subpath.

    Returns ``(url, subpath, error)``. Empty ``error`` means valid.
    """
    src = str(raw_source or "").strip()
    raw_sub = str(explicit_subpath or "").strip()
    if not raw_sub and "#" in src and not Path(src).expanduser().exists():
        src, raw_sub = src.rsplit("#", 1)
        src = src.strip()
    if not src:
        return "", "", "missing repository URL"
    subpath = ""
    if raw_sub:
        subpath = _safe_subpath(raw_sub)
        if not subpath:
            return src, "", f"unsafe subpath '{raw_sub}'"
    return src, subpath, ""


def _read_local_manifest_meta(root: Path, resolved_root: Path, subpath: str) -> dict[str, Any]:
    """Read optional enrichment fields from ``<root>/<subpath>/manifest.toml``."""
    cur = root
    for part in subpath.split("/"):
        cur = cur / part
        if cur.is_symlink():
            return {}
    mpath = cur / "manifest.toml"
    if not mpath.is_file() or mpath.is_symlink():
        return {}
    try:
        assert_contained(mpath, resolved_root)
        with open(mpath, "rb") as fh:
            data = tomllib.load(fh)
        return data if isinstance(data, dict) else {}
    except (ValueError, OSError, tomllib.TOMLDecodeError):
        return {}


def _parse_index_toml(
    ipath: Path,
    repo: dict[str, Any],
    *,
    root: Path,
    resolved_root: Path,
) -> list[dict[str, Any]]:
    """Parse ``registry.toml`` (``[[plugins]]``) or ``catalog.toml`` (``[[plugin]]``)."""
    with open(ipath, "rb") as fh:
        doc = tomllib.load(fh)
    top_schema = doc.get("schemaVersion", _SCHEMA_VERSION)
    rows = doc.get("plugins")
    if not isinstance(rows, list):
        rows = doc.get("plugin")
    if not isinstance(rows, list):
        return []
    entries: list[dict[str, Any]] = []
    for row in rows:
        if not isinstance(row, dict):
            continue
        pid = str(row.get("id") or "").strip()
        if not pid:
            continue
        schema_ver = row.get("schemaVersion", top_schema)
        compatible, error = _check_compat(
            {
                "schemaVersion": schema_ver,
                "post_install": row.get("post_install"),
                "post_remove": row.get("post_remove"),
            },
            pid,
        )
        raw_source = str(row.get("source") or row.get("url") or repo.get("url") or "").strip()
        raw_sub = str(row.get("subpath") or row.get("path") or "").strip()
        url, subpath, src_err = _split_source(raw_source, raw_sub)
        if src_err and compatible:
            compatible, error = False, src_err

        external = bool(row.get("external", False))
        local_meta: dict[str, Any] = {}
        if not external and subpath:
            local_meta = _read_local_manifest_meta(root, resolved_root, subpath)

        raw_desc = row.get("description")
        if not raw_desc:
            raw_desc = local_meta.get("description", "")
        description = raw_desc if isinstance(raw_desc, (str, dict)) else ""
        category = str(row.get("category") or local_meta.get("category") or "").strip()
        tags = _str_list(row.get("tags")) or _str_list(local_meta.get("tags"))
        kinds = _str_list(row.get("kinds")) or _str_list(local_meta.get("kinds"))
        support = str(
            row.get("support")
            or local_meta.get("support")
            or ("official" if repo.get("official") else "community")
        )
        entries.append(
            {
                "id": pid,
                "name": str(row.get("label") or row.get("name") or local_meta.get("label") or pid),
                "description": description,
                "category": category,
                "tags": tags,
                "kinds": kinds,
                "version": str(row.get("version") or local_meta.get("version") or ""),
                "author": str(row.get("author") or local_meta.get("author") or ""),
                "url": url,
                "subpath": subpath,
                "ref": str(row.get("ref") or repo.get("ref") or ""),
                "external": external,
                "origin": str(row.get("origin") or ""),
                "target": str(row.get("target") or local_meta.get("target") or ""),
                "support": support,
                "deprecated": bool(row.get("deprecated", False)),
                "compatible": compatible,
                "error": error,
                "repo_slug": repo["slug"],
                "repo_name": repo.get("name", repo["slug"]),
                "official": bool(repo.get("official", False)),
                "repo_kind": repo.get("kind", "git"),
            }
        )
    return entries


def _scan_manifest_dir(
    base: Path,
    *,
    resolved_root: Path,
    repo: dict[str, Any],
    subpath_prefix: str = "",
) -> list[dict[str, Any]]:
    if not base.is_dir() or base.is_symlink():
        return []
    out: list[dict[str, Any]] = []
    try:
        children = sorted(base.iterdir(), key=lambda p: p.name)
    except OSError:
        return []
    for child in children:
        if child.is_symlink() or not child.is_dir():
            continue
        if child.name.startswith(".") or child.name in _SKIP_DIRS:
            continue
        mpath = child / "manifest.toml"
        if not mpath.is_file() or mpath.is_symlink():
            continue
        try:
            assert_contained(mpath, resolved_root)
        except ValueError:
            continue
        subpath = f"{subpath_prefix}/{child.name}" if subpath_prefix else child.name
        entry = _entry_from_manifest(mpath, repo, subpath=subpath)
        if entry:
            entry["external"] = False
            out.append(entry)
    return out


def discover_repo(
    slug: str,
    *,
    _repo_override: dict[str, Any] | None = None,
) -> list[dict[str, Any]]:
    """Read catalog entries from a repository's local cache or path dir (offline)."""
    repo = _repo_override if _repo_override is not None else _require_repo(slug)
    root = Path(repo["url"]).expanduser() if repo.get("kind") == "path" else repo_cache_dir(slug)
    if not root.is_dir():
        return []
    resolved_root = root.resolve()

    # 1. Explicit index file: registry.toml (nyxuri-plugins) or catalog.toml
    for index_name in ("registry.toml", "catalog.toml"):
        index_file = root / index_name
        if index_file.is_file() and not index_file.is_symlink():
            try:
                return _parse_index_toml(index_file, repo, root=root, resolved_root=resolved_root)
            except (OSError, tomllib.TOMLDecodeError) as exc:
                log_msg("WARN", f"failed to parse {index_name} in repo '{slug}': {exc}")
                return []

    # 2. Single-plugin repository (manifest.toml at top level)
    top_manifest = root / "manifest.toml"
    if top_manifest.is_file() and not top_manifest.is_symlink():
        entry = _entry_from_manifest(top_manifest, repo, subpath="")
        if entry:
            entry["external"] = False
            return [entry]
        return []

    # 3. Zero-config directory scan: flat <dir>/ and split plugins/<dir>/, shell/<dir>/
    seen: set[str] = set()
    entries: list[dict[str, Any]] = []
    for sub in ("", "plugins", "shell"):
        scan_dir = root / sub if sub else root
        for item in _scan_manifest_dir(
            scan_dir, resolved_root=resolved_root, repo=repo, subpath_prefix=sub
        ):
            if item["id"] in seen:
                continue
            seen.add(item["id"])
            entries.append(item)
    return entries


def _description_text(desc: Any) -> str:
    if isinstance(desc, str):
        return desc
    if isinstance(desc, dict):
        return " ".join(str(v) for v in desc.values() if isinstance(v, str))
    return ""


def browse_catalog(
    *,
    repo_slug: str = "",
    query: str = "",
    refresh: bool = False,
    force: bool = False,
    include_disabled: bool = False,
) -> dict[str, Any]:
    """Aggregate catalog entries from repositories (offline unless refresh=True)."""
    raw = _raw_repo_map()
    errors: list[dict[str, str]] = []
    if repo_slug:
        if repo_slug not in raw:
            raise KeyError(repo_slug)
        target_slugs = [repo_slug]
    else:
        target_slugs = sorted(
            raw, key=lambda s: (0 if s == OFFICIAL_SLUG else 1, s)
        )
        if not include_disabled:
            target_slugs = [s for s in target_slugs if raw[s].get("enabled", False)]

    if refresh:
        for slug in target_slugs:
            try:
                refresh_repo(slug, force=force)
            except (KeyError, ValueError, OSError) as exc:
                errors.append({"slug": slug, "error": str(exc)})

    installed_ids = set(catalog.plugin_ids())
    plugin_records = store.all_plugins()
    source_records = store.all_sources()

    seen: set[str] = set()
    entries: list[dict[str, Any]] = []
    needle = query.strip().lower()

    for slug in target_slugs:
        repo = raw[slug]
        for item in discover_repo(slug, _repo_override=repo):
            pid = item["id"]
            if pid in seen:
                continue
            if needle:
                haystack = " ".join(
                    [
                        pid,
                        item.get("name", ""),
                        _description_text(item.get("description", "")),
                        item.get("category", ""),
                        " ".join(item.get("tags", [])),
                        item.get("author", ""),
                        slug,
                    ]
                ).lower()
                if needle not in haystack:
                    continue
            seen.add(pid)
            rec = plugin_records.get(pid) or {}
            src = source_records.get(pid) or {}
            enriched = dict(item)
            enriched["installed"] = pid in installed_ids
            enriched["enabled"] = rec.get("state") == "enabled"
            enriched["installed_commit"] = str(src.get("commit") or "")
            enriched["installed_url"] = str(src.get("url") or "")
            enriched["installed_subpath"] = str(src.get("subpath") or "")
            entries.append(enriched)

    return {
        "entries": entries,
        "repos": [_enrich_repo(raw[s]) for s in target_slugs],
        "errors": errors,
        "official_available": official_repo_available(),
    }


def resolve_install_spec(spec: str) -> dict[str, str] | None:
    """Resolve ``<repo>/<plugin-id>`` or unambiguous ``<plugin-id>`` from catalogs."""
    raw_spec = str(spec or "").strip()
    if not raw_spec or "://" in raw_spec or raw_spec.startswith(("git@", "/", "./", "../", "~")):
        return None
    if Path(raw_spec).expanduser().exists():
        return None

    raw = _raw_repo_map()
    if "/" in raw_spec:
        slug, pid = raw_spec.split("/", 1)
        if not slug or not pid or slug not in raw:
            return None
        for entry in discover_repo(slug, _repo_override=raw[slug]):
            if entry["id"] == pid:
                if not entry["compatible"]:
                    raise ValueError(f"plugin '{pid}' is incompatible: {entry['error']}")
                return {
                    "id": pid,
                    "url": entry["url"],
                    "subpath": entry["subpath"],
                    "ref": entry["ref"],
                    "repo_slug": slug,
                }
        return None

    matches: list[dict[str, Any]] = []
    for slug in sorted(raw, key=lambda s: (0 if s == OFFICIAL_SLUG else 1, s)):
        if not raw[slug].get("enabled", False):
            continue
        for entry in discover_repo(slug, _repo_override=raw[slug]):
            if entry["id"] == raw_spec:
                matches.append(entry)
    if not matches:
        return None
    chosen = matches[0]
    if not chosen["compatible"]:
        raise ValueError(f"plugin '{raw_spec}' is incompatible: {chosen['error']}")
    return {
        "id": chosen["id"],
        "url": chosen["url"],
        "subpath": chosen["subpath"],
        "ref": chosen["ref"],
        "repo_slug": chosen["repo_slug"],
    }
