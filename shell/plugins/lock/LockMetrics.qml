pragma Singleton
import QtQuick
import qs.commons

QtObject {
    id: root

    // Preserves the 16:9 Caelestia lock proportion tuned at 0.85 scale.
    readonly property real scale: 0.85

    readonly property real centerWidth: 600 * root.scale
    readonly property real columnGap: 40 * root.scale
    readonly property real cardGap: M3Tokens.spacing.large
    readonly property real outerPadding: M3Tokens.padding.large
    readonly property real cardRadius: M3Tokens.shape.extraLarge
    readonly property real cardRadiusSmall: M3Tokens.shape.largeIncreased
    readonly property real panelRadius: Math.round(root.cardRadius * 1.5)
    readonly property real authHeight: M3Tokens.size.controlM
    readonly property real timeFontSize: 112 * root.scale
    readonly property real timeSuffixFontSize: 75 * root.scale
    readonly property real dateFontSize: 37 * root.scale
    readonly property real iconPanelSize: 213 * root.scale
    readonly property real compactBreakpoint: 640
    readonly property real veryCompactBreakpoint: 540
    readonly property real forecastBreakpoint: 680
    readonly property real fetchExpandedBreakpoint: 700
    readonly property real resourceProgressPadding: 60 * root.scale
    readonly property real resourceProgressStroke: 9 * root.scale
    readonly property real resourceProgressGap: 9 * root.scale
    readonly property real resourceIconScale: 0.82
}
