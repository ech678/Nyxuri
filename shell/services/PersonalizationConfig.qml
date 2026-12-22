pragma Singleton
import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import "../commons/SidebarPolicy.js" as SidebarPolicy
import "../commons/WallpaperSource.js" as WallpaperSource
import "BarWidgetDefaults.js" as BarWidgetDefaults
import "BarDefaults.js" as BarDefaults
import "PersonalizationNormalize.js" as Normalize
import "personalization/PersonalizationBar.js" as PersonalizationBar
import "personalization/PersonalizationBarStyle.js" as PersonalizationBarStyle
import "personalization/PersonalizationLifecycle.js" as PersonalizationLifecycle
import "DensityPresets.js" as DensityPresets
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property string configOverride: Quickshell.env("NYXURI_PERSONALIZATION_CONFIG") || ""
    readonly property string filePath: root.configOverride !== "" ? root.configOverride : ConfigService.filePath

    readonly property string configDir: {
        const separator = root.filePath.lastIndexOf("/");
        return separator > 0 ? root.filePath.slice(0, separator) : Paths.configHome;
    }
    readonly property var fillModes: [({
                "value": "Stretch",
                "label": I18n.tr("Stretch")
            }), ({
                "value": "Fit",
                "label": I18n.tr("Fit")
            }), ({
                "value": "Fill",
                "label": I18n.tr("Fill")
            }), ({
                "value": "Tile",
                "label": I18n.tr("Tile")
            }), ({
                "value": "TileVertically",
                "label": I18n.tr("Tile vertically")
            }), ({
                "value": "TileHorizontally",
                "label": I18n.tr("Tile horizontally")
            }), ({
                "value": "Pad",
                "label": I18n.tr("Cover")
            })]
    readonly property var desktopFillModes: root.fillModes.concat([({
                "value": "panorama",
                "label": I18n.tr("Panorama")
            })])
    readonly property var transitionTypes: [({
                "value": "random",
                "label": I18n.tr("Random")
            }), ({
                "value": "none",
                "label": I18n.tr("None")
            }), ({
                "value": "fade",
                "label": I18n.tr("Crossfade")
            }), ({
                "value": "wipe",
                "label": I18n.tr("Wipe")
            }), ({
                "value": "disc",
                "label": I18n.tr("Disc")
            }), ({
                "value": "stripes",
                "label": I18n.tr("Stripes")
            }), ({
                "value": "iris bloom",
                "label": I18n.tr("Iris bloom")
            }), ({
                "value": "pixelate",
                "label": I18n.tr("Pixelate")
            }), ({
                "value": "portal",
                "label": I18n.tr("Portal")
            })]
    readonly property var transitionEasingModes: [({
                "value": "linear",
                "label": I18n.tr("Linear")
            }), ({
                "value": "quad",
                "label": I18n.tr("Quadratic")
            }), ({
                "value": "cubic",
                "label": I18n.tr("Cubic")
            }), ({
                "value": "quart",
                "label": I18n.tr("Quartic")
            }), ({
                "value": "quint",
                "label": I18n.tr("Quintic")
            }), ({
                "value": "sine",
                "label": I18n.tr("Sine")
            }), ({
                "value": "expo",
                "label": I18n.tr("Exponential")
            }), ({
                "value": "circ",
                "label": I18n.tr("Circular")
            }), ({
                "value": "customBezier",
                "label": I18n.tr("Custom Bézier")
            })]
    readonly property var baseTransitions: ["fade", "wipe", "disc", "stripes", "iris bloom", "pixelate", "portal"]
    readonly property var matugenSchemes: [({
                "value": "scheme-tonal-spot",
                "label": I18n.tr("Tonal spot")
            }), ({
                "value": "scheme-vibrant",
                "label": I18n.tr("Vibrant")
            }), ({
                "value": "scheme-content",
                "label": I18n.tr("Content")
            }), ({
                "value": "scheme-expressive",
                "label": I18n.tr("Expressive")
            }), ({
                "value": "scheme-fidelity",
                "label": I18n.tr("Fidelity")
            }), ({
                "value": "scheme-fruit-salad",
                "label": I18n.tr("Fruit salad")
            }), ({
                "value": "scheme-monochrome",
                "label": I18n.tr("Monochrome")
            }), ({
                "value": "scheme-neutral",
                "label": I18n.tr("Neutral")
            }), ({
                "value": "scheme-rainbow",
                "label": I18n.tr("Rainbow")
            })]
    readonly property var edgePositions: [({
                "value": "top",
                "label": I18n.tr("Top"),
                "icon": "arrow_upward"
            }), ({
                "value": "left",
                "label": I18n.tr("Left"),
                "icon": "arrow_back"
            }), ({
                "value": "bottom",
                "label": I18n.tr("Bottom"),
                "icon": "arrow_downward"
            }), ({
                "value": "right",
                "label": I18n.tr("Right"),
                "icon": "arrow_forward"
            })]
    readonly property bool storeReady: ConfigService.storeReady
    property bool loading: false
    property bool loaded: false
    property var pendingTree: null
    property var baselineTree: null
    readonly property bool ready: root.storeReady && root.loaded && !root.loading
    property string bannerSource: ""
    readonly property string defaultWallpaperFolder: {
        let pictures = String(StandardPaths.writableLocation(StandardPaths.PicturesLocation) || "").trim();
        if (pictures.startsWith("file://")) {
            try {
                pictures = decodeURIComponent(pictures.substring(7));
            } catch (error) {
                pictures = pictures.substring(7);
            }
        }
        if (pictures !== "/" && pictures.endsWith("/"))
            pictures = pictures.replace(/\/+$/, "");
        return pictures.startsWith("/") ? pictures + "/Wallpapers" : Paths.dataHome + "/wallpapers";
    }
    property string wallpaperFolder: root.defaultWallpaperFolder
    property string wallpaperPath: ""
    property string wallpaperPathLight: ""
    property string wallpaperPathDark: ""
    property bool perModeWallpaper: false
    property bool perMonitorWallpaper: false
    property var monitorWallpapers: ({})
    property var monitorWallpaperFillModes: ({})
    property var recentWallpaperColors: SessionState.recentWallpaperColors
    Connections {
        target: SessionState
        function onRecentWallpaperColorsChanged() {
            root.recentWallpaperColors = SessionState.recentWallpaperColors;
        }
    }
    property string wallpaperFillMode: "Fill"
    property string desktopWallpaperBackend: "quickshell"
    property bool autoCycleEnabled: false
    property string autoCycleMode: "interval"
    property int autoCycleInterval: 300
    property string autoCycleTime: "06:00"
    property string wallpaperTransitionType: "fade"
    property var includedTransitions: root.baseTransitions
    property int transitionDurationMs: 1000
    property string transitionEasingMode: "sine"
    property var transitionBezierCurve: [0.43, 1.19, 1, 0.4, 1, 1]
    property bool overviewEnabled: false
    property bool overviewUseDesktopWallpaper: true
    property string overviewWallpaperPath: ""
    property string overviewWallpaperFillMode: "Fill"
    property bool overviewPerMonitorWallpaper: false
    property var overviewMonitorWallpapers: ({})
    property var overviewMonitorFillModes: ({})
    property string overviewTransitionType: "fade"
    property real overviewBlurRadius: 0
    property real overviewDim: 0
    property real overviewSaturation: 1
    property real overviewContrast: 1
    property bool parallaxVerticalEnabled: false
    property bool parallaxFollowWorkspaces: true
    property bool parallaxFollowSidebars: false
    property bool parallaxFollowTiledColumns: false
    property real parallaxPreferredScale: 1.1
    property int parallaxTiledColumnSpan: 6
    property string matugenScheme: "scheme-content"
    property var matugenTemplates: ({})
    readonly property var lockScreenStyles: [
        {
            value: "default",
            label: "default"
        },
        {
            value: "caelestia",
            label: "caelestia"
        }
    ]
    property string lockScreenStyle: "default"
    readonly property var settingsPanelStyles: [
        {
            "value": "default",
            "label": I18n.tr("Default")
        }
    ]
    property string settingsPanelStyle: "default"

    // ── Lyrics ──────────────────────────────────────────────────────────────
    readonly property var lyricSources: [
        {
            "value": "kugou",
            "label": I18n.tr("Kugou (word timing)")
        },
        {
            "value": "lrclib",
            "label": I18n.tr("LRCLIB only")
        }
    ]
    property string lyricSource: "kugou"

    readonly property int lyricOffsetMinMs: -5000
    readonly property int lyricOffsetMaxMs: 5000
    property int lyricOffsetMs: 0

    readonly property int lyricFontSizeMin: 16
    readonly property int lyricFontSizeMax: 40
    property int lyricFontSize: 26

    property bool lyricAlbumArtTint: false

    property bool lyricShowTranslation: true

    readonly property var lyricSecondaryModes: [
        {
            "value": "auto",
            "label": I18n.tr("Auto (prefer translation)")
        },
        {
            "value": "translation",
            "label": I18n.tr("Translation only")
        },
        {
            "value": "romaji",
            "label": I18n.tr("Romaji only")
        }
    ]
    property string lyricSecondaryMode: "auto"

    property bool islandShowLyrics: true

    property bool lyricMediaFaceEnabled: false

    function setIslandShowLyrics(value) {
        setValue("islandShowLyrics", value === true);
    }

    function setLyricMediaFaceEnabled(value) {
        setValue("lyricMediaFaceEnabled", value === true);
    }

    function setLyricSource(value) {
        setValue("lyricSource", normalizedOption(root.lyricSources, value, "kugou"));
    }

    function setLyricShowTranslation(value) {
        setValue("lyricShowTranslation", value === true);
    }

    function setLyricSecondaryMode(value) {
        setValue("lyricSecondaryMode", normalizedOption(root.lyricSecondaryModes, value, "auto"));
    }

    function setLyricOffsetMs(value) {
        setValue("lyricOffsetMs", normalizedBoundedInt(value, 0, root.lyricOffsetMinMs, root.lyricOffsetMaxMs));
    }

    function setLyricFontSize(value) {
        setValue("lyricFontSize", normalizedBoundedInt(value, 26, root.lyricFontSizeMin, root.lyricFontSizeMax));
    }

    function setLyricAlbumArtTint(value) {
        setValue("lyricAlbumArtTint", value === true);
    }
    property string themeMode: "dark"
    property string cursorTheme: ""
    property int cursorSize: 24
    property bool cursorHideWhenTyping: false
    property int cursorHideAfterInactiveMs: 0
    property string iconTheme: ""
    // D4e e5: the island's five appearance axes live on the singleton "island"
    // lane entry overrides (BarWidgetDefaults.DEFAULTS.island); these readonly
    // views project from there so IslandPage/HorizontalClockPage/probes keep
    // reading one source of truth.
    readonly property var islandSatelliteOptions: [
        {
            "value": "clock",
            "label": I18n.tr("Clock"),
            "icon": "schedule"
        },
        {
            "value": "weather",
            "label": I18n.tr("Weather"),
            "icon": "partly_cloudy_day"
        },
        {
            "value": "none",
            "label": I18n.tr("None"),
            "icon": "block"
        }
    ]
    // B-10: the island media face unfreezes the end4 control set — playback
    // buttons plus a visualizer style. end4 defaults: controls off, dots;
    // cava runs only while the media face is visible and playing.
    readonly property var islandBadgeModeOptions: [
        {
            "value": "inline",
            "label": I18n.tr("Inline icon")
        },
        {
            "value": "detached",
            "label": I18n.tr("Detached badge")
        },
        {
            "value": "none",
            "label": I18n.tr("Hidden")
        }
    ]
    // D4c: the bar-level axes live on the [[bar.configs]] entry
    // (normalizeBarAxes); the properties below are derived views so every
    // path. Setters write through withBarConfigs — nothing assigns these.
    readonly property string barPosition: root.activeBarConfig().axes.position
    // Screen filter for the bar windows. Empty list = every screen (end4
    // semantics); names come from Quickshell.screens.
    readonly property var barScreenList: root.activeBarConfig().axes.screenList
    readonly property bool barTint: root.activeBarConfig().axes.tint
    readonly property var barWidgetStyleOptions: [
        {
            value: "capsule",
            label: I18n.tr("Capsule")
        },
        {
            value: "fused",
            label: I18n.tr("Fused")
        },
        {
            value: "flat",
            label: I18n.tr("Flat")
        }
    ]
    readonly property var barCapsuleRadiusOptions: [
        {
            value: "pill",
            label: I18n.tr("Pill")
        },
        {
            value: "rounded",
            label: I18n.tr("Rounded")
        },
        {
            value: "px",
            label: I18n.tr("Custom")
        }
    ]
    function barStyleBoostFor(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barStyleBoostFor(axes);
    }

    function resolvedBarHeight(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarHeight(axes);
    }

    function resolvedVerticalBarWidth(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedVerticalBarWidth(axes);
    }

    // D-8: Only edge-hugging lane pills keep the +4 boost for their internal
    // outward corners. Float's edge gap is carried directly by edgeMargin /
    // sideMargin in the window layer.
    readonly property real barStyleHeightBoost: root.barStyleBoostFor(root.barAxes)
    Binding {
        target: Appearance
        property: "barStyleBoost"
        value: root.barStyleHeightBoost
        restoreMode: Binding.RestoreNone
    }
    readonly property var barGroupColorOptions: [
        {
            "value": "primaryContainer",
            "label": I18n.tr("Primary container")
        },
        {
            "value": "secondaryContainer",
            "label": I18n.tr("Secondary container")
        },
        {
            "value": "tertiaryContainer",
            "label": I18n.tr("Tertiary container")
        },
        {
            "value": "surfaceContainerLow",
            "label": I18n.tr("Surface container low")
        },
        {
            "value": "surfaceContainer",
            "label": I18n.tr("Surface container")
        },
        {
            "value": "surfaceContainerHigh",
            "label": I18n.tr("Surface container high")
        },
        {
            "value": "surfaceContainerHighest",
            "label": I18n.tr("Surface container highest")
        },
        {
            "value": "layer1",
            "label": I18n.tr("Surface layer")
        },
        {
            "value": "layer0",
            "label": I18n.tr("Background")
        },
        {
            "value": "transparent",
            "label": I18n.tr("Transparent")
        }
    ]
    // Per-widget style overrides (right-click style editor) ride the lane
    // entries themselves since D4c (plain entry overrides: color /
    // Tray contract (ROADMAP B9.1). Pinning is tray-domain shared STATE, not
    // a per-instance aesthetic: pinned ids keep a permanent slot, and
    // invertPinnedItems swaps the two groups (the stored list is the hidden
    // set). The per-instance tray axes (tintIcons/hidePassive/showItemId)
    // moved to lane-entry overrides (D4b, BarWidgetDefaults.tray).
    property var barTrayPinnedItems: []
    property bool barTrayInvertPinnedItems: true
    // Bar-domain shared media player filter ([bar.media]): applies to both
    // the bar media widget and the Dynamic Island media face, while keeping
    // Sidebar / Lock screen media surfaces unfiltered.
    property bool barMediaBlockBrowsers: false
    property var barMediaBlockedPlayers: []
    readonly property int defaultBarThickness: BarDefaults.DEFAULTS.barThickness
    readonly property int barThickness: root.activeBarConfig().axes.barThickness
    onBarThicknessChanged: Appearance.barThickness = root.barThickness
    // B9.4: vertical thickness is a separate axis (ROADMAP B-2). It used to
    // reuse `barThickness`, which made the left/right edges impossible to tune
    // apart from the top/bottom one.
    readonly property int defaultBarVerticalThickness: BarDefaults.DEFAULTS.verticalThickness
    readonly property int barVerticalThickness: root.activeBarConfig().axes.verticalThickness
    onBarVerticalThicknessChanged: Appearance.verticalBarThickness = root.barVerticalThickness
    // B9.5 outer margins: distance from the screen edge (normal axis) and the
    // inset at both ends (along the bar). 0 keeps the end4 edge-flush baseline;
    // they are separate from the internal lane inset. sideMarginPercent
    // (D4c) is the each-side margin in percent of the screen: 0 keeps full
    // width, a nonzero value centers the bar on the remaining span.
    readonly property int barEdgeMargin: root.activeBarConfig().axes.edgeMargin
    // Full normalized axes view for the D4c consumers (Bar window geometry,
    // BarContent/BarGroup chrome resolve through BarDefaults).
    readonly property var barAxes: root.activeBarConfig().axes

    // D4e: per-entry style context. Window hosts resolve THEIR bar's axes
    // through this (multi-bar); the parameterless views above stay on the
    // settings-facing entry.
    function barStyleContextOf(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barStyleContextOf(axes);
    }

    function resolvedBarSideMargin(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarSideMargin(axes);
    }

    // The optional trailing `axes` is the D4e multi-bar path: window hosts
    // pass their own entry's axes; without it every function resolves the
    // settings-facing entry (probe, settings previews, single-bar callers).

    function resolvedBarSpacing(isVertical, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarSpacing(isVertical, axes);
    }

    function resolvedBarInnerPadding(axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarInnerPadding(axes);
    }

    function resolvedBarWidgetPadding(paintMaterialPill, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarWidgetPadding(paintMaterialPill, axes);
    }

    // Bar shell corner radius: -1 keeps the style-derived value, an
    // explicit value wins, squareCorners flattens to 0 (dux semantics).
    function resolvedBarShellRadius(styleRadius, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarShellRadius(styleRadius, axes);
    }

    // D4c color-axis resolution shared by the surface and widget layers:
    // "default" keeps the passed base, a #hex wins directly, anything else
    // resolves as an Appearance role name (col-prefixed). Explicit opacity
    // (0..1) bakes over the result; -1/-absent keeps the color untouched.
    function resolvedBarAxisColor(name, baseColor, opacity) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarAxisColor(name, baseColor, opacity);
    }

    // The bar surface background (BarContent barBackground, material pills,
    // screen corner decorators, island): when surfaceTransparency < 0 (-1),
    // follows the global theme opacity (Appearance.backgroundOpacity); when
    // >= 0, uses an explicit independent alpha over the opaque base color.
    function resolvedBarSurfaceColor(baseColor, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.resolvedBarSurfaceColor(baseColor, axes);
    }

    // Group-capsule outline (D4c widgetOutline*): the segmented mode's
    // built-in 1px stays the baseline; enabled axes override it.
    function barWidgetOutlineWidth(baselineWidth, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barWidgetOutlineWidth(baselineWidth, axes);
    }

    function barWidgetOutlineColor(baselineColor, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barWidgetOutlineColor(baselineColor, axes);
    }

    // Bar surface border: borderEnabled=false keeps the style baseline
    // (Float's built-in 1px); enabled axes draw an explicit border
    // (thickness 0 turns every border off).
    function barSurfaceBorderWidth(baselineWidth, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barSurfaceBorderWidth(baselineWidth, axes);
    }

    function barSurfaceBorderColor(baselineColor, axes) {
        PersonalizationBarStyle.bind(root, BarDefaults, Appearance);
        return PersonalizationBarStyle.barSurfaceBorderColor(baselineColor, axes);
    }

    // D4a bar customization engine: the single truth is barConfigs (the
    // [[bar.configs]] array). D4e lifts the single-bar gate: every entry
    // normalizes, persists and instantiates (the window layer multiplies
    // entries × screens). Each lane holds entry objects {widgetId, uid,
    // enabled, overrides}; uid is unique across every bar
    // (widgetId@barId.zoneindex) so per-entry mutation (enabled toggles,
    // D4b per-instance axes) never touches siblings — including the same
    // widget on another bar. Everything else — barLayout* id views, the
    // nothing writes those back.
    // A lane missing from storage reads as the default lane; an explicitly
    // empty lane stays empty (the minimal writer omits default-equal lanes
    // only).
    readonly property var defaultBarLayoutLeft: ["workspaces", "media"]
    // B3-1: the island is a first-class middle widget, not a reserved gap.
    readonly property var defaultBarLayoutMiddle: ["island"]
    readonly property var defaultBarLayoutRight: ["tray",
        {
            id: "capsuleGroup",
            members: [
                {
                    id: "volume",
                    displayMode: "onhover"
                },
                {
                    id: "microphone",
                    displayMode: "onhover"
                },
                "keyboardLayout",
                {
                    id: "network",
                    displayMode: "onhover"
                },
                {
                    id: "bluetooth",
                    displayMode: "onhover"
                },
                {
                    id: "notificationHistory",
                    displayMode: "onhover"
                }
            ]
        },
        "powerButton"]
    // D4g 批四 (D-9): a rail is not a rotated bar, so it carries its own
    // default lane set. Zone names stay storage-named (left = track start,
    // middle = centered, right = track end).
    readonly property var defaultRailLayoutLeft: ["launcherButton", "workspaces"]
    readonly property var defaultRailLayoutMiddle: ["island"]
    readonly property var defaultRailLayoutRight: ["tray",
        {
            id: "capsuleGroup",
            members: [
                {
                    id: "volume",
                    displayMode: "onhover"
                },
                {
                    id: "microphone",
                    displayMode: "onhover"
                },
                "keyboardLayout",
                {
                    id: "network",
                    displayMode: "onhover"
                },
                {
                    id: "bluetooth",
                    displayMode: "onhover"
                },
                {
                    id: "notificationHistory",
                    displayMode: "onhover"
                }
            ]
        },
        "powerButton"]

    // The lane defaults a bar of this position reads when storage omits
    // them. Every "missing lane" consumer goes through here so the load
    // normalize, the live flip and the sparse writer cannot drift apart.
    function defaultBarLayoutsFor(position) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.defaultBarLayoutsFor(position);
    }
    property var barConfigs: root.defaultBarConfigs()

    // D4e: which entry the settings face edits (dux SettingsUiState
    // pattern). Session-only — never persisted; "" resolves to the first
    // entry, a stale id falls back to the first. The window layer
    // instantiates EVERY entry; selection is an editor concern, never a
    // runtime gate.
    property string selectedBarId: ""

    // Lane entry views (hosts and the settings cards consume these).
    readonly property var barLayoutEntriesLeft: root.laneEntries("left")
    readonly property var barLayoutEntriesMiddle: root.laneEntries("middle")
    readonly property var barLayoutEntriesRight: root.laneEntries("right")

    // Widget-id views in lane order, disabled entries included. Kept for
    // the probe, the dashboard lane editor and other id-level consumers;
    // replacing a lane through setBarLayouts() resets disabled/override
    // state on the replaced entries by design.
    readonly property var barLayoutLeft: root.laneIds("left")
    readonly property var barLayoutMiddle: root.laneIds("middle")
    readonly property var barLayoutRight: root.laneIds("right")

    // B9.3 single truth: the island exists exactly when it is a member of any
    // bar lane. Notification-slot arbitration and the bar widget filter both
    // read this instead of a second config switch. D4e: the scan spans the
    // whole array — the island lives on exactly one entry, whichever it is.
    readonly property bool islandInLayout: root.anyBarUsesWidget("island")

    property bool keyboardShowPopup: true
    property bool keyboardPopupLayout: true
    property bool keyboardPopupCaps: true
    property bool keyboardPopupNum: true

    readonly property bool islandHideDate: BarWidgetDefaults.option("island", root.islandEntry(), "hideDate") === true
    // Idle-face avatar is optional: the identity circle can be hidden while the
    // satellite clock/weather and status icons stay.
    readonly property bool islandShowAvatar: BarWidgetDefaults.option("island", root.islandEntry(), "showAvatar") !== false
    // D1's `time.dateFormat` became the clock entry's `dateFormat` axis
    // (D4b): the Qt format pattern now lives on the lane entry and the
    // clock widget formats it per instance.

    readonly property var horizontalClockAxisDefaults: ({
            "wght": 900,
            "wdth": 85,
            "opsz": 18,
            "GRAD": 0,
            "ROND": 25,
            "slnt": 0
        })
    readonly property var horizontalClockAxisMinimums: ({
            "wght": 1,
            "wdth": 25,
            "opsz": 6,
            "GRAD": 0,
            "ROND": 0,
            "slnt": -10
        })
    readonly property var horizontalClockAxisMaximums: ({
            "wght": 1000,
            "wdth": 151,
            "opsz": 144,
            "GRAD": 100,
            "ROND": 100,
            "slnt": 0
        })
    readonly property var horizontalClockDigitDefaults: ({
            "separator": ({
                    "x": 0,
                    "y": 0,
                    "rotation": 0,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "h0": ({
                    "x": 0,
                    "y": -2,
                    "rotation": -3,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "h1": ({
                    "x": 0,
                    "y": 1,
                    "rotation": 3,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "m0": ({
                    "x": 0,
                    "y": -1,
                    "rotation": -2,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "m1": ({
                    "x": 0,
                    "y": 1,
                    "rotation": 2,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "ap": ({
                    "x": 1,
                    "y": -2,
                    "rotation": -2,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "periodM": ({
                    "x": 1,
                    "y": 1,
                    "rotation": 2,
                    "colorRole": "primary",
                    "customColor": ""
                })
        })
    property int horizontalClockFontSize: 22
    property var horizontalClockAxes: ({
            "wght": 900,
            "wdth": 85,
            "opsz": 18,
            "GRAD": 0,
            "ROND": 25,
            "slnt": 0
        })
    property var horizontalClockDigits: ({
            "separator": ({
                    "x": 0,
                    "y": 0,
                    "rotation": 0,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "h0": ({
                    "x": 0,
                    "y": -2,
                    "rotation": -3,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "h1": ({
                    "x": 0,
                    "y": 1,
                    "rotation": 3,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "m0": ({
                    "x": 0,
                    "y": -1,
                    "rotation": -2,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "m1": ({
                    "x": 0,
                    "y": 1,
                    "rotation": 2,
                    "colorRole": "primary",
                    "customColor": ""
                }),
            "ap": ({
                    "x": 1,
                    "y": -2,
                    "rotation": -2,
                    "colorRole": "inversePrimary",
                    "customColor": ""
                }),
            "periodM": ({
                    "x": 1,
                    "y": 1,
                    "rotation": 2,
                    "colorRole": "primary",
                    "customColor": ""
                })
        })
    readonly property string uiFontFamily: FontService.configuredUi || FontService.defaultUi
    readonly property string monoFontFamily: FontService.configuredMono || FontService.defaultMono
    readonly property string numericFontFamily: FontService.configuredNumeric || FontService.defaultNumeric
    readonly property string expressiveFontFamily: FontService.configuredExpressive || Fonts.bundledFamilyName
    readonly property string fontRenderType: FontService.configuredRenderType
    readonly property string fontHinting: FontService.configuredHinting
    readonly property string fontUiWeight: FontService.configuredUiWeight
    property real shellBackgroundOpacity: 1
    property real shellContentTransparency: 0.9
    property real shellCornerRadiusScale: 1.0
    property real shellDensityScale: 1.0
    property string shellMotionScheme: "expressive"
    property bool shellReducedMotion: false
    property bool shellGlobalBorderEnabled: false
    property real shellGlobalBorderOpacity: 0.35
    property bool shellBlurEnabled: true
    property bool shellBlurXray: true
    property bool keepSidebarsLoaded: true
    property int sidebarWidth: 420
    property real sidebarOpacity: -1
    property bool sidebarBlurEnabled: true
    property bool sidebarMediaCardCompact: false
    property bool collapseEmptyNotifications: false
    property string notificationPosition: "top-right"
    property int notificationWidth: 380
    property real notificationOpacity: -1
    property int notificationTimeoutMs: 5000
    property real spotlightOpacity: -1
    property bool spotlightBlurEnabled: true
    property int spotlightGridColumns: 5
    property int spotlightIconSize: 56
    property var sidebarPositions: ({
            dashboard: "left",
            quickSettings: "right"
        })
    readonly property string dashboardSidebarSide: sidebarPositions.dashboard
    readonly property string quickSettingsSidebarSide: sidebarPositions.quickSettings
    readonly property var hotCornerIds: ["top-left", "top-right", "bottom-left", "bottom-right"]
    readonly property var hotCornerActionIds: ["disabled", "overview", "spread", "dashboard:info", "dashboard:drawer", "dashboard:weather", "quicksettings:settings", "quicksettings:network", "quicksettings:bluetooth", "quicksettings:audio", "quicksettings:microphone", "quicksettings:idle", "quicksettings:night"]
    property var hotCornerActions: ({
            "top-left": "overview",
            "top-right": "disabled",
            "bottom-left": "disabled",
            "bottom-right": "disabled"
        })
    property bool desktopCardGridSnapEnabled: true
    property bool desktopCardGridVisibleWhileDragging: true

    signal settingsLoaded

    function optionExists(options, value) {
        return Normalize.optionExists(options, value);
    }

    function normalizedOption(options, value, fallback) {
        return Normalize.normalizedOption(options, value, fallback);
    }

    function normalizedTransition(value) {
        return Normalize.normalizedTransition(root.transitionTypes, value);
    }

    function normalizedEasingMode(value) {
        return Normalize.normalizedEasingMode(root.transitionEasingModes, value);
    }

    function normalizedEdgePosition(value) {
        return Normalize.normalizedEdgePosition(root.edgePositions, value);
    }

    function normalizedIncluded(raw) {
        return Normalize.normalizedIncluded(root.baseTransitions, raw);
    }

    function normalizedBezier(raw) {
        return Normalize.normalizedBezier(raw);
    }

    function cloneMap(map) {
        return Normalize.cloneMap(map);
    }

    function normalizedStringMap(raw) {
        return Normalize.normalizedStringMap(raw);
    }

    function normalizedCursorTheme(value) {
        return Normalize.normalizedCursorTheme(value);
    }

    function normalizedMatugenTemplates(raw) {
        return Normalize.normalizedMatugenTemplates(raw);
    }

    function normalizedFillModeMap(raw, options) {
        return Normalize.normalizedFillModeMap(raw, options || root.desktopFillModes);
    }

    property bool _hasUnpersistedPreview: false

    function setValue(propertyName, value, persist) {
        const commit = persist !== false;
        if (root[propertyName] === value) {
            if (commit && root._hasUnpersistedPreview)
                root.save();
            return;
        }

        root[propertyName] = value;
        if (commit) {
            root.save();
        } else {
            root._hasUnpersistedPreview = true;
        }
    }

    function setBannerSource(value) {
        setValue("bannerSource", String(value || ""));
    }

    function setWallpaperFolder(value) {
        setValue("wallpaperFolder", value || Paths.dataHome + "/wallpapers");
    }

    function setWallpaperPath(value) {
        setValue("wallpaperPath", value || "");
    }

    function setWallpaperPathForMode(mode, value) {
        if (mode === "light")
            setValue("wallpaperPathLight", value || "");
        else
            setValue("wallpaperPathDark", value || "");
    }

    function setPerMonitorWallpaper(value) {
        setValue("perMonitorWallpaper", !!value);
    }

    function setMonitorWallpaper(screenName, value) {
        if (!screenName)
            return;

        const next = cloneMap(root.monitorWallpapers);
        next[screenName] = value || "";
        root.monitorWallpapers = next;
        root.save();
    }

    function monitorWallpaper(screenName) {
        if (!screenName || !root.monitorWallpapers)
            return "";

        return root.monitorWallpapers[screenName] || "";
    }

    function setWallpaperFillMode(value) {
        setValue("wallpaperFillMode", normalizedOption(root.desktopFillModes, value, "Fill"));
    }

    function setMonitorWallpaperFillMode(screenName, value) {
        if (!screenName)
            return;

        const next = cloneMap(root.monitorWallpaperFillModes);
        next[screenName] = normalizedOption(root.desktopFillModes, value, "Fill");
        root.monitorWallpaperFillModes = next;
        root.save();
    }

    function monitorFillMode(screenName) {
        if (!screenName || !root.monitorWallpaperFillModes)
            return root.wallpaperFillMode;

        return root.monitorWallpaperFillModes[screenName] || root.wallpaperFillMode;
    }

    function setWallpaperTransitionType(value) {
        setValue("wallpaperTransitionType", normalizedTransition(value));
    }

    function normalizedDurationMs(value, fallback) {
        return Normalize.normalizedDurationMs(value, fallback);
    }

    function normalizedBoundedInt(value, fallback, minValue, maxValue) {
        return Normalize.normalizedBoundedInt(value, fallback, minValue, maxValue);
    }

    function setTransitionDurationMs(value) {
        setValue("transitionDurationMs", normalizedDurationMs(value, 0));
    }

    function setTransitionEasingMode(value) {
        setValue("transitionEasingMode", normalizedEasingMode(value));
    }

    function setTransitionBezierCurve(value) {
        root.transitionBezierCurve = normalizedBezier(value);
        root.save();
    }

    function normalizedBoundedReal(value, fallback, minValue, maxValue) {
        return Normalize.normalizedBoundedReal(value, fallback, minValue, maxValue);
    }

    function normalizedHorizontalClockAxes(raw) {
        return Normalize.normalizedHorizontalClockAxes(raw, root.horizontalClockAxisDefaults, root.horizontalClockAxisMinimums, root.horizontalClockAxisMaximums);
    }

    function normalizedHorizontalClockDigits(raw) {
        return Normalize.normalizedHorizontalClockDigits(raw, root.horizontalClockDigitDefaults);
    }

    function horizontalClockDigit(id) {
        const defaults = root.horizontalClockDigitDefaults[id];
        const configured = root.horizontalClockDigits[id];
        return configured || defaults;
    }

    function setOverviewEnabled(value) {
        setValue("overviewEnabled", !!value);
    }

    function setOverviewUseDesktopWallpaper(value) {
        setValue("overviewUseDesktopWallpaper", !!value);
    }

    function setOverviewWallpaperPath(value) {
        setValue("overviewWallpaperPath", value || "");
    }

    function setOverviewWallpaperFillMode(value) {
        setValue("overviewWallpaperFillMode", normalizedOption(root.fillModes, value, "Fill"));
    }

    function setOverviewPerMonitorWallpaper(value) {
        setValue("overviewPerMonitorWallpaper", !!value);
    }

    function setOverviewMonitorWallpaper(screenName, value) {
        if (!screenName)
            return;

        const next = cloneMap(root.overviewMonitorWallpapers);
        next[screenName] = value || "";
        root.overviewMonitorWallpapers = next;
        root.save();
    }

    function overviewMonitorWallpaper(screenName) {
        if (!screenName || !root.overviewMonitorWallpapers)
            return "";

        return root.overviewMonitorWallpapers[screenName] || "";
    }

    function setOverviewMonitorFillMode(screenName, value) {
        if (!screenName)
            return;

        const next = cloneMap(root.overviewMonitorFillModes);
        next[screenName] = normalizedOption(root.fillModes, value, "Fill");
        root.overviewMonitorFillModes = next;
        root.save();
    }

    function overviewMonitorFillMode(screenName) {
        if (!screenName || !root.overviewMonitorFillModes)
            return root.overviewWallpaperFillMode;

        return root.overviewMonitorFillModes[screenName] || root.overviewWallpaperFillMode;
    }

    function setOverviewTransitionType(value) {
        setValue("overviewTransitionType", normalizedTransition(value));
    }

    function setOverviewBlurRadius(value) {
        setValue("overviewBlurRadius", normalizedBoundedReal(value, 0, 0, 100));
    }

    function setOverviewDim(value) {
        setValue("overviewDim", normalizedBoundedReal(value, 0, 0, 1));
    }

    function setOverviewSaturation(value) {
        setValue("overviewSaturation", normalizedBoundedReal(value, 1, 0, 2));
    }

    function setOverviewContrast(value) {
        setValue("overviewContrast", normalizedBoundedReal(value, 1, 0.5, 2));
    }

    function setParallaxVerticalEnabled(value) {
        setValue("parallaxVerticalEnabled", !!value);
    }

    function setParallaxFollowWorkspaces(value) {
        setValue("parallaxFollowWorkspaces", !!value);
    }

    function setParallaxFollowSidebars(value) {
        setValue("parallaxFollowSidebars", !!value);
    }

    function setParallaxFollowTiledColumns(value) {
        setValue("parallaxFollowTiledColumns", !!value);
    }

    function setParallaxPreferredScale(value) {
        setValue("parallaxPreferredScale", normalizedBoundedReal(value, 1.1, 1, 1.35));
    }

    function setParallaxTiledColumnSpan(value) {
        setValue("parallaxTiledColumnSpan", normalizedBoundedInt(value, 6, 2, 12));
    }

    function setMatugenScheme(value) {
        setValue("matugenScheme", normalizedOption(root.matugenSchemes, value, "scheme-tonal-spot"));
    }

    function isMatugenTemplateEnabled(id) {
        const template = TemplateService.templateById(id);
        if (!template || !template.valid)
            return false;
        if (Object.prototype.hasOwnProperty.call(root.matugenTemplates, id))
            return root.matugenTemplates[id] === true;
        return false;
    }

    function setMatugenTemplateEnabled(id, enabled) {
        const template = TemplateService.templateById(id);
        if (!root.ready || !template || !template.valid)
            return false;
        const nextEnabled = !!enabled;
        if (root.isMatugenTemplateEnabled(id) === nextEnabled)
            return false;
        const next = root.normalizedMatugenTemplates(root.matugenTemplates);
        next[id] = nextEnabled;
        root.matugenTemplates = next;
        root.save();
        return true;
    }

    function discoverMatugenTemplates(templates) {
        if (!root.ready)
            return;
        const next = root.normalizedMatugenTemplates(root.matugenTemplates);
        let changed = false;
        for (const template of templates) {
            const required = String(template.compositor || "").trim();
            if (required !== "" && CompositorDriver.sessionCompositor !== "" && required !== CompositorDriver.sessionCompositor)
                continue;
            if (!Object.prototype.hasOwnProperty.call(next, template.id)) {
                next[template.id] = false;
                changed = true;
            }
        }
        if (changed) {
            root.matugenTemplates = next;
            root.save();
        }
    }

    function removeMatugenTemplate(id) {
        const next = root.normalizedMatugenTemplates(root.matugenTemplates);
        delete next[id];
        root.matugenTemplates = next;
        root.save();
    }

    function setThemeMode(value) {
        setValue("themeMode", value === "light" ? "light" : "dark");
    }

    function setCursorTheme(value) {
        setValue("cursorTheme", root.normalizedCursorTheme(value));
    }

    function setCursorSize(value, persist) {
        setValue("cursorSize", root.normalizedBoundedInt(value, 24, 12, 128), persist);
    }

    function setCursorHideWhenTyping(value) {
        setValue("cursorHideWhenTyping", typeof value === "boolean" ? value : false);
    }

    function setCursorHideAfterInactiveMs(value, persist) {
        setValue("cursorHideAfterInactiveMs", root.normalizedBoundedInt(value, 0, 0, 5000), persist);
    }

    function setIconTheme(value) {
        setValue("iconTheme", value || "");
    }

    function setLockScreenStyle(value) {
        setValue("lockScreenStyle", normalizedOption(root.lockScreenStyles, value, "default"));
    }

    // B9.3: "Show island" is a layout edit, not a separate gate. Adding puts
    // it back into the middle lane; removing drops it from every lane.
    function setIslandInLayout(value) {
        if (value === true)
            return root.islandInLayout || root.moveBarComponent("island", "middle", root.barLayoutMiddle.length);
        return root.removeBarComponent("island");
    }

    function setIslandShowAvatar(value) {
        setIslandEntryOverride("showAvatar", value === true);
    }

    function setFontFamily(role, family) {
        const allowedRoles = ["ui", "mono", "numeric", "expressive"];
        if (allowedRoles.indexOf(role) === -1)
            return false;

        const value = String(family || "").trim();
        if (value === "")
            return false;

        if (!FontService.containsFamily(value))
            return false;

        if (!FontService.setConfiguredFamily(role, value))
            return false;

        root.save();
        return true;
    }

    function setFontRenderType(value) {
        FontService.setConfiguredRenderType(value);
        root.save();
        return true;
    }

    function setFontHinting(value) {
        FontService.setConfiguredHinting(value);
        root.save();
        return true;
    }

    function setFontUiWeight(value) {
        FontService.setConfiguredUiWeight(value);
        root.save();
        return true;
    }

    function setShellBackgroundOpacity(value, persist) {
        setValue("shellBackgroundOpacity", normalizedBoundedReal(value, 1, 0, 1), persist);
    }

    function setShellContentTransparency(value, persist) {
        setValue("shellContentTransparency", normalizedBoundedReal(value, 0.9, 0, 0.95), persist);
    }

    function setShellCornerRadiusScale(value, persist) {
        setValue("shellCornerRadiusScale", normalizedBoundedReal(value, 1.0, 0.0, 2.0), persist);
    }

    function setShellDensityScale(value, persist) {
        setValue("shellDensityScale", normalizedBoundedReal(value, 1.0, 0.75, 1.25), persist);
    }

    function setShellMotionScheme(value) {
        setValue("shellMotionScheme", value === "standard" ? "standard" : "expressive");
    }

    function setShellReducedMotion(value) {
        setValue("shellReducedMotion", !!value);
    }

    function setShellGlobalBorderEnabled(value) {
        setValue("shellGlobalBorderEnabled", !!value);
    }

    function setShellGlobalBorderOpacity(value, persist) {
        setValue("shellGlobalBorderOpacity", normalizedBoundedReal(value, 0.35, 0, 1), persist);
    }

    function setShellBlurEnabled(value) {
        setValue("shellBlurEnabled", !!value);
    }

    function setShellBlurXray(value) {
        setValue("shellBlurXray", !!value);
    }

    function setSidebarWidth(value) {
        setValue("sidebarWidth", normalizedBoundedInt(value, 420, 320, 640));
    }

    function setSidebarOpacity(value) {
        const num = Number(value);
        setValue("sidebarOpacity", !isFinite(num) || num < 0 ? -1 : normalizedBoundedReal(num, 1, 0, 1));
    }

    function setSidebarBlurEnabled(value) {
        setValue("sidebarBlurEnabled", value !== false);
    }

    function setSidebarMediaCardCompact(value) {
        setValue("sidebarMediaCardCompact", value === true);
    }

    function setCollapseEmptyNotifications(value) {
        setValue("collapseEmptyNotifications", value === true);
    }

    function setNotificationPosition(value) {
        const valid = ["top-right", "top-left", "top-center", "bottom-right", "bottom-left", "bottom-center"];
        setValue("notificationPosition", valid.indexOf(String(value)) !== -1 ? String(value) : "top-right");
    }

    function setNotificationWidth(value) {
        setValue("notificationWidth", normalizedBoundedInt(value, 380, 280, 560));
    }

    function setNotificationOpacity(value) {
        const num = Number(value);
        setValue("notificationOpacity", !isFinite(num) || num < 0 ? -1 : normalizedBoundedReal(num, 1, 0, 1));
    }

    function setNotificationTimeoutMs(value) {
        setValue("notificationTimeoutMs", normalizedBoundedInt(value, 5000, 1000, 30000));
    }

    function setSpotlightOpacity(value) {
        const num = Number(value);
        setValue("spotlightOpacity", !isFinite(num) || num < 0 ? -1 : normalizedBoundedReal(num, 1, 0, 1));
    }

    function setSpotlightBlurEnabled(value) {
        setValue("spotlightBlurEnabled", value !== false);
    }

    function setSpotlightGridColumns(value) {
        setValue("spotlightGridColumns", normalizedBoundedInt(value, 5, 3, 8));
    }

    function setSpotlightIconSize(value) {
        setValue("spotlightIconSize", normalizedBoundedInt(value, 56, 36, 96));
    }

    function setDashboardSidebarSide(value) {
        const side = SidebarPolicy.normalizeSide(value, "left");
        if (side !== root.dashboardSidebarSide)
            setValue("sidebarPositions", {
                dashboard: side,
                quickSettings: root.quickSettingsSidebarSide
            });
    }

    function setQuickSettingsSidebarSide(value) {
        const side = SidebarPolicy.normalizeSide(value, "right");
        if (side !== root.quickSettingsSidebarSide)
            setValue("sidebarPositions", {
                dashboard: root.dashboardSidebarSide,
                quickSettings: side
            });
    }

    function setKeepSidebarsLoaded(value) {
        setValue("keepSidebarsLoaded", !!value);
    }

    function normalizedHotCornerActions(value) {
        return Normalize.normalizedHotCornerActions(value, root.hotCornerIds, root.hotCornerActionIds);
    }

    function setHotCornerAction(corner, action) {
        if (root.hotCornerIds.indexOf(corner) < 0 || root.hotCornerActionIds.indexOf(action) < 0)
            return;
        const next = root.normalizedHotCornerActions(root.hotCornerActions);
        next[corner] = action;
        setValue("hotCornerActions", next);
    }

    function setDesktopCardGridSnapEnabled(value) {
        setValue("desktopCardGridSnapEnabled", !!value);
    }

    function setDesktopCardGridVisibleWhileDragging(value) {
        setValue("desktopCardGridVisibleWhileDragging", !!value);
    }

    // D4c: bar-level axes write through the configs entry (clone-edit-
    // reassign + save, the D4a lane machinery). The normalize helpers are
    // the same ones normalizeBarAxes applies on load, so a write can never
    // smuggle an out-of-range value into storage.
    function setBarAxis(key, value) {
        return root.withBarConfigs(config => {
            if (config.axes[key] === value)
                return false;
            config.axes[key] = value;
            return true;
        });
    }

    // D4g 批四: lanes that equal the CURRENT orientation's defaults are
    // "not customized" — a position flip re-resolves them from the
    // incoming orientation's defaults (top<->rail swaps the lane set
    // live; a customized bar keeps its lanes).
    function barLanesMatchOrientationDefaults() {
        const config = root.activeBarConfig();
        if (!config)
            return false;
        const defaults = root.defaultBarLayoutsFor(config.axes.position);
        const usedSingletons = [];
        return ["left", "middle", "right"].every(zone => {
            const mine = config.lanes[zone].map(root.serializeBarEntry);
            const stock = root.normalizeLaneEntries(defaults[zone], zone, usedSingletons, config.id).map(root.serializeBarEntry);
            return JSON.stringify(mine) === JSON.stringify(stock);
        });
    }

    function setBarPosition(value) {
        const stock = root.barLanesMatchOrientationDefaults();
        const changed = root.setBarAxis("position", normalizedEdgePosition(value));
        if (changed && stock)
            root.resetBarLanes();
        return changed;
    }

    function setBarBackplate(value) {
        setBarAxis("backplate", value === true);
    }

    function setBarLanePill(value) {
        setBarAxis("lanePill", value === true);
    }

    function setBarTint(value) {
        setBarAxis("tint", value === true);
    }

    function setBarWidgetStyle(value) {
        const style = String(value);
        setBarAxis("widgetStyle", BarDefaults.WIDGET_STYLES.indexOf(style) !== -1 ? style : BarDefaults.DEFAULTS.widgetStyle);
    }

    function setBarHoverHighlight(value) {
        setBarAxis("hoverHighlight", value !== false);
    }

    function setBarCapsuleRadius(value) {
        setBarAxis("capsuleRadius", BarDefaults.CAPSULE_RADII.indexOf(String(value)) !== -1 ? String(value) : BarDefaults.DEFAULTS.capsuleRadius);
    }

    function setBarWidgetRadius(value) {
        setBarAxis("widgetRadius", root.clampedBarSentinelInt(value, BarDefaults.DEFAULTS.widgetRadius, 0, 32));
    }

    function setBarShellMode(value) {
        const raw = String(value || "");
        const mode = BarDefaults.SHELL_MODES.indexOf(raw) !== -1 ? raw : BarDefaults.DEFAULTS.shellMode;
        return root.withBarConfigs(config => {
            let changed = false;
            if (config.axes.shellMode !== mode) {
                config.axes.shellMode = mode;
                changed = true;
            }
            if (mode === "floating" && config.axes.edgeMargin <= 0) {
                config.axes.edgeMargin = 8;
                changed = true;
            } else if (mode === "standard" && config.axes.edgeMargin !== 0) {
                config.axes.edgeMargin = 0;
                changed = true;
            }
            return changed;
        });
    }

    function setBarFrameThickness(value) {
        setBarAxis("frameThickness", root.clampedBarInt(value, 4, 32, BarDefaults.DEFAULTS.frameThickness));
    }

    function setBarFrameRadius(value) {
        setBarAxis("frameRadius", root.clampedBarInt(value, 0, 32, BarDefaults.DEFAULTS.frameRadius));
    }

    function setBarOuterCorners(value) {
        setBarAxis("outerCorners", value !== false);
    }

    function setBarShadowEnabled(value) {
        setBarAxis("shadowEnabled", value === true);
    }

    function setBarShadowOpacity(value) {
        const numeric = Number(value);
        setBarAxis("shadowOpacity", isFinite(numeric) ? Math.max(0.05, Math.min(1, Math.round(numeric * 100) / 100)) : BarDefaults.DEFAULTS.shadowOpacity);
    }

    function setBarNonExclusive(value) {
        setBarAxis("nonExclusive", value === true);
    }

    function setBarAutoShowDelay(value) {
        setBarAxis("autoShowDelay", root.clampedBarInt(value, 0, 1000, BarDefaults.DEFAULTS.autoShowDelay));
    }

    function setBarHideOnOverview(value) {
        setBarAxis("hideOnOverview", value === true);
    }

    function setBarBleedInset(value) {
        setBarAxis("bleedInset", value === true);
    }

    function setBarReverseScroll(value) {
        setBarAxis("reverseScroll", value === true);
    }

    function setBarScrollWrap(value) {
        setBarAxis("scrollWrap", value !== false);
    }

    function normalizedBarCommandList(raw) {
        return Normalize.normalizedBarCommandList(raw);
    }

    function setBarMiddleClickAction(value) {
        setBarAxis("middleClickAction", BarDefaults.CLICK_ACTIONS.indexOf(String(value)) !== -1 ? String(value) : "none");
    }

    function setBarMiddleClickCommand(value) {
        setBarAxis("middleClickCommand", root.normalizedBarCommandList(value));
    }

    function setBarRightClickAction(value) {
        setBarAxis("rightClickAction", BarDefaults.CLICK_ACTIONS.indexOf(String(value)) !== -1 ? String(value) : "none");
    }

    function setBarRightClickCommand(value) {
        setBarAxis("rightClickCommand", root.normalizedBarCommandList(value));
    }

    function setBarGroupColor(value) {
        const str = String(value || "");
        setBarAxis("groupColor", BarDefaults.isCustomColor(str) ? str : normalizedOption(root.barGroupColorOptions, str, "layer1"));
    }

    function setBarAutoHide(value) {
        setBarAxis("autoHide", value === true);
    }

    // D4h behavior additions (bar-config.md D4h). The three-state picker
    // routes through setBarAutoHideMode; each setter stays single-key so the
    // sparse writer sees one deviation per axis.
    function setBarAutoHideSmart(value) {
        setBarAxis("autoHideSmart", value === true);
    }

    function setBarPushWindows(value) {
        setBarAxis("pushWindows", value === true);
    }

    function setBarSuperReveal(value) {
        setBarAxis("superReveal", value === true);
    }

    function setBarPeekOnWorkspaceSwitch(value) {
        setBarAxis("peekOnWorkspaceSwitch", value === true);
    }

    // "off" | "on" | "smart" -> the two storage keys. setBarAxis already
    // minimal-writes, so a mode flip costs at most two deviations.
    function setBarAutoHideMode(mode) {
        setBarAutoHide(mode === "on" || mode === "smart");
        setBarAutoHideSmart(mode === "smart");
    }

    function setBarScreenList(value) {
        setBarAxis("screenList", root.normalizedScreenList(Array.isArray(value) ? value : []));
    }

    function setBarThickness(value) {
        setBarAxis("barThickness", root.clampedBarInt(value, 20, 64, root.defaultBarThickness));
    }

    function setBarVerticalThickness(value) {
        setBarAxis("verticalThickness", root.clampedBarInt(value, 20, 64, root.defaultBarVerticalThickness));
    }

    function setBarEdgeMargin(value) {
        const margin = root.normalizedBoundedInt(value, BarDefaults.DEFAULTS.edgeMargin, 0, 48);
        return root.withBarConfigs(config => {
            let changed = false;
            if (config.axes.edgeMargin !== margin) {
                config.axes.edgeMargin = margin;
                changed = true;
            }
            if (config.axes.shellMode !== "framed") {
                const targetMode = margin > 0 ? "floating" : "standard";
                if (config.axes.shellMode !== targetMode) {
                    config.axes.shellMode = targetMode;
                    changed = true;
                }
            }
            return changed;
        });
    }

    function setBarInnerMargin(value) {
        setBarAxis("innerMargin", root.normalizedBoundedInt(value, BarDefaults.DEFAULTS.innerMargin, 0, 48));
    }

    function setBarSideMargin(value) {
        setBarAxis("sideMargin", root.clampedBarSentinelInt(value, -1, 0, 96));
    }

    // D4c named axis setters (the settings page calls these; every value
    // passes the same clamps as the load normalizer, so storage can never
    // hold an out-of-range value no matter which door wrote it).
    function setBarSideMarginPercent(value) {
        setBarAxis("sideMarginPercent", root.normalizedBoundedInt(value, 0, 0, 49));
    }

    function setBarSpacing(value) {
        setBarAxis("spacing", root.clampedBarSentinelInt(value, -1, 0, 64));
    }

    function setBarInnerPadding(value) {
        setBarAxis("innerPadding", root.clampedBarSentinelInt(value, -1, 0, 64));
    }

    function setBarWidgetPadding(value) {
        setBarAxis("widgetPadding", root.clampedBarSentinelInt(value, -1, 0, 32));
    }

    function setBarSquareCorners(value) {
        setBarAxis("squareCorners", value === true);
    }

    function setBarRadius(value) {
        setBarAxis("radius", root.clampedBarSentinelInt(value, -1, 0, 32));
    }

    function setBarFontScale(value) {
        const numeric = Number(value);
        setBarAxis("fontScale", isFinite(numeric) ? Math.max(0.5, Math.min(2.0, Math.round(numeric * 100) / 100)) : 1);
    }

    function setBarIconScale(value) {
        const numeric = Number(value);
        setBarAxis("iconScale", isFinite(numeric) ? Math.max(0.5, Math.min(2.0, Math.round(numeric * 100) / 100)) : 1);
    }

    function setBarFontFamily(value) {
        const str = typeof value === "string" ? value.trim() : "";
        setBarAxis("fontFamily", str.length <= 128 ? str : "");
    }

    function setBarFontWeight(value) {
        const allowed = [-1, 300, 400, 500, 600, 700, 800];
        const numeric = Math.round(Number(value));
        setBarAxis("fontWeight", allowed.indexOf(numeric) !== -1 ? numeric : -1);
    }

    function applyBarDensityPreset(level) {
        const preset = DensityPresets.values("bar", String(level || ""));
        const keys = Object.keys(preset);
        if (keys.length === 0)
            return false;
        return root.withBarConfigs(config => {
            let changed = false;
            keys.forEach(key => {
                if (config.axes[key] !== preset[key]) {
                    config.axes[key] = preset[key];
                    changed = true;
                }
            });
            return changed;
        });
    }

    function setBarOpacity(value) {
        const numeric = Number(value);
        setBarAxis("barOpacity", isFinite(numeric) ? Math.max(0, Math.min(1, Math.round(numeric * 100) / 100)) : 1);
    }

    function setBarBlurEnabled(value) {
        setBarAxis("blurEnabled", value !== false);
    }

    function setBarSurfaceColor(value) {
        setBarAxis("surfaceColor", typeof value === "string" && value.length > 0 && value.length <= 32 ? value : "default");
    }

    function setBarSurfaceTransparency(value) {
        const numeric = Number(value);
        setBarAxis("surfaceTransparency", !isFinite(numeric) || numeric < 0 ? -1 : Math.max(0, Math.min(1, Math.round(numeric * 100) / 100)));
    }

    function setBarBorderEnabled(value) {
        setBarAxis("borderEnabled", value === true);
    }

    function setBarBorderThickness(value) {
        setBarAxis("borderThickness", root.clampedBarInt(value, 0, 4, 1));
    }

    function setBarWidgetTransparency(value) {
        const numeric = Number(value);
        setBarAxis("widgetTransparency", !isFinite(numeric) || numeric >= 1 ? 1 : Math.max(0, Math.min(1, Math.round(numeric * 100) / 100)));
    }

    function setBarCapsuleVerticalInset(value) {
        setBarAxis("capsuleVerticalInset", root.clampedBarInt(value, 0, 12, BarDefaults.DEFAULTS.capsuleVerticalInset));
    }

    function setBarWidgetTextColor(value) {
        const str = typeof value === "string" ? value.trim() : "";
        setBarAxis("widgetTextColor", str.length > 0 && str.length <= 32 ? str : "default");
    }

    function setBarLengthMode(value) {
        setBarAxis("lengthMode", BarDefaults.LENGTH_MODES.indexOf(String(value)) !== -1 ? String(value) : "full");
    }

    function setBarLeftScrollAction(value) {
        setBarAxis("leftScrollAction", BarDefaults.SCROLL_ACTIONS.indexOf(String(value)) !== -1 ? String(value) : "brightness");
    }

    function setBarRightScrollAction(value) {
        setBarAxis("rightScrollAction", BarDefaults.SCROLL_ACTIONS.indexOf(String(value)) !== -1 ? String(value) : "volume");
    }

    function setBarShowScrollHints(value) {
        setBarAxis("showScrollHints", value !== false);
    }

    function setBarWidgetOutlineEnabled(value) {
        setBarAxis("widgetOutlineEnabled", value === true);
    }

    function setBarWidgetOutlineColor(value) {
        setBarAxis("widgetOutlineColor", typeof value === "string" && value !== "" ? value : "outline");
    }

    function setBarWidgetOutlineOpacity(value) {
        const numeric = Number(value);
        setBarAxis("widgetOutlineOpacity", isFinite(numeric) ? Math.max(0.1, Math.min(1, numeric)) : 1);
    }

    function setBarWidgetOutlineThickness(value) {
        setBarAxis("widgetOutlineThickness", root.clampedBarInt(value, 0, 4, 1));
    }

    // D4d behavior axes (bar-config.md D4d). Same clamps as the load
    // normalizer; the lane overflow default takes the Nyxuri lane names.
    function setBarAutoHideDelay(value) {
        setBarAxis("autoHideDelay", root.clampedBarInt(value, 0, 2000, 0));
    }

    function setBarAutoHideStrict(value) {
        setBarAxis("autoHideStrict", value === true);
    }

    function setBarHideOnFullscreen(value) {
        setBarAxis("hideOnFullscreen", value === true);
    }

    function setBarClickThrough(value) {
        setBarAxis("clickThrough", value === true);
    }

    function setBarHoverPopouts(value) {
        setBarAxis("hoverPopouts", value !== false);
    }

    function setBarHoverPopoutDelay(value) {
        setBarAxis("hoverPopoutDelay", root.clampedBarInt(value, 0, 1000, 150));
    }

    function setBarLaneOverflowMode(lane, value) {
        const zone = ["left", "middle", "right"].indexOf(lane) !== -1 ? lane : "";
        if (!zone)
            return;
        setBarAxis(zone + "OverflowMode", normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, value, "auto"));
    }

    function selectBar(barId) {
        const id = String(barId || "");
        if (id === "" || !root.barConfigById(id))
            root.selectedBarId = "";
        else
            root.selectedBarId = id;
    }

    function resetBarWidgetOverrides(uid) {
        if (!uid)
            return false;
        return root.withBarConfigForUid(uid, config => {
            let changed = false;
            root.forEachEntryRecursive(config, entry => {
                if (entry.uid !== uid)
                    return;
                if (entry.overrides && Object.keys(entry.overrides).length > 0) {
                    entry.overrides = {};
                    changed = true;
                }
            });
            return changed;
        });
    }

    function resetBarLanes() {
        return root.withBarConfigs((config, all) => {
            const usedSingletons = root.singletonIdsInUse(all, config, undefined);
            const next = root.normalizeConfigLanes({}, usedSingletons, config.id, config.axes.position);
            if (JSON.stringify(next) === JSON.stringify(config.lanes))
                return false;
            config.lanes = next;
            return true;
        });
    }

    // Sentinel axes (-1 = follow the style baseline) or bounded ints; the
    // shared clamp for the D4c geometry axes.
    function clampedBarSentinelInt(value, fallback, min, max) {
        if (value === -1)
            return -1;
        return Normalize.normalizedBoundedInt(value, fallback, min, max);
    }

    function clampedBarInt(value, min, max, fallback) {
        return Normalize.clampedInt(value, min, max, fallback);
    }

    // Right-click style editor (BarGroupStylePopup) persistence, D4c
    // shape: the style keys are plain overrides on the lane entry (uid
    // addressed, so duplicate widgets style independently — dux per-widget
    // axis lineage). Writers search every zone; a uid only ever matches
    // one entry.
    function setBarEntryStyle(uid, key, value) {
        if (!uid || !key)
            return;
        root.withBarConfigForUid(uid, config => {
            let result = false;
            root.forEachEntryRecursive(config, entry => {
                if (result || entry.uid !== uid)
                    return;
                if (value === undefined || value === "") {
                    if (entry.overrides[key] !== undefined) {
                        delete entry.overrides[key];
                        result = true;
                    }
                    return;
                }
                if (entry.overrides[key] !== value) {
                    entry.overrides[key] = value;
                    result = true;
                }
            });
            return result;
        });
    }

    function resetBarEntryStyle(uid) {
        if (!uid)
            return;
        const keys = ["color", "iconColor", "textColor", "borderColor", "opacity", "radius", "borderWidth", "padding", "verticalInset", "fontScale", "iconScale"];
        root.withBarConfigForUid(uid, config => {
            let changed = false;
            root.forEachEntryRecursive(config, entry => {
                if (entry.uid !== uid)
                    return;
                keys.forEach(key => {
                    if (entry.overrides[key] !== undefined) {
                        delete entry.overrides[key];
                        changed = true;
                    }
                });
            });
            return changed;
        });
    }

    // ---- D4a bar lane entry machinery -----------------------------------
    // barConfigs is the truth; every mutation clones, edits and reassigns
    // so the derived views (barLayout*, barLayoutEntries*) re-evaluate off a
    // single reference change. uids are session identity only — they are
    // never persisted (the minimal writer serializes entries without them),
    // so they only need to be unique within one bar, not stable across
    // restarts.

    function defaultBarConfigs() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.defaultBarConfigs();
    }

    // Normalizes a parsed [[bar.configs]] array. A lane missing from storage
    // reads as the DEFAULT lane; an explicitly empty lane stays empty (the
    // minimal writer omits default-equal lanes only). D4e lifts the
    // single-bar gate: every entry survives, ids dedupe (first wins,
    // id-less entries get a deterministic generated id), and singleton
    // widgets (island) claim at most once across the WHOLE array — the
    // first entry wins, later copies drop. The bar-level axes are flat keys
    // on the entry (everything except id/name/enabled/lanes), normalized
    // through the same clamp table the setters use.
    function normalizeBarConfigs(rawConfigs) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.normalizeBarConfigs(rawConfigs);
    }

    function normalizeBarAxes(raw) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.normalizeBarAxes(raw);
    }

    // barId scopes the session uid (widgetId@barId.zoneindex — unique
    // across every bar); sharedSingletons carries the cross-bar singleton
    // bucket (load passes one array down all entries so the first island
    // wins; a solo caller passes nothing and gets a fresh scope).
    function normalizeConfigLanes(rawLanes, sharedSingletons, barId, position) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.normalizeConfigLanes(rawLanes, sharedSingletons, barId, position);
    }

    // Lane entries may be plain widget-id strings, {id, enabled, ...overrides},
    function normalizeSingleEntry(raw, uidString, usedSingletons, scope, zone, isNested) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.normalizeSingleEntry(raw, uidString, usedSingletons, scope, zone, isNested);
    }

    function normalizeLaneEntries(rawLane, zone, usedSingletons, barScope) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.normalizeLaneEntries(rawLane, zone, usedSingletons, barScope);
    }

    // Minimal-write entry serialization: entries with no state beyond their
    // id collapse to plain strings; override keys equal to the widget
    // defaults drop. capsuleGroup entries serialize their members cleanly.
    function serializeBarEntry(entry) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.serializeBarEntry(entry);
    }

    // D4e minimal write, array-level. The override layer REPLACES the
    // declarative [[bar.configs]] array wholesale (LayerEngine deepMerge:
    // arrays replace), so any key or lane zone omitted from an emitted
    // entry falls back to the factory default on reload — the former
    // per-entry diff against the declarative baseline silently erased
    // declarative-only lanes and axes after the first GUI write. Two
    // baselines with distinct jobs:
    //   · omission — the whole configs key drops only when the declarative
    //     layer alone re-derives the exact truth (a fresh config writes
    //     nothing; a promote leaves overrides.toml empty);
    //   · emission — every entry serializes factory-diffed (axes keys,
    //     orientation-aware lane zones, name, enabled): factory-equal
    //     values re-load as the same factory value, so emission is
    //     lossless for any declarative ⊕ GUI state.
    function sparseBarConfigs() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.sparseBarConfigs();
    }

    function barConfigsEqual(left, right) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barConfigsEqual(left, right);
    }

    function barEntriesEqual(left, right) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barEntriesEqual(left, right);
    }

    // Factory-diffed entry emission (lossless under array replace; see
    // sparseBarConfigs). uids never persist; entries with no state beyond
    // their id collapse through serializeBarEntry.
    function sparseBarConfigEntry(truth, fallback) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.sparseBarConfigEntry(truth, fallback);
    }

    function barConfigById(id) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barConfigById(id);
    }

    // The settings-facing entry: the selected bar when its id still
    // resolves, the first entry otherwise. "" is "no selection yet"
    // (fresh boot, deleted selection) and reads as the first entry.
    function activeBarConfig() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.activeBarConfig();
    }

    function laneEntries(zone) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.laneEntries(zone);
    }

    function laneIds(zone) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.laneIds(zone);
    }

    // Enabled-only id view: what the bar actually instantiates. The Config
    // bridge serves this so vendor widgets asking "is X on this side" never
    // count a disabled entry.
    function barLayoutEnabledIds(zone) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barLayoutEnabledIds(zone);
    }

    // D4e: membership scan across EVERY entry (the island lives on exactly
    // one bar, whichever it is). Membership semantics as before — the
    // enabled chip flag is visibility, not arbitration.
    function anyBarUsesWidget(widgetId) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.anyBarUsesWidget(widgetId);
    }

    // D4e e5: locate the unique singleton island entry across barConfigs.
    function islandEntry() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.islandEntry();
    }

    function setIslandEntryOverride(key, value) {
        const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
        for (let c = 0; c < configs.length; c += 1) {
            const lanes = configs[c].lanes || {};
            for (const zone of ["left", "middle", "right"]) {
                const lane = lanes[zone];
                if (!Array.isArray(lane))
                    continue;
                for (let i = 0; i < lane.length; i += 1) {
                    if (lane[i].widgetId !== "island")
                        continue;
                    const uid = lane[i].uid;
                    const barId = configs[c].id;
                    return root.withBarConfig(barId, config => {
                        let changed = false;
                        ["left", "middle", "right"].forEach(z => {
                            config.lanes[z].forEach(entry => {
                                if (entry.uid !== uid)
                                    return;
                                const defaults = BarWidgetDefaults.DEFAULTS.island || {};
                                const next = Object.assign({}, entry.overrides);
                                if (value === undefined || value === null || value === defaults[key])
                                    delete next[key];
                                else
                                    next[key] = value;
                                if (JSON.stringify(next) !== JSON.stringify(entry.overrides)) {
                                    entry.overrides = next;
                                    changed = true;
                                }
                            });
                        });
                        return changed;
                    });
                }
            }
        }
        return false;
    }

    // QML Repeater marshals nested JS arrays in modelData into QVariantList
    // sequences where Array.isArray() is false; copy by index into a JS array.
    function capsuleMembers(entry) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.capsuleMembers(entry);
    }

    function barConfigsForLookup() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barConfigsForLookup();
    }

    function barConfigIdForUid(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barConfigIdForUid(uid);
    }

    function withBarConfigForUid(uid, mutator) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.withBarConfigForUid(uid, mutator);
    }

    function barEntryZone(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barEntryZone(uid);
    }

    // D4b: entry lookup by uid across top-level entries and capsuleGroup members.
    function barEntryByUid(uid, barId) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barEntryByUid(uid, barId);
    }

    function barEntryParentGroupUid(uid, barId) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barEntryParentGroupUid(uid, barId);
    }

    function canonicalZone(zone) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.canonicalZone(zone);
    }

    // Clone-edit-reassign helpers: mutator returns whether anything
    // changed; a change reassigns barConfigs (single notification) and
    // saves. withBarConfigs targets the settings-facing entry; withBarConfig
    // is the per-id core (mutator receives the entry AND the whole array —
    // cross-bar singleton guards need to see the siblings).
    function withBarConfigs(mutator) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.withBarConfigs(mutator);
    }

    function withBarConfig(barId, mutator) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.withBarConfig(barId, mutator);
    }

    // D4e: singleton widgets (island) exist at most once across EVERY bar.
    // The settings paths seed/reject against this scan. exceptZone names the
    // single lane being replaced (its entries re-normalize and may re-claim
    // their own singleton); omit it to scope the whole exceptConfig out
    // (setBarLayouts replaces all three lanes).
    function singletonIdsInUse(configs, exceptConfig, exceptZone) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.singletonIdsInUse(configs, exceptConfig, exceptZone);
    }

    function setBarLayouts(left, middle, right) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarLayouts(left, middle, right);
    }

    // Entry-level replacement (drag reorder): entries arrive verbatim from
    // the live views, so uids, enabled and overrides survive. Unknown ids
    // and duplicate singletons drop (singleton scope: every lane of every
    // bar except the one being replaced).
    function setBarLaneEntries(zone, entries) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarLaneEntries(zone, entries);
    }

    function forEachEntryRecursive(config, callback) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.forEachEntryRecursive(config, callback);
    }

    function setBarEntryEnabled(uid, enabled) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarEntryEnabled(uid, enabled);
    }

    // D4b write side of the injection protocol: an override equal to the
    // widget default removes itself, so the file only ever carries real
    // deviations. Applies cleanly to top-level entries, capsuleGroups, and members.
    function setBarEntryOverride(uid, key, value) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarEntryOverride(uid, key, value);
    }

    function moveBarComponent(componentId, targetZone, targetIndex) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.moveBarComponent(componentId, targetZone, targetIndex);
    }

    function removeBarComponent(componentId) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.removeBarComponent(componentId);
    }

    // ---- entry-granular mutations (the settings card's chip operations) ---

    function addBarEntry(zone, widgetId, index, targetGroupUid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.addBarEntry(zone, widgetId, index, targetGroupUid);
    }

    function addBarEntryToGroup(groupUid, widgetId, index) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.addBarEntryToGroup(groupUid, widgetId, index);
    }

    function moveBarEntry(uid, zone, index, targetGroupUid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.moveBarEntry(uid, zone, index, targetGroupUid);
    }

    function removeBarEntry(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.removeBarEntry(uid);
    }

    function toggleBarEntryEnabled(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.toggleBarEntryEnabled(uid);
    }

    // ---- Noctalia v5 reversible capsuleGroup lifecycle ------------------

    function createBarCapsuleGroup(zone, index, memberIdsOrUids) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.createBarCapsuleGroup(zone, index, memberIdsOrUids);
    }

    function groupBarEntriesInZone(zone, uids) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.groupBarEntriesInZone(zone, uids);
    }

    function groupEntryWithAdjacent(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.groupEntryWithAdjacent(uid);
    }

    function ungroupBarCapsuleGroup(groupUid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.ungroupBarCapsuleGroup(groupUid);
    }

    function ejectFromBarCapsuleGroup(uid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.ejectFromBarCapsuleGroup(uid);
    }

    function setBarCapsuleGroupStyle(groupUid, key, value) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarCapsuleGroupStyle(groupUid, key, value);
    }

    function resetBarCapsuleGroupStyle(groupUid) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.resetBarCapsuleGroupStyle(groupUid);
    }

    // ---- D4e multi-bar store APIs -----------------------------------------
    // addBarConfig appends a factory-default entry; the island stays with
    // its current owner (the shared singleton bucket drops it from the new
    // entry's default lanes). Returns the generated id. deleteBarConfig
    // refuses the factory entry and the last standing bar — the shell
    // always has exactly one bar minimum.

    function addBarConfig(name) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.addBarConfig(name);
    }

    function deleteBarConfig(barId) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.deleteBarConfig(barId);
    }

    function setBarEnabled(barId, enabled) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.setBarEnabled(barId, enabled);
    }

    function renameBarConfig(barId, name) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.renameBarConfig(barId, name);
    }

    // D4e: window rebuild signature (dux ShellCore _barLayoutStateJson
    // pattern). Only identity/routing changes rebuild windows — id,
    // enabled, position, screen list; horizontal entries sort before
    // vertical ones (stable exclusive-zone claim order), then by id.
    // Everything else (styles, lanes, widget axes) hot-updates through the
    // existing bindings.
    function barLayoutStateJson() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barLayoutStateJson();
    }

    // The drag layout only accepts widgets the bar actually renders. The set is
    // exactly BarComponentLoader's dispatch table, so ids the project has not
    // implemented are rejected rather than silently stored and ignored.

    function arraysEqual(first, second) {
        return Normalize.arraysEqual(first, second);
    }

    // Tray pin list: ids are opaque DBus names, so only blank/duplicate entries
    // are rejected here — validating against SystemTray.items would drop pins
    // for clients that are not running right now.
    // B9.7 screen filter: deduped non-empty monitor names. An empty array
    // means "every screen"; unknown names simply never match at the window
    // (Bar.qml falls back to all screens in that case).
    function normalizedScreenList(raw) {
        return Normalize.uniqueStrings(raw, false);
    }

    function normalizedTrayPinnedItems(raw) {
        return Normalize.uniqueStrings(raw, false);
    }

    function setBarTrayPinnedItems(value) {
        const next = root.normalizedTrayPinnedItems(value);
        if (root.arraysEqual(root.barTrayPinnedItems, next))
            return;
        root.barTrayPinnedItems = next;
        root.save();
    }

    function normalizedBlockedMediaPlayers(raw) {
        return Normalize.uniqueStrings(raw, true);
    }

    function setBarMediaBlockBrowsers(value) {
        const next = value === true;
        if (root.barMediaBlockBrowsers === next)
            return;
        root.barMediaBlockBrowsers = next;
        root.save();
    }

    function setBarMediaBlockedPlayers(value) {
        const next = root.normalizedBlockedMediaPlayers(value);
        if (root.arraysEqual(root.barMediaBlockedPlayers, next))
            return;
        root.barMediaBlockedPlayers = next;
        root.save();
    }

    // Orchestrated write for the three-lane bar layout. The UI calls this instead
    // of assigning the properties directly, so the schema change goes through the
    // settings backend and only persists when an array actually changed.
    // (D4c thickness/margin setters live with the bar-axis writers above.)
    function setKeyboardIndicators(patch) {
        const allowed = {
            "showPopup": "keyboardShowPopup",
            "popup.layout": "keyboardPopupLayout",
            "popup.caps": "keyboardPopupCaps",
            "popup.num": "keyboardPopupNum"
        };
        for (const key in patch) {
            if (Object.prototype.hasOwnProperty.call(allowed, key))
                root[allowed[key]] = !!patch[key];
        }
        root.save();
    }

    function setKeyboardShowPopup(value) {
        root.setKeyboardIndicators({
            "showPopup": value
        });
    }

    function setKeyboardPopupLayout(value) {
        root.setKeyboardIndicators({
            "popup.layout": value
        });
    }

    function setKeyboardPopupCaps(value) {
        root.setKeyboardIndicators({
            "popup.caps": value
        });
    }

    function setKeyboardPopupNum(value) {
        root.setKeyboardIndicators({
            "popup.num": value
        });
    }

    function setIslandHideDate(value) {
        setIslandEntryOverride("hideDate", !!value);
    }

    function setHorizontalClockFontSize(value, persist) {
        const next = root.normalizedBoundedInt(value, 22, 16, 28);
        if (root.horizontalClockFontSize === next) {
            if (persist !== false)
                root.save();

            return;
        }
        root.horizontalClockFontSize = next;
        if (persist !== false)
            root.save();
    }

    function setHorizontalClockAxis(axis, value, persist) {
        const name = String(axis || "");
        if (root.horizontalClockAxisDefaults[name] === undefined)
            return;

        const next = root.normalizedBoundedReal(value, root.horizontalClockAxisDefaults[name], root.horizontalClockAxisMinimums[name], root.horizontalClockAxisMaximums[name]);
        const current = root.horizontalClockAxes[name];
        if (current === next) {
            if (persist !== false)
                root.save();

            return;
        }
        const axes = root.cloneMap(root.horizontalClockAxes);
        axes[name] = next;
        root.horizontalClockAxes = root.normalizedHorizontalClockAxes(axes);
        if (persist !== false)
            root.save();
    }

    function setHorizontalClockDigitValue(id, field, value, persist) {
        const name = String(id || "");
        const propertyName = String(field || "");
        const fallback = root.horizontalClockDigitDefaults[name];
        if (!fallback || ["x", "y", "rotation"].indexOf(propertyName) === -1)
            return;

        const limits = propertyName === "x" ? [-8, 8] : propertyName === "y" ? [-6, 6] : [-12, 12];
        const current = root.horizontalClockDigit(name);
        const next = root.normalizedBoundedInt(value, fallback[propertyName], limits[0], limits[1]);
        if (current[propertyName] === next) {
            if (persist !== false)
                root.save();

            return;
        }
        const digits = root.normalizedHorizontalClockDigits(root.horizontalClockDigits);
        digits[name][propertyName] = next;
        root.horizontalClockDigits = digits;
        if (persist !== false)
            root.save();
    }

    function setHorizontalClockDigitColor(id, role, customColor, persist) {
        const name = String(id || "");
        const fallback = root.horizontalClockDigitDefaults[name];
        if (!fallback)
            return;

        const candidateRole = String(role || "");
        const normalizedColor = String(customColor || "").trim().toLowerCase();
        const customValid = /^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(normalizedColor);
        const validRole = ["primary", "inversePrimary"].indexOf(candidateRole) !== -1;
        const useCandidate = validRole || (candidateRole === "custom" && customValid);
        const nextRole = useCandidate ? candidateRole : fallback.colorRole;

        const digits = root.normalizedHorizontalClockDigits(root.horizontalClockDigits);
        digits[name].colorRole = nextRole;
        digits[name].customColor = customValid ? normalizedColor : "";
        root.horizontalClockDigits = digits;
        if (persist !== false)
            root.save();
    }

    function toJson() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.toJson();
    }

    // ---- D4a [bar] minimal write -----------------------------------------
    // The section only carries deviations from the defaults table; a fresh
    // config writes no [bar] keys, one toggle writes exactly one key.
    // barSectionDefaults() mirrors barSectionRaw()'s shape with the pristine
    // property defaults — the fresh-boot empty-diff probe pins that the two
    // never disagree.

    function barSectionJson() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barSectionJson();
    }

    function barSectionRaw() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barSectionRaw();
    }

    function barSectionDefaults() {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.barSectionDefaults();
    }

    // Recursive default-diff: equal values drop, objects recurse, arrays
    // compare by content. An object that diffs down to nothing becomes an
    // empty object (the toJson wrapper deletes an all-empty [bar]).
    function diffSparseSection(value, defaults) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.diffSparseSection(value, defaults);
    }

    function configSection(value) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.configSection(value);
    }

    function loadFromObject(parsed) {
        PersonalizationBar.bind(root, BarDefaults, BarWidgetDefaults, ConfigService, FontService, Paths, SidebarPolicy);
        return PersonalizationBar.loadFromObject(parsed);
    }

    signal paletteCommitFailed(string message)

    property var _pendingPaletteCommit: null
    property string paletteCommitError: ""

    function _completePaletteCommit() {
        const pending = root._pendingPaletteCommit;
        if (!pending)
            return;
        root._pendingPaletteCommit = null;
        paletteCommitTimer.stop();
        root.paletteCommitError = "";
        const scope = pending.scope;
        const source = pending.source;
        if (scope.target === "banner") {
            root.bannerSource = source;
        } else if (scope.monitor) {
            const propertyName = scope.target === "overview" ? "overviewMonitorWallpapers" : "monitorWallpapers";
            const next = root.cloneMap(root[propertyName]);
            next[scope.monitor] = source;
            root[propertyName] = next;
        } else {
            const propertyName = scope.target === "overview" ? "overviewWallpaperPath" : scope.field === "pathLight" ? "wallpaperPathLight" : scope.field === "pathDark" ? "wallpaperPathDark" : "wallpaperPath";
            root[propertyName] = source;
        }
        root.recentWallpaperColors = SessionState.pushRecentWallpaperColor(pending.seed);
    }

    function _failPaletteCommit(message) {
        if (!root._pendingPaletteCommit)
            return;
        root._pendingPaletteCommit = null;
        paletteCommitTimer.stop();
        root.paletteCommitError = String(message || I18n.tr("Could not save the wallpaper. Try again."));
        root.paletteCommitFailed(root.paletteCommitError);
    }

    function commitPalette(scope, source) {
        if (!scope || ["desktop", "overview", "banner"].indexOf(scope.target) < 0 || ["path", "pathLight", "pathDark"].indexOf(scope.field) < 0 || !root.storeReady || root.loading || ConfigService.degraded || root._pendingPaletteCommit !== null || !WallpaperSource.decode(source))
            return false;
        const candidate = JSON.parse(JSON.stringify(root.toJson()));
        const section = scope.target === "overview" ? candidate.wallpaper.overview : candidate.wallpaper;
        if (scope.target === "banner")
            section.bannerSource = source;
        else if (scope.monitor)
            section.monitorWallpapers[scope.monitor] = source;
        else
            section[scope.field] = source;
        root._pendingPaletteCommit = {
            scope: {
                target: scope.target,
                monitor: scope.monitor || "",
                field: scope.field || ""
            },
            source: source,
            seed: WallpaperSource.primary(source)
        };
        root.paletteCommitError = "";
        paletteCommitTimer.restart();
        ConfigService.updateSections(candidate);
        if (!ConfigService.saveNow()) {
            root._pendingPaletteCommit = null;
            paletteCommitTimer.stop();
            return false;
        }
        return true;
    }

    Timer {
        id: paletteCommitTimer
        interval: 4000
        repeat: false
        onTriggered: root._failPaletteCommit(I18n.tr("Could not save the wallpaper. Try again."))
    }

    function save() {
        PersonalizationLifecycle.bind(root, ConfigService);
        PersonalizationLifecycle.save();
    }

    function mergeDirty(target, baseline, pending) {
        return PersonalizationLifecycle.mergeDirty(target, baseline, pending);
    }

    function finishLoad() {
        PersonalizationLifecycle.bind(root, ConfigService);
        PersonalizationLifecycle.finishLoad();
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root.finishLoad();
        }
        function onSaved() {
            root._completePaletteCommit();
        }
        function onSaveFailed(message) {
            root._failPaletteCommit(message);
        }
    }

    Component.onCompleted: {
        root.baselineTree = root.toJson();
        if (ConfigService.storeReady)
            root.finishLoad();
    }
}
