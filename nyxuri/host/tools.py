from typing import Any, Iterator, List, Optional, Sequence, Tuple
import json
import os
import shutil
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Optional

from nyxuri.deploy import manifest as manifest_engine
from nyxuri.deploy.manifest import TOOL_ACTIONS
from nyxuri.deploy.roots import METADATA_NAMES
from nyxuri.state import store
from nyxuri.system.env import get_env

TOOL_LABELS = {
    "launcher": "Launcher",
    "translate": "Translate",
    "wallpaper-picker": "Wallpaper picker",
}

_LEGACY_SKIP_SUFFIXES = (".toml", ".json", ".txt", ".md", ".bak")
_DEFAULT_ENABLED_KINDS = frozenset({"official", "shell"})


@dataclass(frozen=True)
class ToolResolution:
    action: str
    path: str
    source: str
    plugin_id: str = ""
    tool_id: str = ""
    entry: str = ""
    args: tuple[str, ...] = ()


def _state_plugins(env: Any) -> dict:
    if env is get_env():
        data = store.read_state()
    else:
        path = env.state_dir / "state.json"
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
    if not isinstance(data, dict):
        return {}
    plugins = data.get(store.PLUGINS_KEY)
    return plugins if isinstance(plugins, dict) else {}


def _enabled_record(record: Any, fallback: bool) -> bool:
    if record is None:
        return fallback
    if isinstance(record, str):
        return record != "disabled"
    if isinstance(record, dict):
        return record.get("state") != "disabled"
    return fallback


def is_plugin_enabled(plugin_id: str, plugins: Optional[dict] = None, *, kind: str = "thirdparty") -> bool:
    if plugins is None:
        plugins = _state_plugins(get_env())
    record = plugins.get(plugin_id) if isinstance(plugins, dict) else None
    return _enabled_record(record, kind in _DEFAULT_ENABLED_KINDS)


def _manifest_declares_tools(plugin_dir: Path) -> bool:
    if not (plugin_dir / "manifest.toml").is_file():
        return False
    try:
        parsed = manifest_engine.load_manifest(plugin_dir, origin="third-party")
    except (OSError, ValueError, KeyError, TypeError):
        return True
    return bool(parsed.tools)


def _plugin_roots(env: Any) -> list[tuple[str, Path, str]]:
    return (
        ("thirdparty", env.data_dir / "plugins", "", "third-party"),
        ("configroot", env.config_dir / "nyxuri" / "plugins", "", "third-party"),
        ("official", env.plugins_src, "", "official"),
        ("shell", env.shell_units_src, "shell.", "shell"),
    )


def _iter_manifests(env: Any) -> Iterator[tuple[str, Path, Any, str]]:
    seen_roots = set()
    for rank, (kind, root, namespace, origin) in enumerate(_plugin_roots(env)):
        root_path = Path(root)
        try:
            if not root_path.is_dir() or root_path.is_symlink():
                continue
            root_key = str(root_path.resolve())
        except OSError:
            continue
        if root_key in seen_roots:
            continue
        seen_roots.add(root_key)
        try:
            entries = sorted(root_path.iterdir(), key=lambda item: item.name)
        except OSError:
            continue
        for src in entries:
            if not src.is_dir() or src.is_symlink() or src.name in METADATA_NAMES:
                continue
            if not (src / "manifest.toml").is_file():
                continue
            try:
                parsed = manifest_engine.load_manifest(src, namespace=namespace, origin=origin)
            except (OSError, ValueError, KeyError, TypeError):
                continue
            yield rank, kind, src, parsed


def _entry_candidates(kind: str, src: Path, parsed: Any, entry: str, env: Any) -> list[Path]:
    if kind == "shell":
        return [(src, entry)]
    living = None
    if kind in ("thirdparty", "configroot", "official"):
        try:
            if not manifest_engine.is_single_file_target(parsed, src):
                living = manifest_engine.living_path(parsed, env.config_dir)
        except (OSError, ValueError, KeyError, TypeError):
            living = None
    candidates = []
    if living is not None:
        candidates.append((living, entry))
    if kind in ("thirdparty", "configroot"):
        candidates.append((src, entry))
    return candidates


def _runnable_entry(base: Path, entry: str) -> Optional[Path]:
    if not isinstance(entry, str) or not entry:
        return None
    current = base
    for part in entry.split("/"):
        if part in ("", ".", ".."):
            return None
        current = current / part
        if current.is_symlink():
            return None
    try:
        current.resolve(strict=False).relative_to(base.resolve(strict=False))
    except (OSError, ValueError, RuntimeError):
        return None
    if not current.is_file():
        return None
    if os.access(current, os.X_OK) or current.suffix in (".py", ".sh"):
        return current
    return None


def _legacy_acceptable(path: Path) -> bool:
    name = path.name
    if name.endswith(_LEGACY_SKIP_SUFFIXES) or ".backup" in name or name.endswith("~"):
        return False
    return os.access(path, os.X_OK) or name.endswith((".py", ".sh"))


def _legacy_lookup(action: str, env: Any, plugins: dict) -> Optional[Path]:
    roots = (env.config_dir / "nyxuri" / "plugins", env.data_dir / "plugins")
    for root in roots:
        if not root.is_dir():
            continue
        try:
            plugin_dirs = sorted(root.iterdir(), key=lambda item: item.name)
        except OSError:
            continue
        for plugin_dir in plugin_dirs:
            if not plugin_dir.is_dir():
                continue
            if not is_plugin_enabled(plugin_dir.name, plugins, kind="thirdparty"):
                continue
            if _manifest_declares_tools(plugin_dir):
                continue
            matches = sorted(plugin_dir.glob(f"*{action}*"))
            tools_dir = plugin_dir / "tools"
            if tools_dir.is_dir():
                matches.extend(sorted(tools_dir.glob(f"*{action}*")))
            for candidate in matches:
                if candidate.is_file() and _legacy_acceptable(candidate):
                    return candidate
    if is_plugin_enabled("noctalia", plugins, kind="official"):
        tools_dir = env.config_dir / "noctalia" / "tools"
        if tools_dir.is_dir():
            for candidate in sorted(tools_dir.glob(f"*{action}*")):
                if not candidate.is_file() or not _legacy_acceptable(candidate):
                    continue
                if _enabled_record(plugins.get(candidate.stem), True):
                    return candidate
    return None


def resolve_tool(action: str, *, env: Any = None, plugins: Optional[dict] = None) -> Optional[ToolResolution]:
    if action not in TOOL_ACTIONS:
        raise ValueError(f"unknown tool action: {action}")
    env = env or get_env()
    if plugins is None:
        plugins = _state_plugins(env)
    declared = []
    for rank, kind, src, parsed in _iter_manifests(env):
        if not is_plugin_enabled(parsed.id, plugins, kind=kind):
            continue
        for tool in parsed.tools:
            if tool.get("action") == action:
                declared.append((parsed.order, parsed.id, rank, kind, src, parsed, tool))
    declared.sort(key=lambda item: (item[0], item[1], item[2]))
    for _order, plugin_id, _rank, kind, src, parsed, tool in declared:
        entry = tool.get("entry", "")
        for base, relative in _entry_candidates(kind, src, parsed, entry, env):
            path = _runnable_entry(base, relative)
            if path is not None:
                return ToolResolution(
                    action=action,
                    path=str(path),
                    source="manifest",
                    plugin_id=plugin_id,
                    tool_id=str(tool.get("id", "")),
                    entry=relative,
                    args=tuple(str(arg) for arg in tool.get("args", [])),
                )
    legacy = _legacy_lookup(action, env, plugins)
    if legacy is not None:
        return ToolResolution(action=action, path=str(legacy), source="legacy")
    on_path = shutil.which(action)
    if on_path:
        return ToolResolution(action=action, path=on_path, source="path")
    return None


def not_found_message(action: str) -> str:
    label = TOOL_LABELS.get(action, action)
    return f"{label} tool not found or disabled."


def resolution_payload(resolution: ToolResolution) -> dict:
    return {
        "action": resolution.action,
        "source": resolution.source,
        "path": resolution.path,
        "pluginId": resolution.plugin_id,
        "toolId": resolution.tool_id,
        "entry": resolution.entry,
        "args": list(resolution.args),
    }


def exec_tool(action: str, extra_args: Optional[Iterable[str]] = None) -> int:
    resolution = resolve_tool(action)
    if resolution is None:
        print(not_found_message(action), file=sys.stderr)
        return 1
    extras = [str(arg) for arg in (extra_args or [])]
    path = resolution.path
    argv = [path, *resolution.args, *extras]
    if not os.access(path, os.X_OK):
        if path.endswith(".py"):
            argv = [sys.executable, *argv]
        elif path.endswith(".sh"):
            argv = [shutil.which("bash") or "/bin/bash", *argv]
    try:
        os.execvp(argv[0], argv)
    except OSError as exc:
        print(f"could not execute tool '{path}': {exc}", file=sys.stderr)
        return 127
    return 0


def _module_main(argv: Sequence[str]) -> int:
    args = list(argv)
    exec_mode = False
    if args and args[0] == "--exec":
        exec_mode = True
        args.pop(0)
    action = args.pop(0) if args else ""
    if not action:
        print("usage: tools [--exec] <action>", file=sys.stderr)
        return 2
    if action not in TOOL_ACTIONS:
        print(f"unknown tool action: {action}", file=sys.stderr)
        return 2
    if exec_mode:
        return exec_tool(action, args)
    resolution = resolve_tool(action)
    if resolution is None:
        print(not_found_message(action), file=sys.stderr)
        return 1
    print(resolution.path)
    return 0


if __name__ == "__main__":
    sys.exit(_module_main(sys.argv[1:]))
