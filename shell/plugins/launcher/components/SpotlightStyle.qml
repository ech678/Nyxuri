pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services

QtObject {
    readonly property real effectiveOpacity: PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity
    readonly property color surfaceColor: Qt.alpha(M3Tokens.color.m3surface, effectiveOpacity)
    readonly property color panelColor: Qt.alpha(M3Tokens.color.m3surface, effectiveOpacity)
    readonly property color cardSurfaceColor: M3Tokens.color.m3surfaceContainerLow
    readonly property color selectedColor: M3Tokens.color.m3secondaryContainer
    readonly property color selectedContentColor: M3Tokens.color.m3onSecondaryContainer
    readonly property color hoverColor: Qt.alpha(M3Tokens.color.m3surfaceContainerHighest, Math.max(0.30, PersonalizationConfig.shellBackgroundOpacity))
    readonly property color shadowColor: Qt.alpha(M3Tokens.color.m3shadow, Appearance.m3colors.darkmode ? 0.34 : 0.20)

    readonly property int canvasWidth: 1100
    readonly property int searchWidth: 760
    readonly property int compactSideReserve: 340
    readonly property int searchHeight: M3Tokens.size.controlM
    readonly property int searchHorizontalPadding: M3Tokens.padding.large
    readonly property int searchIconSize: M3Tokens.size.iconM
    readonly property int modeButtonCount: 3
    readonly property int modeButtonDiameter: searchHeight
    readonly property int modeButtonGap: M3Tokens.spacing.small
    readonly property int modeRailReservedWidth: modeButtonCount * (modeButtonDiameter + modeButtonGap)
    readonly property int minimumExpandedSearchWidth: searchHeight * 3
    readonly property int effectBleed: 18
    readonly property int resultGap: M3Tokens.spacing.extraLarge
    readonly property int resultTopOffset: Math.max(0, resultGap - effectBleed)
    readonly property int resultRadius: M3Tokens.shape.extraLarge
    readonly property int resultPadding: M3Tokens.padding.medium
    readonly property int resultMaxHeight: 440
    readonly property int resultRowHeight: M3Tokens.size.controlM
    readonly property int resultRowSpacing: M3Tokens.spacing.small
    readonly property int resultIconSize: M3Tokens.dp(40)
    readonly property int resultScrollDuration: 240
    readonly property int searchAppCellWidth: 108
    readonly property int searchAppRowHeight: 92
    readonly property int searchWallpaperCellWidth: 164
    readonly property int searchListRowHeight: M3Tokens.size.controlM
    readonly property int searchHeaderHeight: M3Tokens.size.controlXS
    readonly property int appGridPanelWidth: 920
    readonly property int appGridMaxHeight: 560
    readonly property int appGridCellWidth: 148
    readonly property int appGridCellHeight: 134
    readonly property int appGridGap: M3Tokens.spacing.small
    readonly property int appGridIconSize: PersonalizationConfig.spotlightIconSize
    readonly property int appGridLabelHeight: 40
    readonly property real appGridHoverScale: 1.18
    readonly property real appGridPressedScale: 0.94
    // Wayland blur regions have a hard, integer edge. Keep that edge beneath
    // the antialiased translucent surface so X-Ray wallpaper-only blur cannot
    // expose a stair-stepped boundary.
    readonly property int blurEdgeInset: 2
    readonly property int wallpaperPanelWidth: 1240
    readonly property int wallpaperGridHeight: 600
    readonly property int wallpaperPanelPadding: M3Tokens.padding.medium
    readonly property int wallpaperMaxColumns: 5
    readonly property int wallpaperMinPreviewWidth: 210
    readonly property int wallpaperGridGap: M3Tokens.spacing.large
    readonly property real wallpaperPreviewAspectRatio: 16 / 9
    readonly property int wallpaperLabelGap: M3Tokens.spacing.small
    readonly property int wallpaperLabelHeight: 28
    readonly property real wallpaperHoverScale: 1.045
    readonly property int wallpaperHoverDuration: 200
    readonly property real wallpaperHoverOverlayOpacity: 0.08
    readonly property real wallpaperPressedOverlayOpacity: 0.14
    readonly property int wallpaperCurrentMarkSize: M3Tokens.dp(28)
    readonly property int windowHorizontalMargin: M3Tokens.padding.extraLargeIncreased
    readonly property int windowBottomMargin: M3Tokens.dp(40)
    readonly property int emptyHeight: M3Tokens.dp(152)
    readonly property int enginePillHeight: M3Tokens.size.controlXS
    readonly property int windowOpenDuration: 210
    readonly property int windowCloseDuration: 175
    readonly property int railDuration: 620
    readonly property int webDuration: 340
    readonly property int panelDuration: M3Motion.spatialSpec(M3Motion.normal).duration
    readonly property real initialScale: 0.96
    readonly property real initialYOffset: -8
    readonly property real railWidthContraction: modeRailReservedWidth
    readonly property real shadowBlur: 0.72
    readonly property real shadowVerticalOffset: 7
    readonly property var windowEnterCurve: M3Motion.spatialSpec(M3Motion.normal).bezierCurve
    readonly property var windowExitCurve: M3Motion.exitSpatial.bezierCurve
    readonly property var panelCurve: M3Motion.spatialSpec(M3Motion.normal).bezierCurve
    readonly property var effectsCurve: M3Motion.effectsSpec(M3Motion.normal).bezierCurve
    readonly property var wallpaperHoverCurve: M3Motion.spatialSpec(M3Motion.normal, "standard").bezierCurve
    readonly property var webCurve: M3Motion.spatialSpec(M3Motion.normal, "standard").bezierCurve

    function clamp(value, lower, upper) {
        return Math.max(lower, Math.min(upper, value));
    }

    function smoothstep(value) {
        const clamped = clamp(value, 0, 1);
        return clamped * clamped * (3 - 2 * clamped);
    }

    function wallpaperColumnsForWidth(gridWidth) {
        const width = Math.max(0, Number(gridWidth) || 0);
        const pitch = wallpaperMinPreviewWidth + wallpaperGridGap;
        return Math.max(1, Math.min(wallpaperMaxColumns, Math.floor((width + wallpaperGridGap) / pitch)));
    }
}
