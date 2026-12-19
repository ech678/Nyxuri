// Fork & Trim: end4-pC modules/ii/background/widgets/timers/TimerWidget.qml
// Wired directly to Nyxuri TimerState singleton.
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

    implicitWidth: vertical ? 176 : 316
    implicitHeight: vertical ? 248 : 124

    component TimerTile: Rectangle {
        id: tile

        property string iconName: "timer"
        property string valueText: "00:00"
        property string labelText: ""
        property bool activeRunning: false
        property color containerColor: Appearance.m3colors.m3primaryContainer
        property color accentColor: Appearance.m3colors.m3primary
        property color onContainerColor: Appearance.m3colors.m3onPrimaryContainer
        property color onAccentColor: Appearance.m3colors.m3onPrimary

        signal toggleRequested
        signal resetRequested

        radius: NexusStyle.rounding.extraLarge
        color: root.showSurface ? tile.containerColor : Appearance.applyAlpha(tile.containerColor, 0.85)
        border.width: root.showSurface ? 1 : 0
        border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.35)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.medium
            spacing: NexusStyle.spacing.extraSmall

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    text: tile.labelText
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: NexusStyle.font.labelMediumWeight
                    color: tile.onContainerColor
                    opacity: 0.82
                }

                IconButton {
                    controlSize: 28
                    iconSize: 16
                    iconName: "restart_alt"
                    iconColor: tile.onContainerColor
                    tooltipText: I18n.tr("Reset")
                    onClicked: tile.resetRequested()
                }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: tile.valueText
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.headlineSmall
                    font.weight: NexusStyle.font.headlineWeight
                    color: tile.onContainerColor
                }

                IconButton {
                    controlSize: 36
                    iconSize: 20
                    variant: "filled"
                    normalContainerColor: tile.accentColor
                    iconColor: tile.onAccentColor
                    iconName: tile.activeRunning ? "pause" : tile.iconName
                    tooltipText: tile.activeRunning ? I18n.tr("Pause") : I18n.tr("Start")
                    onClicked: tile.toggleRequested()
                }
            }
        }
    }

    GridLayout {
        anchors.fill: parent
        columns: root.vertical ? 1 : 2
        columnSpacing: NexusStyle.spacing.small
        rowSpacing: NexusStyle.spacing.small

        TimerTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            iconName: "play_arrow"
            labelText: TimerState.pomodoroBreak ? I18n.tr("Break") : I18n.tr("Focus")
            valueText: TimerState.clockText(TimerState.pomodoroSecondsLeft)
            activeRunning: TimerState.pomodoroRunning
            containerColor: Appearance.m3colors.m3primaryContainer
            accentColor: Appearance.m3colors.m3primary
            onContainerColor: Appearance.m3colors.m3onPrimaryContainer
            onAccentColor: Appearance.m3colors.m3onPrimary
            onToggleRequested: TimerState.togglePomodoro()
            onResetRequested: TimerState.resetPomodoro()
        }

        TimerTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            iconName: "av_timer"
            labelText: I18n.tr("Stopwatch")
            valueText: TimerState.stopwatchText(TimerState.stopwatchTime)
            activeRunning: TimerState.stopwatchRunning
            containerColor: Appearance.m3colors.m3secondaryContainer
            accentColor: Appearance.m3colors.m3secondary
            onContainerColor: Appearance.m3colors.m3onSecondaryContainer
            onAccentColor: Appearance.m3colors.m3onSecondary
            onToggleRequested: TimerState.toggleStopwatch()
            onResetRequested: TimerState.stopwatchReset()
        }
    }
}
