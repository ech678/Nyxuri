.pragma library

.import "../PersonalizationNormalize.js" as Normalize

var root = null;
var BarDefaults = null;
var BarWidgetDefaults = null;
var ConfigService = null;
var FontService = null;
var Paths = null;
var SidebarPolicy = null;

function bind(host, barDefaults, barWidgetDefaults, configService, fontService, paths, sidebarPolicy) {
    root = host;
    BarDefaults = barDefaults;
    BarWidgetDefaults = barWidgetDefaults;
    ConfigService = configService;
    FontService = fontService;
    Paths = paths;
    SidebarPolicy = sidebarPolicy;
}

    function toJson() {
        const json = {
            "wallpaper": {
                "bannerSource": root.bannerSource,
                "folder": root.wallpaperFolder,
                "path": root.wallpaperPath,
                "pathLight": root.wallpaperPathLight,
                "pathDark": root.wallpaperPathDark,
                "perMode": root.perModeWallpaper,
                "perMonitor": root.perMonitorWallpaper,
                "monitorWallpapers": root.monitorWallpapers,
                "monitorFillModes": root.monitorWallpaperFillModes,
                "fillMode": root.wallpaperFillMode,
                "desktopBackend": root.desktopWallpaperBackend,
                "autoCycle": {
                    "enabled": root.autoCycleEnabled,
                    "mode": root.autoCycleMode,
                    "interval": root.autoCycleInterval,
                    "time": root.autoCycleTime
                },
                "transition": {
                    "type": root.wallpaperTransitionType,
                    "included": root.includedTransitions,
                    "durationMs": root.transitionDurationMs,
                    "easingMode": root.transitionEasingMode,
                    "bezierCurve": root.transitionBezierCurve
                },
                "overview": {
                    "enabled": root.overviewEnabled,
                    "useDesktopWallpaper": root.overviewUseDesktopWallpaper,
                    "path": root.overviewWallpaperPath,
                    "fillMode": root.overviewWallpaperFillMode,
                    "perMonitor": root.overviewPerMonitorWallpaper,
                    "monitorWallpapers": root.overviewMonitorWallpapers,
                    "monitorFillModes": root.overviewMonitorFillModes,
                    "transitionType": root.overviewTransitionType,
                    "blurRadius": root.overviewBlurRadius,
                    "dim": root.overviewDim,
                    "saturation": root.overviewSaturation,
                    "contrast": root.overviewContrast
                },
                "parallax": {
                    "verticalEnabled": root.parallaxVerticalEnabled,
                    "followWorkspaces": root.parallaxFollowWorkspaces,
                    "followSidebars": root.parallaxFollowSidebars,
                    "followTiledColumns": root.parallaxFollowTiledColumns,
                    "preferredScale": root.parallaxPreferredScale,
                    "tiledColumnSpan": root.parallaxTiledColumnSpan
                }
            },
            "theme": {
                "matugenScheme": root.matugenScheme,
                "matugenTemplates": root.normalizedMatugenTemplates(root.matugenTemplates),
                "mode": root.themeMode,
                "shellMode": root.shellMode,
                "pureBlackDark": root.pureBlackDark,
                "terminalColors": root.terminalColors,
                "lockScreenStyle": root.lockScreenStyle,
                "settingsPanelStyle": root.settingsPanelStyle,
                "lyricSource": root.lyricSource,
                "lyricOffsetMs": root.lyricOffsetMs,
                "lyricFontSize": root.lyricFontSize,
                "lyricAlbumArtTint": root.lyricAlbumArtTint,
                "lyricShowTranslation": root.lyricShowTranslation,
                "lyricSecondaryMode": root.lyricSecondaryMode,
                "islandShowLyrics": root.islandShowLyrics,
                "lyricMediaFaceEnabled": root.lyricMediaFaceEnabled,
                "cursorTheme": root.cursorTheme,
                "cursorSize": root.cursorSize,
                "cursorHideWhenTyping": root.cursorHideWhenTyping,
                "cursorHideAfterInactiveMs": root.cursorHideAfterInactiveMs,
                "iconTheme": root.iconTheme,
                "fonts": {
                    "ui": root.uiFontFamily,
                    "mono": root.monoFontFamily,
                    "numeric": root.numericFontFamily,
                    "expressive": root.expressiveFontFamily,
                    "renderType": root.fontRenderType,
                    "hinting": root.fontHinting,
                    "uiWeight": root.fontUiWeight
                }
            },
            "effects": {
                "shellMaterialMode": root.shellMaterialMode,
                "shellBackgroundOpacity": root.shellBackgroundOpacity,
                "shellContentTransparency": root.shellContentTransparency,
                "shellCornerRadiusScale": root.shellCornerRadiusScale,
                "shellDensityScale": root.shellDensityScale,
                "shellMotionScheme": root.shellMotionScheme,
                "shellReducedMotion": root.shellReducedMotion,
                "shellBlurEnabled": root.shellBlurEnabled,
                "shellBlurXray": root.shellBlurXray
            },
            "keyboardIndicators": {
                "showPopup": root.keyboardShowPopup,
                "popup": {
                    "layout": root.keyboardPopupLayout,
                    "caps": root.keyboardPopupCaps,
                    "num": root.keyboardPopupNum
                }
            },
            "island": {
                "horizontalClock": {
                    "fontSize": root.horizontalClockFontSize,
                    "axes": root.cloneMap(root.horizontalClockAxes),
                    "digits": root.horizontalClockDigits
                }
            },
            "bar": barSectionJson(),
            "sidebar": {
                "keepLoaded": root.keepSidebarsLoaded,
                "dashboardSide": root.dashboardSidebarSide,
                "quickSettingsSide": root.quickSettingsSidebarSide,
                "width": root.sidebarWidth,
                "framed": root.sidebarFramed,
                "dashboardWidth": root.dashboardSidebarWidth,
                "quickSettingsWidth": root.quickSettingsWidth,
                "quickSettingsHeightMode": root.quickSettingsHeightMode,
                "opacity": root.sidebarOpacity,
                "blurEnabled": root.sidebarBlurEnabled,
                "mediaCardCompact": root.sidebarMediaCardCompact,
                "collapseEmptyNotifications": root.collapseEmptyNotifications
            },
            "notifications": {
                "position": root.notificationPosition,
                "width": root.notificationWidth,
                "opacity": root.notificationOpacity,
                "blurEnabled": root.notificationBlurEnabled,
                "timeoutMs": root.notificationTimeoutMs
            },
            "clipboard": {
                "opacity": root.clipboardOpacity,
                "blurEnabled": root.clipboardBlurEnabled
            },
            "spotlight": {
                "opacity": root.spotlightOpacity,
                "blurEnabled": root.spotlightBlurEnabled,
                "gridColumns": root.spotlightGridColumns,
                "iconSize": root.spotlightIconSize
            },
            "hotCorners": root.normalizedHotCornerActions(root.hotCornerActions),
            "desktopCards": {
                "gridSnapEnabled": root.desktopCardGridSnapEnabled,
                "gridVisibleWhileDragging": root.desktopCardGridVisibleWhileDragging
            },
            "configVersion": ConfigService.schemaVersion
        };
        // Minimal write: an all-default [bar] disappears entirely instead of
        // serializing as a bare empty table header. The section still ships
        // as `{}` here (D4g fix): updateSections merges by key, so deleting
        // the key outright would let a stale previous section survive in
        // rawConfig and re-enter the file on the debounced write. The empty
        // object is dropped at the file boundary (ConfigService.saveNow).
        return json;
    }

    // ---- D4a [bar] minimal write -----------------------------------------
    // The section only carries deviations from the defaults table; a fresh
    // config writes no [bar] keys, one toggle writes exactly one key.
    // barSectionDefaults() mirrors barSectionRaw()'s shape with the pristine
    // property defaults — the fresh-boot empty-diff probe pins that the two
    // never disagree.
    function barSectionJson() {
        return diffSparseSection(barSectionRaw(), barSectionDefaults());
    }

    function barSectionRaw() {
        const sparseConfigs = root.sparseBarConfigs();
        const section = {
            // Tray shared state only: the per-instance tray axes ride the
            // lane entries (D4b). The bar-level axes (position, styles,
            // thickness, margins...) live on the configs entry (D4c).
            "tray": {
                "pinnedItems": root.barTrayPinnedItems.slice(),
                "invertPinnedItems": root.barTrayInvertPinnedItems
            },
            "media": {
                "blockBrowsers": root.barMediaBlockBrowsers,
                "blockedPlayers": root.barMediaBlockedPlayers.slice()
            }
        };
        if (sparseConfigs)
            section.configs = sparseConfigs;
        const quickToggles = ConfigService.getSection("bar.quickToggles", null);
        if (Array.isArray(quickToggles))
            section.quickToggles = quickToggles;
        return section;
    }

    function barSectionDefaults() {
        return {
            "tray": {
                "pinnedItems": [],
                "invertPinnedItems": true
            },
            "media": {
                "blockBrowsers": false,
                "blockedPlayers": []
            },
            "quickToggles": [
                {
                    "type": "network",
                    "size": 2
                },
                {
                    "type": "bluetooth",
                    "size": 2
                },
                {
                    "type": "caffeine",
                    "size": 1
                },
                {
                    "type": "mic",
                    "size": 1
                },
                {
                    "type": "audio",
                    "size": 2
                },
                {
                    "type": "theme",
                    "size": 2
                },
                {
                    "type": "dnd",
                    "size": 1
                },
                {
                    "type": "night",
                    "size": 2
                }
            ]
        };
    }

    // Recursive default-diff: equal values drop, objects recurse, arrays
    // compare by content. An object that diffs down to nothing becomes an
    // empty object (the toJson wrapper deletes an all-empty [bar]).
    function diffSparseSection(value, defaults) {
        if (value === null || typeof value !== "object" || Array.isArray(value))
            return JSON.stringify(value) === JSON.stringify(defaults) ? {} : value;
        const out = {};
        Object.keys(value).forEach(key => {
            const diffed = diffSparseSection(value[key], defaults && typeof defaults === "object" ? defaults[key] : undefined);
            if (diffed === null || diffed === undefined)
                return;
            if (typeof diffed === "object" && !Array.isArray(diffed) && Object.keys(diffed).length === 0)
                return;
            out[key] = diffed;
        });
        return out;
    }

    function configSection(value) {
        return value && typeof value === "object" && !Array.isArray(value) ? value : {};
    }

    function loadFromObject(parsed) {
        const source = configSection(parsed);
        const wallpaper = configSection(source.wallpaper);
        const theme = configSection(source.theme);
        const effects = configSection(source.effects);
        const island = configSection(source.island);
        const keyboard = configSection(source.keyboardIndicators);
        const keyboardPopup = configSection(keyboard.popup);
        const bar = configSection(source.bar);
        const tray = configSection(bar.tray);
        const media = configSection(bar.media);
        const sidebar = configSection(source.sidebar);
        const desktopCards = configSection(source.desktopCards);
        const transition = configSection(wallpaper.transition);
        const overview = configSection(wallpaper.overview);
        const parallax = configSection(wallpaper.parallax);
        const autoCycle = configSection(wallpaper.autoCycle);
        const fonts = configSection(theme.fonts);
        const horizontalClock = configSection(island.horizontalClock);
        root.bannerSource = typeof wallpaper.bannerSource === "string" ? wallpaper.bannerSource : "";
        root.wallpaperFolder = typeof wallpaper.folder === "string" && wallpaper.folder !== "" ? wallpaper.folder : root.defaultWallpaperFolder;
        const wallpaperPath = typeof wallpaper.path === "string" ? wallpaper.path : "";
        root.wallpaperPath = wallpaperPath === Paths.currentWallpaper ? "" : wallpaperPath;
        root.wallpaperPathLight = typeof wallpaper.pathLight === "string" ? wallpaper.pathLight : "";
        root.wallpaperPathDark = typeof wallpaper.pathDark === "string" ? wallpaper.pathDark : "";
        root.perModeWallpaper = !!wallpaper.perMode;
        root.perMonitorWallpaper = !!wallpaper.perMonitor;
        root.monitorWallpapers = Normalize.normalizedStringMap(wallpaper.monitorWallpapers);
        root.monitorWallpaperFillModes = Normalize.normalizedFillModeMap(wallpaper.monitorFillModes, root.desktopFillModes);
        root.wallpaperFillMode = Normalize.normalizedOption(root.desktopFillModes, wallpaper.fillMode, "Fill");
        root.desktopWallpaperBackend = "quickshell";
        root.autoCycleEnabled = !!autoCycle.enabled;
        root.autoCycleMode = autoCycle.mode === "time" ? "time" : "interval";
        root.autoCycleInterval = root.normalizedBoundedInt(autoCycle.interval, 300, 5, 1440);
        const validTime = /^([0-1][0-9]|2[0-3]):[0-5][0-9]$/.test(autoCycle.time || "");
        root.autoCycleTime = validTime ? autoCycle.time : "06:00";

        root.wallpaperTransitionType = Normalize.normalizedTransition(root.transitionTypes, transition.type || "fade");
        root.includedTransitions = Normalize.normalizedIncluded(root.baseTransitions, transition.included);
        root.transitionDurationMs = Normalize.normalizedDurationMs(transition.durationMs, 1000);
        root.transitionEasingMode = Normalize.normalizedEasingMode(root.transitionEasingModes, transition.easingMode || "sine");
        root.transitionBezierCurve = Normalize.normalizedBezier(transition.bezierCurve);
        root.overviewEnabled = overview.enabled === undefined ? false : !!overview.enabled;
        root.overviewUseDesktopWallpaper = overview.useDesktopWallpaper === undefined ? true : !!overview.useDesktopWallpaper;
        root.overviewWallpaperPath = typeof overview.path === "string" ? overview.path : "";
        root.overviewWallpaperFillMode = Normalize.normalizedOption(root.fillModes, overview.fillMode, "Fill");
        root.overviewPerMonitorWallpaper = !!overview.perMonitor;
        root.overviewMonitorWallpapers = Normalize.normalizedStringMap(overview.monitorWallpapers);
        root.overviewMonitorFillModes = Normalize.normalizedFillModeMap(overview.monitorFillModes, root.fillModes);
        root.overviewTransitionType = Normalize.normalizedTransition(root.transitionTypes, overview.transitionType || "fade");
        root.overviewBlurRadius = Normalize.normalizedBoundedReal(overview.blurRadius, 0, 0, 100);
        root.overviewDim = Normalize.normalizedBoundedReal(overview.dim, 0, 0, 1);
        root.overviewSaturation = Normalize.normalizedBoundedReal(overview.saturation, 1, 0, 2);
        root.overviewContrast = Normalize.normalizedBoundedReal(overview.contrast, 1, 0.5, 2);
        root.parallaxVerticalEnabled = !!parallax.verticalEnabled;
        root.parallaxFollowWorkspaces = parallax.followWorkspaces === undefined ? true : !!parallax.followWorkspaces;
        root.parallaxFollowSidebars = !!parallax.followSidebars;
        root.parallaxFollowTiledColumns = !!parallax.followTiledColumns;
        root.parallaxPreferredScale = Normalize.normalizedBoundedReal(parallax.preferredScale, 1.1, 1, 1.35);
        root.parallaxTiledColumnSpan = Normalize.normalizedBoundedInt(parallax.tiledColumnSpan, 6, 2, 12);
        root.matugenScheme = Normalize.normalizedOption(root.matugenSchemes, theme.matugenScheme, "scheme-content");
        root.matugenTemplates = Normalize.normalizedMatugenTemplates(theme.matugenTemplates);
        root.lockScreenStyle = Normalize.normalizedOption(root.lockScreenStyles, theme.lockScreenStyle, "default");
        root.settingsPanelStyle = Normalize.normalizedOption(root.settingsPanelStyles, theme.settingsPanelStyle, "default");
        root.lyricSource = Normalize.normalizedOption(root.lyricSources, theme.lyricSource, "kugou");
        root.lyricOffsetMs = Normalize.normalizedBoundedInt(theme.lyricOffsetMs, 0, root.lyricOffsetMinMs, root.lyricOffsetMaxMs);
        root.lyricFontSize = Normalize.normalizedBoundedInt(theme.lyricFontSize, 26, root.lyricFontSizeMin, root.lyricFontSizeMax);
        root.lyricAlbumArtTint = theme.lyricAlbumArtTint === true;
        // Absent in older configs; default to on rather than mirroring the
        // `=== true` pattern used above, which would read a missing key as off.
        root.lyricShowTranslation = theme.lyricShowTranslation !== false;
        root.lyricSecondaryMode = Normalize.normalizedOption(root.lyricSecondaryModes, theme.lyricSecondaryMode, "auto");
        root.islandShowLyrics = theme.islandShowLyrics !== false;
        root.lyricMediaFaceEnabled = theme.lyricMediaFaceEnabled === true;
        root.themeMode = theme.mode === "light" ? "light" : "dark";
        root.shellMode = (theme.shellMode === "dark" || theme.shellMode === "light") ? theme.shellMode : "follow";
        root.pureBlackDark = theme.pureBlackDark === true;
        root.terminalColors = theme.terminalColors === "standard" ? "standard" : "harmonized";
        root.cursorTheme = root.normalizedCursorTheme(theme.cursorTheme);
        root.cursorSize = root.normalizedBoundedInt(theme.cursorSize, 24, 12, 128);
        root.cursorHideWhenTyping = typeof theme.cursorHideWhenTyping === "boolean" ? theme.cursorHideWhenTyping : false;
        root.cursorHideAfterInactiveMs = root.normalizedBoundedInt(theme.cursorHideAfterInactiveMs, 0, 0, 5000);
        root.iconTheme = typeof theme.iconTheme === "string" ? theme.iconTheme : "";
        FontService.setConfiguredFamilies(fonts.ui, fonts.mono, fonts.numeric, fonts.expressive);
        FontService.setConfiguredRenderOptions(fonts.renderType, fonts.hinting, fonts.uiWeight);
        root.shellMaterialMode = (effects.shellMaterialMode === "solid" || effects.shellMaterialMode === "glass") ? effects.shellMaterialMode : "frost";
        root.shellBackgroundOpacity = (effects.shellBackgroundOpacity === undefined || Number(effects.shellBackgroundOpacity) < 0)
            ? -1
            : Normalize.normalizedBoundedReal(effects.shellBackgroundOpacity, 1, 0, 1);
        root.shellContentTransparency = Normalize.normalizedBoundedReal(effects.shellContentTransparency, 0.9, 0, 0.95);
        root.shellCornerRadiusScale = Normalize.normalizedBoundedReal(effects.shellCornerRadiusScale, 1.0, 0.0, 2.0);
        root.shellDensityScale = Normalize.normalizedBoundedReal(effects.shellDensityScale, 1.0, 0.75, 1.25);
        root.shellMotionScheme = effects.shellMotionScheme === "standard" ? "standard" : "expressive";
        root.shellReducedMotion = effects.shellReducedMotion === true;
        root.shellBlurEnabled = typeof effects.shellBlurEnabled === "boolean" ? effects.shellBlurEnabled : true;
        root.shellBlurXray = typeof effects.shellBlurXray === "boolean" ? effects.shellBlurXray : true;
        root.sidebarWidth = root.normalizedBoundedInt(sidebar.width, 420, 320, 640);
        const legacyWidth = sidebar.width !== undefined && Number(sidebar.width) !== 420 ? Number(sidebar.width) : NaN;
        root.sidebarFramed = sidebar.framed !== false;
        root.dashboardSidebarWidth = sidebar.dashboardWidth !== undefined
            ? root.normalizedBoundedInt(sidebar.dashboardWidth, 420, 340, 560)
            : (isFinite(legacyWidth) ? root.normalizedBoundedInt(legacyWidth, 420, 340, 560) : 420);
        root.quickSettingsWidth = sidebar.quickSettingsWidth !== undefined
            ? root.normalizedBoundedInt(sidebar.quickSettingsWidth, 440, 340, 560)
            : 440;
        root.quickSettingsHeightMode = sidebar.quickSettingsHeightMode === "full" ? "full" : "auto";
        root.sidebarOpacity = (sidebar.opacity === undefined || Number(sidebar.opacity) < 0) ? -1 : Normalize.normalizedBoundedReal(sidebar.opacity, 1, 0, 1);
        root.sidebarBlurEnabled = sidebar.blurEnabled !== false;
        root.sidebarMediaCardCompact = sidebar.mediaCardCompact === true;
        root.collapseEmptyNotifications = sidebar.collapseEmptyNotifications === true;
        const notif = configSection(source.notifications);
        const validNotifPos = ["top-right", "top-left", "top-center", "bottom-right", "bottom-left", "bottom-center"];
        const notifPosition = typeof notif.position === "string" ? notif.position : "";
        root.notificationPosition = validNotifPos.indexOf(notifPosition) !== -1 ? notifPosition : "top-right";
        root.notificationWidth = root.normalizedBoundedInt(notif.width, 380, 280, 560);
        root.notificationOpacity = (notif.opacity === undefined || Number(notif.opacity) < 0) ? -1 : Normalize.normalizedBoundedReal(notif.opacity, 1, 0, 1);
        root.notificationBlurEnabled = notif.blurEnabled !== false;
        root.notificationTimeoutMs = root.normalizedBoundedInt(notif.timeoutMs, 5000, 1000, 30000);
        const clip = configSection(source.clipboard);
        root.clipboardOpacity = (clip.opacity === undefined || Number(clip.opacity) < 0) ? -1 : Normalize.normalizedBoundedReal(clip.opacity, 1, 0, 1);
        root.clipboardBlurEnabled = clip.blurEnabled !== false;
        const spot = configSection(source.spotlight);
        root.spotlightOpacity = (spot.opacity === undefined || Number(spot.opacity) < 0) ? -1 : Normalize.normalizedBoundedReal(spot.opacity, 1, 0, 1);
        root.spotlightBlurEnabled = spot.blurEnabled !== false;
        root.spotlightGridColumns = root.normalizedBoundedInt(spot.gridColumns, 5, 3, 8);
        root.spotlightIconSize = root.normalizedBoundedInt(spot.iconSize, 56, 36, 96);
        // D4e e5: island appearance axes live on the singleton "island" lane
        root.keyboardShowPopup = typeof keyboard.showPopup === "boolean" ? keyboard.showPopup : true;
        root.keyboardPopupLayout = typeof keyboardPopup.layout === "boolean" ? keyboardPopup.layout : true;
        root.keyboardPopupCaps = typeof keyboardPopup.caps === "boolean" ? keyboardPopup.caps : true;
        root.keyboardPopupNum = typeof keyboardPopup.num === "boolean" ? keyboardPopup.num : true;
        root.horizontalClockFontSize = root.normalizedBoundedInt(horizontalClock.fontSize, 22, 16, 28);
        root.horizontalClockAxes = root.normalizedHorizontalClockAxes(horizontalClock.axes);
        root.horizontalClockDigits = root.normalizedHorizontalClockDigits(horizontalClock.digits);
        root.barTrayPinnedItems = root.normalizedTrayPinnedItems(tray.pinnedItems);
        // Absent keys must keep the shipped default (pin new items by
        // default); `=== true` would read a fresh config as "do not pin".
        root.barTrayInvertPinnedItems = typeof tray.invertPinnedItems === "boolean" ? tray.invertPinnedItems : true;
        root.barMediaBlockBrowsers = typeof media.blockBrowsers === "boolean" ? media.blockBrowsers : false;
        root.barMediaBlockedPlayers = root.normalizedBlockedMediaPlayers(media.blockedPlayers);
        // D4a truth: lanes live in [[bar.configs]] entries. A lane missing
        // from storage reads as the default lane; an explicitly empty lane
        // stays empty.
        root.barConfigs = root.normalizeBarConfigs(bar.configs);
        root.keepSidebarsLoaded = sidebar.keepLoaded === undefined ? false : !!sidebar.keepLoaded;
        root.sidebarPositions = SidebarPolicy.restoredPositions(sidebar);
        root.hotCornerActions = root.normalizedHotCornerActions(source.hotCorners);
        root.desktopCardGridSnapEnabled = desktopCards.gridSnapEnabled === undefined ? true : !!desktopCards.gridSnapEnabled;
        root.desktopCardGridVisibleWhileDragging = desktopCards.gridVisibleWhileDragging === undefined ? true : !!desktopCards.gridVisibleWhileDragging;
    }
