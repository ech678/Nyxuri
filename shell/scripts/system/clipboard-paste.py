#!/usr/bin/env python3
"""Send a Wayland paste shortcut via zwp_virtual_keyboard_v1 (with wtype/ydotool fallback).

Design follows references/dux-shell (pastekey.go + keymap.go) and references/noctalia
(virtual_keyboard_service.cpp): reuse the seat's own XKB keymap so evdev scancodes match
both native Wayland and XWayland clients, with a minimal US PC105 fallback keymap when
no seat keyboard keymap is offered.
"""

from __future__ import annotations

import argparse
import array
import json
import mmap
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
from typing import Dict, List, Optional, Tuple

FORMAT_XKB_V1 = 1
EVDEV_OFFSET = 8

KEY_STATE_RELEASED = 0
KEY_STATE_PRESSED = 1

SHIFT_MOD_MASK = 1 << 0
CTRL_MOD_MASK = 1 << 2

PC105_CODES = {
    "Control_L": 29,
    "Shift_L": 42,
    "v": 47,
    "Insert": 110,
}

# Minimal US PC105 fallback keymap (used only if seat exposes no wl_keyboard keymap)
MINIMAL_US_KEYMAP = """xkb_keymap {
xkb_keycodes "evdev+aliases(qwerty)" {
\tminimum = 8;
\tmaximum = 255;
\t<LCTL> = 37;
\t<LFSH> = 50;
\t<AB04> = 55;
\t<INS>  = 118;
};
xkb_types "complete" {
\tvirtual_modifiers NumLock;
\ttype "ONE_LEVEL" { modifiers = none; map[none] = Level1; level_name[Level1] = "Any"; };
\ttype "TWO_LEVEL" { modifiers = Shift; map[Shift] = Level2; level_name[Level1] = "Base"; level_name[Level2] = "Shift"; };
\ttype "ALPHABETIC" { modifiers = Shift+Lock; map[Shift] = Level2; map[Lock] = Level2; level_name[Level1] = "Base"; level_name[Level2] = "Caps"; };
};
xkb_compatibility "complete" {
\tvirtual_modifiers NumLock;
\tinterpret Any+AnyOf(all) { action = SetMods(modifiers=modMapMods,clearLocks); };
};
xkb_symbols "pc+us" {
\tkey <LCTL> { [ Control_L ] };
\tkey <LFSH> { [ Shift_L ] };
\tkey <AB04> { [ v, V ] };
\tkey <INS>  { [ Insert ] };
\tmodifier_map Control { <LCTL> };
\tmodifier_map Shift { <LFSH> };
};
};
"""

_KEYCODE_DEF_RE = re.compile(r"<([A-Za-z0-9+_-]+)>\s*=\s*(\d+)")
_KEY_SYMBOLS_RE = re.compile(r"key\s*<([A-Za-z0-9+_-]+)>\s*\{([^}]*)\}")
_GROUP_INDEX_RE = re.compile(r"\w+\[\d+\]\s*=")
_SYMBOL_LIST_RE = re.compile(r"\[([^\]]*)\]")


def _canonical_keysym(sym: str) -> str:
    s = sym.strip()
    if s.startswith("0x") or s.startswith("0X"):
        try:
            code = int(s, 16)
        except ValueError:
            return s
        if ord("a") <= code <= ord("z") or ord("A") <= code <= ord("Z") or ord("0") <= code <= ord("9"):
            return chr(code)
        if code == 0xFF63:
            return "Insert"
        if code == 0xFFE1:
            return "Shift_L"
        if code == 0xFFE3:
            return "Control_L"
    return s


def parse_xkb_keycodes(keymap_text: str) -> Dict[str, int]:
    """Parse XKB keymap text into a keysym -> evdev scancode mapping."""
    xkb_codes: Dict[str, int] = {}
    for match in _KEYCODE_DEF_RE.finditer(keymap_text):
        xkb_codes[match.group(1)] = int(match.group(2))

    code_by_sym: Dict[str, int] = {}
    for match in _KEY_SYMBOLS_RE.finditer(keymap_text):
        tag = match.group(1)
        xkb_code = xkb_codes.get(tag)
        if xkb_code is None or xkb_code < EVDEV_OFFSET:
            continue
        evdev_code = xkb_code - EVDEV_OFFSET
        cleaned_body = _GROUP_INDEX_RE.sub("", match.group(2))
        groups = _SYMBOL_LIST_RE.findall(cleaned_body)
        for grp in groups:
            first_sym = grp.split(",")[0]
            sym = _canonical_keysym(first_sym)
            if sym and sym not in code_by_sym:
                code_by_sym[sym] = evdev_code

    # Fallback tag lookups when layout uses non-Latin primary group without ASCII alias
    if "v" not in code_by_sym and "V" in code_by_sym:
        code_by_sym["v"] = code_by_sym["V"]
    if "v" not in code_by_sym and "AB04" in xkb_codes and xkb_codes["AB04"] >= EVDEV_OFFSET:
        code_by_sym["v"] = xkb_codes["AB04"] - EVDEV_OFFSET
    if "Control_L" not in code_by_sym and "LCTL" in xkb_codes and xkb_codes["LCTL"] >= EVDEV_OFFSET:
        code_by_sym["Control_L"] = xkb_codes["LCTL"] - EVDEV_OFFSET
    if "Shift_L" not in code_by_sym and "LFSH" in xkb_codes and xkb_codes["LFSH"] >= EVDEV_OFFSET:
        code_by_sym["Shift_L"] = xkb_codes["LFSH"] - EVDEV_OFFSET
    if "Insert" not in code_by_sym and "INS" in xkb_codes and xkb_codes["INS"] >= EVDEV_OFFSET:
        code_by_sym["Insert"] = xkb_codes["INS"] - EVDEV_OFFSET

    return code_by_sym


def _pack_string(value: str) -> bytes:
    raw = value.encode("utf-8") + b"\x00"
    pad = (-len(raw)) & 3
    return struct.pack("<I", len(raw)) + raw + (b"\x00" * pad)


def _unpack_string(body: bytes, offset: int = 0) -> Tuple[str, int]:
    slen = struct.unpack_from("<I", body, offset)[0]
    start = offset + 4
    text = body[start : start + max(0, slen - 1)].decode("utf-8", "replace")
    next_offset = start + ((slen + 3) & ~3)
    return text, next_offset


def _wayland_socket_path() -> Optional[str]:
    disp = os.environ.get("WAYLAND_DISPLAY", "").strip()
    if not disp:
        return None
    if os.path.isabs(disp):
        return disp if os.path.exists(disp) else None
    xdg = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if not xdg:
        return None
    path = os.path.join(xdg, disp)
    return path if os.path.exists(path) else None


class _WaylandClient:
    def __init__(self, path: str) -> None:
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(2.0)
        self.sock.connect(path)
        self._next_id = 2
        self._buf = bytearray()
        self._fds: List[int] = []
        self.registry_id = self.alloc_id()
        self.globals: Dict[str, Tuple[int, int]] = {}
        self.seat_caps: Optional[int] = None
        self.keymap_event: Optional[Tuple[int, int, int]] = None
        self.error_msg: Optional[str] = None
        self.keyboard_id = 0

    def alloc_id(self) -> int:
        obj_id = self._next_id
        self._next_id += 1
        return obj_id

    def send(self, obj_id: int, opcode: int, payload: bytes = b"", fds: Optional[List[int]] = None) -> None:
        size = 8 + len(payload)
        msg = struct.pack("<II", obj_id, (size << 16) | opcode) + payload
        if fds:
            cmsg = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", fds))]
            sent = self.sock.sendmsg([msg], cmsg)
            if sent != len(msg):
                raise RuntimeError("short sendmsg on Wayland socket")
        else:
            self.sock.sendall(msg)

    def _recv_more(self) -> bool:
        chunk, ancdata, _flags, _addr = self.sock.recvmsg(4096, socket.CMSG_SPACE(64))
        if not chunk:
            return False
        self._buf.extend(chunk)
        for cmsg_level, cmsg_type, cmsg_data in ancdata:
            if cmsg_level == socket.SOL_SOCKET and cmsg_type == socket.SCM_RIGHTS:
                arr = array.array("i")
                arr.frombytes(cmsg_data[: len(cmsg_data) - (len(cmsg_data) % arr.itemsize)])
                self._fds.extend(arr)
        return True

    def roundtrip(self, seat_id: int = 0) -> None:
        cb_id = self.alloc_id()
        self.send(1, 0, struct.pack("<I", cb_id))  # wl_display.sync
        while True:
            while len(self._buf) >= 8:
                obj_id, size_op = struct.unpack_from("<II", self._buf, 0)
                size = size_op >> 16
                opcode = size_op & 0xFFFF
                if size < 8 or len(self._buf) < size:
                    break
                body = bytes(self._buf[8:size])
                del self._buf[:size]
                self._dispatch(obj_id, opcode, body, seat_id)
                if obj_id == cb_id and opcode == 0:
                    return
                if self.error_msg:
                    raise RuntimeError(self.error_msg)
            if not self._recv_more():
                raise RuntimeError("Wayland compositor closed connection")

    def _dispatch(self, obj_id: int, opcode: int, body: bytes, seat_id: int) -> None:
        if obj_id == 1 and opcode == 0:  # wl_display.error
            target, code = struct.unpack_from("<II", body, 0)
            msg, _ = _unpack_string(body, 8)
            self.error_msg = f"Wayland protocol error on object {target} (code {code}): {msg}"
        elif obj_id == self.registry_id and opcode == 0:  # wl_registry.global
            name = struct.unpack_from("<I", body, 0)[0]
            iface, off = _unpack_string(body, 4)
            version = struct.unpack_from("<I", body, off)[0]
            if iface not in self.globals:
                self.globals[iface] = (name, version)
        elif seat_id and obj_id == seat_id and opcode == 0:  # wl_seat.capabilities
            self.seat_caps = struct.unpack_from("<I", body, 0)[0]
        elif self.keyboard_id and obj_id == self.keyboard_id and opcode == 0:  # wl_keyboard.keymap
            fmt, size = struct.unpack_from("<II", body, 0)
            fd = self._fds.pop(0) if self._fds else -1
            if self.keymap_event is not None:
                if fd >= 0:
                    os.close(fd)
            else:
                self.keymap_event = (fmt, fd, size)

    def close(self) -> None:
        for fd in self._fds:
            try:
                os.close(fd)
            except OSError:
                pass
        self._fds.clear()
        if self.keymap_event is not None and self.keymap_event[1] >= 0:
            try:
                os.close(self.keymap_event[1])
            except OSError:
                pass
            self.keymap_event = None
        try:
            self.sock.close()
        except OSError:
            pass


def _create_keymap_fd(raw_bytes: bytes) -> int:
    if hasattr(os, "memfd_create"):
        fd = os.memfd_create("nyxuri-vk-keymap")
    else:
        tmp = tempfile.TemporaryFile()
        fd = os.dup(tmp.fileno())
        tmp.close()
    try:
        view = memoryview(raw_bytes)
        while view:
            written = os.write(fd, view)
            if written <= 0:
                raise OSError("short write")
            view = view[written:]
        os.lseek(fd, 0, os.SEEK_SET)
        return fd
    except Exception:
        os.close(fd)
        raise


def _probe_virtual_keyboard() -> bool:
    sock_path = _wayland_socket_path()
    if not sock_path:
        return False
    client = None
    try:
        client = _WaylandClient(sock_path)
        client.send(1, 1, struct.pack("<I", client.registry_id))  # get_registry
        client.roundtrip()
        return "wl_seat" in client.globals and "zwp_virtual_keyboard_manager_v1" in client.globals
    except Exception:
        return False
    finally:
        if client is not None:
            client.close()


def _send_virtual_keyboard_paste(shortcut: str) -> None:
    sock_path = _wayland_socket_path()
    if not sock_path:
        raise RuntimeError("WAYLAND_DISPLAY is unavailable")

    client = _WaylandClient(sock_path)
    upload_fd = -1
    vk_id = 0
    try:
        client.send(1, 1, struct.pack("<I", client.registry_id))
        client.roundtrip()

        if "wl_seat" not in client.globals:
            raise RuntimeError("wl_seat global missing")
        if "zwp_virtual_keyboard_manager_v1" not in client.globals:
            raise RuntimeError("zwp_virtual_keyboard_manager_v1 global missing")

        seat_name, seat_ver = client.globals["wl_seat"]
        seat_id = client.alloc_id()
        client.send(
            client.registry_id,
            0,
            struct.pack("<I", seat_name) + _pack_string("wl_seat") + struct.pack("<II", min(seat_ver, 7), seat_id),
        )

        mgr_name, mgr_ver = client.globals["zwp_virtual_keyboard_manager_v1"]
        mgr_id = client.alloc_id()
        client.send(
            client.registry_id,
            0,
            struct.pack("<I", mgr_name)
            + _pack_string("zwp_virtual_keyboard_manager_v1")
            + struct.pack("<II", min(mgr_ver, 1), mgr_id),
        )

        client.roundtrip(seat_id=seat_id)

        keycodes = dict(PC105_CODES)
        keymap_bytes = MINIMAL_US_KEYMAP.encode("utf-8") + b"\x00"

        # Reuse the seat's XKB keymap if keyboard capability is advertised
        if client.seat_caps is None or (client.seat_caps & 2):
            client.keyboard_id = client.alloc_id()
            client.send(seat_id, 1, struct.pack("<I", client.keyboard_id))  # wl_seat.get_keyboard
            client.roundtrip(seat_id=seat_id)
            if client.keymap_event is not None:
                fmt, seat_fd, size = client.keymap_event
                if fmt == FORMAT_XKB_V1 and seat_fd >= 0 and size > 0:
                    with mmap.mmap(seat_fd, size, mmap.MAP_PRIVATE, mmap.PROT_READ) as mm:
                        raw = bytes(mm[:size])
                    text = raw.rstrip(b"\x00").decode("utf-8", "replace")
                    parsed = parse_xkb_keycodes(text)
                    if parsed:
                        keycodes.update(parsed)
                        keymap_bytes = raw
                if seat_fd >= 0:
                    os.close(seat_fd)
                client.keymap_event = None
            client.send(client.keyboard_id, 0)  # wl_keyboard.release

        vk_id = client.alloc_id()
        client.send(mgr_id, 0, struct.pack("<II", seat_id, vk_id))  # create_virtual_keyboard

        upload_fd = _create_keymap_fd(keymap_bytes)
        client.send(vk_id, 0, struct.pack("<II", FORMAT_XKB_V1, len(keymap_bytes)), fds=[upload_fd])
        os.close(upload_fd)
        upload_fd = -1

        base_t = int(time.monotonic() * 1000) & 0xFFFFFFFF
        step = 0

        def next_ts() -> int:
            nonlocal step
            step += 1
            return (base_t + step) & 0xFFFFFFFF

        held: List[int] = []
        mods = 0
        if shortcut == "ctrl_v":
            mods = CTRL_MOD_MASK
            mod_keys = [keycodes["Control_L"]]
            target_key = keycodes["v"]
        elif shortcut == "ctrl_shift_v":
            mods = CTRL_MOD_MASK | SHIFT_MOD_MASK
            mod_keys = [keycodes["Control_L"], keycodes["Shift_L"]]
            target_key = keycodes["v"]
        elif shortcut == "shift_insert":
            mods = SHIFT_MOD_MASK
            mod_keys = [keycodes["Shift_L"]]
            target_key = keycodes["Insert"]
        else:
            raise ValueError(f"Unsupported shortcut: {shortcut}")

        try:
            for k in mod_keys:
                client.send(vk_id, 1, struct.pack("<III", next_ts(), k, KEY_STATE_PRESSED))
                held.append(k)
            client.send(vk_id, 2, struct.pack("<IIII", mods, 0, 0, 0))
            client.send(vk_id, 1, struct.pack("<III", next_ts(), target_key, KEY_STATE_PRESSED))
            held.append(target_key)
        finally:
            for k in reversed(held):
                client.send(vk_id, 1, struct.pack("<III", next_ts(), k, KEY_STATE_RELEASED))
            client.send(vk_id, 2, struct.pack("<IIII", 0, 0, 0, 0))
            client.roundtrip()
            if vk_id:
                client.send(vk_id, 3)  # destroy
                client.roundtrip()
    finally:
        if upload_fd >= 0:
            try:
                os.close(upload_fd)
            except OSError:
                pass
        client.close()


def _send_wtype_paste(shortcut: str) -> None:
    if shortcut == "ctrl_v":
        cmd = ["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"]
    elif shortcut == "ctrl_shift_v":
        cmd = ["wtype", "-M", "ctrl", "-M", "shift", "-k", "v", "-m", "shift", "-m", "ctrl"]
    elif shortcut == "shift_insert":
        cmd = ["wtype", "-M", "shift", "-k", "Insert", "-m", "shift"]
    else:
        raise ValueError(f"Unsupported shortcut: {shortcut}")
    res = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=2)
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or f"wtype exited {res.returncode}")


def _send_ydotool_paste(shortcut: str) -> None:
    if shortcut == "ctrl_v":
        seq = ["29:1", "47:1", "47:0", "29:0"]
    elif shortcut == "ctrl_shift_v":
        seq = ["29:1", "42:1", "47:1", "47:0", "42:0", "29:0"]
    elif shortcut == "shift_insert":
        seq = ["42:1", "110:1", "110:0", "42:0"]
    else:
        raise ValueError(f"Unsupported shortcut: {shortcut}")
    res = subprocess.run(["ydotool", "key", "-d", "1", *seq], capture_output=True, text=True, check=False, timeout=2)
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or f"ydotool exited {res.returncode}")


def probe_capabilities() -> dict:
    vk = _probe_virtual_keyboard()
    wtype_ok = shutil.which("wtype") is not None
    ydotool_ok = shutil.which("ydotool") is not None
    backend = "virtual-keyboard" if vk else ("wtype" if wtype_ok else ("ydotool" if ydotool_ok else "none"))
    return {
        "supported": vk or wtype_ok or ydotool_ok,
        "backend": backend,
        "tools": {
            "virtualKeyboard": vk,
            "wtype": wtype_ok,
            "ydotool": ydotool_ok,
        },
    }


def send_paste(shortcut: str) -> str:
    errors: List[str] = []
    if _wayland_socket_path():
        try:
            _send_virtual_keyboard_paste(shortcut)
            return "virtual-keyboard"
        except Exception as exc:
            errors.append(f"virtual-keyboard: {exc}")
    if shutil.which("wtype") is not None:
        try:
            _send_wtype_paste(shortcut)
            return "wtype"
        except Exception as exc:
            errors.append(f"wtype: {exc}")
    if shutil.which("ydotool") is not None:
        try:
            _send_ydotool_paste(shortcut)
            return "ydotool"
        except Exception as exc:
            errors.append(f"ydotool: {exc}")
    raise RuntimeError("; ".join(errors) if errors else "no Wayland virtual keyboard or paste tool available")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Send Wayland paste shortcut")
    parser.add_argument("--probe", action="store_true", help="Probe available paste backends as JSON")
    parser.add_argument(
        "--shortcut",
        choices=("ctrl_v", "ctrl_shift_v", "shift_insert"),
        default="ctrl_v",
        help="Paste key chord to inject",
    )
    args = parser.parse_args(argv)

    if args.probe:
        print(json.dumps(probe_capabilities()))
        return 0

    try:
        send_paste(args.shortcut)
        return 0
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
