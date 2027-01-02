pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Two-line expressive segmented nav row (Android 16 QPR1 capsule on M3Tokens):
// inherits ConnectedRect's 28dp outer / 4dp inner corners; active row morphs
// into a full capsule pill while adjacent rows softly round their meeting edge
// to 28dp (avoiding a harsh triangular notch); press compresses to 20dp.
// Circular icon badge flips tonal fill + outlined → filled symbol on selection.
ConnectedRect {
    id: root

    property bool active: false
    property bool highlighted: false
    property string title: ""
    property string description: ""
    property string icon: ""

    signal activated
    signal hoverEntered

    Layout.fillWidth: true
    implicitHeight: rowContent.implicitHeight + M3Tokens.padding.large * 2
    interactive: true
    pressed: rowPress.pressed
    surfaceColor: root.active
        ? M3Tokens.color.m3secondaryContainer
        : (M3Tokens.material.globalTranslucent
            ? Qt.alpha(M3Tokens.color.m3surfaceContainerHigh, 0.58)
            : M3Tokens.color.m3surfaceContainerHigh)
    uniformRadius: rowPress.pressed ? M3Tokens.shape.largeIncreased : (root.active ? M3Tokens.shape.full : -1)

    M3.StateLayer {
        id: stateLayer

        anchors.fill: parent
        color: root.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
        hovered: rowPress.containsMouse || root.highlighted
        pressed: rowPress.pressed
    }

    MouseArea {
        id: rowPress

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hoverEntered()
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.activated()
    }

    RowLayout {
        id: rowContent

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large
        spacing: M3Tokens.spacing.medium

        Rectangle {
            id: badge

            Layout.fillHeight: true
            Layout.topMargin: -1
            Layout.bottomMargin: -1
            implicitWidth: height
            radius: M3Tokens.shape.full
            color: root.active ? M3Tokens.color.m3primary : M3Tokens.color.m3secondaryContainer

            Behavior on color {
                M3.ColorAnim {
                    speed: M3Motion.fast
                }
            }

            MaterialSymbol {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 1
                iconSize: M3Tokens.size.iconM
                fill: root.active ? 1 : 0
                grade: root.active ? 25 : 0
                animateFill: true
                text: root.icon
                color: root.active ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSecondaryContainer

                Behavior on color {
                    M3.ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.title
                color: root.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: root.active ? M3Tokens.type.emphasized.bodyMedium.weight : M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight

                Behavior on color {
                    M3.ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.description
                color: root.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight

                Behavior on color {
                    M3.ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }
    }
}
