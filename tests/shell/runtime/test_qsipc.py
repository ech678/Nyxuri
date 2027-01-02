import fcntl
import hashlib
import json
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from nyxuri.host import qsipc
from tests.utils import REPO_ROOT, SHELL_DIR, TempEnv

QSIPC = REPO_ROOT / "nyxuri" / "host" / "qsipc.py"
LAUNCHER = SHELL_DIR / "nyxuri-shell"
SHELL_HOST = REPO_ROOT / "nyxuri" / "host" / "shell.py"
TMP_ROOT = "/tmp" if os.path.isdir("/tmp") else None

HELPER_SCRIPT = "\n".join([
    "import json",
    "import os",
    "import sys",
    "log = os.environ.get('FAKE_QSIPC_LOG')",
    "if log:",
    "    with open(log, 'a', encoding='utf-8') as fh:",
    "        fh.write(json.dumps(sys.argv[1:]) + '\\n')",
    "rc = int(os.environ.get('FAKE_QSIPC_RC', '0'))",
    "out = os.environ.get('FAKE_QSIPC_OUT', '')",
    "err = os.environ.get('FAKE_QSIPC_ERR', '')",
    "seq = os.environ.get('FAKE_QSIPC_SEQUENCE')",
    "if seq and os.path.exists(seq):",
    "    with open(seq, encoding='utf-8') as fh:",
    "        items = [line for line in fh.read().splitlines() if line.strip()]",
    "    if items:",
    "        item = json.loads(items[0])",
    "        rc = int(item.get('rc', rc))",
    "        out = item.get('out', out)",
    "        err = item.get('err', err)",
    "        with open(seq, 'w', encoding='utf-8') as fh:",
    "            fh.write('\\n'.join(items[1:]) + ('\\n' if len(items) > 1 else ''))",
    "if out:",
    "    sys.stdout.write(out)",
    "if err:",
    "    sys.stderr.write(err)",
    "sys.exit(rc)",
]) + "\n"

QS_SCRIPT = "\n".join([
    "\x23!/usr/bin/env python3",
    "import json",
    "import os",
    "import sys",
    "log = os.environ.get('FAKE_QS_LOG')",
    "if log:",
    "    with open(log, 'a', encoding='utf-8') as fh:",
    "        fh.write(json.dumps(sys.argv[1:]) + '\\n')",
    "joined = ' '.join(sys.argv[1:])",
    "once = os.environ.get('FAKE_QS_FAIL_ONCE_MATCH', '')",
    "marker = os.environ.get('FAKE_QS_FAIL_MARKER', '')",
    "if once and once in joined and marker and not os.path.exists(marker):",
    "    with open(marker, 'w', encoding='utf-8') as fh:",
    "        fh.write('1')",
    "    sys.exit(int(os.environ.get('FAKE_QS_FAIL_RC', '1')))",
    "fail = os.environ.get('FAKE_QS_FAIL_MATCH', '')",
    "if fail and fail in joined:",
    "    sys.exit(int(os.environ.get('FAKE_QS_FAIL_RC', '1')))",
    "out = os.environ.get('FAKE_QS_OUT', '')",
    "if out:",
    "    sys.stdout.write(out)",
    "sys.exit(int(os.environ.get('FAKE_QS_RC', '0')))",
]) + "\n"


def qstring(value):
    raw = value.encode("utf-16-be")
    return struct.pack(">I", len(raw)) + raw


def completed(value, is_void=False):
    return b"\x05" + bytes([1 if is_void else 0]) + qstring(value)


def encode_lock(
    instance_id,
    config_path,
    display,
    shell_id="0123456789abcdef0123456789abcdef",
    app_id="org.quickshell",
    pid=4321,
    spec=0,
):
    payload = qstring(instance_id) + qstring(config_path) + qstring(shell_id) + qstring(app_id)
    payload += struct.pack(">qi", 2461371, 7293720)
    payload += bytes([spec])
    if spec == 2:
        payload += struct.pack(">i", 28800)
    payload += struct.pack(">i", pid)
    payload += qstring(display)
    return payload


def recv_exact(conn, count):
    chunks = []
    remaining = count
    while remaining > 0:
        chunk = conn.recv(remaining)
        if not chunk:
            raise EOFError("closed")
        chunks.append(chunk)
        remaining -= len(chunk)
    return b"".join(chunks)


def read_request(conn):
    raw = bytearray()
    tag = recv_exact(conn, 1)
    raw += tag
    fields = []
    for _ in range(2):
        head = recv_exact(conn, 4)
        raw += head
        length = struct.unpack(">I", head)[0]
        body = recv_exact(conn, length) if length != 0xFFFFFFFF else b""
        raw += body
        fields.append(body.decode("utf-16-be"))
    count_raw = recv_exact(conn, 4)
    raw += count_raw
    count = struct.unpack(">I", count_raw)[0]
    arguments = []
    for _ in range(count):
        head = recv_exact(conn, 4)
        raw += head
        length = struct.unpack(">I", head)[0]
        body = recv_exact(conn, length) if length != 0xFFFFFFFF else b""
        raw += body
        arguments.append(body.decode("utf-16-be"))
    return bytes(raw), tag[0], fields[0], fields[1], arguments


def read_json_lines(path):
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def wait_for_json_lines(path, count, timeout=5.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        lines = read_json_lines(path)
        if len(lines) >= count:
            return lines
        time.sleep(0.02)
    return read_json_lines(path)


class IsolatedCase(unittest.TestCase):
    def setUp(self):
        self._temp_env = TempEnv()
        self._temp_env.__enter__()
        self.addCleanup(self._temp_env.__exit__, None, None, None)


class FakeServer:
    def __init__(self, path, actions=None):
        self.path = str(path)
        self.actions = list(actions or [])
        self.requests = []
        self.connections = 0
        self._listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._listener.bind(self.path)
        self._listener.listen(8)
        self._listener.settimeout(0.05)
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()

    def _run(self):
        while not self._stop.is_set():
            try:
                conn, _ = self._listener.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            self.connections += 1
            try:
                self._handle(conn)
            finally:
                try:
                    conn.close()
                except OSError:
                    pass

    def _handle(self, conn):
        conn.settimeout(2.0)
        try:
            request = read_request(conn)
        except (EOFError, OSError):
            return
        self.requests.append(request)
        action = self.actions.pop(0) if self.actions else None
        try:
            if callable(action):
                action(conn)
            elif isinstance(action, (bytes, bytearray)):
                conn.sendall(bytes(action))
            elif action is None:
                conn.sendall(completed("pong"))
        except OSError:
            pass

    def close(self):
        self._stop.set()
        try:
            self._listener.close()
        except OSError:
            pass
        self._thread.join(timeout=0.5)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
        return False


class RuntimeFixture:
    def __init__(
        self,
        instances=(),
        *,
        wayland_display="probe",
        config_exists=True,
        wrong_hash=False,
    ):
        self.root = Path(tempfile.mkdtemp(prefix="qsi-", dir=TMP_ROOT))
        self.shell_dir = self.root / "shell"
        self.shell_dir.mkdir()
        self.runtime_dir = self.root / "rt"
        self.runtime_dir.mkdir(mode=0o700)
        self.config_path = self.shell_dir / "shell.qml"
        if config_exists:
            self.config_path.write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        self.wayland_display = wayland_display
        self.display = "wayland/" + wayland_display if wayland_display else "unk"
        self.base = self.runtime_dir / "quickshell"
        self.by_id = self.base / "by-id"
        self.by_id.mkdir(parents=True)
        self.shell_id = "0123456789abcdef0123456789abcdef"
        self.by_shell = self.base / "by-shell" / self.shell_id
        self.by_shell.mkdir(parents=True)
        self.by_path = self.base / "by-path"
        self.by_path.mkdir()
        config_abs = os.path.abspath(str(self.config_path))
        if wrong_hash:
            path_id = hashlib.md5(os.path.abspath(str(self.shell_dir)).encode("utf-8")).hexdigest()
        else:
            path_id = hashlib.md5(config_abs.encode("utf-8")).hexdigest()
        os.symlink(str(self.by_shell), str(self.by_path / path_id))
        self.lock_fds = []
        self.instances = {}
        for item in instances:
            instance_id = item["id"]
            instance_display = item.get("display", self.display)
            instance_dir = self.by_id / instance_id
            instance_dir.mkdir()
            lock_path = instance_dir / "instance.lock"
            payload = item.get("payload")
            if payload is None:
                payload = encode_lock(instance_id, config_abs, instance_display)
            lock_path.write_bytes(payload)
            os.symlink(str(instance_dir), str(self.by_shell / instance_id))
            if item.get("live", True):
                fd = os.open(lock_path, os.O_RDWR)
                fcntl.lockf(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                self.lock_fds.append(fd)
            self.instances[instance_id] = {
                "dir": instance_dir,
                "lock": lock_path,
                "display": instance_display,
            }

    def env(self, extra=None):
        values = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": str(self.root),
            "XDG_RUNTIME_DIR": str(self.runtime_dir),
            "WAYLAND_DISPLAY": self.wayland_display,
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
            "TZ": "UTC",
        }
        if extra:
            values.update(extra)
        return values

    def run(self, *arguments, timeout=10.0, env_extra=None):
        argv = [sys.executable, "-S", str(QSIPC), "--shell-dir", str(self.shell_dir), *arguments]
        return subprocess.run(argv, env=self.env(env_extra), capture_output=True, text=True, timeout=timeout)

    def close(self):
        for fd in self.lock_fds:
            try:
                fcntl.lockf(fd, fcntl.LOCK_UN)
            except OSError:
                pass
            try:
                os.close(fd)
            except OSError:
                pass
        self.lock_fds = []
        shutil.rmtree(self.root, ignore_errors=True)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
        return False


class LauncherHarness:
    def __init__(self, *, with_helper=True):
        self.root = Path(tempfile.mkdtemp(prefix="qsl-", dir=TMP_ROOT))
        self.shell = self.root / "shell"
        self.shell.mkdir()
        self.launcher = self.shell / "nyxuri-shell"
        shutil.copy2(LAUNCHER, self.launcher)
        self.launcher.chmod(0o755)
        scripts = self.root / "nyxuri" / "scripts"
        scripts.mkdir(parents=True)
        (scripts / "action-tools.sh").write_text("", encoding="utf-8")
        self.helper = self.root / "nyxuri" / "host" / "qsipc.py"
        self.helper.parent.mkdir(parents=True)
        if with_helper:
            self.helper.write_text(HELPER_SCRIPT, encoding="utf-8")
        self.bin = self.root / "bin"
        self.bin.mkdir()
        qs = self.bin / "qs"
        qs.write_text(QS_SCRIPT, encoding="utf-8")
        qs.chmod(0o755)
        self.logs = self.root / "logs"
        self.logs.mkdir()
        self.helper_log = self.logs / "helper.log"
        self.qs_log = self.logs / "qs.log"
        self.sequence = self.logs / "sequence.jsonl"
        self.base_env = {
            "PATH": str(self.bin) + os.pathsep + os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": str(self.root),
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
            "TZ": "UTC",
            "FAKE_QSIPC_LOG": str(self.helper_log),
            "FAKE_QS_LOG": str(self.qs_log),
            "FAKE_QSIPC_SEQUENCE": str(self.sequence),
        }

    def set_sequence(self, *entries):
        lines = [json.dumps(entry) for entry in entries]
        self.sequence.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")

    def run(self, *arguments, env_extra=None, timeout=10.0):
        env = dict(self.base_env)
        if env_extra:
            env.update(env_extra)
        return subprocess.run(
            [str(self.launcher), *arguments],
            env=env,
            capture_output=True,
            text=True,
            timeout=timeout,
        )

    def helper_calls(self):
        return read_json_lines(self.helper_log)

    def qs_calls(self):
        return read_json_lines(self.qs_log)

    def close(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
        return False


class TestEncodingAndParsing(IsolatedCase):
    def test_pack_call_matches_qdatastream_string_call_wire_format(self):
        expected = (
            b"\x03"
            + b"\x00\x00\x00\x02\x00t"
            + b"\x00\x00\x00\x02\x00f"
            + b"\x00\x00\x00\x04"
            + b"\x00\x00\x00\x02\x00a"
            + b"\x00\x00\x00\x00"
            + b"\x00\x00\x00\x04\xd8\x3d\xde\x00"
            + b"\x00\x00\x00\x04\x4e\x2d\x65\x87"
        )
        self.assertEqual(qsipc._pack_call("t", "f", ["a", "", "\U0001f600", "\u4e2d\u6587"]), expected)
        self.assertEqual(
            qsipc._pack_call("probe", "ping", []),
            b"\x03" + qstring("probe") + qstring("ping") + struct.pack(">I", 0),
        )

    def test_instance_lock_parser_accepts_local_utc_and_offset_datetimes(self):
        for spec in (0, 1, 2):
            with self.subTest(spec=spec):
                payload = encode_lock("inst42", "/tmp/shell.qml", "wayland/probe", spec=spec)
                self.assertEqual(qsipc._parse_instance_info(payload), ("inst42", "wayland/probe"))

    def test_instance_lock_parser_rejects_bad_spec_and_truncation(self):
        payload = encode_lock("inst42", "/tmp/shell.qml", "wayland/probe", spec=3)
        with self.assertRaises(ValueError):
            qsipc._parse_instance_info(payload)
        with self.assertRaises(ValueError):
            qsipc._parse_instance_info(payload[:12])
        with self.assertRaises(ValueError):
            qsipc._parse_instance_info(payload[:30])

    def test_config_path_matches_qs_directory_and_file_semantics(self):
        with tempfile.TemporaryDirectory() as temporary:
            shell_dir = Path(temporary) / "shell dir"
            shell_dir.mkdir()
            config = shell_dir / "shell.qml"
            config.write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            expected = os.path.abspath(str(config))
            self.assertEqual(qsipc._config_path(str(shell_dir)), expected)
            self.assertEqual(qsipc._config_path(str(config)), expected)
            self.assertIsNone(qsipc._config_path(str(shell_dir / "missing")))
            self.assertIsNone(qsipc._config_path(""))

    def test_display_connection_prefers_wayland_then_x11_then_unknown(self):
        with patch.dict(os.environ, {"WAYLAND_DISPLAY": "wl-1", "DISPLAY": ":0"}, clear=True):
            self.assertEqual(qsipc._display_connection(), "wayland/wl-1")
        with patch.dict(os.environ, {"DISPLAY": ":0"}, clear=True):
            self.assertEqual(qsipc._display_connection(), "x11/:0")
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(qsipc._display_connection(), "unk")

    def test_timeout_resolution_ignores_bad_env_but_rejects_bad_flag(self):
        with patch.dict(os.environ, {"NYXURI_IPC_TIMEOUT": "2.5"}):
            self.assertEqual(qsipc._resolve_timeout(None), 2.5)
        with patch.dict(os.environ, {"NYXURI_IPC_TIMEOUT": "bogus"}):
            self.assertEqual(qsipc._resolve_timeout(None), qsipc.DEFAULT_TIMEOUT)
        with patch.dict(os.environ, {"NYXURI_IPC_TIMEOUT": "-1"}):
            self.assertEqual(qsipc._resolve_timeout(None), qsipc.DEFAULT_TIMEOUT)
        self.assertEqual(qsipc._resolve_timeout("0.4"), 0.4)
        for bad in ("abc", "0", "-2", "nan", "inf"):
            with self.subTest(bad=bad):
                with self.assertRaises(qsipc.UsageError):
                    qsipc._resolve_timeout(bad)


class TestDirectClientCli(IsolatedCase):
    def test_completed_value_request_bytes_and_utf8_output(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            socket_path = fixture.instances["inst1"]["dir"] / "ipc.sock"
            value = "h\u00e9llo \U0001f600\nline2"
            with FakeServer(socket_path, [completed(value)]) as server:
                result = fixture.run("--", "probe", "echo", "a b", "", "\u4e2d\u6587")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, value + "\n")
            self.assertEqual(result.stderr, "")
            self.assertEqual(server.connections, 1)
            self.assertEqual(len(server.requests), 1)
            raw, tag, target, function, arguments = server.requests[0]
            self.assertEqual(tag, 3)
            self.assertEqual(target, "probe")
            self.assertEqual(function, "echo")
            self.assertEqual(arguments, ["a b", "", "\u4e2d\u6587"])
            expected_raw = (
                b"\x03"
                + qstring("probe")
                + qstring("echo")
                + struct.pack(">I", 3)
                + qstring("a b")
                + qstring("")
                + qstring("\u4e2d\u6587")
            )
            self.assertEqual(raw, expected_raw)

    def test_completed_void_and_empty_string_outputs(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            socket_path = fixture.instances["inst1"]["dir"] / "ipc.sock"
            actions = [completed("", is_void=True), completed("", is_void=False)]
            with FakeServer(socket_path, actions) as server:
                void_result = fixture.run("--", "probe", "fire")
                empty_result = fixture.run("--", "probe", "empty")
            self.assertEqual(void_result.returncode, 0, void_result.stderr)
            self.assertEqual(void_result.stdout, "")
            self.assertEqual(empty_result.returncode, 0, empty_result.stderr)
            self.assertEqual(empty_result.stdout, "\n")
            self.assertEqual(len(server.requests), 2)

    def test_known_error_responses_are_safe_fallback(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            socket_path = fixture.instances["inst1"]["dir"] / "ipc.sock"
            actions = [bytes([tag]) for tag in range(5)]
            with FakeServer(socket_path, actions) as server:
                for tag in range(5):
                    with self.subTest(tag=tag):
                        result = fixture.run("--", "probe", "ping")
                        self.assertEqual(result.returncode, qsipc.EXIT_FALLBACK)
                        self.assertEqual(result.stdout, "")
                        self.assertEqual(result.stderr, "")
            self.assertEqual(len(server.requests), 5)

    def test_unknown_and_truncated_responses_fail_without_fallback(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            socket_path = fixture.instances["inst1"]["dir"] / "ipc.sock"
            actions = [
                b"\x09",
                b"\x05\x00",
                b"\x05\x00\x00\x00\x00\x08\x00p",
            ]
            with FakeServer(socket_path, actions) as server:
                unknown = fixture.run("--", "probe", "ping")
                closed = fixture.run("--", "probe", "ping")
                partial = fixture.run("--", "probe", "ping")
            self.assertEqual(unknown.returncode, qsipc.EXIT_FAILED)
            self.assertIn("unexpected response status 9", unknown.stderr)
            self.assertEqual(unknown.stdout, "")
            self.assertEqual(closed.returncode, qsipc.EXIT_FAILED)
            self.assertIn("connection closed", closed.stderr)
            self.assertEqual(partial.returncode, qsipc.EXIT_FAILED)
            self.assertIn("connection closed", partial.stderr)
            self.assertEqual(len(server.requests), 3)

    def test_timeout_after_send_fails_without_retry(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            socket_path = fixture.instances["inst1"]["dir"] / "ipc.sock"
            release = threading.Event()
            with FakeServer(socket_path, [lambda conn: release.wait(2.5)]) as server:
                started = time.monotonic()
                try:
                    result = fixture.run("--timeout", "0.35", "--", "probe", "ping")
                finally:
                    release.set()
                elapsed = time.monotonic() - started
            self.assertEqual(result.returncode, qsipc.EXIT_FAILED)
            self.assertIn("timed out", result.stderr)
            self.assertEqual(result.stdout, "")
            self.assertEqual(len(server.requests), 1)
            self.assertEqual(server.connections, 1)
            self.assertLess(elapsed, 6.0)

    def test_connect_failure_is_unavailable_fallback(self):
        with RuntimeFixture([{"id": "inst1"}]) as fixture:
            started = time.monotonic()
            result = fixture.run("--", "probe", "ping")
            elapsed = time.monotonic() - started
        self.assertEqual(result.returncode, qsipc.EXIT_UNAVAILABLE)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, "")
        self.assertLess(elapsed, 6.0)

    def test_missing_config_and_wrong_by_path_hash_are_unavailable(self):
        with RuntimeFixture([{"id": "inst1"}], config_exists=False) as fixture:
            server = FakeServer(fixture.instances["inst1"]["dir"] / "ipc.sock")
            try:
                missing_config = fixture.run("--", "probe", "ping")
            finally:
                server.close()
            self.assertEqual(missing_config.returncode, qsipc.EXIT_UNAVAILABLE)
            self.assertEqual(server.connections, 0)
        with RuntimeFixture([{"id": "inst1"}], wrong_hash=True) as fixture:
            server = FakeServer(fixture.instances["inst1"]["dir"] / "ipc.sock")
            try:
                wrong_hash = fixture.run("--", "probe", "ping")
            finally:
                server.close()
            self.assertEqual(wrong_hash.returncode, qsipc.EXIT_UNAVAILABLE)
            self.assertEqual(server.connections, 0)

    def test_multiple_live_instances_are_ambiguous_fallback(self):
        with RuntimeFixture([{"id": "inst1"}, {"id": "inst2"}]) as fixture:
            server_one = FakeServer(fixture.instances["inst1"]["dir"] / "ipc.sock")
            server_two = FakeServer(fixture.instances["inst2"]["dir"] / "ipc.sock")
            try:
                result = fixture.run("--", "probe", "ping")
            finally:
                server_one.close()
                server_two.close()
            self.assertEqual(result.returncode, qsipc.EXIT_FALLBACK)
            self.assertEqual(result.stdout, "")
            self.assertEqual(result.stderr, "")
            self.assertEqual(server_one.connections, 0)
            self.assertEqual(server_two.connections, 0)

    def test_liveness_and_display_filter_select_unique_candidate(self):
        instances = [
            {"id": "dead1", "live": False},
            {"id": "other1", "display": "wayland/other"},
            {"id": "match1", "display": "wayland/probe"},
        ]
        with RuntimeFixture(instances, wayland_display="probe") as fixture:
            other_server = FakeServer(fixture.instances["other1"]["dir"] / "ipc.sock")
            match_server = FakeServer(
                fixture.instances["match1"]["dir"] / "ipc.sock",
                [completed("matched")],
            )
            try:
                result = fixture.run("--", "probe", "ping")
            finally:
                other_server.close()
                match_server.close()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "matched\n")
            self.assertEqual(other_server.connections, 0)
            self.assertEqual(match_server.connections, 1)

    def test_corrupt_live_lock_is_ambiguous_fallback(self):
        with RuntimeFixture([{"id": "inst1", "payload": b"corrupt"}]) as fixture:
            result = fixture.run("--", "probe", "ping")
        self.assertEqual(result.returncode, qsipc.EXIT_FALLBACK)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, "")

    def test_cli_usage_and_help(self):
        with RuntimeFixture([]) as fixture:
            help_result = fixture.run("--help")
            missing = fixture.run("--", "only-target")
            bad_timeout = fixture.run("--timeout", "abc", "--", "probe", "ping")
        self.assertEqual(help_result.returncode, 0)
        self.assertIn("Usage:", help_result.stdout)
        self.assertEqual(missing.returncode, 2)
        self.assertIn("target and function are required", missing.stderr)
        self.assertEqual(bad_timeout.returncode, 2)
        self.assertIn("invalid timeout", bad_timeout.stderr)


class TestShellHostIntegration(IsolatedCase):
    def make_shell_dir(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        shell_dir = Path(temporary.name) / "shell"
        shell_dir.mkdir()
        (shell_dir / "shell.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        return shell_dir

    def test_is_shell_locked_prefers_direct_without_spawning_qs(self):
        from nyxuri.host.shell import is_shell_locked

        shell_dir = self.make_shell_dir()
        binary = str(shell_dir / "nyxuri-shell")
        with patch("nyxuri.host.shell.qsipc.exchange", return_value=(False, "true")) as exchange, \
             patch("nyxuri.system.proc.subprocess.run") as run:
            self.assertTrue(is_shell_locked("nyxuri-shell", binary))
        exchange.assert_called_once_with(str(shell_dir), "lock", "isLocked", timeout=1.0)
        run.assert_not_called()
        with patch("nyxuri.host.shell.qsipc.exchange", return_value=(False, "false")), \
             patch("nyxuri.system.proc.subprocess.run") as run:
            self.assertFalse(is_shell_locked("nyxuri-shell", binary))
        run.assert_not_called()

    def test_is_shell_locked_falls_back_to_qs_on_direct_failure(self):
        from nyxuri.host.shell import is_shell_locked

        shell_dir = self.make_shell_dir()
        binary = str(shell_dir / "nyxuri-shell")
        for error in (qsipc.Unavailable("absent"), qsipc.Fallback("ambiguous"), qsipc.Failed("lag")):
            with self.subTest(error=type(error).__name__):
                with patch("nyxuri.host.shell.qsipc.exchange", side_effect=error), \
                     patch("nyxuri.system.proc.subprocess.run") as run:
                    run.return_value = MagicMock(returncode=0, stdout="true\n")
                    self.assertTrue(is_shell_locked("nyxuri-shell", binary))
                run.assert_called_once()
                args, kwargs = run.call_args
                self.assertEqual(args[0][1:], ["-p", str(shell_dir), "ipc", "call", "lock", "isLocked"])
                self.assertTrue(args[0][0].endswith(("qs", "qs-rs")), args[0][0])
                self.assertEqual(kwargs, {"timeout": 1.0, "capture_output": True, "text": True, "check": False})

    def test_is_shell_locked_returns_false_when_both_paths_fail(self):
        from nyxuri.host.shell import is_shell_locked

        shell_dir = self.make_shell_dir()
        binary = str(shell_dir / "nyxuri-shell")
        with patch("nyxuri.host.shell.qsipc.exchange", side_effect=qsipc.Unavailable("absent")), \
             patch("nyxuri.system.proc.subprocess.run", return_value=MagicMock(returncode=1, stdout="")):
            self.assertFalse(is_shell_locked("nyxuri-shell", binary))


class TestLauncherIntegration(IsolatedCase):
    def test_launcher_static_direct_and_fallback_contract(self):
        launcher = LAUNCHER.read_text(encoding="utf-8")
        for token in (
            "direct_ipc()",
            "ipc_call()",
            "NYXURI_QSIPC_HELPER",
            "NYXURI_QSIPC_DISABLE",
            "nyxuri/host/qsipc.py",
            "python3 -S",
            "--shell-dir",
            "NYXURI_IPC_TIMEOUT=2",
            "ipc call super-key down",
            "ipc call super-key up",
            "ipc call shell isReady",
            'exec "${QS_BIN}" -p "${SHELL_DIR}" --no-duplicate "$@"',
            "check-ready)",
            "stage)",
            "status)",
            "lock)",
        ):
            self.assertIn(token, launcher)
        host = SHELL_HOST.read_text(encoding="utf-8")
        self.assertIn('qsipc.exchange(str(shell_dir), "lock", "isLocked", timeout=1.0)', host)
        self.assertIn('[qs_bin, "-p", str(shell_dir), "ipc", "call", "lock", "isLocked"]', host)

    def test_direct_ipc_success_skips_qs_and_preserves_arguments(self):
        with LauncherHarness() as harness:
            harness.set_sequence({"rc": 0, "out": "pong\n"})
            result = harness.run("--ipc", "probe", "ping", "")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "pong\n")
            self.assertEqual(harness.qs_calls(), [])
            self.assertEqual(
                harness.helper_calls(),
                [["--shell-dir", str(harness.shell), "--", "probe", "ping", ""]],
            )

    def test_helper_unavailable_and_ambiguous_fall_back_to_qs(self):
        for rc in (10, 11):
            with self.subTest(rc=rc):
                with LauncherHarness() as harness:
                    harness.set_sequence({"rc": rc})
                    result = harness.run(
                        "--ipc", "probe", "ping",
                        env_extra={"FAKE_QS_OUT": "from-qs\n"},
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout, "from-qs\n")
                    self.assertEqual(
                        harness.qs_calls(),
                        [["-p", str(harness.shell), "ipc", "call", "probe", "ping"]],
                    )

    def test_missing_helper_falls_back_to_qs(self):
        with LauncherHarness(with_helper=False) as harness:
            result = harness.run(
                "--action", "launcher",
                env_extra={"FAKE_QS_OUT": "from-qs\n"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(
                harness.qs_calls(),
                [["-p", str(harness.shell), "ipc", "call", "spotlight", "toggle"]],
            )

    def test_disable_env_restores_qs_path_for_ab_comparison(self):
        with LauncherHarness() as harness:
            result = harness.run(
                "--action", "launcher",
                env_extra={"NYXURI_QSIPC_DISABLE": "1", "FAKE_QS_OUT": "from-qs\n"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "from-qs\n")
            self.assertEqual(
                harness.qs_calls(),
                [["-p", str(harness.shell), "ipc", "call", "spotlight", "toggle"]],
            )
            self.assertEqual(harness.helper_calls(), [])

    def test_leading_dash_arguments_are_left_to_qs(self):
        with LauncherHarness() as harness:
            result = harness.run(
                "--ipc", "--id", "abc", "probe", "ping",
                env_extra={"FAKE_QS_OUT": "from-qs\n"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(
                harness.qs_calls(),
                [["-p", str(harness.shell), "ipc", "call", "--id", "abc", "probe", "ping"]],
            )

    def test_post_send_failure_is_not_replayed_through_qs(self):
        with LauncherHarness() as harness:
            harness.set_sequence({"rc": 1, "err": "qsipc: probe.toggle: request timed out\n"})
            result = harness.run("--action", "launcher")
            self.assertEqual(result.returncode, qsipc.EXIT_FAILED)
            self.assertIn("request timed out", result.stderr)
            self.assertEqual(result.stdout, "")
            self.assertEqual(harness.qs_calls(), [])

    def test_actions_direct_success_and_contract_arguments(self):
        cases = [
            (("--action", "launcher"), "OPENING\n", ["spotlight", "toggle"]),
            (("--action", "settings"), "OK\n", ["control-center", "toggle", ""]),
            (("--action", "session"), "", ["power-menu", "toggle"]),
            (("--action", "clipboard"), "CLIP\n", ["clipboard", "toggle"]),
            (("--action", "wallpaper-random"), "OK\n", ["wallpaper", "random"]),
            (("--stage",), "READY\n", ["shell", "stage"]),
            (("--status",), '{"stage":"READY"}\n', ["shell", "status"]),
        ]
        for arguments, output, expected_ipc in cases:
            with self.subTest(arguments=arguments):
                with LauncherHarness() as harness:
                    harness.set_sequence({"rc": 0, "out": output})
                    result = harness.run(*arguments)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout, output)
                    self.assertEqual(harness.qs_calls(), [])
                    self.assertEqual(
                        harness.helper_calls(),
                        [["--shell-dir", str(harness.shell), "--", *expected_ipc]],
                    )

    def test_action_fallback_preserves_qs_argv_and_empty_argument(self):
        with LauncherHarness() as harness:
            harness.set_sequence({"rc": 10})
            result = harness.run(
                "--action", "wallpaper-picker",
                env_extra={"FAKE_QS_OUT": "picked\n"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "picked\n")
            self.assertEqual(
                harness.qs_calls(),
                [["-p", str(harness.shell), "ipc", "call", "control-center", "toggle", "wallpaper"]],
            )

    def test_super_key_actions_are_best_effort_and_fallback_before_send(self):
        for action, method in (("super-down", "down"), ("super-up", "up")):
            with self.subTest(action=action, direct=True):
                with LauncherHarness() as harness:
                    harness.set_sequence({"rc": 0, "out": "OK\n"})
                    result = harness.run("--action", action)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout, "")
                    self.assertEqual(harness.qs_calls(), [])
            with self.subTest(action=action, fallback=True):
                with LauncherHarness() as harness:
                    harness.set_sequence({"rc": 10})
                    result = harness.run("--action", action)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(
                        harness.qs_calls(),
                        [["-p", str(harness.shell), "ipc", "call", "super-key", method]],
                    )
            with self.subTest(action=action, post_send=True):
                with LauncherHarness() as harness:
                    harness.set_sequence({"rc": 1, "err": "lag\n"})
                    result = harness.run("--action", action)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout, "")
                    self.assertEqual(harness.qs_calls(), [])

    def test_check_ready_matrix(self):
        cases = [
            ("direct-true", {"rc": 0, "out": "true\n"}, {}, 0, []),
            ("direct-false", {"rc": 0, "out": "false\n"}, {}, 1, []),
            ("unavailable", {"rc": 10}, {}, 1, []),
            (
                "ambiguous-fallback-true",
                {"rc": 11},
                {"FAKE_QS_OUT": "true\n"},
                0,
                [["-p", "@SHELL", "ipc", "call", "shell", "isReady"]],
            ),
            (
                "ambiguous-fallback-false",
                {"rc": 11},
                {"FAKE_QS_OUT": "false\n"},
                1,
                [["-p", "@SHELL", "ipc", "call", "shell", "isReady"]],
            ),
            (
                "missing-helper-fallback-true",
                {"rc": 12},
                {"FAKE_QS_OUT": "true\n"},
                0,
                [["-p", "@SHELL", "ipc", "call", "shell", "isReady"]],
            ),
            (
                "missing-helper-show-fallback",
                {"rc": 12},
                {"FAKE_QS_FAIL_MATCH": "call shell isReady"},
                0,
                [
                    ["-p", "@SHELL", "ipc", "call", "shell", "isReady"],
                    ["-p", "@SHELL", "ipc", "show"],
                ],
            ),
            (
                "post-send-failure",
                {"rc": 1, "err": "lag\n"},
                {"FAKE_QS_OUT": "true\n"},
                1,
                [],
            ),
        ]
        for name, sequence, env_extra, expected_rc, expected_qs in cases:
            with self.subTest(case=name):
                with LauncherHarness() as harness:
                    harness.set_sequence(sequence)
                    result = harness.run("--check-ready", env_extra=env_extra)
                    self.assertEqual(result.returncode, expected_rc, result.stderr)
                    expected_calls = [
                        ["-p", str(harness.shell)] + call[2:]
                        for call in expected_qs
                    ]
                    self.assertEqual(harness.qs_calls(), expected_calls)

    def test_lock_direct_first_attempt_avoids_qs(self):
        with LauncherHarness() as harness:
            harness.set_sequence({"rc": 0, "out": "OPENING\n"})
            result = harness.run("--action", "lock")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "OPENING\n")
            self.assertEqual(harness.qs_calls(), [])
            self.assertEqual(
                harness.helper_calls(),
                [["--shell-dir", str(harness.shell), "--", "lock", "open"]],
            )

    def test_lock_starts_shell_and_polls_direct_without_qs_churn(self):
        with LauncherHarness() as harness:
            harness.set_sequence({"rc": 10}, {"rc": 10}, {"rc": 0, "out": "OPENING\n"})
            result = harness.run(
                "--action", "lock",
                env_extra={"FAKE_QS_FAIL_MATCH": "ipc call lock open"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "OPENING\n")
            calls = wait_for_json_lines(harness.qs_log, 2)
            self.assertEqual(
                calls,
                [
                    ["-p", str(harness.shell), "ipc", "call", "lock", "open"],
                    ["-p", str(harness.shell), "--no-duplicate"],
                ],
            )
            self.assertEqual(len(harness.helper_calls()), 3)

    def test_lock_helper_unavailable_falls_back_to_qs_in_poll(self):
        with LauncherHarness() as harness:
            result = harness.run(
                "--action", "lock",
                env_extra={
                    "FAKE_QSIPC_RC": "12",
                    "FAKE_QS_FAIL_ONCE_MATCH": "ipc call lock open",
                    "FAKE_QS_FAIL_MARKER": str(harness.logs / "failed-once"),
                },
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "")
            calls = wait_for_json_lines(harness.qs_log, 3)
            lock_calls = [call for call in calls if call[-2:] == ["lock", "open"]]
            duplicate_calls = [call for call in calls if "--no-duplicate" in call]
            self.assertEqual(len(lock_calls), 2)
            self.assertEqual(len(duplicate_calls), 1)
            self.assertEqual(len(harness.helper_calls()), 2)


if __name__ == "__main__":
    unittest.main()
