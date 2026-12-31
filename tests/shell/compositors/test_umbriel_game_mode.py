import json
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, TempEnv

SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


def run_node(relative, script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    text = (SHELL / relative).read_text(encoding="utf-8")
    source = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
    )
    res = subprocess.run([node, "-e", source + "\n" + script], capture_output=True, text=True, check=True)
    return json.loads(res.stdout)


class UmbrielGameModeContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_compositor_model_detects_fullscreen_games(self):
        result = run_node(
            "commons/lib/CompositorModel.js",
            """
const game = enrichWindow({id: "w1", app_id: "steam_app_12345", content_type: "game", workspace_id: 1, is_fullscreen: true});
const native = enrichWindow({id: "w2", app_id: "factorio", content_type: "game", workspace_id: 1, is_fullscreen: true});
const video = enrichWindow({id: "w3", app_id: "mpv", content_type: "video", workspace_id: 1, is_fullscreen: true});
const plain = enrichWindow({id: "w4", app_id: "foot", content_type: "none", workspace_id: 1, is_fullscreen: false});
const steamOnly = enrichWindow({id: "w6", app_id: "steam_app_99", content_type: "none", workspace_id: 1, is_fullscreen: true});
const wineOnly = enrichWindow({id: "w7", app_id: "game.exe", content_type: "none", workspace_id: 1, is_fullscreen: true});
const factorioOnly = enrichWindow({id: "w10", app_id: "factorio", content_type: "none", workspace_id: 1, is_fullscreen: true});
const retroarchOnly = enrichWindow({id: "w11", app_id: "org.libretro.RetroArch", content_type: "none", workspace_id: 1, is_fullscreen: true});
const minecraftOnly = enrichWindow({id: "w12", app_id: "MinecraftLauncher", content_type: "none", workspace_id: 1, is_fullscreen: true});
const moonlightOnly = enrichWindow({id: "w13", app_id: "moonlight", content_type: "none", workspace_id: 1, is_fullscreen: true});
const browserOnly = enrichWindow({id: "w14", app_id: "firefox", content_type: "none", workspace_id: 1, is_fullscreen: true});
const minimised = {isFullscreen: true, isMinimized: true, appId: "steam_app_1", contentType: "game"};
const hidden = enrichWindow({id: "w5", app_id: "steam_app_12345", content_type: "game", workspace_id: 1, is_fullscreen: true, is_visible: false});
const ws = {1: {id: 1, idx: 1, output: "DP-1", isActive: true}, 2: {id: 2, idx: 2, output: "DP-2", isActive: false}};
const wsList = Object.values(ws);
const onInactive = enrichWindow({id: "w8", app_id: "steam_app_12", content_type: "game", workspace_id: 2, is_fullscreen: true});
console.log(JSON.stringify({
    contentType: game.contentType,
    isGame: [isGameWindow(game), isGameWindow(native), isGameWindow(video), isGameWindow(plain), isGameWindow(steamOnly), isGameWindow(wineOnly), isGameWindow(factorioOnly), isGameWindow(retroarchOnly), isGameWindow(minecraftOnly), isGameWindow(moonlightOnly), isGameWindow(browserOnly)],
    anyFs: [anyFullscreen([game]), anyFullscreen([plain]), anyFullscreen([hidden])],
    anyGame: [anyGameFullscreen([game]), anyGameFullscreen([video]), anyGameFullscreen([minimised])],
    fsOnDp1: fullscreenToplevelOnScreen([game], ws, "DP-1"),
    fsOuts: fullscreenOutputs([game, onInactive], wsList),
    gameOuts: gameOutputs([game, onInactive], wsList)
}));
""",
        )
        self.assertEqual(result["contentType"], "game")
        self.assertEqual(result["isGame"], [True, True, False, False, True, True, True, True, True, True, False])
        self.assertEqual(result["anyFs"], [True, False, False])
        self.assertEqual(result["anyGame"], [True, False, False])
        self.assertTrue(result["fsOnDp1"])
        self.assertEqual(result["fsOuts"], {"DP-1": True})
        self.assertEqual(result["gameOuts"], {"DP-1": True})

    def test_umbriel_model_projects_content_type_and_config_name(self):
        result = run_node(
            "plugins/umbriel/UmbrielModel.js",
            """
const ids = newIds();
const outs = outputs(ids, [{name: "DP-1", config_name: "Dell U2720Q ABC", modes: []}]);
const wins = windows(ids, [{id: "w1", title: "Game", app_id: "steam_app_1", workspace: "DP-1:1", output: "DP-1", content_type: "game", visible: true, fullscreen: true}], 1000);
console.log(JSON.stringify({configName: outs["DP-1"].config_name, contentType: wins[0].content_type}));
""",
        )
        self.assertEqual(result["configName"], "Dell U2720Q ABC")
        self.assertEqual(result["contentType"], "game")

    def test_shell_fullscreen_and_game_guards(self):
        idle = read("plugins/power/IdleBackend.qml")
        self.assertIn("CompositorDriver.gameActive", idle)
        self.assertIn("function onGameActiveChanged()", idle)
        # Idle suppression must target games only (fullscreen video uses Wayland idle-inhibit).
        self.assertNotIn("CompositorDriver.fullscreenActive", idle)

        self.assertIn("CompositorDriver.fullscreenOutputs", read("services/surfaces/HotCorners.qml"))
        self.assertIn("CompositorDriver.fullscreenActive", read("services/NotificationService.qml"))
        self.assertIn("!CompositorDriver.fullscreenActive", read("services/system/IdleInhibitorService.qml"))
        self.assertIn("CompositorDriver.gameOutputs", read("plugins/bar/Bar.qml"))
        self.assertIn("pendingFullscreenCycle", read("plugins/wallpaper/WallpaperService.qml"))

        launcher = read("nyxuri-shell")
        self.assertIn("GALLIUM_DRIVER", launcher)
        self.assertIn("QSG_RENDER_LOOP=basic", launcher)

        import tomllib
        rules = tomllib.loads((REPO_ROOT / "plugins" / "umbriel" / "rules.toml").read_text(encoding="utf-8"))
        game_rules = [
            r for r in rules.get("window_rule", [])
            if r.get("match", {}).get("content_type") == "game" or r.get("confine_pointer") is True
        ]
        self.assertEqual(len(game_rules), 2)
        for rule in game_rules:
            self.assertEqual(rule.get("vrr"), "fullscreen")
            self.assertNotIn("tearing", rule)
            self.assertNotIn("hdr", rule)
            self.assertEqual(rule.get("border_width"), 0)
            self.assertEqual(rule.get("outer_border_width"), 0)

        always_vrr_rules = [
            r for r in rules.get("window_rule", [])
            if r.get("vrr") == "always"
        ]
        self.assertEqual(always_vrr_rules, [])


if __name__ == "__main__":
    unittest.main()
