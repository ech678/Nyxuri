import QtQuick
import M3Shapes
import qs.commons

Rectangle {
    id: root

    property string icon: ""
    property string title: ""
    property color iconColor: Appearance.colors.colOnSurface
    property color titleColor: Appearance.colors.colOnSurface
    property int headerLeftMargin: 18
    property int headerTopMargin: 16
    property int headerSpacing: 6
    property int shapeId: MaterialShape.Square
    property real shapeInset: 0
    property color shapeColor: Appearance.colors.colWeatherCardSurface
    default property alias content: contentLayer.data

    radius: 34
    color: "transparent"
    border.width: 0
    clip: true

    MaterialShape {
        anchors {
            fill: parent
            margins: root.shapeInset
        }
        shape: root.shapeId
        color: root.shapeColor
        radius: root.shapeId === MaterialShape.Shape.Square ? root.radius : Math.min(width, height) / 2
    }

    Item {
        id: contentLayer
        anchors.fill: parent
    }

    Row {
        id: headerRow
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: root.headerLeftMargin
        anchors.topMargin: root.headerTopMargin
        spacing: root.headerSpacing
        visible: root.icon.length > 0 || root.title.length > 0
        z: 2

        Text {
            visible: root.icon.length > 0
            text: root.icon
            renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: root.iconColor
            font.family: Fonts.materialSymbolsOutlined
            font.pixelSize: M3Tokens.size.iconS
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: root.title.length > 0
            text: root.title
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: root.titleColor
            font.family: Fonts.expressive
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
