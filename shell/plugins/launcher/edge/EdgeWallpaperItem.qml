pragma ComponentBehavior: Bound

import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui

// Fork & Trim from references/caelestia/modules/launcher/items/WallpaperItem.qml
// Stripped of Caelestia.*, ClipRect, Elevation, Visual; wired to Nyxuri wallpaper data & L1/L2 tokens.
Item {
    id: root

    required property var modelData
    required property int index
    property bool activeCurrentWallpaper: false

    signal clicked(int idx)

    scale: 0.5
    opacity: 0
    z: PathView.z ?? 0

    Component.onCompleted: {
        scale = Qt.binding(() => PathView.isCurrentItem ? 1 : PathView.onPath ? 0.8 : 0);
        opacity = Qt.binding(() => PathView.onPath ? 1 : 0);
    }

    readonly property int previewWidth: 260
    readonly property int previewHeight: Math.round(previewWidth * 9 / 16)

    implicitWidth: previewWidth + NexusStyle.padding.medium * 2
    implicitHeight: previewHeight + label.implicitHeight + NexusStyle.spacing.extraSmall + NexusStyle.padding.large + NexusStyle.padding.medium

    StateLayer {
        anchors.fill: parent
        layerRadius: NexusStyle.rounding.large
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: Appearance.colors.colOnSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked(root.index)
    }

    Item {
        id: imageFrame
        anchors.horizontalCenter: parent.horizontalCenter
        y: NexusStyle.padding.large
        width: root.previewWidth
        height: root.previewHeight

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: imageFrame.width
                height: imageFrame.height
                radius: NexusStyle.rounding.large
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Appearance.m3colors.m3surfaceContainer
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "image"
            iconSize: NexusStyle.icon.extraLarge
            color: Appearance.colors.colOutline
        }

        Image {
            anchors.fill: parent
            source: root.modelData?.preview || ""
            sourceSize.width: root.previewWidth * 2
            sourceSize.height: root.previewHeight * 2
            asynchronous: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: NexusStyle.padding.small
            width: 28
            height: 28
            radius: NexusStyle.rounding.full
            color: Appearance.colors.colPrimaryContainer
            visible: root.activeCurrentWallpaper

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: NexusStyle.icon.small
                fill: 1
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    StyledText {
        id: label
        anchors.top: imageFrame.bottom
        anchors.topMargin: NexusStyle.spacing.extraSmall
        anchors.horizontalCenter: parent.horizontalCenter
        width: imageFrame.width - NexusStyle.padding.medium * 2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: String(root.modelData?.title || "")
        textFormat: Text.PlainText
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.labelMedium
        font.weight: NexusStyle.font.labelMediumWeight
        color: PathView.isCurrentItem ? Appearance.colors.colPrimary : Appearance.colors.colOnSurface
    }

    Behavior on scale {
        NumberAnimation {
            duration: Appearance.animation.expressiveDefaultSpatial.duration
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Animations.durations.expressiveDefaultEffects
            easing.type: Appearance.animation.expressiveDefaultEffects.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
        }
    }
}
