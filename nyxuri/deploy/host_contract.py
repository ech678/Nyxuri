import os
import re
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Tuple

from nyxuri.deploy.claim_utils import str_list

FIRST_PARTY_DOMAINS = [
    "bar",
    "clipboard",
    "desktopcards",
    "dock",
    "launcher",
    "lock",
    "niri",
    "notifications",
    "power",
    "regionselector",
    "settings",
    "sidebars",
    "umbriel",
    "wallpaper",
]

RESERVED_PLUGIN_PREFIXES = ["shell.", "nyxuri."]

RESERVED_BAR_WIDGET_IDS = ["capsuleGroup", "island"]

RESERVED_SIDEBAR_VOCABULARY = [
    "audio",
    "bluetooth",
    "controlcenter",
    "dashboard",
    "drawer",
    "idle",
    "info",
    "left",
    "microphone",
    "network",
    "night",
    "quicksettings",
    "right",
    "settings",
    "weather",
]

RESERVED_ACTION_TARGETS = [
    "bar",
    "bluetoothPairing",
    "clipboard",
    "control-center",
    "desktopcards",
    "dock",
    "dockToPanel",
    "idle",
    "island",
    "launcher",
    "lock",
    "lyrics",
    "niri",
    "notifications",
    "plugin",
    "power",
    "power-menu",
    "recording",
    "regionselector",
    "settings",
    "shell",
    "shortcut-map",
    "sidebar",
    "sidebars",
    "spotlight",
    "super-key",
    "theme",
    "timer",
    "umbriel",
    "unit",
    "updates",
    "wallpaper",
]

_CLAIM_KEYS = (
    "pluginIds", "domains", "settingsIds", "aliases", "actionIds", "targets",
    "toolActions", "barWidgetIds", "sidebarIds", "sidebarAliases", "dependencies",
)
_RECORD_KEYS = (
    "id", "settingsRoutes", "settingsAnchors", "settings", "actions", "tools",
    "domain", "barWidgets", "barWidget", "sidebar", "sidebars", "dependencies",
)
_HANDLER_SCAN_SUFFIXES = (".qml", ".js")
_HANDLER_SCAN_MAX_FILE = 2 * 1024 * 1024
_HANDLER_SCAN_MAX_TOTAL = 8 * 1024 * 1024
_HANDLER_SCAN_SKIP_DIRS = frozenset({".git", ".github", "__pycache__"})


def _text(value: Any) -> str:
    if value is None:
        return ""
    if isinstance(value, bool):
        return "true" if value else ""
    if isinstance(value, (int, float)) and value == 0:
        return ""
    if isinstance(value, float) and value != value:
        return ""
    return str(value)


def _record_id(record: Any) -> str:
    if not isinstance(record, dict):
        return ""
    value = record.get("id")
    return "" if value is None else str(value)


def _record_domain(record: Any, record_id: str) -> str:
    if isinstance(record, dict):
        domain = record.get("domain")
        if isinstance(domain, str) and domain != "":
            return domain
    if record_id.startswith("shell."):
        return record_id[len("shell."):]
    return record_id


def _settings_entries(record: Any) -> List[Any]:
    if not isinstance(record, dict):
        return []
    routes = record.get("settingsRoutes")
    anchors = record.get("settingsAnchors")
    if isinstance(routes, (list, tuple)) or isinstance(anchors, (list, tuple)):
        out: List[Any] = []
        if isinstance(routes, (list, tuple)):
            out.extend(routes)
        if isinstance(anchors, (list, tuple)):
            out.extend(anchors)
        return out
    settings = record.get("settings")
    return list(settings) if isinstance(settings, (list, tuple)) else []


def _actions(record: Any) -> List[Any]:
    if not isinstance(record, dict):
        return []
    actions = record.get("actions")
    return list(actions) if isinstance(actions, (list, tuple)) else []


def _tools(record: Any) -> List[Any]:
    if not isinstance(record, dict):
        return []
    tools = record.get("tools")
    return list(tools) if isinstance(tools, (list, tuple)) else []


def _dependencies(record: Any) -> List[str]:
    if not isinstance(record, dict):
        return []
    return str_list(record.get("dependencies"), allow_scalar=True)


def _bar_widget_ids(record: Any) -> List[str]:
    if not isinstance(record, dict):
        return []
    record_id = _record_id(record)
    out: List[str] = []
    widgets = record.get("barWidgets")
    if isinstance(widgets, (list, tuple)):
        for item in widgets:
            widget_id = _text(item.get("id")) if isinstance(item, dict) else ""
            out.append(widget_id or record_id)
        return out
    legacy = record.get("barWidget")
    if isinstance(legacy, dict):
        return [_text(legacy.get("id")) or record_id]
    return out


def _sidebar_entries(record: Any) -> List[Tuple[str, List[str]]]:
    if not isinstance(record, dict):
        return []
    record_id = _record_id(record)
    entries: List[Any] = []
    panels = record.get("sidebars")
    if isinstance(panels, (list, tuple)):
        entries = list(panels)
    sidebar = record.get("sidebar")
    if not entries and isinstance(sidebar, dict):
        entries = [sidebar]
    elif not entries:
        panels = record.get("sidebarPanels")
        if isinstance(panels, (list, tuple)):
            entries = list(panels)
    out: List[Tuple[str, List[str]]] = []
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        sidebar_id = _text(entry.get("id")) or record_id
        aliases = str_list(entry.get("aliases"), allow_scalar=True)
        out.append((sidebar_id, aliases))
    return out


def _dependency_cycle(graph: Dict[str, List[str]], start: str) -> List[str]:
    if not start:
        return []
    visiting: set = set()
    done: set = set()
    stack: List[str] = []

    def visit(node: str) -> List[str]:
        if node in visiting:
            index = stack.index(node)
            return stack[index:] + [node]
        if node in done:
            return []
        visiting.add(node)
        stack.append(node)
        for dep in graph.get(node, ()):
            cycle = visit(dep)
            if cycle:
                return cycle
        stack.pop()
        visiting.discard(node)
        done.add(node)
        return []

    return visit(start)


def _to_record_list(value: Any) -> List[Any]:
    if not value:
        return []
    if isinstance(value, (list, tuple)):
        return list(value)
    if isinstance(value, dict):
        if any(key in value for key in _RECORD_KEYS):
            return [value]
        return [item for item in value.values() if isinstance(item, dict)]
    return []


def _is_claims(value: Any) -> bool:
    if not isinstance(value, dict):
        return False
    return any(key in value for key in _CLAIM_KEYS)


def _normalize_claims(value: Any) -> Dict[str, Dict[str, Any]]:
    if not isinstance(value, dict):
        return {key: {} for key in _CLAIM_KEYS}
    return {
        key: (value.get(key) if isinstance(value.get(key), dict) else {})
        for key in _CLAIM_KEYS
    }


def _claim(mapping: Dict[str, str], key: str, owner: str) -> None:
    if not key or key in mapping:
        return
    mapping[key] = owner


def _claims_for(existing: Any, candidate: Any, exclude_owner: str) -> Dict[str, Dict[str, Any]]:
    if _is_claims(existing):
        return _normalize_claims(existing)
    filtered: List[Any] = []
    for record in _to_record_list(existing):
        if not isinstance(record, dict) or record is candidate:
            continue
        if exclude_owner and _record_id(record) == exclude_owner:
            continue
        filtered.append(record)
    return claims_from_records(filtered)


def has_reserved_prefix(value: Any) -> bool:
    key = _text(value)
    return any(key.startswith(prefix) for prefix in RESERVED_PLUGIN_PREFIXES)


def _owner(mapping: Any, key: Any, exclude_owner: str) -> Any:
    if not isinstance(mapping, dict) or key is None or key not in mapping:
        return ""
    owner = mapping[key]
    if owner is None:
        return ""
    if exclude_owner and owner == exclude_owner:
        return ""
    return owner


def is_reserved_target(target: Any) -> bool:
    return _text(target) in RESERVED_ACTION_TARGETS


def is_third_party_record(record: Any) -> bool:
    if not isinstance(record, dict):
        return False
    flag = record.get("isThirdParty")
    if flag is True:
        return True
    if flag is False:
        return False
    origin = record.get("origin")
    if origin == "third-party":
        return True
    if origin in ("official", "shell"):
        return False
    return not _record_id(record).startswith("shell.")


def claims_from_records(records: Any) -> Dict[str, Dict[str, str]]:
    claims: Dict[str, Dict[str, str]] = {key: {} for key in _CLAIM_KEYS}
    for record in _to_record_list(records):
        if not isinstance(record, dict):
            continue
        record_id = _record_id(record)
        if not record_id:
            continue
        domain = _record_domain(record, record_id)
        _claim(claims["pluginIds"], record_id, record_id)
        _claim(claims["domains"], domain, record_id)
        _claim(claims["targets"], record_id, record_id)
        _claim(claims["targets"], domain, record_id)
        for entry in _settings_entries(record):
            if not isinstance(entry, dict):
                continue
            settings_id = _text(entry.get("id"))
            if settings_id:
                _claim(claims["settingsIds"], settings_id, record_id)
            for alias in str_list(entry.get("aliases"), allow_scalar=True):
                _claim(claims["aliases"], alias, record_id)
        for action in _actions(record):
            if not isinstance(action, dict):
                continue
            action_id = _text(action.get("id"))
            if action_id:
                _claim(claims["actionIds"], action_id, record_id)
            target = _text(action.get("target"))
            if target:
                _claim(claims["targets"], target, record_id)
        for tool in _tools(record):
            if not isinstance(tool, dict):
                continue
            action = _text(tool.get("action"))
            if action:
                _claim(claims["toolActions"], action, record_id)
        handlers = record.get("handlers")
        if isinstance(handlers, dict):
            ipc = handlers.get("ipc")
            if isinstance(ipc, dict):
                for target in ipc:
                    _claim(claims["targets"], str(target), record_id)
            for target in str_list(handlers.get("intents"), allow_scalar=True):
                _claim(claims["targets"], target, record_id)
        for widget_id in _bar_widget_ids(record):
            if widget_id:
                _claim(claims["barWidgetIds"], widget_id, record_id)
        for sidebar_id, aliases in _sidebar_entries(record):
            if sidebar_id:
                _claim(claims["sidebarIds"], sidebar_id, record_id)
            for alias in aliases:
                _claim(claims["sidebarAliases"], alias, record_id)
        dependencies = _dependencies(record)
        if dependencies and record_id not in claims["dependencies"]:
            claims["dependencies"][record_id] = dependencies
    return claims


def claims_from_record(record: Any) -> Dict[str, Dict[str, str]]:
    return claims_from_records([record])


def validate_candidate(
    candidate: Any,
    existing: Any = None,
    exclude_owner: Any = "",
    *,
    options: Any = None,
) -> List[str]:
    conflicts: List[str] = []
    if not isinstance(candidate, dict):
        return conflicts
    if not is_third_party_record(candidate):
        return conflicts
    if isinstance(options, dict):
        exclude_owner = options.get("excludeOwner", exclude_owner)
    if isinstance(exclude_owner, dict):
        exclude_owner = exclude_owner.get("excludeOwner", "")
    exclude_owner = "" if exclude_owner is None else str(exclude_owner)
    claims = _claims_for(existing, candidate, exclude_owner)
    seen: set = set()

    def conflict(message: str) -> None:
        if message not in seen:
            seen.add(message)
            conflicts.append(message)

    def identity_conflict(label: str, key: str) -> str:
        if key in FIRST_PARTY_DOMAINS:
            return f"{label} '{key}' collides with a first-party domain"
        owner = _owner(claims["pluginIds"], key, exclude_owner)
        if owner:
            return f"{label} '{key}' conflicts with existing plugin '{owner}'"
        owner = _owner(claims["domains"], key, exclude_owner)
        if owner:
            return f"{label} '{key}' conflicts with existing domain of '{owner}'"
        return ""

    def id_conflict(label: str, key: str) -> None:
        owner = _owner(claims["settingsIds"], key, exclude_owner)
        if owner:
            conflict(
                f"{label} '{key}' conflicts with existing settings id owned by '{owner}'"
            )
        owner = _owner(claims["actionIds"], key, exclude_owner)
        if owner:
            conflict(
                f"{label} '{key}' conflicts with existing action id owned by '{owner}'"
            )
        owner = _owner(claims["aliases"], key, exclude_owner)
        if owner:
            conflict(
                f"{label} '{key}' conflicts with existing alias owned by '{owner}'"
            )

    candidate_id = _record_id(candidate)
    candidate_domain = _record_domain(candidate, candidate_id)
    if candidate_id:
        if has_reserved_prefix(candidate_id):
            conflict(f"plugin id '{candidate_id}' uses a reserved namespace")
        else:
            message = identity_conflict("plugin id", candidate_id)
            if message:
                conflict(message)
            elif is_reserved_target(candidate_id):
                conflict(f"plugin id '{candidate_id}' collides with a reserved action target")
    if candidate_domain and candidate_domain != candidate_id:
        if has_reserved_prefix(candidate_domain):
            conflict(f"plugin domain '{candidate_domain}' uses a reserved namespace")
        else:
            message = identity_conflict("plugin domain", candidate_domain)
            if message:
                conflict(message)
            elif is_reserved_target(candidate_domain):
                conflict(
                    f"plugin domain '{candidate_domain}' collides with a reserved action target"
                )

    candidate_settings = _settings_entries(candidate)
    candidate_actions = _actions(candidate)
    candidate_ids: set = set()
    settings_ids: List[str] = []
    action_ids: List[str] = []
    for entry in candidate_settings:
        if not isinstance(entry, dict):
            continue
        settings_id = _text(entry.get("id"))
        if settings_id:
            settings_ids.append(settings_id)
            candidate_ids.add(settings_id)
    for action in candidate_actions:
        if not isinstance(action, dict):
            continue
        action_id = _text(action.get("id"))
        if action_id:
            action_ids.append(action_id)
            candidate_ids.add(action_id)
    for settings_id in settings_ids:
        id_conflict("settings id", settings_id)
    for action_id in action_ids:
        id_conflict("action id", action_id)

    aliases_seen: set = set()
    for entry in candidate_settings:
        if not isinstance(entry, dict):
            continue
        for alias in str_list(entry.get("aliases"), allow_scalar=True):
            if alias in candidate_ids:
                conflict(f"alias '{alias}' conflicts with candidate id")
            if alias in aliases_seen:
                conflict(f"duplicate alias '{alias}' in candidate")
            aliases_seen.add(alias)
            alias_owner = _owner(claims["settingsIds"], alias, exclude_owner)
            if alias_owner:
                conflict(
                    f"alias '{alias}' conflicts with existing settings id owned by '{alias_owner}'"
                )
            alias_owner = _owner(claims["actionIds"], alias, exclude_owner)
            if alias_owner:
                conflict(
                    f"alias '{alias}' conflicts with existing action id owned by '{alias_owner}'"
                )
            alias_owner = _owner(claims["aliases"], alias, exclude_owner)
            if alias_owner:
                conflict(
                    f"alias '{alias}' conflicts with existing alias owned by '{alias_owner}'"
                )

    for action in candidate_actions:
        if not isinstance(action, dict):
            continue
        action_id = _text(action.get("id"))
        target = _text(action.get("target"))
        method = _text(action.get("method"))
        if action_id and target and method:
            prefix = f"nyxuri:{target}:{method}"
            if action_id != prefix and not action_id.startswith(prefix + ":"):
                conflict(f"action id '{action_id}' must start with '{prefix}'")
        if not target:
            continue
        if is_reserved_target(target):
            conflict(
                f"action '{action_id}' target '{target}' is reserved for first-party plugins"
            )
            continue
        target_owner = _owner(claims["targets"], target, exclude_owner)
        if not target_owner:
            target_owner = _owner(claims["pluginIds"], target, exclude_owner)
        if not target_owner:
            target_owner = _owner(claims["domains"], target, exclude_owner)
        if target_owner:
            conflict(
                f"action '{action_id}' target '{target}' conflicts with existing "
                f"owner '{target_owner}'"
            )
    for tool in _tools(candidate):
        if not isinstance(tool, dict):
            continue
        tool_action = _text(tool.get("action"))
        if not tool_action:
            continue
        tool_owner = _owner(claims["toolActions"], tool_action, exclude_owner)
        if tool_owner:
            conflict(
                f"tool action '{tool_action}' conflicts with existing tool owner '{tool_owner}'"
            )
    candidate_dependencies = _dependencies(candidate)
    self_dependency = False
    for dependency in candidate_dependencies:
        if candidate_id and dependency == candidate_id:
            conflict(f"dependency '{dependency}' is a self-dependency")
            self_dependency = True
            continue
        if not _owner(claims["pluginIds"], dependency, exclude_owner):
            conflict(f"dependency '{dependency}' is not installed")
    if candidate_id and candidate_dependencies and not self_dependency:
        graph: Dict[str, List[str]] = {}
        existing_dependencies = claims["dependencies"]
        if isinstance(existing_dependencies, dict):
            for owner_id, deps in existing_dependencies.items():
                owner_text = _text(owner_id)
                if not owner_text or (exclude_owner and owner_text == exclude_owner):
                    continue
                graph[owner_text] = str_list(deps, allow_scalar=True)
        graph[candidate_id] = list(candidate_dependencies)
        cycle = _dependency_cycle(graph, candidate_id)
        if cycle:
            conflict(f"dependency cycle detected: {' -> '.join(cycle)}")
    seen_widgets: set = set()
    for widget_id in _bar_widget_ids(candidate):
        if not widget_id:
            continue
        if widget_id in RESERVED_BAR_WIDGET_IDS or "." not in widget_id:
            conflict(f"bar widget id '{widget_id}' is reserved for built-in widgets")
            continue
        if (candidate_id and widget_id != candidate_id
                and not widget_id.startswith(candidate_id + ".")):
            conflict(
                f"bar widget id '{widget_id}' must be namespaced under plugin '{candidate_id}'"
            )
        if widget_id in seen_widgets:
            conflict(f"duplicate bar widget id '{widget_id}' in candidate")
        seen_widgets.add(widget_id)
        owner = _owner(claims["barWidgetIds"], widget_id, exclude_owner)
        if owner:
            conflict(
                f"bar widget id '{widget_id}' conflicts with existing widget owned by '{owner}'"
            )
    sidebar_entries = _sidebar_entries(candidate)
    sidebar_ids = {sidebar_id for sidebar_id, _ in sidebar_entries if sidebar_id}
    seen_sidebars: set = set()
    for sidebar_id, _ in sidebar_entries:
        if not sidebar_id:
            conflict("sidebar id must be a non-empty string")
            continue
        if sidebar_id in RESERVED_SIDEBAR_VOCABULARY:
            conflict(f"sidebar id '{sidebar_id}' collides with a built-in sidebar role")
        elif "." not in sidebar_id:
            conflict(f"sidebar id '{sidebar_id}' must be namespaced (contain '.')")
        if sidebar_id in seen_sidebars:
            conflict(f"duplicate sidebar id '{sidebar_id}' in candidate")
        seen_sidebars.add(sidebar_id)
        owner = _owner(claims["sidebarIds"], sidebar_id, exclude_owner)
        if owner:
            conflict(
                f"sidebar id '{sidebar_id}' conflicts with existing sidebar owned by '{owner}'"
            )
        owner = _owner(claims["pluginIds"], sidebar_id, exclude_owner)
        if owner:
            conflict(f"sidebar id '{sidebar_id}' conflicts with existing plugin '{owner}'")
        owner = _owner(claims["domains"], sidebar_id, exclude_owner)
        if owner:
            conflict(
                f"sidebar id '{sidebar_id}' conflicts with existing domain of '{owner}'"
            )
        owner = _owner(claims["sidebarAliases"], sidebar_id, exclude_owner)
        if owner:
            conflict(
                f"sidebar id '{sidebar_id}' conflicts with existing sidebar alias owned by '{owner}'"
            )
    seen_aliases: set = set()
    for _, aliases in sidebar_entries:
        for alias in aliases:
            if alias in RESERVED_SIDEBAR_VOCABULARY:
                conflict(f"sidebar alias '{alias}' collides with a built-in sidebar role")
            if alias != alias.lower():
                conflict(f"sidebar alias '{alias}' must be lowercase")
            if alias in sidebar_ids:
                conflict(f"sidebar alias '{alias}' conflicts with candidate sidebar id")
            if alias in seen_aliases:
                conflict(f"duplicate sidebar alias '{alias}' in candidate")
            seen_aliases.add(alias)
            owner = _owner(claims["sidebarAliases"], alias, exclude_owner)
            if owner:
                conflict(
                    f"sidebar alias '{alias}' conflicts with existing sidebar alias owned by '{owner}'"
                )
            owner = _owner(claims["sidebarIds"], alias, exclude_owner)
            if owner:
                conflict(
                    f"sidebar alias '{alias}' conflicts with existing sidebar id owned by '{owner}'"
                )
    return conflicts


def _mask_source(source: str) -> str:
    out: List[str] = []
    i = 0
    length = len(source)
    while i < length:
        ch = source[i]
        if ch == "/" and i + 1 < length and source[i + 1] == "/":
            out.append("  ")
            i += 2
            while i < length and source[i] != "\n":
                out.append(" ")
                i += 1
            continue
        if ch == "/" and i + 1 < length and source[i + 1] == "*":
            out.append("  ")
            i += 2
            while i < length and not (source[i] == "*" and i + 1 < length and source[i + 1] == "/"):
                out.append("\n" if source[i] == "\n" else " ")
                i += 1
            if i < length:
                out.append("  ")
                i += 2
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            out.append(quote)
            i += 1
            while i < length:
                inner = source[i]
                if inner == "\\":
                    out.append("  " if i + 1 < length else " ")
                    i += 2
                    continue
                if inner == quote:
                    out.append(quote)
                    i += 1
                    break
                out.append("\n" if inner == "\n" else " ")
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def _read_string(source: str, position: int) -> Optional[str]:
    i = position
    length = len(source)
    while i < length and source[i].isspace():
        i += 1
    if i >= length or source[i] not in ('"', "'", "`"):
        return None
    quote = source[i]
    i += 1
    out: List[str] = []
    while i < length:
        ch = source[i]
        if ch == "\\":
            if i + 1 < length:
                nxt = source[i + 1]
                out.append("\n" if nxt == "n" else "\t" if nxt == "t" else nxt)
            i += 2
            continue
        if ch == quote:
            return "".join(out)
        out.append(ch)
        i += 1
    return None


def _block_end(masked: str, open_index: int) -> int:
    depth = 0
    for index in range(open_index, len(masked)):
        ch = masked[index]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return index + 1
    return len(masked)


def _collect_ipc_handlers(source: str, masked: str, path: str, declarations: List[dict]) -> None:
    for match in re.finditer(r"\bIpcHandler\s*\{", masked):
        block_start = match.start()
        block_end = _block_end(masked, match.end() - 1)
        block = masked[block_start:block_end]
        target_match = re.search(r"\btarget\s*:", block)
        if not target_match:
            continue
        target = _read_string(source, block_start + target_match.end())
        if target is None or target == "":
            continue
        methods: List[str] = []
        depth = 0
        index = block_start
        while index < block_end:
            ch = masked[index]
            if ch == "{":
                depth += 1
                index += 1
                continue
            if ch == "}":
                depth -= 1
                index += 1
                continue
            if depth == 1 and ch == "f":
                before = masked[index - 1] if index > block_start else ""
                if not before or not (before.isalnum() or before in "_$"):
                    method_match = re.match(
                        r"function\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*\(", masked[index:]
                    )
                    if method_match:
                        methods.append(method_match.group(1))
                        index += method_match.end()
                        continue
            index += 1
        declarations.append({"target": target, "methods": methods, "file": path})


def _collect_intent_handlers(source: str, masked: str, path: str, declarations: List[dict]) -> None:
    for match in re.finditer(r"\bregisterIntentHandler\s*\(", masked):
        target = _read_string(source, match.end())
        if target is None or target == "":
            continue
        declarations.append({"target": target, "file": path})


def collect_handlers(sources: Iterable[Any]) -> Dict[str, List[dict]]:
    declarations: Dict[str, List[dict]] = {"ipc": [], "intents": []}
    entries: List[Tuple[str, str]] = []
    for entry in sources or []:
        if isinstance(entry, dict):
            path = str(entry.get("path") or "")
            content = str(entry.get("content") or "")
        elif isinstance(entry, (list, tuple)) and len(entry) >= 2:
            path = str(entry[0] or "")
            content = str(entry[1] or "")
        else:
            continue
        entries.append((path, content))
    entries.sort(key=lambda item: item[0])
    for path, content in entries:
        if not path or not content:
            continue
        masked = _mask_source(content)
        _collect_ipc_handlers(content, masked, path, declarations["ipc"])
        _collect_intent_handlers(content, masked, path, declarations["intents"])
    return declarations


def canonical_handlers(declarations: Any) -> Dict[str, Any]:
    source = declarations if isinstance(declarations, dict) else {}
    ipc_in = source.get("ipc") if isinstance(source.get("ipc"), list) else []
    intents_in = source.get("intents") if isinstance(source.get("intents"), list) else []
    ipc_out: Dict[str, List[str]] = {}
    intents_out: List[str] = []
    for entry in ipc_in:
        if not isinstance(entry, dict):
            continue
        target = str(entry.get("target") or "")
        if not target:
            continue
        methods = ipc_out.setdefault(target, [])
        for method in entry.get("methods") or []:
            text = str(method or "")
            if text and text not in methods:
                methods.append(text)
    for entry in intents_in:
        if not isinstance(entry, dict):
            continue
        target = str(entry.get("target") or "")
        if target and target not in intents_out:
            intents_out.append(target)
    return {"ipc": ipc_out, "intents": intents_out}


def collect_plugin_handlers(plugin_dir: Any) -> Dict[str, List[dict]]:
    root = Path(plugin_dir)
    if not root.is_dir():
        return {"ipc": [], "intents": []}
    paths: List[Path] = []
    for base, dirs, files in os.walk(root, followlinks=False):
        dirs[:] = sorted(
            name for name in dirs
            if name not in _HANDLER_SCAN_SKIP_DIRS
            and not (Path(base) / name).is_symlink()
        )
        for name in sorted(files):
            if not name.endswith(_HANDLER_SCAN_SUFFIXES):
                continue
            candidate = Path(base) / name
            if candidate.is_symlink():
                continue
            paths.append(candidate)
    paths.sort(key=lambda item: item.relative_to(root).as_posix())
    entries: List[dict] = []
    total = 0
    for path in paths:
        try:
            size = path.stat().st_size
        except OSError as exc:
            raise ValueError(f"handler scan could not stat '{path.name}': {exc}") from exc
        total += size
        if size > _HANDLER_SCAN_MAX_FILE or total > _HANDLER_SCAN_MAX_TOTAL:
            raise ValueError("plugin source exceeds static handler scan limit")
        try:
            content = path.read_text(encoding="utf-8", errors="replace")
        except OSError as exc:
            raise ValueError(f"handler scan could not read '{path.name}': {exc}") from exc
        entries.append({"path": path.relative_to(root).as_posix(), "content": content})
    return collect_handlers(entries)


def validate_handlers(
    declarations: Any,
    candidate: Any,
    existing: Any = None,
    exclude_owner: Any = "",
    *,
    options: Any = None,
) -> List[str]:
    conflicts: List[str] = []
    if not isinstance(candidate, dict):
        return conflicts
    if not is_third_party_record(candidate):
        return conflicts
    if isinstance(options, dict):
        exclude_owner = options.get("excludeOwner", exclude_owner)
    if isinstance(exclude_owner, dict):
        exclude_owner = exclude_owner.get("excludeOwner", "")
    exclude_owner = "" if exclude_owner is None else str(exclude_owner)
    claims = _claims_for(existing, candidate, exclude_owner)
    source = declarations if isinstance(declarations, dict) else {}
    ipc = source.get("ipc") if isinstance(source.get("ipc"), list) else []
    intents = source.get("intents") if isinstance(source.get("intents"), list) else []
    candidate_id = _record_id(candidate)
    candidate_domain = _record_domain(candidate, candidate_id)
    seen: set = set()

    def conflict(message: str) -> None:
        if message not in seen:
            seen.add(message)
            conflicts.append(message)

    def invalid_target(target: str) -> bool:
        return target in ("__proto__", "constructor", "prototype")

    def owner_conflict(label: str, target: str) -> None:
        if is_reserved_target(target):
            conflict(f"{label} target '{target}' is reserved for first-party plugins")
            return
        owner = _owner(claims["targets"], target, exclude_owner)
        if not owner:
            owner = _owner(claims["pluginIds"], target, exclude_owner)
        if not owner:
            owner = _owner(claims["domains"], target, exclude_owner)
        if owner and owner != candidate_id and owner != candidate_domain:
            conflict(
                f"{label} target '{target}' conflicts with existing owner '{owner}'"
            )

    ipc_seen: set = set()
    intent_seen: set = set()
    ipc_by_target: Dict[str, List[str]] = {}
    for declaration in ipc:
        if not isinstance(declaration, dict):
            continue
        target = _text(declaration.get("target"))
        if not target:
            continue
        if invalid_target(target):
            conflict(f"invalid IpcHandler target '{target}'")
            continue
        if target in ipc_seen:
            conflict(f"duplicate IpcHandler target '{target}'")
        ipc_seen.add(target)
        methods_out = ipc_by_target.setdefault(target, [])
        method_seen: set = set()
        methods = declaration.get("methods") if isinstance(declaration.get("methods"), list) else []
        for method in methods:
            text = _text(method)
            if not text:
                continue
            if text in method_seen:
                conflict(f"duplicate IpcHandler method '{target}.{text}'")
            method_seen.add(text)
            if text not in methods_out:
                methods_out.append(text)
        owner_conflict("IpcHandler", target)
    for intent in intents:
        if not isinstance(intent, dict):
            continue
        target = _text(intent.get("target"))
        if not target:
            continue
        if invalid_target(target):
            conflict(f"invalid registerIntentHandler target '{target}'")
            continue
        if target in intent_seen:
            conflict(f"duplicate registerIntentHandler target '{target}'")
        intent_seen.add(target)
        if target in ipc_seen:
            conflict(
                f"target '{target}' is declared as both IpcHandler and registerIntentHandler"
            )
        owner_conflict("registerIntentHandler", target)
    for action in _actions(candidate):
        if not isinstance(action, dict):
            continue
        action_id = _text(action.get("id"))
        target = _text(action.get("target"))
        method = _text(action.get("method"))
        if target in ipc_by_target:
            if method not in ipc_by_target[target]:
                conflict(
                    f"action '{action_id}' target '{target}' has no IpcHandler method '{method}'"
                )
        elif target in intent_seen:
            continue
        else:
            conflict(
                f"action '{action_id}' target '{target}' has no IpcHandler or "
                "registerIntentHandler in the plugin"
            )
    return conflicts
