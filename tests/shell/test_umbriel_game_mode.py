import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class UmbrielGameModeContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_compositor_model_detects_fullscreen_games(self):
        script = """
const fs = require("fs");
const assert = require("assert");
const src = fs.readFileSync(process.argv[1], "utf8").replace(/^\\.pragma library\\s*/, "");
eval(src);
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
assert.strictEqual(game.contentType, "game");
assert.strictEqual(game.content_type, "game");
assert.strictEqual(isGameWindow(game), true);
assert.strictEqual(isGameWindow(native), true);
assert.strictEqual(isGameWindow(video), false);
assert.strictEqual(isGameWindow(plain), false);
assert.strictEqual(isGameWindow(steamOnly), true);
assert.strictEqual(isGameWindow(wineOnly), true);
assert.strictEqual(isGameWindow(factorioOnly), true);
assert.strictEqual(isGameWindow(retroarchOnly), true);
assert.strictEqual(isGameWindow(minecraftOnly), true);
assert.strictEqual(isGameWindow(moonlightOnly), true);
assert.strictEqual(isGameWindow(browserOnly), false);
assert.strictEqual(anyFullscreen([game]), true);
assert.strictEqual(anyFullscreen([plain]), false);
assert.strictEqual(anyGameFullscreen([game]), true);
assert.strictEqual(anyGameFullscreen([video]), false);
const ws = {1: {id: 1, idx: 1, output: "DP-1"}};
const outs = {"DP-1": {logical: {x: 0, y: 0, width: 1920, height: 1080}}};
assert.strictEqual(fullscreenToplevelOnScreen([game], ws, "DP-1"), true);
const minimised = {isFullscreen: true, isMinimized: true, appId: "steam_app_1", contentType: "game"};
assert.strictEqual(anyGameFullscreen([minimised]), false);
const hidden = enrichWindow({id: "w5", app_id: "steam_app_12345", content_type: "game", workspace_id: 1, is_fullscreen: true, is_visible: false});
assert.strictEqual(anyFullscreen([hidden]), false);
assert.strictEqual(anyGameFullscreen([hidden]), false);
assert.strictEqual(fullscreenToplevelOnScreen([hidden], ws, "DP-1"), false);
const wsList = [{id: 1, output: "DP-1"}, {id: 2, output: "HDMI-A-1"}];
const outputsWithGame = fullscreenOutputs([game], wsList);
assert.strictEqual(outputsWithGame["DP-1"], true);
assert.strictEqual(!!outputsWithGame["HDMI-A-1"], false);
assert.deepStrictEqual(fullscreenOutputs([hidden, plain], wsList), {});
const gameOutputsOn = gameOutputs([game], wsList);
assert.strictEqual(gameOutputsOn["DP-1"], true);
assert.strictEqual(!!gameOutputsOn["HDMI-A-1"], false);
assert.deepStrictEqual(gameOutputs([video, plain], wsList), {});
assert.deepStrictEqual(gameOutputs([hidden, plain], wsList), {});
const steamOutputs = gameOutputs([steamOnly], wsList);
assert.strictEqual(steamOutputs["DP-1"], true);
const inactiveWindow = enrichWindow({id: "w8", app_id: "steam_app_77", content_type: "game", workspace_id: 2, is_fullscreen: true});
const wsMapInactive = {1: {id: 1, output: "DP-1", is_active: true}, 2: {id: 2, output: "DP-1", is_active: false}};
assert.strictEqual(fullscreenToplevelOnScreen([inactiveWindow], wsMapInactive, "DP-1"), false);
const wsListInactive = [{id: 1, output: "DP-1", is_active: true}, {id: 2, output: "DP-1", is_active: false}];
assert.deepStrictEqual(fullscreenOutputs([inactiveWindow], wsListInactive), {});
assert.deepStrictEqual(gameOutputs([inactiveWindow], wsListInactive), {});
const activeGame = enrichWindow({id: "w9", app_id: "steam_app_2", content_type: "game", workspace_id: 1, is_fullscreen: true});
assert.deepStrictEqual(gameOutputs([activeGame, inactiveWindow], wsListInactive), {"DP-1": true});
console.log("ok");
"""
        result = subprocess.run(
            ["node", "-e", script, str(SHELL / "commons" / "CompositorModel.js")],
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "ok")

    def test_umbriel_model_keeps_content_type(self):
        script = """
const fs = require("fs");
const assert = require("assert");
const src = fs.readFileSync(process.argv[1], "utf8").replace(/^\\.pragma library\\s*/, "");
eval(src);
const ids = newIds();
const list = windows(ids, [{id: "w1", workspace: "w", output: "out", column: 0, row: 0, fullscreen: true, content_type: "game"}], 1000);
assert.strictEqual(list[0].is_fullscreen, true);
assert.strictEqual(list[0].content_type, "game");
console.log("ok");
"""
        result = subprocess.run(
            ["node", "-e", script, str(SHELL / "plugins" / "umbriel" / "UmbrielModel.js")],
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "ok")

    def test_driver_exposes_fullscreen_and_game_state(self):
        driver = read("services/CompositorDriver.qml")
        self.assertIn("CompositorModel.anyFullscreen(root.windows)", driver)
        self.assertIn("CompositorModel.anyGameFullscreen(root.windows)", driver)
        self.assertIn("readonly property var fullscreenOutputs:", driver)
        self.assertIn("CompositorModel.gameOutputs(root.windows, root.workspaceList)", driver)

    def test_hot_corners_hide_during_fullscreen(self):
        source = read("services/HotCorners.qml")
        self.assertIn("CompositorDriver.fullscreenOutputs", source)
        self.assertIn("!corner.fullscreenHidden", source)

    def test_notifications_defer_during_fullscreen(self):
        source = read("services/NotificationService.qml")
        inhibited = source[source.index("popupInhibited:"):source.index("\n", source.index("popupInhibited:"))]
        self.assertIn("CompositorDriver.fullscreenActive", inhibited)

    def test_wallpaper_cycle_pauses_and_resumes_after_fullscreen(self):
        source = read("plugins/wallpaper/WallpaperService.qml")
        self.assertIn("pendingFullscreenCycle", source)
        self.assertIn("if (automatic && CompositorDriver.fullscreenActive)", source)
        self.assertIn("function onFullscreenActiveChanged()", source)
        self.assertIn("root.cycle(\"next\", true)", source)

    def test_idle_actions_skip_games(self):
        source = read("plugins/power/IdleBackend.qml")
        self.assertIn("CompositorDriver.gameActive", source)
        self.assertIn("function onGameActiveChanged()", source)
        self.assertIn("CompositorDriver.fullscreenActive", source)
        self.assertIn("function onFullscreenActiveChanged()", source)

    def test_idle_inhibitor_surface_hidden_during_fullscreen(self):
        source = read("services/IdleInhibitorService.qml")
        self.assertIn("active: root.isInhibited && !CompositorDriver.fullscreenActive", source)

    def test_bar_fullscreen_raise_skips_game_outputs(self):
        bar = read("plugins/bar/Bar.qml")
        line = bar[bar.index("readonly property bool fullscreenAutoHide:"):]
        line = line[:line.index("\n")]
        self.assertIn("CompositorDriver.gameOutputs[barRoot.outputName] === true", line)
        self.assertIn("!(CompositorDriver.gameOutputs", line)
        self.assertIn("barRoot.fullscreenAutoHide ? WlrLayer.Overlay : WlrLayer.Top", bar)

    def test_umbriel_game_rules_request_tearing(self):
        rules = (REPO_ROOT / "plugins" / "umbriel" / "rules.toml").read_text(encoding="utf-8")
        game_block = rules[rules.index("Native gaming rules"):]
        self.assertEqual(game_block.count("tearing = true"), 2)
        self.assertIn('match.content_type = "game"', game_block)
        self.assertIn("vrr = \"always\"", game_block)
        self.assertEqual(game_block.count("\nborder_width = 0"), 2)
        self.assertEqual(game_block.count("\nouter_border_width = 0"), 2)

    def test_launcher_uses_basic_render_loop_for_virpipe(self):
        launcher = read("nyxuri-shell")
        self.assertIn('if [ "${GALLIUM_DRIVER:-}" = "virpipe" ] && [ -z "${QSG_RENDER_LOOP:-}" ]; then', launcher)
        self.assertIn("export QSG_RENDER_LOOP=basic", launcher)


if __name__ == "__main__":
    unittest.main()
