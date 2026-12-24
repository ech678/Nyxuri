from pathlib import Path
from typing import List, Tuple

from nyxuri.system.env import get_env, safe_child

METADATA_NAMES = frozenset({"__pycache__", ".git", ".github"})
SHELL_NAMESPACE = "shell."
RESERVED_PREFIXES = (SHELL_NAMESPACE, "nyxuri.")


def namespace_roots() -> List[Tuple[Path, str]]:
    env = get_env()
    return [
        (env.plugins_src, ""),
        (env.shell_units_src, SHELL_NAMESPACE),
        (env.data_dir / "plugins", ""),
    ]


def decisive_roots(plugin_id: str) -> List[Tuple[Path, str]]:
    matches = [(root, p) for root, p in namespace_roots() if plugin_id.startswith(p)]
    if not matches:
        return []
    best = max(len(p) for _, p in matches)
    return [(root, p) for root, p in matches if len(p) == best]


def plugin_dir(plugin_id: str) -> Path | None:
    for root, prefix in decisive_roots(plugin_id):
        src = safe_child(root, plugin_id[len(prefix):])
        if src is not None and src.is_dir():
            return src
    return None


def plugin_root(plugin_id: str) -> Path | None:
    src = plugin_dir(plugin_id)
    if src is not None:
        return src
    return safe_child(get_env().plugins_src, plugin_id)


def plugin_origin(plugin_id: str) -> str:
    src = plugin_dir(plugin_id)
    if src is None:
        return ""
    env = get_env()
    if src.is_relative_to(env.data_dir / "plugins"):
        return "third-party"
    if src.is_relative_to(env.shell_units_src):
        return "shell"
    return "official"
