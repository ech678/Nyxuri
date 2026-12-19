import QtQuick
import qs.commons
import qs.ui

// Connected group base (Caelestia Nexus ConnectedRect on M3Tokens).
// First row rounds top corners to extraLarge (28dp), last row rounds bottom
// corners to extraLarge (28dp), middle rows use extraSmall (4dp) — stacked
// rows read as one sculpted MD3 card. Interactive rows morph all four corners
// to medium (12dp) while pressed; uniformRadius >= 0 overrides every corner.
M3Surface {
    id: root

    property bool first: false
    property bool last: false
    property bool interactive: false
    property bool pressed: false
    property real uniformRadius: -1
    readonly property bool isPreferenceRow: true

    readonly property real groupTopRadius: root.first ? M3Tokens.shape.extraLarge : M3Tokens.shape.extraSmall
    readonly property real groupBottomRadius: root.last ? M3Tokens.shape.extraLarge : M3Tokens.shape.extraSmall
    readonly property real _overrideRadius: root.uniformRadius >= 0
        ? M3Tokens.resolvedRadius(root.uniformRadius, root.width, root.height)
        : (root.interactive && root.pressed ? M3Tokens.shape.medium : -1)

    tonalElevation: 2
    animateRadius: root.interactive || root.uniformRadius >= 0
    radiusAnimSpeed: M3Motion.fast
    colorAnimSpeed: M3Motion.fast
    topLeftRadius: root._overrideRadius >= 0 ? root._overrideRadius : root.groupTopRadius
    topRightRadius: root._overrideRadius >= 0 ? root._overrideRadius : root.groupTopRadius
    bottomLeftRadius: root._overrideRadius >= 0 ? root._overrideRadius : root.groupBottomRadius
    bottomRightRadius: root._overrideRadius >= 0 ? root._overrideRadius : root.groupBottomRadius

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
