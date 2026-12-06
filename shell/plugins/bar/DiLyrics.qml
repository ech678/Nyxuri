import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.ui

Item {
    id: diLyricsRoot
    required property Item di
    anchors {
        fill: parent
        leftMargin: di.isMaterial ? 6 : 10
        rightMargin: 10
        topMargin: 2
        bottomMargin: 2
    }

    readonly property color lyricColor: PersonalizationConfig.lyricAlbumArtTint ? MediaPalette.primary : Appearance.colors.colOnLayer0
    readonly property real baseSize: Math.max(10, Math.min(18, Number(PersonalizationConfig.lyricFontSize) * 0.5)) * BarScale.fontFor(diLyricsRoot.di.widgetBar)

    RowLayout {
        id: rowFace
        anchors.fill: parent
        spacing: 8
        visible: !diLyricsRoot.di.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignVCenter
            text: "lyrics"
            iconSize: diLyricsRoot.di.isMaterial ? 22 : 18
            fill: 1
            color: diLyricsRoot.lyricColor
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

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
                visible: PersonalizationConfig.lyricShowTranslation && LyricsService.activeTranslation.length > 0
                text: LyricsService.activeTranslation
                font.pixelSize: Math.max(9, diLyricsRoot.baseSize * 0.8)
                color: diLyricsRoot.lyricColor
                opacity: 0.7
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
            }
        }
    }

    ColumnLayout {
        id: columnFace
        anchors.fill: parent
        spacing: 2
        visible: diLyricsRoot.di.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: "lyrics"
            iconSize: Math.min(diLyricsRoot.di.isMaterial ? 24 : 20, 22)
            fill: 1
            color: diLyricsRoot.lyricColor
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            text: LyricsService.activeText
            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(diLyricsRoot.di.widgetBar)
            color: diLyricsRoot.lyricColor
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
}
