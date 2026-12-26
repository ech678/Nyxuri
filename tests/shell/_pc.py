
from __future__ import annotations

from pathlib import Path

PERSONALIZATION_MODULES = (
    "personalization/PersonalizationOptions.js",
    "personalization/PersonalizationBarNormalize.js",
    "personalization/PersonalizationBarStore.js",
    "personalization/PersonalizationBarLanes.js",
    "personalization/PersonalizationBarCodec.js",
    "personalization/PersonalizationBar.js",
    "personalization/PersonalizationBarStyle.js",
    "personalization/PersonalizationLifecycle.js",
)


def read_personalization(path: str) -> str:
    qml_path = Path(path)
    parts = []
    for relative in PERSONALIZATION_MODULES:
        module_path = qml_path.parent / relative
        if module_path.exists():
            parts.append(module_path.read_text(encoding="utf-8"))
    parts.append(qml_path.read_text(encoding="utf-8"))
    return "\n".join(parts)


def is_personalization_path(path) -> bool:
    return Path(str(path)).name == "PersonalizationConfig.qml"
