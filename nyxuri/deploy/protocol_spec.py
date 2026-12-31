"""Single-source loader and JS emitter for Nyxuri plugin protocol spec."""

from __future__ import annotations

import argparse
import functools
import json
from pathlib import Path
from typing import Any

from nyxuri.system.fs import atomic_write_text

SPEC_PATH = Path(__file__).with_name("protocol_spec.json")
JS_SPEC_PATH = Path(__file__).resolve().parents[2] / "shell" / "services" / "plugins" / "ProtocolSpec.js"


@functools.lru_cache(maxsize=1)
def load_protocol_spec() -> dict[str, Any]:
    """Load and cache the canonical plugin protocol specification."""
    with SPEC_PATH.open("r", encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ValueError("protocol_spec.json root must be an object")
    return data


def render_js_spec(spec: dict[str, Any] | None = None) -> str:
    """Render shell/services/plugins/ProtocolSpec.js from the canonical JSON spec."""
    payload = load_protocol_spec() if spec is None else spec
    body = json.dumps(payload, indent=2, ensure_ascii=False)
    return (
        ".pragma library\n\n"
        "// GENERATED FROM nyxuri/deploy/protocol_spec.json — do not edit by hand.\n"
        "// Regenerate with: python3 -m nyxuri.deploy.protocol_spec --sync\n\n"
        f"var SPEC = {body};\n"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Sync or check generated ProtocolSpec.js")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--sync", action="store_true", help="Write shell/services/plugins/ProtocolSpec.js")
    group.add_argument("--check", action="store_true", help="Verify shell/services/plugins/ProtocolSpec.js matches spec")
    args = parser.parse_args(argv)

    rendered = render_js_spec()
    if args.sync:
        atomic_write_text(JS_SPEC_PATH, rendered)
        return 0
    if not JS_SPEC_PATH.is_file() or JS_SPEC_PATH.read_text(encoding="utf-8") != rendered:
        raise SystemExit("ProtocolSpec.js is out of sync with nyxuri/deploy/protocol_spec.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
