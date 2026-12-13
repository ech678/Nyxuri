import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui

// Concentric album art disc for the Dynamic Island lyrics face.
// Uses direct Image OpacityMask (matching DiIdle / Media) so circular edges
// stay crisp without outer-box clipping.
Item {
    id: root

    property string artUrl: ""
    property bool isPlaying: false
    property color fallbackBgColor: Appearance.colors.colLayer1
    property color fallbackFgColor: Appearance.colors.colOnLayer1

    signal clicked

    implicitWidth: 24
    implicitHeight: 24

    Rectangle {
        id: artFrame
        anchors.fill: parent
        radius: width / 2
        color: root.fallbackBgColor

        Image {
            id: coverImage
            anchors.fill: parent
            source: root.artUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.max(32, artFrame.width * 2)
            sourceSize.height: Math.max(32, artFrame.height * 2)
            asynchronous: true
            visible: root.artUrl !== "" && status === Image.Ready
            opacity: root.isPlaying ? 1.0 : 0.58

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: artFrame.width
                    height: artFrame.height
                    radius: artFrame.radius
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Easing.OutCubic
                }
            }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: !coverImage.visible
            text: "music_note"
            iconSize: Math.max(12, Math.round(artFrame.width * 0.56))
            color: root.fallbackFgColor
            opacity: root.isPlaying ? 0.9 : 0.55
        }

        Rectangle {
            anchors.fill: parent
            radius: artFrame.radius
            color: ColorUtils.applyAlpha(Appearance.m3colors.m3scrim, 0.35)
            visible: !root.isPlaying && coverImage.visible
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: !root.isPlaying && (coverImage.visible || artHover.hovered)
            text: "pause"
            fill: 1
            iconSize: Math.max(12, Math.round(artFrame.width * 0.52))
            color: coverImage.visible ? Appearance.colors.colOnImage : root.fallbackFgColor
        }
    }

    HoverHandler {
        id: artHover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
