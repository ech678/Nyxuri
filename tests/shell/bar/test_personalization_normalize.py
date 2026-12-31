import json
import subprocess
import unittest
from pathlib import Path

from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SERVICES = REPO / "shell" / "services"
NORMALIZE_JS = SERVICES / "PersonalizationNormalize.js"


def run_normalize(expr):
    lines = NORMALIZE_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    script = "\n".join(lines) + "\n" + expr
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class PersonalizationNormalizeTest(unittest.TestCase):
    def test_options_transitions_and_bezier(self):
        out = run_normalize("""
const opts = [{value: "a"}, {value: "b"}];
console.log(JSON.stringify({
  exists: [optionExists(opts, "a"), optionExists(opts, "z")],
  option: [normalizedOption(opts, "b", "x"), normalizedOption(opts, "z", "x")],
  transition: [normalizedTransition([{value: "fade"}], "fade"), normalizedTransition([{value: "fade"}], "bad")],
  easing: normalizedEasingMode([{value: "sine"}], "bad"),
  edge: normalizedEdgePosition([{value: "top"}], "bad"),
  included: [normalizedIncluded(["fade", "wipe"], ["wipe", "wipe", "bad"]), normalizedIncluded(["fade", "wipe"], []), normalizedIncluded(["fade"], null)],
  bezier: [normalizedBezier([0.1, 0.2, 0.3, 0.4]), normalizedBezier([0.1, "bad", 0.3, 0.4, 0.5, 0.6]), normalizedBezier(null)]
}));
""")
        self.assertEqual(out["exists"], [True, False])
        self.assertEqual(out["option"], ["b", "x"])
        self.assertEqual(out["transition"], ["fade", "fade"])
        self.assertEqual(out["easing"], "customBezier")
        self.assertEqual(out["edge"], "top")
        self.assertEqual(out["included"], [["wipe"], ["fade", "wipe"], ["fade"]])
        self.assertEqual(out["bezier"][0], [0.1, 0.2, 0.3, 0.4, 1, 1])
        self.assertEqual(out["bezier"][1], [0.1, 1.19, 0.3, 0.4, 0.5, 0.6])
        self.assertEqual(out["bezier"][2], [0.43, 1.19, 1, 0.4, 1, 1])

    def test_maps_and_bounded_numbers(self):
        out = run_normalize("""
const opts = [{value: "Fill"}, {value: "Stretch"}];
const ctl = normalizedCursorTheme("  Adwaita  ");
console.log(JSON.stringify({
  clone: cloneMap({a: 1}),
  strings: normalizedStringMap({a: "x", b: 2, c: null}),
  cursor: [ctl, normalizedCursorTheme("ba\\nd"), normalizedCursorTheme("x".repeat(300)), normalizedCursorTheme(5)],
  templates: normalizedMatugenTemplates({ok: true, quickshell: true, "a.b": false, "bad id": true, no: 1}),
  fills: normalizedFillModeMap({a: "Stretch", b: "Nope"}, opts),
  unique: [uniqueStrings([" a ", "a", "", null, "b"], false), uniqueStrings(["A", "a", " B "], true)],
  clamped: [clampedInt("12.6", 0, 10, 4), clampedInt("bad", 0, 10, 4)],
  arrays: [arraysEqual([1, 2], [1, 2]), arraysEqual([1], [1, 2]), arraysEqual([1, 2], [2, 1]), arraysEqual(null, [])],
  duration: [normalizedDurationMs("1200", 9), normalizedDurationMs("bad", 9), normalizedDurationMs(99999, 9), normalizedDurationMs("", 9)],
  ints: [normalizedBoundedInt("12", 0, 0, 10), normalizedBoundedInt("bad", 4, 0, 10), normalizedBoundedInt(null, 4, 0, 10)],
  reals: [normalizedBoundedReal("0.5", 0, 0, 1), normalizedBoundedReal("-2", 0, 0, 1), normalizedBoundedReal("bad", 0.25, 0, 1)]
}));
""")
        self.assertEqual(out["clone"], {"a": 1})
        self.assertEqual(out["strings"], {"a": "x"})
        self.assertEqual(out["cursor"], ["Adwaita", "", "", ""])
        self.assertEqual(out["templates"], {"ok": True, "a.b": False})
        self.assertEqual(out["fills"], {"a": "Stretch", "b": "Fill"})
        self.assertEqual(out["unique"], [["a", "b"], ["A", "B"]])
        self.assertEqual(out["clamped"], [10, 4])
        self.assertEqual(out["arrays"], [True, False, False, False])
        self.assertEqual(out["duration"], [1200, 9, 5000, 9])
        self.assertEqual(out["ints"], [10, 4, 4])
        self.assertEqual(out["reals"], [0.5, 0, 0.25])

    def test_clock_axes_digits_and_hot_corners(self):
        out = run_normalize("""
const axisDefaults = {wght: 400, wdth: 100, opsz: 20, GRAD: 0, ROND: 0, slnt: 0};
const axisMin = {wght: 100, wdth: 50, opsz: 8, GRAD: -100, ROND: 0, slnt: -10};
const axisMax = {wght: 900, wdth: 150, opsz: 100, GRAD: 100, ROND: 100, slnt: 10};
const digitDefaults = {
  h0: {x: 0, y: 0, rotation: 0, colorRole: "primary", customColor: ""},
  h1: {x: 1, y: 1, rotation: 1, colorRole: "inversePrimary", customColor: ""},
  separator: {x: 2, y: 2, rotation: 2, colorRole: "primary", customColor: ""},
  m0: {x: 3, y: 3, rotation: 3, colorRole: "primary", customColor: ""},
  m1: {x: 4, y: 4, rotation: 4, colorRole: "primary", customColor: ""},
  ap: {x: 5, y: 5, rotation: 5, colorRole: "primary", customColor: ""},
  periodM: {x: 6, y: 6, rotation: 6, colorRole: "primary", customColor: ""}
};
console.log(JSON.stringify({
  axes: normalizedHorizontalClockAxes({wght: 999, wdth: 10, nope: 1}, axisDefaults, axisMin, axisMax),
  digits: normalizedHorizontalClockDigits({h0: {x: 9, y: -9, rotation: 99, colorRole: "custom", customColor: "#AABBCC"}, h1: {colorRole: "custom", customColor: "bad"}}, digitDefaults),
  corners: normalizedHotCornerActions({"top-left": "dashboard:info", "top-right": "bad"}, ["top-left", "top-right", "bottom-left", "bottom-right"], ["disabled", "overview", "dashboard:info"]),
  commands: normalizedBarCommandList([" echo hi ", "", null, "ls"])
}));
""")
        self.assertEqual(out["axes"], {"wght": 900, "wdth": 50, "opsz": 20, "GRAD": 0, "ROND": 0, "slnt": 0})
        self.assertEqual(out["digits"]["h0"], {"x": 8, "y": -6, "rotation": 12, "colorRole": "custom", "customColor": "#aabbcc"})
        self.assertEqual(out["digits"]["h1"], {"x": 1, "y": 1, "rotation": 1, "colorRole": "inversePrimary", "customColor": ""})
        self.assertEqual(out["corners"], {"top-left": "dashboard:info", "top-right": "disabled", "bottom-left": "disabled", "bottom-right": "disabled"})
        self.assertEqual(out["commands"], ["echo hi", "ls"])

    def test_config_uses_the_normalize_library(self):
        source = read_personalization(SERVICES / "PersonalizationConfig.qml")
        self.assertIn('import "PersonalizationNormalize.js" as Normalize', source)
        self.assertIn("return Normalize.normalizedBezier(raw);", source)
        self.assertIn("return Normalize.normalizedBarCommandList(raw);", source)
        self.assertIn("root.settingsPanelStyle = Normalize.normalizedOption(", source)


if __name__ == "__main__":
    unittest.main()
