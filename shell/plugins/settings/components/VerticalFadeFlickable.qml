pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Vertical flickable whose content fades out at the top and bottom edges
// (Caelestia VerticalFadeFlickable): a gradient mask layered over the whole
// view replaces any scrollbar; the fades snap away when the list fits.
StyledFlickable {
    id: root

    property real fadeHeight: M3Tokens.dp(40)
    readonly property real fadeFraction: Math.max(0.001, Math.min(0.5, fadeHeight / Math.max(1, height)))
    property real _lastTopMargin: topMargin

    property real topFadeOpacity: fadeShouldBeActive(true) ? 0 : 1
    property real bottomFadeOpacity: fadeShouldBeActive(false) ? 0 : 1

    function fadeShouldBeActive(isStart: bool): bool {
        if (height <= 0)
            return false;
        const totalHeight = contentHeight + topMargin + bottomMargin;
        if (totalHeight <= height + 0.5)
            return false;
        if (isStart)
            return contentY > originY - topMargin + 0.5;
        return contentY + height < originY + contentHeight + bottomMargin - 0.5;
    }

    onTopMarginChanged: {
        if (contentY === originY - _lastTopMargin)
            contentY = originY - topMargin;
        _lastTopMargin = topMargin;
    }

    Component.onCompleted: {
        _lastTopMargin = topMargin;
        if (topMargin > 0 && contentY > originY - topMargin && contentY <= originY)
            contentY = originY - topMargin;
    }

    flickableDirection: Flickable.VerticalFlick
    showVerticalScrollBar: false

    layer.enabled: root.visible && (root.topFadeOpacity < 1 || root.bottomFadeOpacity < 1)
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSpreadAtMin: 1
        maskThresholdMin: 0.5
        maskSource: mask

        Rectangle {
            id: mask

            width: root.width
            height: root.height
            visible: false
            // Qt6 MultiEffect requires visible:false maskSource items to keep
            // layer.enabled matching the effect; otherwise it samples an empty
            // texture and hides the entire flickable content.
            layer.enabled: root.visible && (root.topFadeOpacity < 1 || root.bottomFadeOpacity < 1)

            gradient: Gradient {
                orientation: Gradient.Vertical

                GradientStop {
                    position: 0
                    color: Qt.rgba(0, 0, 0, root.topFadeOpacity)
                }
                GradientStop {
                    position: root.fadeFraction
                    color: Qt.rgba(0, 0, 0, 1)
                }
                GradientStop {
                    position: 1 - root.fadeFraction
                    color: Qt.rgba(0, 0, 0, 1)
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(0, 0, 0, root.bottomFadeOpacity)
                }
            }
        }
    }

    Behavior on topFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }

    Behavior on bottomFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }
}
