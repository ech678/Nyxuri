import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui

Menu {
    id: root

    popupType: Popup.Item
    width: 240
    padding: 8
    margins: 8
    overlap: 0
    modal: false
    dim: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
        radius: Appearance.rounding.small
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.m3colors.m3outlineVariant
    }

    enter: Transition {
        ParallelAnimation {
            M3EffectsAnim {
                property: "opacity"
                from: 0
                to: 1
                speed: M3Motion.fast
            }
            M3SpatialAnim {
                property: "scale"
                from: 0.94
                to: 1
                speed: M3Motion.fast
            }
        }
    }
    exit: Transition {
        ParallelAnimation {
            M3EffectsAnim {
                property: "opacity"
                from: 1
                to: 0
                speed: M3Motion.fast
            }
            M3SpatialAnim {
                property: "scale"
                from: 1
                to: 0.94
                speed: M3Motion.fast
                exiting: true
            }
        }
    }
}
