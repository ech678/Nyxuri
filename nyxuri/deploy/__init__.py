"""Deploy subpackage — atomic swap, manifest, templates, forms, and the
deploy orchestrator.

Re-exports keep external imports shallow (§13). For test patching, address the
defining submodule directly (e.g. nyxuri.deploy.atomic.atomic_replace_item).
"""

import importlib

_EXPORTS = {
    "atomic_replace_item": ("nyxuri.deploy.atomic", "atomic_replace_item"),
    "ModuleManifest": ("nyxuri.deploy.manifest", "ModuleManifest"),
    "load_manifest": ("nyxuri.deploy.manifest", "load_manifest"),
    "load_manifest_for": ("nyxuri.deploy.manifest", "load_manifest_for"),
    "discover_manifest_apps": ("nyxuri.deploy.manifest", "discover_manifest_apps"),
    "discover_deployable_apps": ("nyxuri.deploy.manifest", "discover_deployable_apps"),
    "discover_optional_apps": ("nyxuri.deploy.manifest", "discover_optional_apps"),
    "clear_manifest_cache": ("nyxuri.deploy.manifest", "clear_manifest_cache"),
    "InvalidActiveFormError": ("nyxuri.deploy.forms", "InvalidActiveFormError"),
    "read_active_form": ("nyxuri.deploy.forms", "read_active_form"),
    "write_active_form": ("nyxuri.deploy.forms", "write_active_form"),
    "resolve_form_src": ("nyxuri.deploy.forms", "resolve_form_src"),
    "config_item_dest": ("nyxuri.deploy.deploy", "config_item_dest"),
    "config_item_src": ("nyxuri.deploy.deploy", "config_item_src"),
    "discover_config_items": ("nyxuri.deploy.deploy", "discover_config_items"),
    "clear_config_items_cache": ("nyxuri.deploy.deploy", "clear_config_items_cache"),
    "render_completion_screen": ("nyxuri.deploy.deploy", "render_completion_screen"),
    "deploy_selected_configs": ("nyxuri.deploy.deploy", "deploy_selected_configs"),
    "run_user_hooks": ("nyxuri.deploy.deploy", "run_user_hooks"),
}


def __getattr__(name: str) -> object:
    target = _EXPORTS.get(name)
    if target is None:
        raise AttributeError(f"module {__name__!r} has no attribute {name!r}")
    module = importlib.import_module(target[0])
    value = getattr(module, target[1])
    globals()[name] = value
    return value


def __dir__() -> list[str]:
    return sorted(set(globals()) | set(_EXPORTS))

__all__ = [
    "atomic_replace_item", "discover_config_items", "deploy_selected_configs",
    "render_completion_screen",
    "run_user_hooks",
    "read_active_form", "write_active_form", "InvalidActiveFormError", "resolve_form_src",
    "load_manifest", "load_manifest_for", "discover_manifest_apps",
    "discover_deployable_apps", "discover_optional_apps", "clear_manifest_cache",
    "clear_config_items_cache", "ModuleManifest",
]
