// Fork & Trim: end4-pC modules/common/widgets/ClippedProgressBar.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import qs.commons
import qs.ui
import QtQuick
import QtQuick.Controls
import QtQuick.Effects

/**
 * A progress bar with both ends rounded and text acts as clipping like OneUI 7's battery indicator.
 */
ProgressBar {
    id: root
    property bool vertical: false
    property real valueBarWidth: 30
    property real valueBarHeight: 18
    property color highlightColor: Appearance?.colors.colOnSecondaryContainer ?? "#685496"
    property color trackColor: ColorUtils.transparentize(highlightColor, 0.5) ?? "#F1D3F9"
    property alias radius: contentItem.radius
    property string text
    property bool showTip: true
    property real tipWidth: 2
    property real tipHeight: 10

    default property Item textMask: Item {
        width: valueBarWidth
        height: valueBarHeight
        visible: false
        layer.enabled: root.visible && width > 0 && height > 0
        StyledText {
            anchors.centerIn: parent
            font: root.font
            text: root.text
        }
    }

    text: Math.round(value * 100)
    font {
        pixelSize: M3Tokens.type.baseline.bodySmall.size
        weight: text.length > 2 ? Font.Medium : Font.DemiBold
    }

    background: Item {
        implicitHeight: valueBarHeight
        implicitWidth: valueBarWidth + (root.showTip ? root.tipWidth + 1 : 0)
    }

    contentItem: Item {
        id: contentItem
        anchors.fill: parent
        property alias radius: mainRect.radius
        visible: false

        Rectangle {
            id: mainRect
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            width: root.valueBarWidth
            radius: 6
            color: root.trackColor

            Rectangle {
                id: progressFill
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    left: parent.left
                    right: undefined
                }
                width: parent.width * root.visualPosition
                height: parent.height
                states: State {
                    name: "vertical"
                    when: root.vertical
                    AnchorChanges {
                        target: progressFill
                        anchors {
                            top: undefined
                            bottom: parent.bottom
                            left: parent.left
                            right: parent.right
                        }
                    }
                    PropertyChanges {
                        target: progressFill
                        width: parent.width
                        height: parent.height * root.visualPosition
                    }
                }
                radius: M3Tokens.shape.extraSmall
                color: root.highlightColor
            }
        }

        // Tiny box
        Rectangle {
            id: batteryTip
            visible: root.showTip
            anchors {
                left: mainRect.right
                leftMargin: 1
                verticalCenter: parent.verticalCenter
            }
            width: root.tipWidth
            height: root.tipHeight
            radius: 1
            color: root.trackColor

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: root.highlightColor
                visible: root.visualPosition > 0.95
            }
        }
    }

    MultiEffect {
        id: roundingMask
        visible: false
        anchors.fill: parent
        source: contentItem
        maskEnabled: true
        maskSource: shapeMaskItem
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
        layer.enabled: root.visible && width > 0 && height > 0
    }

    Item {
        id: shapeMaskItem
        width: contentItem.width
        height: contentItem.height
        visible: false
        layer.enabled: root.visible && width > 0 && height > 0

        Rectangle {
            width: root.valueBarWidth
            height: root.valueBarHeight
            radius: contentItem.radius
        }
        Rectangle {
            visible: root.showTip
            anchors {
                left: parent.left
                leftMargin: root.valueBarWidth + 1
                verticalCenter: parent.verticalCenter
            }
            width: root.tipWidth
            height: root.tipHeight
            radius: 1
        }
    }

    MultiEffect {
        anchors.fill: parent
        source: roundingMask
        maskEnabled: true
        maskInverted: true
        maskSource: root.textMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }
}
