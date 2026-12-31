import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui
import qs.ui.m3 as M3

ScrollBar {
    id: root

    policy: ScrollBar.AsNeeded
    implicitWidth: orientation === Qt.Vertical ? Appearance.scrollBar.width + leftPadding + rightPadding : Math.max(Appearance.scrollBar.minLength, root.visualSize)
    implicitHeight: orientation === Qt.Horizontal ? Appearance.scrollBar.width + topPadding + bottomPadding : Math.max(Appearance.scrollBar.minLength, root.visualSize)
    topPadding: Appearance.scrollBar.margin
    bottomPadding: Appearance.scrollBar.margin
    leftPadding: orientation === Qt.Horizontal ? Appearance.scrollBar.margin : 0
    rightPadding: orientation === Qt.Horizontal ? Appearance.scrollBar.margin : 0

    // Wheel animations update contentX/contentY without setting Flickable.moving.
    // Track position changes as well as the attached scrollbar's native activity.
    property bool positionActive: false
    readonly property bool engaged: root.hovered || root.pressed

    onPositionChanged: {
        if (visible && size < 1.0) {
            positionActive = true;
            positionActivity.restart();
        }
    }

    Timer {
        id: positionActivity
        interval: 250
        onTriggered: root.positionActive = false
    }

    background: Item {}

    contentItem: Rectangle {
        readonly property real restingWidth: 4
        readonly property real engagedWidth: 8
        readonly property real currentWidth: root.engaged ? engagedWidth : restingWidth

        implicitWidth: root.orientation === Qt.Vertical ? currentWidth : Math.max(Appearance.scrollBar.minLength, root.visualSize)
        implicitHeight: root.orientation === Qt.Horizontal ? currentWidth : Math.max(Appearance.scrollBar.minLength, root.visualSize)
        radius: width / 2
        color: root.engaged ? Appearance.colors.colOnSurface : Appearance.scrollBar.thumbColor
        opacity: root.policy === ScrollBar.AlwaysOn || ((root.active || root.positionActive || root.hovered || root.pressed) && root.size < 1.0) ? (root.engaged ? 0.9 : Appearance.scrollBar.activeOpacity) : Appearance.scrollBar.inactiveOpacity

        Behavior on implicitWidth {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }
    }
}
