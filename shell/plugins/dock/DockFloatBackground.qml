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
    property real surfaceOpacityOverride: -1
    property bool nativeBlurActive: false

    radius: Math.min(Math.round(dockHeight * 0.36), 24)
    color: M3Tokens.material.surfaceColor(Appearance.colors.colLayer0Base, root.surfaceOpacityOverride, root.nativeBlurActive)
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
        z: -1
        target: root
        visible: root.visible
    }

    // Crisp specular top/inner rim for frosted floating shelf depth
    Rectangle {
        visible: root.border.width > 0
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
