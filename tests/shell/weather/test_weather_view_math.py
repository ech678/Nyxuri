import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
DASH = REPO / "shell" / "plugins" / "sidebars" / "dashboard" / "weather"
VIEW = DASH / "WeatherView.qml"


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


def run_view_math(expr):
    script = (
        "const WeatherChartMath = (() => {\n" + load_lib(DASH / "WeatherChartMath.js") + "\n"
        "return {finiteNumber}; })();\n"
        "const WeatherViewMath = (() => {\n" + load_lib(DASH / "WeatherViewMath.js") + "\n"
        "return {fmtSpeed, fmtPercent, fmtDistance, uvIndexBucket, windAccent, directionLabel, uvLevel, humidityWaveAccent, visibilityDescription, aqiLevelName, precipitationValueText, precipitationDescriptionText}; })();\n"
        "const {fmtSpeed, fmtPercent, fmtDistance, uvIndexBucket, windAccent, directionLabel, uvLevel, humidityWaveAccent, visibilityDescription, aqiLevelName, precipitationValueText, precipitationDescriptionText} = WeatherViewMath;\n"
        "const tr = s => 'T:' + s;\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class WeatherViewMathTest(unittest.TestCase):
    def test_formatting_uv_wind_and_direction(self):
        out = run_view_math("""
console.log(JSON.stringify({
  speeds: [fmtSpeed(3.14159), fmtSpeed(0), fmtSpeed(NaN), fmtSpeed(Infinity)],
  percents: [fmtPercent(62.4), fmtPercent(0), fmtPercent(Infinity), fmtPercent(null)],
  distances: [fmtDistance(1500), fmtDistance(0), fmtDistance(NaN), fmtDistance(99999)],
  uvBuckets: [-1, 0, 2.99, 3, 5.99, 6, 7.99, 8, 10.99, 11, 100].map(uvIndexBucket),
  wind: [NaN, 0, 3.99, 4, 5.99, 6, 7.99, 8, 9.99, 10, 11.99, 12].map(windAccent),
  dirs: [NaN, 0, 22.4, 22.5, 67.4, 67.5, 112.4, 112.5, 157.4, 157.5, 202.4, 202.5, 247.4, 247.5, 292.4, 292.5, 337.4, 337.5, 360, -10, 725].map(directionLabel),
  uvLevels: [NaN, 0, 2.99, 3, 5.99, 6, 7.99, 8, 10.99, 11].map(v => uvLevel(v, tr)),
  humidity: humidityWaveAccent(),
  visibility: [NaN, 0, 999, 1000, 2999, 3000, 5999, 6000, 9999, 10000, 15999, 16000].map(v => visibilityDescription(v, tr)),
  aqi: [-1, 0, 1, 2, 3, 4, 5, 6].map(v => aqiLevelName(v, tr))
}));
""")
        self.assertEqual(out["speeds"], ["3.1 m/s", "0.0 m/s", "--", "--"])
        self.assertEqual(out["percents"], ["62%", "0%", "--", "--"])
        self.assertEqual(out["distances"], ["1.5 km", "0.0 km", "--", "100.0 km"])
        self.assertEqual(out["uvBuckets"], [0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
        self.assertEqual(out["wind"], ["#4d8d7b", "#72d572", "#72d572", "#ffca28", "#ffca28", "#ffa726", "#ffa726", "#e52f35", "#e52f35", "#99004c", "#99004c", "#7e0023"])
        self.assertEqual(out["dirs"], ["--", "N", "N", "NE", "NE", "E", "E", "SE", "SE", "S", "S", "SW", "SW", "W", "W", "NW", "NW", "N", "N", "N", "N"])
        self.assertEqual(out["uvLevels"], ["--", "T:Low", "T:Low", "T:Moderate", "T:Moderate", "T:High", "T:High", "T:Very high", "T:Very high", "T:Extreme"])
        self.assertEqual(out["humidity"], "#625985")
        self.assertEqual(out["visibility"], [
            "--", "T:Dense fog", "T:Dense fog", "T:Low visibility", "T:Low visibility",
            "T:Hazy", "T:Hazy", "T:Good visibility", "T:Good visibility", "T:Clear",
            "T:Clear", "T:Crystal clear",
        ])
        self.assertEqual(out["aqi"], ["--", "T:Excellent", "T:Good", "T:Poor", "T:Unhealthy", "T:Very unhealthy", "T:Hazardous", "--"])

    def test_precipitation_helpers(self):
        out = run_view_math("""
const snow = {snowCm: 2.5, rainMm: 0, precipitationMm: 1};
const rain = {snowCm: 0, rainMm: 3.2, precipitationMm: 3.2};
const mixed = {snowCm: 1, rainMm: 2, precipitationMm: 3};
const none = {snowCm: 0, rainMm: 0, precipitationMm: 0};
const missing = {};
const bad = {snowCm: "x", rainMm: NaN, precipitationMm: Infinity};
console.log(JSON.stringify({
  values: [snow, rain, mixed, none, missing, bad].map(precipitationValueText),
  day: [snow, rain, mixed, none, missing, bad].map(h => precipitationDescriptionText(h, 12, tr)),
  night: [snow, rain, mixed, none, missing, bad].map(h => precipitationDescriptionText(h, 20, tr)),
  boundaries: [5, 16, 17].map(h => precipitationDescriptionText(mixed, h, tr))
}));
""")
        self.assertEqual(out["values"], ["2.5 cm", "3.2 mm", "3.0 mm", "0.0 mm", "--", "--"])
        self.assertEqual(out["day"], [
            "T:Total daytime snowfall", "T:Total daytime rainfall",
            "T:Total daytime precipitation", "T:Total daytime precipitation",
            "T:Total daytime precipitation", "T:Total daytime precipitation",
        ])
        self.assertEqual(out["night"], [
            "T:Total nighttime snowfall", "T:Total nighttime rainfall",
            "T:Total nighttime precipitation", "T:Total nighttime precipitation",
            "T:Total nighttime precipitation", "T:Total nighttime precipitation",
        ])
        self.assertEqual(out["boundaries"], [
            "T:Total daytime precipitation", "T:Total daytime precipitation", "T:Total nighttime precipitation",
        ])

    def test_view_delegates_to_math_module(self):
        view = VIEW.read_text(encoding="utf-8")
        self.assertIn('import "WeatherViewMath.js" as WeatherViewMath', view)
        for call in (
            "return WeatherViewMath.fmtSpeed(ms);",
            "return WeatherViewMath.fmtPercent(value);",
            "return WeatherViewMath.fmtDistance(meters);",
            "return WeatherViewMath.uvLevel(value, text => I18n.tr(text));",
            "return WeatherViewMath.uvIndexBucket(value);",
            "return WeatherViewMath.windAccent(ms);",
            "return WeatherViewMath.directionLabel(degree);",
            "return WeatherViewMath.precipitationValueText(root.activeHalfDay());",
            "return WeatherViewMath.precipitationDescriptionText(root.activeHalfDay(), root.currentHour(), text => I18n.tr(text));",
            "return WeatherViewMath.humidityWaveAccent();",
            "return WeatherViewMath.visibilityDescription(meters, text => I18n.tr(text));",
            "return WeatherViewMath.aqiLevelName(level, text => I18n.tr(text));",
        ):
            self.assertIn(call, view)


if __name__ == "__main__":
    unittest.main()
