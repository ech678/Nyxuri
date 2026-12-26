import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
MATH = REPO / "shell" / "plugins" / "sidebars" / "dashboard" / "weather" / "WeatherSceneMath.js"
RENDERER = REPO / "shell" / "plugins" / "sidebars" / "dashboard" / "weather" / "WeatherSceneRenderer.js"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    out = []
    for line in lines:
        if line.strip() == ".pragma library":
            continue
        if line.lstrip().startswith(".import "):
            continue
        out.append(line)
    return "\n".join(out)


def run_renderer(expr):
    script = (
        "const WeatherSceneMath = (() => {\n" + load_lib(MATH) + "\n"
        "return {alphaColor, rainDropTop, rainStrokeColor, sampleAtLength, makeSplash}; })();\n"
        "const WeatherSceneRenderer = (() => {\n" + load_lib(RENDERER) + "\n"
        "return {paintScene, cloudFillColor}; })();\n"
        "function makeCtx() {\n"
        "  const ops = [];\n"
        "  const ctx = {fillStyle: '', strokeStyle: '', lineWidth: 1, lineCap: '', lineJoin: '',\n"
        "    globalAlpha: 1, font: '', textAlign: '',\n"
        "    clearRect: (...a) => ops.push(['clearRect', ...a]),\n"
        "    beginPath: () => ops.push(['beginPath']),\n"
        "    moveTo: (x, y) => ops.push(['moveTo', x, y]),\n"
        "    lineTo: (x, y) => ops.push(['lineTo', x, y]),\n"
        "    quadraticCurveTo: (...a) => ops.push(['quadraticCurveTo', ...a]),\n"
        "    closePath: () => ops.push(['closePath']),\n"
        "    fill: () => ops.push(['fill', ctx.fillStyle]),\n"
        "    stroke: () => ops.push(['stroke', ctx.strokeStyle, ctx.lineWidth]),\n"
        "    arc: (...a) => ops.push(['arc', ...a]),\n"
        "    fillRect: (...a) => ops.push(['fillRect', ...a, ctx.fillStyle]),\n"
        "    save: () => ops.push(['save']),\n"
        "    restore: () => ops.push(['restore']),\n"
        "    setLineDash: (...a) => ops.push(['setLineDash', ...a])};\n"
        "  return {ctx, ops};\n"
        "}\n"
        "const baseScene = () => ({width: 320, height: 200, fade: 1, phase: 0, night: false,\n"
        "  palette: {particle: '#eef2ff', cloud1: '#f0efed', cloud2: '#e0dfdd', cloud3: '#cecdcb'},\n"
        "  cloudBands: [], cloudMaskOpacity: 0.18, weatherType: 'clear', isRainScene: false,\n"
        "  hasCloudBands: false, hasMeteorScene: false, hasSnowScene: false, snowflakes: [],\n"
        "  rainLayers: [[], [], []], rainBounceY: 200, splashes: [], lightningStrikes: [], meteors: []});\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class WeatherSceneRendererTest(unittest.TestCase):
    def test_clear_day_scene_only_clears_canvas(self):
        out = run_renderer("""
const {ctx, ops} = makeCtx();
WeatherSceneRenderer.paintScene(ctx, baseScene());
console.log(JSON.stringify({ops}));
""")
        self.assertEqual(out["ops"], [["clearRect", 0, 0, 320, 200]])

    def test_night_stars_and_meteor_streaks(self):
        out = run_renderer("""
const {ctx, ops} = makeCtx();
const scene = baseScene();
scene.night = true;
scene.phase = 0;
scene.hasMeteorScene = true;
scene.meteors = [{active: true, delay: 0, progress: 10, startX: 100, startY: 20,
  dx: 1, dy: 0, travel: 100, len: 20, strokeWidth: 2, color: '#a4c2dc'}];
WeatherSceneRenderer.paintScene(ctx, scene);
const arcs = ops.filter(op => op[0] === 'arc');
const strokes = ops.filter(op => op[0] === 'stroke');
console.log(JSON.stringify({
  starCount: arcs.length - 1,
  firstStar: arcs[0],
  meteorHead: arcs[arcs.length - 1],
  strokes: strokes.length,
  firstStroke: strokes[0],
  lastStroke: strokes[strokes.length - 1]
}));
""")
        self.assertEqual(out["starCount"], 34)
        self.assertEqual(out["firstStar"][1:6], [0, 0, 0.9, 0, 6.283185307179586])
        self.assertEqual(out["firstStar"][0], "arc")
        self.assertEqual(out["meteorHead"][1:5], [110, 20, 0.9, 0])
        self.assertEqual(out["strokes"], 8)
        self.assertEqual(out["firstStroke"][0], "stroke")
        self.assertEqual(out["firstStroke"][2], 4.8)
        self.assertTrue(out["firstStroke"][1].startswith("rgba(164,194,220,"))
        self.assertTrue(out["lastStroke"][1].startswith("rgba(164,194,220,"))

    def test_storm_clouds_lightning_and_rain_order(self):
        out = run_renderer("""
const {ctx, ops} = makeCtx();
const scene = baseScene();
scene.weatherType = 'storm';
scene.isRainScene = true;
scene.hasCloudBands = true;
scene.cloudBands = [{offset: 10, height: 60, arch: 70, toneIndex: 0}];
scene.lightningStrikes = [{points: [{x: 10, y: 0}, {x: 12, y: 100}, {x: 8, y: 200}],
  age: 0, duration: 1, strokeWidth: 3.4}];
WeatherSceneRenderer.paintScene(ctx, scene);
const kinds = ops.filter(op => ['fillRect', 'quadraticCurveTo', 'stroke', 'fill'].includes(op[0]));
console.log(JSON.stringify({
  ops: ops.map(op => op[0]),
  flash: ops.find(op => op[0] === 'fillRect'),
  quadratic: ops.filter(op => op[0] === 'quadraticCurveTo'),
  firstFill: ops.find(op => op[0] === 'fill'),
  fills: ops.filter(op => op[0] === 'fill'),
  lightningStroke: ops.find(op => op[0] === 'stroke' && op[1] === 'rgba(255,255,255,1)')
}));
""")
        kinds = out["ops"]
        self.assertIn("fillRect", kinds)
        self.assertLess(kinds.index("fillRect"), kinds.index("quadraticCurveTo"))
        self.assertLess(kinds.index("quadraticCurveTo"), kinds.index("fill"))
        self.assertEqual(out["flash"], ["fillRect", 0, 0, 320, 200, "rgba(255,255,255,0.22)"])
        self.assertEqual(len(out["quadratic"]), 4)
        self.assertEqual(out["quadratic"][0], ["quadraticCurveTo", 650, 30, 330, 60])
        self.assertEqual(out["firstFill"][1], "#f0efed")
        self.assertEqual(out["fills"][1], ["fill", "rgba(106,112,120,0.18)"])
        self.assertEqual(out["lightningStroke"], ["stroke", "rgba(255,255,255,1)", 3.4])

    def test_rain_drops_splashes_and_snow_particles(self):
        out = run_renderer("""
const {ctx, ops} = makeCtx();
const splashSamples = [{x: 0, y: 0, len: 0}, {x: 5, y: 5, len: 7}, {x: 10, y: 0, len: 14}];
const scene = baseScene();
scene.weatherType = 'rain';
scene.isRainScene = true;
scene.hasCloudBands = true;
scene.cloudBands = [{offset: 0, height: 50, arch: 60, toneIndex: 0}];
scene.rainLayers = [[{x: 160, width: 1.5, len: 14, age: 0.7, delay: 0.2, duration: 1}], [], []];
scene.splashes = [{x: 100, y: 200, segmentLength: 6, duration: 0.7, age: 0.35,
  color: '#0000ff', samples: splashSamples, totalLength: 14}];
scene.hasSnowScene = true;
scene.snowflakes = [{age: 1, x: 50, y: 0, endY: 100, fallInverse: 1 / 5, swayTarget: 0,
  swayFactor: Math.PI / 3, radiusBase: 5, alphaBase: 0.6}];
WeatherSceneRenderer.paintScene(ctx, scene);
const strokes = ops.filter(op => op[0] === 'stroke');
const arcs = ops.filter(op => op[0] === 'arc');
const moves = ops.filter(op => op[0] === 'moveTo');
const lines = ops.filter(op => op[0] === 'lineTo');
console.log(JSON.stringify({
  strokes, arcs, moves, lines,
  fills: ops.filter(op => op[0] === 'fill'),
  globalAlpha: ctx.globalAlpha
}));
""")
        self.assertEqual(out["strokes"][0], ["stroke", "rgba(0,0,255,1)", 1.5])
        self.assertEqual(out["moves"][0][:2], ["moveTo", 160])
        self.assertAlmostEqual(out["moves"][0][2], 39.5)
        self.assertEqual(out["lines"][0][:2], ["lineTo", 160])
        self.assertAlmostEqual(out["lines"][0][2], 53.5)
        self.assertEqual(out["moves"][-1], ["moveTo", 105, 205])
        self.assertAlmostEqual(out["lines"][-1][1], 109.28571428571429)
        self.assertAlmostEqual(out["lines"][-1][2], 200.71428571428572)
        self.assertEqual(len(out["lines"]), 3)
        self.assertEqual(out["strokes"][1], ["stroke", "rgba(0,0,255,1)", 1])
        self.assertEqual(out["arcs"], [["arc", 50, 20, 5, 0, 6.283185307179586]])
        self.assertEqual(out["globalAlpha"], 1)

    def test_cloud_fill_index_palette(self):
        out = run_renderer("""
const palette = {cloud1: '#1', cloud2: '#2', cloud3: '#3'};
console.log(JSON.stringify([0, 1, 2, 3].map(i => WeatherSceneRenderer.cloudFillColor(i, palette))));
""")
        self.assertEqual(out, ["#1", "#2", "#3", "#3"])


if __name__ == "__main__":
    unittest.main()
