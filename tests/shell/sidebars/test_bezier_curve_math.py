import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
WALLPAPER = REPO / "shell" / "plugins" / "wallpaper"
MATH = WALLPAPER / "BezierCurveMath.js"
EDITOR = WALLPAPER / "BezierCurveLayerEditor.qml"


def run_curve(expr):
    lines = MATH.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "clamp", "defaultCurve", "normalizeCurve", "dimensionValue",
        "dimensionWithinUnit", "dimensionMonotonicIncreasing", "dimensionAllowed",
        "curveWithinUnit", "constrainedDimension", "constrainControlPoint",
        "safeCurve", "formatNumber", "curveText", "parseCurveText",
        "cubicCoord", "pointForCurve",
    ]
    script = (
        "const BezierCurveMath = (() => {\n" + "\n".join(lines) + "\nreturn {"
        + ",".join(names) + "}; })();\nconst {"
        + ",".join(names) + "} = BezierCurveMath;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class BezierCurveMathTest(unittest.TestCase):
    def test_normalize_bounds_format_and_parse(self):
        out = run_curve("""
console.log(JSON.stringify({
  defaults: defaultCurve(),
  clamp: [clamp(5, 0, 1), clamp(-2, 0, 1), clamp(0.5, 0, 1)],
  normalize: [
    normalizeCurve(null),
    normalizeCurve([0.1, 0.2]),
    normalizeCurve([0.1, 0.2, 0.3, 0.4, 9, 9]),
    normalizeCurve(["0.1", "bad", 0.3, 0.4, 1, 1])
  ],
  formats: [0.5, 1, 0.12345, 1.2, -0.5, 1.0004].map(formatNumber),
  texts: [curveText([0.43, 1.19, 1, 0.4, 1, 1]), curveText(null, defaultCurve()), curveText([0.5, 0.5, 0.5, 0.5])],
  parsed: [
    parseCurveText("0.43, 1.19, 1, 0.4"),
    parseCurveText(" 0.2 , 0.3 , 0.8 , 0.7 "),
    parseCurveText("1, 2, 3"),
    parseCurveText("a, b, c, d"),
    parseCurveText("9, 9, 9, 9"),
    parseCurveText("")
  ],
  safe: [safeCurve(null), safeCurve([9, 9, 9, 9]), safeCurve([0.2, 0.3, 0.8, 0.7, 1, 1])],
  valid: [
    curveWithinUnit(defaultCurve()),
    curveWithinUnit([9, 9, 9, 9]),
    dimensionWithinUnit(0.43, 1.0),
    dimensionWithinUnit(1, 0),
    dimensionWithinUnit(NaN, 1),
    dimensionMonotonicIncreasing(0.43, 1.0),
    dimensionMonotonicIncreasing(1, 0),
    dimensionMonotonicIncreasing(-0.5, 0),
    dimensionAllowed(0.43, 1.0, true),
    dimensionAllowed(-0.5, 0, false),
    dimensionValue(0.5, 0.43, 1.0)
  ]
}));
""")
        self.assertEqual(out["defaults"], [0.43, 1.19, 1.0, 0.4, 1, 1])
        self.assertEqual(out["clamp"], [1, 0, 0.5])
        self.assertEqual(out["normalize"], [
            [0.43, 1.19, 1, 0.4, 1, 1],
            [0.1, 0.2, 1, 0.4, 1, 1],
            [0.1, 0.2, 0.3, 0.4, 1, 1],
            [0.1, 1.19, 0.3, 0.4, 1, 1],
        ])
        self.assertEqual(out["formats"], ["0.5", "1", "0.123", "1.2", "-0.5", "1"])
        self.assertEqual(out["texts"], ["0.43, 1.19, 1, 0.4", "0.43, 1.19, 1, 0.4", "0.5, 0.5, 0.5, 0.5"])
        self.assertEqual(out["parsed"], [
            [0.43, 1.19, 1, 0.4, 1, 1],
            [0.2, 0.3, 0.8, 0.7, 1, 1],
            None, None, None, None,
        ])
        self.assertEqual(out["safe"], [
            [0.43, 1.19, 1, 0.4, 1, 1],
            [0.43, 1.19, 1, 0.4, 1, 1],
            [0.2, 0.3, 0.8, 0.7, 1, 1],
        ])
        self.assertEqual(out["valid"], [True, False, True, True, False, True, True, False, True, False, 0.66125])

    def test_constraint_solver_and_curve_points(self):
        out = run_curve("""
console.log(JSON.stringify({
  constrained: [
    constrainedDimension(0.43, 5, 1.0, true, true),
    constrainedDimension(1.0, -5, 0.43, false, true),
    constrainedDimension(0.43, 0.5, 1.0, true, true),
    constrainedDimension(0.43, NaN, 1.0, true, true),
    constrainedDimension(9, 0.5, 1.0, true, true),
    constrainedDimension(9, -5, 1.0, true, true)
  ],
  control0: constrainControlPoint(defaultCurve(), 0, 5, 5),
  control1: constrainControlPoint(defaultCurve(), 1, 5, 5),
  cubic: [cubicCoord(0, 0.43, 1.0), cubicCoord(0.5, 0.43, 1.0), cubicCoord(1, 0.43, 1.0)],
  point: pointForCurve(0.5, [0.43, 1.19], [1, 0.4])
}));
""")
        self.assertAlmostEqual(out["constrained"][0], 1.01015, places=4)
        self.assertAlmostEqual(out["constrained"][1], -0.32505, places=4)
        self.assertEqual(out["constrained"][2], 0.5)
        self.assertEqual(out["constrained"][3], 0.43)
        self.assertEqual(out["constrained"][4], 0.5)
        self.assertEqual(out["constrained"][5], 9)
        self.assertAlmostEqual(out["control0"][0], 1.01015, places=4)
        self.assertAlmostEqual(out["control0"][1], 1.89466, places=4)
        self.assertEqual(out["control0"][2:], [1, 0.4, 1, 1])
        self.assertEqual(out["control1"][:2], [0.43, 1.19])
        self.assertAlmostEqual(out["control1"][2], 1.0001, places=4)
        self.assertAlmostEqual(out["control1"][3], 0.97317, places=4)
        self.assertEqual(out["cubic"], [0, 0.66125, 1])
        self.assertEqual(out["point"], [0.66125, 0.72125])

    def test_editor_delegates_to_curve_math(self):
        editor = EDITOR.read_text(encoding="utf-8")
        self.assertIn('import "BezierCurveMath.js" as BezierCurveMath', editor)
        for call in (
            "return BezierCurveMath.clamp(value, minValue, maxValue);",
            "return BezierCurveMath.defaultCurve();",
            "return BezierCurveMath.normalizeCurve(source);",
            "return BezierCurveMath.dimensionWithinUnit(p1, p2);",
            "return BezierCurveMath.curveWithinUnit(curve);",
            "return BezierCurveMath.constrainedDimension(current, target, fixed, movingFirst, requireFunction);",
            "return BezierCurveMath.safeCurve(source);",
            "return BezierCurveMath.curveText(curve, workingCurve);",
            "return BezierCurveMath.parseCurveText(text);",
            "setDraftCurve(BezierCurveMath.constrainControlPoint(workingCurve, index, x, y));",
            "return BezierCurveMath.pointForCurve(t, p1(), p2());",
        ):
            self.assertIn(call, editor)
        for signature in (
            "function setControlPoint(index, x, y)",
            "function curveText(curve)",
            "function parseCurveText(text)",
            "function dimensionMonotonicIncreasing(p1, p2)",
        ):
            self.assertIn(signature, editor)


if __name__ == "__main__":
    unittest.main()
