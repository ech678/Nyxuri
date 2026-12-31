import json
import re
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
    out = []
    for line in lines:
        if line.strip() == ".pragma library":
            continue
        if line.lstrip().startswith(".import "):
            continue
        out.append(line)
    return "\n".join(out)


def run_style(expr):
    script = (
        "const BarDefaults = (() => {\n" + load_lib(DEFAULTS) + "\n"
        "return {DEFAULTS, deriveStyle, styleBoost, resolvedSideMargin, resolvedSpacing, resolvedInnerPadding, resolvedWidgetPadding, resolvedRadius, isCustomColor}; })();\n"
        "const Appearance = {\n"
        "  sizes: {hyprlandGapsOut: 16}, backgroundOpacity: 0.75,\n"
        "  colors: {colLayer0: '#l0', colLayer0Base: '#l0base', colPrimary: '#p', colSecondary: '#s', colOutlineVariant: '#ov'},\n"
        "  transparentize: (c, a) => c + '@t=' + a, applyAlpha: (c, a) => c + '@a=' + a\n"
        "};\n"
        "const Style = (() => {\n" + load_lib(STYLE) + "\n"
        "return {bind, barStyleBoostFor, resolvedBarHeight, resolvedVerticalBarWidth, barStyleContextOf, resolvedBarSideMargin, resolvedBarSpacing, resolvedBarInnerPadding, resolvedBarWidgetPadding, resolvedBarShellRadius, resolvedBarAxisColor, resolvedBarSurfaceColor, barWidgetOutlineWidth, barWidgetOutlineColor, barSurfaceBorderWidth, barSurfaceBorderColor}; })();\n"
        "const baseAxes = Object.assign({}, BarDefaults.DEFAULTS, {position: 'top', barThickness: 40, verticalThickness: 0, surfaceColor: 'default', surfaceTransparency: -1, widgetOutlineEnabled: true, widgetOutlineThickness: 2, widgetOutlineColor: 'secondary', widgetOutlineOpacity: 0.5, borderEnabled: true, borderThickness: 1, borderColor: 'outlineVariant', borderOpacity: 0.75});\n"
        "const root = {\n"
        "  barAxes: baseAxes, defaultBarThickness: 30, defaultBarVerticalThickness: 36,\n"
        "  barStyleBoostFor: a => Style.barStyleBoostFor(a),\n"
        "  barStyleContextOf: a => Style.barStyleContextOf(a),\n"
        "  resolvedBarAxisColor: (n, b, o) => Style.resolvedBarAxisColor(n, b, o)\n"
        "};\n"
        "Style.bind(root, BarDefaults, Appearance);\n"
        "const {barStyleBoostFor, resolvedBarHeight, resolvedVerticalBarWidth, barStyleContextOf, resolvedBarSideMargin, resolvedBarSpacing, resolvedBarInnerPadding, resolvedBarWidgetPadding, resolvedBarShellRadius, resolvedBarAxisColor, resolvedBarSurfaceColor, barWidgetOutlineWidth, barWidgetOutlineColor, barSurfaceBorderWidth, barSurfaceBorderColor} = Style;\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class PersonalizationBarStyleTest(unittest.TestCase):
    def test_boost_dimensions_and_layout_resolution(self):
        out = run_style("""
const boost = barStyleBoostFor(baseAxes);
const ctx = barStyleContextOf(baseAxes);
const spacingCtx = Object.assign({}, ctx, {vertical: false});
const verticalCtx = Object.assign({}, ctx, {vertical: true});
console.log(JSON.stringify({
  boost: boost,
  expectedBoost: BarDefaults.styleBoost(BarDefaults.deriveStyle(baseAxes, 16)),
  height: resolvedBarHeight(baseAxes),
  defaultHeight: resolvedBarHeight(Object.assign({}, baseAxes, {barThickness: 0})),
  verticalWidth: resolvedVerticalBarWidth(Object.assign({}, baseAxes, {verticalThickness: 40})),
  defaultVertical: resolvedVerticalBarWidth(Object.assign({}, baseAxes, {verticalThickness: 0})),
  fallbackHeight: resolvedBarHeight(undefined),
  context: ctx,
  expectedContext: BarDefaults.deriveStyle(baseAxes, 16),
  side: resolvedBarSideMargin(baseAxes),
  expectedSide: BarDefaults.resolvedSideMargin(baseAxes, ctx, 16),
  spacing: resolvedBarSpacing(false, baseAxes),
  expectedSpacing: BarDefaults.resolvedSpacing(baseAxes, spacingCtx),
  spacingV: resolvedBarSpacing(true, baseAxes),
  expectedSpacingV: BarDefaults.resolvedSpacing(baseAxes, verticalCtx),
  inner: resolvedBarInnerPadding(baseAxes),
  expectedInner: BarDefaults.resolvedInnerPadding(baseAxes, ctx),
  widget: resolvedBarWidgetPadding(true, baseAxes),
  expectedWidget: BarDefaults.resolvedWidgetPadding(baseAxes, ctx, true),
  radius: resolvedBarShellRadius(12, baseAxes),
  expectedRadius: BarDefaults.resolvedRadius(baseAxes, 12),
  root: BarDefaults.DEFAULTS.position
}));
""")
        self.assertEqual(out["boost"], out["expectedBoost"])
        self.assertEqual(out["height"], 40 + out["boost"])
        self.assertEqual(out["defaultHeight"], 30 + out["boost"])
        self.assertEqual(out["verticalWidth"], 40 + out["boost"])
        self.assertEqual(out["defaultVertical"], 36 + out["boost"])
        self.assertEqual(out["fallbackHeight"], 40 + out["boost"])
        self.assertEqual(out["context"], out["expectedContext"])
        self.assertEqual(out["side"], out["expectedSide"])
        self.assertEqual(out["spacing"], out["expectedSpacing"])
        self.assertEqual(out["spacingV"], out["expectedSpacingV"])
        self.assertEqual(out["inner"], out["expectedInner"])
        self.assertEqual(out["widget"], out["expectedWidget"])
        self.assertEqual(out["radius"], out["expectedRadius"])

    def test_color_axes_outline_and_border(self):
        out = run_style("""
console.log(JSON.stringify({
  defaultColor: resolvedBarAxisColor("default", "#base", -1),
  emptyColor: resolvedBarAxisColor("", "#base", -1),
  customColor: resolvedBarAxisColor("#abcdef", "#base", -1),
  roleColor: resolvedBarAxisColor("primary", "#base", -1),
  roleTransparent: resolvedBarAxisColor("primary", "#base", 0.5),
  fullOpacity: resolvedBarAxisColor("primary", "#base", 1),
  unknownRole: resolvedBarAxisColor("missing", "#base", -1),
  surfaceDefault: resolvedBarSurfaceColor("#base", baseAxes),
  surfaceRoleFollowGlobal: resolvedBarSurfaceColor("#base", Object.assign({}, baseAxes, {surfaceColor: "primary"})),
  surfaceExplicitDefault: resolvedBarSurfaceColor("#base", Object.assign({}, baseAxes, {surfaceColor: "default", surfaceTransparency: 0.4})),
  surfaceExplicitRole: resolvedBarSurfaceColor("#base", Object.assign({}, baseAxes, {surfaceColor: "secondary", surfaceTransparency: 0.6})),
  surfaceExplicitCustom: resolvedBarSurfaceColor("#base", Object.assign({}, baseAxes, {surfaceColor: "#123456", surfaceTransparency: 0.25})),
  outlineOnWidth: barWidgetOutlineWidth(1, baseAxes),
  outlineOffWidth: barWidgetOutlineWidth(1, Object.assign({}, baseAxes, {widgetOutlineEnabled: false})),
  outlineOnColor: barWidgetOutlineColor("#base", baseAxes),
  outlineOffColor: barWidgetOutlineColor("#base", Object.assign({}, baseAxes, {widgetOutlineEnabled: false})),
  borderOnWidth: barSurfaceBorderWidth(1, baseAxes),
  borderOffWidth: barSurfaceBorderWidth(1, Object.assign({}, baseAxes, {borderEnabled: false})),
  borderOnColor: barSurfaceBorderColor("#base", baseAxes),
  borderOffColor: barSurfaceBorderColor("#base", Object.assign({}, baseAxes, {borderEnabled: false}))
}));
""")
        self.assertEqual(out["defaultColor"], "#base")
        self.assertEqual(out["emptyColor"], "#base")
        self.assertEqual(out["customColor"], "#abcdef")
        self.assertEqual(out["roleColor"], "#p")
        self.assertEqual(out["roleTransparent"], "#p@t=0.5")
        self.assertEqual(out["fullOpacity"], "#p")
        self.assertEqual(out["unknownRole"], "#base")
        self.assertEqual(out["surfaceDefault"], "#base")
        self.assertEqual(out["surfaceRoleFollowGlobal"], "#p@t=0.25")
        self.assertEqual(out["surfaceExplicitDefault"], "#l0base@a=0.4")
        self.assertEqual(out["surfaceExplicitRole"], "#s@a=0.6")
        self.assertEqual(out["surfaceExplicitCustom"], "#123456@a=0.25")
        self.assertEqual(out["outlineOnWidth"], 2)
        self.assertEqual(out["outlineOffWidth"], 1)
        self.assertEqual(out["outlineOnColor"], "#s@t=0.5")
        self.assertEqual(out["outlineOffColor"], "#base")
        self.assertEqual(out["borderOnWidth"], 1)
        self.assertEqual(out["borderOffWidth"], 1)
        self.assertEqual(out["borderOnColor"], "#ov@t=0.25")
        self.assertEqual(out["borderOffColor"], "#base")

    def test_config_host_delegates_style_functions(self):
        source = PC.read_text(encoding="utf-8")
        self.assertIn('import "personalization/PersonalizationBarStyle.js" as PersonalizationBarStyle', source)
        for name in (
            "barStyleBoostFor", "resolvedBarHeight", "resolvedVerticalBarWidth",
            "barStyleContextOf", "resolvedBarSideMargin", "resolvedBarSpacing",
            "resolvedBarInnerPadding", "resolvedBarWidgetPadding", "resolvedBarShellRadius",
            "resolvedBarAxisColor", "resolvedBarSurfaceColor", "barWidgetOutlineWidth",
            "barWidgetOutlineColor", "barSurfaceBorderWidth", "barSurfaceBorderColor",
        ):
            self.assertIn(f"PersonalizationBarStyle.bind(root, BarDefaults, Appearance);", source)
            self.assertIn(f"return PersonalizationBarStyle.{name}(", source)
            self.assertIn(f"function {name}(", source)

    def test_module_bind_runs_once_before_appearance_boost(self):
        source = PC.read_text(encoding="utf-8")
        for bind in (
            "PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);",
            "PersonalizationBarStyle.bind(root, BarDefaults, Appearance);",
            "PersonalizationLifecycle.bind(root, ConfigService);",
        ):
            self.assertEqual(source.count(bind), 1)
        binding = re.search(r'Binding \{\s*target: Appearance\s*property: "barStyleBoost"(.*?)\}', source, re.S)
        self.assertIsNotNone(binding)
        self.assertIn("root._modulesBound", binding.group(1))


if __name__ == "__main__":
    unittest.main()
