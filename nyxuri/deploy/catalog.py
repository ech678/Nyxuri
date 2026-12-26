"""Plugin Catalog: discovery, blueprint loading, and dependency ordering."""

from nyxuri.system.env import get_env, safe_child
from nyxuri.deploy.roots import (
    METADATA_NAMES,
    RESERVED_PREFIXES,
    decisive_roots,
    namespace_roots,
    plugin_dir,
    plugin_origin,
    plugin_root,
)
from nyxuri.deploy.manifest import ModuleManifest, load_manifest


def plugin_ids() -> list[str]:
    """Sorted ids of every directory plugin across all blueprint roots."""
    data_root = get_env().data_dir / "plugins"
    out: list[str] = []
    for root, prefix in namespace_roots():
        if not root.is_dir():
            continue
        third_party = root == data_root
        out.extend(
            prefix + p.name
            for p in root.iterdir()
            if p.is_dir()
            and not p.is_symlink()
            and p.name not in METADATA_NAMES
            and not (third_party and p.name.startswith(RESERVED_PREFIXES))
        )
    return sorted(out)


def load_plugin(plugin_id: str) -> ModuleManifest:
    for root, prefix in decisive_roots(plugin_id):
        src = safe_child(root, plugin_id[len(prefix):])
        if src is not None and src.is_dir():
            origin = "third-party" if root == get_env().data_dir / "plugins" else "official"
            m = load_manifest(src, namespace=prefix, origin=origin)
            if root == get_env().data_dir / "plugins" and (m.post_install or m.post_remove):
                raise ValueError(
                    f"third-party plugin '{plugin_id}' declares lifecycle hooks "
                    "(post_install / post_remove) — not accepted in v1"
                )
            return m
    raise KeyError(f"unknown plugin: {plugin_id}")


def dependency_graph() -> dict[str, list[str]]:
    graph: dict[str, list[str]] = {}
    for uid in plugin_ids():
        try:
            graph[uid] = load_plugin(uid).dependencies
        except (ValueError, OSError, KeyError):
            continue
    return graph


def resolve_order(graph: dict[str, list[str]]) -> list[str]:
    """Return plugin ids in dependency-safe enable order (Kahn's algorithm)."""
    in_degree = {u: 0 for u in graph}
    for u, deps in graph.items():
        for d in dict.fromkeys(deps):
            if d in in_degree:
                in_degree[u] += 1

    queue = [u for u, deg in in_degree.items() if deg == 0]
    order: list[str] = []
    while queue:
        curr = queue.pop(0)
        order.append(curr)
        for u, deps in graph.items():
            if curr in deps:
                in_degree[u] -= 1
                if in_degree[u] == 0:
                    queue.append(u)

    if len(order) != len(graph):
        raise ValueError("Cyclic dependency detected in plugins")
    return order
