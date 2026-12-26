import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property bool active: false
    property bool hubPage: false
    property bool transitionsEnabled: true
    default property alias content: contentHost.data

    enabled: active
    visible: active || opacity > 0.001
    opacity: active ? 1 : 0
    x: active ? 0 : (hubPage ? -16 : 16)
    scale: active ? 1 : 0.985
    z: active ? 1 : 0

    Item {
        id: contentHost

        anchors.fill: parent
    }

    Behavior on opacity {
        enabled: root.transitionsEnabled

        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }

    Behavior on x {
        enabled: root.transitionsEnabled

        M3.SpatialAnim {
            speed: M3Motion.fast
            exiting: !root.active
        }
    }

    Behavior on scale {
        enabled: root.transitionsEnabled

        M3.SpatialAnim {
            speed: M3Motion.fast
            exiting: !root.active
        }
    }
}
