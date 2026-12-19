// Fork & Trim: end4-pC modules/ii/background/widgets/worldclock/WorldClockWidget.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    property date now: new Date()
    readonly property bool vertical: widgetConfig.vertical === true
    readonly property int maxCount: Math.max(1, Math.min(4, Number(widgetConfig.clockCount) || 4))
    readonly property var zones: {
        const raw = String(widgetConfig.timezonesText || "Asia/Shanghai, Asia/Tokyo, Europe/London, America/New_York");
        return raw.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, root.maxCount);
    }

    function cityLabel(tz) {
        const parts = String(tz || "").split("/");
        return parts[parts.length - 1].replace(/_/g, " ");
    }

    function timeInZone(tz, dateObj) {
        try {
            return new Intl.DateTimeFormat(undefined, {
                timeZone: tz,
                hour: "2-digit",
                minute: "2-digit",
                hour12: false
            }).format(dateObj);
        } catch (e) {
            return "--:--";
        }
    }

    function dayInZone(tz, dateObj) {
        try {
            return new Intl.DateTimeFormat(undefined, {
                timeZone: tz,
                weekday: "short"
            }).format(dateObj);
        } catch (e) {
            return "";
        }
    }

    implicitWidth: vertical ? 210 : Math.max(240, zones.length > 1 ? 288 : 160)
    implicitHeight: vertical ? Math.max(96, zones.length * 60 + NexusStyle.padding.large * 2) : (zones.length > 2 ? 196 : 112)

    Timer {
        id: clockTimer

        interval: 15000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    Component.onDestruction: clockTimer.stop()

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.medium
        columns: root.vertical ? 1 : (root.zones.length > 1 ? 2 : 1)
        columnSpacing: NexusStyle.spacing.small
        rowSpacing: NexusStyle.spacing.small

        Repeater {
            model: root.zones

            delegate: Rectangle {
                required property string modelData

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: NexusStyle.rounding.large
                color: Appearance.m3colors.m3surfaceContainerHighest

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: NexusStyle.padding.small
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true

                        StyledText {
                            Layout.fillWidth: true
                            text: root.cityLabel(modelData)
                            font.pixelSize: NexusStyle.font.labelMedium
                            font.weight: NexusStyle.font.labelMediumWeight
                            color: Appearance.m3colors.m3primary
                            elide: Text.ElideRight
                        }

                        StyledText {
                            text: root.dayInZone(modelData, root.now)
                            font.pixelSize: NexusStyle.font.labelSmall
                            color: Appearance.m3colors.m3onSurfaceVariant
                        }
                    }

                    StyledText {
                        text: root.timeInZone(modelData, root.now)
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.headlineSmall
                        font.weight: NexusStyle.font.headlineWeight
                        color: Appearance.m3colors.m3onSurface
                    }
                }
            }
        }
    }
}
