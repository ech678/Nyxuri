
from __future__ import annotations

import os
import unittest
from pathlib import Path

from tests.shell._scan import live_files
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")
BAR_DIR = os.path.join(SHELL, "plugins", "bar")
SERVICES_DIR = os.path.join(SHELL, "services")
UI_DIR = os.path.join(SHELL, "ui")

D4H_AXES = {
    "autoHideSmart": False,
    "pushWindows": False,
    "superReveal": False,
    "peekOnWorkspaceSwitch": False,
}

NEW_ROWS = {
    "Push windows while visible": "setBarPushWindows",
    "Reveal on Super key": "setBarSuperReveal",
    "Peek on workspace switch": "setBarPeekOnWorkspaceSwitch",
}


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class BarDefaultsTest(unittest.TestCase):
    """The D4h axes table: defaults preserve the pre-D4h behavior."""

    @classmethod
    def setUpClass(cls):
        cls.defaults = read(os.path.join(SERVICES_DIR, "BarDefaults.js"))

    def test_behavior_axes_defaults(self):
        for key, value in D4H_AXES.items():
            self.assertIn(f"{key}: false,", self.defaults, key)

    def test_behavior_keys_registry_covers_d4h(self):
        for key in D4H_AXES:
            self.assertIn(f'"{key}"', self.defaults)

    def test_internal_timing_constants(self):
        # One cadence for every bar, no settings rows: super delay carries
        # noctalia show_on_workspace_switch reference.
        self.assertIn("var SUPER_REVEAL_DELAY_MS = 100;", self.defaults)
        self.assertIn("var PEEK_DEBOUNCE_MS = 80;", self.defaults)
        self.assertIn("var PEEK_STAY_MS = 450;", self.defaults)


class StoreTest(unittest.TestCase):
    """PersonalizationConfig: normalization, setters, the mode writer."""

    @classmethod
    def setUpClass(cls):
        cls.store = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_normalize_covers_every_d4h_axis(self):
        # Booleans normalize through the strict `=== true` door like every
        # other behavior axis.
        for key in D4H_AXES:
            self.assertIn(f"{key}: raw.{key} === true", self.store, key)

    def test_named_setters_exist(self):
        for setter in (
            "setBarAutoHideSmart", "setBarPushWindows", "setBarSuperReveal",
            "setBarPeekOnWorkspaceSwitch", "setBarAutoHideMode",
        ):
            self.assertIn(f"function {setter}(", self.store, setter)

    def test_mode_writer_maps_two_keys(self):
        # The segmented control writes both storage keys; each setter stays
        # single-key so the sparse writer sees one deviation per axis.
        self.assertIn('setBarAutoHide(mode === "on" || mode === "smart");', self.store)
        self.assertIn('setBarAutoHideSmart(mode === "smart");', self.store)

class BarWindowTest(unittest.TestCase):
    """Bar.qml: smart hide, per-entry pushWindows/superReveal, the peek."""

    @classmethod
    def setUpClass(cls):
        cls.bar = read(bar_file("Bar.qml"))

    def test_smart_hide_wiring(self):
        self.assertIn("readonly property bool smartHideAxis: barRoot.axes.autoHideSmart === true", self.bar)
        self.assertIn("CompositorDriver.activeWorkspaceForOutput(barRoot.outputName)", self.bar)
        self.assertIn("CompositorDriver.windowsForWorkspace(barRoot.activeWorkspace?.id ?? -1)", self.bar)
        # The autoHide channel extension: smart engages only while the
        # workspace has windows (empty workspace = parked with reservation).
        self.assertIn(
            "(barRoot.axes.autoHide === true) || barRoot.fullscreenAutoHide || (barRoot.smartHideAxis && barRoot.workspaceHasWindows)",
            self.bar,
        )
        # The driver-less guard: probes (no compositor) must read parked.
        self.assertIn("readonly property var activeWorkspace: CompositorDriver.available ?", self.bar)

    def test_push_windows_reads_the_entry_axis(self):
        self.assertIn("readonly property bool pushWindowsWhenShown: barRoot.axes.pushWindows === true", self.bar)
        self.assertNotIn("autoHide?.pushWindows", self.bar)

    def test_super_reveal_reads_the_entry_axis(self):
        self.assertIn("if (barRoot.axes.superReveal !== true)", self.bar)
        self.assertIn("interval: BarDefaults.SUPER_REVEAL_DELAY_MS", self.bar)
        self.assertNotIn("showWhenPressingSuper", self.bar.split("// global showWhenPressingSuper.enable.")[1])

    def test_peek_machinery(self):
        self.assertIn(
            "readonly property bool peekEnabled: (barRoot.axes.autoHide === true || barRoot.smartHideAxis) && barRoot.axes.peekOnWorkspaceSwitch === true",
            self.bar,
        )
        self.assertIn("property bool peekShow: false", self.bar)
        self.assertIn("function noteWorkspaceSwitch(): void", self.bar)
        self.assertIn("id: peekDebounce", self.bar)
        self.assertIn("interval: BarDefaults.PEEK_DEBOUNCE_MS", self.bar)
        self.assertIn("id: peekStay", self.bar)
        self.assertIn("interval: BarDefaults.PEEK_STAY_MS", self.bar)
        # A valid -> valid workspace-id transition is a real switch; the
        # first assignment (driver connecting, peek toggled on) is not.
        self.assertIn("barRoot.peekWorkspaceId >= 0 && barRoot.lastPeekWorkspaceId >= 0", self.bar)
        # The peek rides the mustShow chain (so hideHold and the reveal
        # machinery serve it — no second slide-out implementation).
        self.assertIn(
            "property bool mustShow: pointerShow || superShow || interactionHold || peekShow",
            self.bar,
        )
        # Toggling the axis off mid-peek must not strand the reveal.
        self.assertIn("onPeekEnabledChanged:", self.bar)


class WorkspacesTest(unittest.TestCase):
    """The super-press icon face gates on the owning bar's axis."""

    @classmethod
    def setUpClass(cls):
        cls.workspaces = read(bar_file("Workspaces.qml"))

    def test_super_gating_per_entry(self):
        self.assertIn("root.barAxes.superReveal !== true", self.workspaces)
        self.assertIn("interval: BarDefaults.SUPER_REVEAL_DELAY_MS", self.workspaces)
        self.assertNotIn("showWhenPressingSuper", self.workspaces)
        self.assertIn('import "../../../services/bar/BarDefaults.js" as BarDefaults', self.workspaces)


class BridgeTest(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.bar = read(bar_file("Bar.qml"))

    def test_hover_edge_width_lives_on_bar(self):
        self.assertFalse(os.path.exists(os.path.join(SERVICES_DIR, "Config.qml")))
        self.assertIn("readonly property int edgeHoverWidth: 2", self.bar)
        self.assertNotIn("hoverRegionWidth", self.bar)

    def test_no_live_consumer_reads_the_retired_globals(self):
        # live consumer moved to the entry axes.
        hits = []
        for path in live_files(Path(SHELL), (".qml",)):
            source = read(str(path))
            if "showWhenPressingSuper" in source or "autoHide?.pushWindows" in source or "autoHide.pushWindows" in source:
                hits.append(os.path.relpath(str(path), SHELL))
        # Bar.qml carries one historical note in a comment; strip comments
        # crudely and require nothing else.
        offenders = [h for h in hits if h != os.path.join("plugins", "bar", "Bar.qml")]
        self.assertEqual(offenders, [], f"retired bridge globals read in: {offenders}")


class ScrollZonesTest(unittest.TestCase):
    """BarContent: the strips serve both orientations (D-9)."""

    @classmethod
    def setUpClass(cls):
        cls.content = read(bar_file("BarContent.qml"))
        cls.hint = read(bar_file("ScrollHint.qml"))

    def test_row_strips_keep_lane_relative_split(self):
        self.assertIn("width: root.vertical ? parent.width : Math.max(0, absoluteCenter.x)", self.content)
        self.assertIn(
            "width: root.vertical ? parent.width : Math.max(0, parent.width - (absoluteCenter.x + absoluteCenter.width))",
            self.content,
        )

    def test_rail_halves_along_the_track(self):
        self.assertIn("height: root.vertical ? Math.max(0, absoluteCenter.y) : parent.height", self.content)
        self.assertIn(
            "height: root.vertical ? Math.max(0, parent.height - (absoluteCenter.y + absoluteCenter.height)) : parent.height",
            self.content,
        )

    def test_actions_reuse_the_start_end_axis_pair(self):
        # No new keys: the rail halves keep the start/end actions.
        self.assertIn("onScrollDown: root.performScrollAction(root.leftAction, root.reverseScroll)", self.content)
        self.assertIn("onScrollDown: root.performScrollAction(root.rightAction, root.reverseScroll)", self.content)

    def test_hints_get_seam_sides_on_the_rail(self):
        self.assertIn('side: root.vertical ? "top" : "left"', self.content)
        self.assertIn('side: root.vertical ? "bottom" : "right"', self.content)
        self.assertIn('anchors.bottom: root.side === "top" ? parent.bottom : undefined', self.hint)
        self.assertIn('anchors.top: root.side === "bottom" ? parent.top : undefined', self.hint)

    def test_probe_surface_exposed(self):
        self.assertIn("readonly property var scrollZones: ({", self.content)


class SettingsPageTest(unittest.TestCase):
    """Behavior tab autohide select + mode-gated follow-up rows."""

    @classmethod
    def setUpClass(cls):
        cls.behavior = read(bar_file("BarBehaviorSection.qml"))
        cls.manifest = read(bar_file("manifest.toml"))

    def test_mode_derivation_and_writer(self):
        self.assertIn(
            'readonly property string autoHideModeValue: root.axes.autoHideSmart ? "smart" : (root.axes.autoHide ? "on" : "off")',
            self.behavior,
        )
        self.assertIn("onItemClicked: idx => PersonalizationConfig.setBarAutoHideMode(String(root.autoHideOptions[idx].value))", self.behavior)

    def test_three_state_select_choices(self):
        for key in ("off", "on", "smart"):
            self.assertIn(f'"value": "{key}"', self.behavior, key)

    def test_follow_up_rows_gated_on_active_mode(self):
        self.assertEqual(self.behavior.count("visible: root.axes.autoHide"), 6)

    def test_new_rows_wire_the_named_setters(self):
        for text, setter in NEW_ROWS.items():
            marker = "text: I18n." + 'tr("' + text + '")'
            row_idx = self.behavior.index(marker)
            row = self.behavior[row_idx:row_idx + 500]
            self.assertIn("checked: root.axes.", row, text)
            self.assertIn(f"PersonalizationConfig.{setter}(checked)", row, text)
            self.assertIn(f"PersonalizationConfig.{setter}(BarDefaults.DEFAULTS.", row, text)

    def test_search_anchor_registered_in_manifest(self):
        self.assertIn('anchorId: "bar.behavior.autohide"', self.behavior)
        self.assertIn('id = "bar.behavior.autohide"', self.manifest)


class I18nTest(unittest.TestCase):
    """The dictionary carries the new rows."""

    def test_zh_cn_entries(self):
        zh = read(os.path.join(SHELL, "commons", "i18n", "zh_CN.toml"))
        for source, translation in (
            ("Reserve space when hidden", "隐藏时保留空间"),
            ("Reveal while holding Super", "按住 Super 时显示"),
            ("Peek on workspace switch", "切换工作区时短暂显示"),
        ):
            self.assertIn(f'"{source}" = "{translation}"', zh, source)


if __name__ == "__main__":
    unittest.main()
