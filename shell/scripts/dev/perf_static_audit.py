#!/usr/bin/env python3
"""Static performance inventory for the Nyxuri shell.

Read-only source scan: it counts declared resources and flags likely hotspots
(always-running timers/processes, sub-second intervals, large files). It does
not start Quickshell and makes no runtime claim; real frame/CPU/RSS numbers are
the container benchmark's job (see llms-wiki/shell/performance-plan.md).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

EXCLUDED_DIRS = {"vendor", "references", "archive", "__pycache__"}
EFFECT_PATTERN = re.compile(r"ShaderEffect|MultiEffect|FastBlur|GaussianBlur|layer\.enabled")
TIMER_PATTERN = re.compile(r"\bTimer\s*\{")
PROCESS_PATTERN = re.compile(r"\bProcess\s*\{")
FILE_VIEW_PATTERN = re.compile(r"\bFileView\s*\{")
CONNECTION_PATTERN = re.compile(r"\bConnections\s*\{")
CANVAS_PATTERN = re.compile(r"\bCanvas\s*\{")
LOADER_PATTERN = re.compile(r"\bLoader\s*\{")
IMAGE_PATTERN = re.compile(r"\b(?:Image|IconImage|AnimatedImage)\s*\{")
PROPERTY_PATTERN = re.compile(r"\b(?:readonly\s+)?property\b")
INTERVAL_PATTERN = re.compile(r"\binterval:\s*([0-9]+)")
SINGLETON_PATTERN = re.compile(r"^\s*pragma\s+Singleton", re.MULTILINE)


def _is_shell_source(relative: Path) -> bool:
    if relative.suffix not in (".qml", ".js"):
        return False
    return not any(part in EXCLUDED_DIRS for part in relative.parts)


def scan_file(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8", errors="replace")
    return {
        "path": str(path),
        "lines": text.count("\n") + 1,
        "timers": len(TIMER_PATTERN.findall(text)),
        "processes": len(PROCESS_PATTERN.findall(text)),
        "fileViews": len(FILE_VIEW_PATTERN.findall(text)),
        "connections": len(CONNECTION_PATTERN.findall(text)),
        "canvases": len(CANVAS_PATTERN.findall(text)),
        "effects": len(EFFECT_PATTERN.findall(text)),
        "loaders": len(LOADER_PATTERN.findall(text)),
        "images": len(IMAGE_PATTERN.findall(text)),
        "propertyDeclarations": len(PROPERTY_PATTERN.findall(text)),
        "singleton": bool(SINGLETON_PATTERN.search(text)),
        "alwaysRunning": [
            {"line": text[: match.start()].count("\n") + 1, "source": text[match.start(): text.find("\n", match.start())].strip()}
            for match in re.finditer(r"running:\s*true\b", text)
        ],
        "lowIntervals": [
            {"line": text[: match.start()].count("\n") + 1, "interval": int(match.group(1))}
            for match in INTERVAL_PATTERN.finditer(text)
            if int(match.group(1)) < 1000
        ],
    }


def audit(root: Path) -> dict[str, Any]:
    files: list[dict[str, Any]] = []
    for path in sorted(root.rglob("*")):
        if not path.is_file() or not _is_shell_source(path.relative_to(root)):
            continue
        files.append(scan_file(path))

    totals = {
        "files": len(files),
        "lines": sum(item["lines"] for item in files),
        "timers": sum(item["timers"] for item in files),
        "processes": sum(item["processes"] for item in files),
        "fileViews": sum(item["fileViews"] for item in files),
        "connections": sum(item["connections"] for item in files),
        "canvases": sum(item["canvases"] for item in files),
        "effects": sum(item["effects"] for item in files),
        "loaders": sum(item["loaders"] for item in files),
        "images": sum(item["images"] for item in files),
        "propertyDeclarations": sum(item["propertyDeclarations"] for item in files),
        "singletons": sum(1 for item in files if item["singleton"]),
    }

    def score(item: dict[str, Any]) -> int:
        return (
            item["timers"]
            + item["processes"]
            + item["fileViews"]
            + item["loaders"]
            + item["canvases"] * 2
            + item["effects"] * 2
            + (item["lines"] // 200)
        )

    return {
        "schema": 1,
        "root": str(root),
        "evidence": "static-source",
        "runtime_claims": False,
        "notes": "Declarations only; instantiation, visibility and runtime cost require the container benchmark.",
        "totals": totals,
        "largest": sorted(files, key=lambda item: item["lines"], reverse=True)[:20],
        "hotspots": sorted(files, key=score, reverse=True)[:25],
        "alwaysRunning": [
            {"path": item["path"], "line": entry["line"], "source": entry["source"]}
            for item in files
            for entry in item["alwaysRunning"]
        ],
        "lowIntervals": [
            {"path": item["path"], "line": entry["line"], "interval": entry["interval"]}
            for item in files
            for entry in item["lowIntervals"]
        ],
    }


def render_markdown(report: dict[str, Any]) -> str:
    totals = report["totals"]
    lines = [
        "# Static shell performance inventory",
        "",
        "Source declarations only; no Quickshell launch and no runtime claim.",
        "",
        "## Totals",
        "",
        "| metric | count |",
        "| --- | ---: |",
    ]
    for key in ("files", "lines", "singletons", "timers", "processes", "fileViews", "connections", "loaders", "canvases", "effects", "images", "propertyDeclarations"):
        lines.append(f"| {key} | {totals[key]} |")
    lines += ["", "## Hotspots (declaration score)", "", "| file | lines | timers | processes | fileViews | effects | loaders |", "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for item in report["hotspots"]:
        lines.append(
            f"| {item['path']} | {item['lines']} | {item['timers']} | {item['processes']} | "
            f"{item['fileViews']} | {item['effects']} | {item['loaders']} |"
        )
    lines += ["", "## Always-running declarations", ""]
    for entry in report["alwaysRunning"]:
        lines.append(f"- `{entry['path']}:{entry['line']}` — {entry['source']}")
    lines += ["", "## Sub-second intervals", ""]
    for entry in report["lowIntervals"]:
        lines.append(f"- `{entry['path']}:{entry['line']}` — interval {entry['interval']} ms")
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default="shell", help="shell source root")
    parser.add_argument("--format", choices=("json", "md"), default="json")
    parser.add_argument("--output", help="write to this path instead of stdout")
    args = parser.parse_args(argv)

    root = Path(args.root)
    if not root.is_dir():
        print(f"shell root not found: {root}", file=sys.stderr)
        return 2
    report = audit(root)
    text = json.dumps(report, ensure_ascii=False, indent=2) if args.format == "json" else render_markdown(report)
    if args.output:
        Path(args.output).write_text(text, encoding="utf-8")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
