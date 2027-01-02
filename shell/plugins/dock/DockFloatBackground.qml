pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.effects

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
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }
    Behavior on color {
        enabled: Appearance.animationsEnabled
        M3.ColorAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on border.color {
        enabled: Appearance.animationsEnabled
        M3.ColorAnim {
            speed: M3Motion.fast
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
