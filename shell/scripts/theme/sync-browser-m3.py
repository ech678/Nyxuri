#!/usr/bin/env python3
"""Sync Nyxuri Material You palette to Chromium and Firefox/Gecko browsers."""

from __future__ import annotations

import argparse
import configparser
import json
import os
import pathlib
import re
import shutil
import sys
import tomllib

DEFAULT_PALETTE: dict[str, str] = {
    "primary": "#b8c6ed",
    "on_primary": "#21304f",
    "primary_container": "#445273",
    "on_primary_container": "#f2f3ff",
    "secondary": "#c2c6d7",
    "on_secondary": "#2b303d",
    "secondary_container": "#424755",
    "on_secondary_container": "#dbdff1",
    "background": "#131316",
    "on_background": "#e4e2e5",
    "surface": "#131316",
    "on_surface": "#e4e2e5",
    "surface_dim": "#131316",
    "surface_container": "#1f1f22",
    "surface_container_high": "#292a2c",
    "surface_container_highest": "#343437",
    "on_surface_variant": "#c5c6ce",
    "outline": "#8f9098",
    "outline_variant": "#45464e",
}

POLICY_DIRS: tuple[pathlib.Path, ...] = (
    pathlib.Path("/etc/opt/chrome/policies/managed"),
    pathlib.Path("/etc/opt/edge/policies/managed"),
    pathlib.Path("/etc/brave/policies/managed"),
    pathlib.Path("/etc/chromium/policies/managed"),
)

PREF_LINE = 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
COLOR_EXPR_RE = re.compile(
    r"\{\{\s*colors\.([a-z0-9_]+)\.([a-z0-9_]+)\.(hex|rgb_csv)\s*\}\}"
)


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


def _xdg_data_home() -> pathlib.Path:
    raw = os.environ.get("XDG_DATA_HOME", "").strip()
    return pathlib.Path(raw) if raw.startswith("/") else (pathlib.Path.home() / ".local/share")


def _xdg_state_home() -> pathlib.Path:
    raw = os.environ.get("XDG_STATE_HOME", "").strip()
    return pathlib.Path(raw) if raw.startswith("/") else (pathlib.Path.home() / ".local/state")


def _load_palette() -> dict[str, str]:
    merged = dict(DEFAULT_PALETTE)
    cache_dir = _xdg_cache_home() / "nyxuri"
    palette_toml = cache_dir / "palette.toml"
    if palette_toml.is_file():
        with palette_toml.open("rb") as f:
            data = tomllib.load(f)
        merged.update({str(k): str(v) for k, v in data.items() if isinstance(v, str)})
        return merged

    gen_home = os.environ.get("NYXURI_SHELL_GENERATED_HOME", "").strip()
    candidates = []
    if gen_home.startswith("/"):
        candidates.append(pathlib.Path(gen_home) / "nyxuri/colors.json")
    candidates.extend([
        _xdg_data_home() / "nyxuri/profiles/default/generated/nyxuri/colors.json",
        _xdg_state_home() / "quickshell/user/generated/nyxuri/colors.json",
    ])
    for cand in candidates:
        if cand.is_file():
            data = json.loads(cand.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                merged.update({str(k): str(v) for k, v in data.items() if isinstance(v, str)})
                return merged
    return merged


def _hex_to_rgb(hex_str: str, fallback: tuple[int, int, int] = (24, 18, 14)) -> list[int]:
    s = str(hex_str or "").strip().lstrip("#")
    if len(s) == 6:
        try:
            return [int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)]
        except ValueError:
            pass
    return list(fallback)


def _hex_to_rgb_csv(hex_str: str) -> str:
    r, g, b = _hex_to_rgb(hex_str, (255, 183, 120))
    return f"{r}, {g}, {b}"


def _render_from_palette(template_text: str, palette: dict[str, str]) -> str:
    def repl(match: re.Match[str]) -> str:
        key = match.group(1)
        fmt = match.group(3)
        val = str(palette.get(key, DEFAULT_PALETTE.get(key, "#000000")))
        return _hex_to_rgb_csv(val) if fmt == "rgb_csv" else val

    return COLOR_EXPR_RE.sub(repl, template_text)


def sync_chrome(
    theme_dir: pathlib.Path | None = None,
    policy_dirs: tuple[pathlib.Path, ...] = POLICY_DIRS,
) -> dict[str, object]:
    palette = _load_palette()
    target_dir = theme_dir or (_xdg_data_home() / "nyxuri/chrome-m3-theme")

    bg = _hex_to_rgb(palette.get("background", "#131316"))
    on_bg = _hex_to_rgb(palette.get("on_background", "#e4e2e5"), (228, 226, 229))
    surface = _hex_to_rgb(palette.get("surface", "#131316"))
    on_surface = _hex_to_rgb(palette.get("on_surface", "#e4e2e5"), (228, 226, 229))
    on_surface_var = _hex_to_rgb(palette.get("on_surface_variant", "#c5c6ce"), (197, 198, 206))
    surface_container = _hex_to_rgb(palette.get("surface_container", "#1f1f22"), (31, 31, 34))
    surface_high = _hex_to_rgb(palette.get("surface_container_high", "#292a2c"), (41, 42, 44))
    surface_highest = _hex_to_rgb(palette.get("surface_container_highest", "#343437"), (52, 52, 55))
    surface_dim = _hex_to_rgb(palette.get("surface_dim", "#131316"))
    primary = _hex_to_rgb(palette.get("primary", "#b8c6ed"), (184, 198, 237))

    manifest = {
        "manifest_version": 3,
        "name": "Nyxuri Material You",
        "version": "1.0",
        "description": "Auto-generated Material 3 theme synced from Nyxuri wallpaper palette.",
        "theme": {
            "colors": {
                "frame": surface_container,
                "frame_inactive": surface_dim,
                "frame_incognito": surface_dim,
                "toolbar": surface,
                "tab_text": on_surface,
                "tab_background_text": on_surface_var,
                "bookmark_text": on_surface,
                "ntp_background": bg,
                "ntp_text": on_bg,
                "ntp_link": primary,
                "omnibox_background": surface_high,
                "omnibox_text": on_surface,
                "button_background": surface_highest,
                "toolbar_button_icon": primary,
            }
        },
    }

    target_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = target_dir / "manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    payload = json.dumps({"BrowserThemeColor": palette.get("primary", "#b8c6ed")}, indent=2) + "\n"
    updated_policies: list[str] = []
    for pdir in policy_dirs:
        policy_file = pdir / "nyxuri-theme.json"
        if pdir.is_dir() and (
            (policy_file.is_file() and os.access(policy_file, os.W_OK))
            or os.access(pdir, os.W_OK)
        ):
            try:
                policy_file.write_text(payload, encoding="utf-8")
                updated_policies.append(str(policy_file))
            except OSError:
                pass

    return {
        "manifest": str(manifest_path),
        "updatedPolicies": updated_policies,
    }


def _find_firefox_profiles(roots: list[pathlib.Path] | None = None) -> list[pathlib.Path]:
    home = pathlib.Path.home()
    search_roots = roots if roots is not None else [
        home / ".config/mozilla/firefox",
        home / ".mozilla/firefox",
        home / ".zen",
        home / ".floorp",
        home / ".librewolf",
    ]
    profiles: list[pathlib.Path] = []
    seen: set[pathlib.Path] = set()

    def add(p: pathlib.Path) -> None:
        resolved = p.resolve()
        if p.is_dir() and resolved not in seen:
            seen.add(resolved)
            profiles.append(p)

    for root in search_roots:
        if not root.is_dir():
            continue
        profiles_ini = root / "profiles.ini"
        if profiles_ini.is_file():
            try:
                cp = configparser.ConfigParser()
                cp.read(profiles_ini, encoding="utf-8")
                for section in cp.sections():
                    if section.startswith(("Profile", "Install")):
                        rel_path = cp.get(section, "Path", fallback="")
                        is_rel = cp.get(section, "IsRelative", fallback="1") == "1"
                        if rel_path:
                            cand = (root / rel_path) if is_rel else pathlib.Path(rel_path)
                            if (cand / "prefs.js").is_file() or (cand / "times.json").is_file():
                                add(cand)
            except Exception:
                pass
        for entry in root.iterdir():
            if entry.is_dir() and (
                (entry / "prefs.js").is_file() or (entry / "times.json").is_file()
            ):
                add(entry)
    return profiles


def sync_firefox(roots: list[pathlib.Path] | None = None) -> dict[str, object]:
    palette = _load_palette()
    shell_root = pathlib.Path(__file__).resolve().parents[2]
    tpl_dir = shell_root / "commons/assets/templates/browser"
    chrome_tpl = tpl_dir / "firefox-userChrome.css"
    content_tpl = tpl_dir / "firefox-userContent.css"

    rendered_chrome = _xdg_cache_home() / "nyxuri/firefox-userChrome.css"
    user_chrome_css = (
        rendered_chrome.read_text(encoding="utf-8")
        if rendered_chrome.is_file()
        else (
            _render_from_palette(chrome_tpl.read_text(encoding="utf-8"), palette)
            if chrome_tpl.is_file()
            else ""
        )
    )
    user_content_css = (
        _render_from_palette(content_tpl.read_text(encoding="utf-8"), palette)
        if content_tpl.is_file()
        else ""
    )

    synced: list[str] = []
    for profile in _find_firefox_profiles(roots=roots):
        chrome_dir = profile / "chrome"
        chrome_dir.mkdir(parents=True, exist_ok=True)
        if user_chrome_css:
            (chrome_dir / "userChrome.css").write_text(user_chrome_css, encoding="utf-8")
        if user_content_css:
            (chrome_dir / "userContent.css").write_text(user_content_css, encoding="utf-8")
        user_js = profile / "user.js"
        existing = user_js.read_text(encoding="utf-8") if user_js.is_file() else ""
        if "toolkit.legacyUserProfileCustomizations.stylesheets" not in existing:
            sep = "\n" if existing and not existing.endswith("\n") else ""
            user_js.write_text(existing + sep + PREF_LINE + "\n", encoding="utf-8")
        synced.append(str(profile))

    return {"syncedProfiles": synced}


def status(policy_dirs: tuple[pathlib.Path, ...] = POLICY_DIRS) -> dict[str, object]:
    authorized = any(
        (d / "nyxuri-theme.json").is_file() and os.access(d / "nyxuri-theme.json", os.W_OK)
        for d in policy_dirs
    )
    return {
        "policyAuthorized": authorized,
        "chromeExtDir": str(_xdg_data_home() / "nyxuri/chrome-m3-theme"),
        "firefoxProfiles": len(_find_firefox_profiles()),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Nyxuri browser Material You theme sync")
    parser.add_argument("action", choices=("sync-chrome", "sync-firefox", "status"))
    args = parser.parse_args(argv)

    if args.action == "sync-chrome":
        res = sync_chrome()
    elif args.action == "sync-firefox":
        res = sync_firefox()
    else:
        res = status()
    print(json.dumps(res, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
