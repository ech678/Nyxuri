"""Read-only layered TOML reader for Nyxuri Shell configuration.

Resolution order (lowest -> highest precedence):
1. ``<config_home>/config.toml``
2. ``<config_home>/conf.d/*.toml`` (sorted lexicographically)
3. ``<state_home>/overrides.toml``

Falls back to legacy ``<config_home>/config.json`` only when no TOML layer
exists. Pure stdlib (``tomllib``).
"""

import json
import os
import tomllib
from pathlib import Path
from typing import Any, Dict

from nyxuri.system.env import get_env


def _deep_merge(base: Dict[str, Any], overlay: Dict[str, Any]) -> Dict[str, Any]:
    out: Dict[str, Any] = dict(base)
    for key, val in overlay.items():
        if isinstance(val, dict) and isinstance(out.get(key), dict):
            out[key] = _deep_merge(out[key], val)
        else:
            out[key] = val
    return out


def _read_toml(path: Path) -> Dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        with path.open("rb") as f:
            data = tomllib.load(f)
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def _shell_dirs() -> tuple[Path, Path]:
    env = get_env()
    cfg_override = os.environ.get("NYXURI_SHELL_CONFIG_HOME", "").strip()
    state_override = os.environ.get("NYXURI_SHELL_STATE_HOME", "").strip()
    config_home = Path(cfg_override) if cfg_override.startswith("/") else env.nyx_dir
    state_home = Path(state_override) if state_override.startswith("/") else env.state_dir
    return config_home, state_home


def load_shell_config() -> Dict[str, Any]:
    """Load merged effective configuration for Nyxuri Shell."""
    config_home, state_home = _shell_dirs()
    merged: Dict[str, Any] = {}
    found_toml = False

    main_cfg = _read_toml(config_home / "config.toml")
    if main_cfg is not None:
        merged = _deep_merge(merged, main_cfg)
        found_toml = True

    conf_d = config_home / "conf.d"
    if conf_d.is_dir():
        for fragment in sorted(conf_d.glob("*.toml")):
            parsed = _read_toml(fragment)
            if parsed is not None:
                merged = _deep_merge(merged, parsed)
                found_toml = True

    overrides = _read_toml(state_home / "overrides.toml")
    if overrides is not None:
        merged = _deep_merge(merged, overrides)
        found_toml = True

    if found_toml:
        return merged

    legacy_json = config_home / "config.json"
    if legacy_json.is_file():
        try:
            with legacy_json.open("r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return {}
