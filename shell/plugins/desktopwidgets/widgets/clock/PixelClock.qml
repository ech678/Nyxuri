// Fork & Trim: end4-pC modules/ii/background/widgets/clock/PixelClock.qml
// Layered expressive digit clock trimmed to Nexus tokens (zero Qt5Compat).
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui

Item {
    id: root

    property date currentTime: new Date()
    property bool useTwelveHour: false
    property bool vertical: true

    readonly property int hour24: currentTime.getHours()
    readonly property int hour12: ((hour24 + 11) % 12) + 1
    readonly property string hh: String(useTwelveHour ? hour12 : hour24).padStart(2, "0")
    readonly property string mm: String(currentTime.getMinutes()).padStart(2, "0")

    implicitWidth: vertical ? 240 : 380
    implicitHeight: vertical ? 228 : 132

    Item {
        id: stage

        anchors.centerIn: parent
        width: root.vertical ? 180 : 320
        height: root.vertical ? 190 : 96

        component DigitPair: Row {
            property string digits: "00"
            property color leadColor: Appearance.m3colors.m3primary
            property color trailColor: Appearance.m3colors.m3secondary

            spacing: -6

            Text {
                text: parent.digits.charAt(0)
                font.family: Fonts.systemClock
                font.pixelSize: NexusStyle.font.displayLarge
                font.weight: Font.Black
                color: parent.leadColor
                scale: 1.45
                transformOrigin: Item.Center
            }

            Text {
                text: parent.digits.charAt(1)
                font.family: Fonts.systemClock
                font.pixelSize: NexusStyle.font.displayLarge
                font.weight: Font.Black
                color: parent.trailColor
                scale: 1.45
                transformOrigin: Item.Center
            }
        }

        DigitPair {
            anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
            anchors.left: root.vertical ? undefined : parent.left
            anchors.top: root.vertical ? parent.top : undefined
            anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
            anchors.topMargin: root.vertical ? 12 : 0
            anchors.leftMargin: root.vertical ? 0 : 12
            digits: root.hh
            leadColor: Appearance.m3colors.m3primaryContainer
            trailColor: Appearance.m3colors.m3primary
        }

        Column {
            visible: !root.vertical
            anchors.centerIn: parent
            spacing: NexusStyle.spacing.small

            Rectangle {
                width: 10
                height: 10
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3tertiary
            }
            Rectangle {
                width: 10
                height: 10
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3tertiary
            }
        }

        DigitPair {
            anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
            anchors.right: root.vertical ? undefined : parent.right
            anchors.bottom: root.vertical ? parent.bottom : undefined
            anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
            anchors.bottomMargin: root.vertical ? 12 : 0
            anchors.rightMargin: root.vertical ? 0 : 12
            digits: root.mm
            leadColor: Appearance.m3colors.m3tertiary
            trailColor: Appearance.m3colors.m3secondary
        }
    }
}
