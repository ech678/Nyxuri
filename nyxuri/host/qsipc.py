from pathlib import Path
from typing import Any, Optional, Sequence, Tuple
import fcntl
import hashlib
import math
import os
import socket
import struct
import sys
import time

EXIT_OK = 0
EXIT_FAILED = 1
EXIT_UNAVAILABLE = 10
EXIT_FALLBACK = 11
DEFAULT_TIMEOUT = 10.0
MAX_RESPONSE_BYTES = 64 * 1024 * 1024
STRING_CALL_COMMAND = 3
COMPLETED_RESPONSE = 5
_FLOCK_QUERY = struct.pack("@hhqqi", fcntl.F_WRLCK, os.SEEK_SET, 0, 0, 0).ljust(32, b"\x00")


class Fallback(Exception):
    pass


class Unavailable(Fallback):
    pass


class Failed(Exception):
    pass


class UsageError(Exception):
    pass


class HelpRequested(Exception):
    pass


def _config_path(shell_dir: str | Path) -> Path:
    if not shell_dir:
        return None
    path = os.path.abspath(shell_dir)
    if os.path.isdir(path):
        path = os.path.join(path, "shell.qml")
    if not os.path.isfile(path):
        return None
    return path


def _runtime_root() -> str:
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not runtime:
        runtime = "/run/user/%d" % os.getuid()
    return os.path.join(runtime, "quickshell")


def _display_connection() -> str:
    wayland = os.environ.get("WAYLAND_DISPLAY", "")
    if wayland:
        return "wayland/" + wayland
    x11 = os.environ.get("DISPLAY", "")
    if x11:
        return "x11/" + x11
    return "unk"


def _pack_qstring(value: str) -> bytes:
    encoded = value.encode("utf-16-be")
    return struct.pack(">I", len(encoded)) + encoded


def _pack_call(target: str, function: str, arguments: Sequence[str]) -> bytes:
    parts = [
        bytes([STRING_CALL_COMMAND]),
        _pack_qstring(target),
        _pack_qstring(function),
        struct.pack(">I", len(arguments)),
    ]
    parts.extend(_pack_qstring(argument) for argument in arguments)
    return b"".join(parts)


def _read_qstring(data: bytes, offset: int) -> Tuple[str, int]:
    if offset + 4 > len(data):
        raise ValueError("truncated string length")
    length = struct.unpack_from(">I", data, offset)[0]
    offset += 4
    if length == 0xFFFFFFFF:
        return "", offset
    if length > len(data) - offset:
        raise ValueError("truncated string")
    raw = data[offset:offset + length]
    offset += length
    try:
        return raw.decode("utf-16-be"), offset
    except UnicodeDecodeError as exc:
        raise ValueError("invalid utf-16 string") from exc


def _parse_instance_info(data: bytes) -> dict[str, Any]:
    instance_id, offset = _read_qstring(data, 0)
    for _ in range(3):
        _, offset = _read_qstring(data, offset)
    if offset + 13 > len(data):
        raise ValueError("truncated launch time")
    offset += 12
    spec = data[offset]
    offset += 1
    if spec == 2:
        if offset + 4 > len(data):
            raise ValueError("truncated launch time offset")
        offset += 4
    elif spec not in (0, 1):
        raise ValueError("unsupported launch time spec")
    if offset + 4 > len(data):
        raise ValueError("truncated pid")
    offset += 4
    display, offset = _read_qstring(data, offset)
    if not instance_id or "/" in instance_id or instance_id in (".", ".."):
        raise ValueError("invalid instance id")
    return instance_id, display


def _lock_held(fd: int) -> bool:
    reply = fcntl.fcntl(fd, fcntl.F_GETLK, _FLOCK_QUERY)
    if not isinstance(reply, (bytes, bytearray)) or len(reply) < 2:
        raise OSError("invalid flock reply")
    return struct.unpack_from("@h", reply, 0)[0] != fcntl.F_UNLCK


def _candidate_info(lock_path: Path) -> Optional[dict[str, Any]]:
    try:
        fd = os.open(lock_path, os.O_RDONLY)
    except OSError:
        return None
    try:
        try:
            held = _lock_held(fd)
        except OSError as exc:
            raise Fallback(str(exc)) from exc
        if not held:
            return None
        chunks = []
        while True:
            try:
                chunk = os.read(fd, 65536)
            except OSError as exc:
                raise Fallback(str(exc)) from exc
            if not chunk:
                break
            chunks.append(chunk)
        try:
            return _parse_instance_info(b"".join(chunks))
        except ValueError as exc:
            raise Fallback(str(exc)) from exc
    finally:
        os.close(fd)


def _discover_socket(shell_dir: str | Path, display: Optional[str]) -> Optional[Path]:
    config_path = _config_path(shell_dir)
    if config_path is None:
        raise Unavailable("shell config not found")
    path_id = hashlib.md5(config_path.encode("utf-8")).hexdigest()
    base = _runtime_root()
    by_path = os.path.join(base, "by-path", path_id)
    try:
        names = os.listdir(by_path)
    except OSError as exc:
        raise Unavailable(str(exc)) from exc
    live = []
    for name in names:
        if name.startswith("."):
            continue
        entry = os.path.join(by_path, name)
        if not os.path.isdir(entry):
            continue
        info = _candidate_info(os.path.join(entry, "instance.lock"))
        if info is None:
            continue
        instance_id, instance_display = info
        if display and instance_display != display:
            continue
        live.append(instance_id)
    if not live:
        raise Unavailable("no live instance for config")
    if len(live) > 1:
        raise Fallback("multiple live instances for config")
    return os.path.join(base, "by-id", live[0], "ipc.sock")


def _recv_exact(sock: Any, count: int, deadline: float) -> bytes:
    chunks = []
    remaining = count
    while remaining > 0:
        timeout = deadline - time.monotonic()
        if timeout <= 0:
            raise Failed("request timed out")
        try:
            sock.settimeout(timeout)
            chunk = sock.recv(remaining)
        except TimeoutError as exc:
            raise Failed("request timed out") from exc
        except OSError as exc:
            raise Failed("read failed: %s" % exc) from exc
        if not chunk:
            raise Failed("connection closed before response")
        chunks.append(chunk)
        remaining -= len(chunk)
    return b"".join(chunks)


def _read_response(sock: Any, deadline: float) -> dict[str, Any]:
    tag = _recv_exact(sock, 1, deadline)[0]
    if 0 <= tag <= 4:
        raise Fallback("server returned status %d" % tag)
    if tag != COMPLETED_RESPONSE:
        raise Failed("unexpected response status %d" % tag)
    is_void = _recv_exact(sock, 1, deadline)[0] != 0
    length = struct.unpack(">I", _recv_exact(sock, 4, deadline))[0]
    if length == 0xFFFFFFFF:
        return is_void, ""
    if length > MAX_RESPONSE_BYTES:
        raise Failed("response too large")
    raw = _recv_exact(sock, length, deadline)
    try:
        return is_void, raw.decode("utf-16-be")
    except UnicodeDecodeError as exc:
        raise Failed("malformed response") from exc


def exchange(shell_dir: str | Path, target: str, function: str, arguments: Sequence[str] = (), *, timeout: float = DEFAULT_TIMEOUT, display: Optional[str] = None) -> dict[str, Any]:
    deadline = time.monotonic() + timeout
    try:
        request = _pack_call(target, function, arguments)
        target_display = _display_connection() if display is None else display
        socket_path = _discover_socket(shell_dir, target_display)
    except (Fallback, Failed):
        raise
    except (OSError, ValueError, RuntimeError, LookupError) as exc:
        raise Fallback(str(exc)) from exc
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    except OSError as exc:
        raise Unavailable(str(exc)) from exc
    try:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise Unavailable("request timed out before connect")
        try:
            sock.settimeout(remaining)
            sock.connect(socket_path)
        except (OSError, TimeoutError) as exc:
            raise Unavailable(str(exc)) from exc
        try:
            sock.sendall(request)
        except OSError as exc:
            raise Failed("write failed: %s" % exc) from exc
        return _read_response(sock, deadline)
    finally:
        sock.close()


def _usage() -> str:
    return "Usage: qsipc.py --shell-dir DIR [--timeout SECONDS] target function [args...]\n"


def _resolve_timeout(value: Optional[str]) -> float:
    if value is None:
        value = os.environ.get("NYXURI_IPC_TIMEOUT", "").strip()
        if not value:
            return DEFAULT_TIMEOUT
        try:
            parsed = float(value)
        except ValueError:
            return DEFAULT_TIMEOUT
        if not math.isfinite(parsed) or parsed <= 0:
            return DEFAULT_TIMEOUT
        return parsed
    try:
        parsed = float(value)
    except ValueError as exc:
        raise UsageError("invalid timeout: %s" % value) from exc
    if not math.isfinite(parsed) or parsed <= 0:
        raise UsageError("invalid timeout: %s" % value)
    return parsed


def _parse_args(argv: Sequence[str]) -> dict[str, Any]:
    args = list(argv)
    shell_dir = None
    timeout_raw = None
    positionals = []
    index = 0
    while index < len(args):
        arg = args[index]
        if arg == "--":
            positionals = args[index + 1:]
            break
        if arg in ("-h", "--help"):
            raise HelpRequested()
        if arg == "--shell-dir":
            if index + 1 >= len(args):
                raise UsageError("--shell-dir requires a value")
            shell_dir = args[index + 1]
            index += 2
            continue
        if arg.startswith("--shell-dir="):
            shell_dir = arg.split("=", 1)[1]
            index += 1
            continue
        if arg == "--timeout":
            if index + 1 >= len(args):
                raise UsageError("--timeout requires a value")
            timeout_raw = args[index + 1]
            index += 2
            continue
        if arg.startswith("--timeout="):
            timeout_raw = arg.split("=", 1)[1]
            index += 1
            continue
        if arg.startswith("-") and arg != "-":
            raise UsageError("unknown option: %s" % arg)
        positionals = args[index:]
        break
    if not shell_dir:
        raise UsageError("--shell-dir is required")
    if len(positionals) < 2:
        raise UsageError("target and function are required")
    timeout = _resolve_timeout(timeout_raw)
    return shell_dir, positionals[0], positionals[1], positionals[2:], timeout


def _emit(value: dict[str, Any]) -> None:
    stream = getattr(sys.stdout, "buffer", None)
    if stream is not None:
        stream.write(value.encode("utf-8", "surrogatepass") + b"\n")
        stream.flush()
        return
    sys.stdout.write(value + "\n")
    sys.stdout.flush()


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    try:
        shell_dir, target, function, arguments, timeout = _parse_args(args)
    except HelpRequested:
        sys.stdout.write(_usage())
        return EXIT_OK
    except UsageError as exc:
        sys.stderr.write("qsipc: %s\n" % exc)
        sys.stderr.write(_usage())
        return 2
    try:
        is_void, value = exchange(shell_dir, target, function, arguments, timeout=timeout)
    except Unavailable:
        return EXIT_UNAVAILABLE
    except Fallback:
        return EXIT_FALLBACK
    except Failed as exc:
        sys.stderr.write("qsipc: %s.%s: %s\n" % (target, function, exc))
        return EXIT_FAILED
    if not is_void:
        try:
            _emit(value)
        except BrokenPipeError:
            pass
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
