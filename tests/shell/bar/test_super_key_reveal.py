
from __future__ import annotations

import tomllib
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SHELL = REPO / "shell"


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


class SuperKeyRevealWiringTest(unittest.TestCase):
    def test_host_ipc_channel_sets_global_state(self):
        host = read(SHELL / "shell.qml")
        self.assertIn('target: "super-key"', host)
        self.assertIn("function down(): string", host)
        self.assertIn("GlobalStates.superDown = true;", host)
        self.assertIn("function up(): string", host)
        self.assertIn("GlobalStates.superDown = false;", host)
        self.assertIn("function state(): string", host)
        self.assertIn("SuperKeyService.ensureStarted();", host)

    def test_shell_service_gates_on_capability_and_mirrors_lines(self):
        service = read(SHELL / "services" / "input" / "SuperKeyService.qml")
        self.assertIn('CompositorDriver.hasCapability("super-key-a11y")', service)
        self.assertNotIn('"niri"', service)
        self.assertIn("PersonalizationConfig.barConfigs", service)
        self.assertIn("axes.superReveal === true", service)
        self.assertIn("readonly property bool shouldWatch", service)
        self.assertIn('Paths.scriptPath("system", "super-key-watch.py")', service)
        self.assertIn('value === "ready"', service)
        self.assertIn('value === "down"', service)
        self.assertIn("GlobalStates.superDown = true;", service)
        self.assertIn('value === "up"', service)
        self.assertIn("GlobalStates.superDown = false;", service)
        self.assertIn("retryTimer.restart()", service)
        self.assertIn("Component.onDestruction", service)

    def test_shell_actions_forward_to_super_key_ipc(self):
        wrapper = read(SHELL / "nyxuri-shell")
        self.assertIn("super-down)", wrapper)
        self.assertIn("super-up)", wrapper)
        self.assertIn('ipc call super-key down', wrapper)
        self.assertIn('ipc call super-key up', wrapper)
        self.assertIn("super-down|super-up", wrapper.split("--help)", 1)[1].split("exit 0", 1)[0])

        gateway = read(REPO / "nyxuri" / "scripts" / "shell-action.sh")
        self.assertIn("super-down|super-up)", gateway)
        super_case = gateway.split("super-down|super-up)", 1)[1].split(";;", 1)[0]
        self.assertIn("exit 0", super_case)
        self.assertNotIn("noctalia", super_case.lower())
        self.assertIn("super-down|super-up|restart", gateway)

    def test_watcher_uses_niri_a11y_watch_not_grab(self):
        script = read(SHELL / "scripts" / "system" / "super-key-watch.py")
        self.assertIn('BUS_NAME = "org.freedesktop.a11y.Manager"', script)
        self.assertIn('INTERFACE = "org.freedesktop.a11y.KeyboardMonitor"', script)
        self.assertIn('"WatchKeyboard"', script)
        self.assertNotIn('"GrabKeyboard"', script)
        self.assertIn("0xFFEB", script)
        self.assertIn("0xFFEC", script)
        self.assertTrue((SHELL / "scripts" / "system" / "super-key-watch.py").stat().st_mode & 0o111)

    def test_umbriel_binds_produce_press_and_release(self):
        data = tomllib.loads(read(REPO / "plugins" / "umbriel" / "binds.toml"))
        keybinds = data["keybinds"]
        self.assertNotIn("Mod", keybinds, "bare Mod is release-only in Umbriel and must not be used")
        self.assertNotIn("Super+Super_L", keybinds, "wlroots reports Super press before modifier state updates")
        for key in ("Super_L", "Super_R"):
            entry = keybinds[key]
            self.assertIn("shell-action.sh super-down", entry["action"])
            self.assertIn("shell-action.sh super-up", entry["release"])
            self.assertIs(entry["repeat"], False)

    def test_niri_binds_remain_compatible_with_stable_26_04(self):
        binds = read(REPO / "plugins" / "niri" / "binds.kdl")
        self.assertNotIn("press {", binds, "Niri 26.04 rejects press/release blocks")
        self.assertNotIn("release {", binds)
        self.assertNotIn("super-down", binds, "Niri uses the a11y watcher, not a config bind")


if __name__ == "__main__":
    unittest.main()
