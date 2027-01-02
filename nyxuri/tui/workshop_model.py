"""Plugin workshop data model and snapshot helpers."""

from dataclasses import dataclass
from typing import Dict, List, Optional, Tuple

from nyxuri.deploy import catalog, engine
from nyxuri.state import store
from nyxuri.system.i18n import msg

PLUGIN_TABS = ("all", "enabled", "attention", "browse", "repos")


@dataclass(frozen=True)
class DetailInfo:
    uid: str
    origin: str
    summary: str
    path: str
    form_count: int
    packages: str
    depends: str
    privilege: bool
    audit: str
    search_blob: str
    forms: Tuple[str, ...] = ()
    support: str = "official"
    missing_pkgs: Tuple[str, ...] = ()
    is_residue: bool = False
    category: str = ""


def snapshot(with_audit: bool = True) -> Tuple[List[str], Dict[str, dict], Dict[str, str]]:
    from nyxuri.deploy import catalog, engine
    from nyxuri.state import store

    recs = store.all_plugins()
    ids = sorted(set(catalog.plugin_ids()) | set(recs))
    if not with_audit:
        return ids, recs, {}
    try:
        audit = engine.audit_plugins()
    except (OSError, ValueError, KeyError, TypeError, RuntimeError):
        audit = {}
    return ids, recs, audit


def _origin_label(origin: str) -> Tuple[str, str]:
    if origin == "shell":
        return msg("tui_ws_origin_shell"), "$nyx-dim"
    if origin == "third-party":
        return msg("tui_ws_origin_third_party"), "$accent"
    if origin == "official":
        return msg("tui_ws_origin_official"), "$nyx-dim"
    return "—", "$nyx-dim"


def detail_info(uid: str, known_ids: Optional[set] = None, audit: str = "") -> DetailInfo:
    from nyxuri.deploy import catalog, forms
    from nyxuri.deploy.manifest import living_path_display

    summary = ""
    path = ""
    form_names: Tuple[str, ...] = ()
    form_count = 0
    packages = ""
    depends = ""
    privilege = False
    support = "official"
    missing_pkgs: Tuple[str, ...] = ()
    category = ""
    search_bits = [uid]

    ids = known_ids if known_ids is not None else set(catalog.plugin_ids())
    is_residue = uid not in ids
    origin = catalog.plugin_origin(uid) if uid in ids else ""
    if origin:
        o_text, _ = _origin_label(origin)
        search_bits.append(o_text)

    if uid in ids:
        try:
            m = catalog.load_plugin(uid)
        except (OSError, ValueError, KeyError, TypeError):
            m = None
        if m is not None:
            support = str(getattr(m, "support", "official") or "official")
            category = str(m.category or "")
            if m.label and m.label != uid:
                search_bits.append(m.label)
            if m.category:
                search_bits.append(m.category)
            try:
                form_names = tuple(name for name, _, _ in forms.collect_forms(uid))
                form_count = len(form_names)
            except (OSError, ValueError, KeyError, TypeError):
                form_names = ()
                form_count = 0
            summary = m.summary() or ""
            if summary:
                search_bits.append(summary)
            if m.runtime:
                path = msg("tui_ws_detail_runtime")
            else:
                path = living_path_display(m)
            pkgs = (*m.packages_repo, *m.packages_aur, *m.packages_flatpak)
            packages = ", ".join(pkgs)
            depends = ", ".join(m.dependencies)
            privilege = bool(m.requires_root or m.system_paths)
            try:
                missing_pkgs = tuple(engine.missing_packages(m))
            except (OSError, ValueError, KeyError, TypeError, RuntimeError):
                missing_pkgs = ()

    return DetailInfo(
        uid=uid,
        origin=origin,
        summary=summary,
        path=path,
        form_count=form_count,
        packages=packages,
        depends=depends,
        privilege=privilege,
        audit=audit,
        search_blob=" ".join(search_bits).casefold(),
        forms=form_names,
        support=support,
        missing_pkgs=missing_pkgs,
        is_residue=is_residue,
        category=category,
    )
