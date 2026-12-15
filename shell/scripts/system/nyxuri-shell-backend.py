#!/usr/bin/env python3
"""First-party shell backend for Nyxuri Shell.

The QML shell used to delegate sysmon/clipboard/file/tool queries to the
retired external ``key`` CLI (Paths.stableKey).  This script is the in-tree
replacement: it reads Linux /proc + sysfs directly, drives cliphist/wl-clipboard
and xdg-open, and emits the schemaVersion 1 JSON contracts the QML services
already validate.  It has no third-party Python dependencies.

Commands (kept compatible with the former key surface):
  sysmon stream --format jsonl --interval MS --modules cpu,memory,...
  sysmon system --format json
  clipboard list|config|inspect|restore|delete|clear ... --format json
  file status|search|open|reveal ... --format json
  tool status|catalog|<tool> ... --format json
"""

from __future__ import annotations

import argparse
import ast
import json
import math
import mimetypes
import os
import platform
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
import urllib.parse
from datetime import datetime, timezone
from typing import Any

SCHEMA_VERSION = 1


# --------------------------------------------------------------------------- #
# JSON / error helpers
# --------------------------------------------------------------------------- #

def emit(payload: dict[str, Any]) -> None:
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), flush=True)


def response(command: str, ok: bool, error: dict[str, str] | None = None, **fields: Any) -> dict[str, Any]:
    payload = {
        "schemaVersion": SCHEMA_VERSION,
        "command": command,
        "ok": ok,
        "error": error,
    }
    payload.update(fields)
    return payload


def failure(command: str, code: str, message: str) -> dict[str, Any]:
    return response(command, False, {"code": code, "message": message})


def read_text(path: str, default: str = "") -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return default


def read_stripped(path: str, default: str = "") -> str:
    return read_text(path, default).strip()


def which(name: str) -> str:
    return shutil.which(name) or ""


# --------------------------------------------------------------------------- #
# sysmon
# --------------------------------------------------------------------------- #

def _read_proc_stat() -> tuple[int, int]:
    line = read_text("/proc/stat").splitlines()[0] if read_text("/proc/stat") else ""
    if not line.startswith("cpu "):
        return 0, 0
    fields = [int(value) for value in line.split()[1:] if value.isdigit()]
    if len(fields) < 4:
        return 0, 0
    idle = fields[3] + (fields[4] if len(fields) > 4 else 0)
    total = sum(fields)
    return total, idle


def _read_meminfo() -> tuple[int, int]:
    total = available = 0
    for line in read_text("/proc/meminfo").splitlines():
        if line.startswith("MemTotal:"):
            total = int(line.split()[1]) * 1024
        elif line.startswith("MemAvailable:"):
            available = int(line.split()[1]) * 1024
    return total, max(0, total - available)


def _read_net_dev() -> tuple[int, int]:
    received = transmitted = 0
    for line in read_text("/proc/net/dev").splitlines()[2:]:
        if ":" not in line:
            continue
        name, values = line.split(":", 1)
        if name.strip() == "lo":
            continue
        fields = values.split()
        if len(fields) >= 9:
            received += int(fields[0])
            transmitted += int(fields[8])
    return received, transmitted


def _read_diskstats() -> dict[str, tuple[int, int]]:
    stats: dict[str, tuple[int, int]] = {}
    for line in read_text("/proc/diskstats").splitlines():
        fields = line.split()
        if len(fields) < 14:
            continue
        name = fields[2]
        sectors_read = int(fields[5])
        sectors_written = int(fields[9])
        stats[name] = (sectors_read * 512, sectors_written * 512)
    return stats


def _parent_disk(name: str) -> str:
    if re.fullmatch(r"nvme\d+n\d+p\d+", name):
        return name.rsplit("p", 1)[0]
    if re.fullmatch(r"mmcblk\d+p\d+", name):
        return name.rsplit("p", 1)[0]
    match = re.fullmatch(r"([a-z]+)\d+", name)
    return match.group(1) if match else name


def _mountpoints() -> list[tuple[str, str, str]]:
    virtual = {"proc", "sysfs", "devtmpfs", "devpts", "tmpfs", "cgroup2", "cgroup", "overlay",
               "squashfs", "ramfs", "securityfs", "debugfs", "tracefs", "pstore", "bpf",
               "autofs", "mqueue", "hugetlbfs", "fusectl", "configfs", "efivarfs", "binfmt_misc"}
    result: list[tuple[str, str, str]] = []
    seen: set[str] = set()
    for line in read_text("/proc/mounts").splitlines():
        fields = line.split()
        if len(fields) < 3:
            continue
        device, mountpoint, fstype = fields[0], fields[1], fields[2]
        if device in seen or not device.startswith("/dev/") or fstype in virtual:
            continue
        if not os.path.isdir(mountpoint):
            continue
        seen.add(device)
        result.append((device, mountpoint, fstype))
    return result


def _disk_snapshot(interval_seconds: float, diskstats_before: dict[str, tuple[int, int]]) -> list[dict[str, Any]]:
    stats_after = _read_diskstats()
    disks = []
    for device, mountpoint, fstype in _mountpoints():
        try:
            stat = os.statvfs(mountpoint)
        except OSError:
            continue
        total = stat.f_blocks * stat.f_frsize
        free = stat.f_bavail * stat.f_frsize
        if total <= 0:
            continue
        used = max(0, total - free)
        name = os.path.basename(device)
        key = name if name in stats_after else _parent_disk(name)
        read_rate = write_rate = 0
        if key in stats_after and key in diskstats_before and interval_seconds > 0:
            read_rate = max(0, stats_after[key][0] - diskstats_before[key][0]) / interval_seconds
            write_rate = max(0, stats_after[key][1] - diskstats_before[key][1]) / interval_seconds
        disks.append({
            "device": name,
            "mountPoint": mountpoint,
            "fileSystem": fstype,
            "totalBytes": total,
            "usedBytes": used,
            "availableBytes": free,
            "usagePercent": round(used / total * 100, 1),
            "readBytesPerSecond": round(read_rate),
            "writeBytesPerSecond": round(write_rate),
        })
    disks.sort(key=lambda item: (item["mountPoint"] != "/", item["mountPoint"]))
    return disks


def _gpu_snapshot() -> list[dict[str, Any]]:
    vendor_names = {"0x1002": "AMD", "0x8086": "Intel", "0x10de": "NVIDIA", "0x1af4": "Virtio"}
    gpus = []
    for card in sorted(os.path.dirname(path) for path in glob_paths("/sys/class/drm/card[0-9]*/device")):
        card_name = os.path.basename(card)
        vendor = read_stripped(os.path.join(card, "vendor"))
        device = read_stripped(os.path.join(card, "device"))
        vendor_name = vendor_names.get(vendor, "GPU")
        name = f"{vendor_name} {device}".strip()
        gpu = {"id": card_name, "name": name, "vendor": vendor, "device": device}
        busy = read_stripped(os.path.join(card, "gpu_busy_percent"))
        if busy.isdigit():
            gpu["utilizationPercent"] = int(busy)
        hwmons = glob_paths(os.path.join(card, "hwmon", "hwmon*"))
        for hwmon in hwmons:
            temp = read_stripped(os.path.join(hwmon, "temp1_input"))
            if temp.isdigit():
                gpu["temperatureCelsius"] = round(int(temp) / 1000, 1)
                break
        gpus.append(gpu)
    return gpus


def glob_paths(pattern: str) -> list[str]:
    import glob
    return glob.glob(pattern)


def _cpu_temperature() -> float | None:
    for hwmon in glob_paths("/sys/class/hwmon/hwmon*"):
        label = read_stripped(os.path.join(hwmon, "name"))
        if label not in ("coretemp", "k10temp", "zenpower", "cpu_thermal", "soc_thermal"):
            continue
        temp = read_stripped(os.path.join(hwmon, "temp1_input"))
        if temp.isdigit():
            return round(int(temp) / 1000, 1)
    return None


def _cpu_power() -> float | None:
    for path in glob_paths("/sys/class/hwmon/hwmon*/power1_input"):
        value = read_stripped(path)
        if value.isdigit():
            return round(int(value) / 1_000_000, 1)
    return None


def sysmon_stream(args: argparse.Namespace) -> int:
    try:
        interval_ms = int(args.interval or 1000)
    except (TypeError, ValueError):
        raise ValueError("interval must be an integer")
    interval_ms = max(100, min(60000, interval_ms))
    modules = {item.strip() for item in (args.modules or "cpu,memory").split(",") if item.strip()}
    sequence = 0
    previous_total, previous_idle = _read_proc_stat()
    previous_rx, previous_tx = _read_net_dev()
    previous_time = time.monotonic()
    previous_diskstats = _read_diskstats()
    stopped = False

    def stop(_signum: int, _frame: Any) -> None:
        nonlocal stopped
        stopped = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    while not stopped:
        cycle_started = time.monotonic()
        now_ms = int(time.time() * 1000)
        elapsed = max(0.001, cycle_started - previous_time)
        total, idle = _read_proc_stat()
        delta_total = total - previous_total
        delta_idle = max(0, idle - previous_idle)
        if delta_total <= 0:
            usage = 0.0
        else:
            usage = max(0.0, min(100.0, (1.0 - delta_idle / delta_total) * 100.0))
        previous_total, previous_idle = total, idle

        rx, tx = _read_net_dev()
        rx_rate = max(0, (rx - previous_rx) / elapsed)
        tx_rate = max(0, (tx - previous_tx) / elapsed)
        previous_rx, previous_tx = rx, tx

        snapshot: dict[str, Any] = {
            "schemaVersion": SCHEMA_VERSION,
            "timestampMs": now_ms,
            "sequence": sequence,
            "intervalMs": interval_ms,
            "errors": [],
        }
        if "cpu" in modules:
            cpu = {"usagePercent": round(usage, 1)}
            temp = _cpu_temperature()
            if temp is not None:
                cpu["packageTemperatureCelsius"] = temp
                cpu["temperatureCelsius"] = temp
            power = _cpu_power()
            if power is not None:
                cpu["powerWatts"] = power
            snapshot["cpu"] = cpu
        if "memory" in modules:
            total_mem, used_mem = _read_meminfo()
            if total_mem > 0:
                snapshot["memory"] = {
                    "totalBytes": total_mem,
                    "usedBytes": used_mem,
                    "availableBytes": max(0, total_mem - used_mem),
                    "usagePercent": round(used_mem / total_mem * 100, 1),
                }
        if "network" in modules:
            snapshot["network"] = {
                "downloadBytesPerSecond": round(rx_rate),
                "uploadBytesPerSecond": round(tx_rate),
                "receivedBytes": rx,
                "transmittedBytes": tx,
            }
        if "disk" in modules:
            snapshot["disks"] = _disk_snapshot(elapsed, previous_diskstats)
            previous_diskstats = _read_diskstats()
        if "gpu" in modules:
            snapshot["gpus"] = _gpu_snapshot()

        try:
            emit(snapshot)
        except BrokenPipeError:
            return 0
        sequence += 1
        previous_time = cycle_started
        remaining = interval_ms / 1000.0 - (time.monotonic() - cycle_started)
        if remaining > 0:
            deadline = time.monotonic() + remaining
            while not stopped:
                chunk = min(0.1, deadline - time.monotonic())
                if chunk <= 0:
                    break
                time.sleep(chunk)
    return 0


def _chassis_name() -> str:
    mapping = {
        "3": "Desktop", "4": "Low Profile Desktop", "5": "Pizza Box", "6": "Mini Tower",
        "7": "Tower", "8": "Portable", "9": "Laptop", "10": "Notebook", "17": "Convertible",
        "30": "Tablet", "31": "Convertible", "32": "Detachable", "34": "Notebook",
    }
    value = read_stripped("/sys/class/dmi/id/chassis_type")
    return mapping.get(value, "Computer")


def _physical_cores() -> int:
    text = read_text("/proc/cpuinfo")
    cores = set()
    for line in text.splitlines():
        if line.startswith("core id"):
            cores.add(line.split(":", 1)[1].strip())
    if cores:
        return len(cores)
    match = re.search(r"^cpu cores\s*:\s*(\d+)", text, re.MULTILINE)
    if match:
        return int(match.group(1))
    return os.cpu_count() or 1


def sysmon_system(_args: argparse.Namespace) -> int:
    os_release: dict[str, str] = {}
    for line in read_text("/etc/os-release").splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            os_release[key] = value.strip().strip('"')
    boot_time_s = 0
    for line in read_text("/proc/stat").splitlines():
        if line.startswith("btime "):
            boot_time_s = int(line.split()[1])
            break
    cpu_model = ""
    for line in read_text("/proc/cpuinfo").splitlines():
        key = line.split(":", 1)[0].strip().lower()
        if key in ("model name", "hardware") and ":" in line:
            cpu_model = line.split(":", 1)[1].strip()
            break
    system = {
        "systemUser": os.environ.get("USER") or os.environ.get("LOGNAME") or "user",
        "hostName": socket.gethostname(),
        "wmName": os.environ.get("XDG_CURRENT_DESKTOP") or os.environ.get("XDG_SESSION_DESKTOP")
        or "unknown",
        "shellName": "Nyxuri Shell",
        "kernel": os.uname().release,
        "architecture": platform.machine(),
        "chassis": _chassis_name(),
        "vendor": read_stripped("/sys/class/dmi/id/sys_vendor"),
        "productName": read_stripped("/sys/class/dmi/id/product_name"),
        "boardName": read_stripped("/sys/class/dmi/id/board_name"),
        "biosVersion": read_stripped("/sys/class/dmi/id/bios_version"),
        "cpuModelName": cpu_model,
        "physicalCoreCount": _physical_cores(),
        "logicalCpuCount": os.cpu_count() or 1,
        "bootTimeMs": boot_time_s * 1000,
        "osAgeText": "",
        "distroId": os_release.get("ID", "linux"),
        "osName": os_release.get("PRETTY_NAME") or os_release.get("NAME") or "Linux",
    }
    emit({"schemaVersion": SCHEMA_VERSION, "system": system})
    return 0


# --------------------------------------------------------------------------- #
# clipboard
# --------------------------------------------------------------------------- #

def _clipboard_dependencies() -> dict[str, bool]:
    return {
        "cliphist": bool(which("cliphist")),
        "wlCopy": bool(which("wl-copy")),
        "wlPaste": bool(which("wl-paste")),
    }


def _clipboard_capabilities(deps: dict[str, bool]) -> dict[str, bool]:
    ready = deps["cliphist"] and deps["wlCopy"] and deps["wlPaste"]
    return {
        "inspect": ready,
        "preview": ready,
        "mimeRestore": ready,
        "mimeAwareStore": ready,
    }


def _clipboard_state_path() -> str:
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "nyxuri", "clipboard.json")


def _clipboard_limit() -> int:
    path = _clipboard_state_path()
    try:
        with open(path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
            if not isinstance(data, dict):
                raise ValueError("clipboard state is not an object")
            value = int(data.get("maxItems", 250))
    except (OSError, ValueError, TypeError, AttributeError):
        value = 250
    return value if 50 <= value <= 750 and value % 50 == 0 else 250


def _save_clipboard_limit(value: int) -> None:
    path = _clipboard_state_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".clipboard.", suffix=".tmp")
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump({"maxItems": value}, handle)
        os.replace(temporary, path)
    except Exception:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise


def _clipboard_cache_dir() -> str:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    path = os.path.join(base, "nyxuri", "clipboard")
    os.makedirs(path, exist_ok=True)
    return path


def _image_info(data: bytes) -> tuple[str, int, int, str] | None:
    if data.startswith(b"\x89PNG\r\n\x1a\n") and len(data) >= 24:
        width, height = struct.unpack(">II", data[16:24])
        return "image/png", width, height, "png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg", 0, 0, "jpg"
    if (data.startswith(b"GIF87a") or data.startswith(b"GIF89a")) and len(data) >= 10:
        width, height = struct.unpack("<HH", data[6:10])
        return "image/gif", width, height, "gif"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return "image/webp", 0, 0, "webp"
    if data.startswith(b"BM") and len(data) >= 26:
        width, height = struct.unpack("<ii", data[18:26])
        return "image/bmp", abs(width), abs(height), "bmp"
    return None


def _clipboard_entry(identifier: str, preview: str, decode_bytes: bytes) -> dict[str, Any]:
    byte_size = len(decode_bytes)
    entry: dict[str, Any] = {
        "id": identifier,
        "payloadKind": "binary",
        "preview": preview,
        "searchText": preview,
        "textSubtype": "",
        "mimeType": "application/octet-stream",
        "byteSize": byte_size,
        "width": 0,
        "height": 0,
        "fileCount": 0,
        "files": [],
        "multiline": False,
        "lineCount": 0,
        "restorable": True,
        "icon": "data_object",
    }
    image = _image_info(decode_bytes)
    if image:
        mime, width, height, extension = image
        cache = _clipboard_cache_dir()
        if re.fullmatch(r"[A-Za-z0-9._-]+", identifier) and ".." not in identifier:
            preview_path = os.path.join(cache, f"{identifier}.{extension}")
            try:
                with open(preview_path, "wb") as handle:
                    handle.write(decode_bytes)
                entry["previewUrl"] = "file://" + urllib.parse.quote(preview_path)
            except OSError:
                pass
        entry.update({
            "payloadKind": "image",
            "mimeType": mime,
            "width": width,
            "height": height,
            "preview": f"Image {width}×{height}" if width and height else "Image",
            "searchText": mime,
            "icon": "image",
        })
        return entry
    try:
        text = decode_bytes.decode("utf-8")
    except UnicodeDecodeError:
        return entry
    stripped = text.lstrip()
    if stripped.startswith("<") and re.match(r"<[A-Za-z!/]", stripped):
        entry.update({"textSubtype": "html", "mimeType": "text/html", "icon": "html"})
    else:
        entry.update({"textSubtype": "plain", "mimeType": "text/plain", "icon": "notes"})
    lines = text.splitlines()
    entry.update({
        "payloadKind": "text",
        "preview": text[:400],
        "searchText": text[:4000],
        "lineCount": len(lines),
        "multiline": len(lines) > 1,
    })
    candidate_paths = []
    for line in lines[:16]:
        value = line.strip()
        if value.startswith("file://"):
            value = value[len("file://"):]
        if value.startswith("/") and os.path.exists(value):
            candidate_paths.append(value)
    if candidate_paths:
        files = []
        for path in candidate_paths:
            mime, _ = mimetypes.guess_type(path)
            files.append({
                "name": os.path.basename(path),
                "path": path,
                "directory": os.path.isdir(path),
                "mimeType": mime or "application/octet-stream",
            })
        entry.update({
            "payloadKind": "file-list" if len(files) > 1 else "file",
            "fileCount": len(files),
            "files": files,
            "preview": ", ".join(os.path.basename(path) for path in candidate_paths)[:400],
            "icon": "folder" if any(item["directory"] for item in files) else "description",
        })
    return entry


def _cliphist_lines() -> list[tuple[str, str]]:
    cliphist = which("cliphist")
    if not cliphist:
        return []
    try:
        result = subprocess.run([cliphist, "list"], capture_output=True, text=True, errors="replace", timeout=5)
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return []
    lines = []
    for line in result.stdout.splitlines():
        if "\t" not in line:
            continue
        identifier, preview = line.split("\t", 1)
        lines.append((identifier.strip(), preview))
    return lines


def _cliphist_decode(identifier: str) -> tuple[bool, bytes]:
    cliphist = which("cliphist")
    if not cliphist:
        return False, b""
    try:
        result = subprocess.run([cliphist, "decode", identifier], capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return False, b""
    return (True, result.stdout) if result.returncode == 0 else (False, b"")


def clipboard_list(args: argparse.Namespace) -> int:
    deps = _clipboard_dependencies()
    capabilities = _clipboard_capabilities(deps)
    try:
        limit = int(args.limit or _clipboard_limit())
    except (TypeError, ValueError):
        raise ValueError("limit must be an integer")
    limit = max(1, min(750, limit))
    if not deps["cliphist"]:
        emit(response("clipboard.list", True, None, available=False, canList=False, canRestore=False,
                      watcherRunning=False, dependencies=deps, capabilities={key: False for key in capabilities},
                      entries=[]))
        return 0
    entries = []
    for identifier, preview in _cliphist_lines()[:limit]:
        _ok, payload = _cliphist_decode(identifier)
        entries.append(_clipboard_entry(identifier, preview, payload))
    emit(response("clipboard.list", True, None, available=True, canList=True, canRestore=deps["wlCopy"],
                  watcherRunning=True, dependencies=deps, capabilities=capabilities, entries=entries))
    return 0


def clipboard_config(args: argparse.Namespace) -> int:
    if args.max_items is not None:
        try:
            value = int(args.max_items)
        except ValueError:
            value = -1
        if value < 50 or value > 750 or value % 50 != 0:
            emit(failure("clipboard.config", "invalid_max_items", "max-items must be 50..750 and a multiple of 50"))
            return 1
        _save_clipboard_limit(value)
    deps = _clipboard_dependencies()
    emit(response("clipboard.config", True, None, maxItems=_clipboard_limit(),
                  dependencies=deps, capabilities=_clipboard_capabilities(deps)))
    return 0


def _clipboard_action(command: str, identifier: str) -> int:
    deps = _clipboard_dependencies()
    capabilities = _clipboard_capabilities(deps)
    if not deps["cliphist"] or not deps["wlCopy"]:
        emit(failure("clipboard." + command, "clipboard_unavailable", "cliphist and wl-copy are required"))
        return 1
    cliphist = which("cliphist")
    if command == "restore":
        ok, data = _cliphist_decode(identifier)
        if not ok:
            emit(failure("clipboard.restore", "cliphist_decode_failed", "Unable to decode clipboard entry"))
            return 1
        try:
            copy = subprocess.run([which("wl-copy"), "--"], input=data, capture_output=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            emit(failure("clipboard.restore", "cliphist_restore_failed", "wl-copy failed"))
            return 1
        if copy.returncode != 0:
            emit(failure("clipboard.restore", "cliphist_restore_failed", "wl-copy failed"))
            return 1
    elif command == "delete":
        lines = [line for line in _cliphist_lines() if line[0] == identifier]
        if not lines:
            emit(failure("clipboard.delete", "cliphist_entry_missing", "Clipboard entry not found"))
            return 1
        try:
            deleted = subprocess.run([cliphist, "delete"], input=f"{lines[0][0]}\t{lines[0][1]}", text=True, capture_output=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            emit(failure("clipboard.delete", "cliphist_delete_failed", "cliphist delete failed"))
            return 1
        if deleted.returncode != 0:
            emit(failure("clipboard.delete", "cliphist_delete_failed", "cliphist delete failed"))
            return 1
    elif command == "clear":
        try:
            wiped = subprocess.run([cliphist, "wipe"], capture_output=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            emit(failure("clipboard.clear", "cliphist_clear_failed", "cliphist clear failed"))
            return 1
        if wiped.returncode != 0:
            emit(failure("clipboard.clear", "cliphist_clear_failed", "cliphist clear failed"))
            return 1
    else:
        emit(failure("clipboard." + command, "unsupported_action", "Unsupported clipboard action"))
        return 1
    emit(response("clipboard." + command, True, None, id=identifier, dependencies=deps,
                  capabilities=capabilities))
    return 0


def clipboard_inspect(args: argparse.Namespace) -> int:
    deps = _clipboard_dependencies()
    if not deps["cliphist"]:
        emit(failure("clipboard.inspect", "clipboard_unavailable", "cliphist is required"))
        return 1
    lines = [line for line in _cliphist_lines() if line[0] == str(args.id)]
    if not lines:
        emit(failure("clipboard.inspect", "cliphist_entry_missing", "Clipboard entry not found"))
        return 1
    _ok, payload = _cliphist_decode(lines[0][0])
    entry = _clipboard_entry(lines[0][0], lines[0][1], payload)
    entry.update({
        "schemaVersion": SCHEMA_VERSION,
        "command": "clipboard.inspect",
        "ok": True,
        "error": None,
        "id": lines[0][0],
        "dependencies": deps,
        "capabilities": _clipboard_capabilities(deps),
    })
    emit(entry)
    return 0


# --------------------------------------------------------------------------- #
# file
# --------------------------------------------------------------------------- #

def _entry(path: str) -> dict[str, Any]:
    stat = os.lstat(path)
    is_link = os.path.islink(path)
    is_dir = os.path.isdir(path) and not is_link
    mime, _ = mimetypes.guess_type(path)
    parent = os.path.dirname(path) or "/"
    extension = os.path.splitext(path)[1].lstrip(".").lower()
    kind = "directory" if is_dir else ("symlink" if is_link else "file")
    icon = "folder" if is_dir else "insert_drive_file"
    if extension in ("png", "jpg", "jpeg", "gif", "webp", "svg") and not is_dir:
        icon = "image"
    elif extension in ("mp4", "mkv", "webm", "mov") and not is_dir:
        icon = "movie"
    elif extension in ("mp3", "flac", "wav", "ogg", "m4a") and not is_dir:
        icon = "music_note"
    return {
        "name": os.path.basename(path),
        "path": path,
        "parentPath": parent,
        "parentName": os.path.basename(parent) or "/",
        "kind": kind,
        "mimeType": mime or ("inode/directory" if is_dir else "application/octet-stream"),
        "extension": extension,
        "size": None if is_dir else stat.st_size,
        "modifiedTime": int(stat.st_mtime * 1000),
        "isDirectory": is_dir,
        "isSymlink": is_link,
        "isExecutable": bool(stat.st_mode & 0o111),
        "icon": icon,
    }


def _search_roots() -> list[str]:
    home = os.path.expanduser("~")
    roots = [home]
    for name in ("Desktop", "Documents", "Downloads", "Pictures", "Music", "Videos"):
        path = os.path.join(home, name)
        if os.path.isdir(path):
            roots.append(path)
    return roots


def file_status(_args: argparse.Namespace) -> int:
    emit(response("file.status", True, None, canSearch=True,
                  capabilities={"search": True, "open": True, "reveal": True},
                  dependencies={"opener": bool(which("xdg-open"))}))
    return 0


def file_search(args: argparse.Namespace) -> int:
    query = " ".join(args.query).strip()
    if query.startswith("--"):
        query = query[2:].strip()
    try:
        limit = int(args.limit or 50)
    except (TypeError, ValueError):
        raise ValueError("limit must be an integer")
    limit = max(1, min(1000, limit))
    if not query:
        emit(response("file.search", True, None, query=query, entries=[], complete=True, limited=False))
        return 0
    entries: list[dict[str, Any]] = []
    needle = query.casefold()
    fd = which("fd") or which("fdfind")
    if fd:
        command = [fd, "--hidden", "--color", "never", "--absolute-path", "--max-results", str(limit + 1),
                   "--fixed-strings", "--", query, *_search_roots()]
        try:
            result = subprocess.run(command, capture_output=True, text=True, timeout=8)
            paths = [line for line in result.stdout.splitlines() if line.strip()]
        except (OSError, subprocess.SubprocessError):
            paths = []
    else:
        paths = []
        for root in _search_roots():
            for dirpath, dirnames, filenames in os.walk(root):
                dirnames[:] = [name for name in dirnames if name not in (".git", "node_modules", "__pycache__")]
                for name in dirnames + filenames:
                    path = os.path.join(dirpath, name)
                    if needle in path.casefold():
                        paths.append(path)
                        if len(paths) >= limit + 1:
                            break
                if len(paths) >= limit + 1:
                    break
            if len(paths) >= limit + 1:
                break
    limited = len(paths) > limit
    seen = set()
    for path in paths:
        if len(entries) >= limit:
            break
        if path in seen or not os.path.lexists(path):
            continue
        seen.add(path)
        try:
            entries.append(_entry(path))
        except OSError:
            continue
    emit(response("file.search", True, None, query=query, entries=entries,
                  complete=not limited, limited=limited))
    return 0


def file_action(args: argparse.Namespace) -> int:
    action = args.action
    path = args.path
    if action not in ("open", "reveal"):
        emit(failure("file." + action, "unsupported_action", "Unsupported file action"))
        return 1
    file_exists = os.path.lexists(path)
    if not file_exists:
        emit(failure("file." + action, "file_not_found", "Path does not exist"))
        return 1
    opener = which("xdg-open")
    if not opener:
        emit(failure("file." + action, "dependency_missing", "xdg-open is unavailable"))
        return 1
    target = path if action == "open" else (path if os.path.isdir(path) else os.path.dirname(path))
    try:
        subprocess.Popen([opener, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    except OSError:
        emit(failure("file." + action, "file_action_failed", "Unable to launch the file opener"))
        return 1
    emit(response("file." + action, True, None, path=path, fileExists=True,
                  mode="open" if action == "open" else ("directory" if os.path.isdir(path) else "reveal")))
    return 0


# --------------------------------------------------------------------------- #
# tool
# --------------------------------------------------------------------------- #

def _safe_calc(expression: str) -> float:
    if len(expression) > 256:
        raise ValueError("expression too long")
    allowed_nodes = (ast.Expression, ast.BinOp, ast.UnaryOp, ast.Constant, ast.Add, ast.Sub,
                     ast.Mult, ast.Div, ast.FloorDiv, ast.Mod, ast.Pow, ast.USub, ast.UAdd)
    tree = ast.parse(expression, mode="eval")

    def visit(node: ast.AST) -> float:
        if not isinstance(node, allowed_nodes):
            raise ValueError("unsupported expression")
        if isinstance(node, ast.Expression):
            return visit(node.body)
        if isinstance(node, ast.Constant):
            if isinstance(node.value, bool) or not isinstance(node.value, (int, float)):
                raise ValueError("unsupported constant")
            return float(node.value)
        if isinstance(node, ast.UnaryOp):
            value = visit(node.operand)
            return -value if isinstance(node.op, ast.USub) else value
        if isinstance(node, ast.BinOp):
            left, right = visit(node.left), visit(node.right)
            if isinstance(node.op, ast.Add):
                return left + right
            if isinstance(node.op, ast.Sub):
                return left - right
            if isinstance(node.op, ast.Mult):
                return left * right
            if isinstance(node.op, ast.Div):
                if right == 0:
                    raise ValueError("division by zero")
                return left / right
            if isinstance(node.op, ast.FloorDiv):
                if right == 0:
                    raise ValueError("division by zero")
                return left // right
            if isinstance(node.op, ast.Mod):
                if right == 0:
                    raise ValueError("division by zero")
                return left % right
            if isinstance(node.op, ast.Pow):
                if abs(right) > 1000 or abs(left) > 1_000_000:
                    raise ValueError("exponent too large")
                result = left ** right
                if isinstance(result, complex) or not math.isfinite(result):
                    raise ValueError("non-finite result")
                return result
        raise ValueError("unsupported expression")

    return visit(tree)


def tool_command(args: argparse.Namespace) -> int:
    action = args.action
    if action == "status":
        emit(response("tool.status", True, None,
                      capabilities={"calculator": True, "currency": False, "time": False}))
        return 0
    if action == "catalog":
        emit(response("tool.catalog", True, None, tool=args.tool or "", candidates=[]))
        return 0
    expression = args.expression or ""
    if action == "calculator":
        if not expression.strip():
            emit(response("tool.calculator", True, None, state="empty", answer="", error=None))
            return 0
        try:
            value = _safe_calc(expression)
            if not math.isfinite(value):
                raise ValueError("non-finite result")
            answer = str(int(value)) if value.is_integer() else f"{value:g}"
            emit(response("tool.calculator", True, None, state="valid", answer=answer,
                          expression=expression))
            return 0
        except (SyntaxError, ValueError, ZeroDivisionError, OverflowError, TypeError):
            emit(response("tool.calculator", False, {"code": "invalid_expression",
                                                     "message": "Enter a supported expression"},
                          state="error", answer="", expression=expression))
            return 1
    emit(response("tool." + action, False, {"code": "dependency_missing",
                                            "message": "This tool is unavailable"},
                  state="unavailable", answer=""))
    return 1


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="nyxuri-shell-backend", add_help=True)
    sub = parser.add_subparsers(dest="command", required=True)

    sysmon = sub.add_parser("sysmon")
    sysmon_sub = sysmon.add_subparsers(dest="sysmon_command", required=True)
    stream = sysmon_sub.add_parser("stream")
    stream.add_argument("--format", default="jsonl")
    stream.add_argument("--interval", default="1000")
    stream.add_argument("--modules", default="cpu,memory")
    stream.set_defaults(func=sysmon_stream)
    system = sysmon_sub.add_parser("system")
    system.add_argument("--format", default="json")
    system.set_defaults(func=sysmon_system)

    clipboard = sub.add_parser("clipboard")
    clipboard_sub = clipboard.add_subparsers(dest="clipboard_command", required=True)
    for name, func in (("list", clipboard_list), ("config", clipboard_config)):
        item = clipboard_sub.add_parser(name)
        item.add_argument("--format", default="json")
        item.add_argument("--limit", default="")
        item.add_argument("--max-items", default=None)
        item.set_defaults(func=func)
    inspect = clipboard_sub.add_parser("inspect")
    inspect.add_argument("id")
    inspect.add_argument("--format", default="json")
    inspect.set_defaults(func=clipboard_inspect)
    for name in ("restore", "delete", "clear"):
        item = clipboard_sub.add_parser(name)
        item.add_argument("id", nargs="?")
        item.add_argument("--format", default="json")
        item.set_defaults(func=lambda args, name=name: _clipboard_action(name, args.id or ""))

    file_parser = sub.add_parser("file")
    file_sub = file_parser.add_subparsers(dest="file_command", required=True)
    status = file_sub.add_parser("status")
    status.add_argument("--format", default="json")
    status.set_defaults(func=file_status)
    search = file_sub.add_parser("search")
    search.add_argument("--format", default="json")
    search.add_argument("--limit", default="50")
    search.add_argument("query", nargs=argparse.REMAINDER)
    search.set_defaults(func=file_search)
    action = file_sub.add_parser("action")
    action.add_argument("action")
    action.add_argument("path")
    action.add_argument("--format", default="json")
    action.set_defaults(func=file_action)
    for name in ("open", "reveal"):
        item = file_sub.add_parser(name)
        item.add_argument("path")
        item.add_argument("--format", default="json")
        item.set_defaults(func=lambda args, name=name: file_action(argparse.Namespace(
            action=name, path=args.path, format=args.format)))

    tool = sub.add_parser("tool")
    tool.add_argument("action")
    tool.add_argument("tool", nargs="?")
    tool.add_argument("--expression", default="")
    tool.add_argument("--fold", default="-1")
    tool.set_defaults(func=tool_command)

    args = parser.parse_args(argv)
    command_name = ".".join(part for part in (
        args.command,
        getattr(args, "sysmon_command", None),
        getattr(args, "clipboard_command", None),
        getattr(args, "file_command", None),
        getattr(args, "action", None),
    ) if part)
    try:
        if args.command == "sysmon" and args.sysmon_command == "stream":
            return args.func(args)
        if args.command == "sysmon":
            return args.func(args)
        if args.command == "clipboard":
            return args.func(args)
        if args.command == "file":
            return args.func(args)
        return tool_command(args)
    except (ValueError, TypeError, OverflowError, IndexError, OSError) as error:
        emit(failure(command_name, "invalid_arguments", str(error)))
        return 1


if __name__ == "__main__":
    sys.exit(main())
