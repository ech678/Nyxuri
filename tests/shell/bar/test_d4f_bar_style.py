
from __future__ import annotations

import os
import re
import unittest
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")
BAR_DIR = os.path.join(SHELL, "plugins", "bar")
SERVICES_DIR = os.path.join(SHELL, "services")
BAR_SERVICES_DIR = os.path.join(SERVICES_DIR, "bar")
COMMONS_DIR = os.path.join(SHELL, "commons")
UI_DIR = os.path.join(SHELL, "ui")


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class AtomicAxesAndPresetsTest(unittest.TestCase):
    """D4f atomic axes & write-only starter presets."""

    @classmethod
    def setUpClass(cls):
        cls.defaults = read(os.path.join(BAR_SERVICES_DIR, "BarDefaults.js"))
        cls.pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_retired_enums_removed_from_bar_defaults(self):
        match = re.search(r"var DEFAULTS = \{(.*?)\n\};", self.defaults, re.S)
        self.assertIsNotNone(match)
        body = match.group(1)
        for retired in ("cornerStyle:", "borderless:", "showBackground:"):
            self.assertNotIn(retired, body)
        self.assertNotIn("BORDERLESS_MODES", self.defaults)

    def test_atomic_axes_and_vocabularies(self):
        for axis in ("backplate: false,", "lanePill: true,", "tint: true,",
                     'widgetStyle: "fused",', 'capsuleRadius: "pill",',
                     "widgetRadius: -1,", 'groupColor: "layer1",',
                     "edgeMargin: 12,", "sideMargin: 16,", "hoverHighlight: true,"):
            self.assertIn(axis, self.defaults, f"missing axis default: {axis}")
        self.assertIn('var WIDGET_STYLES = ["capsule", "fused", "flat"];', self.defaults)
        self.assertIn('var CAPSULE_RADII = ["pill", "rounded", "px"];', self.defaults)
        self.assertIn('"transparent"', self.defaults)
        self.assertIn("function deriveStyle(", self.defaults)
        self.assertIn("function resolvedSideMargin(", self.defaults)
        self.assertIn("function styleBoost(", self.defaults)
        self.assertIn("function capsuleFullRadius(", self.defaults)
        self.assertIn("function capsuleMidRadius(", self.defaults)

    def test_no_bloated_presets_file_or_persisted_preset_key(self):
        self.assertFalse(os.path.exists(os.path.join(SERVICES_DIR, "BarStylePresets.js")))
        self.assertNotIn("applyBarNoctaliaMode", self.pc)
        self.assertNotIn("stylePreset:", self.defaults)

    def test_d8_retired_dark_bonuses(self):
        geom = read(os.path.join(COMMONS_DIR, "lib", "BarGeometry.js"))
        self.assertNotRegex(geom, r"\?\s*-6")
        self.assertNotIn("cornerStyle === 2", geom)
        self.assertNotIn("cornerStyle === 5", geom)
        # Only isLaneHug keeps +4 boost.
        self.assertIn("return style && style.isLaneHug ? 4 : 0;", self.defaults)
        # Islands midRadius 8 retired (unified to Appearance.rounding.unsharpenmore = 6).
        group = read(bar_file("BarCapsule.qml"))
        self.assertNotIn("unsharpenmore + 2", group)
        self.assertIn("BarDefaults.capsuleFullRadius(", group)
        self.assertIn("BarDefaults.capsuleMidRadius(", group)
        self.assertIn('return customRadius >= 0 ? customRadius : unsharpenmore;', self.defaults)
        self.assertNotIn('Math.min(customRadius >= 0 ? customRadius : DEFAULTS.widgetRadius, unsharpenmore)', self.defaults)

    def test_lane_pill_4px_grid_and_non_pill_padding_exemption(self):
        self.assertIn("if (style.lanePill)\n        return 4;", self.defaults)
        self.assertIn("function widgetPaddingBaseline(style, paintMaterialPill)", self.defaults)
        self.assertIn("if (style && style.lanePill && paintMaterialPill === false)\n        return 0;", self.defaults)
        content = read(bar_file("BarContent.qml"))
        self.assertIn("readonly property real materialPillPadX:", content)
        self.assertIn("root.isMaterialHug ? 16 : root.materialPillPadX * 2", content)
        self.assertNotIn("root.isMaterialHug ? 16 : 10", content)
        self.assertIn("spacing: root.laneLayoutSpacing,", content)
        capsule = read(bar_file("BarCapsule.qml"))
        self.assertIn("width: root.vertical ? Math.min(parent.width, parent.height) : parent.width", capsule)
        self.assertIn("height: root.vertical ? parent.height : Math.min(parent.width, parent.height)", capsule)
        self.assertIn("layerRadius: Math.min(width, height) / 2", capsule)
        pill = read(bar_file("BarHoverPill.qml"))
        self.assertIn("M3.SpatialAnim", pill)
        self.assertIn('schemeOverride: "standard"', pill)
        self.assertNotIn("Appearance.animation.elementMoveFast.duration", pill)
        self.assertIn("readonly property real animTextW: Math.max(0, Math.round(root.animHorizTextW))", pill)
        self.assertIn("Math.min(4, Math.round((root.vertical ? root.animTextH : root.animTextW) * 0.5))", pill)


class SingleStyleResolverTest(unittest.TestCase):
    """BarStyle.js is the single style resolution surface in plugins/bar/common/."""

    def test_bar_style_resolver_exists_and_clean(self):
        style_js = read(bar_file("BarStyle.js"))
        self.assertIn("function resolve(axes, env)", style_js)
        self.assertIn("function isTinted(axes)", style_js)
        self.assertIn("BarDefaults.deriveStyle", style_js)

    def test_no_retired_enum_strings_in_bar_plugin(self):
        forbidden = re.compile(r"\b(cornerStyle|borderless|showBackground|barCornerStyle|barBorderless|barShowBackground|barIsMaterial)\b")
        for root_dir, dirs, files in os.walk(BAR_DIR):
            dirs[:] = [d for d in dirs if d != "vendor"]
            for name in files:
                if not (name.endswith(".qml") or name.endswith(".js")):
                    continue
                path = os.path.join(root_dir, name)
                text = read(path)
                for lineno, line in enumerate(text.splitlines(), 1):
                    if line.lstrip().startswith("//"):
                        continue
                    self.assertIsNone(
                        forbidden.search(line),
                        f"{os.path.relpath(path, REPO_ROOT)}:{lineno} still references retired enum: {line.strip()}",
                    )


class AppearanceUiStructureTest(unittest.TestCase):
    """D4f/v8 settings UI ordering across BarLayoutSection, BarStyleSection, and BarBehaviorSection."""

    @classmethod
    def setUpClass(cls):
        cls.layout = read(bar_file("BarLayoutSection.qml"))
        cls.style = read(bar_file("BarStyleSection.qml"))
        cls.appearance = cls.layout + "\n" + cls.style
        cls.behavior = read(bar_file("BarBehaviorSection.qml"))
        cls.picker = read(os.path.join(BAR_DIR, "components", "PreferenceVisualPicker.qml"))

    def test_section_order_and_clean_separation(self):
        self.assertLess(
            self.layout.index('I18n.tr("Form & position")'),
            self.layout.index('I18n.tr("Sizing & rhythm")'),
        )
        idx_canvas = self.style.index('I18n.tr("Bar canvas")')
        idx_capsules = self.style.index('I18n.tr("Widget capsules")')
        idx_typo = self.style.index('I18n.tr("Typography")')
        self.assertLess(idx_canvas, idx_capsules)
        self.assertLess(idx_capsules, idx_typo)
        self.assertIn('I18n.tr("Screen edge")', self.appearance)
        self.assertIn('PersonalizationConfig.setBarPosition(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarShellMode(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarCapsuleRadius(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarWidgetRadius(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarTint(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarLanePill(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarHoverHighlight(', self.appearance)
        self.assertIn('PersonalizationConfig.setBarScrollWrap(', self.behavior)


class BarOpacityAndBlurTest(unittest.TestCase):
    """Dedicated 3-tier bar opacity, blur wiring, and surface color consistency."""

    def test_appearance_col_layer0_consumes_background_opacity(self):
        appearance = read(os.path.join(COMMONS_DIR, "Appearance.qml"))
        self.assertIn("root.backgroundOpacity", appearance)
        self.assertRegex(appearance, r"property color colLayer0:\s*root\.transparentize\(colLayer0Base,\s*1 - root\.backgroundOpacity")

    def test_bar_opacity_and_blur_axes_and_unclamped_range(self):
        defaults = read(os.path.join(BAR_SERVICES_DIR, "BarDefaults.js"))
        pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))
        for axis in ("barOpacity: 0.97,", "blurEnabled: false,", "capsuleVerticalInset: 4,",
                     'widgetTextColor: "default",', 'lengthMode: "full",',
                     'leftScrollAction: "brightness",', 'rightScrollAction: "volume",',
                     "showScrollHints: true,"):
            self.assertIn(axis, defaults)
        # Ensure 0.3 opacity floor is removed for both surface and widget transparency.
        self.assertNotIn("Math.max(0.3,", pc)
        self.assertIn("Math.max(0, Math.min(1,", pc)

    def test_bar_chrome_and_island_consume_resolved_surface_color_and_blur(self):
        bar = read(bar_file("Bar.qml"))
        content = read(bar_file("BarContent.qml"))
        island = read(bar_file("DynamicIsland.qml"))
        self.assertIn('WlrLayershell.namespace: "nyxuri-shell-bar"', bar)
        self.assertIn("CompositorBlurRegion {", bar)
        self.assertIn("color: barRoot.resolvedSurfaceColor", bar)
        self.assertIn("opacity: barRoot.barVisualOpacity", bar)
        self.assertIn("materialPillBgColor: PersonalizationConfig.resolvedBarSurfaceColor(", content)
        self.assertIn("PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.barAxes)", island)


if __name__ == "__main__":
    unittest.main()
