"""T3 M2 contracts: the Nexus master-detail settings shell.

The frameless window keeps its entire external API surface (routing, search
deep links, child windows) while the chrome is replaced: retired NavigationRail
family and FloatingActionButton stay dead, the NavPane is the Caelestia-style
master list driven by the M1 atoms, the in-window search is a visual stub
exactly like the original, and every new user-visible string resolves in zh_CN.
Geometry and type come from NexusStyle (unscaled Caelestia token parity).
"""

import re
import json
import subprocess
import tomllib
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
SETTINGS = SHELL / "plugins" / "settings"
CONTROLS = SHELL / "ui"

EXECUTED = (
    "NavigationRailButton.qml",
    "NavigationRailTabArray.qml",
    "NavigationRailExpandButton.qml",
    "FloatingActionButton.qml",
)

WINDOW_API = (
    "function prepareSearchTarget(",
    "function advanceSearchTarget(",
    "function openPage(",
    "function openPageSection(",
    "function applyPendingPageSection(",
    "function closeChildWindows(",
    "function showWindow(",
    "function hideWindow(",
    "function toggleWindow(",
    "function pageSource(",
    'readonly property string currentRouteId:',
    "readonly property var searchPageAnchor:",
    "signal popoutClosed",
)


def _runtime_sources():
    for sub in ("app", "commons", "ui", "services", "plugins"):
        for pattern in ("*.qml", "*.js"):
            yield from (SHELL / sub).rglob(pattern)


def _read(relative):
    return (SETTINGS / relative).read_text(encoding="utf-8")


class TestExecutedChrome(unittest.TestCase):
    """The retired rail family, FAB and the search-results experiment stay dead."""

    def test_executed_files_are_gone(self):
        missing = [name for name in EXECUTED if (SETTINGS / name).exists()]
        self.assertEqual(missing, [], f"executed files resurrected: {missing}")

    def test_no_runtime_reference_survives(self):
        offenders = []
        for path in _runtime_sources():
            if any(name[:-4] in path.read_text(encoding="utf-8") for name in EXECUTED):
                offenders.append(path.relative_to(REPO_ROOT))
        self.assertEqual(offenders, [], f"runtime code still references executed chrome: {offenders}")


class TestWindowShellIsReskinnedNotRewired(unittest.TestCase):
    """Chrome replaced, external behaviour surface intact."""

    def test_window_api_surface_is_pinned(self):
        source = _read("ControlCenterWindow.qml")
        for token in WINDOW_API:
            self.assertIn(token, source, f"window lost API token: {token}")

    def test_wayland_title_is_stable_for_focus_matching(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn('title: "nyxuri-settings"', source,
                      "SettingsBackend.focusWindow() matches this exact title")

    def test_destruction_still_closes_child_windows(self):
        self.assertIn("Component.onDestruction: root.closeChildWindows()",
                      _read("ControlCenterWindow.qml"))

    def test_two_zone_chrome_matches_the_original(self):
        source = re.sub(r"\s+", " ", _read("ControlCenterWindow.qml"))
        # Side-by-side non-overlapping M3 List-Detail panes driven by
        # M3Tokens.material (zero double-alpha seam), 600/840/1200dp breakpoints.
        self.assertIn("color: M3Tokens.material.surfaceColor(M3Tokens.color.m3surface, -1, true)", source)
        self.assertIn("anchors.leftMargin: navZone.visible ? Math.max(0, Math.min(parent.width, navZone.x + navZone.width)) : 0", source)
        self.assertIn("M3Tokens.color.m3surfaceContainerLow", source)
        self.assertIn("isCompactBreakpoint: root.width < M3Tokens.dp(600)", source)
        self.assertIn("isSinglePane: root.width < M3Tokens.dp(840)", source)
        self.assertIn("property real _detailProgress: 0", source)
        self.assertIn("id: paneSlideAnim", source)
        self.assertNotIn("Behavior on x", source,
                         "panes must not lag behind live window resizes")
        self.assertIn("paneMargin: root.isCompactBreakpoint ? M3Tokens.padding.large : M3Tokens.padding.extraLarge", source)
        self.assertIn("showCompactBack", source)
        self.assertIn("onCompactBackRequested", source)
        self.assertNotIn("detailSheet", source)
        self.assertNotIn("topAppBar", source)
        self.assertIn("CompositorBlurRegion {", source)
        self.assertIn("DragHandler {", source, "window must stay draggable without a titlebar")
        self.assertNotIn("QtQuick.Controls.Material", source)
        self.assertNotIn("Metrics.", source)
        self.assertNotIn("titlebar", source)
        self.assertNotIn("navExpanded", source)
        self.assertNotIn('text: I18n.tr("Settings")', source, "the old centred title is retired")

    def test_window_uses_caelestia_proportions(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("* 0.7", source)
        self.assertIn("* (16 / 9)", source)
        self.assertIn("Math.max(M3Tokens.dp(500)", source)
        self.assertIn("Math.max(M3Tokens.dp(800)", source)
        # Quickshell 0.3.2 collapses the window to minimum when minimumSize is assigned.
        self.assertNotIn("minimumSize", source)
        self.assertNotIn("minimumWidth", source)
        self.assertNotIn("minimumHeight", source)

    def test_nav_width_holds_a_stable_quarter(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("Math.max( M3Tokens.dp(280)", re.sub(r"\s+", " ", source))
        self.assertIn("Math.min(M3Tokens.dp(412)", source)
        self.assertIn("root.width * 0.28", source)

    def test_no_settings_tooltip_uses_visible_without_extra_condition(self):
        for path in sorted(SETTINGS.glob("*.qml")):
            text = path.read_text(encoding="utf-8")
            for match in re.finditer(r"PopupToolTip\s*\{([^}]*)\}", text, re.S):
                body = match.group(1)
                if re.search(r"\bvisible\s*:", body):
                    self.assertIn(
                        "extraVisibleCondition",
                        body,
                        f"{path.name}: PopupToolTip uses visible: without extraVisibleCondition:",
                    )

    def test_close_chip_is_retired(self):
        # Author decision (2026-10-25): no window button at all — closing
        # rides the mod+i toggle and the compositor.
        source = _read("ControlCenterWindow.qml")
        for dead in ("closeButton", "m3error", 'text: "close"', "Accessible.name"):
            self.assertNotIn(dead, source, f"close-chip remnant: {dead}")

    def test_route_title_responds_to_the_current_route(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("M3Tokens.type.baseline.titleLarge", source)
        self.assertIn("fadeOutAnim", source)
        self.assertIn("switchAnim", source)
        self.assertIn("SettingsPageHost {", source)

    def test_route_title_shim_steps_aside_for_self_titled_pages(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("readonly property bool pageRendersTitle: pageLoader.item && pageLoader.item.rendersPageTitle === true", source)
        self.assertIn("visible: !root.pageRendersTitle", source)
        self.assertNotIn("suppressHeader", source)

    def test_switch_animation_is_direction_aware_and_container_level(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("animationsEnabled: false", source,
                      "the host swaps layers instantly; the container animates")
        self.assertIn("asynchronous: true", source,
                      "next page incubates in parallel during fade-out")
        self.assertIn("pageLoader.holdPresentation = true", source)
        self.assertIn("id: fadeOutAnim", source)
        self.assertIn("id: switchAnim", source)
        self.assertIn("pageSlideTranslate", source)
        self.assertIn('schemeOverride: "standard"', source,
                      "common page transitions stay non-bouncy per M3 transitions.md")
        self.assertIn("M3.EffectsAnim {", source)
        self.assertIn("M3.SpatialAnim {", source)

    def test_route_descriptions_bridge_through_the_catalog(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("SpotlightCatalog.description(", source,
                      "subtitles must use the translated catalog bridge, not raw JSON")

    def test_pages_dynamically_filter_by_state_projection(self):
        source = _read("ControlCenterWindow.qml")
        self.assertIn("StateProjection.isEnabledUnit(entry.pluginId)", source,
                      "disabled plugins must have their settings tabs dynamically filtered")
        self.assertIn("onPagesChanged", source)
        self.assertIn("currentPage = Math.max(0, pages.length - 1)", source,
                      "current page must clamp when tabs shrink")

    def test_pane_stays_presentation_only(self):
        pane = _read("nav/NexusNavPane.qml")
        self.assertNotIn("SettingsBackend", pane,
                         "the pane is presentation; behaviour stays with the window")


class TestNavPaneComposition(unittest.TestCase):
    """The master list is built from the M1 atoms, not a parallel system."""

    def test_nav_files_live_in_the_settings_nav_dir(self):
        for name in ("NexusNavPane.qml", "NexusNavRow.qml"):
            self.assertTrue((SETTINGS / "nav" / name).is_file(), f"{name} missing from plugins/settings/nav")
            self.assertFalse((CONTROLS / name).exists(),
                             f"{name} must not leak into the atom pool")

    def test_atom_pool_is_untouched_by_the_shell(self):
        # Preference atoms live in ui/preferences/; NexusSearchBar lives in plugins/settings/components/.
        try:
            from tests.shell.ui.test_preference_atoms import PREF_ATOMS
        except ImportError:
            from test_preference_atoms import PREF_ATOMS
        prefs_dir = CONTROLS / "preferences"
        for name in PREF_ATOMS:
            self.assertTrue((prefs_dir / name).is_file(), f"{name} missing from ui/preferences/")
        self.assertTrue((SETTINGS / "components" / "NexusSearchBar.qml").is_file())
        self.assertFalse((SETTINGS / "controls").exists(),
                         "the old settings/controls pool must stay gone (S0-1)")

    def test_pane_composes_the_atoms(self):
        source = _read("nav/NexusNavPane.qml")
        for token in ("NexusSearchBar {", "NexusNavRow {", "VerticalFadeFlickable {"):
            self.assertIn(token, source, f"NavPane must compose {token}")
        self.assertNotIn("ScrollBar", source, "the original list fades at the edges, no scrollbar")

    def test_pane_carries_no_footer_actions(self):
        # Author decision (2026-10-25): the nav list is search + rows, pure
        # like the original — the configuration quick actions live in About.
        source = _read("nav/NexusNavPane.qml")
        for dead in ("PreferenceAction", "configEditRequested", "configCopyRequested",
                     "configPath", "justCopied"):
            self.assertNotIn(dead, source, f"footer remnant in the nav pane: {dead}")

    def test_search_is_a_stub_like_the_original(self):
        source = _read("nav/NexusNavPane.qml")
        for token in ("property var searchEntries:", "filteredSearchResults",
                      "signal searchEntryActivated("):
            self.assertIn(token, source,
                          f"live SpotlightCatalog search contract missing: {token}")
        self.assertNotIn("avatarShortcut", source)
        self.assertNotIn("MultiEffect", source)

    def test_categories_are_purely_geometric(self):
        source = _read("nav/NexusNavPane.qml")
        self.assertNotIn("PreferenceHeader", source)
        self.assertNotIn("groupTitle", source,
                         "original sidebar uses pure geometric grouping with no text headers")
        self.assertIn("groupStart", source,
                      "category starts drive the extra gap plus connected rounding")
        self.assertIn("NexusNavMath.buildNavModel(root.routes, root.showActiveIndicator ? root.currentIndex : -1)",
                      source, "an active pill softens neighboring meeting corners only when shown")
        self.assertIn("spacing: M3Tokens.dp(2)", source,
                      "segmented list gap matches M3E List.SegmentedGap (2dp)")
        # Repeater must bind to the stable `root.routes` array so changing
        # `currentIndex` reuses delegates instead of tearing them down and
        # triggering ensureRowVisible() on orphaned items with parent === null.
        self.assertIn("id: navRepeater\n\n                model: root.routes", source)
        self.assertIn("_isDescendantOf(row, navList.contentItem)", source)
        self.assertIn("const minY = navList.originY - navList.topMargin;", source)
        self.assertIn("const maxY = Math.max(minY, navList.originY + navList.contentHeight - navList.height + navList.bottomMargin);", source)

    def _nav_model(self, routes, active_index):
        source = (SETTINGS / "nav" / "NexusNavMath.js").read_text(encoding="utf-8")
        script = "\n".join([
            "const vm = require('vm');",
            "const ctx = {};",
            "vm.createContext(ctx);",
            "vm.runInContext(" + json.dumps(source.replace(".pragma library", "")) + ", ctx);",
            "const routes = " + json.dumps(routes) + ";",
            "const rows = ctx.buildNavModel(routes, " + json.dumps(active_index) + ");",
            "console.log(JSON.stringify(rows.map(r => ({id: r.route.id, first: r.first, last: r.last, groupStart: r.groupStart}))));",
        ])
        result = subprocess.run(["node", "-e", script], capture_output=True, text=True, check=True)
        return {row["id"]: row for row in json.loads(result.stdout)}

    def test_active_row_softens_neighbor_corners(self):
        routes = [
            {"id": "network", "group": "connectivity"},
            {"id": "connected-devices", "group": "connectivity"},
            {"id": "spotlight", "group": "keyboard"},
            {"id": "clipboard", "group": "keyboard"},
            {"id": "about", "group": "about"},
        ]
        grouped = self._nav_model(routes, -1)
        self.assertTrue(grouped["spotlight"]["first"])
        self.assertFalse(grouped["spotlight"]["last"])
        self.assertFalse(grouped["clipboard"]["first"])
        self.assertTrue(grouped["clipboard"]["last"])
        active = self._nav_model(routes, 3)
        self.assertTrue(active["spotlight"]["last"],
                        "the row above an active pill rounds its bottom corners to avoid a notch")
        self.assertTrue(active["spotlight"]["first"])
        self.assertTrue(active["clipboard"]["last"])
        chain = [
            {"id": "a", "group": "g"},
            {"id": "b", "group": "g"},
            {"id": "c", "group": "g"},
        ]
        middle = self._nav_model(chain, 1)
        self.assertTrue(middle["a"]["first"])
        self.assertTrue(middle["a"]["last"])
        self.assertTrue(middle["c"]["first"])
        self.assertTrue(middle["c"]["last"])
        first = self._nav_model(chain, 0)
        self.assertTrue(first["b"]["first"])
        last = self._nav_model(chain, 2)
        self.assertTrue(last["b"]["last"])

    def test_row_matches_android_expressive_tokens(self):
        source = re.sub(r"\s+", " ", _read("nav/NexusNavRow.qml"))
        self.assertIn("ConnectedRect {", source)
        self.assertIn("M3.StateLayer {", source)
        self.assertIn("property string description:", source)
        self.assertIn("M3Tokens.shape.full", source)
        self.assertIn("M3Tokens.shape.largeIncreased", source)
        self.assertNotIn("M3Tokens.shape.extraLargeIncreased", source)
        self.assertNotIn("M3Tokens.shape.medium", source)
        self.assertIn("M3Tokens.color.m3secondaryContainer", source)
        self.assertIn("M3Tokens.color.m3onSecondaryContainer", source)
        self.assertIn("M3Tokens.color.m3surfaceContainerHigh", source)
        self.assertNotIn("frostedCardColor(", source,
                         "nav rows keep same-family M3 tonal colors so ColorAnim never flashes grey")
        search_bar = _read("components/NexusSearchBar.qml")
        self.assertIn("M3Tokens.color.m3surfaceContainerLowest", search_bar)
        self.assertNotIn("frostedCardColor(", search_bar)
        self.assertIn("M3Tokens.type.baseline.bodyMedium", source)
        self.assertIn("M3Tokens.type.emphasized.bodyMedium", source)
        self.assertIn("M3Tokens.type.baseline.labelSmall", source)
        self.assertNotIn("badgeRestColor", source,
                         "sidebar badges keep one restrained tonal color instead of group colors")
        self.assertIn("signal activated", source)

    def test_grouping_covers_every_top_level_route(self):
        # S0-2: the grouping geometry derives from the manifest `group` key
        # (consecutive same-group rows form one connected cluster) — there is
        # no host-side table left to keep in sync, so the contract is every
        # top-level route declaring a group plus the table staying dead.
        # S0-3a: the route set is the union of every plugin manifest.
        pane = _read("nav/NexusNavPane.qml")
        self.assertNotIn("groupTable", pane, "the host-side grouping table must stay dead")
        top_level = []
        for domain in sorted(d.name for d in SETTINGS.parent.iterdir() if d.is_dir()):
            manifest = tomllib.loads((SETTINGS.parent / domain / "manifest.toml").read_text(encoding="utf-8"))
            top_level.extend(entry for entry in manifest.get("settings", []) if "route" not in entry)
        self.assertGreaterEqual(len(top_level), 15)
        missing = [entry["id"] for entry in top_level if not str(entry.get("group", "")).strip()]
        self.assertEqual(missing, [], f"routes without a manifest group: {missing}")

    def test_no_hardcoded_colors_in_the_new_chrome(self):
        for name in ("ControlCenterWindow.qml", "nav/NexusNavPane.qml", "nav/NexusNavRow.qml"):
            self.assertIsNone(re.search(r"#[0-9a-fA-F]{3,8}\b", _read(name)),
                              f"{name} hardcodes a hex color")

    def test_new_strings_resolve_in_zh_cn(self):
        zh = (SHELL / "commons" / "i18n" / "zh_CN.toml").read_text(encoding="utf-8")
        for key in ("Edit configuration file", "Copy configuration path", "About",
                    "Compositor", "System information and versions"):
            self.assertIn(f'"{key}"', zh)


class TestAboutPage(unittest.TestCase):
    """The About page is the first page built entirely from the atom suite."""

    def test_route_is_registered(self):
        manifest = tomllib.loads((SETTINGS / "manifest.toml").read_text(encoding="utf-8"))
        route = next((entry for entry in manifest["settings"] if entry["id"] == "about"), None)
        self.assertIsNotNone(route, "about route missing")
        self.assertEqual(route["icon"], "info")
        self.assertEqual(route["source"], "pages/AboutPage.qml")
        self.assertTrue(route["description"].strip())

    def test_page_is_built_from_atoms_and_identity_service(self):
        source = _read("pages/AboutPage.qml")
        for token in ("NexusPageBase {", "ConnectedRect {", "PreferenceHeader {",
                      "PreferenceGroup {", "PreferenceAction {", "GridLayout {"):
            self.assertIn(token, source)
        for field in ("hostName", "productName", "distroName", "kernelRelease", "biosVersion"):
            self.assertIn(field, source, f"About must surface SystemIdentityService.{field}")
        self.assertIn("SystemIdentityService.wmName", source)
        self.assertIn("M3Tokens.type.emphasized.headlineLarge", source,
                      "hero title uses the M3E emphasized headline-large size")

    def test_configuration_quick_actions_live_here(self):
        # Relocated from the retired NavPane footer (author decision
        # 2026-10-25): edit/copy ride the page-service pattern like ShellPage.
        source = _read("pages/AboutPage.qml")
        self.assertIn('text: I18n.tr("Edit configuration file")', source)
        self.assertIn('text: I18n.tr("Copy configuration path")', source)
        self.assertIn("ApplicationService.openUrl(Paths.fileUrl(PersonalizationConfig.filePath))",
                      source)
        self.assertIn("Quickshell.clipboardText = PersonalizationConfig.filePath", source)

    def test_external_commands_have_exact_shapes(self):
        # Views never spawn processes; the only About-related probe lives in
        # SystemIdentityService with a fixed argv.
        self.assertNotIn("Process {", _read("pages/AboutPage.qml"),
                         "views route I/O through services, not their own processes")
        service = (SHELL / "services" / "system" / "SystemIdentityService.qml").read_text(encoding="utf-8")
        self.assertIn('Quickshell.env("QS_BIN")', service)
        self.assertIn('CommandRunner.run([runtimeBin, "--version"],', service)


if __name__ == "__main__":
    unittest.main()
