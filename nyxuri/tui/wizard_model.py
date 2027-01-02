"""Pure data model and preflight computation for the 3-step SetupWizardScreen."""

from __future__ import annotations

import os
import shutil
from dataclasses import dataclass, field
from typing import Any, Dict, List, Set, Tuple

from nyxuri.deploy import catalog, discover_manifest_apps, engine
from nyxuri.deploy.deploy import wallpapers_pack_present
from nyxuri.deploy.manifest import living_path_display
from nyxuri.host.shell import (
    NYXURI_SHELL_AUR_PACKAGES,
    missing_nyxuri_shell_packages,
)
from nyxuri.host.shell_paths import is_qs_rs_bin, resolve_qs_bin
from nyxuri.host.workflows import _configs_need_root
from nyxuri.state import store
from nyxuri.system.compositors import (
    COMPOSITORS,
    Compositor,
    detect_preferred_wm,
    get_main_wm,
    ordered_compositors,
)
from nyxuri.system.i18n import msg
from nyxuri.tui.theme import plain
from nyxuri.system.pkg import (
    DependencyProbe,
    aur_helper_usable,
    get_missing_deps,
)


@dataclass
class ComponentMeta:
    """Display facts for one selectable component in Wizard Step 2."""

    uid: str
    optional: bool
    is_wallpaper: bool
    summary: str
    target_path: str
    packages: Tuple[str, ...]
    missing_pkgs: Tuple[str, ...]
    uses_aur: bool
    requires_root: bool
    support: str
    state_kind: str  # "enabled" | "installed" | "missing" | "downloaded"
    state_label: str
    preserve: Tuple[str, ...] = ()


@dataclass
class WizardState:
    """Mutable state carried across all 3 wizard steps without loss on back-tracking."""

    wm: str
    shell: str = "nyxuri-shell"
    mode: str = "full"  # "full" | "config"
    has_pacman: bool = True
    selected_apps: Set[str] = field(default_factory=set)
    wallpapers: bool = False
    backup: bool = True
    wms: List[Compositor] = field(default_factory=list)
    core_apps: List[ComponentMeta] = field(default_factory=list)
    opt_apps: List[ComponentMeta] = field(default_factory=list)
    wm_states: Dict[str, str] = field(default_factory=dict)
    wm_summaries: Dict[str, str] = field(default_factory=dict)
    wm_packages: Dict[str, Tuple[str, ...]] = field(default_factory=dict)

    def to_selection(self) -> Dict[str, Any]:
        configs = [self.wm] if self.wm else []
        for comp in (*self.core_apps, *self.opt_apps):
            if comp.is_wallpaper:
                continue
            if comp.uid in self.selected_apps and comp.uid not in configs:
                configs.append(comp.uid)
        return {
            "configs": configs,
            "wallpapers": self.wallpapers,
            "backup": self.backup,
        }

    def selected_component_count(self) -> int:
        count = 1 if self.wm else 0
        count += len(self.selected_apps)
        if self.wallpapers:
            count += 1
        return count


@dataclass
class WizardPreflight:
    """Full untruncated preflight summary computed once on Step 3."""

    wm: str
    shell: str
    mode: str
    skip_packages: bool
    configs: List[str]
    wallpapers: bool
    backup: bool
    repo_pkgs: List[str]
    aur_pkgs: List[str]
    flatpak_pkgs: List[str]
    need_aur_bootstrap: bool
    needs_sudo: bool
    qs_runtime: str
    shell_missing_pkgs: List[str]


def _probe_wm_state(wm: str, probe_installed: Any) -> str:
    xdg = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    if xdg and (wm in xdg or xdg in wm):
        return plain(msg("running")).strip("[]")
    if (store.get_plugin(wm) or {}).get("state") == "enabled":
        return msg("tui_state_enabled")
    return plain(msg("installed") if probe_installed(wm) else msg("missing")).strip("[]")


def _build_component_meta(
    uid: str,
    manifest: Any,
    plugins_state: Dict[str, dict],
    probe_installed: Any,
) -> ComponentMeta:
    enabled = (plugins_state.get(uid) or {}).get("state") == "enabled"
    pkgs = tuple((*manifest.packages_repo, *manifest.packages_aur, *manifest.packages_flatpak))
    missing: List[str] = []
    if pkgs:
        for p in (*manifest.packages_repo, *manifest.packages_aur):
            if not probe_installed(p):
                missing.append(p)
    else:
        if not probe_installed(uid):
            missing.append(uid)
    pkg_present = len(missing) == 0
    if enabled:
        kind, lbl = "enabled", msg("tui_state_enabled")
    elif pkg_present:
        kind, lbl = "installed", msg("tui_wiz_state_pkg_ok")
    else:
        kind, lbl = "missing", msg("tui_wiz_state_pkg_miss")
    return ComponentMeta(
        uid=uid,
        optional=bool(manifest.optional),
        is_wallpaper=False,
        summary=manifest.summary() or "",
        target_path=living_path_display(manifest),
        packages=pkgs,
        missing_pkgs=tuple(missing),
        uses_aur=bool(manifest.packages_aur),
        requires_root=bool(manifest.requires_root or manifest.system_paths),
        support=str(getattr(manifest, "support", "official") or "official"),
        state_kind=kind,
        state_label=lbl,
        preserve=tuple(manifest.preserve[:4]),
    )


def build_wizard_state() -> WizardState:
    """Build initial wizard state: Umbriel > Niri > Mango, default Nyxuri Shell (qs-rs)."""
    has_pacman = bool(shutil.which("pacman"))
    wms = ordered_compositors()
    pref_wm = detect_preferred_wm()
    if wms and pref_wm not in {w.id for w in wms}:
        pref_wm = wms[0].id
    if not pref_wm:
        pref_wm = get_main_wm()

    manifests = dict(discover_manifest_apps())
    plugins_state = store.all_plugins()
    probe = DependencyProbe()
    probe_installed = probe.installed

    wm_states: Dict[str, str] = {}
    wm_summaries: Dict[str, str] = {}
    wm_packages: Dict[str, Tuple[str, ...]] = {}
    for comp in wms:
        wm_states[comp.id] = _probe_wm_state(comp.id, probe_installed)
        m = manifests.get(comp.id)
        wm_summaries[comp.id] = m.summary() if m is not None else ""
        wm_packages[comp.id] = tuple((*m.packages_repo, *m.packages_aur)) if m is not None else (comp.id,)

    core_apps: List[ComponentMeta] = []
    opt_apps: List[ComponentMeta] = []
    selected: Set[str] = set()
    for uid in sorted(manifests):
        if uid in COMPOSITORS:
            continue
        m = manifests[uid]
        if m.is_merge or m.is_runtime:
            continue
        meta = _build_component_meta(uid, m, plugins_state, probe_installed)
        if m.optional:
            opt_apps.append(meta)
            if meta.state_kind in ("enabled", "installed"):
                selected.add(uid)
        else:
            core_apps.append(meta)
            if uid != "noctalia" or meta.state_kind == "enabled":
                selected.add(uid)

    wp_present = wallpapers_pack_present()
    wp_m = manifests.get("wallpapers")
    opt_apps.append(ComponentMeta(
        uid="wallpapers",
        optional=True,
        is_wallpaper=True,
        summary=wp_m.summary() if wp_m is not None else "",
        target_path=living_path_display(wp_m) if wp_m is not None else "~/Pictures/Wallpapers",
        packages=(),
        missing_pkgs=(),
        uses_aur=False,
        requires_root=False,
        support="official",
        state_kind="downloaded" if wp_present else "missing",
        state_label=msg("tui_wiz_state_dl") if wp_present else msg("tui_wiz_state_pkg_miss"),
    ))

    return WizardState(
        wm=pref_wm,
        shell="nyxuri-shell",
        mode="full" if has_pacman else "config",
        has_pacman=has_pacman,
        selected_apps=selected,
        wallpapers=not wp_present,
        backup=True,
        wms=wms,
        core_apps=core_apps,
        opt_apps=opt_apps,
        wm_states=wm_states,
        wm_summaries=wm_summaries,
        wm_packages=wm_packages,
    )


def compute_wizard_preflight(state: WizardState) -> WizardPreflight:
    """Compute complete untruncated repo/AUR/Flatpak/sudo plan for Wizard Step 3."""
    sel = state.to_selection()
    configs = list(sel["configs"])
    skip_packages = state.mode == "config"
    repo_pkgs: List[str] = []
    aur_pkgs: List[str] = []
    flatpak_pkgs: List[str] = []
    shell_missing: List[str] = []

    qs_bin = resolve_qs_bin()
    qs_runtime = ("qs-rs" if is_qs_rs_bin(qs_bin) else "quickshell") if qs_bin else "missing"

    if not skip_packages:
        core_missing = get_missing_deps()
        for p in core_missing:
            if p == "mpvpaper":
                aur_pkgs.append(p)
            else:
                repo_pkgs.append(p)

        if state.shell == "nyxuri-shell":
            shell_missing = missing_nyxuri_shell_packages()
            aur_set = set(NYXURI_SHELL_AUR_PACKAGES)
            for p in shell_missing:
                (aur_pkgs if p in aur_set else repo_pkgs).append(p)

        known = set(catalog.plugin_ids())
        check_uids = list(configs)
        for extra in ("theme", "wallpapers" if state.wallpapers else ""):
            if extra and extra in known and extra not in check_uids:
                check_uids.append(extra)
        for uid in check_uids:
            if uid not in known:
                continue
            try:
                m = catalog.load_plugin(uid)
                miss = set(engine.missing_packages(m))
                for p in m.packages_repo:
                    if p in miss:
                        repo_pkgs.append(p)
                for p in m.packages_aur:
                    if p in miss:
                        aur_pkgs.append(p)
                for p in m.packages_flatpak:
                    if p in miss:
                        flatpak_pkgs.append(p)
            except (OSError, ValueError, KeyError, TypeError):
                continue

    repo_pkgs = list(dict.fromkeys(repo_pkgs))
    aur_pkgs = list(dict.fromkeys(aur_pkgs))
    flatpak_pkgs = list(dict.fromkeys(flatpak_pkgs))
    need_aur_bootstrap = bool(aur_pkgs and not aur_helper_usable())
    needs_sudo = (
        (not skip_packages and bool(repo_pkgs or aur_pkgs or need_aur_bootstrap))
        or _configs_need_root(configs)
    )
    return WizardPreflight(
        wm=state.wm,
        shell=state.shell,
        mode=state.mode,
        skip_packages=skip_packages,
        configs=configs,
        wallpapers=state.wallpapers,
        backup=state.backup,
        repo_pkgs=repo_pkgs,
        aur_pkgs=aur_pkgs,
        flatpak_pkgs=flatpak_pkgs,
        need_aur_bootstrap=need_aur_bootstrap,
        needs_sudo=needs_sudo,
        qs_runtime=qs_runtime,
        shell_missing_pkgs=shell_missing,
    )
