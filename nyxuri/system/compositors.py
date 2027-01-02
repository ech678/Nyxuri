"""Compositor definitions and dynamic blueprint discovery."""

from __future__ import annotations

import os
import time
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path

FALLBACK_WM = "unknown"


@dataclass(frozen=True)
class Compositor:
    """Facts about one supported compositor."""

    id: str
    display_name: str
    reload_argv: tuple[str, ...]
    portal_conf: str
    config_relpath: str | None = None
    scripts_subpath: str | None = None
    has_glow_support: bool = False
    outputs_cmd: tuple[str, ...] | None = None
    essential_scripts: tuple[str, ...] = ()
    main: bool = False
    start_cmd: str = ""
    capabilities: tuple[str, ...] = ()
    support: str = "official"
    optional: bool = False


def _load_compositor_entry(entry: Path, data: dict) -> Compositor:
    cid = data.get("id", entry.name)
    forms_section = data.get("forms", {})
    if not isinstance(forms_section, dict):
        forms_section = {}
    reload_val = forms_section.get("reload", [])
    reload_argv = tuple(str(x) for x in reload_val) if isinstance(reload_val, list) else ()
    config_relpath = next(
        (f"{cid}/{c}" for c in ("config.kdl", "config.toml", "config.conf", f"{cid}.conf") if (entry / c).is_file()),
        None,
    )
    scripts_dir = entry / "scripts"
    scripts_subpath = f"{cid}/scripts" if scripts_dir.is_dir() else None
    essential_scripts = tuple(sorted(f.name for f in scripts_dir.iterdir() if f.is_file() and not f.name.startswith("."))) if scripts_dir.is_dir() else ()
    compositor_decl = data.get("compositor") if isinstance(data.get("compositor"), dict) else {}
    raw_outputs = compositor_decl.get("outputs_cmd")
    outputs_cmd = tuple(raw_outputs) if (isinstance(raw_outputs, list) and raw_outputs and all(isinstance(p, str) and p.strip() for p in raw_outputs)) else None
    raw_start = compositor_decl.get("start_cmd")
    raw_caps = compositor_decl.get("capabilities")
    return Compositor(
        id=cid,
        display_name=data.get("label", cid.capitalize()),
        reload_argv=reload_argv,
        portal_conf=f"{cid}-portals.conf",
        config_relpath=config_relpath,
        scripts_subpath=scripts_subpath,
        has_glow_support=bool("glow" in forms_section or (entry / "glow").is_dir()),
        outputs_cmd=outputs_cmd,
        essential_scripts=essential_scripts,
        main=compositor_decl.get("main") is True,
        start_cmd=raw_start if isinstance(raw_start, str) and raw_start.strip() else cid,
        capabilities=tuple(c for c in raw_caps if isinstance(c, str)) if isinstance(raw_caps, list) else (),
        support=str(data.get("support") or "official"),
        optional=data.get("optional") is True,
    )


def discover_compositors(root: Path | None = None) -> dict[str, Compositor]:
    """Dynamically discover compositors from plugins/ blueprints."""
    import tomllib
    from nyxuri.system.env import get_env

    if root is not None:
        plugins_dir = Path(root)
    else:
        try:
            plugins_dir = get_env().plugins_src
        except (RuntimeError, ValueError, OSError):
            plugins_dir = Path(__file__).resolve().parents[2] / "plugins"
        if not plugins_dir.is_dir():
            repo_plugins = Path(__file__).resolve().parents[2] / "plugins"
            if repo_plugins.is_dir():
                plugins_dir = repo_plugins
    compositors: dict[str, Compositor] = {}
    if not plugins_dir.is_dir():
        return compositors
    for entry in sorted(plugins_dir.iterdir(), key=lambda p: p.name):
        manifest_file = entry / "manifest.toml"
        if not entry.is_dir() or not manifest_file.is_file():
            continue
        try:
            with manifest_file.open("rb") as f:
                data = tomllib.load(f)
        except (OSError, ValueError, TypeError):
            continue
        if data.get("category", "") == "compositor":
            comp = _load_compositor_entry(entry, data)
            compositors[comp.id] = comp
    _single_main(compositors.values())
    return compositors


class _CompositorsDict(dict):

    _last_check: float = 0.0
    _ttl: float = 1.0  # 1 second cache to prevent thrashing during bursts

    def _refresh(self, force: bool = False) -> None:
        now = time.monotonic()
        if not force and (now - self._last_check) < self._ttl and super().__len__() > 0:
            return
        self.clear()
        self.update(discover_compositors())
        self._last_check = now

    def refresh(self) -> None:
        self._refresh(force=True)

    def reset(self) -> None:
        dict.clear(self)
        self._last_check = 0.0

    def __getitem__(self, key: str) -> Compositor:
        self._refresh()
        return super().__getitem__(key)

    def get(self, key: str, default: object = None) -> object:
        self._refresh()
        return super().get(key, default)

    def __contains__(self, key: object) -> bool:
        self._refresh()
        return super().__contains__(key)

    def __iter__(self) -> object:
        self._refresh()
        return super().__iter__()

    def __len__(self) -> int:
        self._refresh()
        return super().__len__()

    def keys(self) -> object:
        self._refresh()
        return super().keys()

    def values(self) -> object:
        self._refresh()
        return super().values()

    def items(self) -> object:
        self._refresh()
        return super().items()

    def __repr__(self) -> str:
        self._refresh()
        return super().__repr__()


COMPOSITORS: dict[str, Compositor] = _CompositorsDict()


_SUPPORT_RANK: dict[str, int] = {
    "official": 0,
    "experimental": 1,
    "community": 2,
}


def compositor_sort_key(comp: Compositor) -> tuple[int, int, int, str]:
    """Canonical ordering: main -> official -> experimental -> community -> required -> id."""
    return (
        0 if comp.main else 1,
        _SUPPORT_RANK.get(comp.support, 3),
        1 if comp.optional else 0,
        comp.id,
    )


def ordered_compositors(comps: Iterable[Compositor] | None = None) -> list[Compositor]:
    """Return compositors sorted by priority (e.g. umbriel -> niri -> mango)."""
    items = list(COMPOSITORS.values() if comps is None else comps)
    return sorted(items, key=compositor_sort_key)


def _single_main(compositors: Iterable[Compositor]) -> Compositor | None:
    mains = [comp for comp in compositors if comp.main]
    if len(mains) > 1:
        names = ", ".join(sorted(comp.id for comp in mains))
        raise ValueError(f"multiple compositors declare main = true: {names}")
    return mains[0] if mains else None


def get_main_wm() -> str:
    """Dynamically deduce preferred default compositor from manifest main flag."""
    values = list(discover_compositors().values())
    main_comp = _single_main(values)
    if main_comp is not None:
        return main_comp.id
    if values:
        return values[0].id
    return FALLBACK_WM


def main_wm() -> str:
    return get_main_wm()


def __getattr__(name: str) -> str:
    if name == "MAIN_WM":
        return get_main_wm()
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


def detect_preferred_wm() -> str:
    """Detect the running compositor from the session; manifest main fallback."""
    xdg = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    for wm in COMPOSITORS:
        if wm == xdg or wm in xdg:
            return wm
    return get_main_wm()


def session_wm(xdg_lower: str) -> str:
    """Map a lowercase XDG_CURRENT_DESKTOP onto a known compositor id."""
    return xdg_lower if xdg_lower in COMPOSITORS else get_main_wm()


def portal_conf_name(xdg_lower: str) -> str:
    """Portal routing file for a session's compositor (unknown -> main)."""
    return get_compositor(xdg_lower).portal_conf


def get_compositor(wm_id: str | None = None) -> Compositor:
    """Get Compositor record by ID or fallback to detected/main WM."""
    comps = COMPOSITORS
    if wm_id and wm_id in comps:
        return comps[wm_id]
    if wm_id:
        values = list(comps.values())
        main_comp = _single_main(values)
        if main_comp is not None:
            return main_comp
        pref = detect_preferred_wm()
        if pref in comps:
            return comps[pref]
        if values:
            return values[0]
        return _fallback_compositor()
    pref = detect_preferred_wm()
    if pref in comps:
        return comps[pref]
    main = get_main_wm()
    if main in comps:
        return comps[main]
    if len(comps):
        return next(iter(comps.values()))
    return _fallback_compositor()


def _fallback_compositor() -> Compositor:
    return Compositor(
        id=FALLBACK_WM,
        display_name="Unknown",
        reload_argv=(),
        portal_conf=f"{FALLBACK_WM}-portals.conf",
        start_cmd=FALLBACK_WM,
    )
