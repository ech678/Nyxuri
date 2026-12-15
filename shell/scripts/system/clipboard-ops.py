#!/usr/bin/env python3
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time


def which(name):
    return shutil.which(name) or ""


def private_dir(path):
    try:
        info = os.lstat(path)
    except FileNotFoundError:
        try:
            os.makedirs(path, mode=0o700, exist_ok=True)
            os.chmod(path, 0o700)
            return True
        except OSError:
            return False
    except OSError:
        return False
    if stat.S_ISLNK(info.st_mode) or not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
        return False
    try:
        if stat.S_IMODE(info.st_mode) & 0o077:
            os.chmod(path, 0o700)
    except OSError:
        return False
    return True


def valid_entry_id(entry_id):
    return bool(re.fullmatch(r"[A-Za-z0-9._-]+", entry_id or "")) and ".." not in entry_id


def probe(state_dir, cache_dir, paste_script):
    os.makedirs(state_dir, exist_ok=True)
    os.makedirs(cache_dir, mode=0o700, exist_ok=True)
    cutoff = time.time() - 3 * 86400
    for name in os.listdir(cache_dir):
        path = os.path.join(cache_dir, name)
        try:
            if os.path.isfile(path) and os.path.getmtime(path) < cutoff:
                os.unlink(path)
        except OSError:
            pass
    tools = {}
    for key, binary in (
        ("cliphist", "cliphist"),
        ("wlCopy", "wl-copy"),
        ("wlPaste", "wl-paste"),
        ("setpriv", "setpriv"),
    ):
        tools[key] = bool(which(binary))
    external = 0
    try:
        uid = os.getuid()
        pattern = re.compile(r"^(?:setpriv\s+.*)?(?:\S*/)?wl-paste\s+.*--watch.*clipboard-store\.sh")
        for entry in os.listdir("/proc"):
            if not entry.isdigit():
                continue
            try:
                stat = os.stat("/proc/" + entry)
                if stat.st_uid != uid:
                    continue
                raw = open("/proc/" + entry + "/cmdline", "rb").read()
                args = " ".join(part.decode("utf-8", "replace") for part in raw.split(b"\0") if part)
                if pattern.match(args):
                    external = 1
                    break
            except OSError:
                continue
    except OSError:
        pass
    lines = []
    for key, value in tools.items():
        lines.append(f"{key}={1 if value else 0}")
    lines.append(f"extWatcher={external}")
    paste_json = ""
    try:
        result = subprocess.run([sys.executable, paste_script, "--probe"], capture_output=True, text=True, timeout=5)
        if result.returncode == 0:
            paste_json = result.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        pass
    lines.append("pasteJson=" + paste_json)
    print("\n".join(lines))
    return 0


def backup_delete(undo_dir, entry_id, out_path):
    if not private_dir(undo_dir):
        return 1
    if os.path.dirname(os.path.abspath(out_path)) != os.path.abspath(undo_dir):
        return 1
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        result = subprocess.run([cliphist, "decode", entry_id], capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        return 1
    try:
        fd = os.open(out_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as handle:
            handle.write(result.stdout)
            os.fchmod(handle.fileno(), 0o600)
    except OSError:
        return 1
    return 0


def undo_delete(undo_dir, max_items, file_path):
    if not private_dir(undo_dir):
        return 1
    if os.path.dirname(os.path.abspath(file_path)) != os.path.abspath(undo_dir) or os.path.basename(file_path) != "last.bin":
        return 1
    try:
        max_items = int(max_items)
    except (TypeError, ValueError):
        return 1
    if max_items < 50 or max_items > 750 or max_items % 50 != 0:
        return 1
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        fd = os.open(file_path, os.O_RDONLY | os.O_NOFOLLOW)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            os.close(fd)
            return 1
        with os.fdopen(fd, "rb") as handle:
            data = handle.read()
    except OSError as error:
        print("unable to read clipboard undo file: " + str(error), file=sys.stderr)
        return 1
    if not data:
        try:
            os.unlink(file_path)
        except OSError:
            pass
        return 1
    try:
        result = subprocess.run([cliphist, "-max-items", str(max_items), "store"], input=data, capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        if result.stderr:
            print(result.stderr.decode("utf-8", "replace").strip(), file=sys.stderr)
        return 1
    try:
        os.unlink(file_path)
    except OSError:
        pass
    return 0


def clear_cache(cache_dir):
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        result = subprocess.run([cliphist, "wipe"], capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        return 1
    try:
        for name in os.listdir(cache_dir):
            path = os.path.join(cache_dir, name)
            try:
                if os.path.isdir(path) and not os.path.islink(path):
                    shutil.rmtree(path)
                else:
                    os.unlink(path)
            except OSError:
                pass
    except OSError:
        pass
    return 0


def inspect_image(cache_dir, entry_id, cache_path):
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    if not valid_entry_id(entry_id):
        return 1
    os.makedirs(cache_dir, mode=0o700, exist_ok=True)
    cache_root = os.path.realpath(cache_dir)
    target = os.path.realpath(cache_path)
    basename = os.path.basename(target)
    prefix = entry_id + "."
    if os.path.dirname(target) != cache_root or not basename.startswith(prefix):
        return 1
    if not re.fullmatch(r"[A-Za-z0-9]+", basename[len(prefix):]):
        return 1
    try:
        if os.path.getsize(cache_path) > 0:
            return 0
    except OSError:
        pass
    try:
        fd, temp_path = tempfile.mkstemp(prefix=entry_id + ".", suffix=".tmp", dir=cache_dir)
    except OSError:
        return 1
    try:
        with os.fdopen(fd, "wb") as handle:
            result = subprocess.run([cliphist, "decode", entry_id], stdout=handle, stderr=subprocess.DEVNULL, timeout=5)
        if result.returncode != 0 or os.path.getsize(temp_path) <= 0:
            try:
                os.unlink(temp_path)
            except OSError:
                pass
            return 1
        os.replace(temp_path, target)
    except (OSError, subprocess.SubprocessError):
        try:
            os.unlink(temp_path)
        except OSError:
            pass
        return 1
    return 0


def main(argv):
    if len(argv) < 2:
        return 2
    command = argv[1]
    if command == "probe" and len(argv) >= 5:
        return probe(argv[2], argv[3], argv[4])
    if command == "backup-delete" and len(argv) >= 5:
        return backup_delete(argv[2], argv[3], argv[4])
    if command == "undo-delete" and len(argv) >= 5:
        return undo_delete(argv[2], argv[3], argv[4])
    if command == "clear" and len(argv) >= 3:
        return clear_cache(argv[2])
    if command == "inspect-image" and len(argv) >= 5:
        return inspect_image(argv[2], argv[3], argv[4])
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
