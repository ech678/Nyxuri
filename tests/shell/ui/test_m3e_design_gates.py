"""M3 Expressive design-system contracts and ratchet gates.

Pins exact official Material 3 Expressive values from
.agents/skills/m3-expressive/references/tokens.md onto shell/commons/M3Tokens.qml
and shell/commons/M3Motion.qml, enforces zero legacy/Qt5Compat/bare-Text dialect
inside all canonical shell/ui/m3/*.qml files, and caps legacy debt across shell/
so drift can only shrink across Step 3 surface migrations.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from tests.shell._scan import live_files
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
M3_TOKENS = SHELL / "commons" / "M3Tokens.qml"
M3_MOTION = SHELL / "commons" / "M3Motion.qml"
M3_UI_DIR = SHELL / "ui" / "m3"

M3_REQUIRED_FILES = (
    M3_TOKENS,
    M3_MOTION,
    M3_UI_DIR / "SpatialAnim.qml",
    M3_UI_DIR / "EffectsAnim.qml",
    M3_UI_DIR / "ColorAnim.qml",
    M3_UI_DIR / "Surface.qml",
    M3_UI_DIR / "MorphSurface.qml",
    M3_UI_DIR / "Elevation.qml",
    M3_UI_DIR / "FocusIndicator.qml",
    M3_UI_DIR / "StateLayer.qml",
    M3_UI_DIR / "RevealContainer.qml",
    M3_UI_DIR / "Label.qml",
    M3_UI_DIR / "ButtonSurface.qml",
    M3_UI_DIR / "Button.qml",
    M3_UI_DIR / "IconButton.qml",
    M3_UI_DIR / "ButtonGroup.qml",
    M3_UI_DIR / "Switch.qml",
    M3_UI_DIR / "Slider.qml",
    M3_UI_DIR / "TextField.qml",
    M3_UI_DIR / "LoadingIndicator.qml",
)

# Measured 2026-12-26 Pre-Step-3 baseline caps. Lower after each surface
# migration; never raise.
BASELINE_CAPS = {
    "metrics_refs": (r"\bMetrics\.", 0),
    "sizes_refs": (r"\bSizes\.", 0),
    "m3_palette_refs": (r"\bM3Palette\.", 0),
    "animations_refs": (r"\bAnimations\.", 0),
    "appearance_rounding": (r"\bAppearance\.rounding\b", 38),
    "appearance_spacing": (r"\bAppearance\.spacing\b", 24),
    "number_animation": (r"\bNumberAnimation\b", 22),
    "color_animation": (r"\bColorAnimation\b", 0),
    "hardcoded_duration": (r"\bduration\s*:\s*\d+", 9),
    "legacy_anim_factory": (r"\.(?:numberAnimation|colorAnimation)\.createObject\b", 0),
    "element_move_anim": (r"\bElementMoveAnimation\b", 0),
    "hardcoded_radius": (r"\bradius\s*:\s*(?!0\b)\d+", 24),
    "hardcoded_spacing": (r"\bspacing\s*:\s*(?!0\b)\d+", 118),
    "nexus_style_refs": (r"\bNexusStyle\.", 0),
    "legacy_ui_imports": (r"import\s+qs\.ui\.legacy\b", 0),
}

ZERO_LEGACY_DIRS = (
    "plugins/settings",
    "plugins/wallpaper",
    "plugins/power",
    "ui/preferences",
    "plugins/bar",
    "plugins/sidebars",
    "plugins/launcher",
    "plugins/clipboard",
    "plugins/lock",
    "plugins/dock",
    "plugins/regionselector",
    "ui",
    "services",
)

ZERO_LEGACY_FILES = (
    "services/surfaces/NotificationContent.qml",
)


def _legacy_qml_files() -> list[Path]:
    files: list[Path] = []
    for p in live_files(SHELL, (".qml",)):
        rel = p.relative_to(SHELL)
        if len(rel.parts) >= 2 and rel.parts[:2] == ("scripts", "dev"):
            continue
        if len(rel.parts) >= 2 and rel.parts[:2] == ("ui", "m3"):
            continue
        if rel.name.startswith("M3") and rel.parts[0] == "commons":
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
        self.assertIn("touchTarget: Math.max(48, root.dp(48))", self.src)
        self.assertIn("readonly property QtObject font:", self.src)
        self.assertIn("readonly property QtObject elevation:", self.src)
        self.assertIn("function shadowSpec(level)", self.src)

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
        self.assertIn("readonly property int rippleHoldDuration: 450", self.src)
        self.assertIn("readonly property int rippleReleaseDuration: 350", self.src)
        self.assertIn("readonly property int rippleFadeDelay: 120", self.src)
        self.assertIn("readonly property int rippleFadeDuration: 180", self.src)
        self.assertIn("function activeFor(item)", self.src)
        self.assertIn("readonly property QtObject exitSpatial:", self.src)
        exit_block = self.src.split("readonly property QtObject exitSpatial:", 1)[1].split("}", 1)[0]
        self.assertIn("duration: 200", exit_block)
        self.assertIn("[0.3, 0, 0.8, 0.15, 1, 1]", exit_block)
        spatial_anim_src = (M3_UI_DIR / "SpatialAnim.qml").read_text(encoding="utf-8")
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
    """Zero tolerance for legacy dialects, Qt5Compat, bare Text, or self-bound size inside shell/ui/m3/."""

    def test_m3_files_are_pure_and_dialect_free(self) -> None:
        forbidden = (
            ("Metrics.", r"\bMetrics\."),
            ("Sizes.", r"\bSizes\."),
            ("M3Palette.", r"\bM3Palette\."),
            ("Animations.", r"\bAnimations\."),
            ("Appearance.rounding", r"\bAppearance\.rounding\b"),
            ("Appearance.spacing", r"\bAppearance\.spacing\b"),
            ("colLayer", r"\bcolLayer"),
            ("hex color", r"#[0-9a-fA-F]{3,8}\b"),
            ("QtQuick.Controls", r"import\s+QtQuick\.Controls"),
            ("Qt5Compat", r"Qt5Compat"),
            ("Quickshell import", r"import\s+Quickshell"),
            ("qs.services import", r"import\s+qs\.services"),
            ("self-bound width", r"\bwidth\s*:\s*implicitWidth\b"),
            ("self-bound height", r"\bheight\s*:\s*implicitHeight\b"),
        )
        discovered = sorted(
            list((SHELL / "commons").glob("M3*.qml")) + list(M3_UI_DIR.glob("*.qml"))
        )
        for required in M3_REQUIRED_FILES:
            self.assertTrue(required.is_file(), f"missing M3 file: {required}")
        all_m3_files = sorted(set(M3_REQUIRED_FILES) | set(discovered))
        for path in all_m3_files:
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
            # In shell/ui/m3/*.qml (except Label.qml itself), ban bare Text { (use Label).
            if path.parent == M3_UI_DIR and path.name != "Label.qml":
                self.assertIsNone(
                    re.search(r"\bText\s*\{", code),
                    f"{path.relative_to(REPO_ROOT)} contains bare Text {{; use M3 Label instead",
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

    def test_completed_d5_surfaces_stay_zero_legacy(self) -> None:
        checks = (
            ("legacy_ui_imports", re.compile(BASELINE_CAPS["legacy_ui_imports"][0])),
            ("nexus_style_refs", re.compile(BASELINE_CAPS["nexus_style_refs"][0])),
            ("metrics_refs", re.compile(BASELINE_CAPS["metrics_refs"][0])),
        )
        violations = []
        for rel_dir in ZERO_LEGACY_DIRS:
            for path in sorted((SHELL / rel_dir).rglob("*.qml")):
                text = path.read_text(encoding="utf-8", errors="ignore")
                for label, pat in checks:
                    hits = len(pat.findall(text))
                    if hits:
                        violations.append(f"{path.relative_to(REPO_ROOT)}: {label}={hits}")
        for rel_file in ZERO_LEGACY_FILES:
            path = SHELL / rel_file
            text = path.read_text(encoding="utf-8", errors="ignore")
            for label, pat in checks:
                hits = len(pat.findall(text))
                if hits:
                    violations.append(f"{path.relative_to(REPO_ROOT)}: {label}={hits}")
        self.assertEqual(
            violations,
            [],
            "Completed D5 surfaces must stay free of legacy imports/tokens:\n  "
            + "\n  ".join(violations),
        )


class TestShellUiImportCompleteness(unittest.TestCase):
    """Every shell QML file referencing qs.ui* types must import the owning module."""

    def test_no_missing_qs_ui_module_imports(self) -> None:
        ui_root = SHELL / "ui"
        modules = (
            ("qs.ui", ui_root, sorted(p.stem for p in ui_root.glob("*.qml"))),
            (
                "qs.ui.preferences",
                ui_root / "preferences",
                sorted(p.stem for p in (ui_root / "preferences").glob("*.qml")),
            ),
        )
        missing: list[str] = []
        m3_ref_pat = re.compile(r"\bM3\.[A-Z]")
        m3_imp_pat = re.compile(r"^\s*import\s+qs\.ui\.m3\s+as\s+M3\b", re.M)
        imp_pat = re.compile(r"^\s*import\s+([^\s;]+)", re.M)
        mod_pats = [
            (
                mod_name,
                mod_dir.resolve(),
                re.compile(r"(?<![.\w])(" + "|".join(re.escape(t) for t in types) + r")\s*(?:\{|\.)"),
            )
            for mod_name, mod_dir, types in modules
            if types
        ]
        for path in live_files(SHELL, (".qml",)):
            rel = path.relative_to(SHELL)
            if len(rel.parts) >= 2 and rel.parts[:2] == ("scripts", "dev"):
                continue
            raw = path.read_text(encoding="utf-8", errors="ignore")
            code = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
            code = re.sub(r"//.*", "", code)
            imports = set(imp_pat.findall(code))
            if m3_ref_pat.search(code) and not m3_imp_pat.search(code):
                missing.append(f"{rel}: missing `import qs.ui.m3 as M3`")
            parent_resolved = path.parent.resolve()
            for mod_name, mod_dir, pat in mod_pats:
                if parent_resolved == mod_dir or mod_name in imports:
                    continue
                hits = sorted({
                    h for h in pat.findall(code)
                    if h != path.stem and not (path.parent / f"{h}.qml").exists()
                })
                if hits:
                    missing.append(f"{rel}: missing `import {mod_name}` for {hits}")
        self.assertEqual(missing, [], "Missing qs.ui* imports:\n  " + "\n  ".join(missing))

    def test_popup_tooltip_m3_contract(self) -> None:
        tip = (SHELL / "ui" / "containers" / "PopupToolTip.qml").read_text(encoding="utf-8")
        self.assertNotIn("CompositorBlurRegion", tip)
        self.assertNotIn("backgroundOpacity", tip)
        self.assertNotIn("Appearance.colors.colTooltip", tip)
        self.assertNotIn("Appearance.colors.colOnTooltip", tip)
        for required in (
            "M3Tokens.shape.extraSmall",
            "M3Tokens.color.m3inverseSurface",
            "M3Tokens.color.m3inverseOnSurface",
            "TooltipCoordinator",
            "PopupAdjustment.Flip",
        ):
            self.assertIn(required, tip, f"PopupToolTip.qml missing {required}")

    def test_no_legacy_props_on_m3_controls(self) -> None:
        forbidden_by_type = {
            "M3.Label": ("textRole", "textColor"),
            "M3.Button": ("iconName", "filled", "contentColor", "tooltipText", "buttonRadius", "containerColor"),
            "M3.IconButton": (
                "iconName",
                "tooltipText",
                "controlSize",
                "iconColor",
                "normalContainerColor",
                "hoverStateLayerColor",
                "pressedStateLayerColor",
                "selected",
            ),
            "M3.TextField": ("labelText", "trailingContent", "trailingContentWidth"),
            "M3.LoadingIndicator": ("busy", "spinnerColor"),
            "M3.ButtonGroup": (
                "currentValue",
                "onValueSelected",
                "iconOnly",
                "buttonHeight",
                "buttonMinWidth",
                "horizontalPadding",
            ),
        }
        derived_pat = re.compile(r"\bcomponent\s+([A-Z]\w*)\s*:\s*(M3\.[A-Z]\w*)\s*\{")
        declared_prop_pat = re.compile(r"^\s*(?:readonly\s+|required\s+)?property\s+\S+\s+(\w+)\b")
        violations: list[str] = []

        for path in live_files(SHELL, (".qml",)):
            rel = path.relative_to(SHELL)
            if len(rel.parts) >= 2 and rel.parts[:2] in (("scripts", "dev"), ("ui", "legacy")):
                continue
            raw = path.read_text(encoding="utf-8", errors="ignore")
            code = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
            code = re.sub(r"//.*", "", code)
            lines = code.splitlines()

            type_map: dict[str, set[str]] = {k: set(v) for k, v in forbidden_by_type.items()}
            for m in derived_pat.finditer(code):
                comp_name, base_type = m.group(1), m.group(2)
                if base_type not in forbidden_by_type:
                    continue
                brace_start = m.end() - 1
                depth = 1
                pos = brace_start + 1
                while pos < len(code) and depth > 0:
                    ch = code[pos]
                    if ch == "{":
                        depth += 1
                    elif ch == "}":
                        depth -= 1
                    pos += 1
                body_lines = code[brace_start + 1 : pos - 1].splitlines()
                declared = set()
                bdepth = 0
                for bln in body_lines:
                    if bdepth == 0:
                        pm = declared_prop_pat.match(bln)
                        if pm:
                            declared.add(pm.group(1))
                    bdepth += bln.count("{") - bln.count("}")
                type_map[comp_name] = set(forbidden_by_type[base_type]) - declared

            type_pats = [
                (name, re.compile(rf"(?<![.\w]){re.escape(name)}\s*\{{"))
                for name in type_map
            ]
            for i, ln in enumerate(lines, 1):
                for name, pat in type_pats:
                    if not pat.search(ln):
                        continue
                    bad_props = type_map[name]
                    if not bad_props:
                        continue
                    depth = ln.count("{") - ln.count("}")
                    j = i
                    while j < len(lines) and depth > 0:
                        bln = lines[j]
                        if depth == 1:
                            for prop in bad_props:
                                if re.search(rf"^\s*{prop}\s*:", bln):
                                    violations.append(f"{rel}:{j + 1}: {name} uses legacy property '{prop}'")
                        depth += bln.count("{") - bln.count("}")
                        j += 1

        self.assertEqual(violations, [], "Legacy properties passed to M3 controls:\n  " + "\n  ".join(violations))


if __name__ == "__main__":
    unittest.main()
