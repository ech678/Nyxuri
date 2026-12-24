"""Plugin manifests (``manifest.toml``) — the plugin model's self-description.

A ``plugins/<plugin>/`` directory is Nyxuri's first-class plugin. By convention
it is self-describing: the directory name drives every default. A sibling
``manifest.toml`` overrides defaults only when the plugin is exceptional (niri
preserves ``monitor.kdl``; missioncenter's package is ``mission-center``).
**No manifest file = full defaults** (plugin-model.md §4: 只写例外).

A *present* manifest must be new-form (S0-2 protocol): it declares
``schemaVersion`` and speaks the closed vocabulary below. Retired keys and
missing ``schemaVersion`` fail loudly — no compat window, no read-only shim.
This parser and the shell PluginManifest share the schema vocabulary
(manifest-schema.md is the field authority).

Schema (``schemaVersion = 1``)::

    schemaVersion = 1              # required, exactly 1
    id = "kitty"                   # required, == <root prefix><directory name>
    kinds = ["config"]             # required: config | <ui kinds> | service | bar-widget
    label = "XDG Portals"     # default = <id> (menu display name)
    order = 20                     # ui stacking order, bottom -> top (default 0)
    morphology = "atomic"    # config plugins only: atomic | merge | hook-only.
                                   # default = hook-only without payload/target,
                                   # otherwise atomic. Ui kinds carry no
                                   # morphology — their form is the state-only form.
    target = "starship.toml"   # single-file plugin: lands at ~/.config/<target>
    target = "xdg:PICTURES/Wallpapers"  # shared living area (morphology = merge)
    packages        = ["mangowm"]       # default = [<plugin name>] (config kinds)
    packages_aur    = []                # default = []  (AUR helper installs)
    packages_flatpak = []               # default = []  (Flathub app IDs)
    preserve        = ["monitor.kdl"]   # default = []  (files kept across deploys)
    preserve_values = {}                # default = {}  (kept keys inside value files)
    chmod           = ["scripts/*.sh"]  # default = []  (globs, relative to plugin dir)
    category        = "browser"         # default = ""  (plugin detail grouping key)
    optional        = true              # default = false (optdepends, not hard dep)
    post_install    = "setup-rime"      # default = "" (hook script: plugins/<plugin>/hooks/<name>)
    post_remove     = "clean-skin"      # default = "" (off-side hook, same shape)
    dependencies    = []                # default = []  (other Nyxuri plugins)

    [entryPoints]       # one entry per ui kind: path inside the plugin dir
    "edge" = "Bar.qml"

    [[settings]]        # settings routes & search anchors (settings schema)
    [[actions]]         # searchable fixed actions (search = include set); [[tools]] # action tool executables

    [privilege]         # declared root-level side effects (gate: 边界必须声明)
    [forms]             # form axes: inherit / allow / standalone / include /
                        # exclude / reload; [forms.<slot>] slot axes

A ``target`` plugin ships exactly one file (``plugins/<plugin>/<target>``) that
lands at ``~/.config/<target>``; form axes are directory affordances and do
not apply to it. A ``~/``-prefixed ``target`` declares a shared
living area outside ``~/.config``; an ``xdg:<KIND>/<rest>`` target resolves
``<KIND>`` through the XDG user dirs (``xdg-user-dir``), so a localised
Pictures dir lands wallpapers where the desktop looks for them.

This module is pure stdlib (``tomllib``, 3.11+). No hardcoded project plugin names.
"""

import os
import re
import tomllib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from nyxuri.system.env import assert_contained, get_env, is_safe_leaf_name, log_msg
from nyxuri.system import env as _system_env
from nyxuri.system.i18n import get_lang
from nyxuri.deploy.roots import METADATA_NAMES

_MANIFEST_NAME = "manifest.toml"
REPO_META_NAMES = frozenset({"__pycache__", _MANIFEST_NAME, "hooks", ".git", ".github"})

SCHEMA_VERSION = 1

MORPHOLOGY_RUNTIME = "runtime"
MORPHOLOGY_MERGE = "merge"
MORPHOLOGY_HOOK_ONLY = "hook-only"
MORPHOLOGY_ATOMIC = "atomic"
# Morphology is expressible in the manifest only for config plugins; the ui
# kinds carry their form in the kinds themselves (state-only existence).
_MORPHOLOGY_KEYS = (MORPHOLOGY_MERGE, MORPHOLOGY_HOOK_ONLY, MORPHOLOGY_ATOMIC)

KIND_CONFIG = "config"
KIND_BAR_WIDGET = "bar-widget"
KIND_SIDEBAR = "sidebar"
KINDS = (
    KIND_CONFIG,
    "edge",
    "overlay",
    "drawer",
    "surface:desktop",
    "popup:notification",
    "service",  # headless service plugins: optional [service] supervision contract
    KIND_BAR_WIDGET,  # third-party bar widget: ui kind, requires [barWidget] or [[barWidgets]]
    KIND_SIDEBAR,  # third-party sidebar panel: ui kind, requires [sidebar]
)

# Closed vocabulary (manifest-schema.md). An undeclared key is a parse error:
# the word table only shrinks or moves through a deliberate schema change.
_TOP_KEYS = frozenset({
    "schemaVersion", "id", "kinds", "label", "order", "morphology",
    "support", "description",
    "target", "payload", "packages", "packages_aur", "packages_flatpak",
    "preserve", "preserve_values", "chmod", "category", "optional",
    "post_install", "post_remove", "dependencies",
    "privilege", "forms", "entryPoints", "settings", "actions",
    "barWidget", "barWidgets", "sidebar", "sidebars", "service", "compositor", "tools",
})
SUPPORT_TIERS = ("official", "community", "experimental")
_RETIRED_KEYS = {
    "deploy": "retired and must be removed (executed with the optional-apps supply surface)",
    "detect": "retired and must be removed (executed with the optional-apps supply surface)",
    "runtime": "retired: the form is now declared by kinds (ui kinds = state form)",
    "merge": "retired: use morphology = \"merge\"",
}

_ID_RE = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9.:-]*")
_ENTRY_KEYS = {"id", "title", "context", "icon", "source", "controls", "description",
               "aliases", "group", "order", "route"}
_ACTION_KEYS = {"id", "target", "method", "args", "confirmation",
                "availability", "search"}
_ACTION_SEARCH_KEYS = {"title", "description", "context", "icon", "aliases"}

# Settings schema value controls (S0-3b): a route declares `controls`
# instead of `source` and the host renders it from the atoms — Omarchy's
# schema form (boolean/enum/integer/string), TOML carrier, own vocabulary.
_SETTING_CONTROL_TYPES = ("switch", "select", "slider", "spin", "text")
_SETTING_CONTROL_KEYS = {"key", "type", "title", "description", "icon", "default",
                         "options", "min", "max", "step"}
_SETTING_CONTROL_OPTION_KEYS = {"value", "label", "icon"}
_CONFIRMATIONS = ("none", "power-menu")
AVAILABILITY = ("always", "awww", "nyxuri-wallpaper", "wallpaper-idle",
                "island", "keyboard-lock")

_BAR_WIDGET_KEYS = frozenset({"icon", "options", "orientations", "verticalMode", "defaults",
                              "materialPill", "palette"})
_BAR_WIDGET_ITEM_KEYS = frozenset({"id", "icon", "entry", "options", "orientations",
                                   "verticalMode", "defaults", "singleton",
                                   "materialPill", "palette"})
_BAR_WIDGET_ORIENTATIONS = ("horizontal", "vertical")
_BAR_WIDGET_VERTICAL_MODES = ("stack", "rotate", "iconPopup")
_BAR_WIDGET_PALETTES = ("default", "primary", "secondary", "tertiary")
_BAR_WIDGET_DEFAULT_KEY_RE = re.compile(r"^[A-Za-z][A-Za-z0-9]*$")

_SIDEBAR_KEYS = frozenset({"id", "icon", "side", "aliases", "width"})
_SIDEBAR_ITEM_KEYS = frozenset({"id", "icon", "side", "aliases", "width", "entry"})
_SIDEBAR_SIDES = ("left", "right")
SIDEBAR_WIDTH_MIN = 280
SIDEBAR_WIDTH_MAX = 720
SIDEBAR_DEFAULT_WIDTH = 420
SIDEBAR_BUILTIN_VOCABULARY = (
    "audio", "bluetooth", "controlcenter", "dashboard", "drawer", "idle",
    "info", "left", "microphone", "network", "night", "quicksettings",
    "right", "settings", "weather",
)
_SIDEBAR_ALIAS_RE = re.compile(r"^[a-z0-9][a-z0-9._-]*$")

_SERVICE_KEYS = frozenset({"readyProperty", "errorProperty", "healthTimeoutMs", "restart",
                           "maxRestarts", "backoffMs"})
_SERVICE_RESTARTS = ("none", "on-error")
SERVICE_HEALTH_TIMEOUT_MIN = 500
SERVICE_HEALTH_TIMEOUT_MAX = 60000
SERVICE_DEFAULT_HEALTH_TIMEOUT = 5000
SERVICE_MAX_RESTARTS_MIN = 1
SERVICE_MAX_RESTARTS_MAX = 10
SERVICE_DEFAULT_MAX_RESTARTS = 3
SERVICE_BACKOFF_MIN = 0
SERVICE_BACKOFF_MAX = 60000
SERVICE_DEFAULT_BACKOFF_MS = 0
SERVICE_DEFAULT_READY_PROPERTY = "serviceReady"
SERVICE_DEFAULT_ERROR_PROPERTY = "serviceError"
SERVICE_DEFAULT_RESTART = "on-error"
_QML_PROPERTY_RE = re.compile(r"^[a-z_][A-Za-z0-9_]*$")

_COMPOSITOR_CATEGORY = "compositor"
_COMPOSITOR_KEYS = frozenset({"session", "outputs_cmd", "main", "start_cmd", "capabilities"})
COMPOSITOR_CAPABILITIES = ("super-key-a11y",)
_COMPOSITOR_RULE_KEYS = frozenset({"desktop", "env", "priority"})
_COMPOSITOR_ENV_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
TOOL_ACTIONS = ("launcher", "translate", "wallpaper-picker")
_TOOL_KEYS = frozenset({"id", "action", "entry", "args", "label", "description"})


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
    dependencies: List[str]  # other Nyxuri plugins this plugin depends on
    is_deployable: bool
    entry_points: Dict[str, str] = field(default_factory=dict)  # ui kind -> QML entry
    order: int = 0               # ui stacking order, bottom -> top
    settings: List[dict] = field(default_factory=list)  # [[settings]] declarations
    actions: List[dict] = field(default_factory=list)   # [[actions]] declarations
    tools: List[dict] = field(default_factory=list)     # [[tools]] declarations
    is_optional: bool = False  # True iff declared optional (optdepends, not hard dep)
    post_install: str = ""     # on-side hook: executable at plugins/<plugin>/hooks/<spec>
    post_remove: str = ""      # off-side hook: same shape, run after the wipe
    requires_root: bool = False  # declared privilege escalation ([privilege])
    system_paths: List[str] = field(default_factory=list)  # declared /etc etc. touchpoints
    target: str = ""           # Target path exception: single file or dir under ~/.config (~/ or xdg: supported)
    payload: List[str] = field(default_factory=list)  # Optional deploy whitelist relative to plugin dir
    merge: bool = False        # Shared living area: no-clobber deploy, snapshot = laid files
    runtime: bool = False      # Runtime plugin (shell.*): no living area, the
                               # running host reacts to the plugin-changed event
    morphology: str = MORPHOLOGY_ATOMIC
    form_inherit: bool = False
    form_allow: List[str] = field(default_factory=list)
    form_standalone: List[str] = field(default_factory=list)
    form_include: List[str] = field(default_factory=list)
    form_exclude: List[str] = field(default_factory=list)
    form_reload: List[str] = field(default_factory=list)
    forms: Dict[str, dict] = field(default_factory=dict)
    origin: str = "official"
    support: str = "official"
    descriptions: Dict[str, str] = field(default_factory=dict)
    bar_widget: Optional[dict] = None  # normalised [barWidget] declaration
    bar_widgets: List[dict] = field(default_factory=list)
    sidebar: Optional[dict] = None
    sidebars: List[dict] = field(default_factory=list)
    service: Optional[dict] = None
    compositor: Optional[dict] = None  # normalised [compositor] declaration

    def summary(self, lang: Optional[str] = None) -> str:
        """Return localized 1-line description if declared."""
        if not self.descriptions:
            return ""
        if lang is None:
            lang = get_lang()
        return self.descriptions.get(lang) or self.descriptions.get("en") or next(iter(self.descriptions.values()), "")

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


def payload_matches(rel_posix: str, payload: List[str], *, is_dir: bool = False) -> bool:
    """True iff ``rel_posix`` belongs to the declared ``payload`` whitelist.

    An empty whitelist matches everything. When ``is_dir`` is True, ancestor
    directories of a nested payload entry also match so traversal descends.
    """
    if not payload:
        return True
    for entry in payload:
        if rel_posix == entry or rel_posix.startswith(entry + "/"):
            return True
        if is_dir and entry.startswith(rel_posix + "/"):
            return True
    return False


def is_single_file_target(m: ModuleManifest, app_src: Optional[Path]) -> bool:
    """True iff ``m.target`` names a single file payload inside ``app_src``.

    Directory targets (e.g. third-party ``target = "nvim"`` with no top-level
    file named ``nvim``) deploy the whole plugin tree atomically and keep
    Vault, preserve, Dunder and forms semantics.
    """
    if not m.target or m.target.startswith((_XDG_PREFIX, "~/")):
        return False
    if app_src is None:
        return False
    leaf = m.target.replace("\\", "/").rstrip("/").rsplit("/", 1)[-1]
    return (app_src / leaf).is_file()


def _is_deployable(app_src: Path) -> bool:
    """A plugin is deployable iff it ships real config (more than just metadata).

    ``hooks/``, ``.git/``, ``.github/`` and ``__pycache__/`` never count as
    deployable config and never ship to the living area.
    """
    try:
        for entry in app_src.iterdir():
            if entry.name in REPO_META_NAMES:
                continue
            return True
    except OSError:
        pass
    return False


def _as_str_list(value) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    if isinstance(value, (list, tuple)):
        return [item for item in value if isinstance(item, str)]
    return []


def _as_forms_dict(value) -> Dict[str, dict]:
    """Slot-axis declarations under ``[forms]``: every dict-valued entry."""
    if not isinstance(value, dict):
        return {}
    return {key: cfg for key, cfg in value.items() if isinstance(cfg, dict)}


def _as_str_map(value) -> Dict[str, List[str]]:
    if not isinstance(value, dict):
        return {}
    result: Dict[str, List[str]] = {}
    for key, keys in value.items():
        if not isinstance(key, str):
            continue
        if isinstance(keys, str):
            result[key] = [keys]
            continue
        if isinstance(keys, (list, tuple)):
            names = [name for name in keys if isinstance(name, str)]
            if names:
                result[key] = names
    return result


# ``xdg:`` target vocabulary. Only categories with a real resolver are
# accepted here; an unknown one is rejected rather than guessed (issue #144).
def _require_str(value, field: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"missing or invalid '{field}'")
    return value


def _require_stable_id(value, field: str) -> str:
    text = _require_str(value, field)
    if not _ID_RE.fullmatch(text):
        raise ValueError(f"invalid stable id '{text}' ({field})")
    return text


def _safe_rel_parts(value: str, field: str) -> List[str]:
    """Relative path safety: inside the plugin dir, no escape, no absolute."""
    parts = value.replace("\\", "/").split("/")
    if (not parts or any(not part for part in parts) or value.startswith("/")
            or not all(is_safe_leaf_name(p) for p in parts)):
        raise ValueError(f"unsafe relative path in manifest: '{value}' ({field})")
    return parts


def _require_contained_file(app_src: Path, parts: List[str], field: str, value: str) -> None:
    current = app_src
    for part in parts:
        current = current / part
        if current.is_symlink():
            raise ValueError(f"{field} must not traverse a symlink: '{value}'")
    if not current.is_file():
        raise ValueError(f"{field} does not exist: '{value}'")


def _validate_kinds(raw) -> List[str]:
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
    raw,
    ui_kinds: List[str],
    app_src: Path,
    *,
    forbidden_kinds: Tuple[str, ...] = (),
) -> Dict[str, str]:
    if raw is None:
        raw = {}
    if not isinstance(raw, dict):
        raise ValueError("entryPoints must be a table of kind = \"path\" entries")
    for kind in forbidden_kinds:
        if kind in raw:
            raise ValueError(
                f"entryPoints must not declare '{kind}' when [[barWidgets]] is used; "
                "each [[barWidgets]] entry declares its own entry"
            )
    if set(raw) != set(ui_kinds):
        raise ValueError(
            f"entryPoints must declare exactly the ui kinds {sorted(ui_kinds)}, got {sorted(raw)}"
        )
    out: Dict[str, str] = {}
    for kind, value in raw.items():
        if not isinstance(value, str):
            raise ValueError(f"entryPoint '{kind}' must be a path string")
        parts = _safe_rel_parts(value, f"entryPoints.{kind}")
        if not value.endswith(".qml"):
            raise ValueError(f"entryPoint '{kind}' must be a .qml file: '{value}'")
        _require_contained_file(app_src, parts, f"entryPoint '{kind}'", value)
        out[kind] = value
    return out


def _require_number(value, label: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{label} must be a number")
    return value


def _validate_dependencies(raw, expected_id: str) -> List[str]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("manifest key 'dependencies' must be an array of plugin ids")
    out: List[str] = []
    seen: set = set()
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


def _validate_setting_controls(settings_id: str, raw, seen_control_keys=None) -> List[dict]:
    """``controls`` — value-control schema rendered by the host (S0-3b)."""
    if not isinstance(raw, list) or not raw:
        raise ValueError(f"settings '{settings_id}' controls must be a non-empty array")
    out: List[dict] = []
    seen_keys: set = set()
    for control in raw:
        if not isinstance(control, dict):
            raise ValueError(f"settings '{settings_id}' controls entries must be tables")
        unknown = sorted(set(control) - _SETTING_CONTROL_KEYS)
        if unknown:
            raise ValueError(
                f"settings '{settings_id}' control key '{unknown[0]}' is not in the vocabulary")
        key = _require_stable_id(control.get("key"), f"settings '{settings_id}' control.key")
        if "." in key or ":" in key:
            raise ValueError(
                f"settings '{settings_id}' control key '{key}' must be a leaf name "
                "(the storage namespace is plugin.key)")
        if key in seen_keys:
            raise ValueError(f"settings '{settings_id}' duplicate control key '{key}'")
        seen_keys.add(key)
        if seen_control_keys is not None:
            if key in seen_control_keys:
                raise ValueError(
                    f"settings '{settings_id}' control key '{key}' is already declared "
                    f"by settings '{seen_control_keys[key]}'")
            seen_control_keys[key] = settings_id
        ctype = control.get("type")
        if ctype not in _SETTING_CONTROL_TYPES:
            raise ValueError(
                f"settings '{settings_id}' control '{key}' type must be one of "
                f"{'/'.join(_SETTING_CONTROL_TYPES)}")
        normalized = {
            "key": key,
            "type": ctype,
            "title": _require_str(control.get("title"), f"control '{key}' title"),
        }
        if control.get("description") is not None:
            normalized["description"] = _require_str(
                control.get("description"), f"control '{key}' description")
        if control.get("icon") is not None:
            normalized["icon"] = _require_str(control.get("icon"), f"control '{key}' icon")
        default_provided = "default" in control
        if ctype == "select":
            options = control.get("options")
            if not isinstance(options, list) or not options:
                raise ValueError(f"control '{key}' (select) needs a non-empty options array")
            values: list = []
            for option in options:
                if not isinstance(option, dict):
                    raise ValueError(f"control '{key}' options entries must be tables")
                unknown_option = sorted(set(option) - _SETTING_CONTROL_OPTION_KEYS)
                if unknown_option:
                    raise ValueError(
                        f"control '{key}' option key '{unknown_option[0]}' is not in the vocabulary")
                value = _require_str(option.get("value"), f"control '{key}' option value")
                if value in values:
                    raise ValueError(f"control '{key}' duplicate option value '{value}'")
                values.append(value)
            normalized["options"] = [{
                "value": option["value"],
                "label": _require_str(option.get("label"), f"control '{key}' option label"),
                **({"icon": option["icon"]} if "icon" in option else {}),
            } for option in options]
            if default_provided:
                default = _require_str(control["default"], f"control '{key}' default")
                if default not in values:
                    raise ValueError(f"control '{key}' default '{default}' is not an option value")
                normalized["default"] = default
        elif ctype in ("slider", "spin"):
            low = _require_number(control.get("min"), f"control '{key}' min")
            high = _require_number(control.get("max"), f"control '{key}' max")
            if not low < high:
                raise ValueError(f"control '{key}' min must be below max")
            step = 0.0 if ctype == "slider" else 1.0
            if "step" in control:
                step = _require_number(control["step"], f"control '{key}' step")
                if step < 0:
                    raise ValueError(f"control '{key}' step must not be negative")
            normalized.update({"min": low, "max": high, "step": step})
            if default_provided:
                default = _require_number(control["default"], f"control '{key}' default")
                if not low <= default <= high:
                    raise ValueError(f"control '{key}' default is outside [min, max]")
                normalized["default"] = default
        elif default_provided:
            if ctype == "switch":
                if not isinstance(control["default"], bool):
                    raise ValueError(f"control '{key}' default must be a boolean")
                normalized["default"] = control["default"]
            else:
                normalized["default"] = _require_str(control["default"], f"control '{key}' default")
        out.append(normalized)
    return out


def _validate_settings(raw, app_src: Path) -> List[dict]:
    """``[[settings]]`` — settings routes (source or controls) and search anchors."""
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("settings must be an array of tables")
    out: List[dict] = []
    seen_ids: set = set()
    route_ids: set = set()
    seen_control_keys: dict = {}
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[settings]] entry must be a table")
        unknown = sorted(set(entry) - _ENTRY_KEYS)
        if unknown:
            raise ValueError(f"unknown [[settings]] key '{unknown[0]}'")
        entry_id = _require_stable_id(entry.get("id"), "settings.id")
        if entry_id in seen_ids:
            raise ValueError(f"duplicate settings id: '{entry_id}'")
        seen_ids.add(entry_id)
        forms = [name for name in ("source", "controls", "route") if name in entry]
        if len(forms) != 1:
            raise ValueError(
                f"settings '{entry_id}' must declare exactly one of "
                "source (panel page), controls (schema page) or route (anchor)"
            )
        out.append({
            "id": entry_id,
            "title": _require_str(entry.get("title"), f"settings '{entry_id}' title"),
            "context": _require_str(entry.get("context"), f"settings '{entry_id}' context"),
            "icon": _require_str(entry.get("icon"), f"settings '{entry_id}' icon"),
            "aliases": _as_str_list(entry.get("aliases")),
        })
        if forms[0] in ("source", "controls"):
            if forms[0] == "source":
                source = entry["source"]
                if not isinstance(source, str) or not source.endswith(".qml"):
                    raise ValueError(f"settings '{entry_id}' source must be a local QML filename")
                parts = _safe_rel_parts(source, f"settings '{entry_id}' source")
                _require_contained_file(
                    app_src, parts, f"settings '{entry_id}' source", source)
                out[-1]["source"] = source
            else:
                out[-1]["controls"] = _validate_setting_controls(
                    entry_id, entry["controls"], seen_control_keys)
            order = entry.get("order", 0)
            if isinstance(order, bool) or not isinstance(order, int):
                raise ValueError(f"settings '{entry_id}' order must be an integer")
            out[-1].update({
                "description": _require_str(entry.get("description"), f"settings '{entry_id}' description"),
                "group": _require_str(entry.get("group"), f"settings '{entry_id}' group"),
                "order": order,
            })
            route_ids.add(entry_id)
    # Anchors point at routes of the same manifest; nesting stays one deep.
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


def _validate_actions(raw) -> List[dict]:
    """``[[actions]]`` — the search-visible fixed actions (search = include)."""
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("actions must be an array of tables")
    out: List[dict] = []
    seen_ids: set = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[actions]] entry must be a table")
        unknown = sorted(set(entry) - _ACTION_KEYS)
        if unknown:
            raise ValueError(f"unknown [[actions]] key '{unknown[0]}'")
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
            raise ValueError(
                f"confirmation 'power-menu' is only valid for target 'power-menu': '{action_id}'")
        availability = entry.get("availability", "always")
        if availability not in AVAILABILITY:
            raise ValueError(f"unknown availability: '{action_id}'")
        search = entry.get("search")
        if not isinstance(search, dict):
            raise ValueError(f"action '{action_id}' must declare a search table")
        unknown = sorted(set(search) - _ACTION_SEARCH_KEYS)
        if unknown:
            raise ValueError(f"unknown action search key '{unknown[0]}': '{action_id}'")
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


def _validate_tools(raw, app_src: Path) -> List[dict]:
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("tools must be an array of tables")
    out: List[dict] = []
    seen_ids: set = set()
    seen_actions: set = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[tools]] entry must be a table")
        unknown = sorted(set(entry) - _TOOL_KEYS)
        if unknown:
            raise ValueError(f"unknown [[tools]] key '{unknown[0]}'")
        tool_id = _require_stable_id(entry.get("id"), "tools.id")
        if tool_id in seen_ids:
            raise ValueError(f"duplicate tool id: '{tool_id}'")
        seen_ids.add(tool_id)
        action = _require_str(entry.get("action"), f"tool '{tool_id}' action")
        if action not in TOOL_ACTIONS:
            raise ValueError(
                f"tool '{tool_id}' action '{action}' is not in the vocabulary "
                f"(must be one of {'/'.join(TOOL_ACTIONS)})"
            )
        if action in seen_actions:
            raise ValueError(f"duplicate tool action: '{action}'")
        seen_actions.add(action)
        entry_path = _require_str(entry.get("entry"), f"tool '{tool_id}' entry")
        parts = _safe_rel_parts(entry_path, f"tools '{tool_id}' entry")
        _require_contained_file(app_src, parts, f"tools '{tool_id}' entry", entry_path)
        raw_args = entry.get("args", [])
        if not isinstance(raw_args, list) or not all(isinstance(arg, str) for arg in raw_args):
            raise ValueError(f"tool '{tool_id}' args must be an array of strings")
        normalized: Dict[str, object] = {
            "id": tool_id,
            "action": action,
            "entry": entry_path,
            "args": list(raw_args),
        }
        for field_name in ("label", "description"):
            if entry.get(field_name) is not None:
                normalized[field_name] = _require_str(
                    entry.get(field_name), f"tool '{tool_id}' {field_name}")
        out.append(normalized)
    return out


def _normalize_bar_widget_fields(
    raw: Dict[str, object], prefix: str, app_src: Path
) -> Dict[str, object]:
    icon = raw.get("icon")
    if not isinstance(icon, str) or not icon.strip():
        raise ValueError(f"{prefix}.icon must be a non-empty string")
    options: Optional[str] = None
    if "options" in raw:
        candidate = raw["options"]
        if not isinstance(candidate, str):
            raise ValueError(f"{prefix}.options must be a safe relative path")
        parts = _safe_rel_parts(candidate, f"{prefix}.options")
        _require_contained_file(app_src, parts, f"{prefix}.options", candidate)
        options = candidate
    orientations = ["horizontal"]
    if "orientations" in raw:
        raw_orientations = raw["orientations"]
        if not isinstance(raw_orientations, list) or not raw_orientations:
            raise ValueError(f"{prefix}.orientations must be a non-empty array")
        orientations = []
        seen: set = set()
        for orientation in raw_orientations:
            if (not isinstance(orientation, str)
                    or orientation not in _BAR_WIDGET_ORIENTATIONS
                    or orientation in seen):
                raise ValueError(
                    f"{prefix}.orientations has invalid or duplicate value '{orientation}'"
                )
            seen.add(orientation)
            orientations.append(orientation)
    vertical_mode: Optional[str] = None
    if "vertical" in orientations:
        if "verticalMode" not in raw:
            raise ValueError(f"{prefix}.verticalMode is required for vertical orientation")
        candidate = raw["verticalMode"]
        if not isinstance(candidate, str) or candidate not in _BAR_WIDGET_VERTICAL_MODES:
            raise ValueError(
                f"{prefix}.verticalMode '{candidate}' is invalid: must be one of "
                f"{'/'.join(_BAR_WIDGET_VERTICAL_MODES)} "
                "(required for vertical orientation)"
            )
        vertical_mode = candidate
    elif "verticalMode" in raw:
        raise ValueError(f"{prefix}.verticalMode requires vertical orientation")
    defaults: Dict[str, object] = {}
    if "defaults" in raw:
        raw_defaults = raw["defaults"]
        if not isinstance(raw_defaults, dict):
            raise ValueError(f"{prefix}.defaults must be a table")
        for key, value in raw_defaults.items():
            if not isinstance(key, str) or not _BAR_WIDGET_DEFAULT_KEY_RE.fullmatch(key):
                raise ValueError(f"{prefix}.defaults key '{key}' must be a leaf name")
            if isinstance(value, list):
                if not all(isinstance(item, str) for item in value):
                    raise ValueError(
                        f"{prefix}.defaults '{key}' array values must be strings")
                defaults[key] = list(value)
            elif isinstance(value, (bool, int, float, str)):
                defaults[key] = value
            else:
                raise ValueError(
                    f"{prefix}.defaults '{key}' must be a scalar or string array")
    material_pill = raw.get("materialPill", True)
    if not isinstance(material_pill, bool):
        raise ValueError(f"{prefix}.materialPill must be a boolean")
    palette = raw.get("palette", "default")
    if not isinstance(palette, str) or palette not in _BAR_WIDGET_PALETTES:
        raise ValueError(
            f"{prefix}.palette '{palette}' is invalid: must be one of "
            f"{'/'.join(_BAR_WIDGET_PALETTES)}"
        )
    out: Dict[str, object] = {
        "icon": icon,
        "orientations": orientations,
        "defaults": defaults,
        "materialPill": material_pill,
        "palette": palette,
    }
    if options is not None:
        out["options"] = options
    if vertical_mode is not None:
        out["verticalMode"] = vertical_mode
    return out


def _validate_bar_widget(raw, expected_id: str, app_src: Path) -> Optional[dict]:
    """``[barWidget]`` — third-party bar widget declaration (host contract)."""
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("barWidget must be a table")
    unknown = sorted(set(raw) - _BAR_WIDGET_KEYS)
    if unknown:
        raise ValueError(f"unknown barWidget key '{unknown[0]}'")
    icon = raw.get("icon")
    if not isinstance(icon, str) or not icon.strip():
        raise ValueError("barWidget.icon must be a non-empty string")
    if "." not in expected_id:
        raise ValueError("bar-widget plugin id must be namespaced (contain '.')")
    return _normalize_bar_widget_fields(raw, "barWidget", app_src)


def _validate_bar_widgets(raw, expected_id: str, app_src: Path) -> List[dict]:
    if not isinstance(raw, list) or not raw:
        raise ValueError("barWidgets must be a non-empty array of tables")
    out: List[dict] = []
    seen_ids: set = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[barWidgets]] entry must be a table")
        unknown = sorted(set(entry) - _BAR_WIDGET_ITEM_KEYS)
        if unknown:
            raise ValueError(f"unknown [[barWidgets]] key '{unknown[0]}'")
        widget_id = _require_str(entry.get("id"), "barWidgets.id")
        if not _ID_RE.fullmatch(widget_id):
            raise ValueError(f"invalid bar widget id '{widget_id}'")
        if "." not in widget_id:
            raise ValueError("bar widget id must be namespaced (contain '.')")
        if widget_id != expected_id:
            prefix = expected_id + "."
            if not widget_id.startswith(prefix):
                raise ValueError(
                    f"bar widget id '{widget_id}' must be '{expected_id}' or "
                    f"'{expected_id}.<suffix>'"
                )
            if not _ID_RE.fullmatch(widget_id[len(prefix):]):
                raise ValueError(
                    f"bar widget id '{widget_id}' must be '{expected_id}' or "
                    f"'{expected_id}.<suffix>'"
                )
        if widget_id in seen_ids:
            raise ValueError(f"duplicate bar widget id '{widget_id}'")
        seen_ids.add(widget_id)
        entry_value = entry.get("entry")
        if not isinstance(entry_value, str) or not entry_value:
            raise ValueError(f"barWidgets '{widget_id}' entry must be a safe relative path")
        parts = _safe_rel_parts(entry_value, f"barWidgets '{widget_id}' entry")
        if not entry_value.endswith(".qml"):
            raise ValueError(
                f"barWidgets '{widget_id}' entry must be a .qml file: '{entry_value}'"
            )
        _require_contained_file(app_src, parts, f"barWidgets '{widget_id}' entry", entry_value)
        fields = _normalize_bar_widget_fields(entry, f"barWidgets '{widget_id}'", app_src)
        singleton = entry.get("singleton", False)
        if not isinstance(singleton, bool):
            raise ValueError(f"barWidgets '{widget_id}' singleton must be a boolean")
        widget: Dict[str, object] = {
            "id": widget_id,
            "icon": fields["icon"],
            "entry": entry_value,
            "orientations": fields["orientations"],
            "defaults": fields["defaults"],
            "materialPill": fields["materialPill"],
            "palette": fields["palette"],
            "singleton": singleton,
        }
        if "options" in fields:
            widget["options"] = fields["options"]
        if "verticalMode" in fields:
            widget["verticalMode"] = fields["verticalMode"]
        out.append(widget)
    return out


def _normalize_sidebar_fields(
    raw,
    expected_id: str,
    prefix: str,
    *,
    require_id: bool,
    require_prefix: bool,
) -> dict:
    if not isinstance(raw, dict):
        raise ValueError(f"{prefix} must be a table")
    raw_id = raw.get("id")
    if raw_id is None and not require_id:
        raw_id = expected_id
    if not isinstance(raw_id, str) or not raw_id:
        raise ValueError(f"sidebar.id must be a non-empty string")
    if raw_id in SIDEBAR_BUILTIN_VOCABULARY:
        raise ValueError(f"sidebar id '{raw_id}' collides with a built-in sidebar role")
    if not _ID_RE.fullmatch(raw_id) or "." not in raw_id:
        raise ValueError(f"sidebar id '{raw_id}' must be a namespaced id (contain '.')")
    if require_prefix and raw_id != expected_id and not raw_id.startswith(expected_id + "."):
        raise ValueError(
            f"{prefix}.id '{raw_id}' must be '{expected_id}' or '{expected_id}.<suffix>'")
    icon = raw.get("icon")
    if not isinstance(icon, str) or not icon.strip():
        raise ValueError(f"{prefix}.icon must be a non-empty string")
    side = raw.get("side")
    if side not in _SIDEBAR_SIDES:
        raise ValueError(f"{prefix}.side must be 'left' or 'right'")
    aliases: List[str] = []
    if "aliases" in raw:
        raw_aliases = raw["aliases"]
        if not isinstance(raw_aliases, list) or not raw_aliases:
            raise ValueError(f"{prefix}.aliases must be a non-empty array")
        seen: set = set()
        for alias in raw_aliases:
            if not isinstance(alias, str) or not alias:
                raise ValueError(f"{prefix}.aliases entries must be non-empty strings")
            if alias != alias.lower():
                raise ValueError(f"sidebar alias '{alias}' must be lowercase")
            if not _SIDEBAR_ALIAS_RE.fullmatch(alias):
                raise ValueError(f"invalid sidebar alias '{alias}'")
            if alias in SIDEBAR_BUILTIN_VOCABULARY:
                raise ValueError(
                    f"sidebar alias '{alias}' collides with a built-in sidebar role")
            if alias in seen:
                raise ValueError(f"duplicate sidebar alias '{alias}'")
            seen.add(alias)
            aliases.append(alias)
    width = raw.get("width", SIDEBAR_DEFAULT_WIDTH)
    if isinstance(width, bool) or not isinstance(width, int):
        raise ValueError(f"{prefix}.width must be an integer")
    if not SIDEBAR_WIDTH_MIN <= width <= SIDEBAR_WIDTH_MAX:
        raise ValueError(
            f"{prefix}.width must be between {SIDEBAR_WIDTH_MIN} and {SIDEBAR_WIDTH_MAX}")
    return {
        "id": raw_id,
        "icon": icon,
        "side": side,
        "aliases": aliases,
        "width": width,
    }


def _validate_sidebar(raw, expected_id: str) -> Optional[dict]:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("sidebar must be a table")
    unknown = sorted(set(raw) - _SIDEBAR_KEYS)
    if unknown:
        raise ValueError(f"unknown sidebar key '{unknown[0]}'")
    return _normalize_sidebar_fields(
        raw, expected_id, "sidebar", require_id=False, require_prefix=False)


def _validate_sidebars(raw, expected_id: str, app_src: Path) -> List[dict]:
    if not isinstance(raw, list) or not raw:
        raise ValueError("sidebars must be a non-empty array of tables")
    out: List[dict] = []
    seen_ids: set = set()
    for entry in raw:
        if not isinstance(entry, dict):
            raise ValueError("each [[sidebars]] entry must be a table")
        unknown = sorted(set(entry) - _SIDEBAR_ITEM_KEYS)
        if unknown:
            raise ValueError(f"unknown [[sidebars]] key '{unknown[0]}'")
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
            raise ValueError(
                f"sidebar '{raw_id}' entry must be a .qml file: '{entry_value}'")
        _require_contained_file(app_src, parts, f"sidebar '{raw_id}' entry", entry_value)
        fields = _normalize_sidebar_fields(
            entry, expected_id, f"sidebar '{raw_id}'",
            require_id=True, require_prefix=True)
        panel: Dict[str, object] = {
            "id": fields["id"],
            "icon": fields["icon"],
            "side": fields["side"],
            "aliases": fields["aliases"],
            "width": fields["width"],
            "entry": entry_value,
        }
        out.append(panel)
    return out


def _validate_service(raw) -> Optional[dict]:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise ValueError("service must be a table")
    unknown = sorted(set(raw) - _SERVICE_KEYS)
    if unknown:
        raise ValueError(f"unknown service key '{unknown[0]}'")

    def property_name(field: str, default: str) -> str:
        value = raw.get(field, default)
        if not isinstance(value, str) or not _QML_PROPERTY_RE.fullmatch(value):
            raise ValueError(f"service.{field} must be a safe QML property name")
        return value

    ready = property_name("readyProperty", SERVICE_DEFAULT_READY_PROPERTY)
    error = property_name("errorProperty", SERVICE_DEFAULT_ERROR_PROPERTY)
    if ready == error:
        raise ValueError("service.readyProperty and service.errorProperty must differ")
    timeout = raw.get("healthTimeoutMs", SERVICE_DEFAULT_HEALTH_TIMEOUT)
    if isinstance(timeout, bool) or not isinstance(timeout, int):
        raise ValueError("service.healthTimeoutMs must be an integer")
    if not SERVICE_HEALTH_TIMEOUT_MIN <= timeout <= SERVICE_HEALTH_TIMEOUT_MAX:
        raise ValueError(
            "service.healthTimeoutMs must be between "
            f"{SERVICE_HEALTH_TIMEOUT_MIN} and {SERVICE_HEALTH_TIMEOUT_MAX}"
        )
    restart = raw.get("restart", SERVICE_DEFAULT_RESTART)
    if restart not in _SERVICE_RESTARTS:
        raise ValueError(
            f"service.restart must be one of {'/'.join(_SERVICE_RESTARTS)}")
    max_restarts = raw.get("maxRestarts", SERVICE_DEFAULT_MAX_RESTARTS)
    if isinstance(max_restarts, bool) or not isinstance(max_restarts, int):
        raise ValueError("service.maxRestarts must be an integer")
    if not SERVICE_MAX_RESTARTS_MIN <= max_restarts <= SERVICE_MAX_RESTARTS_MAX:
        raise ValueError(
            "service.maxRestarts must be between "
            f"{SERVICE_MAX_RESTARTS_MIN} and {SERVICE_MAX_RESTARTS_MAX}"
        )
    backoff = raw.get("backoffMs", SERVICE_DEFAULT_BACKOFF_MS)
    if isinstance(backoff, bool) or not isinstance(backoff, int):
        raise ValueError("service.backoffMs must be an integer")
    if not SERVICE_BACKOFF_MIN <= backoff <= SERVICE_BACKOFF_MAX:
        raise ValueError(
            "service.backoffMs must be between "
            f"{SERVICE_BACKOFF_MIN} and {SERVICE_BACKOFF_MAX}"
        )
    return {
        "readyProperty": ready,
        "errorProperty": error,
        "healthTimeoutMs": timeout,
        "restart": restart,
        "maxRestarts": max_restarts,
        "backoffMs": backoff,
    }


def _validate_compositor(raw, category, *, require_session: bool = False) -> Optional[dict]:
    """``[compositor]`` — declarative session rules and engine facts."""
    if raw is None:
        return None
    if category != _COMPOSITOR_CATEGORY:
        raise ValueError('compositor table requires category = "compositor"')
    if not isinstance(raw, dict):
        raise ValueError("compositor must be a table")
    unknown = sorted(set(raw) - _COMPOSITOR_KEYS)
    if unknown:
        raise ValueError(f"unknown compositor key '{unknown[0]}'")
    out: Dict[str, object] = {}
    if "session" in raw:
        raw_session = raw["session"]
        if not isinstance(raw_session, list) or not raw_session:
            raise ValueError("compositor.session must be a non-empty array")
        session: List[dict] = []
        for rule in raw_session:
            if not isinstance(rule, dict):
                raise ValueError("compositor.session rules must be tables")
            unknown = sorted(set(rule) - _COMPOSITOR_RULE_KEYS)
            if unknown:
                raise ValueError(f"unknown compositor.session rule key '{unknown[0]}'")
            normalized: Dict[str, object] = {}
            if "desktop" in rule:
                desktop = rule["desktop"]
                if not isinstance(desktop, str) or not desktop.strip():
                    raise ValueError("compositor.session desktop must be a non-empty string")
                normalized["desktop"] = desktop
            if "env" in rule:
                env = rule["env"]
                if not isinstance(env, list) or not env:
                    raise ValueError("compositor.session env must be a non-empty array")
                names: List[str] = []
                for name in env:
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
        out["session"] = session
    elif require_session:
        raise ValueError("compositor.session must be a non-empty array")
    if "capabilities" in raw:
        raw_caps = raw["capabilities"]
        if not isinstance(raw_caps, list) or not raw_caps:
            raise ValueError("compositor.capabilities must be a non-empty array")
        caps: List[str] = []
        for cap in raw_caps:
            if not isinstance(cap, str) or cap not in COMPOSITOR_CAPABILITIES:
                raise ValueError(
                    f"unknown compositor capability '{cap}' "
                    f"(must be one of {'/'.join(COMPOSITOR_CAPABILITIES)})")
            if cap in caps:
                raise ValueError(f"duplicate compositor capability '{cap}'")
            caps.append(cap)
        out["capabilities"] = caps
    if "outputs_cmd" in raw:
        raw_outputs = raw["outputs_cmd"]
        if not isinstance(raw_outputs, list) or not raw_outputs:
            raise ValueError("compositor.outputs_cmd must be a non-empty array")
        outputs: List[str] = []
        for item in raw_outputs:
            if not isinstance(item, str) or not item.strip():
                raise ValueError("compositor.outputs_cmd entries must be non-empty strings")
            outputs.append(item)
        out["outputs_cmd"] = outputs
    if "main" in raw:
        main_flag = raw["main"]
        if not isinstance(main_flag, bool):
            raise ValueError("compositor.main must be a boolean")
        out["main"] = main_flag
    if "start_cmd" in raw:
        start_cmd = raw["start_cmd"]
        if not isinstance(start_cmd, str) or not start_cmd.strip():
            raise ValueError("compositor.start_cmd must be a non-empty string")
        out["start_cmd"] = start_cmd
    if not out:
        raise ValueError("compositor.session must be a non-empty array")
    return out


def validate_compositor_mains(entries: List[Tuple[str, ModuleManifest]]) -> None:
    mains = sorted(
        name for name, m in entries
        if m.compositor and m.compositor.get("main") is True
    )
    if len(mains) > 1:
        raise ValueError("multiple compositors declare main = true: " + ", ".join(mains))


_XDG_PREFIX = "xdg:"


def _resolve_xdg_target(target: str) -> Path:
    """Resolve ``xdg:<KIND>/<rest>`` against the XDG user dirs."""
    kind, _, rest = target[len(_XDG_PREFIX):].partition("/")
    kind = kind.upper()
    if not rest:
        raise ValueError(f"unsupported xdg: target '{target}'")
    parts = [p for p in rest.replace("\\", "/").split("/") if p]
    if not parts or not all(is_safe_leaf_name(p) for p in parts):
        raise ValueError(f"unsafe xdg: target path '{target}'")
    base = _system_env.get_pics_dir() if kind == "PICTURES" else _system_env.get_xdg_user_dir(kind)
    candidate = base.joinpath(*parts)
    return assert_contained(candidate, base)


def living_path(m: ModuleManifest, config_dir: Path) -> Path:
    """A plugin's living-area path (plugin-model.md §4 target exception).

    A ``~/``-prefixed (or absolute) ``target`` declares a shared living area
    outside ``~/.config`` — expanded against ``$HOME``. An ``xdg:<KIND>/<rest>``
    target resolves through the XDG user dirs (R0-4 generalises the map).
    A bare ``target`` is the single-file exception under ``~/.config``; no
    target means ``~/.config/<plugin>`` (or ``~/.config/nyxuri/plugins/<plugin>``
    for third-party plugins).
    """
    if m.target.startswith(_XDG_PREFIX):
        return _resolve_xdg_target(m.target)
    if m.target.startswith("~/"):
        home = get_env().home
        return assert_contained(Path(os.path.expanduser(m.target)), home)
    if m.target.startswith(("~", "/")):
        raise ValueError(f"unsupported absolute target '{m.target}'")
    raw = m.target or (f"nyxuri/plugins/{m.id}" if m.origin == "third-party" else m.id)
    parts = [p for p in raw.replace("\\", "/").split("/") if p]
    if not parts or not all(is_safe_leaf_name(p) for p in parts):
        raise ValueError(f"unsafe plugin target '{raw}'")
    candidate = config_dir.joinpath(*parts)
    return assert_contained(candidate, config_dir)


def display_path(dest: Path) -> str:
    env = get_env()
    if dest.is_relative_to(env.home):
        return "~/" + dest.relative_to(env.home).as_posix()
    return str(dest)


def living_path_display(m: ModuleManifest) -> str:
    return display_path(living_path(m, get_env().config_dir))


def load_manifest(
    app_src: Path, *, namespace: str = "", origin: str = ""
) -> ModuleManifest:
    """Load a manifest for a plugin directory; defaults derived from the id.

    A present manifest must be new-form (closed vocabulary, ``schemaVersion``
    1, ``id`` == ``<namespace><directory>``); a missing manifest is the full
    default: ``kinds = ["config"]`` and every other default applies.
    """
    if not origin:
        try:
            data_dir = get_env().data_dir
            if app_src.is_relative_to(data_dir / "plugins"):
                origin = "third-party"
            else:
                origin = "official"
        except Exception:
            origin = "official"

    expected_id = namespace + app_src.name
    mpath = app_src / _MANIFEST_NAME
    if mpath.is_symlink():
        raise ValueError("manifest.toml must not be a symlink")
    if app_src.is_symlink():
        raise ValueError(f"plugin directory must not be a symlink: '{app_src}'")
    data = {}
    if mpath.is_file():
        with open(mpath, "rb") as f:
            data = tomllib.load(f)
        # Closed vocabulary: an undeclared key is a parse error, and retired
        # words fail loudly instead of being silently ignored (KM1 doctrine:
        # 删除不寄生于新增). ``deploy``/``detect`` were the optional-apps supply
        # surface (R0-2); ``runtime``/``merge`` collapsed into kinds/morphology.
        for key in data:
            if key in _RETIRED_KEYS:
                raise ValueError(f"manifest key '{key}' is {_RETIRED_KEYS[key]}")
            if key not in _TOP_KEYS:
                raise ValueError(
                    f"unknown manifest key '{key}' (the schema is a closed vocabulary)"
                )
        if data.get("schemaVersion") != SCHEMA_VERSION:
            raise ValueError(
                f"manifest must declare schemaVersion = {SCHEMA_VERSION} (new-form only)"
            )
        if data.get("id") != expected_id:
            raise ValueError(
                f"manifest id '{data.get('id')}' does not match the registry id "
                f"'{expected_id}' (ids derive from the blueprint root and directory name)"
            )
        kinds = _validate_kinds(data.get("kinds"))
    else:
        kinds = [KIND_CONFIG]
    ui_kinds = [kind for kind in kinds if kind != KIND_CONFIG]
    has_bar_widget = KIND_BAR_WIDGET in kinds
    if "barWidget" in data and "barWidgets" in data:
        raise ValueError("[barWidget] and [[barWidgets]] are mutually exclusive")
    if "barWidget" in data and not has_bar_widget:
        raise ValueError("[barWidget] requires the bar-widget kind")
    if "barWidgets" in data and not has_bar_widget:
        raise ValueError("[[barWidgets]] requires the bar-widget kind")
    if has_bar_widget and "barWidget" not in data and "barWidgets" not in data:
        raise ValueError(
            "bar-widget kind requires a [barWidget] table or [[barWidgets]] array")
    if has_bar_widget and "." not in expected_id:
        raise ValueError("bar-widget plugin id must be namespaced (contain '.')")
    bar_widget_mode = (
        "multi" if "barWidgets" in data else ("single" if "barWidget" in data else "")
    )
    has_sidebar_kind = KIND_SIDEBAR in kinds
    if "sidebar" in data and "sidebars" in data:
        raise ValueError("[sidebar] and [[sidebars]] are mutually exclusive")
    if "sidebar" in data and not has_sidebar_kind:
        raise ValueError("[sidebar] requires the sidebar kind")
    if "sidebars" in data and not has_sidebar_kind:
        raise ValueError("[[sidebars]] requires the sidebar kind")
    if has_sidebar_kind and "sidebar" not in data and "sidebars" not in data:
        raise ValueError("sidebar kind requires a [sidebar] table or [[sidebars]] array")
    sidebar_mode = (
        "multi" if "sidebars" in data else ("single" if "sidebar" in data else "")
    )
    has_service_kind = "service" in kinds
    if "service" in data and not has_service_kind:
        raise ValueError("[service] requires the service kind")
    dependencies = _validate_dependencies(data.get("dependencies"), expected_id)
    required_entry_kinds = [
        kind for kind in ui_kinds
        if not (kind == KIND_BAR_WIDGET and bar_widget_mode == "multi")
        and not (kind == KIND_SIDEBAR and sidebar_mode == "multi")
    ]
    forbidden_entry_kinds: Tuple[str, ...] = ()
    if bar_widget_mode == "multi":
        forbidden_entry_kinds += (KIND_BAR_WIDGET,)
    if sidebar_mode == "multi":
        forbidden_entry_kinds += (KIND_SIDEBAR,)
    entry_points = _validate_entry_points(
        data.get("entryPoints"),
        required_entry_kinds,
        app_src,
        forbidden_kinds=forbidden_entry_kinds,
    )

    forms = data.get("forms", {}) or {}
    privilege = data.get("privilege", {}) or {}
    # Absent packages -> [<plugin name>] for config kinds (the package the
    # plugin ships config for); ui kinds default to no packages. An explicit
    # empty list stays empty (flatpak/AUR-only plugins must keep their name
    # out of pacman).
    raw_repo = data.get("packages")
    if raw_repo is not None:
        pkg_repo = _as_str_list(raw_repo)
    else:
        pkg_repo = [app_src.name] if KIND_CONFIG in kinds else []

    manifest_preserve = _as_str_list(data.get("preserve"))
    manifest_forms = _as_forms_dict(data.get("forms"))
    for slot_cfg in manifest_forms.values():
        if isinstance(slot_cfg, dict):
            target = slot_cfg.get("target")
            if target and target not in manifest_preserve:
                manifest_preserve.append(target)

    for p in manifest_preserve:
        parts = [part for part in p.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts) or Path(p).is_absolute():
            raise ValueError(f"unsafe preserve path in manifest: '{p}'")

    raw_preserve_values = _as_str_map(data.get("preserve_values"))
    for k in raw_preserve_values:
        parts = [part for part in k.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts) or Path(k).is_absolute():
            raise ValueError(f"unsafe preserve_values key in manifest: '{k}'")

    post_install_str = str(data.get("post_install", ""))
    if post_install_str and not is_safe_leaf_name(post_install_str):
        raise ValueError(f"unsafe post_install hook in manifest: '{post_install_str}'")

    post_remove_str = str(data.get("post_remove", ""))
    if post_remove_str and not is_safe_leaf_name(post_remove_str):
        raise ValueError(f"unsafe post_remove hook in manifest: '{post_remove_str}'")

    manifest_payload: List[str] = []
    if "payload" in data:
        raw_payload = data.get("payload")
        if not isinstance(raw_payload, list) or not all(isinstance(item, str) for item in raw_payload):
            raise ValueError("manifest key 'payload' must be an array of relative path strings")
        if KIND_CONFIG not in kinds and raw_payload:
            raise ValueError("manifest key 'payload' requires kinds to include 'config'")
        forbidden_payload_segs = REPO_META_NAMES | {"__forms__"}
        seen_payload: set = set()
        for entry in raw_payload:
            parts = _safe_rel_parts(entry, "payload")
            if any(part in forbidden_payload_segs for part in parts):
                raise ValueError(f"payload entry '{entry}' references forbidden metadata path")
            norm = "/".join(parts)
            if norm not in seen_payload:
                seen_payload.add(norm)
                manifest_payload.append(norm)

    deployable = ("config" in kinds) and _is_deployable(app_src)
    target_str = str(data.get("target", ""))
    if target_str.startswith(_XDG_PREFIX):
        pass
    elif target_str.startswith("~"):
        if not target_str.startswith("~/"):
            raise ValueError(f"target must be '~/<path>', not '{target_str}'")
        parts = [part for part in target_str[2:].replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts):
            raise ValueError(f"unsafe target path in manifest: '{target_str}'")
    elif target_str.startswith("/"):
        raise ValueError(f"absolute target is not allowed in a manifest: '{target_str}'")
    elif target_str:
        parts = [part for part in target_str.replace("\\", "/").split("/") if part]
        if not parts or not all(is_safe_leaf_name(part) for part in parts):
            raise ValueError(f"unsafe target path in manifest: '{target_str}'")

    order = data.get("order", 0)
    if isinstance(order, bool) or not isinstance(order, int):
        raise ValueError("manifest key 'order' must be an integer")

    raw_morphology = data.get("morphology")
    if KIND_CONFIG not in kinds:
        if raw_morphology is not None:
            raise ValueError(
                "morphology is declared but kinds carry no 'config' — "
                "ui kinds are state-form by definition"
            )
        morphology = MORPHOLOGY_RUNTIME
    elif raw_morphology is not None:
        if raw_morphology not in _MORPHOLOGY_KEYS:
            raise ValueError(
                f"unsupported morphology: '{raw_morphology}' (must be one of {_MORPHOLOGY_KEYS})"
            )
        morphology = raw_morphology
    elif not deployable and not target_str:
        morphology = MORPHOLOGY_HOOK_ONLY
    else:
        morphology = MORPHOLOGY_ATOMIC

    label = data.get("label", expected_id)
    if not isinstance(label, str) or not label.strip():
        raise ValueError("manifest key 'label' must be a non-empty string")

    support = data.get("support", "official")
    if not isinstance(support, str) or support not in SUPPORT_TIERS:
        raise ValueError(
            f"unsupported manifest support '{support}' (must be one of {SUPPORT_TIERS})"
        )

    raw_desc = data.get("description")
    descriptions: Dict[str, str] = {}
    if raw_desc is not None:
        if isinstance(raw_desc, str):
            text = raw_desc.strip()
            if text:
                descriptions = {"zh": text, "en": text}
        elif isinstance(raw_desc, dict):
            unknown_langs = sorted(set(raw_desc) - {"zh", "en"})
            if unknown_langs:
                raise ValueError(f"manifest description only supports 'zh'/'en', got '{unknown_langs[0]}'")
            for k, v in raw_desc.items():
                if not isinstance(v, str):
                    raise ValueError(f"manifest description.{k} must be a string")
                if v.strip():
                    descriptions[k] = v.strip()
        else:
            raise ValueError("manifest key 'description' must be a string or {zh, en} table")

    category = data.get("category", "")

    bar_widget = None
    bar_widgets: List[dict] = []
    if bar_widget_mode == "single":
        bar_widget = _validate_bar_widget(data.get("barWidget"), expected_id, app_src)
        full_widget: Dict[str, object] = {
            "id": expected_id,
            "icon": bar_widget["icon"],
            "entry": entry_points[KIND_BAR_WIDGET],
            "orientations": bar_widget["orientations"],
            "defaults": bar_widget["defaults"],
            "materialPill": bar_widget["materialPill"],
            "palette": bar_widget["palette"],
            "singleton": False,
        }
        if "options" in bar_widget:
            full_widget["options"] = bar_widget["options"]
        if "verticalMode" in bar_widget:
            full_widget["verticalMode"] = bar_widget["verticalMode"]
        bar_widgets = [full_widget]
    elif bar_widget_mode == "multi":
        bar_widgets = _validate_bar_widgets(data.get("barWidgets"), expected_id, app_src)
        first_widget = bar_widgets[0]
        bar_widget = {
            "icon": first_widget["icon"],
            "orientations": first_widget["orientations"],
            "defaults": first_widget["defaults"],
            "materialPill": first_widget["materialPill"],
            "palette": first_widget["palette"],
        }
        if "options" in first_widget:
            bar_widget["options"] = first_widget["options"]
        if "verticalMode" in first_widget:
            bar_widget["verticalMode"] = first_widget["verticalMode"]
    sidebar = None
    sidebars: List[dict] = []
    if sidebar_mode == "single":
        sidebar = _validate_sidebar(data.get("sidebar"), expected_id)
        if sidebar is not None:
            sidebars = [dict(sidebar, entry=entry_points[KIND_SIDEBAR])]
    elif sidebar_mode == "multi":
        sidebars = _validate_sidebars(data.get("sidebars"), expected_id, app_src)
        first_panel = sidebars[0]
        sidebar = {
            "id": first_panel["id"],
            "icon": first_panel["icon"],
            "side": first_panel["side"],
            "aliases": first_panel["aliases"],
            "width": first_panel["width"],
        }
    service = _validate_service(data.get("service"))

    require_session = namespace == "shell." or origin == "third-party"
    compositor = _validate_compositor(data.get("compositor"), category,
                                      require_session=require_session)
    if (category == _COMPOSITOR_CATEGORY and compositor is None
            and require_session):
        raise ValueError("compositor plugins must declare [compositor].session")

    return ModuleManifest(
        id=expected_id,
        kinds=kinds,
        entry_points=entry_points,
        order=order,
        settings=_validate_settings(data.get("settings"), app_src),
        actions=_validate_actions(data.get("actions")),
        tools=_validate_tools(data.get("tools"), app_src),
        packages_repo=pkg_repo,
        packages_aur=_as_str_list(data.get("packages_aur")),
        packages_flatpak=_as_str_list(data.get("packages_flatpak")),
        preserve=manifest_preserve,
        preserve_values=_as_str_map(data.get("preserve_values")),
        chmod=_as_str_list(data.get("chmod")),
        label=label,
        category=category,
        dependencies=dependencies,
        is_deployable=deployable,
        is_optional=bool(data.get("optional", False)),
        post_install=str(data.get("post_install", "")),
        post_remove=str(data.get("post_remove", "")),
        requires_root=bool(privilege.get("requires_root", False)),
        system_paths=_as_str_list(privilege.get("system_paths")),
        target=target_str,
        payload=manifest_payload,
        merge=(morphology == MORPHOLOGY_MERGE),
        runtime=(morphology == MORPHOLOGY_RUNTIME),
        morphology=morphology,
        form_inherit=bool(forms.get("inherit")),
        form_allow=_as_str_list(forms.get("allow")),
        form_standalone=_as_str_list(forms.get("standalone")),
        form_include=_as_str_list(forms.get("include")),
        form_exclude=_as_str_list(forms.get("exclude")),
        form_reload=_as_str_list(forms.get("reload")),
        forms=manifest_forms,
        origin=origin,
        support=support,
        descriptions=descriptions,
        bar_widget=bar_widget,
        bar_widgets=bar_widgets,
        sidebar=sidebar,
        sidebars=sidebars,
        service=service,
        compositor=compositor,
    )


def _app_src(app_name: str) -> Path:
    """Resolve the on-disk source path for a plugin name: official root
    first, then the third-party data root (S1). Root ownership lives in
    the catalog; manifest loading only needs the resolved path."""
    from nyxuri.deploy.roots import plugin_root

    root = plugin_root(app_name)
    return root if root is not None else get_env().plugins_src / app_name


def load_manifest_for(app_name: str) -> ModuleManifest:
    """Convenience: load manifest by plugin name (resolves plugins/<name> path)."""
    return load_manifest(_app_src(app_name))


_MANIFEST_CACHE: Optional[List[Tuple[str, "ModuleManifest"]]] = None


def clear_manifest_cache() -> None:
    global _MANIFEST_CACHE
    _MANIFEST_CACHE = None


def invalidate_manifest_cache() -> None:
    """Drop the process-wide discovery cache.

    Third-party lifecycle verbs (S1 ``add``/``remove``) mutate the blueprint
    tree mid-process; the next ``discover_manifest_apps`` must see the new
    truth instead of a stale snapshot.
    """
    clear_manifest_cache()


def discover_manifest_apps(root: Optional[Path] = None) -> List[Tuple[str, ModuleManifest]]:
    """Scan every plugin directory under plugins/.

    Every subdirectory is a plugin shipping real config (or a runtime
    unit). Sorted by name for deterministic output. Result is
    cached per process (manifest files cannot change under a running engine).
    """
    global _MANIFEST_CACHE
    if root is None:
        if _MANIFEST_CACHE is not None:
            return _MANIFEST_CACHE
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
        except Exception as exc:
            # A malformed manifest must not break discovery of other plugins.
            log_msg("WARN", f"Skipping plugin '{p.name}': malformed manifest ({exc})")
            continue
        apps.append((p.name, m))

    validate_compositor_mains(apps)
    if root is None:
        _MANIFEST_CACHE = apps
    return apps


def discover_deployable_apps(root: Optional[Path] = None) -> List[str]:
    """Names of plugins that ship real config AND go through the atomic swap.

    Merge plugins (declared shared living areas) deploy only through the
    engine's no-clobber path — they never join the atomic batch,
    where a swap would clobber user content.
    """
    return [name for name, m in discover_manifest_apps(root) if m.is_deployable and not m.merge]


def discover_optional_apps(root: Optional[Path] = None) -> List[str]:
    """Names of plugins declared optional (optdepends axis)."""
    return [name for name, m in discover_manifest_apps(root) if m.is_optional]
