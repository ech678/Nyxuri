"""Plugin manifests (``manifest.toml``) — table-driven interpreter over ``protocol_spec.json``.

A ``plugins/<plugin>/`` directory is Nyxuri's first-class plugin. No manifest
file means full defaults (plugin-model.md §4: 只写例外). A present manifest
must declare ``schemaVersion = 1`` and stay inside the closed vocabulary in
``nyxuri/deploy/protocol_spec.json``.
"""

from __future__ import annotations

import os
import re
import tomllib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, List, Optional, Sequence, Tuple

from nyxuri.deploy.protocol_spec import load_protocol_spec
from nyxuri.deploy.roots import METADATA_NAMES
from nyxuri.system import env as _system_env
from nyxuri.system.env import assert_contained, get_env, is_safe_leaf_name, log_msg
from nyxuri.system.i18n import get_lang

_SPEC = load_protocol_spec()
_M = _SPEC["manifest"]
_PATTERNS = _M["patterns"]
_SETTINGS_SPEC = _M["settings"]
_BW_SPEC = _M["barWidget"]
_SB_SPEC = _M["sidebar"]
_SVC_SPEC = _M["service"]
_CMP_SPEC = _M["compositor"]
_TOOL_SPEC = _M["tools"]

_MANIFEST_NAME = "manifest.toml"
REPO_META_NAMES: frozenset[str] = frozenset(_M["repoMetaNames"])
SCHEMA_VERSION: int = _M["schemaVersion"]

MORPHOLOGY_RUNTIME: str = _M["morphologyRuntime"]
MORPHOLOGY_MERGE: str = _M["morphologyMerge"]
MORPHOLOGY_HOOK_ONLY: str = _M["morphologyHookOnly"]
MORPHOLOGY_ATOMIC: str = _M["morphologyAtomic"]
_MORPHOLOGY_KEYS: Tuple[str, ...] = tuple(_M["morphologyKeys"])

KIND_CONFIG: str = _M["kindConfig"]
KIND_BAR_WIDGET: str = _M["kindBarWidget"]
KIND_SIDEBAR: str = _M["kindSidebar"]
KINDS: Tuple[str, ...] = tuple(_M["kinds"])

_TOP_KEYS: frozenset[str] = frozenset(_M["topKeys"])
SUPPORT_TIERS: Tuple[str, ...] = tuple(_M["supportTiers"])
_DESCRIPTION_LANGS: frozenset[str] = frozenset(_M["descriptionLangs"])
_RETIRED_KEYS: Dict[str, str] = dict(_M["retiredKeys"])

_ID_RE = re.compile(_PATTERNS["id"])
_BAR_WIDGET_DEFAULT_KEY_RE = re.compile(_PATTERNS["barWidgetDefaultKey"])
_SIDEBAR_ALIAS_RE = re.compile(_PATTERNS["sidebarAlias"])
_QML_PROPERTY_RE = re.compile(_PATTERNS["qmlProperty"])
_COMPOSITOR_ENV_RE = re.compile(_PATTERNS["compositorEnv"])

_ENTRY_KEYS: frozenset[str] = frozenset(_SETTINGS_SPEC["entryKeys"])
_ACTION_KEYS: frozenset[str] = frozenset(_SETTINGS_SPEC["actionKeys"])
_ACTION_SEARCH_KEYS: frozenset[str] = frozenset(_SETTINGS_SPEC["actionSearchKeys"])
_SETTING_CONTROL_TYPES: Tuple[str, ...] = tuple(_SETTINGS_SPEC["controlTypes"])
_SETTING_CONTROL_KEYS: frozenset[str] = frozenset(_SETTINGS_SPEC["controlKeys"])
_SETTING_CONTROL_OPTION_KEYS: frozenset[str] = frozenset(_SETTINGS_SPEC["controlOptionKeys"])
_CONFIRMATIONS: Tuple[str, ...] = tuple(_SETTINGS_SPEC["confirmations"])
AVAILABILITY: Tuple[str, ...] = tuple(_SETTINGS_SPEC["availability"])

_BAR_WIDGET_KEYS: frozenset[str] = frozenset(_BW_SPEC["keys"])
_BAR_WIDGET_ITEM_KEYS: frozenset[str] = frozenset(_BW_SPEC["itemKeys"])
_BAR_WIDGET_ORIENTATIONS: Tuple[str, ...] = tuple(_BW_SPEC["orientations"])
_BAR_WIDGET_VERTICAL_MODES: Tuple[str, ...] = tuple(_BW_SPEC["verticalModes"])
_BAR_WIDGET_PALETTES: Tuple[str, ...] = tuple(_BW_SPEC["palettes"])
_BAR_WIDGET_DEFAULTS: Dict[str, Any] = _BW_SPEC["defaults"]

_SIDEBAR_KEYS: frozenset[str] = frozenset(_SB_SPEC["keys"])
_SIDEBAR_ITEM_KEYS: frozenset[str] = frozenset(_SB_SPEC["itemKeys"])
_SIDEBAR_SIDES: Tuple[str, ...] = tuple(_SB_SPEC["sides"])
SIDEBAR_WIDTH_MIN: int = _SB_SPEC["widthMin"]
SIDEBAR_WIDTH_MAX: int = _SB_SPEC["widthMax"]
SIDEBAR_DEFAULT_WIDTH: int = _SB_SPEC["defaultWidth"]
SIDEBAR_BUILTIN_VOCABULARY: Tuple[str, ...] = tuple(_SPEC["shared"]["sidebarBuiltinVocabulary"])

_SERVICE_KEYS: frozenset[str] = frozenset(_SVC_SPEC["keys"])
_SERVICE_RESTARTS: Tuple[str, ...] = tuple(_SVC_SPEC["restarts"])
_SVC_BOUNDS = _SVC_SPEC["bounds"]
_SVC_DEFAULTS = _SVC_SPEC["defaults"]
SERVICE_HEALTH_TIMEOUT_MIN: int = _SVC_BOUNDS["healthTimeoutMs"][0]
SERVICE_HEALTH_TIMEOUT_MAX: int = _SVC_BOUNDS["healthTimeoutMs"][1]
SERVICE_DEFAULT_HEALTH_TIMEOUT: int = _SVC_DEFAULTS["healthTimeoutMs"]
SERVICE_MAX_RESTARTS_MIN: int = _SVC_BOUNDS["maxRestarts"][0]
SERVICE_MAX_RESTARTS_MAX: int = _SVC_BOUNDS["maxRestarts"][1]
SERVICE_DEFAULT_MAX_RESTARTS: int = _SVC_DEFAULTS["maxRestarts"]
SERVICE_BACKOFF_MIN: int = _SVC_BOUNDS["backoffMs"][0]
SERVICE_BACKOFF_MAX: int = _SVC_BOUNDS["backoffMs"][1]
SERVICE_DEFAULT_BACKOFF_MS: int = _SVC_DEFAULTS["backoffMs"]
SERVICE_DEFAULT_READY_PROPERTY: str = _SVC_DEFAULTS["readyProperty"]
SERVICE_DEFAULT_ERROR_PROPERTY: str = _SVC_DEFAULTS["errorProperty"]
SERVICE_DEFAULT_RESTART: str = _SVC_DEFAULTS["restart"]

_COMPOSITOR_CATEGORY: str = _CMP_SPEC["category"]
_COMPOSITOR_KEYS: frozenset[str] = frozenset(_CMP_SPEC["keys"])
COMPOSITOR_CAPABILITIES: Tuple[str, ...] = tuple(_CMP_SPEC["capabilities"])
_COMPOSITOR_RULE_KEYS: frozenset[str] = frozenset(_CMP_SPEC["ruleKeys"])

TOOL_ACTIONS: Tuple[str, ...] = tuple(_TOOL_SPEC["actions"])
_TOOL_KEYS: frozenset[str] = frozenset(_TOOL_SPEC["keys"])
_XDG_PREFIX = "xdg:"


@dataclass(frozen=True)
class ModuleManifest:
    """Resolved manifest for one plugin. Every field has a real value (defaults applied)."""

    id: str
    kinds: List[str]
    packages_repo: List[str]
    packages_aur: List[str]
    packages_flatpak: List[str]
    preserve: List[str]
    preserve_values: Dict[str, List[str]]
    chmod: List[str]
    label: str
    category: str
    dependencies: List[str]
    is_deployable: bool
    entry_points: Dict[str, str] = field(default_factory=dict)
    order: int = 0
    settings: List[dict[str, Any]] = field(default_factory=list)
    actions: List[dict[str, Any]] = field(default_factory=list)
    tools: List[dict[str, Any]] = field(default_factory=list)
    is_optional: bool = False
    post_install: str = ""
    post_remove: str = ""
    requires_root: bool = False
    system_paths: List[str] = field(default_factory=list)
    target: str = ""
    payload: List[str] = field(default_factory=list)
    merge: bool = False
    runtime: bool = False
    morphology: str = MORPHOLOGY_ATOMIC
    form_inherit: bool = False
    form_allow: List[str] = field(default_factory=list)
    form_standalone: List[str] = field(default_factory=list)
    form_include: List[str] = field(default_factory=list)
    form_exclude: List[str] = field(default_factory=list)
    form_reload: List[str] = field(default_factory=list)
    forms: Dict[str, dict[str, Any]] = field(default_factory=dict)
    origin: str = "official"
    support: str = "official"
    descriptions: Dict[str, str] = field(default_factory=dict)
    bar_widget: Optional[dict[str, Any]] = None
    bar_widgets: List[dict[str, Any]] = field(default_factory=list)
    sidebar: Optional[dict[str, Any]] = None
    sidebars: List[dict[str, Any]] = field(default_factory=list)
    service: Optional[dict[str, Any]] = None
    compositor: Optional[dict[str, Any]] = None

    def summary(self, lang: Optional[str] = None) -> str:
        """Return localized 1-line description if declared."""
        if not self.descriptions:
            return ""
        chosen = get_lang() if lang is None else lang
        return self.descriptions.get(chosen) or self.descriptions.get("en") or next(iter(self.descriptions.values()), "")

    @property
    def is_runtime(self) -> bool:
        return self.morphology == MORPHOLOGY_RUNTIME

    @property
    def is_merge(self) -> bool:
        return self.morphology == MORPHOLOGY_MERGE

    @property
    def is_hook_only(self) -> bool:
        return self.morphology == MORPHOLOGY_HOOK_ONLY

    @property
    def is_atomic(self) -> bool:
        return self.morphology == MORPHOLOGY_ATOMIC


@dataclass
class _ManifestState:
    cache: Optional[List[Tuple[str, ModuleManifest]]] = None


_STATE = _ManifestState()


# --- Generic table-driven validation helpers ---

def _check_keys(mapping: dict[str, Any], allowed: frozenset[str], label: str, suffix: str = "") -> None:
    unknown = sorted(set(mapping) - allowed)
    if unknown:
        raise ValueError(f"{label} '{unknown[0]}'{suffix}")


def _require_int_in_range(value: Any, field_name: str, low: int, high: int) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValueError(f"{field_name} must be an integer")
    if not low <= value <= high:
        raise ValueError(f"{field_name} must be between {low} and {high}")
    return value


def _require_str(value: Any, field_name: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"missing or invalid '{field_name}'")
    return value


def _require_stable_id(value: Any, field_name: str) -> str:
    text = _require_str(value, field_name)
    if not _ID_RE.fullmatch(text):
        raise ValueError(f"invalid stable id '{text}' ({field_name})")
    return text


def _require_number(value: Any, label: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{label} must be a number")
    return value


def _as_str_list(value: Any) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    if isinstance(value, (list, tuple)):
        return [item for item in value if isinstance(item, str)]
    return []


def _as_forms_dict(value: Any) -> Dict[str, dict[str, Any]]:
    if not isinstance(value, dict):
        return {}
    return {key: cfg for key, cfg in value.items() if isinstance(cfg, dict)}


def _as_str_map(value: Any) -> Dict[str, List[str]]:
    if not isinstance(value, dict):
        return {}
    result: Dict[str, List[str]] = {}
    for key, keys in value.items():
        if not isinstance(key, str):
            continue
        if isinstance(keys, str):
            result[key] = [keys]
        elif isinstance(keys, (list, tuple)):
            names = [name for name in keys if isinstance(name, str)]
            if names:
                result[key] = names
    return result


def _safe_rel_parts(value: str, field_name: str) -> List[str]:
    parts = value.replace("\\", "/").split("/")
    if (
        not parts
        or any(not part for part in parts)
        or value.startswith("/")
        or not all(is_safe_leaf_name(p) for p in parts)
    ):
        raise ValueError(f"unsafe relative path in manifest: '{value}' ({field_name})")
    return parts


def _require_contained_file(app_src: Path, parts: Sequence[str], field_name: str, value: str) -> None:
    current = app_src
    for part in parts:
        current = current / part
        if current.is_symlink():
            raise ValueError(f"{field_name} must not traverse a symlink: '{value}'")
    if not current.is_file():
        raise ValueError(f"{field_name} does not exist: '{value}'")


def _check_namespaced_id(raw_id: str, expected_id: str, prefix: str, *, require_prefix: bool) -> None:
    if not _ID_RE.fullmatch(raw_id) or "." not in raw_id:
        raise ValueError(f"{prefix} id '{raw_id}' must be a namespaced id (contain '.')")
    if require_prefix and raw_id != expected_id:
        ext = expected_id + "."
        if not raw_id.startswith(ext) or not _ID_RE.fullmatch(raw_id[len(ext):]):
            raise ValueError(f"{prefix}.id '{raw_id}' must be '{expected_id}' or '{expected_id}.<suffix>'")


def _validate_section_mode(
    data: dict[str, Any],
    kinds: Sequence[str],
    kind: str,
    single_key: str,
    multi_key: str,
) -> str:
    has_kind = kind in kinds
    has_single = single_key in data
    has_multi = multi_key in data
    if has_single and has_multi:
        raise ValueError(f"[{single_key}] and [[{multi_key}]] are mutually exclusive")
    if has_single and not has_kind:
        raise ValueError(f"[{single_key}] requires the {kind} kind")
    if has_multi and not has_kind:
        raise ValueError(f"[[{multi_key}]] requires the {kind} kind")
    if has_kind and not has_single and not has_multi:
        raise ValueError(f"{kind} kind requires a [{single_key}] table or [[{multi_key}]] array")
    return "multi" if has_multi else ("single" if has_single else "")


def _validate_nonempty_str_list(raw: Any, label: str, item_check: Optional[Callable[[str], None]] = None) -> List[str]:
    if not isinstance(raw, list) or not raw:
        raise ValueError(f"{label} must be a non-empty array")
    out: List[str] = []
    for item in raw:
        if not isinstance(item, str) or not item.strip():
            raise ValueError(f"{label} entries must be non-empty strings")
        if item_check is not None:
            item_check(item)
        out.append(item)
    return out


# --- Payload & filesystem helpers ---

def payload_matches(rel_posix: str, payload: List[str], *, is_dir: bool = False) -> bool:
    """True iff ``rel_posix`` belongs to the declared ``payload`` whitelist."""
    if not payload:
        return True
    for entry in payload:
        if rel_posix == entry or rel_posix.startswith(entry + "/"):
            return True
        if is_dir and entry.startswith(rel_posix + "/"):
            return True
    return False


def is_single_file_target(m: ModuleManifest, app_src: Optional[Path]) -> bool:
    """True iff ``m.target`` names a single file payload inside ``app_src``."""
    if not m.target or m.target.startswith((_XDG_PREFIX, "~/")) or app_src is None:
        return False
    leaf = m.target.replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]
    return (app_src / leaf).is_file()


def _is_deployable(app_src: Path) -> bool:
    try:
        return any(entry.name not in REPO_META_NAMES for entry in app_src.iterdir())
    except OSError:
        return False


# --- Section validators ---

def _validate_kinds(raw: Any) -> List[str]:
    kinds = _as_str_list(raw)
    if not kinds:
        raise ValueError("manifest key 'kinds' must be a non-empty array")
    if len(set(kinds)) != len(kinds):
        raise ValueError(f"duplicate kinds: {kinds}")
    for kind in kinds:
        if kind not in KINDS:
            raise ValueError(f"unknown kind '{kind}' (must be one of {KINDS})")
    return kinds


def _validate_entry_points(
    raw: Any,
    ui_kinds: Sequence[str],
    app_src: Path,
    *,
    forbidden_kinds: Tuple[str, ...] = (),
) -> Dict[str, str]:
    raw_map = {} if raw is None else raw
    if not isinstance(raw_map, dict):
        raise ValueError('entryPoints must be a table of kind = "path" entries')
    for kind in forbidden_kinds:
        if kind in raw_map:
            raise ValueError(
                f"entryPoints must not declare '{kind}' when [[barWidgets]] is used; "
                "each [[barWidgets]] entry declares its own entry"
            )
    if set(raw_map) != set(ui_kinds):
        raise ValueError(f"entryPoints must declare exactly the ui kinds {sorted(ui_kinds)}, got {sorted(raw_map)}")
    out: Dict[str, str] = {}
    for kind, value in raw_map.items():
        if not isinstance(value, str):
            raise ValueError(f"entryPoint '{kind}' must be a path string")
        parts = _safe_rel_parts(value, f"entryPoints.{kind}")
        if not value.endswith(".qml"):
            raise ValueError(f"entryPoint '{kind}' must be a .qml file: '{value}'")
        _require_contained_file(app_src, parts, f"entryPoint '{kind}'", value)
        out[kind] = value
    return out


def _validate_dependencies(raw: Any, expected_id: str) -> List[str]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("manifest key 'dependencies' must be an array of plugin ids")
    out: List[str] = []
    seen: set[str] = set()
    for item in raw:
        if not isinstance(item, str) or not item:
            raise ValueError("manifest key 'dependencies' entries must be non-empty strings")
        if item == expected_id:
            raise ValueError(f"dependency '{item}' must not be the plugin itself")
        if not _ID_RE.fullmatch(item):
            raise ValueError(f"invalid dependency plugin id '{item}'")
        if item in seen:
            raise ValueError(f"duplicate dependency '{item}'")
        seen.add(item)
        out.append(item)
    return out


def _validate_select_options(key: str, raw_options: Any) -> Tuple[List[dict[str, Any]], List[str]]:
    if not isinstance(raw_options, list) or not raw_options:
        raise ValueError(f"control '{key}' (select) needs a non-empty options array")
    values: List[str] = []
    out: List[dict[str, Any]] = []
    for option in raw_options:
        if not isinstance(option, dict):
            raise ValueError(f"control '{key}' options entries must be tables")
        _check_keys(option, _SETTING_CONTROL_OPTION_KEYS, f"control '{key}' option key", " is not in the vocabulary")
        value = _require_str(option.get("value"), f"control '{key}' option value")
        if value in values:
            raise ValueError(f"control '{key}' duplicate option value '{value}'")
        values.append(value)
        entry: dict[str, Any] = {
            "value": value,
            "label": _require_str(option.get("label"), f"control '{key}' option label"),
        }
        if "icon" in option:
            entry["icon"] = option["icon"]
        out.append(entry)
    return out, values


def _validate_one_control(
    settings_id: str,
    control: Any,
    seen_keys: set[str],
    seen_global: Optional[Dict[str, str]],
) -> dict[str, Any]:
    if not isinstance(control, dict):
        raise ValueError(f"settings '{settings_id}' controls entries must be tables")
    _check_keys(control, _SETTING_CONTROL_KEYS, f"settings '{settings_id}' control key", " is not in the vocabulary")
    key = _require_stable_id(control.get("key"), f"settings '{settings_id}' control.key")
    if "." in key or ":" in key:
        raise ValueError(f"settings '{settings_id}' control key '{key}' must be a leaf name (the storage namespace is plugin.key)")
    if key in seen_keys:
        raise ValueError(f"settings '{settings_id}' duplicate control key '{key}'")
    seen_keys.add(key)
    if seen_global is not None:
        if key in seen_global:
            raise ValueError(f"settings '{settings_id}' control key '{key}' is already declared by settings '{seen_global[key]}'")
        seen_global[key] = settings_id
    ctype = control.get("type")
    if ctype not in _SETTING_CONTROL_TYPES:
        raise ValueError(f"settings '{settings_id}' control '{key}' type must be one of {'/'.join(_SETTING_CONTROL_TYPES)}")
    normalized: dict[str, Any] = {
        "key": key,
        "type": ctype,
        "title": _require_str(control.get("title"), f"control '{key}' title"),
    }
    for opt_field in ("description", "icon"):
        if control.get(opt_field) is not None:
            normalized[opt_field] = _require_str(control.get(opt_field), f"control '{key}' {opt_field}")
    has_default = "default" in control
    if ctype == "select":
        options, values = _validate_select_options(key, control.get("options"))
        normalized["options"] = options
        if has_default:
            default = _require_str(control["default"], f"control '{key}' default")
            if default not in values:
                raise ValueError(f"control '{key}' default '{default}' is not an option value")
            normalized["default"] = default
    elif ctype in ("slider", "spin"):
        low = _require_number(control.get("min"), f"control '{key}' min")
        high = _require_number(control.get("max"), f"control '{key}' max")
        if not low < high:
            raise ValueError(f"control '{key}' min must be below max")
        step: float = 0.0 if ctype == "slider" else 1.0
        if "step" in control:
            step = _require_number(control["step"], f"control '{key}' step")
            if step < 0:
                raise ValueError(f"control '{key}' step must not be negative")
        normalized.update({"min": low, "max": high, "step": step})
        if has_default:
            default_num = _require_number(control["default"], f"control '{key}' default")
            if not low <= default_num <= high:
                raise ValueError(f"control '{key}' default is outside [min, max]")
            normalized["default"] = default_num
    elif has_default:
        if ctype == "switch":
            if not isinstance(control["default"], bool):
                raise ValueError(f"control '{key}' default must be a boolean")
            normalized["default"] = control["default"]
        else:
            normalized["default"] = _require_str(control["default"], f"control '{key}' default")
    return normalized


def _validate_setting_controls(
    settings_id: str,
    raw: Any,
    seen_control_keys: Optional[Dict[str, str]] = None,
) -> List[dict[str, Any]]:
    if not isinstance(raw, list) or not raw:
        raise ValueError(f"settings '{settings_id}' controls must be a non-empty array")
    seen_keys: set[str] = set()
    return [_validate_one_control(settings_id, c, seen_keys, seen_control_keys) for c in raw]


def _validate_settings_entry(
    entry: Any,
    app_src: Path,
    seen_ids: set[str],
    route_ids: set[str],
    seen_control_keys: Dict[str, str],
) -> dict[str, Any]:
    if not isinstance(entry, dict):
        raise ValueError("each [[settings]] entry must be a table")
    _check_keys(entry, _ENTRY_KEYS, "unknown [[settings]] key")
    entry_id = _require_stable_id(entry.get("id"), "settings.id")
    if entry_id in seen_ids:
        raise ValueError(f"duplicate settings id: '{entry_id}'")
    seen_ids.add(entry_id)
    forms = [name for name in ("source", "controls", "route") if name in entry]
    if len(forms) != 1:
        raise ValueError(f"settings '{entry_id}' must declare exactly one of source (panel page), controls (schema page) or route (anchor)")
    normalized: dict[str, Any] = {
        "id": entry_id,
        "title": _require_str(entry.get("title"), f"settings '{entry_id}' title"),
        "context": _require_str(entry.get("context"), f"settings '{entry_id}' context"),
        "icon": _require_str(entry.get("icon"), f"settings '{entry_id}' icon"),
        "aliases": _as_str_list(entry.get("aliases")),
    }
    if forms[0] in ("source", "controls"):
        if forms[0] == "source":
            source = entry["source"]
            if not isinstance(source, str) or not source.endswith(".qml"):
                raise ValueError(f"settings '{entry_id}' source must be a local QML filename")
            parts = _safe_rel_parts(source, f"settings '{entry_id}' source")
            _require_contained_file(app_src, parts, f"settings '{entry_id}' source", source)
            normalized["source"] = source
        else:
            normalized["controls"] = _validate_setting_controls(entry_id, entry["controls"], seen_control_keys)
        order = entry.get("order", 0)
        if isinstance(order, bool) or not isinstance(order, int):
            raise ValueError(f"settings '{entry_id}' order must be an integer")
        normalized.update({
            "description": _require_str(entry.get("description"), f"settings '{entry_id}' description"),
            "group": _require_str(entry.get("group"), f"settings '{entry_id}' group"),
            "order": order,
        })
        route_ids.add(entry_id)
    return normalized


def _validate_settings(raw: Any, app_src: Path) -> List[dict[str, Any]]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("settings must be an array of tables")
    seen_ids: set[str] = set()
    route_ids: set[str] = set()
    seen_control_keys: Dict[str, str] = {}
    out = [_validate_settings_entry(entry, app_src, seen_ids, route_ids, seen_control_keys) for entry in raw]
    for entry, normalized in zip(raw, out):
        if "source" in entry or "controls" in entry:
            path = entry["id"].split(".")
            if len(path) > 2:
                raise ValueError(f"settings '{entry['id']}' nests deeper than one level")
            if len(path) == 2 and path[0] not in route_ids:
                raise ValueError(f"settings '{entry['id']}' has no parent route '{path[0]}'")
        else:
            route = _require_str(entry.get("route"), f"settings '{entry['id']}' route")
            if route not in route_ids:
                raise ValueError(f"settings '{entry['id']}' points at unknown route '{route}'")
            normalized["route"] = route
    return out


def _validate_actions(raw: Any) -> List[dict[str, Any]]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("actions must be an array of tables")
    out: List[dict[str, Any]] = []
    seen_ids: set[str] = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[actions]] entry must be a table")
        _check_keys(entry, _ACTION_KEYS, "unknown [[actions]] key")
        action_id = _require_stable_id(entry.get("id"), "actions.id")
        if action_id in seen_ids:
            raise ValueError(f"duplicate action id: '{action_id}'")
        seen_ids.add(action_id)
        target = _require_str(entry.get("target"), f"action '{action_id}' target")
        method = _require_str(entry.get("method"), f"action '{action_id}' method")
        confirmation = entry.get("confirmation", "none")
        if confirmation not in _CONFIRMATIONS:
            raise ValueError(f"invalid confirmation: '{action_id}'")
        if target == "power-menu" and confirmation != "power-menu":
            raise ValueError(f"power actions must open the existing confirmation UI: '{action_id}'")
        if confirmation == "power-menu" and target != "power-menu":
            raise ValueError(f"confirmation 'power-menu' is only valid for target 'power-menu': '{action_id}'")
        availability = entry.get("availability", "always")
        if availability not in AVAILABILITY:
            raise ValueError(f"unknown availability: '{action_id}'")
        search = entry.get("search")
        if not isinstance(search, dict):
            raise ValueError(f"action '{action_id}' must declare a search table")
        _check_keys(search, _ACTION_SEARCH_KEYS, f"unknown action search key '{action_id}':")
        out.append({
            "id": action_id,
            "target": target,
            "method": method,
            "args": _as_str_list(entry.get("args")),
            "confirmation": confirmation,
            "availability": availability,
            "search": {
                "title": _require_str(search.get("title"), f"action '{action_id}' title"),
                "description": _require_str(search.get("description"), f"action '{action_id}' description"),
                "context": _require_str(search.get("context"), f"action '{action_id}' context"),
                "icon": _require_str(search.get("icon"), f"action '{action_id}' icon"),
                "aliases": _as_str_list(search.get("aliases")),
            },
        })
    return out


def _validate_tools(raw: Any, app_src: Path) -> List[dict[str, Any]]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("tools must be an array of tables")
    out: List[dict[str, Any]] = []
    seen_ids: set[str] = set()
    seen_actions: set[str] = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[tools]] entry must be a table")
        _check_keys(entry, _TOOL_KEYS, "unknown [[tools]] key")
        tool_id = _require_stable_id(entry.get("id"), "tools.id")
        if tool_id in seen_ids:
            raise ValueError(f"duplicate tool id: '{tool_id}'")
        seen_ids.add(tool_id)
        action = _require_str(entry.get("action"), f"tool '{tool_id}' action")
        if action not in TOOL_ACTIONS:
            raise ValueError(f"tool '{tool_id}' action '{action}' is not in the vocabulary (must be one of {'/'.join(TOOL_ACTIONS)})")
        if action in seen_actions:
            raise ValueError(f"duplicate tool action: '{action}'")
        seen_actions.add(action)
        entry_path = _require_str(entry.get("entry"), f"tool '{tool_id}' entry")
        _require_contained_file(app_src, _safe_rel_parts(entry_path, f"tools '{tool_id}' entry"), f"tools '{tool_id}' entry", entry_path)
        raw_args = entry.get("args", [])
        if not isinstance(raw_args, list) or not all(isinstance(arg, str) for arg in raw_args):
            raise ValueError(f"tool '{tool_id}' args must be an array of strings")
        normalized: Dict[str, Any] = {"id": tool_id, "action": action, "entry": entry_path, "args": list(raw_args)}
        for field_name in ("label", "description"):
            if entry.get(field_name) is not None:
                normalized[field_name] = _require_str(entry.get(field_name), f"tool '{tool_id}' {field_name}")
        out.append(normalized)
    return out


def _validate_bar_widget_defaults(raw_defaults: Any, prefix: str) -> Dict[str, Any]:
    if not isinstance(raw_defaults, dict):
        raise ValueError(f"{prefix}.defaults must be a table")
    defaults: Dict[str, Any] = {}
    for key, value in raw_defaults.items():
        if not isinstance(key, str) or not _BAR_WIDGET_DEFAULT_KEY_RE.fullmatch(key):
            raise ValueError(f"{prefix}.defaults key '{key}' must be a leaf name")
        if isinstance(value, list):
            if not all(isinstance(item, str) for item in value):
                raise ValueError(f"{prefix}.defaults '{key}' array values must be strings")
            defaults[key] = list(value)
        elif isinstance(value, (bool, int, float, str)):
            defaults[key] = value
        else:
            raise ValueError(f"{prefix}.defaults '{key}' must be a scalar or string array")
    return defaults


def _normalize_bar_widget_fields(raw: Dict[str, Any], prefix: str, app_src: Path) -> Dict[str, Any]:
    icon = raw.get("icon")
    if not isinstance(icon, str) or not icon.strip():
        raise ValueError(f"{prefix}.icon must be a non-empty string")
    out: Dict[str, Any] = {"icon": icon}
    if "options" in raw:
        candidate = raw["options"]
        if not isinstance(candidate, str):
            raise ValueError(f"{prefix}.options must be a safe relative path")
        _require_contained_file(app_src, _safe_rel_parts(candidate, f"{prefix}.options"), f"{prefix}.options", candidate)
        out["options"] = candidate
    orientations = list(_BAR_WIDGET_DEFAULTS["orientations"])
    if "orientations" in raw:
        raw_orientations = raw["orientations"]
        if not isinstance(raw_orientations, list) or not raw_orientations:
            raise ValueError(f"{prefix}.orientations must be a non-empty array")
        orientations = []
        seen: set[str] = set()
        for orientation in raw_orientations:
            if not isinstance(orientation, str) or orientation not in _BAR_WIDGET_ORIENTATIONS or orientation in seen:
                raise ValueError(f"{prefix}.orientations has invalid or duplicate value '{orientation}'")
            seen.add(orientation)
            orientations.append(orientation)
    if "vertical" in orientations:
        candidate = raw.get("verticalMode")
        if not isinstance(candidate, str) or candidate not in _BAR_WIDGET_VERTICAL_MODES:
            raise ValueError(f"{prefix}.verticalMode '{candidate}' is invalid: must be one of {'/'.join(_BAR_WIDGET_VERTICAL_MODES)} (required for vertical orientation)")
        out["verticalMode"] = candidate
    elif "verticalMode" in raw:
        raise ValueError(f"{prefix}.verticalMode requires vertical orientation")
    defaults = _validate_bar_widget_defaults(raw["defaults"], prefix) if "defaults" in raw else {}
    material_pill = raw.get("materialPill", _BAR_WIDGET_DEFAULTS["materialPill"])
    if not isinstance(material_pill, bool):
        raise ValueError(f"{prefix}.materialPill must be a boolean")
    palette = raw.get("palette", _BAR_WIDGET_DEFAULTS["palette"])
    if not isinstance(palette, str) or palette not in _BAR_WIDGET_PALETTES:
        raise ValueError(f"{prefix}.palette '{palette}' is invalid: must be one of {'/'.join(_BAR_WIDGET_PALETTES)}")
    out.update({"orientations": orientations, "defaults": defaults, "materialPill": material_pill, "palette": palette})
    return out


def _validate_bar_widget(raw: Any, expected_id: str, app_src: Path) -> Optional[dict[str, Any]]:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("barWidget must be a table")
    _check_keys(raw, _BAR_WIDGET_KEYS, "unknown barWidget key")
    if "." not in expected_id:
        raise ValueError("bar-widget plugin id must be namespaced (contain '.')")
    return _normalize_bar_widget_fields(raw, "barWidget", app_src)


def _validate_bar_widgets(raw: Any, expected_id: str, app_src: Path) -> List[dict[str, Any]]:
    if not isinstance(raw, list) or not raw:
        raise ValueError("barWidgets must be a non-empty array of tables")
    out: List[dict[str, Any]] = []
    seen_ids: set[str] = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[barWidgets]] entry must be a table")
        _check_keys(entry, _BAR_WIDGET_ITEM_KEYS, "unknown [[barWidgets]] key")
        widget_id = _require_str(entry.get("id"), "barWidgets.id")
        if not _ID_RE.fullmatch(widget_id):
            raise ValueError(f"invalid bar widget id '{widget_id}'")
        if "." not in widget_id:
            raise ValueError("bar widget id must be namespaced (contain '.')")
        if widget_id != expected_id:
            ext = expected_id + "."
            if not widget_id.startswith(ext) or not _ID_RE.fullmatch(widget_id[len(ext):]):
                raise ValueError(f"bar widget id '{widget_id}' must be '{expected_id}' or '{expected_id}.<suffix>'")
        if widget_id in seen_ids:
            raise ValueError(f"duplicate bar widget id '{widget_id}'")
        seen_ids.add(widget_id)
        entry_value = entry.get("entry")
        if not isinstance(entry_value, str) or not entry_value:
            raise ValueError(f"barWidgets '{widget_id}' entry must be a safe relative path")
        parts = _safe_rel_parts(entry_value, f"barWidgets '{widget_id}' entry")
        if not entry_value.endswith(".qml"):
            raise ValueError(f"barWidgets '{widget_id}' entry must be a .qml file: '{entry_value}'")
        _require_contained_file(app_src, parts, f"barWidgets '{widget_id}' entry", entry_value)
        fields = _normalize_bar_widget_fields(entry, f"barWidgets '{widget_id}'", app_src)
        singleton = entry.get("singleton", _BAR_WIDGET_DEFAULTS["singleton"])
        if not isinstance(singleton, bool):
            raise ValueError(f"barWidgets '{widget_id}' singleton must be a boolean")
        out.append({"id": widget_id, "entry": entry_value, "singleton": singleton, **fields})
    return out


def _normalize_sidebar_fields(
    raw: Any,
    expected_id: str,
    prefix: str,
    *,
    require_id: bool,
    require_prefix: bool,
) -> dict[str, Any]:
    if not isinstance(raw, dict):
        raise ValueError(f"{prefix} must be a table")
    raw_id = raw.get("id")
    if raw_id is None and not require_id:
        raw_id = expected_id
    if not isinstance(raw_id, str) or not raw_id:
        raise ValueError("sidebar.id must be a non-empty string")
    if raw_id in SIDEBAR_BUILTIN_VOCABULARY:
        raise ValueError(f"sidebar id '{raw_id}' collides with a built-in sidebar role")
    if not _ID_RE.fullmatch(raw_id) or "." not in raw_id:
        raise ValueError(f"sidebar id '{raw_id}' must be a namespaced id (contain '.')")
    if require_prefix and raw_id != expected_id and not raw_id.startswith(expected_id + "."):
        raise ValueError(f"{prefix}.id '{raw_id}' must be '{expected_id}' or '{expected_id}.<suffix>'")
    icon = raw.get("icon")
    if not isinstance(icon, str) or not icon.strip():
        raise ValueError(f"{prefix}.icon must be a non-empty string")
    side = raw.get("side")
    if side not in _SIDEBAR_SIDES:
        raise ValueError(f"{prefix}.side must be 'left' or 'right'")
    aliases: List[str] = []
    if "aliases" in raw:
        seen: set[str] = set()
        def _check_alias(alias: str) -> None:
            if alias != alias.lower():
                raise ValueError(f"sidebar alias '{alias}' must be lowercase")
            if not _SIDEBAR_ALIAS_RE.fullmatch(alias):
                raise ValueError(f"invalid sidebar alias '{alias}'")
            if alias in SIDEBAR_BUILTIN_VOCABULARY:
                raise ValueError(f"sidebar alias '{alias}' collides with a built-in sidebar role")
            if alias in seen:
                raise ValueError(f"duplicate sidebar alias '{alias}'")
            seen.add(alias)
        aliases = _validate_nonempty_str_list(raw["aliases"], f"{prefix}.aliases", _check_alias)
    width = _require_int_in_range(raw.get("width", SIDEBAR_DEFAULT_WIDTH), f"{prefix}.width", SIDEBAR_WIDTH_MIN, SIDEBAR_WIDTH_MAX)
    return {"id": raw_id, "icon": icon, "side": side, "aliases": aliases, "width": width}


def _validate_sidebar(raw: Any, expected_id: str) -> Optional[dict[str, Any]]:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("sidebar must be a table")
    _check_keys(raw, _SIDEBAR_KEYS, "unknown sidebar key")
    return _normalize_sidebar_fields(raw, expected_id, "sidebar", require_id=False, require_prefix=False)


def _validate_sidebars(raw: Any, expected_id: str, app_src: Path) -> List[dict[str, Any]]:
    if not isinstance(raw, list) or not raw:
        raise ValueError("sidebars must be a non-empty array of tables")
    out: List[dict[str, Any]] = []
    seen_ids: set[str] = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[sidebars]] entry must be a table")
        _check_keys(entry, _SIDEBAR_ITEM_KEYS, "unknown [[sidebars]] key")
        raw_id = entry.get("id")
        if not isinstance(raw_id, str) or not raw_id:
            raise ValueError("sidebar.id must be a non-empty string")
        if raw_id in seen_ids:
            raise ValueError(f"duplicate sidebar id '{raw_id}'")
        seen_ids.add(raw_id)
        entry_value = entry.get("entry")
        if not isinstance(entry_value, str) or not entry_value:
            raise ValueError(f"sidebar '{raw_id}' entry must be a safe relative path")
        parts = _safe_rel_parts(entry_value, f"sidebar '{raw_id}' entry")
        if not entry_value.endswith(".qml"):
            raise ValueError(f"sidebar '{raw_id}' entry must be a .qml file: '{entry_value}'")
        _require_contained_file(app_src, parts, f"sidebar '{raw_id}' entry", entry_value)
        fields = _normalize_sidebar_fields(entry, expected_id, f"sidebar '{raw_id}'", require_id=True, require_prefix=True)
        out.append({**fields, "entry": entry_value})
    return out


def _validate_service(raw: Any) -> Optional[dict[str, Any]]:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("service must be a table")
    _check_keys(raw, _SERVICE_KEYS, "unknown service key")

    def _prop(field_name: str, default: str) -> str:
        value = raw.get(field_name, default)
        if not isinstance(value, str) or not _QML_PROPERTY_RE.fullmatch(value):
            raise ValueError(f"service.{field_name} must be a safe QML property name")
        return value

    ready = _prop("readyProperty", SERVICE_DEFAULT_READY_PROPERTY)
    error = _prop("errorProperty", SERVICE_DEFAULT_ERROR_PROPERTY)
    if ready == error:
        raise ValueError("service.readyProperty and service.errorProperty must differ")
    restart = raw.get("restart", SERVICE_DEFAULT_RESTART)
    if restart not in _SERVICE_RESTARTS:
        raise ValueError(f"service.restart must be one of {'/'.join(_SERVICE_RESTARTS)}")
    return {
        "readyProperty": ready,
        "errorProperty": error,
        "healthTimeoutMs": _require_int_in_range(raw.get("healthTimeoutMs", SERVICE_DEFAULT_HEALTH_TIMEOUT), "service.healthTimeoutMs", SERVICE_HEALTH_TIMEOUT_MIN, SERVICE_HEALTH_TIMEOUT_MAX),
        "restart": restart,
        "maxRestarts": _require_int_in_range(raw.get("maxRestarts", SERVICE_DEFAULT_MAX_RESTARTS), "service.maxRestarts", SERVICE_MAX_RESTARTS_MIN, SERVICE_MAX_RESTARTS_MAX),
        "backoffMs": _require_int_in_range(raw.get("backoffMs", SERVICE_DEFAULT_BACKOFF_MS), "service.backoffMs", SERVICE_BACKOFF_MIN, SERVICE_BACKOFF_MAX),
    }


def _validate_compositor_session(raw_session: Any) -> List[dict[str, Any]]:
    if not isinstance(raw_session, list) or not raw_session:
        raise ValueError("compositor.session must be a non-empty array")
    session: List[dict[str, Any]] = []
    for rule in raw_session:
        if not isinstance(rule, dict):
            raise ValueError("compositor.session rules must be tables")
        _check_keys(rule, _COMPOSITOR_RULE_KEYS, "unknown compositor.session rule key")
        normalized: Dict[str, Any] = {}
        if "desktop" in rule:
            desktop = rule["desktop"]
            if not isinstance(desktop, str) or not desktop.strip():
                raise ValueError("compositor.session desktop must be a non-empty string")
            normalized["desktop"] = desktop
        if "env" in rule:
            raw_env = rule["env"]
            if not isinstance(raw_env, list) or not raw_env:
                raise ValueError("compositor.session env must be a non-empty array")
            names: List[str] = []
            for name in raw_env:
                if not isinstance(name, str) or not _COMPOSITOR_ENV_RE.fullmatch(name):
                    raise ValueError(f"compositor.session env name '{name}' is invalid")
                names.append(name)
            normalized["env"] = names
        if "desktop" not in rule and "env" not in rule:
            raise ValueError("compositor.session rule needs desktop or env")
        if "priority" in rule:
            priority = rule["priority"]
            if isinstance(priority, bool) or not isinstance(priority, int):
                raise ValueError("compositor.session priority must be an integer")
            normalized["priority"] = priority
        session.append(normalized)
    return session


def _validate_compositor(raw: Any, category: str, *, require_session: bool = False) -> Optional[dict[str, Any]]:
    if raw is None:
        return None
    if category != _COMPOSITOR_CATEGORY:
        raise ValueError('compositor table requires category = "compositor"')
    if not isinstance(raw, dict):
        raise ValueError("compositor must be a table")
    _check_keys(raw, _COMPOSITOR_KEYS, "unknown compositor key")
    out: Dict[str, Any] = {}
    if "session" in raw:
        out["session"] = _validate_compositor_session(raw["session"])
    elif require_session:
        raise ValueError("compositor.session must be a non-empty array")
    if "capabilities" in raw:
        raw_caps = raw["capabilities"]
        if not isinstance(raw_caps, list) or not raw_caps:
            raise ValueError("compositor.capabilities must be a non-empty array")
        caps: List[str] = []
        for cap in raw_caps:
            if not isinstance(cap, str) or cap not in COMPOSITOR_CAPABILITIES:
                raise ValueError(f"unknown compositor capability '{cap}' (must be one of {'/'.join(COMPOSITOR_CAPABILITIES)})")
            if cap in caps:
                raise ValueError(f"duplicate compositor capability '{cap}'")
            caps.append(cap)
        out["capabilities"] = caps
    if "outputs_cmd" in raw:
        out["outputs_cmd"] = _validate_nonempty_str_list(raw["outputs_cmd"], "compositor.outputs_cmd")
    if "main" in raw:
        if not isinstance(raw["main"], bool):
            raise ValueError("compositor.main must be a boolean")
        out["main"] = raw["main"]
    if "start_cmd" in raw:
        start_cmd = raw["start_cmd"]
        if not isinstance(start_cmd, str) or not start_cmd.strip():
            raise ValueError("compositor.start_cmd must be a non-empty string")
        out["start_cmd"] = start_cmd
    if not out:
        raise ValueError("compositor.session must be a non-empty array")
    return out


def validate_compositor_mains(entries: Sequence[Tuple[str, ModuleManifest]]) -> None:
    mains = sorted(name for name, m in entries if m.compositor and m.compositor.get("main") is True)
    if len(mains) > 1:
        raise ValueError("multiple compositors declare main = true: " + ", ".join(mains))


# --- Path resolution ---

def _resolve_xdg_target(target: str) -> Path:
    kind, _, rest = target[len(_XDG_PREFIX):].partition("/")
    kind = kind.upper()
    if not rest:
        raise ValueError(f"unsupported xdg: target '{target}'")
    parts = [p for p in rest.replace("\\", "/").split("/") if p]
    if not parts or not all(is_safe_leaf_name(p) for p in parts):
        raise ValueError(f"unsafe xdg: target path '{target}'")
    base = _system_env.get_pics_dir() if kind == "PICTURES" else _system_env.get_xdg_user_dir(kind)
    return assert_contained(base.joinpath(*parts), base)


def living_path(m: ModuleManifest, config_dir: Path) -> Path:
    """Resolve a plugin's living-area path (plugin-model.md §4 target exception)."""
    if m.target.startswith(_XDG_PREFIX):
        return _resolve_xdg_target(m.target)
    if m.target.startswith("~/"):
        return assert_contained(Path(os.path.expanduser(m.target)), get_env().home)
    if m.target.startswith(("~", "/")):
        raise ValueError(f"unsupported absolute target '{m.target}'")
    raw = m.target or (f"nyxuri/plugins/{m.id}" if m.origin == "third-party" else m.id)
    parts = [p for p in raw.replace("\\", "/").split("/") if p]
    if not parts or not all(is_safe_leaf_name(p) for p in parts):
        raise ValueError(f"unsafe plugin target '{raw}'")
    return assert_contained(config_dir.joinpath(*parts), config_dir)


def display_path(dest: Path) -> str:
    home = get_env().home
    return "~/" + dest.relative_to(home).as_posix() if dest.is_relative_to(home) else str(dest)


def living_path_display(m: ModuleManifest) -> str:
    return display_path(living_path(m, get_env().config_dir))


# --- Manifest loading helpers ---

def _detect_origin(app_src: Path, origin: str) -> str:
    if origin:
        return origin
    try:
        return "third-party" if app_src.is_relative_to(get_env().data_dir / "plugins") else "official"
    except (OSError, ValueError):
        return "official"


def _read_manifest_data(app_src: Path, expected_id: str) -> Tuple[dict[str, Any], List[str]]:
    mpath = app_src / _MANIFEST_NAME
    if mpath.is_symlink():
        raise ValueError("manifest.toml must not be a symlink")
    if app_src.is_symlink():
        raise ValueError(f"plugin directory must not be a symlink: '{app_src}'")
    if not mpath.is_file():
        return {}, [KIND_CONFIG]
    with open(mpath, "rb") as handle:
        data = tomllib.load(handle)
    for key in data:
        if key in _RETIRED_KEYS:
            raise ValueError(f"manifest key '{key}' is {_RETIRED_KEYS[key]}")
        if key not in _TOP_KEYS:
            raise ValueError(f"unknown manifest key '{key}' (the schema is a closed vocabulary)")
    sv = data.get("schemaVersion")
    if isinstance(sv, bool) or sv != SCHEMA_VERSION:
        raise ValueError(f"manifest must declare schemaVersion = {SCHEMA_VERSION} (new-form only)")
    if data.get("id") != expected_id:
        raise ValueError(
            f"manifest id '{data.get('id')}' does not match the registry id "
            f"'{expected_id}' (ids derive from the blueprint root and directory name)"
        )
    return data, _validate_kinds(data.get("kinds"))


def _validate_preserve_and_hooks(
    data: dict[str, Any],
    manifest_forms: Dict[str, dict[str, Any]],
) -> Tuple[List[str], Dict[str, List[str]], str, str]:
    manifest_preserve = _as_str_list(data.get("preserve"))
    for slot_cfg in manifest_forms.values():
        target = slot_cfg.get("target")
        if target is not None and not isinstance(target, str):
            raise ValueError(f"unsafe preserve path in manifest: '{target}'")
        if target and target not in manifest_preserve:
            manifest_preserve.append(target)
    for p in manifest_preserve:
        parts = [part for part in p.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts) or Path(p).is_absolute():
            raise ValueError(f"unsafe preserve path in manifest: '{p}'")
    raw_pv = _as_str_map(data.get("preserve_values"))
    for k in raw_pv:
        parts = [part for part in k.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts) or Path(k).is_absolute():
            raise ValueError(f"unsafe preserve_values key in manifest: '{k}'")
    post_install = str(data.get("post_install", ""))
    if post_install and not is_safe_leaf_name(post_install):
        raise ValueError(f"unsafe post_install hook in manifest: '{post_install}'")
    post_remove = str(data.get("post_remove", ""))
    if post_remove and not is_safe_leaf_name(post_remove):
        raise ValueError(f"unsafe post_remove hook in manifest: '{post_remove}'")
    return manifest_preserve, raw_pv, post_install, post_remove


def _validate_payload_and_target(data: dict[str, Any], kinds: Sequence[str]) -> Tuple[List[str], str]:
    payload: List[str] = []
    if "payload" in data:
        raw_payload = data["payload"]
        if not isinstance(raw_payload, list) or not all(isinstance(item, str) for item in raw_payload):
            raise ValueError("manifest key 'payload' must be an array of relative path strings")
        if KIND_CONFIG not in kinds and raw_payload:
            raise ValueError("manifest key 'payload' requires kinds to include 'config'")
        forbidden = REPO_META_NAMES | {"__forms__"}
        seen: set[str] = set()
        for entry in raw_payload:
            parts = _safe_rel_parts(entry, "payload")
            if any(part in forbidden for part in parts):
                raise ValueError(f"payload entry '{entry}' references forbidden metadata path")
            norm = "/".join(parts)
            if norm not in seen:
                seen.add(norm)
                payload.append(norm)
    target = str(data.get("target", ""))
    if target.startswith(_XDG_PREFIX):
        pass
    elif target.startswith("~"):
        if not target.startswith("~/"):
            raise ValueError(f"target must be '~/<path>', not '{target}'")
        parts = [part for part in target[2:].replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts):
            raise ValueError(f"unsafe target path in manifest: '{target}'")
    elif target.startswith("/"):
        raise ValueError(f"absolute target is not allowed in a manifest: '{target}'")
    elif target:
        parts = [part for part in target.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts):
            raise ValueError(f"unsafe target path in manifest: '{target}'")
    return payload, target


def _resolve_morphology(data: dict[str, Any], kinds: Sequence[str], deployable: bool, target_str: str) -> str:
    raw = data.get("morphology")
    if KIND_CONFIG not in kinds:
        if raw is not None:
            raise ValueError("morphology is declared but kinds carry no 'config' — ui kinds are state-form by definition")
        return MORPHOLOGY_RUNTIME
    if raw is not None:
        if raw not in _MORPHOLOGY_KEYS:
            raise ValueError(f"unsupported morphology: '{raw}' (must be one of {_MORPHOLOGY_KEYS})")
        return str(raw)
    return MORPHOLOGY_HOOK_ONLY if (not deployable and not target_str) else MORPHOLOGY_ATOMIC


def _parse_descriptions(raw_desc: Any) -> Dict[str, str]:
    if raw_desc is None:
        return {}
    if isinstance(raw_desc, str):
        text = raw_desc.strip()
        return {"zh": text, "en": text} if text else {}
    if isinstance(raw_desc, dict):
        unknown = sorted(set(raw_desc) - _DESCRIPTION_LANGS)
        if unknown:
            raise ValueError(f"manifest description only supports 'zh'/'en', got '{unknown[0]}'")
        out: Dict[str, str] = {}
        for k, v in raw_desc.items():
            if not isinstance(v, str):
                raise ValueError(f"manifest description.{k} must be a string")
            if v.strip():
                out[k] = v.strip()
        return out
    raise ValueError("manifest key 'description' must be a string or {zh, en} table")


def _resolve_bar_widgets(
    data: dict[str, Any],
    bar_widget_mode: str,
    expected_id: str,
    app_src: Path,
    entry_points: Dict[str, str],
) -> Tuple[Optional[dict[str, Any]], List[dict[str, Any]]]:
    if bar_widget_mode == "single":
        bw = _validate_bar_widget(data.get("barWidget"), expected_id, app_src)
        assert bw is not None
        full = {"id": expected_id, "entry": entry_points[KIND_BAR_WIDGET], "singleton": False, **bw}
        return bw, [full]
    if bar_widget_mode == "multi":
        widgets = _validate_bar_widgets(data.get("barWidgets"), expected_id, app_src)
        first = {k: v for k, v in widgets[0].items() if k not in ("id", "entry", "singleton")}
        return first, widgets
    return None, []


def _resolve_sidebars(
    data: dict[str, Any],
    sidebar_mode: str,
    expected_id: str,
    app_src: Path,
    entry_points: Dict[str, str],
) -> Tuple[Optional[dict[str, Any]], List[dict[str, Any]]]:
    if sidebar_mode == "single":
        sb = _validate_sidebar(data.get("sidebar"), expected_id)
        return sb, ([{**sb, "entry": entry_points[KIND_SIDEBAR]}] if sb is not None else [])
    if sidebar_mode == "multi":
        panels = _validate_sidebars(data.get("sidebars"), expected_id, app_src)
        first = {k: v for k, v in panels[0].items() if k != "entry"}
        return first, panels
    return None, []


def _validate_manifest_meta(data: dict[str, Any], expected_id: str) -> Tuple[int, str, str, Dict[str, str]]:
    order = data.get("order", 0)
    if isinstance(order, bool) or not isinstance(order, int):
        raise ValueError("manifest key 'order' must be an integer")
    label = data.get("label", expected_id)
    if not isinstance(label, str) or not label.strip():
        raise ValueError("manifest key 'label' must be a non-empty string")
    support = data.get("support", "official")
    if not isinstance(support, str) or support not in SUPPORT_TIERS:
        raise ValueError(f"unsupported manifest support '{support}' (must be one of {SUPPORT_TIERS})")
    return order, label, support, _parse_descriptions(data.get("description"))


def load_manifest(app_src: Path, *, namespace: str = "", origin: str = "") -> ModuleManifest:
    """Load a manifest for a plugin directory; defaults derived from the id."""
    resolved_origin = _detect_origin(app_src, origin)
    expected_id = namespace + app_src.name
    data, kinds = _read_manifest_data(app_src, expected_id)
    ui_kinds = [kind for kind in kinds if kind != KIND_CONFIG]
    bw_mode = _validate_section_mode(data, kinds, KIND_BAR_WIDGET, "barWidget", "barWidgets")
    sb_mode = _validate_section_mode(data, kinds, KIND_SIDEBAR, "sidebar", "sidebars")
    if KIND_BAR_WIDGET in kinds and "." not in expected_id:
        raise ValueError("bar-widget plugin id must be namespaced (contain '.')")
    if "service" in data and "service" not in kinds:
        raise ValueError("[service] requires the service kind")
    dependencies = _validate_dependencies(data.get("dependencies"), expected_id)
    forbidden: Tuple[str, ...] = tuple(
        k for k, m in ((KIND_BAR_WIDGET, bw_mode), (KIND_SIDEBAR, sb_mode)) if m == "multi"
    )
    req_entries = [k for k in ui_kinds if k not in forbidden]
    entry_points = _validate_entry_points(data.get("entryPoints"), req_entries, app_src, forbidden_kinds=forbidden)
    forms = data.get("forms", {}) or {}
    privilege = data.get("privilege", {}) or {}
    manifest_forms = _as_forms_dict(forms)
    preserve, preserve_values, post_install, post_remove = _validate_preserve_and_hooks(data, manifest_forms)
    payload, target = _validate_payload_and_target(data, kinds)
    deployable = (KIND_CONFIG in kinds) and _is_deployable(app_src)
    morphology = _resolve_morphology(data, kinds, deployable, target)
    order, label, support, descriptions = _validate_manifest_meta(data, expected_id)
    category = str(data.get("category", ""))
    bar_widget, bar_widgets = _resolve_bar_widgets(data, bw_mode, expected_id, app_src, entry_points)
    sidebar, sidebars = _resolve_sidebars(data, sb_mode, expected_id, app_src, entry_points)
    service = _validate_service(data.get("service"))
    req_session = namespace == "shell." or resolved_origin == "third-party"
    compositor = _validate_compositor(data.get("compositor"), category, require_session=req_session)
    if category == _COMPOSITOR_CATEGORY and compositor is None and req_session:
        raise ValueError("compositor plugins must declare [compositor].session")
    raw_repo = data.get("packages")
    pkg_repo = _as_str_list(raw_repo) if raw_repo is not None else ([app_src.name] if KIND_CONFIG in kinds else [])
    return ModuleManifest(
        id=expected_id, kinds=kinds, entry_points=entry_points, order=order,
        settings=_validate_settings(data.get("settings"), app_src),
        actions=_validate_actions(data.get("actions")),
        tools=_validate_tools(data.get("tools"), app_src),
        packages_repo=pkg_repo,
        packages_aur=_as_str_list(data.get("packages_aur")),
        packages_flatpak=_as_str_list(data.get("packages_flatpak")),
        preserve=preserve, preserve_values=preserve_values,
        chmod=_as_str_list(data.get("chmod")), label=label, category=category,
        dependencies=dependencies, is_deployable=deployable,
        is_optional=bool(data.get("optional", False)),
        post_install=post_install, post_remove=post_remove,
        requires_root=bool(privilege.get("requires_root", False)),
        system_paths=_as_str_list(privilege.get("system_paths")),
        target=target, payload=payload,
        merge=(morphology == MORPHOLOGY_MERGE), runtime=(morphology == MORPHOLOGY_RUNTIME),
        morphology=morphology, form_inherit=bool(forms.get("inherit")),
        form_allow=_as_str_list(forms.get("allow")),
        form_standalone=_as_str_list(forms.get("standalone")),
        form_include=_as_str_list(forms.get("include")),
        form_exclude=_as_str_list(forms.get("exclude")),
        form_reload=_as_str_list(forms.get("reload")),
        forms=manifest_forms, origin=resolved_origin, support=support,
        descriptions=descriptions, bar_widget=bar_widget, bar_widgets=bar_widgets,
        sidebar=sidebar, sidebars=sidebars, service=service, compositor=compositor,
    )


def _app_src(app_name: str) -> Path:
    from nyxuri.deploy.roots import plugin_root

    root = plugin_root(app_name)
    return root if root is not None else get_env().plugins_src / app_name


def load_manifest_for(app_name: str) -> ModuleManifest:
    """Convenience: load manifest by plugin name (resolves plugins/<name> path)."""
    return load_manifest(_app_src(app_name))


def clear_manifest_cache() -> None:
    _STATE.cache = None


def invalidate_manifest_cache() -> None:
    """Drop the process-wide discovery cache."""
    clear_manifest_cache()


def discover_manifest_apps(root: Optional[Path] = None) -> List[Tuple[str, ModuleManifest]]:
    """Scan every plugin directory under plugins/ (cached when root is None)."""
    if root is None:
        if _STATE.cache is not None:
            return _STATE.cache
        plugins_dir = get_env().plugins_src
    else:
        plugins_dir = Path(root)
    if not plugins_dir.is_dir():
        return []
    apps: List[Tuple[str, ModuleManifest]] = []
    for p in sorted(plugins_dir.iterdir(), key=lambda x: x.name):
        if not p.is_dir() or p.is_symlink() or p.name in METADATA_NAMES:
            continue
        try:
            m = load_manifest(p)
        except Exception as exc:  # boundary: malformed manifest must not abort plugin discovery
            log_msg("WARN", f"Skipping plugin '{p.name}': malformed manifest ({exc})")
            continue
        apps.append((p.name, m))
    validate_compositor_mains(apps)
    if root is None:
        _STATE.cache = apps
    return apps


def discover_deployable_apps(root: Optional[Path] = None) -> List[str]:
    """Names of plugins that ship real config AND go through the atomic swap."""
    return [name for name, m in discover_manifest_apps(root) if m.is_deployable and not m.merge]


def discover_optional_apps(root: Optional[Path] = None) -> List[str]:
    """Names of plugins declared optional (optdepends axis)."""
    return [name for name, m in discover_manifest_apps(root) if m.is_optional]
