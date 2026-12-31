import ast
import collections
import functools
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT

NYXURI_DIR = REPO_ROOT / "nyxuri"

_EXCLUDED_PARTS = {".git", "__pycache__", "references", ".agents", "node_modules"}

_LAZY_EXPORT_INITS = {
    "nyxuri.deploy": "nyxuri/deploy/__init__.py",
    "nyxuri.host": "nyxuri/host/__init__.py",
    "nyxuri.state": "nyxuri/state/__init__.py",
}

_ALLOWED_PACKAGE_EDGES = {
    "nyxuri": set(),
    "system": set(),
    "state": {"system"},
    "deploy": {"system", "state"},
    "host": {"system", "state", "deploy"},
    "ops": {"system", "state", "deploy", "host"},
    "tui": {"system", "state", "deploy", "host", "ops"},
    "cli": {"system", "state", "deploy", "host", "ops", "tui"},
    "__main__": {"cli", "system"},
}

_LOCAL_IMPORT_ALLOWLIST = {
    "nyxuri.__main__": {"cli", "system"},
}

_LOCAL_IMPORT_BUDGETS = {
    "nyxuri.__main__": 2,
    "nyxuri.ops": 0,
    "nyxuri.cli": 16,
    "nyxuri.tui": 133,
}


def _is_python_hook(path: Path) -> bool:
    rel = path.relative_to(REPO_ROOT)
    if len(rel.parts) < 4 or rel.parts[0] != "plugins" or rel.parts[2] != "hooks":
        return False
    try:
        return path.read_text(encoding="utf-8", errors="ignore").startswith("#!/usr/bin/env python")
    except OSError:
        return False


@functools.lru_cache(maxsize=1)
def _all_modules() -> dict[str, Path]:
    modules: dict[str, Path] = {}
    for dirpath, dirnames, filenames in os.walk(REPO_ROOT):
        dirnames[:] = sorted(d for d in dirnames if d not in _EXCLUDED_PARTS)
        for filename in sorted(filenames):
            path = Path(dirpath) / filename
            rel = path.relative_to(REPO_ROOT)
            if "vendor" in rel.parts:
                continue
            if not (filename.endswith(".py") or _is_python_hook(path)):
                continue
            parts = list(rel.parts)
            if parts[-1].endswith(".py"):
                parts[-1] = parts[-1][:-3]
            if parts[-1] == "__init__":
                parts = parts[:-1]
            name = ".".join(parts)
            if name in modules:
                raise AssertionError(f"duplicate module name: {name}")
            modules[name] = path
    return modules


def _module_name(path: Path) -> str:
    rel = path.relative_to(REPO_ROOT)
    parts = list(rel.parts)
    if parts[-1].endswith(".py"):
        parts[-1] = parts[-1][:-3]
    if parts[-1] == "__init__":
        parts = parts[:-1]
    return ".".join(parts)


def _unit(module: str) -> str:
    parts = module.split(".")
    if parts[0] != "nyxuri":
        return parts[0]
    if len(parts) == 1:
        return "nyxuri"
    return parts[1]


def _resolve(target: str, known: set[str]) -> str | None:
    parts = target.split(".")
    for index in range(len(parts), 0, -1):
        candidate = ".".join(parts[:index])
        if candidate in known:
            return candidate
    return None


def _from_module(node: ast.ImportFrom, package: str) -> str:
    if node.level:
        base = package.split(".") if package else []
        up = node.level - 1
        if up:
            base = base[:-up] if up <= len(base) else []
        return ".".join(base + ([node.module] if node.module else []))
    return node.module or ""


def _lazy_exports(tree: ast.AST) -> dict[str, str]:
    exports: dict[str, str] = {}
    for node in tree.body:
        if isinstance(node, ast.Assign):
            targets = node.targets
        elif isinstance(node, ast.AnnAssign):
            targets = [node.target]
        else:
            continue
        if not any(isinstance(target, ast.Name) and target.id == "_EXPORTS" for target in targets):
            continue
        value = node.value
        if not isinstance(value, ast.Dict):
            raise AssertionError("_EXPORTS must be a dict literal")
        for key, entry in zip(value.keys, value.values):
            if not (isinstance(key, ast.Constant) and isinstance(key.value, str)):
                raise AssertionError("_EXPORTS keys must be string literals")
            if not (
                isinstance(entry, ast.Tuple)
                and len(entry.elts) == 2
                and all(isinstance(elt, ast.Constant) and isinstance(elt.value, str) for elt in entry.elts)
            ):
                raise AssertionError(f"_EXPORTS[{key.value!r}] must be (module, attr)")
            exports[key.value] = entry.elts[0].value
    return exports


@functools.lru_cache(maxsize=1)
def _all_lazy_exports() -> dict[str, dict[str, str]]:
    result: dict[str, dict[str, str]] = {}
    for module, rel in _LAZY_EXPORT_INITS.items():
        path = REPO_ROOT / rel
        result[module] = _lazy_exports(ast.parse(path.read_text(encoding="utf-8"), filename=str(path)))
    return result


def _walk_import_nodes(tree: ast.AST, *, top_level_only: bool):
    found = []

    def walk(nodes, in_function: bool, function_name: str | None) -> None:
        for node in nodes:
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                if not top_level_only:
                    walk(node.body, True, node.name)
                continue
            if isinstance(node, ast.ClassDef):
                if not top_level_only:
                    walk(node.body, in_function, function_name)
                continue
            if isinstance(node, (ast.Import, ast.ImportFrom)):
                found.append((node, in_function, function_name))
            for attr in ("body", "orelse", "finalbody"):
                body = getattr(node, attr, None)
                if isinstance(body, list):
                    walk(body, in_function, function_name)
            for handler in getattr(node, "handlers", []):
                walk(handler.body, in_function, function_name)
            if isinstance(node, ast.Match):
                for case in node.cases:
                    walk(case.body, in_function, function_name)

    walk(tree.body, False, None)
    return found


def _dynamic_calls(tree: ast.AST):
    calls = []

    def walk(nodes, function_name: str | None) -> None:
        for node in nodes:
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                walk(node.body, node.name)
                continue
            if isinstance(node, ast.ClassDef):
                walk(node.body, function_name)
                continue
            if isinstance(node, ast.Call):
                func = node.func
                kind = None
                if isinstance(func, ast.Name) and func.id == "__import__":
                    kind = "__import__"
                elif isinstance(func, ast.Name) and func.id == "import_module":
                    kind = "import_module"
                elif isinstance(func, ast.Attribute) and func.attr == "import_module":
                    kind = "import_module"
                if kind:
                    arg = node.args[0] if node.args else None
                    literal = isinstance(arg, ast.Constant) and isinstance(arg.value, str)
                    calls.append(
                        {
                            "kind": kind,
                            "literal": arg.value if literal else None,
                            "function": function_name,
                            "fstring": isinstance(arg, ast.JoinedStr),
                        }
                    )
            for attr in ("body", "orelse", "finalbody"):
                body = getattr(node, attr, None)
                if isinstance(body, list):
                    walk(body, function_name)
            for handler in getattr(node, "handlers", []):
                walk(handler.body, function_name)
            if isinstance(node, ast.Match):
                for case in node.cases:
                    walk(case.body, function_name)

    walk(tree.body, None)
    return calls


def _import_targets(node, package: str, known: set[str], lazy_exports: dict[str, dict[str, str]]) -> set[str]:
    targets: set[str] = set()
    if isinstance(node, ast.Import):
        for alias in node.names:
            resolved = _resolve(alias.name, known)
            if resolved:
                targets.add(resolved)
        return targets
    module = _from_module(node, package)
    exports = lazy_exports.get(module, {})
    for alias in node.names:
        if alias.name == "*":
            resolved = _resolve(module, known) if module else None
            if resolved:
                targets.add(resolved)
            continue
        candidate = f"{module}.{alias.name}" if module else alias.name
        resolved = _resolve(candidate, known)
        if resolved:
            targets.add(resolved)
            continue
        if alias.name in exports:
            export_target = _resolve(exports[alias.name], known)
            if export_target:
                targets.add(export_target)
            resolved_module = _resolve(module, known) if module else None
            if resolved_module:
                targets.add(resolved_module)
            continue
        if module:
            resolved = _resolve(module, known)
            if resolved:
                targets.add(resolved)
    return targets


@functools.lru_cache(maxsize=None)
def _module_edges(top_level_only: bool) -> dict[str, frozenset[str]]:
    modules = _all_modules()
    known = set(modules)
    lazy_exports = _all_lazy_exports()
    edges: dict[str, set[str]] = collections.defaultdict(set)
    for name, path in modules.items():
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        package = name if path.name == "__init__.py" else name.rsplit(".", 1)[0]
        for node, _in_function, _function_name in _walk_import_nodes(tree, top_level_only=top_level_only):
            for target in _import_targets(node, package, known, lazy_exports):
                if target != name:
                    edges[name].add(target)
        if name in lazy_exports:
            for target in lazy_exports[name].values():
                resolved = _resolve(target, known)
                if resolved and resolved != name:
                    edges[name].add(resolved)
        for call in _dynamic_calls(tree):
            if call["literal"]:
                resolved = _resolve(call["literal"], known)
                if resolved and resolved != name:
                    edges[name].add(resolved)
    return {name: frozenset(targets) for name, targets in edges.items()}


def _strong_components(edges: dict[str, set[str]]) -> list[list[str]]:
    index = 0
    stack: list[str] = []
    on_stack: set[str] = set()
    indices: dict[str, int] = {}
    low: dict[str, int] = {}
    components: list[list[str]] = []

    def strong(node: str) -> None:
        nonlocal index
        indices[node] = low[node] = index
        index += 1
        stack.append(node)
        on_stack.add(node)
        for target in edges.get(node, ()):
            if target not in indices:
                strong(target)
                low[node] = min(low[node], low[target])
            elif target in on_stack:
                low[node] = min(low[node], indices[target])
        if low[node] == indices[node]:
            component = []
            while True:
                item = stack.pop()
                on_stack.discard(item)
                component.append(item)
                if item == node:
                    break
            if len(component) > 1:
                components.append(sorted(component))

    for node in sorted(edges):
        if node not in indices:
            strong(node)
    return components


def _import_closure(statement: str) -> set[str]:
    code = (
        "import json, sys\n"
        f"{statement}\n"
        "print(json.dumps(sorted(m for m in sys.modules if m.startswith('nyxuri'))))\n"
    )
    result = subprocess.run(
        [sys.executable, "-c", code],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return set(json.loads(result.stdout))


def _matching(modules: set[str], prefixes: set[str]) -> set[str]:
    return {
        module
        for module in modules
        if any(module == prefix or module.startswith(prefix + ".") for prefix in prefixes)
    }


def _function_local_cross_imports() -> tuple[dict[str, int], dict[str, set[str]]]:
    modules = _all_modules()
    known = set(modules)
    lazy_exports = _all_lazy_exports()
    counts: dict[str, int] = collections.Counter()
    targets: dict[str, set[str]] = collections.defaultdict(set)
    for name, path in modules.items():
        if not name.startswith("nyxuri."):
            continue
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        package = name if path.name == "__init__.py" else name.rsplit(".", 1)[0]
        for node, in_function, _function_name in _walk_import_nodes(tree, top_level_only=False):
            if not in_function:
                continue
            units = {
                _unit(target)
                for target in _import_targets(node, package, known, lazy_exports)
                if _unit(target) != _unit(name)
            }
            if units:
                counts[name] += 1
                targets[name].update(units)
    return dict(counts), dict(targets)


class TestPythonPackageArchitecture(unittest.TestCase):

    def test_top_level_import_graph_is_acyclic(self):
        edges = _module_edges(top_level_only=True)
        self.assertEqual(_strong_components(edges), [])

    def test_all_imports_graph_is_acyclic(self):
        edges = _module_edges(top_level_only=False)
        self.assertEqual(_strong_components(edges), [])

    def test_engine_never_imports_cli_or_tui(self):
        edges = _module_edges(top_level_only=False)
        offenders = []
        for source, targets in edges.items():
            if not source.startswith(("nyxuri.deploy", "nyxuri.state", "nyxuri.system")):
                continue
            for target in targets:
                if target.startswith(("nyxuri.cli", "nyxuri.tui")):
                    offenders.append((source, target))
        self.assertEqual(offenders, [])

    def test_ops_is_a_service_layer_without_cli_surface(self):
        path = NYXURI_DIR / "ops.py"
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        functions = {
            node.name
            for node in tree.body
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))
        }
        self.assertLessEqual(
            {
                "audit_report",
                "audit_lines",
                "shell_active",
                "shell_running",
                "shell_snapshot",
                "shell_status_lines",
                "shell_switch",
                "shell_restart",
                "missing_shell_packages",
                "install_shell_packages",
            },
            functions,
        )
        forbidden = {
            "exit_usage",
            "_print_audit",
            "_print_shell_status",
            "_cmd_doctor",
            "_cmd_shell",
            "_ensure_nyxuri_shell_deps_cli",
            "_install_shell_packages",
        }
        self.assertEqual(forbidden & functions, set())
        imports = set()
        bad_calls = []
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imports.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                imports.add(node.module.split(".")[0])
            elif isinstance(node, ast.Call):
                func = node.func
                if isinstance(func, ast.Name) and func.id == "print":
                    bad_calls.append("print")
                if (
                    isinstance(func, ast.Attribute)
                    and isinstance(func.value, ast.Name)
                    and func.value.id == "sys"
                    and func.attr in {"exit", "_exit"}
                ):
                    bad_calls.append("sys.exit")
        self.assertEqual(bad_calls, [])
        self.assertNotIn("argparse", imports)
        self.assertNotIn("sys", imports)

    def test_ops_never_imports_cli_tui_or_ask(self):
        edges = _module_edges(top_level_only=False)
        offenders = []
        for source, targets in edges.items():
            if not source.startswith("nyxuri.ops"):
                continue
            for target in targets:
                if target.startswith(("nyxuri.cli", "nyxuri.tui")) or target == "nyxuri.system.ask":
                    offenders.append((source, target))
        self.assertEqual(offenders, [])
        loaded = _import_closure("import nyxuri.ops")
        self.assertEqual(_matching(loaded, {"nyxuri.cli", "nyxuri.tui"}), set())

    def test_cli_owns_shell_and_doctor_handlers(self):
        path = NYXURI_DIR / "cli.py"
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        functions = {
            node.name
            for node in tree.body
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))
        }
        self.assertLessEqual(
            {
                "exit_usage",
                "_print_audit",
                "_print_shell_status",
                "_cmd_doctor",
                "_cmd_shell",
                "_ensure_nyxuri_shell_deps_cli",
            },
            functions,
        )

    def test_shared_ops_renderers_are_the_only_audit_and_shell_formatters(self):
        def ops_calls(path: Path, function: str) -> set[str]:
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            body = next(
                node
                for node in tree.body
                if isinstance(node, ast.FunctionDef) and node.name == function
            )
            return {
                node.func.attr
                for node in ast.walk(body)
                if isinstance(node, ast.Call)
                and isinstance(node.func, ast.Attribute)
                and isinstance(node.func.value, ast.Name)
                and node.func.value.id == "ops"
            }

        self.assertIn("audit_lines", ops_calls(NYXURI_DIR / "cli.py", "_print_audit"))
        self.assertIn("shell_status_lines", ops_calls(NYXURI_DIR / "cli.py", "_print_shell_status"))
        tui_ops = NYXURI_DIR / "tui" / "flows" / "ops.py"
        tui_tree = ast.parse(tui_ops.read_text(encoding="utf-8"), filename=str(tui_ops))
        tui_functions = {
            node.name for node in tui_tree.body if isinstance(node, ast.FunctionDef)
        }
        self.assertNotIn("_print_audit_report", tui_functions)
        self.assertNotIn("_render_shell_status", tui_functions)
        self.assertIn("audit_lines", ops_calls(tui_ops, "_doctor_task"))
        self.assertIn("shell_status_lines", ops_calls(tui_ops, "_shell_status_task"))

    def test_tui_never_references_cli_or_handlers(self):
        edges = _module_edges(top_level_only=False)
        offenders = []
        for source, targets in edges.items():
            if not source.startswith("nyxuri.tui"):
                continue
            for target in targets:
                if target.startswith("nyxuri.cli"):
                    offenders.append((source, target))
        self.assertEqual(offenders, [])
        forbidden = {
            "_cmd_shell",
            "_cmd_doctor",
            "_ensure_nyxuri_shell_deps_cli",
            "_print_audit",
            "_print_shell_status",
            "_install_shell_packages",
            "exit_usage",
        }
        references = []
        for name, path in _all_modules().items():
            if not name.startswith("nyxuri.tui"):
                continue
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            for node in ast.walk(tree):
                if isinstance(node, ast.Name) and node.id in forbidden:
                    references.append((name, node.id))
                elif isinstance(node, ast.Attribute) and node.attr in forbidden:
                    references.append((name, node.attr))
                elif isinstance(node, ast.alias) and node.name in forbidden:
                    references.append((name, node.name))
                elif isinstance(node, ast.Constant) and isinstance(node.value, str) and node.value in forbidden:
                    references.append((name, node.value))
        self.assertEqual(references, [])
        self.assertIn("nyxuri.ops", edges.get("nyxuri.tui.flows.ops", ()))
        self.assertIn("nyxuri.ops", edges.get("nyxuri.tui.flows.install", ()))

    def test_host_never_imports_ops_tui_cli(self):
        edges = _module_edges(top_level_only=False)
        offenders = []
        for source, targets in edges.items():
            if not source.startswith("nyxuri.host"):
                continue
            for target in targets:
                if target.startswith(("nyxuri.ops", "nyxuri.tui", "nyxuri.cli")):
                    offenders.append((source, target))
        self.assertEqual(offenders, [])

    def test_lower_layers_never_import_host_or_upper(self):
        edges = _module_edges(top_level_only=False)
        offenders = []
        for source, targets in edges.items():
            if not source.startswith(("nyxuri.deploy", "nyxuri.state", "nyxuri.system")):
                continue
            for target in targets:
                if target.startswith(("nyxuri.host", "nyxuri.ops", "nyxuri.tui", "nyxuri.cli")):
                    offenders.append((source, target))
        self.assertEqual(offenders, [])

    def test_package_dependency_graph_matches_allowed_matrix(self):
        modules = _all_modules()
        edges = _module_edges(top_level_only=False)
        internal_units = {_unit(name) for name in modules if name.startswith("nyxuri")}
        self.assertLessEqual(internal_units, set(_ALLOWED_PACKAGE_EDGES))
        violations = []
        reverse_imports = []
        for source, targets in edges.items():
            if not source.startswith("nyxuri"):
                continue
            source_unit = _unit(source)
            for target in targets:
                if not target.startswith("nyxuri"):
                    reverse_imports.append((source, target))
                    continue
                target_unit = _unit(target)
                if target_unit == source_unit:
                    continue
                if target_unit not in _ALLOWED_PACKAGE_EDGES.get(source_unit, set()):
                    violations.append((source, target))
        self.assertEqual(violations, [])
        self.assertEqual(reverse_imports, [])

    def test_package_lazy_exports_are_explicit_and_bounded(self):
        exports = _all_lazy_exports()
        self.assertEqual(exports["nyxuri.state"], {})
        self.assertTrue(exports["nyxuri.deploy"])
        self.assertTrue(exports["nyxuri.host"])
        edges = _module_edges(top_level_only=True)
        for module, table in exports.items():
            for target in table.values():
                resolved = _resolve(target, set(_all_modules()))
                self.assertIsNotNone(resolved, f"{module} exports missing module {target}")
                self.assertNotEqual(resolved, module)
                self.assertIn(resolved, edges.get(module, frozenset()))

    def test_dynamic_imports_are_explicit_and_accounted(self):
        known = set(_all_modules())
        edges = _module_edges(top_level_only=True)
        exports = _all_lazy_exports()
        for name, path in _all_modules().items():
            if not name.startswith("nyxuri"):
                continue
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            for call in _dynamic_calls(tree):
                if call["literal"]:
                    resolved = _resolve(call["literal"], known)
                    if resolved:
                        self.assertIn(resolved, edges.get(name, frozenset()), f"{name}: {call}")
                    continue
                self.assertEqual(call["kind"], "import_module", f"{name}: {call}")
                self.assertEqual(call["function"], "__getattr__", f"{name}: {call}")
                self.assertFalse(call["fstring"], f"{name}: {call}")
                self.assertIn(name, exports, f"{name}: {call}")
            if name.startswith("nyxuri."):
                self.assertNotIn("__import__", [call["kind"] for call in _dynamic_calls(tree)], name)

    def test_function_local_import_ratchet(self):
        counts, targets = _function_local_cross_imports()
        unexpected = {
            source
            for source in targets
            if not source.startswith(("nyxuri.tui", "nyxuri.cli"))
            and source not in _LOCAL_IMPORT_ALLOWLIST
        }
        self.assertEqual(unexpected, set())
        for source, allowed in _LOCAL_IMPORT_ALLOWLIST.items():
            self.assertLessEqual(targets.get(source, set()), allowed, source)
        aggregated: dict[str, int] = collections.Counter()
        for source, count in counts.items():
            if source.startswith("nyxuri.tui"):
                unit = "nyxuri.tui"
            elif source.startswith("nyxuri.cli"):
                unit = "nyxuri.cli"
            else:
                unit = source
            aggregated[unit] += count
        for unit, budget in _LOCAL_IMPORT_BUDGETS.items():
            self.assertLessEqual(
                aggregated.get(unit, 0),
                budget,
                f"{unit} cross-package function-local imports: {aggregated.get(unit, 0)} > {budget}",
            )

    def test_deploy_manifest_import_closure_is_minimal(self):
        loaded = _import_closure("import nyxuri.deploy.manifest")
        forbidden = {
            "nyxuri.deploy.atomic",
            "nyxuri.deploy.catalog",
            "nyxuri.deploy.deploy",
            "nyxuri.deploy.forms",
            "nyxuri.deploy.templates",
            "nyxuri.host",
            "nyxuri.state",
            "nyxuri.system.ask",
            "nyxuri.system.compositors",
        }
        self.assertEqual(_matching(loaded, forbidden), set())

    def test_state_store_import_closure_is_minimal(self):
        loaded = _import_closure("import nyxuri.state.store")
        forbidden = {
            "nyxuri.deploy",
            "nyxuri.host",
            "nyxuri.system.ask",
            "nyxuri.system.compositors",
            "nyxuri.system.width",
        }
        self.assertEqual(_matching(loaded, forbidden), set())

    def test_package_inits_do_not_eagerly_import_submodules(self):
        known = set(_all_modules())
        for rel in ("deploy/__init__.py", "state/__init__.py", "host/__init__.py"):
            path = NYXURI_DIR / rel
            name = _module_name(path)
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            package = name
            eager = set()
            for node, in_function, _function_name in _walk_import_nodes(tree, top_level_only=True):
                if not in_function:
                    eager |= _import_targets(node, package, known, _all_lazy_exports())
            self.assertFalse({target for target in eager if target.startswith("nyxuri")}, rel)

    def test_manifest_does_not_import_catalog_and_roots_is_a_leaf(self):
        edges = _module_edges(top_level_only=False)
        self.assertNotIn("nyxuri.deploy.catalog", edges.get("nyxuri.deploy.manifest", ()))
        roots_edges = edges.get("nyxuri.deploy.roots", ())
        self.assertEqual(
            {target for target in roots_edges if target.startswith(("nyxuri.deploy", "nyxuri.state", "nyxuri.host", "nyxuri.tui", "nyxuri.cli"))},
            set(),
        )


class TestPythonEntropyRatchets(unittest.TestCase):
    """Permanent monotonic ratchets locking Pillars 2-4 across nyxuri/."""

    def _scan_nyxuri(self) -> tuple[list[str], list[str], list[str], list[str], list[str], list[str], list[str]]:
        untyped: list[str] = []
        globals_found: list[str] = []
        long_funcs: list[str] = []
        broad_excepts: list[str] = []
        ext_sub: list[str] = []
        ext_rm: list[str] = []
        ext_write: list[str] = []
        for path in sorted(NYXURI_DIR.rglob("*.py")):
            rel = path.relative_to(REPO_ROOT).as_posix()
            src = path.read_text(encoding="utf-8")
            tree = ast.parse(src, rel)
            lines = src.splitlines()
            for node in ast.walk(tree):
                if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    if node.returns is None:
                        untyped.append(f"{rel}:{node.lineno}:{node.name}")
                    for arg in list(node.args.posonlyargs) + list(node.args.args) + list(node.args.kwonlyargs):
                        if arg.arg not in ("self", "cls") and arg.annotation is None:
                            untyped.append(f"{rel}:{node.lineno}:{node.name}:{arg.arg}")
                    length = getattr(node, "end_lineno", node.lineno) - node.lineno + 1
                    if length > 80:
                        long_funcs.append(f"{rel}:{node.lineno}:{node.name}({length}L)")
                elif isinstance(node, ast.Global):
                    globals_found.append(f"{rel}:{node.lineno}")
                elif isinstance(node, ast.ExceptHandler):
                    if isinstance(node.type, ast.Name) and node.type.id == "Exception":
                        if "# boundary:" not in lines[node.lineno - 1]:
                            broad_excepts.append(f"{rel}:{node.lineno}:unmarked")
                        else:
                            broad_excepts.append(f"{rel}:{node.lineno}")
                elif isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
                    if (
                        node.func.attr == "run"
                        and isinstance(node.func.value, ast.Name)
                        and node.func.value.id == "subprocess"
                        and rel != "nyxuri/system/proc.py"
                    ):
                        ext_sub.append(f"{rel}:{node.lineno}")
                    elif node.func.attr in ("rmtree", "unlink") and rel not in ("nyxuri/system/fs.py", "nyxuri/deploy/atomic.py"):
                        ext_rm.append(f"{rel}:{node.lineno}")
                    elif node.func.attr in ("write_text", "write_bytes") and rel not in ("nyxuri/system/fs.py", "nyxuri/deploy/atomic.py"):
                        ext_write.append(f"{rel}:{node.lineno}")
        return untyped, globals_found, long_funcs, broad_excepts, ext_sub, ext_rm, ext_write

    def test_nyxuri_swiss_watch_ratchets(self):
        untyped, globals_found, long_funcs, broad_excepts, ext_sub, ext_rm, ext_write = self._scan_nyxuri()
        self.assertEqual(untyped, [], f"Untyped functions in nyxuri/: {untyped[:10]}")
        self.assertEqual(globals_found, [], f"global statements in nyxuri/: {globals_found}")
        self.assertEqual(long_funcs, [], f"Functions >80L in nyxuri/: {long_funcs}")
        self.assertEqual(ext_sub, [], f"Direct subprocess.run outside proc.py: {ext_sub}")
        self.assertEqual(ext_rm, [], f"Direct rmtree/unlink outside fs.py/atomic.py: {ext_rm}")
        self.assertEqual(ext_write, [], f"Direct write_text/write_bytes outside fs.py/atomic.py: {ext_write}")
        unmarked = [e for e in broad_excepts if e.endswith(":unmarked")]
        self.assertEqual(unmarked, [], f"Unmarked broad except Exception: {unmarked}")
        self.assertLessEqual(len(broad_excepts), 13, f"Broad except Exception grew: {broad_excepts}")


if __name__ == "__main__":
    unittest.main()
