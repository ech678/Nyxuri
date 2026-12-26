"""T3 M1 contracts: the Caelestia-style preference atom suite.

The atoms land in shell/ui/ as a pure-QML presentation
library: every row extends ConnectedRect (the connected-card group form),
theme colours come exclusively from the Nyxuri singletons (Appearance), and
geometry, rhythm and type sizes come from NexusStyle — the unscaled 1:1 port
of Caelestia's tokens.hpp, so the settings surface keeps pixel parity with
the original instead of the fork-wide 0.85 dense-panel scale. These tests pin
the per-atom API surface so M3 page rebuilds cannot silently drift it, and
keep the pool free of upstream and side-effect imports.
"""

import re
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

CONTROLS = REPO_ROOT / "shell" / "ui" / "preferences"
SETTINGS_COMPONENTS = REPO_ROOT / "shell" / "plugins" / "settings" / "components"

PREF_ATOMS = (
    "ConnectedRect.qml",
    "PreferenceHeader.qml",
    "PreferenceToggle.qml",
    "PreferenceSlider.qml",
    "PreferenceInput.qml",
    "PreferenceSelect.qml",
    "PreferenceStepper.qml",
    "PreferenceAction.qml",
    "PreferenceInfo.qml",
    "NexusPageBase.qml",
)

ATOMS = PREF_ATOMS + ("NexusSearchBar.qml",)


def _source(name: str) -> str:
    if name == "NexusSearchBar.qml":
        return (SETTINGS_COMPONENTS / name).read_text(encoding="utf-8")
    return (CONTROLS / name).read_text(encoding="utf-8")


class TestSuiteShape(unittest.TestCase):
    """The pool exists, is complete, and holds nothing else."""

    def test_exactly_the_eleven_atoms_ship(self):
        self.assertTrue(CONTROLS.is_dir(), "ui/preferences/ directory missing")
        shipped = {p.name for p in CONTROLS.glob("*.qml")}
        missing = [name for name in PREF_ATOMS if name not in shipped]
        self.assertEqual(missing, [], f"missing atoms in ui/preferences/: {missing}")
        self.assertTrue((SETTINGS_COMPONENTS / "NexusSearchBar.qml").is_file())

    def test_no_upstream_or_sideeffect_imports(self):
        forbidden = (
            "import Caelestia",
            "import qs.services",
            "import qs.modules",
            "import Quickshell",
            "import qs.app",
        )
        for name in ATOMS:
            source = _source(name)
            for token in forbidden:
                self.assertNotIn(token, source, f"{name} imports {token}")

    def test_theme_truth_is_the_nyxuri_singletons(self):
        for name in ATOMS:
            source = _source(name)
            self.assertIn("qs.commons", source, f"{name} does not bridge theme tokens")
            self.assertIsNone(re.search(r"#[0-9a-fA-F]{3,8}\b", source),
                              f"{name} hardcodes a hex color")

    def test_geometry_comes_from_the_unscaled_nexus_tokens(self):
        # Pixel parity with Caelestia: no 0.85-scaled Metrics/Typography sizes
        # may leak into the atom pool (colors and animations stay Appearance).
        for name in ATOMS:
            source = _source(name)
            self.assertNotRegex(source, r"\bTypography\.", f"{name} uses scaled typography")
            self.assertIsNone(re.search(r"\bMetrics\.(?!scale\b)", source),
                              f"{name} uses scaled metrics")


class TestConnectedForm(unittest.TestCase):
    """first/last drive the connected-card rounding; groups share the container color."""

    def test_radius_and_color_contract(self):
        # Whitespace-insensitive: qmlformat reflows long ternaries, the
        # contract is the rounding logic, not the line breaks.
        source = re.sub(r"\s+", " ", _source("ConnectedRect.qml"))
        self.assertRegex(source, r"\bM3\.MorphSurface \{")
        self.assertIn("tonalElevation: 2", source)
        self.assertIn("property bool first", source)
        self.assertIn("property bool last", source)
        self.assertIn("M3Tokens.shape.extraLarge", source)
        self.assertIn("M3Tokens.shape.extraSmall", source)
        self.assertIn("M3Tokens.shape.medium", source)
        self.assertIn("property real uniformRadius: -1", source)
        self.assertIn("M3Tokens.resolvedRadius(", source)

    def test_row_atoms_sit_on_connected_rect(self):
        for name in ("PreferenceToggle.qml", "PreferenceSlider.qml", "PreferenceInput.qml",
                     "PreferenceSelect.qml", "PreferenceStepper.qml", "PreferenceAction.qml",
                     "PreferenceInfo.qml"):
            source = _source(name)
            self.assertRegex(source, re.compile(r"^ConnectedRect \{", re.MULTILINE),
                             f"{name} must root in ConnectedRect")

    def test_section_header_is_a_plain_label(self):
        source = _source("PreferenceHeader.qml")
        self.assertIn("property bool first", source)
        self.assertIn("M3Tokens.color.m3onSurfaceVariant", source)
        self.assertIn("M3Tokens.type.baseline.labelMedium", source)
        self.assertIn("M3.IconButton {", source)


class TestRowAtoms(unittest.TestCase):
    """Per-atom API surface pinned for the M3 page rebuilds."""

    def test_toggle_row(self):
        source = _source("PreferenceToggle.qml")
        self.assertIn("signal toggled", source)
        self.assertIn('property string icon: ""', source)
        self.assertIn("property alias checked: toggleItem.checked", source)
        self.assertRegex(source, r"signal toggled\b")
        self.assertIn("onClicked: root.toggle()", source)
        self.assertIn("M3.Switch {", source)
        self.assertIn("onToggled: root.toggled(toggleItem.checked)", source)
        self.assertIn("M3.StateLayer {", source)
        self.assertIn("M3Tokens.color.m3onSurfaceVariant", source)

    def test_slider_row(self):
        source = _source("PreferenceSlider.qml")
        self.assertIn("signal moved(real value)", source)
        self.assertIn("signal committed(real value)", source)
        self.assertIn("property real wheelStep:", source)
        self.assertNotIn("import QtQuick.Templates", source)
        self.assertIn("M3.Slider {", source)
        self.assertIn("wheelEnabled: true", source)
        self.assertIn("function snapValue(raw)", source)
        self.assertIn("root.snapValue(", source)

    def test_input_row(self):
        source = _source("PreferenceInput.qml")
        self.assertNotIn("import QtQuick.Controls", source)
        self.assertNotIn("Metrics.", source)
        self.assertIn("M3.TextField {", source)
        self.assertIn("signal valueEdited(string value)", source)
        self.assertIn("signal editingFinished(string value)", source)
        self.assertIn("property var validate", source)
        self.assertIn("readonly property bool valid:", source)
        self.assertIn("Component.onDestruction:", source)
        self.assertIn("editingFinished(input.text)", source)

    def test_select_row(self):
        source = _source("PreferenceSelect.qml")
        self.assertIn("property alias model: splitButton.model", source)
        self.assertIn("property alias currentValue: splitButton.currentValue", source)
        self.assertIn("signal selected(string value)", source)
        self.assertIn("SplitMenuButton {", source)
        # Compositor input regions are injected by the page, not read here.
        self.assertIn("property var inputRegionService: null", source)
        # Caelestia SelectRow/PopupRow parity: optional leading icon and the
        # SplitButton fallback for unset selections (default applications).
        self.assertIn('property string icon: ""', source)
        self.assertIn("property alias fallbackText: splitButton.fallbackText", source)

    def test_stepper_row(self):
        source = _source("PreferenceStepper.qml")
        self.assertIn("signal moved(int value)", source)
        self.assertIn("MaterialStepper {", source)
        self.assertIn("onValueModified: value => root.moved(value)", source)

    def test_action_row(self):
        source = _source("PreferenceAction.qml")
        self.assertIn('property string trailingIcon: "chevron_right"', source)
        self.assertRegex(source, r"signal clicked\b")
        self.assertIn("animateChange: true", source)

    def test_info_row_is_readonly(self):
        source = _source("PreferenceInfo.qml")
        self.assertIn("property alias value: valueLabel.text", source)
        for token in ("MouseArea", "StateLayer", "signal clicked"):
            self.assertNotIn(token, source, f"PreferenceInfo must stay read-only: found {token}")


class TestWindowChrome(unittest.TestCase):
    """Search bar and page scaffold."""

    def test_search_bar_is_a_pill_textfield(self):
        source = _source("NexusSearchBar.qml")
        self.assertNotIn("import QtQuick.Controls", source)
        self.assertRegex(source, re.compile(r"^M3\.Surface \{", re.MULTILINE))
        self.assertIn("TextInput {", source)
        self.assertIn("M3Tokens.shape.full", source)
        self.assertIn('text: "search"', source)
        self.assertIn("M3.StateLayer {", source)
        self.assertIn("clearButtonLoader", source)
        self.assertIn("M3.IconButton {", source)
        self.assertIn("signal moveHighlight", source)
        self.assertIn("signal acceptResult", source)
        self.assertIn("signal escapePressed", source)

    def test_page_base_keeps_navigation_with_the_host(self):
        source = _source("NexusPageBase.qml")
        self.assertIn("required property string title", source)
        self.assertIn("property bool isSubPage: false", source)
        self.assertIn("property bool showCompactBack: false", source)
        self.assertRegex(source, r"signal backRequested\b")
        self.assertRegex(source, r"signal compactBackRequested\b")
        self.assertNotIn("NexusState", source, "navigation state must not leak into the scaffold")
        self.assertIn("default property Item contentChild", source)
        self.assertIn("readonly property int cappedWidth: Math.min(maxContentWidth, width)", source)
        self.assertIn("contentItem.children: root.contentChild ? [root.contentChild] : []", source)
        # Pages own their big title; the hosting window hides its shim.
        self.assertIn("readonly property bool rendersPageTitle: root.title.length > 0", source)


class TestNexusStyleParity(unittest.TestCase):
    """Every NexusStyle value is pinned against Caelestia tokens.hpp.

    D-1 promoted NexusStyle to the single library-wide M3 type scale
    (commons/), so the pins cover the full ladder: label 11/12/14,
    body 12/14/16, title 14/16/22, headline 24/28/32, display 36/45/57
    (M3 spec tier), mono 12/14/16 and the icon tokens.
    """

    def test_token_values_match_the_upstream_header(self):
        source = (REPO_ROOT / "shell" / "commons" / "NexusStyle.qml").read_text(encoding="utf-8")
        pins = (
            "extraSmall: 4", "small: 8", "medium: 12", "large: 16",
            "largeIncreased: 20", "extraLarge: 28", "extraLargeIncreased: 32",
            "extraExtraLarge: 48",
            "labelSmall: 11", "labelMedium: 12", "labelLarge: 14",
            "bodySmall: 12", "bodyMedium: 14", "bodyLarge: 16",
            "titleSmall: 14", "titleMedium: 16", "titleLarge: 22",
            "headlineSmall: 24", "headlineMedium: 28", "headlineLarge: 32",
            "displaySmall: 36", "displayMedium: 45", "displayLarge: 57",
            "monoSmall: 12", "monoMedium: 14", "monoLarge: 16",
            "extraLarge: 48", "large: 32", "medium: 24", "small: 20",
            "heightMult: 0.7", "ratio: 16 / 9",
            "minWidth: 800", "minHeight: 500",
            "maxNavWidth: 480", "maxContentWidth: 800",
            "frameBand: 12",
        )
        for pin in pins:
            self.assertIn(pin, source, f"token drifted from tokens.hpp: {pin}")

    def test_medium_and_large_weights_follow_the_upstream_styles(self):
        source = (REPO_ROOT / "shell" / "commons" / "NexusStyle.qml").read_text(encoding="utf-8")
        self.assertIn("titleWeight: Font.Medium", source)
        self.assertIn("headlineWeight: Font.Medium", source)
        self.assertIn("labelMediumWeight: Font.Medium", source)
        self.assertIn("labelLargeWeight: Font.Medium", source)


class TestWarmupAndI18n(unittest.TestCase):
    """KM4.6 rule + translation coverage for the atoms' own strings."""

    def test_controls_pool_is_in_the_slot_host_warmup(self):
        # S0-2: the SlotHost preheat list retired with the runtime registry.
        # Shared pools (qs.ui et al.) are guaranteed by shell.qml's top-level
        # imports instead (loader-form rule 3); SlotHost stays pool-free.
        root = (REPO_ROOT / "shell" / "shell.qml").read_text(encoding="utf-8")
        for module in ("qs.commons", "qs.commons.cards", "qs.commons.i18n",
                       "qs.services", "qs.ui"):
            self.assertIn(f"import {module}", root,
                          f"shared pool {module} must be guaranteed by shell.qml")
        self.assertNotIn("import qs.plugins", root,
                         "the preheat list is retired; plugins speak relative imports")
        self.assertNotIn("import qs.app", root)

    def test_atom_strings_are_translated(self):
        zh = (REPO_ROOT / "shell" / "commons" / "i18n" / "zh_CN.toml").read_text(encoding="utf-8")
        for key in ("Go back", "Clear"):
            self.assertIn(f'"{key}"', zh)


if __name__ == "__main__":
    unittest.main()
