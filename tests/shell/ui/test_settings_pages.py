"""T3 M3/M4 contracts: the Nexus page rebuilds.

The M3 batch (AccountPage, ThemePage, WallpaperPage) and the M4 batches A-F
move onto the NexusPageBase scaffold and the M1 atom suite. The Displays and
DefaultApps families left the settings plugin with the 45361df slimming
(displays shell/config archived, gamma panel homed in quicksettings), so they
carry no rebuild contracts here. The contracts below pin, per page: the
scaffold + self-rendered title (the window shim yields), the window-facing
API surface staying alive (search leaf, parent modal, presentation,
navigation, child windows), the SettingsSearchAnchor ids staying stable
(S0-2: pages register a bare anchorId at runtime — the declarative data
lives in manifest.toml), business truths keeping their owners, and the
pre-M3 card chrome (MaterialCard / SettingsActionRow / inline private row
components) staying out of the rebuilt pages.
"""

import re
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SETTINGS = REPO_ROOT / "shell" / "plugins" / "settings"

ANCHOR_IDS = {
    "AccountPage.qml": (
        "account.section.language",
        "account.section.bluetooth-devices",
        "account.section.keyboard-shortcuts",
        "account.section.hot-corners",
        "account.section.personalization",
    ),
    "ThemePage.qml": (
        "theme.section.matugen-color-scheme",
        "theme.section.transparency-and-blur",
        "theme.section.lock-screen",
        "theme.section.cursor-theme",
        "theme.section.icon-theme",
        "theme.section.fonts",
        "theme.section.matugen-template-generation",
    ),
    "WallpaperPage.qml": (
        "wallpaper.section.current-wallpaper",
        "wallpaper.section.transition",
        "wallpaper.section.parallax-effects",
        "wallpaper.section.overview-background",
    ),
    "LanguageAndRegionPage.qml": (
        "language-region.section.language",
        "language-region.section.region-weather-location",
        "language-region.section.units",
        "language-region.section.time-date",
    ),
    "SpotlightPage.qml": (
        "spotlight.section.applications",
        "spotlight.section.web-search",
    ),
    "ShellPage.qml": (
        "shell.section.modules",
        "shell.section.log",
        "shell.section.sampling",
        "shell.section.diagnostics",
    ),
    "PluginsPage.qml": (
        "plugins.section.builtin",
        "plugins.section.thirdparty",
        "plugins.section.install",
    ),
    "BarAppearanceSection.qml": (
        "bar.appearance.position",
        "bar.appearance.capsules",
    ),
    "BarBehaviorSection.qml": (
        "bar.behavior.autohide",
        "bar.behavior.screens",
    ),
    "BarModulesSection.qml": (
        "bar.modules.components",
    ),
    "options/TrayOptions.qml": (
        "bar.modules.tray",
    ),
    "DockPage.qml": (
        "dock.section.appearance",
        "dock.section.autohide",
        "dock.section.behavior",
    ),
    "GeneralSidebarPage.qml": (
        "sidebar.section.sidebars",
        "sidebar.section.desktop-card-layout",
        "sidebar.section.clock-style",
        "sidebar.section.system-cards",
    ),
    "IslandPage.qml": (
        "bar.island.section.keyboard-indicators",
        "bar.island.section.horizontal-clock",
    ),
    "HorizontalClockPage.qml": (
        "bar.island-clock.section.horizontal-clock-style",
    ),
    "NetworkPage.qml": (
        "network.section.wired-connections",
        "network.section.wi-fi",
        "network.section.other-settings",
        "network.section.connection-information",
    ),
    "ConnectedDevicesPage.qml": (
        "connected-devices.section.saved-devices",
        "connected-devices.section.bluetooth-adapter",
        "connected-devices.section.advanced-settings",
    ),
    "BluetoothPairingPage.qml": (
        "connected-devices.bluetooth-pairing.section.nearby-devices",
    ),
}

# Pre-M3 card chrome and legacy row vocabulary: none of it may come back
# inside a rebuilt Nexus page.
LEGACY_VOCABULARY = (
    "MaterialCard",
    "SettingsActionRow",
    "SearchSelectMenuField",
    "Typography.",
    "Metrics.",
)


def _read(name):
    target = SETTINGS / name
    if target.is_file():
        return target.read_text(encoding="utf-8")
    for match in (REPO_ROOT / "shell" / "plugins").rglob(name):
        if match.is_file():
            return match.read_text(encoding="utf-8")
    return target.read_text(encoding="utf-8")


THEME_PAGE_PARTS = (
    "ThemePage.qml",
    "ThemeColorSchemeSection.qml",
    "ThemeMotionSection.qml",
    "ThemeTransparencySection.qml",
    "ThemeSurfacesSection.qml",
    "ThemeSystemAppearanceSection.qml",
    "ThemeFontsSection.qml",
    "ThemeTemplatesTab.qml",
)

PLUGINS_PAGE_PARTS = (
    "PluginsPage.qml",
    "PluginsInstalledSection.qml",
    "PluginsBrowseSection.qml",
    "PluginsManualInstallSection.qml",
    "PluginsReposSection.qml",
    "PluginBuiltinRow.qml",
    "PluginThirdPartyRow.qml",
    "PluginCatalogCard.qml",
    "PluginRepoRow.qml",
)


def _read_parts(names):
    return "\n".join(_read(name) for name in names)


class TestAccountPageRebuild(unittest.TestCase):
    """AccountPage: hero + four atom groups, same business owners."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("AccountPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: I18n.tr("Account")', source,
                      "the window route-title shim only yields to page titles")

    def test_root_anchors_guard_detached_parent(self):
        source = _read("AccountPage.qml")
        self.assertIn("anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined", source)
        self.assertIn("anchors.top: parent ? parent.top : undefined", source)

    def test_window_contract_surface_survives(self):
        source = _read("AccountPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "signal navigateRequested(string pageId)",
            "function closeChildWindows()",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"AccountPage lost window contract token: {token}")
        # Uptime lease registration keeps its key.
        self.assertIn('setUptimeConsumer("account-page"', source)

    def test_search_anchor_ids_are_stable(self):
        source = _read("AccountPage.qml")
        for anchor_id in ANCHOR_IDS["AccountPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("AccountPage.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSelect", "PreferenceAction"):
            self.assertIn(atom, source, f"AccountPage must use the atom: {atom}")
        # The select rows + hot-corners select inject the compositor input-region service.
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 3,
                         "account and hot-corner select rows must register popup input regions")

    def test_business_owners_unchanged(self):
        source = _read("AccountPage.qml")
        for owner in (
            "SystemIdentityService",
            "AvatarService",
            "ActionGateway.wallpaperHost",
            "BluetoothService",
            "NetworkService",
            "ShortcutMapService",
            "UiPreferences.setLanguage",
            "I18nService.supportedLanguages",
            "ThemeService.setThemeMode",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_custom_shapes_survive_where_atoms_have_none(self):
        source = _read("AccountPage.qml")
        self.assertIn("component DeviceRow: ConnectedRect", source,
                      "paired-device rows are the sanctioned custom shape")
        self.assertIn("AccountProfileHeader", source, "the hero stays a shared asset")
        self.assertIn("wallpaperChoices", source, "the wallpaper quick grid survives")

    def test_wallpaper_quick_pick_fills_the_row(self):
        source = _read("AccountPage.qml")
        # Adaptive full-row tiling: 6 columns wide / 2 rows of 3 narrow —
        # six choices always divide exactly. The pre-Nexus 152px cap (tuned
        # for a ~450px card, broke apart inside the 800px column) is dead.
        self.assertIn("wallpaperColumns", source)
        self.assertIn(">= M3Tokens.dp(640) ? 6 : 3", source)
        self.assertNotIn("wallpaperPreviewMaximumWidth", source,
                         "the old tile-width cap must not come back")
        self.assertIn("Layout.columnSpan", source, "the empty placeholder spans the row")
        self.assertIn("ActionGateway.wallpaperHost", source,
                      "the current wallpaper carries a selection ring")

    def test_legacy_chrome_stays_out(self):
        source = _read("AccountPage.qml")
        for token in LEGACY_VOCABULARY:
            self.assertNotIn(token, source, f"legacy token re-entered AccountPage: {token}")


class TestThemePageRebuild(unittest.TestCase):
    """ThemePage: atoms for every standard row, semantic pickers stay custom."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("ThemePage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: I18n.tr("Theme")', source)

    def test_window_contract_surface_survives(self):
        source = _read("ThemePage.qml")
        for token in (
            "property var parentModal: null",
            "property var pendingDeleteTemplate: null",
            "function requestTemplateDeletion(",
            "function closeChildWindows()",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"ThemePage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for anchor_id in ANCHOR_IDS["ThemePage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSlider", "PreferenceSelect"):
            self.assertIn(atom, source, f"ThemePage must use the atom: {atom}")
        # Every select row registers the compositor input region.
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 10)

    def test_business_owners_unchanged(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for owner in (
            "ThemeService.setThemeMode",
            "ThemeService.setMatugenScheme",
            "ColorExtractionService.regenerateFromCurrentWallpaper",
            "IconThemeService.setCursorTheme",
            "IconThemeService.setCursorSize",
            "IconThemeService.setCursorHideWhenTyping",
            "IconThemeService.setCursorHideAfterInactiveMs",
            "IconThemeService.setIconTheme",
            "PersonalizationConfig.setShellBackgroundOpacity",
            "PersonalizationConfig.setShellBlurEnabled",
            "PersonalizationConfig.setShellBlurXray",
            "PersonalizationConfig.setLockScreenStyle",
            "PersonalizationConfig.setFontFamily",
            "CompositorDriver.refreshConfig()",
            "BlurService.available",
            "FontService.fontOptions",
            "TemplateService.remove",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        grid_source = _read("TemplateGridSection.qml")
        self.assertIn("TemplateService.setTemplateEnabled", grid_source)
        self.assertIn("TemplateService.displayEntries()", grid_source)

    def test_semantic_pickers_survive_as_custom_shapes(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for shape in (
            "component ThemePreviewCard:",
            "M3ButtonGroup",
            "CursorThemeSelect",
            "MiniMaterialWaveLine",
            "theme.section.m3-expressive",
            "setShellDensityScale",
            "setShellMotionScheme",
            "setShellReducedMotion",
        ):
            self.assertIn(shape, source, f"sanctioned custom shape or knob dropped: {shape}")
        self.assertNotIn("superKeyStyle", source)
        self.assertNotIn("theme.section.super-key-appearance", source)
        manifest = (SETTINGS / "manifest.toml").read_text(encoding="utf-8")
        self.assertNotIn("theme.section.super-key-appearance", manifest)

    def test_preview_card_state_layer_paints_above_the_preview(self):
        source = _read("ThemePage.qml")
        start = source.index("component ThemePreviewCard:")
        block = source[start:source.index("    ColumnLayout {", start)]
        self.assertLess(block.index("id: previewPane"), block.index("id: cardState"),
                        "the preview must not cover the card's hover/ripple state layer")
        self.assertLess(block.index("id: cardState"), block.index("id: cardMouse"),
                        "the click target must stay on top of the state layer")
        self.assertIn("onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)", block)

    def test_inline_pre_m3_row_components_are_dead(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for token in ("component Section:", "SearchSelectSettingRow", "ToggleSettingRow",
                      "SliderSettingRow"):
            self.assertNotIn(token, source, f"pre-M3 inline row component survived: {token}")

    def test_cursor_theme_picker_rides_the_canonical_select_row(self):
        source = _read("CursorThemeSelect.qml")
        self.assertIn("PreferenceSelect {", source)
        self.assertIn("signal accepted(string value)", source)
        for token in ("cursorThemes", "currentCursorTheme", "fallbackText"):
            self.assertIn(token, source, f"CursorThemeSelect lost contract token: {token}")
        for token in LEGACY_VOCABULARY:
            self.assertNotIn(token, source, f"legacy token re-entered CursorThemeSelect: {token}")
        theme = _read("ThemePage.qml") + _read("ThemeSystemAppearanceSection.qml")
        self.assertIn("CursorThemeSelect {", theme)
        block = theme[theme.index("CursorThemeSelect {"):theme.index("SettingsSearchAnchor", theme.index("CursorThemeSelect {"))]
        self.assertIn("inputRegionService: PopupInputRegionService", block)

    def test_legacy_chrome_stays_out(self):
        source = _read_parts(THEME_PAGE_PARTS)
        for token in LEGACY_VOCABULARY:
            self.assertNotIn(token, source, f"legacy token re-entered ThemePage: {token}")


class TestWallpaperPageRebuild(unittest.TestCase):
    """WallpaperPage: preview/easing/button-group heroes stay, rows are atoms."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("WallpaperPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: I18n.tr("Wallpaper")', source)

    def test_window_contract_surface_survives(self):
        source = _read("WallpaperPage.qml")
        for token in (
            "property var parentModal: null",
            "function closeChildWindows()",
            "function chooseWallpaperFile()",
            "function chooseOverviewFile()",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"WallpaperPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("WallpaperPage.qml")
        for anchor_id in ANCHOR_IDS["WallpaperPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("WallpaperPage.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSlider", "PreferenceSelect"):
            self.assertIn(atom, source, f"WallpaperPage must use the atom: {atom}")
        # Both output selectors register the compositor input region.
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 3)

    def test_business_owners_unchanged(self):
        source = _read("WallpaperPage.qml")
        for owner in (
            "WallpaperService.setWallpaperFromFile",
            "WallpaperService.setWallpaperFolder",
            "WallpaperService.setWallpaperFillModeForScreen",
            "WallpaperService.setWallpaperTransitionType",
            "WallpaperService.setTransitionDurationMs",
            "WallpaperService.setTransitionBezierCurve",
            "WallpaperService.setTransitionEasingMode",
            "WallpaperService.setOverviewFillModeForScreen",
            "WallpaperService.setOverviewWallpaper",
            "WallpaperService.refreshOverviewBackdropRule()",
            "PersonalizationConfig.setPerMonitorWallpaper",
            "PersonalizationConfig.setParallaxPreferredScale",
            "PersonalizationConfig.setParallaxTiledColumnSpan",
            "PersonalizationConfig.setOverviewTransitionType",
            "PersonalizationConfig.setOverviewBlurRadius",
            "PersonalizationConfig.setOverviewDim",
            "PersonalizationConfig.setOverviewSaturation",
            "PersonalizationConfig.setOverviewContrast",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_visual_assets_survive_as_custom_shapes(self):
        source = _read("WallpaperPage.qml")
        for shape in (
            "component WallpaperPreview:",
            "component EasingActionGroup:",
            "BezierCurveEditor",
            "BezierCurveLayerEditor",
            "WallpaperFileBrowser",
            "WallpaperColorPicker",
            "CompositorSetupPrompt",
        ):
            self.assertIn(shape, source, f"sanctioned custom shape dropped: {shape}")

    def test_inline_pre_m3_row_components_are_dead(self):
        source = _read("WallpaperPage.qml")
        for token in ("component Section:", "FlatSettingsSection", "SettingsRow", "MaterialSlider"):
            self.assertNotIn(token, source, f"pre-M3 inline row component survived: {token}")

    def test_legacy_chrome_stays_out(self):
        source = _read("WallpaperPage.qml")
        for token in LEGACY_VOCABULARY:
            self.assertNotIn(token, source, f"legacy token re-entered WallpaperPage: {token}")


class TestLanguageAndRegionPageRebuild(unittest.TestCase):
    """Language & region: atom rows, functional location editor kept."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("LanguageAndRegionPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("language-region")', source)

    def test_window_contract_surface_survives(self):
        source = _read("LanguageAndRegionPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "signal navigateRequested(string pageId)",
            "function closeChildWindows()",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"LanguageAndRegionPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("LanguageAndRegionPage.qml")
        for anchor_id in ANCHOR_IDS["LanguageAndRegionPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("LanguageAndRegionPage.qml")
        for atom in ("PreferenceHeader", "PreferenceSelect", "ConnectedRect"):
            self.assertIn(atom, source, f"LanguageAndRegionPage must use the atom: {atom}")
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 4,
                         "every select row must register the popup input region")

    def test_business_owners_unchanged(self):
        source = _read("LanguageAndRegionPage.qml")
        for owner in (
            "UiPreferences.setLanguage",
            "UiPreferences.setWeatherTemperatureUnit",
            "UiPreferences.setSystemTemperatureUnit",
            "UiPreferences.setUseTwelveHourClock",
            "I18nService.supportedLanguages",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        # The real location editor stays, unlike Caelestia's placeholder.
        self.assertIn("LocationPicker {", source)
        self.assertIn("parentModal: root.parentModal", source)
        self.assertIn("WeatherService", _read("LocationPicker.qml"),
                      "the retained location editor keeps its weather owner")

    def test_legacy_chrome_stays_out(self):
        source = _read("LanguageAndRegionPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledButtonGroup"):
            self.assertNotIn(token, source, f"legacy token re-entered LanguageAndRegionPage: {token}")


class TestSpotlightPageRebuild(unittest.TestCase):
    """Spotlight: selects and stepper atoms, clipboard lifecycle kept."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("SpotlightPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("spotlight")', source)

    def test_window_contract_surface_survives(self):
        source = _read("SpotlightPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "function closeChildWindows()",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"SpotlightPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("SpotlightPage.qml")
        for anchor_id in ANCHOR_IDS["SpotlightPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("SpotlightPage.qml")
        for atom in ("PreferenceHeader", "PreferenceSelect", "PreferenceSlider", "PreferenceToggle"):
            self.assertIn(atom, source, f"SpotlightPage must use the atom: {atom}")
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 4,
                         "every select row must register the popup input region")

    def test_business_owners_unchanged(self):
        source = _read("SpotlightPage.qml")
        for owner in (
            "UiPreferences.setLauncherStyle",
            "UiPreferences.setSpotlightAppStyle",
            "UiPreferences.setSpotlightAppOrder",
            "UiPreferences.setSpotlightSearchEngine",
            "UiPreferences.searchEngines",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("SpotlightPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow"):
            self.assertNotIn(token, source, f"legacy token re-entered SpotlightPage: {token}")


class TestClipboardPageRebuild(unittest.TestCase):
    """Independent clipboard settings page decoupled from SpotlightPage."""

    def test_atom_groups_and_owners_present(self):
        source = _read("ClipboardPage.qml")
        self.assertIn("NexusPageBase {", source)
        for atom in ("PreferenceHeader", "PreferenceSelect", "PreferenceStepper"):
            self.assertIn(atom, source, f"ClipboardPage must use the atom: {atom}")
        for owner in (
            "UiPreferences.setSpotlightClipboardStyle",
            "ClipboardService.loadHistoryConfig()",
            "ClipboardService.setHistoryLimit",
            "ClipboardService.historyConfigLoaded",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow"):
            self.assertNotIn(token, source, f"legacy token re-entered ClipboardPage: {token}")


class TestShellPageRebuild(unittest.TestCase):
    """Nyxuri Shell control plane: info/action/toggle atoms, owners intact."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("ShellPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("shell")', source)
        # Section headers live in the [ShellPage] translation section; an
        # explicit context keeps the runtime lookup and the i18n gate honest.
        for key in ("Modules & dependencies", "Session log", "Resource sampling", "Configuration & paths"):
            # Assembled from pieces: the i18n gate scans tests too and would
            # otherwise parse a template literal as a real call with key "{key}".
            call = "I18n." + "tr(" + '"' + key + '", "ShellPage")'
            self.assertIn(call, source, f"ShellPage header lost its translation context: {key}")

    def test_window_contract_surface_survives(self):
        source = _read("ShellPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"ShellPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("ShellPage.qml")
        for anchor_id in ANCHOR_IDS["ShellPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("ShellPage.qml")
        for atom in ("PreferenceHeader", "PreferenceInfo", "PreferenceToggle", "PreferenceAction"):
            self.assertIn(atom, source, f"ShellPage must use the atom: {atom}")
        # Unit switches ride the whole-row toggle atom, not raw switches.
        self.assertNotIn("StyledSwitch", source, "unit toggles must use PreferenceToggle")

    def test_business_owners_unchanged(self):
        source = _read("ShellPage.qml")
        for owner in (
            "ShellControlService.setPageMounted(true)",
            "ShellControlService.setPageMounted(false)",
            "ShellControlService.exportDiagnostics()",
            "CompositorDriver.reconnect()",
            "PersonalizationConfig.setOverviewEnabled(",
            "UiPreferences.setControlPlaneResourceSampling(",
            "SystemMonitorService.retry()",
            "ApplicationService.openUrl(",
            "Paths.configHome",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("ShellPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "GridLayout"):
            self.assertNotIn(token, source, f"legacy token re-entered ShellPage: {token}")


class TestPluginsPageRebuild(unittest.TestCase):
    """Plugins control plane: built-in and third-party lifecycle."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("PluginsPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("plugins")', source)
        headers = _read_parts(PLUGINS_PAGE_PARTS)
        for key in ("Built-in plugins", "Third-party plugins", "Install plugin from Git URL"):
            call = "I18n." + "tr(" + '"' + key + '", "PluginsPage")'
            self.assertIn(call, headers, f"PluginsPage header lost its translation context: {key}")

    def test_window_contract_surface_survives(self):
        source = _read("PluginsPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"PluginsPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read_parts(PLUGINS_PAGE_PARTS)
        for anchor_id in ANCHOR_IDS["PluginsPage.qml"]:
            self.assertIn(f'anchorId: "{anchor_id}"', source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read_parts(PLUGINS_PAGE_PARTS)
        for atom in ("PreferenceHeader", "PreferenceInfo", "PreferenceToggle", "PreferenceAction", "PreferenceInput"):
            self.assertIn(atom, source, f"PluginsPage must use the atom: {atom}")

    def test_business_owners_present(self):
        source = _read_parts(PLUGINS_PAGE_PARTS)
        for owner in (
            "UnitControlService.setUnit(",
            "UnitControlService.canToggle(",
            "StateProjection.isEnabledUnit(",
            "PluginManagerService.installPlugin(",
            "PluginManagerService.updatePlugin(",
            "PluginManagerService.removePlugin(",
            "PluginManagerService.resetPlugin(",
            "PluginManagerService.openPluginDir(",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_plugin_row_blocks_share_the_two_dp_seam(self):
        for name in ("PluginBuiltinRow.qml", "PluginThirdPartyRow.qml", "PluginRepoRow.qml"):
            source = _read(name)
            self.assertIn("import qs.commons", source, f"{name} needs M3Tokens for the seam")
            self.assertIn("spacing: M3Tokens.dp(2)", source,
                          f"{name} internal rows must keep the connected-group seam")
            self.assertNotIn("spacing: 0", source,
                             f"{name} internal rows touch at 0 spacing and notch at the corners")

    def test_repo_section_closure_follows_visible_rows(self):
        source = _read("PluginsReposSection.qml")
        self.assertIn("readonly property bool hasRepos: (PluginManagerService.repos || []).length > 0", source)
        self.assertIn('readonly property bool repoFormVisible: root.addRepoExpanded || root.editingRepoSlug !== ""', source)
        self.assertIn("readonly property bool restoreVisible: PluginManagerService.officialRepoAvailable", source)
        self.assertIn("last: !root.repoFormVisible && !root.restoreVisible && !root.hasRepos", source)
        self.assertIn("visible: root.repoFormVisible", source)
        self.assertIn("last: !root.restoreVisible && !root.hasRepos", source)
        self.assertIn("visible: root.restoreVisible", source)
        self.assertIn("last: !root.hasRepos", source)
        self.assertNotIn("last: (PluginManagerService.repos || []).length === 0", source,
                         "consecutive last rows reappear when restore/form visibility is ignored")

    def test_form_input_groups_close_their_bottom_corner(self):
        install = _read("PluginsManualInstallSection.qml")
        self.assertRegex(install, r"id: urlInputField\s*\n\s*first: true")
        self.assertRegex(install, r"id: refInputField\s*\n\s*first: false\s*\n\s*last: true")
        repos = _read("PluginsReposSection.qml")
        self.assertRegex(repos, r"id: repoSlugField\s*\n\s*first: true")
        self.assertRegex(repos, r"id: repoRefField\s*\n\s*first: false\s*\n\s*last: true")

    def test_legacy_chrome_stays_out(self):
        source = _read_parts(PLUGINS_PAGE_PARTS)
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "GridLayout"):
            self.assertNotIn(token, source, f"legacy token re-entered PluginsPage: {token}")


class TestGeneralBarPageRebuild(unittest.TestCase):
    """Bar: thin composition root (tab switcher + island subpage) over two
    self-contained sections and the drag card; atoms per section, business
    owners distributed with their rows."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("GeneralBarPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("bar")', source)

    def test_window_contract_surface_survives(self):
        source = _read("GeneralBarPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            # B1 tab merge: the page is a section switcher now, so searchLeaf
            # is the conditional var shape (like the island page's own).
            "readonly property var searchLeaf",
        ):
            self.assertIn(token, source, f"GeneralBarPage lost window contract token: {token}")

    def test_tab_switcher_and_section_composition(self):
        source = _read("GeneralBarPage.qml")
        self.assertIn("property string barTab", source)
        self.assertIn("M3.ButtonGroup {", source,
                      "the appearance/modules tab switcher must stay a connected button group")
        self.assertIn("BarAppearanceSection {", source)
        self.assertIn("BarModulesSection {", source)
        self.assertIn("BarBehaviorSection {", source)
        self.assertIn("function showTab(", source)

    def test_search_anchor_ids_are_stable(self):
        for name in ("BarAppearanceSection.qml", "BarModulesSection.qml", "BarBehaviorSection.qml", "options/TrayOptions.qml"):
            source = _read(name.rsplit("/", 1)[-1])
            for anchor_id in ANCHOR_IDS[name]:
                self.assertIn('anchorId: "%s"' % anchor_id, source,
                              f"anchor missing or rewritten in {name}: {anchor_id}")

    def test_atom_groups_present(self):
        appearance = _read("BarAppearanceSection.qml")
        modules = _read("BarModulesSection.qml")
        behavior = _read("BarBehaviorSection.qml")
        manager = _read("BarManagerCard.qml")
        for atom in ("PreferenceHeader", "PreferenceGroup", "PreferenceVisualPicker",
                     "PreferenceToggle", "PreferenceSelect", "PreferenceSlider"):
            self.assertIn(atom, appearance, f"BarAppearanceSection must use the atom: {atom}")
        for atom in ("PreferenceHeader", "PreferenceGroup", "PreferenceAction", "BarSectionGrid"):
            self.assertIn(atom, modules, f"BarModulesSection must use the atom: {atom}")
        for atom in ("PreferenceHeader", "PreferenceGroup", "PreferenceToggle", "PreferenceSelect", "PreferenceSlider"):
            self.assertIn(atom, behavior, f"BarBehaviorSection must use the atom: {atom}")
        for atom in ("PreferenceHeader", "PreferenceGroup", "ConnectedRect"):
            self.assertIn(atom, manager, f"BarManagerCard must use the atom: {atom}")
        self.assertEqual(appearance.count("inputRegionService: PopupInputRegionService"), 12,
                         "appearance selects must register the popup input region")
        self.assertEqual(behavior.count("inputRegionService: PopupInputRegionService"), 5,
                         "behavior selects must register the popup input region")
        self.assertEqual(modules.count("inputRegionService: PopupInputRegionService"), 0,
                         "the modules selects moved to the per-widget options pages")

    def test_drag_fields_and_coordinators_survive(self):
        grid = _read("BarSectionGrid.qml")
        modules = _read("BarModulesSection.qml")
        self.assertIn("BarSectionGrid {", modules)
        self.assertIn("id: listDrag", modules)
        self.assertIn("dragCoordinator: listDrag", modules)
        self.assertIn("function beginDrag(", modules)
        self.assertIn("drag_indicator", grid)
        # The floating drag ghost must live outside the scrolling column.
        wrapper = modules.index("implicitHeight: modulesColumn.implicitHeight")
        self.assertGreater(modules.index("visible: listDrag.active"), wrapper,
                           "drag ghost must live inside the section wrapper")

    def test_business_owners_unchanged(self):
        appearance = _read("BarAppearanceSection.qml")
        grid = _read("BarSectionGrid.qml")
        modules = _read("BarModulesSection.qml")
        for owner in ("PersonalizationConfig.setBarPosition(", "edgeChoices"):
            self.assertIn(owner, appearance, f"business owner dropped: {owner}")
        for owner in (
            "PersonalizationConfig.removeBarEntry(",
            "PersonalizationConfig.toggleBarEntryEnabled(",
        ):
            self.assertIn(owner, grid, f"business owner dropped: {owner}")
        self.assertIn("PersonalizationConfig.moveBarEntry(", modules,
                      "business owner dropped: moveBarEntry")
        self.assertIn("PersonalizationConfig.addBarEntry(", modules,
                      "business owner dropped: addBarEntry")
        self.assertIn("PersonalizationConfig.barLayoutEntriesLeft", grid)
        self.assertIn("PersonalizationConfig.barLayoutEntriesMiddle", grid)
        self.assertIn("PersonalizationConfig.barLayoutEntriesRight", grid)

    def test_legacy_chrome_stays_out(self):
        for name in ("GeneralBarPage.qml", "BarAppearanceSection.qml", "BarModulesSection.qml", "BarBehaviorSection.qml"):
            source = _read(name)
            for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch",
                                              "EdgePositionSelector"):
                self.assertNotIn(token, source, f"legacy token re-entered {name}: {token}")

    def test_island_subpage_rides_the_bar_tab(self):
        """B1 tab merge: the island is a bar layout part, so its settings ride
        the Bar tab as the bar.island routed subpage — one nav entry, the
        deep-link path forwards through the page's openSearchPath."""
        source = _read("GeneralBarPage.qml")
        self.assertIn('root.openSection("island")', source,
                      "the bar page must carry the island entry row")
        self.assertIn('SpotlightCatalog.route("bar.island")', source,
                      "the island subpage must load through the registry route")
        self.assertIn("typeof islandLoader.item.openSearchPath", source,
                      "search deep links must forward into the island subpage")


class TestDockPageRebuild(unittest.TestCase):
    """Dock: atom rows for iNiR-based Dock options and search anchors."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("DockPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("dock")', source)

    def test_window_contract_surface_survives(self):
        source = _read("DockPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"DockPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("DockPage.qml")
        for anchor_id in ANCHOR_IDS["DockPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("DockPage.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSlider", "PreferenceSelect"):
            self.assertIn(atom, source, f"DockPage must use the atom: {atom}")
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 3,
                         "edge / dock style / reveal mode selects register input regions")

    def test_business_owners_unchanged(self):
        source = _read("DockPage.qml")
        for owner in (
            'DockService.setOption("position"',
            'DockService.setOption("style"',
            'DockService.setOption("iconSize"',
            'DockService.setOption("dockHeight"',
            'DockService.setOption("showBackground"',
            'DockService.setOption("blurEnabled"',
            'DockService.setOption("edgeMargin"',
            'DockService.setOption("revealMode"',
            'DockService.setOption("revealDelayMs"',
            'DockService.setOption("showOnOverview"',
            'DockService.setOption("enableDragReorder"',
            'DockService.setOption("smartIndicator"',
            'DockService.setOption("showAllWindowDots"',
            "DockService.configError",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("DockPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch",
                                          "StyledButtonGroup", "GeneralSliderSetting",
                                          "InlineBusyIndicator"):
            self.assertNotIn(token, source, f"legacy token re-entered DockPage: {token}")


class TestGeneralSidebarPageRebuild(unittest.TestCase):
    """Sidebars: atom rows, layout twin-picker and card grid kept, sampling
    consumers armed only while the page is presented."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("GeneralSidebarPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("sidebar")', source)

    def test_window_contract_surface_survives(self):
        source = _read("GeneralSidebarPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "property Item searchLeaf",
        ):
            self.assertIn(token, source, f"GeneralSidebarPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("GeneralSidebarPage.qml")
        for anchor_id in ANCHOR_IDS["GeneralSidebarPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("GeneralSidebarPage.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSelect",
                     "PreferenceStepper", "PreferenceInput"):
            self.assertIn(atom, source, f"GeneralSidebarPage must use the atom: {atom}")
        self.assertEqual(source.count("inputRegionService: PopupInputRegionService"), 10,
                         "ten select rows must register the popup input region")

    def test_sampling_consumer_lifecycle_survives(self):
        source = _read("GeneralSidebarPage.qml")
        self.assertIn('SystemMonitorService.setConsumerModules("general-sidebar-settings"', source)
        self.assertIn('SystemMonitorService.clearConsumer("general-sidebar-settings")', source)
        self.assertIn("onPresentationActiveChanged:", source,
                      "arming must track presentation, not just construction")

    def test_cookie_block_dims_like_before(self):
        source = _read("GeneralSidebarPage.qml")
        self.assertEqual(source.count("root.cookieClockActive ? 1 : 0.42"), 9,
                         "every cookie sub-row keeps the 42% dim while digital is active")
        self.assertIn('UiPreferences.setSidebarCookieSides(', source)
        self.assertIn('UiPreferences.setSidebarCookieDialStyle(', source)
        self.assertIn('UiPreferences.setSidebarCookieHourHandStyle(', source)
        self.assertIn('UiPreferences.setSidebarCookieMinuteHandStyle(', source)
        self.assertIn('UiPreferences.setSidebarCookieSecondHandStyle(', source)
        self.assertIn('UiPreferences.setSidebarCookieDateStyle(', source)

    def test_semantic_pickers_survive_as_custom_shapes(self):
        source = _read("GeneralSidebarPage.qml")
        # The layout block is one card holding twin pickers bound to the same
        # backing value (mode + placement presets) — no atom has this shape.
        self.assertEqual(source.count("SystemCardService.setGlobalDesktopLayoutMode(value)"), 2)
        self.assertIn("GridLayout", source, "the two-column card grid stays")
        self.assertIn("SystemCardService.setCardEnabled(", source)

    def test_business_owners_unchanged(self):
        source = _read("GeneralSidebarPage.qml")
        for owner in (
            "PersonalizationConfig.setDashboardSidebarSide(",
            "PersonalizationConfig.setQuickSettingsSidebarSide(",
            "PersonalizationConfig.setKeepSidebarsLoaded(",
            "PersonalizationConfig.setDesktopCardGridSnapEnabled(",
            "PersonalizationConfig.setDesktopCardGridVisibleWhileDragging(",
            "UiPreferences.setSidebarClockStyle(",
            "UiPreferences.setSidebarCookieConstantlyRotate(",
            "UiPreferences.setSidebarCookieHourMarks(",
            "UiPreferences.setSidebarCookieTimeIndicators(",
            "UiPreferences.setSystemMonitorGpuId(",
            "UiPreferences.setSystemMonitorIntervalMs(",
            "UiPreferences.setStorageCapacityDiskDevice(",
            "SystemMonitorService.gpus",
            "SystemMonitorService.disks",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("GeneralSidebarPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch",
                                          "MaterialFilledTextField", "MaterialStepper"):
            self.assertNotIn(token, source, f"legacy token re-entered GeneralSidebarPage: {token}")


class TestIslandPageRebuild(unittest.TestCase):
    """Island: overview on the Nexus scaffold, routed subpage kept, drag
    fields and directory pickers preserved as custom shapes."""

    def test_shell_routing_survives(self):
        source = _read("IslandPage.qml")
        self.assertIn("readonly property bool rendersPageTitle: true", source)
        self.assertIn("function openSearchPath(path, serial)", source)
        self.assertIn("currentSection === \"overview\" ? overviewPage.flickable", source)

    def test_back_button_reaches_the_bar_page_host(self):
        """B1 tab merge: the island rides the Bar tab as a subpage — the
        scaffold's back arrow (isSubPage) must reach the host through a
        re-exposed backRequested signal; a dead arrow means the host's
        connect probe found nothing to wire."""
        source = _read("IslandPage.qml")
        self.assertIn("signal backRequested", source)
        self.assertIn("isSubPage: true", source)
        self.assertIn("onBackRequested: root.backRequested()", source)
        self.assertIn("function closeChildWindows()", source)

    def test_overview_is_a_nexus_page(self):
        source = _read("IslandPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("bar.island")', source)

    def test_search_anchor_ids_are_stable(self):
        source = _read("IslandPage.qml")
        for anchor_id in ANCHOR_IDS["IslandPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("IslandPage.qml")
        core = _read("options/IslandCoreSection.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceGroup",
                     "PreferenceAction", "ConnectedRect"):
            self.assertIn(atom, source, f"IslandPage must use the atom: {atom}")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceSelect", "PreferenceGroup"):
            self.assertIn(atom, core, f"IslandCoreSection must use the atom: {atom}")
        self.assertEqual(core.count("inputRegionService: PopupInputRegionService"), 7,
                         "IslandCoreSection selects must register the popup input region")

    def test_recording_surface_is_wired(self):
        """The recording face consumes RecordingService directories; the page
        hosts the directory pickers and exposes the recording search anchor."""
        source = _read("IslandPage.qml")
        self.assertIn("FilePickerWindow {", source)
        self.assertIn("RecordingDirectoryField", source)
        self.assertIn("bar.island.section.recording", source)
        self.assertIn("UiPreferences.setRecordingDirectory", source)

    def test_subpage_chrome_moves_into_the_subpage(self):
        source = _read("IslandPage.qml")
        self.assertNotIn("GeneralSubpageHeader", source,
                         "the subpage renders its own NexusPageBase back header")
        self.assertIn("backRequested.connect(root.showOverview)", source,
                      "the shell wires the subpage back arrow to the overview")
        self.assertIn('root.openSection("island-clock")', source)

    def test_business_owners_unchanged(self):
        source = _read("IslandPage.qml")
        core = _read("options/IslandCoreSection.qml")
        for owner in (
            "PersonalizationConfig.setIslandInLayout(",
            "PersonalizationConfig.setIslandEntryOverride(",
        ):
            self.assertIn(owner, core, f"business owner dropped from IslandCoreSection: {owner}")
        for owner in (
            "PersonalizationConfig.setKeyboardShowPopup(",
            "PersonalizationConfig.setKeyboardPopupLayout(",
            "PersonalizationConfig.setKeyboardPopupCaps(",
            "PersonalizationConfig.setKeyboardPopupNum(",
            "KeyboardIndicators.ready",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        self.assertIn("IslandCoreSection {", source)
        self.assertIn("bar.island.section.island-style", core)

    def test_legacy_chrome_stays_out(self):
        source = _read("IslandPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch",
                                          "IslandSection", "SearchSelectSettingRow",
                                          "GeneralSliderSetting", "EdgePositionSelector"):
            self.assertNotIn(token, source, f"legacy token re-entered IslandPage: {token}")


class TestHorizontalClockPageRebuild(unittest.TestCase):
    """Horizontal clock: subpage scaffold, slider commit semantics, digit
    picker kept as the segmented semantic picker."""

    def test_nexus_subpage_scaffold(self):
        source = _read("HorizontalClockPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("bar.island-clock")', source)
        self.assertIn("isSubPage: true", source)
        self.assertIn("property Item searchLeaf", source)

    def test_search_anchor_ids_are_stable(self):
        source = _read("HorizontalClockPage.qml")
        for anchor_id in ANCHOR_IDS["HorizontalClockPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_slider_rows_keep_commit_semantics(self):
        source = _read("HorizontalClockPage.qml")
        self.assertEqual(source.count("PreferenceSlider {"), 10,
                         "seven font axes + three digit offsets ride the slider atom")
        self.assertEqual(source.count("onCommitted:"), 10,
                         "every axis slider must persist on commit, not on every tick")
        self.assertGreaterEqual(source.count("onMoved:"), 10)

    def test_semantic_pickers_survive(self):
        source = _read("HorizontalClockPage.qml")
        self.assertIn("StyledButtonGroup {", source, "the live-digit picker stays segmented")
        self.assertIn("HorizontalClockPreview {", source)
        self.assertIn("MaterialTextField {", source, "the custom hex field stays")

    def test_business_owners_unchanged(self):
        source = _read("HorizontalClockPage.qml")
        for owner in (
            "PersonalizationConfig.setHorizontalClockFontSize(",
            'PersonalizationConfig.setHorizontalClockAxis("wght"',
            'PersonalizationConfig.setHorizontalClockAxis("wdth"',
            'PersonalizationConfig.setHorizontalClockAxis("opsz"',
            'PersonalizationConfig.setHorizontalClockAxis("GRAD"',
            'PersonalizationConfig.setHorizontalClockAxis("ROND"',
            'PersonalizationConfig.setHorizontalClockAxis("slnt"',
            "PersonalizationConfig.setHorizontalClockDigitColor(",
            "PersonalizationConfig.setHorizontalClockDigitValue(",
            "PersonalizationConfig.setIslandHideDate(",
            "PersonalizationConfig.horizontalClockAxes",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("HorizontalClockPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch",
                                          "IslandSection", "ClockSliderSetting"):
            self.assertNotIn(token, source, f"legacy token re-entered HorizontalClockPage: {token}")


class TestNetworkPageRebuild(unittest.TestCase):
    """Network: atom rows, fixed nearby viewport, scan/runtime leases kept."""

    def test_nexus_scaffold_with_self_rendered_title(self):
        source = _read("NetworkPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("network")', source)

    def test_window_contract_surface_survives(self):
        source = _read("NetworkPage.qml")
        for token in (
            "property var parentModal: null",
            "property bool presentationActive: false",
            "function closeChildWindows()",
            "property Item searchLeaf",
            "NetworkConfigWindow {",
        ):
            self.assertIn(token, source, f"NetworkPage lost window contract token: {token}")

    def test_search_anchor_ids_are_stable(self):
        source = _read("NetworkPage.qml")
        for anchor_id in ANCHOR_IDS["NetworkPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_atom_groups_present(self):
        source = _read("NetworkPage.qml")
        for atom in ("PreferenceHeader", "PreferenceToggle",
                     "PreferenceAction", "PreferenceInfo"):
            self.assertIn(atom, source, f"NetworkPage must use the atom: {atom}")

    def test_scan_and_runtime_leases_survive(self):
        source = _read("NetworkPage.qml")
        for owner in (
            'NetworkService.acquireScan("control-center-network")',
            'NetworkService.releaseScan("control-center-network")',
            "NetworkService.requestRuntimeDetails(",
            "NetworkService.releaseRuntimeDetails()",
            "root.beginInitialLoad",
            "nearbyPassword.text = \"\"",
        ):
            self.assertIn(owner, source, f"lease/lifecycle owner dropped: {owner}")

    def test_nearby_list_keeps_viewport_and_glyphs(self):
        source = _read("NetworkPage.qml")
        self.assertIn("component WifiListRow: ConnectedRect", source,
                      "nearby rows stay custom connected cards (lock + bookmark glyphs)")
        self.assertIn("StyledListView", source)
        self.assertIn('"bookmark"', source)
        self.assertIn('"lock"', source)
        self.assertIn("passwordTarget = wifiListRow.modelData", source,
                      "secure unknown networks still route to the password prompt")

    def test_business_owners_unchanged(self):
        source = _read("NetworkPage.qml")
        for owner in (
            "NetworkService.setWifiEnabled(",
            "NetworkService.connectToWifiNetwork(",
            "NetworkService.changePassword(",
            "configWindow.openProfile(",
            "configWindow.openSavedNetworks()",
            "configWindow.openAddNetwork()",
            "NetworkService.nearbyWifiNetworks",
            "NetworkService.wiredProfiles",
            "NetworkService.wiredDevices",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("NetworkPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch"):
            self.assertNotIn(token, source, f"legacy token re-entered NetworkPage: {token}")


class TestNetworkModalPagesRebuild(unittest.TestCase):
    """Add network / profile editor / saved networks: atoms inside the modal."""

    def test_add_network_uses_atoms_and_keeps_fields(self):
        source = _read("AddNetworkPage.qml")
        self.assertIn("PreferenceToggle {", source)
        self.assertIn("PreferenceSelect {", source)
        self.assertIn("OutlinedTextField {", source, "SSID and password stay full-width fields")
        self.assertIn("root.clearSensitiveData()", source)
        self.assertIn("NetworkService.addWifiNetwork(", source)
        self.assertNotIn("SearchSelectMenuField", source)
        for token in ("SettingsSection", "SettingsRow", "StyledSwitch"):
            self.assertNotIn(token, source)

    def test_profile_editor_uses_atoms_and_keeps_flow(self):
        source = _read("NetworkProfileEditor.qml")
        for atom in ("PreferenceHeader", "PreferenceInfo", "PreferenceToggle", "PreferenceSelect"):
            self.assertIn(atom, source, f"NetworkProfileEditor must use the atom: {atom}")
        for owner in (
            "NetworkService.writeProfile(",
            "NetworkService.forgetProfile(",
            "NetworkService.connectProfile(",
            "NetworkService.disconnectNetwork(",
            "NetworkService.profileSnapshot(",
            "root.autoconnect = checked",
            "root.mode = value",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        for token in ("SettingsSection", "SettingsRow", "StyledSwitch", "SearchSelectMenuField"):
            self.assertNotIn(token, source)

    def test_saved_networks_are_connected_rows(self):
        source = _read("SavedNetworksPage.qml")
        self.assertIn("component SavedNetworkRow: ConnectedRect", source)
        self.assertIn("signal detailRequested(var target)", source)
        self.assertIn("chevron_right", source)
        for token in ("SettingsRow", "SettingsSection"):
            self.assertNotIn(token, source)


class TestConnectedDevicesPageRebuild(unittest.TestCase):
    """Connected devices: overview on the Nexus scaffold, Bluetooth subpages
    keep their leases and their own back arrows."""

    def test_shell_routing_survives(self):
        source = _read("ConnectedDevicesPage.qml")
        self.assertIn("function openSearchPath(path, serial)", source)
        self.assertIn('currentView === "overview" ? overviewPage.flickable', source)
        self.assertIn("function closeChildWindows()", source)
        self.assertIn("SettingsPageHost {", source)
        self.assertIn("function onReturnRequested()", source,
                      "the shell still listens for subpage return requests")

    def test_overview_is_a_nexus_page(self):
        source = _read("ConnectedDevicesPage.qml")
        self.assertIn("NexusPageBase {", source)
        self.assertIn('title: SpotlightCatalog.title("connected-devices")', source)

    def test_master_switch_leads_bare(self):
        source = _read("ConnectedDevicesPage.qml")
        # The Caelestia Connected devices original opens with a lone toggle.
        self.assertIn("PreferenceToggle {", source)
        self.assertIn('text: I18n.tr("Bluetooth")', source)
        self.assertNotIn("GeneralSubpageHeader", source,
                         "subpages render their own NexusPageBase back headers")

    def test_search_anchor_ids_are_stable(self):
        source = _read("ConnectedDevicesPage.qml")
        for anchor_id in ANCHOR_IDS["ConnectedDevicesPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source,
                          f"anchor missing or rewritten: {anchor_id}")

    def test_business_owners_unchanged(self):
        source = _read("ConnectedDevicesPage.qml")
        for owner in (
            "BluetoothService.setBluetoothEnabled(",
            "BluetoothService.setAdapterEnabled(",
            "BluetoothService.setDiscoverable(",
            "BluetoothService.setPairable(",
            "BluetoothDeviceIcon.iconName(",
            "BluetoothService.adapters",
            "BluetoothService.devices",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")

    def test_legacy_chrome_stays_out(self):
        source = _read("ConnectedDevicesPage.qml")
        for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch"):
            self.assertNotIn(token, source, f"legacy token re-entered ConnectedDevicesPage: {token}")


class TestBluetoothSubpagesRebuild(unittest.TestCase):
    """Pairing + device subpages: leases, per-row spinners, forget dialog."""

    def test_pairing_keeps_discovery_lease(self):
        source = _read("BluetoothPairingPage.qml")
        self.assertIn('acquireDiscovery("control-center-bluetooth-pairing")', source)
        self.assertIn('releaseDiscovery("control-center-bluetooth-pairing")', source)
        self.assertIn("onPresentationActiveChanged: root.updateDiscoveryLease()", source)
        self.assertIn("Component.onDestruction: root.closeChildWindows()", source)

    def test_pairing_is_a_nexus_subpage(self):
        source = _read("BluetoothPairingPage.qml")
        self.assertIn('title: SpotlightCatalog.title("connected-devices.bluetooth-pairing")', source)
        self.assertIn("isSubPage: true", source)
        self.assertIn("onBackRequested: root.returnRequested()", source)
        self.assertIn("signal returnRequested", source)

    def test_pairing_rows_carry_per_row_spinners(self):
        source = _read("BluetoothPairingPage.qml")
        self.assertIn("component NearbyDeviceRow: ConnectedRect", source,
                      "pairing rows keep their trailing spinner as custom rows")
        self.assertIn("BluetoothService.pairDevice(", source)
        self.assertIn("root.pendingAddress", source)
        for anchor_id in ANCHOR_IDS["BluetoothPairingPage.qml"]:
            self.assertIn('anchorId: "%s"' % anchor_id, source)

    def test_device_page_uses_atoms_and_keeps_flow(self):
        source = _read("BluetoothDevicePage.qml")
        self.assertIn("isSubPage: true", source)
        self.assertIn("title: root.device ? root.device.name", source,
                      "the subpage title tracks the selected device")
        for atom in ("PreferenceHeader", "PreferenceToggle", "PreferenceAction", "PreferenceInfo"):
            self.assertIn(atom, source, f"BluetoothDevicePage must use the atom: {atom}")
        for owner in (
            "BluetoothService.connectDevice(",
            "BluetoothService.disconnectDevice(",
            "BluetoothService.forgetDevice(",
            "BluetoothService.setDeviceTrusted(",
            "BluetoothService.setDeviceBlocked(",
            "BluetoothService.setDeviceWakeAllowed(",
            "batteryTrack",
            "MaterialDialog {",
        ):
            self.assertIn(owner, source, f"business owner dropped: {owner}")
        self.assertFalse((SETTINGS / "ThinReadOnlySlider.qml").exists(),
                         "ThinReadOnlySlider was replaced by the M3 linear battery bar")
        # The dialog must live inside the content column — a root-level child
        # would break the scaffold's single-content-child contract.
        dialog_index = source.index("MaterialDialog {")
        content_end = source.rindex("    }\n}")
        self.assertLess(dialog_index, content_end,
                        "the forget dialog must ride inside the content column")

    def test_legacy_chrome_stays_out(self):
        for name in ("BluetoothPairingPage.qml", "BluetoothDevicePage.qml"):
            source = _read(name)
            for token in LEGACY_VOCABULARY + ("SettingsSection", "SettingsRow", "StyledSwitch"):
                self.assertNotIn(token, source, f"legacy token re-entered {name}: {token}")


class TestThemePageAtomIntegrity(unittest.TestCase):
    """ThemePage must only bind supported properties on Preference* atoms."""

    def test_preference_sliders_only_use_slider_properties(self):
        for name in THEME_PAGE_PARTS:
            source = _read(name)
            lines = source.splitlines()
            for i, line in enumerate(lines):
                if not re.match(r"^\s*PreferenceSlider\s*\{", line):
                    continue
                depth = 0
                for j in range(i, len(lines)):
                    l = lines[j]
                    depth += l.count("{") - l.count("}")
                    if j > i:
                        if depth <= 0:
                            break
                        if depth == 1:
                            self.assertIsNone(
                                re.match(r"^\s*(text|subtext|checked|onToggled)\s*:", l),
                                f"{name}:{j + 1}: invalid property on PreferenceSlider: {l.strip()}",
                            )


if __name__ == "__main__":
    unittest.main()
