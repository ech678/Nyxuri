import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n

Item {
    id: root

    property string weatherText: ""
    property string temperatureText: ""
    property string feelsLikeText: ""
    property string highLowText: ""
    property int weatherCode: -1
    property string iconName: ""
    property bool night: false
    property bool presentationActive: false
    property real viewportContentY: 0
    property real viewportHeight: 0
    property real detailExpansion: 0
    property color headerInk

    // Fixed design sizes give the full-height sidebar a balanced
    // hero while preserving forecast density; shorter outputs simply scroll.
    height: 408 + root.detailExpansion * 4

    Column {
        id: currentConditionsColumn

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8 + root.detailExpansion

        Text {
            width: parent.width
            text: root.weatherText || I18n.tr("Unknown")
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: root.headerInk
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.headlineSmall.size)
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Item {
            id: currentVisual

            anchors.horizontalCenter: parent.horizontalCenter
            width: tempText.implicitWidth + weatherHeroIcon.width - 18
            height: Math.max(tempText.implicitHeight, weatherHeroIcon.height + 12)

            Text {
                id: tempText

                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                text: root.temperatureText
                color: root.headerInk
                font.family: Fonts.numeric
                font.pixelSize: Math.min(132, root.width * 0.3)
                font.bold: true
                font.letterSpacing: 0
            }

            MeteoIcon {
                id: weatherHeroIcon

                width: Math.min(108, root.width * 0.25)
                height: width
                anchors.right: parent.right
                anchors.top: parent.top
                weatherCode: root.weatherCode
                iconName: root.iconName
                night: root.night
                color: root.headerInk
                playing: root.presentationActive && root.y + root.height >= root.viewportContentY && root.y <= root.viewportContentY + root.viewportHeight
            }
        }

        Text {
            width: parent.width
            text: root.feelsLikeText
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: root.headerInk
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: root.highLowText
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: root.headerInk
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }
}
