#!/usr/bin/env python3
"""Out-of-process lossless PNG Lanczos thumbnail generator for Nyxuri Shell.

Prevents the long-lived QuickShell process from decoding huge wallpaper
originals (e.g. 10K WebP/PNG) into 100-200 MiB RGBA buffers just to paint
small picker cards. Desktop wallpaper surfaces keep reading the originals.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Callable

SUPPORTED_BACKENDS = ("vipsthumbnail", "magick", "ffmpeg")


def detect_backend(which: Callable[[str], str | None] = shutil.which) -> str | None:
    for name in SUPPORTED_BACKENDS:
        if which(name):
            return name
    return None


def cache_key(source_path: str, width: int, height: int) -> str:
    real = os.path.realpath(source_path)
    st = os.stat(real)
    payload = f"{real}:{st.st_mtime_ns}:{st.st_size}:{width}x{height}".encode("utf-8", errors="surrogateescape")
    return hashlib.sha256(payload).hexdigest()[:24]


def build_command(backend: str, source_path: str, output_path: str, width: int, height: int) -> list[str]:
    if backend == "vipsthumbnail":
        return ["vipsthumbnail", source_path, "--size", f"{width}x{height}", "-o", output_path]
    if backend == "magick":
        return [
            "magick",
            f"{source_path}[0]",
            "-auto-orient",
            "-filter",
            "Lanczos",
            "-thumbnail",
            f"{width}x{height}>",
            output_path,
        ]
    if backend == "ffmpeg":
        return [
            "ffmpeg",
            "-v",
            "error",
            "-y",
            "-i",
            source_path,
            "-frames:v",
            "1",
            "-vf",
            f"scale=w={width}:h={height}:force_original_aspect_ratio=decrease:flags=lanczos",
            output_path,
        ]
    raise ValueError(f"unsupported backend: {backend}")


def prune_cache(cache_dir: Path, max_files: int) -> int:
    if max_files <= 0 or not cache_dir.is_dir():
        return 0
    entries: list[tuple[float, Path]] = []
    for entry in cache_dir.iterdir():
        if entry.name.startswith(".") or entry.suffix.lower() != ".png" or not entry.is_file():
            continue
        try:
            entries.append((entry.stat().st_mtime, entry))
        except OSError:
            continue
    if len(entries) <= max_files:
        return 0
    entries.sort(key=lambda item: item[0])
    removed = 0
    for _, path in entries[: len(entries) - max_files]:
        try:
            path.unlink()
            removed += 1
        except OSError:
            continue
    return removed


def generate_one(
    source_path: str,
    cache_dir: Path,
    width: int,
    height: int,
    backend: str | None,
    runner: Callable[..., subprocess.CompletedProcess] = subprocess.run,
) -> str:
    if not source_path or not os.path.isfile(source_path):
        return ""
    try:
        key = cache_key(source_path, width, height)
    except OSError:
        return source_path

    target = cache_dir / f"{key}.png"
    try:
        if target.is_file() and target.stat().st_size > 0:
            return str(target)
    except OSError:
        pass

    if not backend:
        return source_path

    tmp = cache_dir / f".{key}.{os.getpid()}.tmp.png"
    cmd = build_command(backend, source_path, str(tmp), width, height)
    try:
        result = runner(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=20,
        )
        if result.returncode == 0 and tmp.is_file() and tmp.stat().st_size > 0:
            os.replace(tmp, target)
            return str(target)
    except (OSError, subprocess.SubprocessError):
        pass
    finally:
        try:
            if tmp.exists():
                tmp.unlink()
        except OSError:
            pass
    return source_path


def process_paths(
    paths: list[str],
    cache_dir: Path,
    width: int,
    height: int,
    max_files: int = 500,
    backend: str | None = None,
    which: Callable[[str], str | None] = shutil.which,
    runner: Callable[..., subprocess.CompletedProcess] = subprocess.run,
) -> dict[str, object]:
    cache_dir.mkdir(parents=True, exist_ok=True)
    chosen = backend if backend is not None else detect_backend(which)
    items: dict[str, str] = {}
    seen: set[str] = set()
    for raw in paths:
        src = str(raw or "")
        if not src or src in seen:
            continue
        seen.add(src)
        items[src] = generate_one(src, cache_dir, width, height, chosen, runner=runner)
    prune_cache(cache_dir, max_files)
    return {
        "backend": chosen or "none",
        "items": items,
    }


def _read_stdin_paths() -> list[str]:
    text = sys.stdin.read().strip()
    if not text:
        return []
    data = json.loads(text)
    if isinstance(data, list):
        return [str(item) for item in data if item]
    if isinstance(data, dict) and isinstance(data.get("paths"), list):
        return [str(item) for item in data["paths"] if item]
    raise ValueError("stdin JSON must be a list of paths or {\"paths\": [...]}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache-dir", required=True, help="Thumbnail cache directory")
    parser.add_argument("--width", type=int, default=480, help="Maximum thumbnail width")
    parser.add_argument("--height", type=int, default=320, help="Maximum thumbnail height")
    parser.add_argument("--max-files", type=int, default=500, help="Maximum cached PNG thumbnails to retain")
    parser.add_argument("--stdin-json", action="store_true", help="Read JSON array of image paths from stdin")
    parser.add_argument("paths", nargs="*", help="Image paths to thumbnail")
    args = parser.parse_args(argv)

    width = max(16, min(2048, args.width))
    height = max(16, min(2048, args.height))
    paths = list(args.paths)
    if args.stdin_json:
        try:
            paths.extend(_read_stdin_paths())
        except (ValueError, json.JSONDecodeError) as exc:
            print(json.dumps({"backend": "none", "items": {}, "error": str(exc)}))
            return 2

    payload = process_paths(
        paths,
        Path(args.cache_dir),
        width=width,
        height=height,
        max_files=max(0, args.max_files),
    )
    print(json.dumps(payload, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
