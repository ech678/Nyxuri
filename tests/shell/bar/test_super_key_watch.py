
from __future__ import annotations

import importlib.util
import os
import select
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
WATCHER = REPO / "shell" / "scripts" / "system" / "super-key-watch.py"

SUPER_L = 0xFFEB
SUPER_R = 0xFFEC
KEY_A = 0x0061


def _load_watcher():
    spec = importlib.util.spec_from_file_location("super_key_watch_under_test", WATCHER)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class SuperStateTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.watcher = _load_watcher()

    def test_transitions_are_edge_triggered(self):
        state = self.watcher.SuperState()
        self.assertIsNone(state.apply(False, KEY_A))
        self.assertEqual(state.apply(False, SUPER_L), "DOWN")
        self.assertIsNone(state.apply(False, SUPER_L))
        self.assertIsNone(state.apply(False, SUPER_R))
        self.assertIsNone(state.apply(True, SUPER_L))
        self.assertEqual(state.apply(True, SUPER_R), "UP")
        self.assertIsNone(state.apply(True, SUPER_R))

    def test_right_super_and_reset(self):
        state = self.watcher.SuperState()
        self.assertEqual(state.apply(False, SUPER_R), "DOWN")
        self.assertEqual(state.reset(), "UP")
        self.assertIsNone(state.reset())

    def test_line_for_event_parses_niri_signal_body(self):
        state = self.watcher.SuperState()

        class Params:
            def __init__(self, values):
                self.values = values

            def unpack(self):
                return self.values

        self.assertEqual(state.line_for_event(Params((False, 0, SUPER_L, 0, 125))), "DOWN")
        self.assertIsNone(state.line_for_event(Params((False, 0, KEY_A, 97, 30))))
        self.assertEqual(state.line_for_event(Params((True, 0, SUPER_L, 0, 125))), "UP")
        self.assertIsNone(state.line_for_event(object()))


class WatcherDBusTest(unittest.TestCase):

    def test_watcher_streams_super_press_and_release(self):
        if not shutil.which("dbus-daemon"):
            self.skipTest("dbus-daemon not installed")
        try:
            import gi

            gi.require_version("Gio", "2.0")
            from gi.repository import GLib
            import dbus
            import dbus.service
            import dbus.mainloop.glib
        except Exception as exc:
            self.skipTest(f"python dbus/gi unavailable: {exc}")

        with tempfile.TemporaryDirectory(prefix="nyxuri-superwatch-") as tmp:
            tmp_path = Path(tmp)
            bus_sock = tmp_path / "bus"
            address = f"unix:path={bus_sock}"
            env = os.environ.copy()
            env["DBUS_SESSION_BUS_ADDRESS"] = address
            env["XDG_RUNTIME_DIR"] = str(tmp_path)

            service_script = tmp_path / "mock_a11y_manager.py"
            service_script.write_text(
                """\
#!/usr/bin/env python3
import dbus
import dbus.mainloop.glib
import dbus.service
from dbus.lowlevel import SignalMessage
from gi.repository import GLib

dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.a11y.Manager", bus)


class Monitor(dbus.service.Object):
    def __init__(self):
        super().__init__(bus, "/org/freedesktop/a11y/Manager")
        self.sender = None

    @dbus.service.method("org.freedesktop.a11y.KeyboardMonitor", in_signature="", out_signature="",
                         sender_keyword="sender")
    def WatchKeyboard(self, sender=None):
        self.sender = sender
        GLib.timeout_add(40, self._down)
        GLib.timeout_add(220, self._up)
        GLib.timeout_add(650, loop.quit)

    def _send(self, released):
        msg = SignalMessage("/org/freedesktop/a11y/Manager",
                            "org.freedesktop.a11y.KeyboardMonitor", "KeyEvent")
        msg.append(dbus.Boolean(released), signature="b")
        msg.append(dbus.UInt32(0), signature="u")
        msg.append(dbus.UInt32(0xFFEB), signature="u")
        msg.append(dbus.UInt32(0), signature="u")
        msg.append(dbus.UInt16(125), signature="q")
        msg.set_destination(self.sender)
        bus.send_message(msg)

    def _down(self):
        self._send(False)
        return False

    def _up(self):
        self._send(True)
        return False


loop = GLib.MainLoop()
monitor = Monitor()
print("MOCK_READY", flush=True)
loop.run()
""",
                encoding="utf-8",
            )

            bus_proc = subprocess.Popen(
                ["dbus-daemon", "--session", f"--address={address}", "--nofork"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                text=True,
                env=env,
            )
            mock_proc = None
            watcher_proc = None
            try:
                for _ in range(100):
                    if bus_sock.exists():
                        break
                    time.sleep(0.05)
                self.assertTrue(bus_sock.exists(), "session bus did not start")

                mock_proc = subprocess.Popen(
                    [sys.executable, str(service_script)],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    env=env,
                )
                deadline = time.monotonic() + 8
                assert mock_proc.stdout
                ready = False
                while time.monotonic() < deadline:
                    r, _, _ = select.select([mock_proc.stdout], [], [], 0.2)
                    if r and mock_proc.stdout.readline().strip() == "MOCK_READY":
                        ready = True
                        break
                self.assertTrue(ready, "mock a11y manager did not claim its bus name")

                watcher_proc = subprocess.Popen(
                    [sys.executable, str(WATCHER)],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    env=env,
                )
                assert watcher_proc.stdout
                lines = []
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline and "UP" not in lines:
                    r, _, _ = select.select([watcher_proc.stdout], [], [], 0.2)
                    if r:
                        line = watcher_proc.stdout.readline().strip()
                        if line:
                            lines.append(line)
                self.assertEqual(lines, ["READY", "DOWN", "UP"])
            finally:
                for proc in (watcher_proc, mock_proc, bus_proc):
                    if proc is not None and proc.poll() is None:
                        proc.terminate()
                        try:
                            proc.wait(timeout=3)
                        except subprocess.TimeoutExpired:
                            proc.kill()
                for proc in (watcher_proc, mock_proc, bus_proc):
                    if proc is None:
                        continue
                    for stream_name in ("stdout", "stderr"):
                        stream = getattr(proc, stream_name, None)
                        if stream is not None:
                            stream.close()


if __name__ == "__main__":
    unittest.main()
