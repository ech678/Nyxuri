from __future__ import annotations

from pathlib import Path

CLIPBOARD_SERVICE_MODULES = (
    "input/ClipboardProbe.js",
    "input/ClipboardHistory.js",
    "input/ClipboardActions.js",
    "input/ClipboardProcesses.qml",
)

CLIPBOARD_WINDOW_MODULES = (
    "components/ClipboardHeaderBar.qml",
    "components/ClipboardCategoryBar.qml",
    "components/ClipboardEntryList.qml",
    "components/ClipboardEmptyState.qml",
    "components/ClipboardQuickPreview.qml",
    "components/ClipboardActionMenu.qml",
    "components/ClipboardActionToast.qml",
    "components/ClipboardUndoSnackbar.qml",
)


def read_clipboard_service(path: str) -> str:
    qml_path = Path(path)
    parts = []
    for relative in CLIPBOARD_SERVICE_MODULES:
        module_path = qml_path.parent / relative
        if module_path.exists():
            parts.append(module_path.read_text(encoding="utf-8"))
    parts.append(qml_path.read_text(encoding="utf-8"))
    return "\n".join(parts)


def read_clipboard_window(path: str) -> str:
    qml_path = Path(path)
    parts = []
    for relative in CLIPBOARD_WINDOW_MODULES:
        module_path = qml_path.parent / relative
        if module_path.exists():
            parts.append(module_path.read_text(encoding="utf-8"))
    parts.append(qml_path.read_text(encoding="utf-8"))
    return "\n".join(parts)
