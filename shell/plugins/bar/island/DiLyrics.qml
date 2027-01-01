import QtQuick
import QtQuick.Layouts
import qs.services
import qs.services.media
import qs.commons
import qs.ui
import qs.commons.i18n
import "../common"
import qs.ui.m3 as M3
import qs.ui.m3 as M3
import qs.ui.containers

// Refactored Dynamic Island lyrics orchestrator (mature Inline / Stacked design):
//   - Zero offscreen OpacityMask around text (pixel-crisp integer alignment)
//   - Balanced pagination + active-page width tracking (no empty trailing voids)
//   - Contrast-safe CoverScheme palette extraction when album art tinting is on
//   - Concentric circular artwork disc + signal-gated micro-spectrum
Item {
    id: diLyricsRoot

    required property Item di
    anchors.fill: parent

    readonly property var barAxes: di && di.barAxes ? di.barAxes : PersonalizationConfig.barAxes
    readonly property bool islandTransparent: !!(di && di.styleContext && di.styleContext.islandTransparent)
    readonly property bool showMediaArt: di && typeof di.option === "function" ? di.option("showMediaArt") !== false : true
    readonly property bool showClockChip: !di.vertical && di && typeof di.option === "function" && di.option("lyricsKeepClock") === true
    readonly property bool karaokeEnabled: di && typeof di.option === "function" ? di.option("lyricsKaraoke") !== false : true
    readonly property bool spectrumEnabled: !di.vertical && (di && typeof di.option === "function" ? di.option("lyricsVisualizer") !== false : true)
    readonly property string layoutMode: di && typeof di.option === "function" ? String(di.option("lyricsLayout") || "inline") : "inline"
    readonly property bool isInlineLayout: diLyricsRoot.layoutMode !== "stacked"
    readonly property bool isFixedWidth: di && di.lyricsWidthMode === "fixed"
    readonly property real maxWidthBudget: di && di.lyricsMaxWidth ? Number(di.lyricsMaxWidth) : 380

    readonly property var activePlayer: di ? di.activePlayer : null
    readonly property string artUrl: String(di.activePlayer?.trackArtUrl ?? "")
    readonly property string trackTitle: String(di.activePlayer?.trackTitle ?? "")
    readonly property string trackArtist: String(di.activePlayer?.trackArtist ?? "")
    readonly property bool isPlaying: !!(di.activePlayer && di.activePlayer.isPlaying)

    function syncMediaPalette(): void {
        if (!PersonalizationConfig.lyricAlbumArtTint || diLyricsRoot.artUrl.length === 0)
            return;
        MediaPalette.extract(diLyricsRoot.artUrl, Appearance.colors.colPrimary);
    }

    onArtUrlChanged: syncMediaPalette()
    Component.onCompleted: {
        syncMediaPalette();
        diLyricsRoot.reportWidths();
        primaryLine.syncPosition(LyricsService.currentPositionMs());
    }

    Connections {
        target: PersonalizationConfig
        function onLyricAlbumArtTintChanged() {
            diLyricsRoot.syncMediaPalette();
        }
    }

    CoverScheme {
        id: coverScheme
        color: MediaPalette.primary
    }

    readonly property color resolvedSurfaceBg: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, diLyricsRoot.barAxes)
    readonly property bool useArtTint: PersonalizationConfig.lyricAlbumArtTint && diLyricsRoot.artUrl.length > 0 && MediaPalette.primary.a > 0
    readonly property color lyricColor: diLyricsRoot.useArtTint ? ColorUtils.ensureReadable(coverScheme.colPrimary, diLyricsRoot.resolvedSurfaceBg, 4.5) : Appearance.colors.colOnLayer0
    readonly property color lyricSecondaryColor: ColorUtils.applyAlpha(diLyricsRoot.lyricColor, 0.58)
    readonly property color lyricDimColor: ColorUtils.applyAlpha(diLyricsRoot.lyricColor, 0.42)
    readonly property color accentColor: diLyricsRoot.useArtTint ? ColorUtils.ensureReadable(coverScheme.colPrimary, diLyricsRoot.resolvedSurfaceBg, 3.2) : Appearance.colors.colPrimary

    readonly property bool inTransitionOrBreak: LyricsService.loading || LyricsService.isInstrumental || (LyricsService.activeText.length === 0 && diLyricsRoot.trackTitle.length > 0)
    readonly property string trackHeaderText: diLyricsRoot.trackTitle.length > 0 ? (diLyricsRoot.trackTitle + (diLyricsRoot.trackArtist.length > 0 ? " — " + diLyricsRoot.trackArtist : "")) : ""
    readonly property string mainLyricText: {
        if (LyricsService.loading && diLyricsRoot.trackHeaderText.length > 0)
            return diLyricsRoot.trackHeaderText;
        if (LyricsService.isInstrumental && diLyricsRoot.trackHeaderText.length > 0)
            return diLyricsRoot.trackHeaderText;
        if (LyricsService.activeText.length > 0)
            return LyricsService.activeText;
        return diLyricsRoot.trackHeaderText.length > 0 ? diLyricsRoot.trackHeaderText : LyricsService.displayText;
    }

    readonly property string resolvedSecondaryText: {
        if (diLyricsRoot.inTransitionOrBreak || !PersonalizationConfig.lyricShowTranslation)
            return "";
        const fallbackTrans = LyricsService.activeTranslation;
        const chosen = LyricsService.activeSecondaryText.length > 0 ? LyricsService.activeSecondaryText : fallbackTrans;
        return chosen.trim() !== diLyricsRoot.mainLyricText.trim() ? chosen : "";
    }
    readonly property bool secondaryVisible: diLyricsRoot.resolvedSecondaryText.length > 0

    // Crisp integer type scale anchored to NexusStyle tokens.
    readonly property real fontScaleFactor: Math.max(0.85, Math.min(1.25, Number(PersonalizationConfig.lyricFontSize) / 26.0)) * BarScale.fontFor(di.widgetBar)
    readonly property int mainFontPixelSize: diLyricsRoot.isInlineLayout ? Math.round(M3Tokens.type.baseline.bodyMedium.size * 0.93 * diLyricsRoot.fontScaleFactor) : (diLyricsRoot.secondaryVisible ? Math.round(M3Tokens.type.baseline.bodySmall.size * diLyricsRoot.fontScaleFactor) : Math.round(M3Tokens.type.baseline.bodyMedium.size * 0.93 * diLyricsRoot.fontScaleFactor))
    readonly property int subFontPixelSize: Math.max(M3Tokens.type.baseline.labelSmall.size, Math.round(M3Tokens.type.baseline.labelSmall.size * diLyricsRoot.fontScaleFactor))
    readonly property string lyricFontFamily: BarScale.fontFamilyFor(di.widgetBar, di.widgetEntry)
    readonly property int lyricFontWeight: BarScale.fontWeightFor(di.widgetBar, di.widgetEntry, Font.Medium)
    readonly property int subFontWeight: BarScale.fontWeightFor(di.widgetBar, di.widgetEntry, Font.Normal)

    readonly property int artSize: Math.max(18, Math.round(di.pillHeight - 4))
    readonly property int artLeadMargin: Math.round((di.pillHeight - diLyricsRoot.artSize) / 2)

    Connections {
        target: LyricsService
        function onActiveIndexChanged() {
            primaryLine.syncPosition(LyricsService.currentPositionMs());
        }
        function onLinesChanged() {
            primaryLine.syncPosition(LyricsService.currentPositionMs());
        }
        function onPositionResynced(posMs) {
            primaryLine.syncPosition(posMs);
        }
    }

    Connections {
        target: (diLyricsRoot.activePlayer instanceof QtObject) ? diLyricsRoot.activePlayer : null
        ignoreUnknownSignals: true
        function onIsPlayingChanged() {
            primaryLine.syncPosition(LyricsService.currentPositionMs());
        }
    }

    Rectangle {
        id: lyricsShell
        anchors.fill: parent
        radius: Math.min(width, height) / 2
        color: (diLyricsRoot.useArtTint && !diLyricsRoot.islandTransparent) ? ColorUtils.applyAlpha(coverScheme.colPrimaryContainer, 0.16) : "transparent"

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        M3.StateLayer {
            anchors.fill: parent
            radius: lyricsShell.radius
            hovered: pillHover.hovered
            color: diLyricsRoot.lyricColor
        }

        HoverHandler {
            id: pillHover
        }

        PopupToolTip {
            extraVisibleCondition: pillHover.hovered
            text: {
                const parts = [];
                if (diLyricsRoot.trackHeaderText.length > 0)
                    parts.push(diLyricsRoot.trackHeaderText);
                if (diLyricsRoot.mainLyricText.length > 0 && diLyricsRoot.mainLyricText !== diLyricsRoot.trackHeaderText)
                    parts.push(diLyricsRoot.mainLyricText);
                if (diLyricsRoot.resolvedSecondaryText.length > 0)
                    parts.push(diLyricsRoot.resolvedSecondaryText);
                return parts.join("\n");
            }
        }

        // ── Vertical rail lyrics layout ─────────────────────────────────────────
        Loader {
            anchors.fill: parent
            active: di.vertical
            visible: di.vertical
            sourceComponent: verticalLyricsComponent
        }

        Component {
            id: verticalLyricsComponent

            DiLyricsVertical {
                anchors.fill: parent
                di: diLyricsRoot.di
                lyricText: diLyricsRoot.mainLyricText
                artUrl: diLyricsRoot.artUrl
                showMediaArt: diLyricsRoot.showMediaArt
                isPlaying: diLyricsRoot.isPlaying
                lyricColor: diLyricsRoot.lyricColor
                accentColor: diLyricsRoot.accentColor
            }
        }

        // ── Horizontal capsule lyrics layout ────────────────────────────────────
        Item {
            id: horizontalFace
            anchors.fill: parent
            visible: !di.vertical

            DiLyricsArt {
                id: artDisc
                visible: diLyricsRoot.showMediaArt
                mediaVisible: diLyricsRoot.showMediaArt
                x: diLyricsRoot.artLeadMargin
                y: Math.round((parent.height - height) / 2)
                width: diLyricsRoot.artSize
                height: diLyricsRoot.artSize
                artUrl: diLyricsRoot.artUrl
                isPlaying: diLyricsRoot.isPlaying
                fallbackBgColor: Appearance.colors.colLayer1
                fallbackFgColor: Appearance.colors.colOnLayer1
                onClicked: {
                    if (diLyricsRoot.activePlayer && typeof diLyricsRoot.activePlayer.togglePlaying === "function")
                        diLyricsRoot.activePlayer.togglePlaying();
                }
            }

            readonly property int leadExtent: diLyricsRoot.showMediaArt ? (diLyricsRoot.artLeadMargin + diLyricsRoot.artSize + 8) : 12
            readonly property int trailEdgeGap: trailingCluster.visibleWidth > 0 ? 8 : 12
            readonly property int trailExtent: trailingCluster.visibleWidth > 0 ? (8 + trailingCluster.visibleWidth + trailingCluster.rightInset) : 12
            readonly property int maxClusterBudget: Math.max(80, Math.round(diLyricsRoot.maxWidthBudget - leadExtent - trailExtent))

            Item {
                id: textCluster
                readonly property int slotLeft: horizontalFace.leadExtent
                readonly property int slotRight: parent.width - horizontalFace.trailExtent
                readonly property int slotWidth: Math.max(48, slotRight - slotLeft)

                readonly property int stackedFixedSubH: diLyricsRoot.subFontPixelSize + 1
                readonly property int stackedFixedMainH: diLyricsRoot.mainFontPixelSize + 1
                readonly property bool showInlineSub: diLyricsRoot.isInlineLayout && diLyricsRoot.secondaryVisible && (primaryLine.currentPageWidth + 8 + 44 <= textCluster.slotWidth)
                readonly property bool showStackedSub: !diLyricsRoot.isInlineLayout && diLyricsRoot.secondaryVisible

                readonly property int inlineSubAvail: showInlineSub ? Math.max(0, textCluster.slotWidth - primaryLine.currentPageWidth - 8) : 0
                readonly property int inlineTotalW: primaryLine.currentPageWidth + (showInlineSub && inlineSubText.implicitWidth > 0 ? (8 + Math.min(Math.ceil(inlineSubText.implicitWidth), inlineSubAvail)) : 0)
                readonly property int totalClusterH: showStackedSub ? (stackedFixedMainH + 1 + stackedFixedSubH) : primaryLine.implicitHeight

                x: diLyricsRoot.isFixedWidth ? Math.max(slotLeft, Math.round(slotLeft + (slotWidth - (diLyricsRoot.isInlineLayout ? inlineTotalW : Math.min(slotWidth, Math.max(primaryLine.currentPageWidth, Math.ceil(secondaryMetrics.implicitWidth))))) / 2)) : slotLeft
                y: Math.round((parent.height - totalClusterH) / 2)
                width: slotWidth
                height: totalClusterH

                DiLyricsLine {
                    id: primaryLine
                    x: 0
                    y: 0
                    width: diLyricsRoot.isInlineLayout ? Math.min(textCluster.slotWidth, currentPageWidth) : textCluster.slotWidth
                    maxPageWidth: horizontalFace.maxClusterBudget
                    horizontalAlignment: (!diLyricsRoot.isInlineLayout && diLyricsRoot.isFixedWidth) ? Text.AlignHCenter : Text.AlignLeft
                    text: diLyricsRoot.mainLyricText
                    words: diLyricsRoot.inTransitionOrBreak ? [] : LyricsService.activeWords
                    lineTimeMs: LyricsService.activeLine ? Number(LyricsService.activeLine.timeMs) : 0
                    lineDurationMs: LyricsService.activeLine ? Number(LyricsService.activeLine.durationMs) : 4000
                    positionMs: LyricsService.currentPositionMs()
                    playing: diLyricsRoot.isPlaying
                    karaokeEnabled: diLyricsRoot.karaokeEnabled && !diLyricsRoot.inTransitionOrBreak
                    fontPixelSize: diLyricsRoot.mainFontPixelSize
                    fontFamily: diLyricsRoot.lyricFontFamily
                    fontWeight: diLyricsRoot.lyricFontWeight
                    fixedLineHeight: textCluster.showStackedSub ? textCluster.stackedFixedMainH : 0
                    color: diLyricsRoot.inTransitionOrBreak ? diLyricsRoot.lyricSecondaryColor : diLyricsRoot.lyricColor
                    dimColor: diLyricsRoot.lyricDimColor
                }

                // Inline secondary (muted translation/romaji beside primary lyric).
                StyledText {
                    id: inlineSubText
                    visible: textCluster.showInlineSub && textCluster.inlineSubAvail >= 44
                    x: primaryLine.width + 8
                    y: Math.round((primaryLine.height - height) / 2)
                    width: textCluster.inlineSubAvail
                    text: diLyricsRoot.resolvedSecondaryText
                    useNumericFont: false
                    font.family: diLyricsRoot.lyricFontFamily
                    font.pixelSize: diLyricsRoot.subFontPixelSize
                    font.weight: diLyricsRoot.subFontWeight
                    color: diLyricsRoot.lyricSecondaryColor
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    animateChange: true
                    animationDistanceY: 3
                }

                // Stacked secondary (compact fixed-height translation/romaji below primary).
                StyledText {
                    id: stackedSubText
                    visible: textCluster.showStackedSub
                    x: 0
                    y: textCluster.stackedFixedMainH + 1
                    width: textCluster.slotWidth
                    horizontalAlignment: diLyricsRoot.isFixedWidth ? Text.AlignHCenter : Text.AlignLeft
                    text: diLyricsRoot.resolvedSecondaryText
                    useNumericFont: false
                    font.family: diLyricsRoot.lyricFontFamily
                    font.pixelSize: diLyricsRoot.subFontPixelSize
                    font.weight: diLyricsRoot.subFontWeight
                    lineHeightMode: Text.FixedHeight
                    lineHeight: textCluster.stackedFixedSubH
                    color: diLyricsRoot.lyricSecondaryColor
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    animateChange: true
                    animationDistanceY: 3
                }
            }

            StyledText {
                id: secondaryMetrics
                visible: false
                useNumericFont: false
                text: diLyricsRoot.resolvedSecondaryText
                font.family: diLyricsRoot.lyricFontFamily
                font.pixelSize: diLyricsRoot.subFontPixelSize
                font.weight: diLyricsRoot.subFontWeight
            }

            Row {
                id: trailingCluster
                readonly property int rightInset: diLyricsRoot.showClockChip ? 6 : 10
                readonly property int visibleWidth: (microSpectrum.visible ? microSpectrum.width : 0) + (lyricsClockChip.visible ? ((microSpectrum.visible ? spacing : 0) + lyricsClockChip.width) : 0)
                anchors.right: parent.right
                anchors.rightMargin: rightInset
                y: Math.round((parent.height - height) / 2)
                spacing: 6

                DiLyricsSpectrum {
                    id: microSpectrum
                    anchors.verticalCenter: parent.verticalCenter
                    active: diLyricsRoot.spectrumEnabled && diLyricsRoot.isPlaying
                    barColor: diLyricsRoot.accentColor
                    maxBarHeight: Math.min(14, Math.max(10, di.pillHeight - 12))
                }

                Rectangle {
                    id: lyricsClockChip
                    visible: diLyricsRoot.showClockChip
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(18, Math.min(22, di.pillHeight - 6))
                    width: Math.round(clockChipText.implicitWidth + 12)
                    radius: height / 2
                    color: ColorUtils.transparentize(Appearance.colors.colLayer2, 0.42)

                    M3.StateLayer {
                        anchors.fill: parent
                        radius: lyricsClockChip.radius
                        hovered: clockChipHover.hovered
                        color: Appearance.colors.colOnLayer0
                    }

                    HoverHandler {
                        id: clockChipHover
                    }

                    StyledText {
                        id: clockChipText
                        anchors.centerIn: parent
                        text: DateTime.time
                        font.pixelSize: Math.round(M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(di.widgetBar))
                        font.weight: Font.Medium
                        font.features: {
                            "tnum": 1
                        }
                        color: Appearance.colors.colOnLayer0
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (typeof di.returnToIdle === "function")
                                di.returnToIdle();
                        }
                    }
                }
            }

            readonly property int subNaturalWidth: diLyricsRoot.secondaryVisible ? Math.ceil(secondaryMetrics.implicitWidth) : 0
            readonly property int activeTextWidth: {
                if (diLyricsRoot.isInlineLayout) {
                    if (diLyricsRoot.secondaryVisible && subNaturalWidth > 0)
                        return primaryLine.currentPageWidth + 8 + Math.min(subNaturalWidth, Math.max(0, maxClusterBudget - primaryLine.currentPageWidth - 8));
                    return primaryLine.currentPageWidth;
                }
                return Math.max(primaryLine.currentPageWidth, subNaturalWidth);
            }
            // Snap to even integer so (root.width - width) / 2 in DynamicIsland never lands on .5px.
            readonly property int computedContentWidth: Math.ceil((leadExtent + activeTextWidth + trailExtent) / 2) * 2

            onComputedContentWidthChanged: diLyricsRoot.reportWidths()
        }
    }

    function reportWidths(): void {
        if (di && di.lyricsTextContentWidth !== undefined)
            di.lyricsTextContentWidth = horizontalFace.computedContentWidth;
    }
}
