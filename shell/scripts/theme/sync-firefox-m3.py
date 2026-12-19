#!/usr/bin/env python3
"""Distribute Nyxuri-rendered Firefox Material You stylesheets to Gecko profiles.

Template rendering stays exclusively in TemplateService (TemplateExpr.js); this
script only copies the rendered CSS files and maintains a marked user.js block.
"""

from __future__ import annotations

import argparse
import configparser
import json
import os
import pathlib
import sys
import tempfile

MANAGED_CHROME_MARKER = "/* Nyxuri Firefox M3 Stylesheet (userChrome.css)"
MANAGED_CONTENT_MARKER = "/* Nyxuri Firefox M3 Content Stylesheet (userContent.css)"
PREF_LINE = 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
BLOCK_BEGIN = "// >>> NYXURI FIREFOX M3 >>>"
BLOCK_END = "// <<< NYXURI FIREFOX M3 <<<"


def _xdg_cache_home() -> pathlib.Path:
    orig = os.environ.get("NYXURI_ORIGINAL_CACHE_HOME", "").strip()
    if orig.startswith("/"):
        return pathlib.Path(orig)
    raw = os.environ.get("XDG_CACHE_HOME", "").strip()
    if raw.endswith("/nyxuri-shell"):
        raw = raw[: -len("/nyxuri-shell")]
    if raw.startswith("/"):
        return pathlib.Path(raw)
    return pathlib.Path.home() / ".cache"


def _default_roots() -> list[pathlib.Path]:
    home = pathlib.Path.home()
    return [
        home / ".config/mozilla/firefox",
        home / ".mozilla/firefox",
        home / ".floorp",
        home / ".librewolf",
    ]


def _is_profile_dir(path: pathlib.Path) -> bool:
    if path.is_symlink() or not path.is_dir():
        return False
    return (path / "prefs.js").is_file() or (path / "times.json").is_file()


def find_firefox_profiles(roots: list[pathlib.Path] | None = None) -> list[pathlib.Path]:
    search_roots = roots if roots is not None else _default_roots()
    profiles: list[pathlib.Path] = []
    seen: set[pathlib.Path] = set()

    def add(p: pathlib.Path) -> None:
        if not _is_profile_dir(p):
            return
        resolved = p.resolve()
        if resolved not in seen:
            seen.add(resolved)
            profiles.append(p)

    for root in search_roots:
        if root.is_symlink() or not root.is_dir():
            continue
        profiles_ini = root / "profiles.ini"
        if profiles_ini.is_file() and not profiles_ini.is_symlink():
            try:
                cp = configparser.ConfigParser()
                cp.read(profiles_ini, encoding="utf-8")
                for section in cp.sections():
                    if section.startswith(("Profile", "Install")):
                        rel_path = cp.get(section, "Path", fallback="")
                        is_rel = cp.get(section, "IsRelative", fallback="1") == "1"
                        if rel_path:
                            cand = (root / rel_path) if is_rel else pathlib.Path(rel_path)
                            add(cand)
            except (OSError, configparser.Error):
                pass
        try:
            for entry in root.iterdir():
                add(entry)
        except OSError:
            pass
    return profiles


def _atomic_write_if_changed(target: pathlib.Path, content: str) -> bool:
    if target.is_symlink():
        return False
    if target.is_file():
        try:
            if target.read_text(encoding="utf-8") == content:
                return False
        except OSError:
            return False
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=target.parent, prefix=f".{target.name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as tmp_file:
            tmp_file.write(content)
        os.replace(tmp_name, target)
        return True
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _strip_managed_block(text: str) -> tuple[str, bool]:
    lines = text.splitlines(keepends=True)
    out: list[str] = []
    in_block = False
    removed = False
    for line in lines:
        stripped = line.rstrip("\r\n")
        if stripped == BLOCK_BEGIN:
            in_block = True
            removed = True
            continue
        if in_block:
            if stripped == BLOCK_END:
                in_block = False
            continue
        out.append(line)
    return "".join(out), removed


def _upsert_user_js(user_js: pathlib.Path) -> None:
    if user_js.is_symlink():
        return
    existing = user_js.read_text(encoding="utf-8") if user_js.is_file() else ""
    base, _ = _strip_managed_block(existing)
    # Remove trailing blank lines added by previous block insertions.
    base = base.rstrip("\r\n")
    block = f"{BLOCK_BEGIN}\n{PREF_LINE}\n{BLOCK_END}\n"
    updated = f"{base}\n\n{block}" if base else block
    _atomic_write_if_changed(user_js, updated)


def _clean_user_js(user_js: pathlib.Path) -> bool:
    if user_js.is_symlink() or not user_js.is_file():
        return False
    existing = user_js.read_text(encoding="utf-8")
    cleaned, removed = _strip_managed_block(existing)
    if not removed:
        return False
    cleaned = cleaned.rstrip("\r\n")
    if cleaned:
        _atomic_write_if_changed(user_js, cleaned + "\n")
    else:
        user_js.unlink()
    return True


def _remove_if_managed(target: pathlib.Path, marker: str) -> bool:
    if target.is_symlink() or not target.is_file():
        return False
    try:
        head = target.read_text(encoding="utf-8")[:256]
    except OSError:
        return False
    if marker not in head:
        return False
    target.unlink()
    return True


def sync_firefox(
    roots: list[pathlib.Path] | None = None,
    cache_dir: pathlib.Path | None = None,
) -> dict[str, object]:
    src_dir = cache_dir if cache_dir is not None else (_xdg_cache_home() / "nyxuri")
    rendered_chrome = src_dir / "firefox-userChrome.css"
    rendered_content = src_dir / "firefox-userContent.css"

    chrome_css = rendered_chrome.read_text(encoding="utf-8") if rendered_chrome.is_file() else ""
    content_css = rendered_content.read_text(encoding="utf-8") if rendered_content.is_file() else ""
    if not chrome_css and not content_css:
        return {"syncedProfiles": [], "skippedProfiles": []}

    synced: list[str] = []
    skipped: list[str] = []
    for profile in find_firefox_profiles(roots=roots):
        chrome_dir = profile / "chrome"
        if chrome_dir.is_symlink():
            skipped.append(str(profile))
            continue
        chrome_dir.mkdir(parents=True, exist_ok=True)
        if chrome_css:
            _atomic_write_if_changed(chrome_dir / "userChrome.css", chrome_css)
        if content_css:
            _atomic_write_if_changed(chrome_dir / "userContent.css", content_css)
        _upsert_user_js(profile / "user.js")
        synced.append(str(profile))

    return {"syncedProfiles": synced, "skippedProfiles": skipped}


def unsync_firefox(roots: list[pathlib.Path] | None = None) -> dict[str, object]:
    cleaned: list[str] = []
    for profile in find_firefox_profiles(roots=roots):
        changed = False
        chrome_dir = profile / "chrome"
        if not chrome_dir.is_symlink() and chrome_dir.is_dir():
            changed |= _remove_if_managed(chrome_dir / "userChrome.css", MANAGED_CHROME_MARKER)
            changed |= _remove_if_managed(chrome_dir / "userContent.css", MANAGED_CONTENT_MARKER)
        changed |= _clean_user_js(profile / "user.js")
        if changed:
            cleaned.append(str(profile))
    return {"cleanedProfiles": cleaned}


def status(roots: list[pathlib.Path] | None = None) -> dict[str, object]:
    profiles = find_firefox_profiles(roots=roots)
    return {
        "firefoxProfiles": len(profiles),
        "profiles": [str(p) for p in profiles],
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Nyxuri Firefox Material You theme sync")
    parser.add_argument("action", choices=("sync-firefox", "unsync-firefox", "status"))
    args = parser.parse_args(argv)

    if args.action == "sync-firefox":
        res = sync_firefox()
    elif args.action == "unsync-firefox":
        res = unsync_firefox()
    else:
        res = status()
    print(json.dumps(res, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
