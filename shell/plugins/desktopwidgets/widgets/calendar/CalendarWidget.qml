// Fork & Trim: end4-pC modules/ii/background/widgets/calendar/CalendarWidget.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property bool compact: String(widgetConfig.sizeMode || "2x2") === "1x1"
    property int monthShift: 0
    property date today: new Date()

    readonly property date viewingDate: {
        const d = new Date(root.today.getFullYear(), root.today.getMonth() + root.monthShift, 1);
        return d;
    }

    readonly property var weekDays: [
        I18n.tr("Mon"), I18n.tr("Tue"), I18n.tr("Wed"),
        I18n.tr("Thu"), I18n.tr("Fri"), I18n.tr("Sat"), I18n.tr("Sun")
    ]

    readonly property var cells: {
        const year = root.viewingDate.getFullYear();
        const month = root.viewingDate.getMonth();
        const first = new Date(year, month, 1);
        const startOffset = (first.getDay() + 6) % 7;
        const daysInMonth = new Date(year, month + 1, 0).getDate();
        const daysInPrev = new Date(year, month, 0).getDate();
        const out = [];
        for (let i = 0; i < startOffset; ++i)
            out.push({ day: daysInPrev - startOffset + i + 1, current: false, today: false });
        for (let d = 1; d <= daysInMonth; ++d) {
            const isToday = root.monthShift === 0
                && d === root.today.getDate()
                && month === root.today.getMonth()
                && year === root.today.getFullYear();
            out.push({ day: d, current: true, today: isToday });
        }
        let nextDay = 1;
        while (out.length < 42)
            out.push({ day: nextDay++, current: false, today: false });
        return out;
    }

    implicitWidth: root.compact ? 148 : 276
    implicitHeight: root.compact ? 148 : 268

    Timer {
        id: dayTimer

        interval: 60000
        repeat: true
        running: true
        onTriggered: root.today = new Date()
    }

    Component.onDestruction: dayTimer.stop()

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3primaryContainer
    }

    // Compact 1x1 today tile
    ColumnLayout {
        anchors.centerIn: parent
        visible: root.compact
        spacing: NexusStyle.spacing.extraSmall

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(root.today, "MMM").toUpperCase()
            font.pixelSize: NexusStyle.font.labelLarge
            font.weight: NexusStyle.font.labelLargeWeight
            color: Appearance.m3colors.m3primary
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: String(root.today.getDate())
            font.pixelSize: NexusStyle.font.displayMedium
            font.weight: Font.Bold
            color: Appearance.m3colors.m3onPrimaryContainer
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(root.today, "dddd")
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.m3colors.m3onPrimaryContainer
            opacity: 0.78
        }
    }

    // Standard 2x2 monthly grid
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.large
        visible: !root.compact
        spacing: NexusStyle.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.extraSmall

            StyledText {
                Layout.fillWidth: true
                text: Qt.formatDateTime(root.viewingDate, "MMMM yyyy")
                font.pixelSize: NexusStyle.font.titleMedium
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onPrimaryContainer
                elide: Text.ElideRight
            }

            IconButton {
                controlSize: 28
                iconSize: 16
                iconName: "chevron_left"
                iconColor: Appearance.m3colors.m3onPrimaryContainer
                onClicked: root.monthShift -= 1
            }

            IconButton {
                controlSize: 28
                iconSize: 16
                iconName: "today"
                visible: root.monthShift !== 0
                iconColor: Appearance.m3colors.m3primary
                onClicked: root.monthShift = 0
            }

            IconButton {
                controlSize: 28
                iconSize: 16
                iconName: "chevron_right"
                iconColor: Appearance.m3colors.m3onPrimaryContainer
                onClicked: root.monthShift += 1
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            rowSpacing: 2
            columnSpacing: 2

            Repeater {
                model: root.weekDays

                delegate: StyledText {
                    required property string modelData

                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.slice(0, 2)
                    font.pixelSize: NexusStyle.font.labelSmall
                    color: Appearance.m3colors.m3primary
                }
            }

            Repeater {
                model: root.cells

                delegate: Rectangle {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: NexusStyle.rounding.full
                    color: modelData.today ? Appearance.m3colors.m3primary : "transparent"

                    StyledText {
                        anchors.centerIn: parent
                        text: String(modelData.day)
                        font.pixelSize: NexusStyle.font.labelSmall
                        font.weight: modelData.today ? Font.Bold : Font.Normal
                        color: modelData.today
                            ? Appearance.m3colors.m3onPrimary
                            : (modelData.current
                                ? Appearance.m3colors.m3onPrimaryContainer
                                : Appearance.applyAlpha(Appearance.m3colors.m3onPrimaryContainer, 0.35))
                    }
                }
            }
        }
    }
}
