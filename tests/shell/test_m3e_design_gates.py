"""M3 Expressive design-system contracts and ratchet gates.

Pins exact official Material 3 Expressive values from
.agents/skills/m3-expressive/references/tokens.md onto shell/commons/M3Tokens.qml
and shell/commons/M3Motion.qml, enforces zero legacy dialect inside all new M3*
foundation files, and caps legacy debt across shell/ so drift can only shrink
across Phases 2-5.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"
M3_TOKENS = SHELL / "commons" / "M3Tokens.qml"
M3_MOTION = SHELL / "commons" / "M3Motion.qml"
M3_PHASE2_CONTROLS = (
    SHELL / "ui" / "M3Button.qml",
    SHELL / "ui" / "M3IconButton.qml",
    SHELL / "ui" / "M3ButtonGroup.qml",
    SHELL / "ui" / "M3SplitButton.qml",
    SHELL / "ui" / "M3Switch.qml",
    SHELL / "ui" / "M3Slider.qml",
    SHELL / "ui" / "M3TextField.qml",
    SHELL / "ui" / "M3LoadingIndicator.qml",
)
M3_FOUNDATION_FILES = (
    M3_TOKENS,
    M3_MOTION,
    SHELL / "ui" / "M3SpatialAnim.qml",
    SHELL / "ui" / "M3EffectsAnim.qml",
    SHELL / "ui" / "M3ColorAnim.qml",
    SHELL / "ui" / "M3Surface.qml",
    SHELL / "ui" / "M3StateLayer.qml",
    SHELL / "ui" / "M3RevealContainer.qml",
) + M3_PHASE2_CONTROLS

# Measured 2026-12-20 baseline caps (tightened after Phase 4 Settings M3E
# reset & Phase 5 variant knobs). Lower these after each Phase 4 cleanup; never raise.
BASELINE_CAPS = {
    "metrics_refs": (r"\bMetrics\.", 224),
    "sizes_refs": (r"\bSizes\.", 39),
    "appearance_rounding": (r"\bAppearance\.rounding\b", 162),
    "appearance_spacing": (r"\bAppearance\.spacing\b", 71),
    "number_animation": (r"\bNumberAnimation\b", 27),
    "color_animation": (r"\bColorAnimation\b", 0),
    "hardcoded_duration": (r"\bduration\s*:\s*\d+", 25),
    "legacy_anim_factory": (r"\.(?:numberAnimation|colorAnimation)\.createObject\b", 0),
    "element_move_anim": (r"\bElementMoveAnimation\b", 0),
    "hardcoded_radius": (r"\bradius\s*:\s*(?!0\b)\d+", 36),
    "hardcoded_spacing": (r"\bspacing\s*:\s*(?!0\b)\d+", 222),
}


def _legacy_qml_files() -> list[Path]:
    files: list[Path] = []
    for p in sorted(SHELL.rglob("*.qml")):
        rel = p.relative_to(SHELL)
        if "vendor" in rel.parts:
            continue
        if len(rel.parts) >= 2 and rel.parts[:2] == ("scripts", "dev"):
            continue
        if rel.name.startswith("M3") and rel.parts[0] in ("commons", "ui"):
            continue
        files.append(p)
    return files


class TestM3TokensContract(unittest.TestCase):
    """Exact official M3E tokens (ShapeTokens 14_1_0, TypeScaleTokens v0_103)."""

    def setUp(self) -> None:
        self.src = M3_TOKENS.read_text(encoding="utf-8")

    def test_customizable_density_scale_and_presets(self) -> None:
        self.assertIn("densityCompact: 0.85", self.src)
        self.assertIn("densityStandard: 1.0", self.src)
        self.assertIn("densityComfortable: 1.1", self.src)
        self.assertIn("Appearance.densityScale", self.src)
        self.assertIn("Math.max(0.75, Math.min(1.25", self.src)

    def test_ten_step_shape_scale_and_optical_roundness(self) -> None:
        for pin in (
            "none: 0",
            "extraSmall: 4",
            "small: 8",
            "medium: 12",
            "large: 16",
            "largeIncreased: 20",
            "extraLarge: 28",
            "extraLargeIncreased: 32",
            "extraExtraLarge: 48",
            "full: 9999",
        ):
            self.assertIn(pin, self.src, f"missing shape token: {pin}")
        self.assertIn("function innerRadius(outerRadius, padding)", self.src)
        self.assertIn("Math.max(0, outerRadius - padding)", self.src)
        self.assertIn("function resolvedRadius(tokenRadius, width, height)", self.src)
        self.assertIn("iconButtonXL: root.dp(40)", self.src)

    def test_thirty_style_type_scale_baseline_and_emphasized(self) -> None:
        baseline_block = self.src.split("readonly property QtObject baseline:", 1)[1].split(
            "readonly property QtObject emphasized:", 1
        )[0]
        emphasized_block = self.src.split("readonly property QtObject emphasized:", 1)[1].split(
            "readonly property int monoSmall:", 1
        )[0]

        expected_baseline = {
            "displayLarge": (57, 64, "-0.2", "Font.Normal"),
            "displayMedium": (45, 52, "0", "Font.Normal"),
            "displaySmall": (36, 44, "0", "Font.Normal"),
            "headlineLarge": (32, 40, "0", "Font.Normal"),
            "headlineMedium": (28, 36, "0", "Font.Normal"),
            "headlineSmall": (24, 32, "0", "Font.Normal"),
            "titleLarge": (22, 28, "0", "Font.Normal"),
            "titleMedium": (16, 24, "0.2", "Font.Medium"),
            "titleSmall": (14, 20, "0.1", "Font.Medium"),
            "bodyLarge": (16, 24, "0.5", "Font.Normal"),
            "bodyMedium": (14, 20, "0.2", "Font.Normal"),
            "bodySmall": (12, 16, "0.4", "Font.Normal"),
            "labelLarge": (14, 20, "0.1", "Font.Medium"),
            "labelMedium": (12, 16, "0.5", "Font.Medium"),
            "labelSmall": (11, 16, "0.5", "Font.Medium"),
        }
        expected_emphasized = {
            "displayLarge": (57, 64, "0", "Font.Medium"),
            "displayMedium": (45, 52, "0", "Font.Medium"),
            "displaySmall": (36, 44, "0", "Font.Medium"),
            "headlineLarge": (32, 40, "0", "Font.Medium"),
            "headlineMedium": (28, 36, "0", "Font.Medium"),
            "headlineSmall": (24, 32, "0", "Font.Medium"),
            "titleLarge": (22, 28, "0", "Font.Medium"),
            "titleMedium": (16, 24, "0.15", "Font.Bold"),
            "titleSmall": (14, 20, "0.1", "Font.Bold"),
            "bodyLarge": (16, 24, "0.15", "Font.Medium"),
            "bodyMedium": (14, 20, "0.25", "Font.Medium"),
            "bodySmall": (12, 16, "0.4", "Font.Medium"),
            "labelLarge": (14, 20, "0.1", "Font.Bold"),
            "labelMedium": (12, 16, "0.5", "Font.Bold"),
            "labelSmall": (11, 16, "0.5", "Font.Bold"),
        }

        def assert_block(label: str, block: str, expected: dict) -> None:
            for role, (size, lh, tracking, weight) in expected.items():
                m = re.search(rf"readonly property QtObject {role}: QtObject \{{([^}}]+)\}}", block)
                self.assertIsNotNone(m, f"{label}.{role} missing")
                body = m.group(1)
                self.assertIn(f"size: {size}", body, f"{label}.{role} size")
                self.assertIn(f"lineHeight: {lh}", body, f"{label}.{role} lineHeight")
                self.assertIn(f"tracking: {tracking}", body, f"{label}.{role} tracking")
                self.assertIn(f"weight: {weight}", body, f"{label}.{role} weight")

        assert_block("baseline", baseline_block, expected_baseline)
        assert_block("emphasized", emphasized_block, expected_emphasized)

    def test_state_layer_opacities_and_no_premixed_hover_colors(self) -> None:
        for pin in (
            "hover: 0.08",
            "focus: 0.10",
            "pressed: 0.10",
            "dragged: 0.16",
            "selected: 0.10",
            "disabledContainer: 0.12",
            "disabledButtonContainer: 0.10",
            "disabledFieldContainer: 0.04",
            "disabledContent: 0.38",
        ):
            self.assertIn(pin, self.src, f"missing stateOpacity token: {pin}")
        self.assertNotRegex(self.src, r"property color \w*(Hover|Active|Pressed)\b")
        self.assertNotIn("colLayer", self.src)
        # Qt6 QML treats sibling `surface` + `onSurface` properties as a signal
        # handler collision, silently leaving `onSurface` at #000000. All color
        # roles inside M3Tokens.color must carry the `m3` prefix.
        color_block = self.src.split("readonly property QtObject color:", 1)[1].split(
            "function tonalSurface(", 1
        )[0]
        names = re.findall(r"readonly property color (\w+):", color_block)
        self.assertGreater(len(names), 30)
        non_prefixed = [n for n in names if not n.startswith("m3")]
        self.assertEqual(non_prefixed, [], f"color roles missing m3 prefix: {non_prefixed}")


class TestM3MotionContract(unittest.TestCase):
    """Exact official M3E Expressive/Standard spring & bezier tokens (v0_14_0)."""

    def setUp(self) -> None:
        self.src = M3_MOTION.read_text(encoding="utf-8")

    def _scheme_block(self, name: str) -> str:
        if name == "expressive":
            return self.src.split("readonly property QtObject expressive:", 1)[1].split(
                "readonly property QtObject standard:", 1
            )[0]
        return self.src.split("readonly property QtObject standard:", 1)[1].split(
            "function spatialSpec(", 1
        )[0]

    def test_expressive_and_standard_motion_specs(self) -> None:
        expected = {
            "expressive": {
                "fastSpatial": ("0.6", "800", "350", "0.42, 1.67, 0.21, 0.90, 1, 1"),
                "defaultSpatial": ("0.8", "380", "500", "0.38, 1.21, 0.22, 1.00, 1, 1"),
                "slowSpatial": ("0.8", "200", "650", "0.39, 1.29, 0.35, 0.98, 1, 1"),
                "fastEffects": ("1.0", "3800", "150", "0.31, 0.94, 0.34, 1.00, 1, 1"),
                "defaultEffects": ("1.0", "1600", "200", "0.34, 0.80, 0.34, 1.00, 1, 1"),
                "slowEffects": ("1.0", "800", "300", "0.34, 0.88, 0.34, 1.00, 1, 1"),
            },
            "standard": {
                "fastSpatial": ("0.9", "1400", "350", "0.27, 1.06, 0.18, 1.00, 1, 1"),
                "defaultSpatial": ("0.9", "700", "500", "0.27, 1.06, 0.18, 1.00, 1, 1"),
                "slowSpatial": ("0.9", "300", "750", "0.27, 1.06, 0.18, 1.00, 1, 1"),
                "fastEffects": ("1.0", "3800", "150", "0.31, 0.94, 0.34, 1.00, 1, 1"),
                "defaultEffects": ("1.0", "1600", "200", "0.34, 0.80, 0.34, 1.00, 1, 1"),
                "slowEffects": ("1.0", "800", "300", "0.34, 0.88, 0.34, 1.00, 1, 1"),
            },
        }
        self.assertIn("loadingMorphInterval: 650", self.src)
        self.assertIn("loadingRotationDuration: 4666", self.src)
        self.assertIn("readonly property bool reducedMotion: Appearance.reducedMotion === true", self.src)
        self.assertIn("readonly property int shakeStepDuration: 45", self.src)
        self.assertIn("readonly property QtObject exitSpatial:", self.src)
        exit_block = self.src.split("readonly property QtObject exitSpatial:", 1)[1].split("}", 1)[0]
        self.assertIn("duration: 200", exit_block)
        self.assertIn("[0.3, 0, 0.8, 0.15, 1, 1]", exit_block)
        spatial_anim_src = (SHELL / "ui" / "M3SpatialAnim.qml").read_text(encoding="utf-8")
        self.assertIn("property bool exiting: false", spatial_anim_src)
        self.assertIn("M3Motion.exitSpatial", spatial_anim_src)
        for scheme, tokens in expected.items():
            block = self._scheme_block(scheme)
            for name, (zeta, k, dur, bez) in tokens.items():
                m = re.search(rf"readonly property QtObject {name}: QtObject \{{([^}}]+)\}}", block)
                self.assertIsNotNone(m, f"{scheme}.{name} missing")
                body = m.group(1)
                self.assertIn(f"dampingRatio: {zeta}", body, f"{scheme}.{name} dampingRatio")
                self.assertIn(f"stiffness: {k}", body, f"{scheme}.{name} stiffness")
                self.assertIn(f"duration: {dur}", body, f"{scheme}.{name} duration")
                self.assertIn(f"[{bez}]", body, f"{scheme}.{name} bezierCurve")


class TestM3NewPrimitivesZeroDialect(unittest.TestCase):
    """Zero tolerance for legacy dialects inside new M3* foundation files."""

    def test_m3_files_are_pure_and_dialect_free(self) -> None:
        forbidden = (
            ("Metrics.", r"\bMetrics\."),
            ("Sizes.", r"\bSizes\."),
            ("Appearance.rounding", r"\bAppearance\.rounding\b"),
            ("Appearance.spacing", r"\bAppearance\.spacing\b"),
            ("colLayer", r"\bcolLayer"),
            ("hex color", r"#[0-9a-fA-F]{3,8}\b"),
            ("QtQuick.Controls", r"import\s+QtQuick\.Controls"),
            ("Quickshell import", r"import\s+Quickshell"),
            ("qs.services import", r"import\s+qs\.services"),
        )
        discovered = sorted(
            list((SHELL / "commons").glob("M3*.qml")) + list((SHELL / "ui").glob("M3*.qml"))
        )
        for required in M3_FOUNDATION_FILES:
            self.assertTrue(required.is_file(), f"missing M3 file: {required}")
        all_m3_files = sorted(set(M3_FOUNDATION_FILES) | set(discovered))
        for path in all_m3_files:
            # M3Palette.qml is a pre-Phase-0 legacy palette singleton, not an M3E primitive.
            if path.name == "M3Palette.qml":
                continue
            self.assertTrue(path.is_file(), f"missing M3 foundation file: {path}")
            code = "\n".join(
                ln for ln in path.read_text(encoding="utf-8").splitlines()
                if not ln.lstrip().startswith("//")
            )
            for label, pat in forbidden:
                self.assertIsNone(
                    re.search(pat, code),
                    f"{path.relative_to(REPO_ROOT)} contains forbidden {label}",
                )
            if path != M3_MOTION:
                self.assertIsNone(
                    re.search(r"\bduration\s*:\s*\d+", code),
                    f"{path.relative_to(REPO_ROOT)} hardcodes animation duration",
                )


class TestGlobalRatchetCaps(unittest.TestCase):
    """Legacy dialect debt across shell/ may only decrease, never increase."""

    def test_legacy_counts_do_not_exceed_baseline_caps(self) -> None:
        files = _legacy_qml_files()
        texts = [p.read_text(encoding="utf-8", errors="ignore") for p in files]
        violations = []
        for name, (pat, cap) in BASELINE_CAPS.items():
            compiled = re.compile(pat)
            count = sum(len(compiled.findall(t)) for t in texts)
            if count > cap:
                violations.append(f"{name}: {count} > cap {cap}")
        self.assertEqual(
            violations,
            [],
            "M3E ratchet gate tripped — new legacy dialect usage introduced:\n  "
            + "\n  ".join(violations),
        )


if __name__ == "__main__":
    unittest.main()
