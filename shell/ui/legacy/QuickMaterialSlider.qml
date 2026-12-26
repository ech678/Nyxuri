import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Slider {
    id: root

    property string materialSymbol: ""
    property string secondaryMaterialSymbol: ""
    property real secondaryIconLocation: 0
    property string percentText: `${Math.round(((value - from) / (to - from)) * 100)}%`
    property var stopIndicatorValues: [1]
    property var dividerValues: secondaryMaterialSymbol.length > 0 ? [secondaryIconLocation] : []
    property real handleDefaultWidth: 3
    property real handlePressedWidth: 1.5
    property color highlightColor: Appearance.colors.colPrimary
    property color trackColor: Appearance.colors.colSecondaryContainer
    property color handleColor: Appearance.colors.colPrimary
    property color dotColor: Appearance.colors.colOnSecondaryContainer
    property color dotColorHighlighted: Appearance.colors.colOnPrimary
    property real unsharpenRadius: 2
    property real trackWidth: 30
    property real trackRadius: 9
    property real handleHeight: Math.max(33, trackWidth + 9)
    property real handleWidth: pressed ? handlePressedWidth : handleDefaultWidth
    property real handleMargins: 4
    property real dividerMargins: 2
    property real trackDotSize: 3
    property string tooltipContent: `${Math.round(((value - from) / (to - from)) * 100)}%`
    property int valueAnimationVelocity: 850
    readonly property real effectiveDraggingWidth: width - leftPadding - rightPadding

    from: 0
    to: 1
    implicitHeight: Math.max(trackWidth, handleHeight)
    hoverEnabled: true
    leftPadding: handleMargins
    rightPadding: handleMargins
    Layout.fillWidth: true

    Behavior on value {
        SmoothedAnimation {
            velocity: root.valueAnimationVelocity
        }
    }

    component TrackDot: Rectangle {
        required property real value
        property real normalizedValue: (value - root.from) / (root.to - root.from)

        anchors.verticalCenter: parent.verticalCenter
        x: root.handleMargins + normalizedValue * root.effectiveDraggingWidth - root.trackDotSize / 2
        width: root.trackDotSize
        height: root.trackDotSize
        radius: Appearance.rounding.full
        color: normalizedValue > root.visualPosition ? root.dotColor : root.dotColorHighlighted

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: root.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        onPressed: mouse => mouse.accepted = false
    }

    background: Item {
        id: background

        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width
        implicitHeight: root.trackWidth

        property var normalized: root.dividerValues.map(v => (v - root.from) / (root.to - root.from))
        property var filtered: normalized.filter(v => Math.abs(v - root.visualPosition) * root.effectiveDraggingWidth > root.handleMargins + root.handleWidth / 2 - root.dividerMargins)
        property var leftValues: [0].concat(filtered.filter(v => v < root.visualPosition)).concat([root.visualPosition])
        property var rightValues: [root.visualPosition].concat(filtered.filter(v => v > root.visualPosition)).concat([1])
        property var leftWidths: leftValues.map((v, i, a) => a[i + 1] - v).slice(0, -1)
        property var rightWidths: rightValues.map((v, i, a) => a[i + 1] - v).slice(0, -1)

        Repeater {
            model: background.leftWidths.length

            Rectangle {
                required property int index

                anchors.verticalCenter: background.verticalCenter
                property real leftMargin: index > 0 ? root.dividerMargins : 0
                property real rightMargin: index < background.leftWidths.length - 1 ? root.dividerMargins : root.handleMargins
                x: background.leftValues[index] * root.effectiveDraggingWidth + leftMargin + (index > 0 ? root.leftPadding : 0)
                width: background.leftWidths[index] * root.effectiveDraggingWidth - leftMargin - rightMargin - (index === background.leftWidths.length - 1 ? root.handleWidth / 2 : 0) + (index === 0 ? root.leftPadding : 0)
                height: root.trackWidth
                color: root.highlightColor
                topLeftRadius: index === 0 ? root.trackRadius : root.unsharpenRadius
                bottomLeftRadius: index === 0 ? root.trackRadius : root.unsharpenRadius
                topRightRadius: root.unsharpenRadius
                bottomRightRadius: root.unsharpenRadius
            }
        }

        Repeater {
            model: background.rightWidths.length

            Rectangle {
                required property int index

                anchors.verticalCenter: background.verticalCenter
                property real leftMargin: index > 0 ? root.dividerMargins : root.handleMargins
                property real rightMargin: index < background.rightWidths.length - 1 ? root.dividerMargins : 0
                x: background.rightValues[index] * root.effectiveDraggingWidth + leftMargin + (index === 0 ? root.handleWidth / 2 : 0) + root.leftPadding
                width: background.rightWidths[index] * root.effectiveDraggingWidth - leftMargin - rightMargin - (index === 0 ? root.handleWidth / 2 : 0) + (index === background.rightWidths.length - 1 ? root.rightPadding : 0)
                height: root.trackWidth
                color: root.trackColor
                topRightRadius: index === background.rightWidths.length - 1 ? root.trackRadius : root.unsharpenRadius
                bottomRightRadius: index === background.rightWidths.length - 1 ? root.trackRadius : root.unsharpenRadius
                topLeftRadius: root.unsharpenRadius
                bottomLeftRadius: root.unsharpenRadius
            }
        }

        Repeater {
            model: root.stopIndicatorValues

            TrackDot {
                required property real modelData

                value: modelData
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    handle: Rectangle {
        id: handle

        implicitWidth: root.handleWidth
        implicitHeight: root.handleHeight
        x: root.leftPadding + root.visualPosition * root.effectiveDraggingWidth - root.handleWidth / 2
        anchors.verticalCenter: parent.verticalCenter
        radius: Appearance.rounding.full
        color: root.handleColor

        Behavior on implicitWidth {
            M3.SpatialAnim {
                speed: M3Motion.fast
                alwaysRunToEnd: true
            }
        }

        PopupToolTip {
            extraVisibleCondition: root.pressed
            text: root.tooltipContent
            font.family: Fonts.numeric
        }
    }

    Text {
        id: percentLabel

        readonly property bool nearEmpty: root.visualPosition * root.effectiveDraggingWidth <= implicitWidth + 20

        anchors {
            verticalCenter: root.verticalCenter
            left: nearEmpty ? root.handle.left : root.left
            leftMargin: nearEmpty ? 14 : 8
        }
        text: root.percentText
        color: nearEmpty ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnPrimary
        font.family: Fonts.numeric
        font.pixelSize: NexusStyle.font.bodySmall
        font.weight: Font.Medium
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        z: 1

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on anchors.leftMargin {
            M3.SpatialAnim {
                speed: M3Motion.fast
                alwaysRunToEnd: true
            }
        }
    }

    MaterialSymbol {
        id: icon

        property bool nearFull: root.value >= 0.9

        anchors {
            verticalCenter: root.verticalCenter
            right: nearFull ? root.handle.right : root.right
            rightMargin: nearFull ? 14 : 8
        }
        text: root.materialSymbol
        iconSize: 20
        fill: 0
        color: nearFull ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on anchors.rightMargin {
            M3.SpatialAnim {
                speed: M3Motion.fast
                alwaysRunToEnd: true
            }
        }
    }

    MaterialSymbol {
        id: secondaryIcon

        visible: root.secondaryMaterialSymbol.length > 0
        property bool nearIcon: root.secondaryIconLocation - root.value <= 0.1 && root.secondaryIconLocation - root.value > (root.handleWidth + 8 - 14) / root.effectiveDraggingWidth

        anchors {
            verticalCenter: root.verticalCenter
            right: nearIcon ? root.handle.right : root.right
            rightMargin: nearIcon ? 14 : (1 - root.secondaryIconLocation) * root.effectiveDraggingWidth + root.rightPadding + 8
        }
        text: root.secondaryMaterialSymbol
        iconSize: 20
        fill: 0
        color: root.value >= root.secondaryIconLocation - 0.1 ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on anchors.rightMargin {
            M3.SpatialAnim {
                speed: M3Motion.fast
                alwaysRunToEnd: true
            }
        }
    }
}
