pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Surface with animated per-corner radii (for morphing buttons, split buttons,
// connected list rows). Centralizes the 4-corner SpatialAnim Behaviors so
// callers never duplicate them.
Surface {
    id: root

    Behavior on topLeftRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on topRightRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on bottomLeftRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }

    Behavior on bottomRightRadius {
        enabled: root._ready && root.animateRadius && M3Motion.enabled
        SpatialAnim {
            speed: root.radiusAnimSpeed
        }
    }
}
