import QtQuick
import qs.commons

Rectangle {
    id: root

    property int day: 1
    property color fillColor: "transparent"
    property color textColor: "transparent"

    width: 45
    height: 30
    radius: Appearance.rounding.small
    color: root.fillColor

    Text {
        anchors.centerIn: parent
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        text: String(root.day).padStart(2, "0")
        color: root.textColor
        font.family: Fonts.expressive
        font.pixelSize: NexusStyle.font.titleLarge
        font.weight: Font.Black
    }
}
