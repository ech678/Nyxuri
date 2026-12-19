// Fork & Trim: end4-pC modules/ii/background/widgets/clock/DigitalClock.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

Item {
    id: root

    property date currentTime: new Date()
    property bool useTwelveHour: false
    property bool showDate: true
    property bool vertical: false

    readonly property int hour24: currentTime.getHours()
    readonly property int hour12: ((hour24 + 11) % 12) + 1
    readonly property string hourText: String(useTwelveHour ? hour12 : hour24).padStart(2, "0")
    readonly property string minuteText: String(currentTime.getMinutes()).padStart(2, "0")
    readonly property string periodText: hour24 >= 12 ? "PM" : "AM"
    readonly property string dateText: Qt.formatDateTime(currentTime, "ddd, MMM d")

    implicitWidth: contentCol.implicitWidth + NexusStyle.padding.large * 2
    implicitHeight: contentCol.implicitHeight + NexusStyle.padding.medium * 2

    ColumnLayout {
        id: contentCol

        anchors.centerIn: parent
        spacing: NexusStyle.spacing.extraSmall

        GridLayout {
            Layout.alignment: Qt.AlignHCenter
            columns: root.vertical ? 1 : 3
            columnSpacing: NexusStyle.spacing.extraSmall
            rowSpacing: -NexusStyle.spacing.small

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.hourText
                font.family: Fonts.systemClock
                font.pixelSize: NexusStyle.font.displayLarge
                font.weight: Font.Medium
                color: Appearance.m3colors.m3onSurface
            }

            StyledText {
                visible: !root.vertical
                Layout.alignment: Qt.AlignVCenter
                text: ":"
                font.family: Fonts.systemClock
                font.pixelSize: NexusStyle.font.displayMedium
                color: Appearance.m3colors.m3primary
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.minuteText
                font.family: Fonts.systemClock
                font.pixelSize: NexusStyle.font.displayLarge
                font.weight: Font.Medium
                color: Appearance.m3colors.m3primary
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: NexusStyle.spacing.small
            visible: root.showDate || root.useTwelveHour

            StyledText {
                visible: root.showDate
                text: root.dateText
                font.pixelSize: NexusStyle.font.titleSmall
                color: Appearance.m3colors.m3onSurfaceVariant
            }

            Rectangle {
                visible: root.useTwelveHour
                width: periodLabel.implicitWidth + NexusStyle.padding.small * 2
                height: periodLabel.implicitHeight + NexusStyle.padding.extraSmall
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3primaryContainer

                StyledText {
                    id: periodLabel

                    anchors.centerIn: parent
                    text: root.periodText
                    font.pixelSize: NexusStyle.font.labelSmall
                    color: Appearance.m3colors.m3onPrimaryContainer
                }
            }
        }
    }
}
