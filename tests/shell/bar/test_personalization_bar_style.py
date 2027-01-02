import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
STYLE = REPO / "shell" / "services" / "personalization" / "PersonalizationBarStyle.js"
DEFAULTS = REPO / "shell" / "services" / "bar" / "BarDefaults.js"
PC = REPO / "shell" / "services" / "PersonalizationConfig.qml"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    return "\n".join(
        line for line in lines
        if line.strip() != ".pragma library" and not line.lstrip().startswith(".import ")
    )


def run_style(expr):
    script = (
        "const BarDefaults = (() => {\n" + load_lib(DEFAULTS) + "\n"
        "return {DEFAULTS, isCustomColor, parseLengthSpec, isPercentLength, resolveLengthSpec, formatLengthSpec}; })();\n"
        "const Appearance = {\n"
        "  backgroundOpacity: 1.0,\n"
        "  clamp01: (v) => Math.max(0, Math.min(1, v)),\n"
        "  colors: {colLayer0: '#l0', colLayer0Base: '#l0base', colLayer0Border: '#b0', colPrimary: '#p', colSecondary: '#s', colOutlineVariant: '#ov'},\n"
        "  m3colors: {m3surfaceContainer: '#sc', m3outlineVariant: '#ov'},\n"
        "  transparentize: (c, a) => c + '@t=' + a, applyAlpha: (c, a) => c + '@a=' + a\n"
        "};\n"
        "const Style = (() => {\n" + load_lib(STYLE) + "\n"
        "return {bind, resolvedBarThickness, resolvedBarSpacing, resolvedBarPadding, resolvedCapsulePadding, resolvedBarMarginEnds, resolvedColorSpec, resolvedBarSurfaceColor, barSurfaceBorderWidth, barSurfaceBorderColor}; })();\n"
        "const root = { barAxes: Object.assign({}, BarDefaults.DEFAULTS) };\n"
        "Style.bind(root, BarDefaults, Appearance);\n"
        "const {resolvedBarThickness, resolvedBarSpacing, resolvedBarPadding, resolvedCapsulePadding, resolvedBarMarginEnds, resolvedColorSpec, resolvedBarSurfaceColor, barSurfaceBorderWidth, barSurfaceBorderColor} = Style;\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise AssertionError(f"node exited {result.returncode}\nSTDERR:\n{result.stderr}")
    return json.loads(result.stdout.strip().splitlines()[-1])


class PersonalizationBarStyleTest(unittest.TestCase):
    def test_orthogonal_dimensions_and_surface_resolution(self):
        out = run_style("""
const axes = Object.assign({}, BarDefaults.DEFAULTS, {
  thickness: 40, widgetSpacing: 6, padding: 8, capsulePadding: 10,
  marginEnds: "10%", surfaceColor: "default", backgroundOpacity: 0.9,
  borderWidth: 2, border: "secondary"
});
console.log(JSON.stringify({
  thickness: resolvedBarThickness(axes),
  spacing: resolvedBarSpacing(axes),
  padding: resolvedBarPadding(axes),
  capsulePadding: resolvedCapsulePadding(axes),
  marginEndsPx: resolvedBarMarginEnds(axes, 1920),
  surface: resolvedBarSurfaceColor("#base", axes),
  borderW: barSurfaceBorderWidth(axes),
  borderC: barSurfaceBorderColor("#fb", axes),
  customColor: resolvedColorSpec("#112233", "#fb"),
  transparent: resolvedColorSpec("transparent", "#fb"),
  zeroBorder: barSurfaceBorderWidth(Object.assign({}, axes, {borderWidth: 0})),
  zeroBorderWithBlur: barSurfaceBorderWidth(Object.assign({}, axes, {borderWidth: 0, blurEnabled: true})),
  followThemeSurface: resolvedBarSurfaceColor("#base", Object.assign({}, axes, {backgroundOpacity: -1}))
}));
""")
        self.assertEqual(out["thickness"], 40)
        self.assertEqual(out["spacing"], 6)
        self.assertEqual(out["padding"], 8)
        self.assertEqual(out["capsulePadding"], 10)
        self.assertEqual(out["marginEndsPx"], 192)
        self.assertEqual(out["borderW"], 2)
        self.assertEqual(out["borderC"], "#s")
        self.assertEqual(out["customColor"], "#112233")
        self.assertEqual(out["transparent"], "transparent")
        self.assertEqual(out["zeroBorder"], 0)
        self.assertEqual(out["zeroBorderWithBlur"], 0)
        self.assertEqual(out["followThemeSurface"], "#l0base@a=1")

    def test_config_host_delegates_style_functions(self):
        pc = PC.read_text(encoding="utf-8")
        for needle in (
            "PersonalizationBarStyle.bind(root, BarDefaults, Appearance);",
            "PersonalizationBarStyle.resolvedBarThickness(",
            "PersonalizationBarStyle.resolvedBarSpacing(",
            "PersonalizationBarStyle.resolvedBarPadding(",
            "PersonalizationBarStyle.resolvedCapsulePadding(",
            "PersonalizationBarStyle.resolvedBarSurfaceColor(",
            "PersonalizationBarStyle.barSurfaceBorderWidth(",
            "PersonalizationBarStyle.barSurfaceBorderColor(",
        ):
            self.assertIn(needle, pc)
        for removed in ("barSurfaceRimWidth", "barSurfaceRimColor"):
            self.assertNotIn(removed, pc)


if __name__ == "__main__":
    unittest.main()
