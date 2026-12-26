import QtQuick
import QtQuick.Effects
import qs.commons
import qs.ui
import qs.ui.m3 as M3

StyledFlickable {
    id: root

    property real fadeWidth: 24
    readonly property bool horizontalOverflow: contentWidth > width + 0.5
    readonly property real fadeFraction: Math.max(0.001, Math.min(0.5, fadeWidth / Math.max(1, width)))
    property real leftFadeOpacity: fadeShouldBeActive(true) ? 0 : 1
    property real rightFadeOpacity: fadeShouldBeActive(false) ? 0 : 1

    function fadeShouldBeActive(isStart: bool): bool {
        if (width <= 0 || !horizontalOverflow)
            return false;
        if (isStart)
            return contentX > 0.5;
        return contentX + width < contentWidth - 0.5;
    }

    function revealItem(item, margin) {
        if (!item || width <= 0 || !horizontalOverflow)
            return;
        const inset = margin === undefined ? root.fadeWidth : margin;
        const point = item.mapToItem(root.contentItem, 0, 0);
        const left = point.x;
        const right = left + item.width;
        if (left - inset < contentX)
            contentX = Math.max(0, left - inset);
        else if (right + inset > contentX + width)
            contentX = Math.min(Math.max(0, contentWidth - width), right + inset - width);
    }

    flickableDirection: Flickable.HorizontalFlick
    showVerticalScrollBar: false

    layer.enabled: root.visible && (root.leftFadeOpacity < 1 || root.rightFadeOpacity < 1)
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
            layer.enabled: root.visible && (root.leftFadeOpacity < 1 || root.rightFadeOpacity < 1)

            gradient: Gradient {
                orientation: Gradient.Horizontal

                GradientStop {
                    position: 0
                    color: Qt.rgba(0, 0, 0, root.leftFadeOpacity)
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
                    color: Qt.rgba(0, 0, 0, root.rightFadeOpacity)
                }
            }
        }
    }

    Behavior on leftFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }

    Behavior on rightFadeOpacity {
        M3.EffectsAnim {
            speed: M3Motion.slow
        }
    }
}
