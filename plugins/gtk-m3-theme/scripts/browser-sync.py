#!/usr/bin/env python3
"""Sync Material 3 theming to browsers (Chrome, Edge, Brave, Chromium, Firefox, Zen, Floorp).

1. Configures Chromium-based browsers to use GTK system theme.
2. Deploys userChrome.css / userContent.css and enables user stylesheets for Firefox/Zen/Floorp.
3. Notifies GTK apps to reload theme.
"""

import configparser
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path


def sync_chromium_preferences(browser_dir: Path) -> int:
    """Ensure all profiles in a Chromium-based browser use the GTK system theme."""
    if not browser_dir.is_dir():
        return 0

    count = 0
    # Search for Preferences files in Default and Profile * dirs
    pref_files = list(browser_dir.glob("Default/Preferences")) + list(
        browser_dir.glob("Profile */Preferences")
    )

    for pref_file in pref_files:
        try:
            data = {}
            if pref_file.is_file():
                try:
                    data = json.loads(pref_file.read_text(encoding="utf-8"))
                except Exception:
                    data = {}

            if not isinstance(data, dict):
                data = {}

            extensions = data.setdefault("extensions", {})
            theme = extensions.setdefault("theme", {})

            # 1 = Use GTK/System theme, 0 = Classic Chrome theme
            if theme.get("system_theme") != 1 or theme.get("use_system") is not True:
                theme["system_theme"] = 1
                theme["use_system"] = True
                theme["id"] = ""

                pref_file.parent.mkdir(parents=True, exist_ok=True)
                pref_file.write_text(json.dumps(data, indent=2), encoding="utf-8")
                count += 1
                print(f"[✓] Configured system GTK theme in {pref_file}")
        except Exception as exc:
            print(f"[!] Failed to update {pref_file}: {exc}", file=sys.stderr)

    return count


def sync_firefox_profiles(browser_base_dir: Path, chrome_css: Path, content_css: Path) -> int:
    """Deploy userChrome.css, userContent.css and enable user.js stylesheet pref."""
    if not browser_base_dir.is_dir():
        return 0

    profiles: list[Path] = []
    profiles_ini = browser_base_dir / "profiles.ini"

    if profiles_ini.is_file():
        try:
            cp = configparser.ConfigParser()
            cp.read(profiles_ini)
            for section in cp.sections():
                if section.startswith("Profile") or section.startswith("Install"):
                    rel_path = cp.get(section, "Path", fallback="")
                    is_rel = cp.get(section, "IsRelative", fallback="1") == "1"
                    if rel_path:
                        p = (browser_base_dir / rel_path) if is_rel else Path(rel_path)
                        if p.is_dir() and p not in profiles:
                            profiles.append(p)
        except Exception as exc:
            print(f"[!] Warning reading {profiles_ini}: {exc}", file=sys.stderr)

    # Fallback scan if profiles.ini empty
    if not profiles:
        for entry in browser_base_dir.iterdir():
            if entry.is_dir() and (entry / "prefs.js").is_file():
                profiles.append(entry)

    count = 0
    pref_line = 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);\n'

    for profile in profiles:
        try:
            chrome_dir = profile / "chrome"
            chrome_dir.mkdir(parents=True, exist_ok=True)

            # Copy userChrome.css
            if chrome_css.is_file():
                shutil.copy2(chrome_css, chrome_dir / "userChrome.css")

            # Copy userContent.css
            if content_css.is_file():
                shutil.copy2(content_css, chrome_dir / "userContent.css")

            # Enable toolkit.legacyUserProfileCustomizations.stylesheets in user.js
            user_js = profile / "user.js"
            content = user_js.read_text(encoding="utf-8") if user_js.is_file() else ""
            if "toolkit.legacyUserProfileCustomizations.stylesheets" not in content:
                user_js.write_text(content + "\n" + pref_line, encoding="utf-8")

            count += 1
            print(f"[✓] Synced M3 styles to Firefox profile: {profile.name}")
        except Exception as exc:
            print(f"[!] Failed syncing profile {profile}: {exc}", file=sys.stderr)

    return count


def reload_gtk_theme() -> None:
    """Notify GTK apps via gsettings / xsettings."""
    try:
        # Read current GTK theme
        res = subprocess.run(
            ["gsettings", "get", "org.gnome.desktop.interface", "gtk-theme"],
            capture_output=True,
            text=True,
            check=False,
            timeout=2,
        )
        current = res.stdout.strip().strip("'")
        if not current:
            current = "adw-gtk3-dark"

        # Toggle or re-set to trigger GTK property change notification
        subprocess.run(
            ["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", current],
            check=False,
            timeout=2,
        )
        print(f"[✓] Refreshed GTK theme setting: {current}")
    except Exception as exc:
        print(f"[!] Failed to notify GTK theme reload: {exc}", file=sys.stderr)


def main() -> int:
    home = Path.home()
    nyxuri_cache = home / ".cache/nyxuri"
    chrome_css = nyxuri_cache / "firefox-userChrome.css"
    content_css = nyxuri_cache / "firefox-userContent.css"

    # 1. Chromium browsers
    chromium_dirs = [
        home / ".config/google-chrome",
        home / ".config/microsoft-edge",
        home / ".config/chromium",
        home / ".config/BraveSoftware/Brave-Browser",
    ]
    total_chromium = 0
    for cdir in chromium_dirs:
        total_chromium += sync_chromium_preferences(cdir)

    # 2. Firefox family browsers
    ff_dirs = [
        home / ".mozilla/firefox",
        home / ".zen",
        home / ".floorp",
    ]
    total_ff = 0
    for fdir in ff_dirs:
        total_ff += sync_firefox_profiles(fdir, chrome_css, content_css)

    # 3. Reload GTK theme
    reload_gtk_theme()

    print(f"[✓] Browser M3 sync complete: {total_chromium} Chromium profiles, {total_ff} Gecko profiles updated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
