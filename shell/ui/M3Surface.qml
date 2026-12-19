import QtQuick
import qs.commons

// Material 3 Expressive canonical surface container (Caelestia StyledRect +
// QmlMaterial Elevation surface synthesis). Provides tonal elevation mapping,
// smooth color & corner-radius transitions, a single orthogonal surfaceVariant
// hook for future Nyxuri translucent/outlined styles, and a first-frame guard
// so freshly instantiated surfaces never bounce or flash.
Rectangle {
    id: root

    // Tonal elevation level: 0 = surface, 1 = Lowest/Low, 2 = Container,
    // 3 = High, 4 = Highest (see M3Tokens.tonalSurface).
    property int tonalElevation: 2
    property color surfaceColor: M3Tokens.tonalSurface(root.tonalElevation)
    // Reserved orthogonal variant hook: "solid" | "outlined" | "translucent".
    property string surfaceVariant: "solid"
    property real variantOpacity: 1.0
    property bool animateColor: true
    property bool animateRadius: true
    property int colorAnimSpeed: M3Motion.normal
    property int radiusAnimSpeed: M3Motion.fast

    // First-frame guard (inspired by QmlMaterial ButtonMotion._synchronizing).
    property bool _ready: false

    Component.onCompleted: Qt.callLater(() => { root._ready = true; })

    color: root.surfaceVariant === "translucent"
        ? Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, root.surfaceColor.a * root.variantOpacity)
        : root.surfaceColor
    border.width: root.surfaceVariant === "outlined" ? M3Tokens.size.divider : 0
    border.color: M3Tokens.color.m3outlineVariant

    Behavior on color {
        enabled: root._ready && root.animateColor && M3Motion.enabled
        M3ColorAnim {
            speed: root.colorAnimSpeed
        }
    }

    Behavior on radius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        M3SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on topLeftRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        M3SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on topRightRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        M3SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on bottomLeftRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        M3SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on bottomRightRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        M3SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }
}
