import QtQuick
import QtQuick.Effects
import qs.commons

Item {
    id: root

    property bool active: true
    property bool constantlyRotate: false
    property int sides: 14
    property color faceColor: Appearance.colors.colPrimaryContainer

    anchors.fill: parent

    onConstantlyRotateChanged: {
        if (!root.constantlyRotate)
            root.rotation = 0;
    }

    // Wrap Canvas in an Item before attaching layer.effect: Qt 6 fails to
    // render a bare Canvas directly through layer.enabled + MultiEffect.
    Item {
        id: faceLayer

        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.applyAlpha(Appearance.colors.colShadow, 0.4)
            shadowBlur: 0.8
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
            autoPaddingEnabled: true
        }

        CookieFace {
            id: cookieFace

            sides: root.sides
            fillColor: root.faceColor
        }
    }

    RotationAnimation on rotation {
        running: root.active && root.constantlyRotate
        from: 360
        to: 0
        duration: 30000
        loops: Animation.Infinite
        easing.type: Easing.Linear
    }
}
