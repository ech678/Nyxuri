import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
MATH = REPO / "shell" / "plugins" / "sidebars" / "dashboard" / "weather" / "WeatherSceneMath.js"
BACKGROUND = REPO / "shell" / "plugins" / "sidebars" / "dashboard" / "weather" / "WeatherBackground.qml"


def run_scene(expr):
    lines = MATH.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "classifyWeatherType", "classifyWindy", "visualWeatherType",
        "hasMeteorScene", "meteorSlotCount", "meteorRespawnDelay", "meteorColors",
        "hasLeafScene", "leafColors", "leafFlightBounds", "nextLeafSpawnInterval",
        "randomLightningDelay", "alphaColor",
        "scenePalette",
        "makeMeteorState", "makeLeafState", "hasSnowScene",
        "activeSnowflakeTargetCount", "snowFloorY", "configureSnowflake",
        "makeSnowflake", "isRainScene", "cloudBandCount", "hasCloudBands",
        "rainStrokeColor", "rainTargetCount", "cloudSpeedFactor",
        "makeLightningStrike", "cloudProfile", "cloudSourceIndex",
        "driftBaseSpeed", "quadraticPoint", "makeQuadraticSamples",
        "sampleAtLength", "rainDropTop", "makeRainDrop", "makeSplash",
    ]
    script = (
        "const WeatherSceneMath = (() => {\n" + "\n".join(lines) + "\nreturn {"
        + ",".join(names) + "}; })();\nconst {"
        + ",".join(names) + "} = WeatherSceneMath;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class WeatherSceneMathTest(unittest.TestCase):
    def test_scene_palette_is_derived_from_visual_weather_and_night(self):
        out = run_scene("""
console.log(JSON.stringify({
  clearDay: scenePalette("clear", false, false),
  clearNight: scenePalette("clear", false, true),
  partlyDay: scenePalette("partly", false, false),
  windyClear: scenePalette("clear", true, false),
  overcastNight: scenePalette("overcast", false, true),
  rainDay: scenePalette("rain", false, false),
  snowNight: scenePalette("snow", false, true),
  stormDay: scenePalette("storm", false, false),
  unknown: scenePalette("unknown", false, false)
}));
""")
        self.assertEqual(out["clearDay"], {
            "top": "#7fc5e5", "mid": "#dde7ec", "bottom": "#f7fbfd", "glow": "#fff6cd",
            "cloud1": "#f0efed", "cloud2": "#e0dfdd", "cloud3": "#cecdcb", "particle": "#fff2c0",
        })
        self.assertEqual(out["clearDay"], out["partlyDay"])
        self.assertNotEqual(out["clearDay"], out["clearNight"])
        self.assertEqual(out["windyClear"], {
            "top": "#9aadb9", "mid": "#c8d2d8", "bottom": "#eef3f5", "glow": "#f7fafb",
            "cloud1": "#ecebea", "cloud2": "#dddcd9", "cloud3": "#cbc9c6", "particle": "#eaf0f5",
        })
        self.assertEqual(out["overcastNight"]["top"], "#53657a")
        self.assertEqual(out["rainDay"]["top"], "#a5b7d2")
        self.assertEqual(out["snowNight"]["top"], "#566d91")
        self.assertEqual(out["stormDay"]["top"], "#78879a")
        self.assertEqual(out["unknown"]["top"], "#86a0b5")

    def test_classification_and_scene_gates(self):
        out = run_scene("""
console.log(JSON.stringify({
  types: [
    classifyWeatherType(95, "cloud"),
    classifyWeatherType(0, "weather-thunderstorm"),
    classifyWeatherType(73, "cloud"),
    classifyWeatherType(0, "weather-snow"),
    classifyWeatherType(61, "cloud"),
    classifyWeatherType(0, "weather-rain"),
    classifyWeatherType(82, "cloud"),
    classifyWeatherType(0, "clear"),
    classifyWeatherType(1, "cloud"),
    classifyWeatherType(2, "cloud"),
    classifyWeatherType(45, "cloud"),
    classifyWeatherType(3, "cloud"),
    classifyWeatherType(999, "cloud")
  ],
  windy: [
    classifyWindy("clear", 8.0, 0),
    classifyWindy("clear", 0, 7.9),
    classifyWindy("rain", 20, 20),
    classifyWindy("partly", NaN, 9),
    classifyWindy("overcast", NaN, NaN)
  ],
  visual: [
    visualWeatherType("clear", true),
    visualWeatherType("clear", false),
    visualWeatherType("rain", true),
    visualWeatherType("partly", true)
  ],
  meteor: [hasMeteorScene(true, "clear", false), hasMeteorScene(true, "clear", true), hasMeteorScene(false, "clear", false), hasMeteorScene(true, "partly", false)],
  leaf: [hasLeafScene(true, "clear"), hasLeafScene(true, "overcast"), hasLeafScene(true, "rain"), hasLeafScene(false, "clear")],
  slots: meteorSlotCount(),
  meteorColors: meteorColors(),
  leafColors: leafColors(),
  bounds: [leafFlightBounds(0), leafFlightBounds(200), leafFlightBounds(80)],
  alpha: [alphaColor("#7fc5e5", 0.5), alphaColor("112233", 1)],
  lightning: [randomLightningDelay(), randomLightningDelay()],
  respawn: [meteorRespawnDelay(true), meteorRespawnDelay(false)],
  leafInterval: [nextLeafSpawnInterval(), nextLeafSpawnInterval()]
}));
""")
        self.assertEqual(out["types"], [
            "storm", "storm", "snow", "snow", "rain", "rain", "rain",
            "clear", "partly", "partly", "overcast", "overcast", "storm",
        ])
        self.assertEqual(out["windy"], [True, False, False, True, False])
        self.assertEqual(out["visual"], ["overcast", "clear", "rain", "overcast"])
        self.assertEqual(out["meteor"], [True, False, False, False])
        self.assertEqual(out["leaf"], [True, True, False, False])
        self.assertEqual(out["slots"], 3)
        self.assertEqual(out["meteorColors"], ["#d2f7ff", "#d0e9ff", "#afd0ec", "#a4c2dc", "#ecead5", "#f0dc97"])
        self.assertEqual(out["leafColors"], ["#76993E", "#4A5E23", "#6D632F"])
        self.assertEqual(out["bounds"], [
            {"top": 0, "bottom": 120, "span": 120},
            {"top": 0, "bottom": 200, "span": 200},
            {"top": 0, "bottom": 120, "span": 120},
        ])
        self.assertEqual(out["alpha"], ["rgba(127,197,229,0.5)", "rgba(17,34,51,1)"])
        self.assertTrue(all(0.08 <= v <= 6.0 for v in out["lightning"]))
        self.assertTrue(1.0 <= out["respawn"][0] <= 7.0)
        self.assertTrue(5.0 <= out["respawn"][1] <= 17.0)
        self.assertTrue(all(260 <= v <= 680 for v in out["leafInterval"]))

    def test_scene_state_factories_are_deterministic(self):
        out = run_scene("""
Math.random = () => 0.5;
const meteor = makeMeteorState(3.5, 320, 200);
const leaf = makeLeafState(6, 320, 200);
const snow = makeSnowflake(undefined, 320, 200, 200, false);
const snowAged = makeSnowflake(2.5, 320, 200, 200, false);
const flake = {};
configureSnowflake(flake, undefined, 320, 200, 200, true);
const strike = makeLightningStrike(320, 200);
const profile0 = cloudProfile(0, 320);
const profile2 = cloudProfile(2, 320);
const profileClamp = cloudProfile(9, 320);
const dropStorm = makeRainDrop("storm", 320);
const dropRain = makeRainDrop("rain", 320);
const splashStorm = makeSplash(123, "storm", 320, 200, 200, "#abc");
const splashRain = makeSplash(123, "rain", 320, 200, 200, "#def");
console.log(JSON.stringify({
  meteor, leaf, snow, snowAged, flake,
  strike: {points: strike.points.length, first: strike.points[0], last: strike.points[strike.points.length - 1], age: strike.age, duration: strike.duration, strokeWidth: strike.strokeWidth},
  invalidStrike: [makeLightningStrike(0, 200), makeLightningStrike(320, 0)],
  profiles: [profile0, profile2, profileClamp],
  drops: [dropStorm, dropRain],
  splashes: [splashStorm, splashRain].map(s => ({x: s.x, y: s.y, segmentLength: s.segmentLength, duration: s.duration, age: s.age, color: s.color, points: s.samples.length, first: s.samples[0], last: s.samples[s.samples.length - 1], totalLength: s.totalLength})),
  snowFloor: [snowFloorY(undefined, 200, 200, false), snowFloorY(5, 200, 200, false), snowFloorY(5, 200, 200, true)],
  speedFactors: [-1, 0, 1, 2, 9].map(cloudSpeedFactor)
}));
""")
        self.assertEqual(out["meteor"]["active"], False)
        self.assertEqual(out["meteor"]["delay"], 3.5)
        self.assertEqual(out["meteor"]["startX"], 224)
        self.assertEqual(out["meteor"]["startY"], -18)
        self.assertEqual(out["meteor"]["travel"], 126)
        self.assertAlmostEqual(out["meteor"]["len"], 44.95)
        self.assertAlmostEqual(out["meteor"]["strokeWidth"], 2.5875)
        self.assertEqual(out["meteor"]["color"], "#a4c2dc")
        self.assertEqual(out["leaf"], {
            "leafId": 6, "scale": 0.75, "color": "#4A5E23",
            "startRotation": 90, "endRotation": 180,
            "x0": -100, "y0": 150, "x1": 160, "y1": 125, "x2": 370, "y2": 150,
        })
        self.assertEqual(out["snow"]["age"], 0)
        self.assertEqual(out["snowAged"]["age"], 2.5)
        for flake in (out["snow"], out["snowAged"]):
            self.assertEqual(flake["x"], 160)
            self.assertEqual(flake["y"], -10)
            self.assertEqual(flake["endY"], 196.25)
            self.assertEqual(flake["swayTarget"], 0)
            self.assertEqual(flake["fallDuration"], 5.5)
            self.assertAlmostEqual(flake["fallInverse"], 1 / 5.5)
            self.assertEqual(flake["radiusBase"], 3.75)
            self.assertAlmostEqual(flake["alphaBase"], 0.655)
        self.assertEqual(out["flake"]["x"], 160)
        self.assertEqual(out["flake"]["y"], -10)
        self.assertEqual(out["flake"]["radiusBase"], 3.75)
        self.assertAlmostEqual(out["flake"]["alphaBase"], 0.655)
        self.assertEqual(out["flake"]["endY"], 207.5)
        self.assertEqual(out["strike"], {
            "points": 21, "first": {"x": 160, "y": 0}, "last": {"x": 160, "y": 200},
            "age": 0, "duration": 1, "strokeWidth": 3.4,
        })
        self.assertEqual(out["invalidStrike"], [None, None])
        for index, profile in enumerate(out["profiles"]):
            expected = [(81.6, 141.12, 1), (129.6, 189.12, 0.48), (129.6, 189.12, 0.48)][index]
            self.assertEqual(profile["y"], 0)
            self.assertAlmostEqual(profile["h"], expected[0])
            self.assertAlmostEqual(profile["arch"], expected[1])
            self.assertEqual(profile["speed"], expected[2])
        self.assertEqual(out["drops"][0], {"layerIndex": 1, "drop": {"x": 160, "width": 1.5, "len": 35, "age": 0, "delay": 0.5, "duration": 1}})
        self.assertEqual(out["drops"][1], {"layerIndex": 1, "drop": {"x": 160, "width": 1.5, "len": 14, "age": 0, "delay": 0.5, "duration": 1}})
        self.assertEqual(out["splashes"][0]["x"], 123)
        self.assertEqual(out["splashes"][0]["y"], 200)
        self.assertEqual(out["splashes"][0]["segmentLength"], 30)
        self.assertEqual(out["splashes"][0]["duration"], 0.7)
        self.assertEqual(out["splashes"][0]["color"], "#abc")
        self.assertEqual(out["splashes"][0]["points"], 21)
        self.assertEqual(out["splashes"][0]["first"], {"x": 0, "y": 0, "len": 0})
        self.assertEqual(out["splashes"][0]["last"]["x"], 0)
        self.assertEqual(out["splashes"][0]["last"]["y"], 80)
        self.assertAlmostEqual(out["splashes"][0]["last"]["len"], out["splashes"][0]["totalLength"])
        self.assertEqual(out["splashes"][0]["totalLength"], out["splashes"][0]["totalLength"])
        self.assertEqual(out["splashes"][1]["segmentLength"], 20)
        self.assertEqual(out["splashes"][1]["duration"], 0.5)
        self.assertEqual(out["snowFloor"], [200, 195, 210])
        self.assertEqual(out["speedFactors"], [1, 1, 0.72, 0.48, 0.48])

    def test_geometry_predicates_and_rain_drop_top(self):
        out = run_scene("""
const samples = makeQuadraticSamples(0, 0, 10, -20, 40, 5);
const drop = {age: 0.6, delay: 0.2, duration: 1, len: 14};
const types = ["clear", "partly", "overcast", "rain", "storm", "snow"];
console.log(JSON.stringify({
  points: [0, 0.25, 0.5, 1].map(t => quadraticPoint(0, 0, 10, -20, 40, 5, t)),
  samples: {count: samples.points.length, first: samples.points[0], last: samples.points[samples.points.length - 1], totalLength: samples.totalLength},
  sampled: [
    sampleAtLength([], 10),
    sampleAtLength(samples.points, 0),
    sampleAtLength(samples.points, samples.totalLength / 2),
    sampleAtLength(samples.points, samples.totalLength),
    sampleAtLength(samples.points, samples.totalLength + 100)
  ],
  tops: [
    rainDropTop({age: 0.1, delay: 0.2, duration: 1, len: 14}, 200),
    rainDropTop({age: 0.2, delay: 0.2, duration: 1, len: 14}, 200),
    rainDropTop({age: 0.7, delay: 0.2, duration: 1, len: 14}, 200),
    rainDropTop({age: 2.0, delay: 0.2, duration: 1, len: 14}, 200)
  ],
  rain: types.map(t => [isRainScene(t), rainStrokeColor(t), rainTargetCount(t), cloudBandCount(t, false), cloudBandCount(t, true), hasCloudBands(t, false), driftBaseSpeed(false, t), driftBaseSpeed(true, t), cloudSourceIndex(0, t, false), hasSnowScene(t), activeSnowflakeTargetCount(t, 10)]),
  sourceClear: cloudSourceIndex(2, "clear", false)
}));
""")
        self.assertEqual(out["points"], [
            {"x": 0, "y": 0},
            {"x": 6.25, "y": -7.1875},
            {"x": 15, "y": -8.75},
            {"x": 40, "y": 5},
        ])
        self.assertEqual(out["samples"]["count"], 21)
        self.assertEqual(out["samples"]["first"], {"x": 0, "y": 0, "len": 0})
        self.assertEqual(out["samples"]["last"], {"x": 40, "y": 5, "len": out["samples"]["totalLength"]})
        self.assertEqual(out["sampled"][0], {"x": 0, "y": 0})
        self.assertEqual(out["sampled"][1], {"x": 0, "y": 0})
        self.assertGreater(out["sampled"][2]["x"], 0)
        self.assertLess(out["sampled"][2]["x"], 40)
        self.assertAlmostEqual(out["sampled"][3]["x"], 40)
        self.assertAlmostEqual(out["sampled"][4]["x"], 40)
        self.assertEqual(out["tops"][0], -14)
        self.assertEqual(out["tops"][1], -14)
        self.assertAlmostEqual(out["tops"][2], 39.5)
        self.assertEqual(out["tops"][3], 200)
        self.assertEqual(out["rain"], [
            [False, "#0000ff", 20, 0, 3, False, 0, 0.25, 1, False, 0],
            [False, "#0000ff", 20, 2, 3, True, 0.12, 0.25, 0, False, 0],
            [False, "#0000ff", 20, 3, 3, True, 0.12, 0.25, 0, False, 0],
            [True, "#0000ff", 20, 3, 3, True, 0.12, 0.25, 0, False, 0],
            [True, "#d7deec", 60, 3, 3, True, 0.12, 0.25, 0, False, 0],
            [False, "#0000ff", 20, 3, 3, True, 0.12, 0.25, 0, True, 10],
        ])
        self.assertEqual(out["sourceClear"], 3)

    def test_background_delegates_to_scene_math(self):
        background = BACKGROUND.read_text(encoding="utf-8")
        self.assertIn('import "WeatherSceneMath.js" as WeatherSceneMath', background)
        for call in (
            "return WeatherSceneMath.classifyWeatherType(root.weatherCode, root.iconName);",
            "return WeatherSceneMath.classifyWindy(type, root.windSpeedMs, root.windGustsMs);",
            "return WeatherSceneMath.visualWeatherType(root.weatherType, root.windy);",
            "return WeatherSceneMath.hasMeteorScene(root.night, root.weatherType, root.windy);",
            "return WeatherSceneMath.hasLeafScene(root.windy, root.weatherType);",
            "return WeatherSceneMath.leafFlightBounds(leafLayer.height);",
            "return WeatherSceneMath.alphaColor(hex, alpha);",
            "return WeatherSceneMath.makeMeteorState(delaySeconds, width, height);",
            "const state = WeatherSceneMath.makeLeafState(nextLeafId + 1, leafLayer.width, leafLayer.height);",
            "return WeatherSceneMath.makeSnowflake(ageOverride, width, height, rainBounceY, fullCardParticleBounds);",
            "const strike = WeatherSceneMath.makeLightningStrike(width, height);",
            "const created = WeatherSceneMath.makeRainDrop(weatherType, width);",
            "splashes.push(WeatherSceneMath.makeSplash(x, weatherType, width, height, rainBounceY, stroke));",
        ):
            self.assertIn(call, background)
        self.assertNotIn('const name = (root.iconName || "").toLowerCase();', background)


if __name__ == "__main__":
    unittest.main()
