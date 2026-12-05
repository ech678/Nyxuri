import QtQuick
import qs.commons
import qs.ui

// Floating translucent frosted-glass shelf background.
Rectangle {
    id: root

    property real dockHeight: 68
    property bool vertical: false
    property bool nativeBlurActive: false

    radius: Math.min(Math.round(dockHeight * 0.36), 24)
    color: Appearance.applyAlpha(Appearance.colors.colLayer0Base, nativeBlurActive ? 0.56 : 0.82)
    border.width: 1
    border.color: Appearance.applyAlpha(Appearance.colors.colOnSurface, 0.14)

    Behavior on radius {
        enabled: Appearance.animationsEnabled
        NumberAnimation {
            duration: Appearance.animation.elementResize.duration
            easing.type: Appearance.animation.elementResize.type
            easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
        }
    }
    Behavior on color {
        enabled: Appearance.animationsEnabled
        ColorAnimation {
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Appearance.animation.elementMoveFast.type
            easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
        }
    }
    Behavior on border.color {
        enabled: Appearance.animationsEnabled
        ColorAnimation {
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Appearance.animation.elementMoveFast.type
            easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
        }
    }

    StyledRectangularShadow {
        target: root
        visible: root.visible
    }

    // Crisp specular top/inner rim for floating glass shelf depth
    Rectangle {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 1
            leftMargin: root.radius * 0.55
            rightMargin: root.radius * 0.55
        }
        height: 1
        color: Appearance.applyAlpha(Appearance.colors.colOnSurface, 0.14)
    }
}
