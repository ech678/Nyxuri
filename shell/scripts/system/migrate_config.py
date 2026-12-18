#!/usr/bin/env python3
"""Unified Config Migration Helper for Nyxuri Shell (P3).

Detects, absorbs, and consolidates the 7 legacy JSON configuration files
into a unified dictionary for config.toml generation, then cleans up legacy
files to enforce zero-residue hygiene. Also carries the one-way in-place
config.toml renames (B1: [keystone] → [island] with the ledger verdict).
"""

import argparse
import json
import math
import os
import stat
import sys
import tempfile
from pathlib import Path

LEGACY_FILES = (
    "config.json",
    "dock.json",
    "tray.json",
    "quick-toggles.json",
    "display-color.json",
    "idle-policy.json",
    "ui-preferences.json",
)


def load_json_safely(path: Path) -> dict | list | None:
    if not path.is_file():
        return None
    try:
        with open(path, "r", encoding="utf-8") as f:
            text = f.read().strip()
            if not text:
                return None
            return json.loads(text)
    except Exception as e:
        sys.stderr.write(f"[migrate_config] Warning reading {path.name}: {e}\n")
        return None


def as_float(value, fallback: float) -> float:
    try:
        result = float(value)
    except (TypeError, ValueError, OverflowError):
        return fallback
    return result if math.isfinite(result) else fallback


def as_int(value, fallback: int) -> int:
    try:
        return int(value)
    except (TypeError, ValueError, OverflowError):
        return fallback


def merge_legacy_configs(config_dir: Path) -> dict:
    merged: dict = {}

    # 1. config.json (theme, wallpaper, effects, island, bar, sidebar, desktopCards, hotCorners)
    main_cfg = load_json_safely(config_dir / "config.json")
    if isinstance(main_cfg, dict):
        merged.update(main_cfg)

    # Ensure container tables exist
    bar = merged.setdefault("bar", {})
    if not isinstance(bar, dict):
        bar = merged["bar"] = {}

    # 2. dock.json
    dock_data = load_json_safely(config_dir / "dock.json")
    if isinstance(dock_data, dict):
        options = dock_data.get("options", {}) if isinstance(dock_data.get("options"), dict) else {}
        pinned = dock_data.get("pinned", []) if isinstance(dock_data.get("pinned"), list) else []
        dock_merged = {
            "schemaVersion": 1,
            "options": {
                "position": options.get("position", "bottom"),
                "iconSize": options.get("iconSize", 48),
                "magnification": options.get("magnification", True),
                "magnificationScale": options.get("magnificationScale", 1.5),
                "autoHide": options.get("autoHide", False),
                "launchBounce": options.get("launchBounce", True),
                "showIndicators": options.get("showIndicators", True),
                "showRecent": options.get("showRecent", True),
                "showThumbnails": options.get("showThumbnails", True),
                "previewSize": options.get("previewSize", 160),
                "contextPinning": options.get("contextPinning", True),
                "surfaceStyle": options.get("surfaceStyle", "default"),
            },
            "pinned": pinned,
        }
        merged["dock"] = dock_merged

    # 3. tray.json -> bar.tray
    tray_data = load_json_safely(config_dir / "tray.json")
    if isinstance(tray_data, dict):
        bar["tray"] = {
            "showItemId": bool(tray_data.get("showItemId", False)),
            "invertPinnedItems": bool(tray_data.get("invertPinnedItems", True)),
            "filterPassive": bool(tray_data.get("filterPassive", True)),
            "pinnedItems": tray_data.get("pinnedItems") if isinstance(tray_data.get("pinnedItems"), list) else ["Fcitx"],
        }

    # 4. quick-toggles.json -> bar.quickToggles
    qt_data = load_json_safely(config_dir / "quick-toggles.json")
    if isinstance(qt_data, dict) and isinstance(qt_data.get("toggles"), list):
        bar["quickToggles"] = qt_data["toggles"]

    # 5. display-color.json -> display
    dc_data = load_json_safely(config_dir / "display-color.json")
    if isinstance(dc_data, dict):
        merged["display"] = {
            "gamma": as_float(dc_data.get("gamma"), 1.0),
            "contrast": as_float(dc_data.get("contrast"), 1.0),
            "dimming": as_float(dc_data.get("dimming"), 1.0),
            "nightEnabled": bool(dc_data.get("nightEnabled", False)),
            "nightTemperature": as_int(dc_data.get("nightTemperature"), 5500),
            "dayTemperature": as_int(dc_data.get("dayTemperature"), 6500),
            "useIP": bool(dc_data.get("useIP", False)),
            "mode": str(dc_data.get("mode", "fixed")),
            "start": as_int(dc_data.get("start"), 1200),
            "end": as_int(dc_data.get("end"), 420),
            "transition": as_int(dc_data.get("transition"), 30),
            "latitude": dc_data.get("latitude"),
            "longitude": dc_data.get("longitude"),
        }

    # 6. idle-policy.json -> idle
    idle_data = load_json_safely(config_dir / "idle-policy.json")
    if isinstance(idle_data, dict):
        merged["idle"] = {
            "policyEnabled": bool(idle_data.get("policyEnabled", True)),
            "dimEnabled": bool(idle_data.get("dimEnabled", False)),
            "dimTimeout": as_float(idle_data.get("dimTimeout"), 300),
            "dimFraction": as_float(idle_data.get("dimFraction"), 0.35),
            "dimRespectInhibitors": bool(idle_data.get("dimRespectInhibitors", True)),
            "lockEnabled": bool(idle_data.get("lockEnabled", True)),
            "lockTimeout": as_float(idle_data.get("lockTimeout"), 600),
            "lockRespectInhibitors": bool(idle_data.get("lockRespectInhibitors", True)),
            "displayOffEnabled": bool(idle_data.get("displayOffEnabled", True)),
            "displayOffTimeout": as_float(idle_data.get("displayOffTimeout"), 900),
            "displayOffRespectInhibitors": bool(idle_data.get("displayOffRespectInhibitors", True)),
            "suspendEnabled": bool(idle_data.get("suspendEnabled", False)),
            "suspendTimeout": as_float(idle_data.get("suspendTimeout"), 1800),
            "suspendRespectInhibitors": bool(idle_data.get("suspendRespectInhibitors", True)),
        }

    # 7. ui-preferences.json -> preferences
    uip_data = load_json_safely(config_dir / "ui-preferences.json")
    if isinstance(uip_data, dict):
        pref_keys = (
            "language", "dndEnabled", "weatherTemperatureUnit", "systemTemperatureUnit",
            "spotlightSearchEngine", "spotlightAppStyle", "spotlightAppOrder",
            "spotlightClipboardStyle", "systemMonitorGpuId", "systemMonitorDiskDevice",
            "systemMonitorNetworkInterface", "storageCapacityDiskDevice",
            "systemMonitorIntervalMs", "controlPlaneResourceSampling", "useTwelveHourClock",
            "sidebarClockStyle", "drawerGridLayout", "systemCards", "recordingVideoDirectory",
            "recordingGifDirectory", "recordingMicrophoneDirectory", "recordingSystemAudioDirectory",
            "sidebarCookieSides", "sidebarCookieConstantlyRotate", "sidebarCookieHourMarks",
            "sidebarCookieTimeIndicators", "sidebarCookieDialStyle", "sidebarCookieHourHandStyle",
            "sidebarCookieMinuteHandStyle", "sidebarCookieSecondHandStyle", "sidebarCookieDateStyle"
        )
        merged["preferences"] = {k: uip_data[k] for k in pref_keys if k in uip_data}

    return merged


def cleanup_legacy_files(config_dir: Path) -> list[str]:
    removed = []
    for filename in LEGACY_FILES:
        target = config_dir / filename
        if target.is_file():
            try:
                target.unlink()
                removed.append(filename)
            except Exception as e:
                sys.stderr.write(f"[migrate_config] Failed to remove {filename}: {e}\n")
    return removed


def keystone_unit_disabled(state_file: Path | None) -> bool:
    """B1 ledger verdict: the retired shell.keystone unit's disabled state.

    Reads the engine ledger (state.json) without writing it; the engine's own
    store drops the dead key on its next write. Absent or unreadable ledger
    means "was not disabled" — the island stays on (ledger default).
    """
    if state_file is None or not state_file.is_file():
        return False
    try:
        with open(state_file, "r", encoding="utf-8") as f:
            state = json.load(f)
    except Exception as e:
        sys.stderr.write(f"[migrate_config] Warning reading {state_file.name}: {e}\n")
        return False
    plugins = state.get("plugins") if isinstance(state, dict) else None
    if not isinstance(plugins, dict):
        return False
    return plugins.get("shell.keystone") == "disabled"


def migrate_island_section(config_file: Path, state_file: Path | None) -> bool:
    """B1 rename: config.toml [keystone] → [island], one-way and idempotent.

    Inner keys (including the D4-frozen long* series) move with the section
    untouched. A disabled shell.keystone ledger entry maps to
    [island] enabled = false, preserving the user's "island off" intent now
    that the island is a bar component gated by config, not a ledger unit.
    """
    if not config_file.is_file():
        return False
    try:
        text = config_file.read_text(encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"[migrate_config] Warning reading {config_file.name}: {e}\n")
        return False
    if "[keystone]" not in text:
        return False
    lines = text.split("\n")
    island_absent = not any(line.strip() == "[island]" for line in lines)
    if not island_absent:
        # Both sections present (downgrade interleave): never emit duplicate
        # TOML sections — leave the file for the load-time failure banner.
        sys.stderr.write("[migrate_config] [island] already present; skipping keystone rename\n")
        return False
    disabled = keystone_unit_disabled(state_file)
    out = []
    past_island_header = False
    inserted_enabled = False
    for line in lines:
        stripped = line.strip()
        if stripped == "[keystone]":
            out.append("[island]")
            past_island_header = True
            if disabled:
                out.append("enabled = false")
                inserted_enabled = True
            continue
        if stripped.startswith("[keystone."):
            out.append("[island" + stripped[len("[keystone"):])
            continue
        if past_island_header and not inserted_enabled and disabled and stripped and not stripped.startswith("["):
            # First key inside the migrated section: the enabled gate lands
            # ahead of it so the verdict is set exactly once.
            out.append("enabled = false")
            inserted_enabled = True
        out.append(line)
    target = config_file
    if config_file.is_symlink():
        try:
            target = config_file.resolve(strict=True)
        except OSError as e:
            sys.stderr.write(f"[migrate_config] Warning resolving symlink {config_file}: {e}\n")
            return False
    try:
        original_mode = stat.S_IMODE(target.stat().st_mode)
        fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", suffix=".tmp", dir=str(target.parent))
        tmp = Path(tmp_name)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write("\n".join(out))
                handle.flush()
                os.fsync(handle.fileno())
            os.chmod(tmp, original_mode)
            os.replace(tmp, target)
        except OSError:
            try:
                tmp.unlink()
            except OSError:
                pass
            raise
    except OSError as e:
        sys.stderr.write(f"[migrate_config] Warning writing {config_file.name}: {e}\n")
        return False
    return True


def main():
    parser = argparse.ArgumentParser(description="Absorb legacy JSON config into unified structure")
    parser.add_argument("--config-dir", required=True, help="Nyxuri config directory")
    parser.add_argument("--state-file", default=None,
                        help="Engine ledger (state.json) path for unit-state migrations")
    parser.add_argument("--cleanup", action="store_true", help="Delete legacy JSON files")
    parser.add_argument("--check", action="store_true", help="Check if legacy files exist")
    args = parser.parse_args()

    config_dir = Path(args.config_dir).expanduser().resolve()
    if not config_dir.is_dir():
        sys.exit(0)

    state_file = Path(args.state_file).expanduser() if args.state_file else None

    legacy_exist = any((config_dir / f).is_file() for f in LEGACY_FILES)

    if args.check:
        sys.exit(0 if legacy_exist else 1)

    migrate_island_section(config_dir / "config.toml", state_file)

    merged = merge_legacy_configs(config_dir)
    print(json.dumps(merged))

    if args.cleanup:
        cleaned = cleanup_legacy_files(config_dir)
        if cleaned:
            sys.stderr.write(f"[migrate_config] Cleaned up legacy files: {', '.join(cleaned)}\n")


if __name__ == "__main__":
    main()
