import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui

TabButton {
    id: root

    required property string buttonText
    required property string buttonIcon

    readonly property int tabMargin: NexusStyle.padding.extraSmall

    implicitHeight: 48
    padding: 0
    hoverEnabled: true
    Accessible.name: buttonText

    background: Rectangle {
        id: buttonBackground

        anchors.fill: parent
        anchors.margins: root.tabMargin
        radius: NexusStyle.rounding.large
        color: "transparent"

        StateLayer {
            anchors.fill: parent
            layerRadius: buttonBackground.radius
            hovered: pointerArea.containsMouse && !root.checked
            pressed: pointerArea.pressed
            color: Appearance.m3colors.m3onSurface
        }

        RippleEffect {
            id: rippleEffect

            anchors.fill: parent
            color: Appearance.m3colors.m3onSurface
            shapeRadius: buttonBackground.radius
        }
    }

    contentItem: Row {
        anchors.centerIn: parent
        spacing: 5

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.buttonIcon
            iconSize: 21
            fill: root.checked ? 1 : 0
            color: root.checked ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1

            Behavior on color {
                ColorAnimation {
                    duration: Appearance.animation.expressiveDefaultEffects.duration
                    easing.type: Appearance.animation.expressiveDefaultEffects.type
                    easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
                }
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.buttonText
            color: root.checked ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.bodySmall

            Behavior on color {
                ColorAnimation {
                    duration: Appearance.animation.expressiveDefaultEffects.duration
                    easing.type: Appearance.animation.expressiveDefaultEffects.type
                    easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
                }
            }
        }
    }

    MouseArea {
        id: pointerArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        onPressed: event => {
            root.click();
            const localPoint = buttonBackground.mapFromItem(pointerArea, event.x, event.y);
            rippleEffect.startAt(localPoint.x, localPoint.y);
        }

        onReleased: rippleEffect.finish()
        onCanceled: rippleEffect.finish()
    }
}
