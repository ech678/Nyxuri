pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import qs.ui.containers

Item {
    id: root

    function mainTime(value) {
        const totalSeconds = Math.floor(value) / 100;
        const minutes = Math.floor(totalSeconds / 60).toString().padStart(2, "0");
        const seconds = Math.floor(totalSeconds % 60).toString().padStart(2, "0");
        return `${minutes}:${seconds}`;
    }

    function centiseconds(value) {
        return (Math.floor(value) % 100).toString().padStart(2, "0");
    }

    Item {
        anchors.fill: parent
        anchors.topMargin: M3Tokens.padding.small
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large

        RowLayout {
            id: elapsedIndicator
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: controlButtons.left
            anchors.leftMargin: M3Tokens.dp(6)
            spacing: 0

            states: State {
                name: "hasLaps"
                when: TimerService.stopwatchLaps.length > 0

                AnchorChanges {
                    target: elapsedIndicator
                    anchors.top: parent.top
                    anchors.verticalCenter: undefined
                    anchors.left: controlButtons.left
                }
            }

            transitions: Transition {
                AnchorAnimation {
                    duration: M3Motion.effectsSpec(M3Motion.normal).duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: M3Motion.effectsSpec(M3Motion.normal).bezierCurve
                }
            }

            M3.Label {
                role: "displaySmall"
                fontKind: "numeric"
                text: root.mainTime(TimerService.stopwatchTime)
                color: M3Tokens.color.m3onSurface
            }

            M3.Label {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: M3Tokens.dp(7)
                role: "titleLarge"
                fontKind: "numeric"
                text: `:${root.centiseconds(TimerService.stopwatchTime)}`
                color: M3Tokens.color.m3onSurfaceVariant
            }
        }

        StyledListView {
            id: lapsList
            anchors.top: elapsedIndicator.bottom
            anchors.bottom: controlButtons.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.bottomMargin: 16
            spacing: M3Tokens.spacing.extraSmall
            popin: true
            animateMovement: true
            opacity: TimerService.stopwatchLaps.length > 0 ? 1 : 0

            Behavior on opacity {
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }

            model: ScriptModel {
                values: TimerService.stopwatchLaps.map((value, index, values) => values[values.length - 1 - index])
            }

            delegate: Rectangle {
                id: lapItem
                required property int index
                required property var modelData

                readonly property int horizontalPadding: M3Tokens.dp(10)
                readonly property int verticalPadding: M3Tokens.dp(6)
                readonly property int originalIndex: TimerService.stopwatchLaps.length - index - 1
                readonly property real previousLap: originalIndex > 0 ? TimerService.stopwatchLaps[originalIndex - 1] : 0

                width: ListView.view.width
                implicitHeight: lapRow.implicitHeight + verticalPadding * 2
                radius: M3Tokens.shape.small
                color: BlurService.opaqueBackgroundColor(M3Tokens.color.m3surfaceContainer)

                RowLayout {
                    id: lapRow
                    anchors.fill: parent
                    anchors.leftMargin: lapItem.horizontalPadding
                    anchors.rightMargin: lapItem.horizontalPadding
                    anchors.topMargin: lapItem.verticalPadding
                    anchors.bottomMargin: lapItem.verticalPadding

                    M3.Label {
                        role: "bodySmall"
                        fontKind: "numeric"
                        text: `${TimerService.stopwatchLaps.length - lapItem.index}.`
                        color: M3Tokens.color.m3onSurfaceVariant
                    }

                    M3.Label {
                        role: "bodySmall"
                        fontKind: "numeric"
                        text: `${root.mainTime(lapItem.modelData)}.${root.centiseconds(lapItem.modelData)}`
                        color: M3Tokens.color.m3onSurface
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Label {
                        role: "labelSmall"
                        fontKind: "numeric"
                        text: {
                            const delta = lapItem.modelData - lapItem.previousLap;
                            const main = root.mainTime(delta);
                            const shortened = main.startsWith("00:") ? main.slice(3) : main;
                            return `+${shortened}.${root.centiseconds(delta)}`;
                        }
                        color: M3Tokens.color.m3primary
                    }
                }
            }
        }

        RowLayout {
            id: controlButtons
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: M3Tokens.dp(6)
            spacing: M3Tokens.spacing.small

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(92)
                variant: TimerService.stopwatchRunning ? "tonal" : "filled"
                text: TimerService.stopwatchRunning ? I18n.tr("Pause") : TimerService.stopwatchTime === 0 ? I18n.tr("Start") : I18n.tr("Resume")
                accessibleName: TimerService.stopwatchRunning ? I18n.tr("Pause stopwatch") : I18n.tr("Start stopwatch")
                onClicked: TimerService.toggleStopwatch()
            }

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(92)
                variant: "tonal"
                tone: TimerService.stopwatchRunning ? "default" : "error"
                enabled: TimerService.stopwatchTime > 0 || TimerService.stopwatchLaps.length > 0
                text: TimerService.stopwatchRunning ? I18n.tr("Lap") : I18n.tr("Reset")
                accessibleName: TimerService.stopwatchRunning ? I18n.tr("Record lap") : I18n.tr("Reset stopwatch")
                onClicked: {
                    if (TimerService.stopwatchRunning)
                        TimerService.stopwatchRecordLap();
                    else
                        TimerService.stopwatchReset();
                }
            }
        }
    }
}
