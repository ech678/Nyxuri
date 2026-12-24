#!/usr/bin/env python3

from __future__ import annotations

import sys
from dataclasses import dataclass, field

BUS_NAME = "org.freedesktop.a11y.Manager"
OBJECT_PATH = "/org/freedesktop/a11y/Manager"
INTERFACE = "org.freedesktop.a11y.KeyboardMonitor"
DBUS_NAME = "org.freedesktop.DBus"
DBUS_PATH = "/org/freedesktop/DBus"
DBUS_INTERFACE = "org.freedesktop.DBus"

SUPER_KEYSYMS = frozenset({0xFFEB, 0xFFEC})


@dataclass
class SuperState:

    held: set[int] = field(default_factory=set)

    def apply(self, released: bool, keysym: int) -> str | None:
        if keysym not in SUPER_KEYSYMS:
            return None
        if released:
            if keysym not in self.held:
                return None
            self.held.discard(keysym)
            return "UP" if not self.held else None
        if keysym in self.held:
            return None
        was_empty = not self.held
        self.held.add(keysym)
        return "DOWN" if was_empty else None

    def reset(self) -> str | None:
        if not self.held:
            return None
        self.held.clear()
        return "UP"

    def line_for_event(self, params: object) -> str | None:
        try:
            values = params.unpack()
        except Exception:
            return None
        if not isinstance(values, (tuple, list)) or len(values) < 3:
            return None
        try:
            released = bool(values[0])
            keysym = int(values[2])
        except (TypeError, ValueError):
            return None
        return self.apply(released, keysym)


def emit(line: str | None) -> None:
    if not line:
        return
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


def run_watch() -> int:
    try:
        import gi

        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
    except Exception as exc:
        print(
            "super-key-watch: python-gobject (Gio) is required for held-Super reveal: "
            + str(exc),
            file=sys.stderr,
        )
        return 2

    state = SuperState()
    context: dict[str, object] = {
        "connection": None,
        "watching": False,
        "subscriptions": [],
        "loop": None,
    }

    def watch_keyboard() -> None:
        if context["watching"]:
            return
        connection = context["connection"]
        if connection is None:
            return
        try:
            connection.call_sync(
                BUS_NAME,
                OBJECT_PATH,
                INTERFACE,
                "WatchKeyboard",
                None,
                None,
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
        except Exception as exc:
            print(f"super-key-watch: WatchKeyboard failed: {exc}", file=sys.stderr)
            context["watching"] = False
            return
        context["watching"] = True
        emit("READY")

    def name_has_owner() -> bool:
        connection = context["connection"]
        if connection is None:
            return False
        try:
            reply = connection.call_sync(
                DBUS_NAME,
                DBUS_PATH,
                DBUS_INTERFACE,
                "NameHasOwner",
                GLib.Variant("(s)", (BUS_NAME,)),
                None,
                Gio.DBusCallFlags.NONE,
                2000,
                None,
            )
            return bool(reply.unpack()[0])
        except Exception:
            return False

    def on_key_event(_conn, _sender, _path, _iface, _signal, params) -> None:
        emit(state.line_for_event(params))

    def on_name_owner_changed(_conn, _sender, _path, _iface, _signal, params) -> None:
        try:
            _name, _old, new_owner = params.unpack()
        except Exception:
            return
        if new_owner:
            context["watching"] = False
            watch_keyboard()
        else:
            emit(state.reset())
            context["watching"] = False

    def on_closed(_conn, _remote_peer_vanished, _error) -> None:
        emit(state.reset())
        loop = context["loop"]
        if loop is not None:
            loop.quit()

    def tick() -> bool:
        if context["watching"]:
            return True
        if name_has_owner():
            watch_keyboard()
        return True

    try:
        connection = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    except Exception as exc:
        print(f"super-key-watch: cannot connect to session bus: {exc}", file=sys.stderr)
        return 1
    if connection is None:
        print("super-key-watch: session bus unavailable", file=sys.stderr)
        return 1
    context["connection"] = connection

    loop = GLib.MainLoop()
    context["loop"] = loop
    connection.connect("closed", on_closed)
    subscriptions = context["subscriptions"]
    assert isinstance(subscriptions, list)
    subscriptions.append(
        connection.signal_subscribe(
            None,
            INTERFACE,
            "KeyEvent",
            OBJECT_PATH,
            None,
            Gio.DBusSignalFlags.NONE,
            on_key_event,
        )
    )
    subscriptions.append(
        connection.signal_subscribe(
            DBUS_NAME,
            DBUS_INTERFACE,
            "NameOwnerChanged",
            DBUS_PATH,
            BUS_NAME,
            Gio.DBusSignalFlags.NONE,
            on_name_owner_changed,
        )
    )
    tick()
    GLib.timeout_add_seconds(5, tick)
    try:
        loop.run()
    except KeyboardInterrupt:
        emit(state.reset())
    return 0


def main() -> int:
    return run_watch()


if __name__ == "__main__":
    sys.exit(main())
