import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.services
import qs.commons
import qs.ui

Item {
    id: diLyricsRoot
    required property Item di
    anchors.fill: parent

    readonly property bool showMediaArt: di && typeof di.option === "function" ? di.option("showMediaArt") !== false : true
    readonly property bool showClockChip: !di.vertical && di && typeof di.option === "function" && di.option("lyricsKeepClock") === true
    readonly property color lyricColor: PersonalizationConfig.lyricAlbumArtTint ? MediaPalette.primary : Appearance.colors.colOnLayer0
    readonly property real baseSize: Math.max(10, Math.min(15, Number(PersonalizationConfig.lyricFontSize) * 0.5)) * BarScale.fontFor(di.widgetBar)
    readonly property bool translationVisible: PersonalizationConfig.lyricShowTranslation && LyricsService.activeTranslation.length > 0

    Rectangle {
        id: lyricsMask
        anchors.fill: parent
        color: "transparent"
        radius: Math.min(width, height) / 2

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: lyricsMask.width
                height: lyricsMask.height
                radius: lyricsMask.radius
            }
        }

        Rectangle {
            id: artMask
            visible: diLyricsRoot.showMediaArt
            width: di.isMaterial ? di.pillHeight : di.pillHeight - 8
            height: width
            x: di.vertical ? (parent.width - width) / 2 : (di.isMaterial ? 0 : 4)
            y: di.vertical ? 4 : (parent.height - height) / 2
            radius: di.isMaterial ? Appearance.rounding?.full : Appearance.rounding?.small ?? 8
            color: Appearance.colors.colLayer1
            clip: true

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: artMask.width
                    height: artMask.height
                    radius: artMask.radius
                }
            }

            StyledImage {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                source: di.activePlayer?.trackArtUrl ?? ""
                sourceSize.width: artMask.width * 2
                sourceSize.height: artMask.height * 2
                visible: (di.activePlayer?.trackArtUrl ?? "") !== ""
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "music_note"
                iconSize: 14
                color: Appearance.colors.colOnLayer1
                visible: (di.activePlayer?.trackArtUrl ?? "") === ""
            }
        }

        ColumnLayout {
            visible: di.vertical
            anchors {
                fill: parent
                topMargin: diLyricsRoot.showMediaArt ? artMask.height + 8 : 6
                bottomMargin: 6
                leftMargin: 4
                rightMargin: 4
            }
            spacing: 2

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                visible: !diLyricsRoot.showMediaArt
                text: "lyrics"
                iconSize: Math.min(di.isMaterial ? 24 : 20, 22)
                fill: 1
                color: diLyricsRoot.lyricColor
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                text: LyricsService.activeText
                font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(di.widgetBar)
                color: diLyricsRoot.lyricColor
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        StyledText {
            id: lyricLineMetrics
            visible: false
            text: LyricsService.displayText
            font.pixelSize: diLyricsRoot.baseSize
            font.weight: Font.DemiBold
        }

        StyledText {
            id: translationMetrics
            visible: false
            text: diLyricsRoot.translationVisible ? LyricsService.activeTranslation : ""
            font.pixelSize: Math.max(9, diLyricsRoot.baseSize * 0.8)
        }

        ColumnLayout {
            id: lyricsColumn
            visible: !di.vertical
            anchors {
                left: diLyricsRoot.showMediaArt ? artMask.right : parent.left
                leftMargin: diLyricsRoot.showMediaArt ? 8 : (di.isMaterial ? 10 : 12)
                verticalCenter: parent.verticalCenter
                right: lyricsClockChip.visible ? lyricsClockChip.left : parent.right
                rightMargin: 8
            }
            spacing: di.isMaterial ? -2 : -3

            StyledText {
                Layout.fillWidth: true
                text: LyricsService.displayText
                font.pixelSize: diLyricsRoot.baseSize
                font.weight: Font.DemiBold
                color: diLyricsRoot.lyricColor
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
            }

            StyledText {
                Layout.fillWidth: true
                visible: diLyricsRoot.translationVisible
                text: LyricsService.activeTranslation
                font.pixelSize: Math.max(9, diLyricsRoot.baseSize * 0.8)
                color: diLyricsRoot.lyricColor
                opacity: 0.72
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
            }

            readonly property real widestLineWidth: Math.max(lyricLineMetrics.implicitWidth, translationMetrics.implicitWidth)
            readonly property real leadingArtWidth: diLyricsRoot.showMediaArt ? (artMask.width + (di.isMaterial ? 14 : 8)) : (di.isMaterial ? 10 : 12)
            readonly property real trailingWidth: lyricsClockChip.visible ? lyricsClockChip.width + 6 : 0
            readonly property real computedContentWidth: lyricsColumn.leadingArtWidth + lyricsColumn.widestLineWidth + 12 + lyricsColumn.trailingWidth + (di.isMaterial ? 0 : 4) + 10

            onComputedContentWidthChanged: di.lyricsTextContentWidth = lyricsColumn.computedContentWidth
            Component.onCompleted: di.lyricsTextContentWidth = lyricsColumn.computedContentWidth
        }

        Rectangle {
            id: lyricsClockChip
            visible: diLyricsRoot.showClockChip
            anchors {
                right: parent.right
                rightMargin: di.isMaterial ? 8 : 6
                verticalCenter: parent.verticalCenter
            }
            height: 20
            width: clockChipText.implicitWidth + 10
            radius: height / 2
            color: clockChipMouse.containsMouse
                ? Appearance.colors.colLayer2Hover
                : ColorUtils.transparentize(Appearance.colors.colLayer2, 0.45)

            StyledText {
                id: clockChipText
                anchors.centerIn: parent
                text: DateTime.time
                font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(di.widgetBar)
                font.weight: Font.Medium
                font.features: {
                    "tnum": 1
                }
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                id: clockChipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: di.returnToIdle()
            }
        }
    }
}
