"""D4d bar behavior & overflow engine contract tests.

Pins the D4d contract (shell/ROADMAP.md, D4d row; bar-config.md D4d):
- BarDefaults.DEFAULTS gains the behavior axes with pre-D4d-preserving
  defaults (the ONE deliberate change: hoverPopoutDelay 150 per the D4d-1
  decision) and the per-lane overflow default vocabulary;
- the store: normalizeBarAxes covers every new key, the named setters ride
  setBarAxis with the same clamps, and NO config version bump exists (new
  keys only — nothing to migrate);
- the overflow resolver is a verbatim dux fork (OverflowLayout.js +
  CenterLayout.js) and the relocation host exists (LaneOverflowHost);
- the lane engines live in both orientation hosts, measurement flattens
  entry overrides for dux's top-level placement/priority reads, and the
  hidden sets write back through BarGroup.inOverflow;
- BarGroup carries the measurement/relocation protocol; Media is the
  flexible widget (natural/min/allotted);
- hoverPopouts absorbs the retired clickToShow hardcode across every
  consumer; StyledPopup gains the explicit pinnedOpen path and the axis
  intent delay;
- Bar.qml: the autoHide delay grace + strict unpinning (popup holds only,
  never the sidebar holds), hideOnFullscreen raising to Overlay via the
  CompositorDriver fullscreen face, and the click-through lane mask with
  the dux edge-strip reveal semantics;
- the settings surfaces expose the rows through the named setters.
"""

from __future__ import annotations

import os
import unittest
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")
BAR_DIR = os.path.join(SHELL, "plugins", "bar")
SERVICES_DIR = os.path.join(SHELL, "services")
DUX_BAR = os.path.join(REPO_ROOT, "references", "dux-shell", "quickshell", "Modules", "DBar")

BEHAVIOR_AXES = {
    "autoHideDelay": 0,
    "autoHideStrict": False,
    "hideOnFullscreen": False,
    "clickThrough": False,
    "hoverPopouts": True,
    "hoverPopoutDelay": 150,
}

LANE_OVERFLOW_AXES = {
    "leftOverflowMode": "auto",
    "middleOverflowMode": "auto",
    "rightOverflowMode": "auto",
}


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def dux_original(name: str) -> str:
    """The dux original with our Fork & Trim header block stripped."""
    ours = read(bar_file(name))
    lines = ours.split("\n")
    stripped = []
    in_header = False
    header_done = False
    for line in lines:
        if not header_done and line.startswith("// Fork & Trim:"):
            in_header = True
            continue
        if in_header:
            if line.startswith("//"):
                continue
            in_header = False
            header_done = True
            if line.strip() == "":
                continue
        stripped.append(line)
    ours_stripped = "\n".join(stripped).strip()
    upstream = read(os.path.join(DUX_BAR, name)).strip()
    return ours_stripped, upstream


class BarDefaultsTest(unittest.TestCase):
    """The D4d axes table: defaults preserve the pre-D4d behavior."""

    @classmethod
    def setUpClass(cls):
        cls.defaults = read(os.path.join(SERVICES_DIR, "BarDefaults.js"))

    def test_behavior_axes_defaults(self):
        for key, value in BEHAVIOR_AXES.items():
            self.assertIn(f"{key}: {str(value).lower() if isinstance(value, bool) else value},", self.defaults, key)

    def test_lane_overflow_axes_and_vocabulary(self):
        for key, value in LANE_OVERFLOW_AXES.items():
            self.assertIn(f'{key}: "{value}"', self.defaults, key)
        self.assertIn('var LANE_OVERFLOW_MODES = ["auto", "bar"];', self.defaults)

    def test_behavior_keys_registry_covers_d4d(self):
        for key in list(BEHAVIOR_AXES) + list(LANE_OVERFLOW_AXES):
            self.assertIn(f'"{key}"', self.defaults)


class StoreTest(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.store = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_normalize_covers_every_d4d_axis(self):
        for key in list(BEHAVIOR_AXES) + list(LANE_OVERFLOW_AXES):
            self.assertIn(f"{key}:", self.store, key)

    def test_named_setters_exist(self):
        setters = [
            "setBarAutoHideDelay", "setBarAutoHideStrict", "setBarHideOnFullscreen",
            "setBarClickThrough", "setBarHoverPopouts", "setBarHoverPopoutDelay",
            "setBarLaneOverflowMode",
        ]
        for setter in setters:
            self.assertIn(f"function {setter}(", self.store, setter)

class ForkTest(unittest.TestCase):
    """The dux resolver fork is verbatim (SegmentRoles precedent)."""

    @unittest.skipUnless(os.path.isdir(DUX_BAR), "dux-shell reference baseline is not checked out")
    def test_overflow_layout_fork_is_verbatim_dux(self):
        ours, upstream = dux_original("OverflowLayout.js")
        self.assertIn("Fork & Trim: dux-shell", read(bar_file("OverflowLayout.js")))
        self.assertEqual(ours, upstream)

    @unittest.skipUnless(os.path.isdir(DUX_BAR), "dux-shell reference baseline is not checked out")
    def test_center_layout_fork_is_verbatim_dux(self):
        ours, upstream = dux_original("CenterLayout.js")
        self.assertIn("Fork & Trim: dux-shell", read(bar_file("CenterLayout.js")))
        self.assertEqual(ours, upstream)


class EngineTest(unittest.TestCase):
    """The single host carries the engine and the lane buttons (both axes)."""

    @classmethod
    def setUpClass(cls):
        # D4g: one host file — the former VerticalBarContent merged back.
        cls.content = read(bar_file("BarContent.qml"))
        cls.engine = read(bar_file("BarLayoutEngine.js"))
        cls.overflow = read(bar_file("BarOverflow.js"))
        cls.hosts = (cls.content,)

    def test_engine_lives_in_both_hosts(self):
        for host in self.hosts:
            self.assertIn('import "../common/OverflowLayout.js" as OverflowLayout', host)
            self.assertIn('import "../common/BarOverflow.js" as BarOverflow', host)
            self.assertIn("function overflowMeasure(entries, repeater, zone)", host)
            self.assertIn("function resolveOverflow()", host)
            self.assertIn("function applyOverflow(entries, repeater, hidden, sizes, zone)", host)
            self.assertIn("id: overflowTimer", host)
            self.assertIn("overflowPrevious", host)
        for function in ("function measure(", "function solve(", "function apply(", "function sameGroups(", "function hiddenIds(", "function segmentRoles(", "function fitSpan("):
            self.assertIn(function, self.overflow)

    def test_measurement_flattens_overrides_for_dux_reads(self):
        # dux placement()/priority() read TOP-LEVEL entry keys; our storage
        # nests them in overrides — the flatten must stay at the boundary.
        self.assertIn("Object.assign({", self.engine)
        self.assertIn("widgetId: entries[i].widgetId", self.engine)
        self.assertIn("}, entries[i].overrides || {});", self.engine)
        self.assertIn("OverflowLayout.placement(flat, fallback)", self.engine)
        for host in self.hosts:
            self.assertIn("BarOverflow.measure(entries, repeater, zone, root, BarLayoutEngine, OverflowLayout)", host)
            self.assertIn("}, root.overflowPrevious, OverflowLayout);", host)
        self.assertIn("return BarLayoutEngine.overflowMeasure(entries, repeater, zone, root, OverflowLayout);", self.overflow)
        self.assertIn("restoreMargin: 4", self.overflow)

    def test_lane_default_resolves_through_the_axes(self):
        # D4e: per-bar — the host resolves the lane default through its
        # own entry's axes (root.axes), never the settings-facing views.
        self.assertIn('root.axes[zone + "OverflowMode"]', self.engine)
        self.assertEqual(self.engine.count('root.axes[zone + "OverflowMode"]'), 1)

    def test_buttons_mount_in_all_six_rows(self):
        # Single-tree lane hosts (D4i去冗余): 3 zones = 3 LaneOverflowHost instances.
        self.assertEqual(self.content.count("LaneOverflowHost {"), 3)
        for id_name in ("leftOverflowHost", "middleOverflowHost", "rightOverflowHost"):
            self.assertIn(f"id: {id_name}", self.content)

    def test_hidden_groups_feed_the_buttons(self):
        for host in self.hosts:
            self.assertIn("overflowGroups: root.overflowHiddenGroups", host)
            self.assertIn("root.overflowHiddenGroupsLeft = hiddenGroups;", host)
            # Assignments are membership-guarded: a fresh array identity per
            # resolve would close an open popup on every widget resize.
            self.assertIn("function sameGroups(a, b)", host)
            self.assertIn("!root.sameGroups(hiddenGroups, root.overflowHiddenGroupsLeft)", host)

    def test_lane_mask_surfaces_exposed(self):
        self.assertIn("readonly property Item laneMaskLeft: leftLane", self.content)
        self.assertIn("readonly property Item laneMaskMiddle: absoluteCenter", self.content)
        self.assertIn("readonly property Item laneMaskRight: rightLane", self.content)


class GroupProtocolTest(unittest.TestCase):
    """BarCapsule: collapse + measurement + relocation; Media flexibility."""

    @classmethod
    def setUpClass(cls):
        cls.group = read(bar_file("BarCapsule.qml"))
        cls.media = read(bar_file("Media.qml"))
        cls.host = read(bar_file("LaneOverflowHost.qml"))

    def test_overflow_collapse_folds_into_has_content(self):
        self.assertIn("property bool inOverflow: false", self.group)
        self.assertIn("!root.inOverflow &&", self.group)

    def test_measurement_protocol(self):
        self.assertIn("readonly property real overflowEntrySize:", self.group)
        self.assertIn("readonly property real overflowEntryMin:", self.group)
        self.assertIn('"naturalPrimarySize" in root.singleItem', self.group)
        self.assertIn('return Math.min(root.singleItem.minimumPrimarySize + root.basePadding * 2, root.overflowEntrySize);', self.group)

    def test_relocation_api(self):
        self.assertIn("function setWidgetHost(host)", self.group)
        self.assertIn("function restoreWidget()", self.group)
        self.assertIn("function setOverflowAllotment(size: real): void", self.group)
        self.assertIn("root.widgetLoader.parent = host;", self.group)
        self.assertIn("readonly property Item widgetLoader: root.isGroup ? groupHost : singleLoader", self.group)

    def test_media_flexible_protocol(self):
        self.assertIn("property real allottedPrimarySize: -1", self.media)
        self.assertIn("readonly property real naturalPrimarySize:", self.media)
        self.assertIn("readonly property real minimumPrimarySize:", self.media)
        self.assertIn("root.allottedPrimarySize > 0 ?", self.media)

    def test_lane_overflow_host_shape(self):
        self.assertIn("property var overflowGroups: []", self.host)
        self.assertIn("function toggle(): void", self.host)
        self.assertIn("OverflowLayout.expanderIcon(root.barAxes.position, root.open)", self.host)
        self.assertIn("hoverActivates: false", self.host)
        self.assertIn("closeOnOutsideClick: true", self.host)
        # Restore-before-deactivate: the popup window tree is destroyed on
        # deactivate, hosted loaders must never ride it down.
        self.assertIn("if (group.widgetLoader && group.widgetLoader.parent === popupColumn)", self.host)
        self.assertIn("popup.pinnedOpen = false;", self.host)


class HoverPopoutsTest(unittest.TestCase):
    """The axis absorbs the retired clickToShow hardcode."""

    CONSUMERS = (
        "ClockWidget.qml", "BatteryIndicator.qml",
        "NetworkSpeed.qml", "WeatherBar.qml", "Media.qml",
    )

    def test_no_click_to_show_survives(self):
        hits = []
        for path in bar_files():
            if path.suffix not in (".qml", ".js"):
                continue
            if "clickToShow" in read(str(path)):
                hits.append(str(path.relative_to(BAR_DIR)))
        for root_dir in (SERVICES_DIR,):
            for name in os.listdir(root_dir):
                if not name.endswith(".qml") and not name.endswith(".js"):
                    continue
                if "clickToShow" in read(os.path.join(root_dir, name)):
                    hits.append(name)
        self.assertEqual(hits, [], f"clickToShow survived in: {hits}")

    def test_consumers_bind_the_axis(self):
        # D4e: the read goes through the owning bar (widgetBar injection,
        # per-bar) with the settings-facing entry as the standalone
        # fallback — same axis, scoped.
        for name in self.CONSUMERS[:-1]:
            source = read(bar_file(name))
            self.assertIn("property var widgetBar: null", source, name)
            self.assertIn("readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes", source, name)
            self.assertIn("!root.barAxes.hoverPopouts", source, name)
        self.assertIn("hoverPopouts", read(bar_file("BarBehaviorSection.qml")))

    def test_styled_popup_pinned_open_and_axis_delay(self):
        popup = read(bar_file("StyledPopup.qml"))
        self.assertIn("property bool pinnedOpen: false", popup)
        self.assertIn("readonly property bool wantOpen: root._hoverHold || root.pinnedOpen", popup)
        self.assertIn("active: root.wantOpen || root._keepMounted", popup)
        self.assertIn("property var widgetBar: null", popup)
        self.assertIn("readonly property var barAxes: widgetBar ? widgetBar.axes : PersonalizationConfig.barAxes", popup)
        self.assertIn("property int hoverOpenDelay: root.barAxes.hoverPopoutDelay", popup)
        self.assertNotIn("hoverOpenDelay: 400", popup)


class BarBehaviorTest(unittest.TestCase):
    """Bar.qml: delay grace, strict unpinning, fullscreen raise, mask."""

    @classmethod
    def setUpClass(cls):
        cls.bar = read(bar_file("Bar.qml"))
        cls.niri = read(os.path.join(SHELL, "plugins", "niri", "Driver.qml"))
        cls.driver = read(os.path.join(SERVICES_DIR, "CompositorDriver.qml"))

    def test_delay_grace_wiring(self):
        self.assertIn("property bool hideHold: false", self.bar)
        self.assertIn("id: hideHoldTimer", self.bar)
        self.assertIn("barRoot.autoHideEnabled && barRoot.hideDelay > 0", self.bar)
        self.assertIn("!barRoot.mustShow && !barRoot.hideHold", self.bar)

    def test_strict_gates_only_popup_holds(self):
        self.assertIn("!barRoot.strictHide)\n                                                barRoot.contextMenuHold = true", self.bar)
        self.assertIn("!barRoot.strictHide)\n                                                barRoot.mediaControlsHold = true", self.bar)
        for dead in ("leftSidebarHold", "rightSidebarHold", "controlPanelHold",
                     "styleEditorHold", "presentationOutput", "barStyleEditorOpen",
                     "overviewOpen"):
            self.assertNotIn(dead, self.bar, f"dead hold state returned: {dead}")

    def test_fullscreen_raise(self):
        self.assertIn("readonly property bool fullscreenAutoHide:", self.bar)
        self.assertIn("CompositorDriver.fullscreenToplevelOnScreen(barRoot.outputName)", self.bar)
        self.assertIn("barRoot.fullscreenAutoHide ? WlrLayer.Overlay : WlrLayer.Top", self.bar)
        # D4e: autoHide is a per-entry axis (barRoot.axes), not the bridge.
        self.assertIn("(barRoot.axes.autoHide === true) || barRoot.fullscreenAutoHide", self.bar)

    def test_fullscreen_state_face(self):
        self.assertIn("CompositorModel.fullscreenToplevelOnScreen(root.windows, root.workspacesMap, outputName)", self.niri)
        self.assertIn("function fullscreenToplevelOnScreen(outputName)", self.niri)
        self.assertIn("_driver.fullscreenToplevelOnScreen(outputName)", self.driver)

    def test_click_through_mask_swaps_to_lanes(self):
        self.assertIn("barRoot.clickThroughEnabled ? null : hoverMaskRegion", self.bar)
        self.assertIn("barRoot.clickThroughEnabled ? barRoot.laneMaskLeft : null", self.bar)
        self.assertIn("barRoot.clickThroughEnabled ? barRoot.laneMaskMiddle : null", self.bar)
        self.assertIn("barRoot.clickThroughEnabled ? barRoot.laneMaskRight : null", self.bar)

    def test_dux_reveal_semantics_ported(self):
        self.assertIn("property bool gapEnterSuppressed: false", self.bar)
        self.assertIn("function inEdgeStrip(): bool", self.bar)
        self.assertIn("id: revealSettle", self.bar)
        self.assertIn("barRoot.gapEnterSuppressed = !barRoot.inEdgeStrip();", self.bar)


class SettingsPageTest(unittest.TestCase):
    """Behavior group + per-instance overflow rows."""

    @classmethod
    def setUpClass(cls):
        cls.behavior = read(bar_file("BarBehaviorSection.qml"))
        cls.widget_page = read(bar_file("BarWidgetPage.qml"))

    def test_behavior_group_rows(self):
        for text in (
            "setBarAutoHideDelay", "setBarAutoHideStrict", "setBarHideOnFullscreen",
            "setBarClickThrough", "setBarHoverPopouts", "setBarHoverPopoutDelay",
        ):
            self.assertIn(text, self.behavior)
        self.assertIn("setBarAutoHideMode", self.behavior)
        self.assertIn("autoHideModePicker", self.behavior)

    def test_widget_editor_overflow_group(self):
        self.assertIn('["spacer", "separator", "island"].indexOf(root.widgetId) === -1', self.widget_page)
        self.assertIn('"value": "section"', self.widget_page)
        self.assertIn('"value": "always"', self.widget_page)
        self.assertIn('root.set("overflowMode"', self.widget_page)
        self.assertIn('root.set("overflowPriority"', self.widget_page)


if __name__ == "__main__":
    unittest.main()
