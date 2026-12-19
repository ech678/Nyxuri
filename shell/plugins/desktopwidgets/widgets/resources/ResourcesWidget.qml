// Fork & Trim: end4-pC modules/ii/background/widgets/resources/ResourcesWidget.qml
// Wired to Nyxuri SystemMonitorService (leased by DesktopWidgetState) & Battery.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property bool vertical: widgetConfig.vertical === true
    readonly property real cpuVal: {
        const v = Number(SystemMonitorService.cpu.usagePercent);
        return isFinite(v) ? Math.max(0, Math.min(1, v / 100)) : 0;
    }
    readonly property real memVal: {
        const v = Number(SystemMonitorService.memory.usagePercent);
        return isFinite(v) ? Math.max(0, Math.min(1, v / 100)) : 0;
    }
    readonly property real diskVal: {
        const disks = SystemMonitorService.disks || [];
        if (disks.length === 0)
            return 0;
        const v = Number(disks[0].usagePercent);
        return isFinite(v) ? Math.max(0, Math.min(1, v / 100)) : 0;
    }
    readonly property var metrics: {
        const out = [
            { label: I18n.tr("CPU"), icon: "memory", value: root.cpuVal, col: Appearance.m3colors.m3primary },
            { label: I18n.tr("RAM"), icon: "memory_alt", value: root.memVal, col: Appearance.m3colors.m3secondary },
            { label: I18n.tr("Disk"), icon: "hard_drive", value: root.diskVal, col: Appearance.m3colors.m3tertiary }
        ];
        if (Battery.available) {
            out.push({
                label: I18n.tr("Bat"),
                icon: Battery.isCharging ? "battery_charging_full" : "battery_std",
                value: Math.max(0, Math.min(1, Battery.percentage)),
                col: Appearance.m3colors.m3primary
            });
        }
        return out;
    }

    implicitWidth: vertical ? 176 : (metrics.length * 72 + NexusStyle.padding.large * 2)
    implicitHeight: vertical ? (metrics.length * 42 + NexusStyle.padding.large * 2) : 112

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.medium
        columns: root.vertical ? 1 : root.metrics.length
        columnSpacing: NexusStyle.spacing.small
        rowSpacing: NexusStyle.spacing.small

        Repeater {
            model: root.metrics

            delegate: Item {
                required property var modelData

                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    visible: root.vertical
                    anchors.fill: parent
                    spacing: NexusStyle.spacing.small

                    MaterialSymbol {
                        text: modelData.icon
                        iconSize: NexusStyle.icon.small
                        color: modelData.col
                    }

                    StyledText {
                        Layout.preferredWidth: 36
                        text: modelData.label
                        font.pixelSize: NexusStyle.font.labelMedium
                        color: Appearance.m3colors.m3onSurface
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 8
                        radius: NexusStyle.rounding.full
                        color: Appearance.m3colors.m3surfaceContainerHighest

                        Rectangle {
                            width: parent.width * modelData.value
                            height: parent.height
                            radius: parent.radius
                            color: modelData.col
                        }
                    }

                    StyledText {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(modelData.value * 100) + "%"
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSurfaceVariant
                    }
                }

                ColumnLayout {
                    visible: !root.vertical
                    anchors.centerIn: parent
                    spacing: 2

                    CircularProgress {
                        Layout.alignment: Qt.AlignHCenter
                        implicitSize: 44
                        value: modelData.value
                        colPrimary: modelData.col
                        colSecondary: Appearance.m3colors.m3surfaceContainerHighest

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: modelData.icon
                            iconSize: 16
                            color: modelData.col
                        }
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Math.round(modelData.value * 100) + "%"
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.labelMedium
                        font.weight: NexusStyle.font.labelMediumWeight
                        color: Appearance.m3colors.m3onSurface
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.label
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSurfaceVariant
                    }
                }
            }
        }
    }
}
