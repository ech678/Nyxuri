"""Host orchestration layer — shell switching, themes, doctor, backups,
uninstall, and workflow orchestration.

Re-exports keep external imports shallow (§13). For test patching, address the
defining submodule directly (e.g. nyxuri.host.backup.backup_configs).
"""

import importlib

_EXPORTS = {
    "backup_configs": ("nyxuri.host.backup", "backup_configs"),
    "rollback_configs": ("nyxuri.host.backup", "rollback_configs"),
    "list_backups": ("nyxuri.host.backup", "list_backups"),
    "delete_backup": ("nyxuri.host.backup", "delete_backup"),
    "get_all_backups": ("nyxuri.host.backup", "get_all_backups"),
    "get_backup_base_dir": ("nyxuri.host.backup", "get_backup_base_dir"),
    "uninstall_nyxuri": ("nyxuri.host.uninstall", "uninstall_nyxuri"),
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
    "backup_configs", "rollback_configs", "list_backups", "delete_backup",
    "get_all_backups", "get_backup_base_dir", "uninstall_nyxuri",
]
