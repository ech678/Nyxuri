from typing import Any, List


def str_list(
    value: Any,
    *,
    allow_scalar: bool = False,
    allow_tuple: bool = True,
    strip: bool = False,
) -> List[str]:
    if isinstance(value, str):
        if not allow_scalar or value == "":
            return []
        return [value]
    if not isinstance(value, (list, tuple)) or (isinstance(value, tuple) and not allow_tuple):
        return []
    out: List[str] = []
    for item in value:
        if not isinstance(item, str):
            continue
        normalized = item.strip() if strip else item
        if normalized:
            out.append(normalized)
    return out
