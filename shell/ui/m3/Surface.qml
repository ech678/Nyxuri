pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Material 3 Expressive canonical surface container.
// Provides tonal elevation mapping, smooth color & uniform corner-radius
// transitions, optional real M3 Elevation shadow (level 0–5 via on-demand
// RectangularShadow), orthogonal surfaceVariant hook, and first-frame guard.
Rectangle {
    id: root

    // Tonal elevation level: -1 = Lowest, 0 = surface, 1 = Low, 2 = Container, 3 = High, 4 = Highest.
    property int tonalElevation: 2
    // Visual shadow elevation level (0 = none, 1–5 = M3 shadow ladder).
    property int elevation: 0
    property color surfaceColor: M3Tokens.tonalSurface(root.tonalElevation)
    // Orthogonal variant hook: "solid" | "outlined" | "translucent".
    property string surfaceVariant: "solid"
    property real variantOpacity: 1.0
    property bool animateColor: true
    property bool animateRadius: true
    property int colorAnimSpeed: M3Motion.normal
    property int radiusAnimSpeed: M3Motion.fast

    // First-frame guard (inspired by QmlMaterial ButtonMotion._synchronizing).
    property bool _ready: false

    Component.onCompleted: {
        if (root.animateColor || root.animateRadius)
            Qt.callLater(() => { if (root) root._ready = true; });
    }

    color: root.surfaceVariant === "translucent"
        ? Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, root.surfaceColor.a * root.variantOpacity)
        : root.surfaceColor
    border.width: root.surfaceVariant === "outlined" ? M3Tokens.size.divider : 0
    border.color: M3Tokens.color.m3outlineVariant

    Loader {
        z: -1
        anchors.fill: parent
        active: root.elevation > 0
        sourceComponent: elevationComp
    }

    Component {
        id: elevationComp

        Elevation {
            level: root.elevation
            radius: Math.max(root.radius, root.topLeftRadius, root.topRightRadius, root.bottomLeftRadius, root.bottomRightRadius)
        }
    }

    Behavior on color {
        enabled: root._ready && root.animateColor && M3Motion.enabled && !M3Motion.colorAnimationsSuppressed
        ColorAnim {
            speed: root.colorAnimSpeed
        }
    }

    Behavior on radius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }
}
