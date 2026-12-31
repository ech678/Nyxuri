import QtQuick
import qs.commons
import qs.ui
import qs.ui.effects

Item {
    id: root

    property bool month: false
    property int day: 1
    property int monthNumber: 1
    property real targetSize: 64

    width: root.targetSize
    height: width

    MaterialShapeCanvas {
        anchors.centerIn: parent
        implicitSize: root.targetSize
        shape: root.month ? MaterialShapeCanvas.Shape.Pill : MaterialShapeCanvas.Shape.Pentagon
        color: root.month ? Appearance.colors.colSecondaryContainer : Appearance.colors.colTertiaryContainer
    }

    Text {
        anchors.centerIn: parent
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        text: root.month ? String(root.monthNumber).padStart(2, "0") : root.day
        color: root.month ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnTertiaryContainer
        font.family: Fonts.expressive
        font.pixelSize: NexusStyle.font.headlineMedium
        font.weight: Font.Black
    }
}
