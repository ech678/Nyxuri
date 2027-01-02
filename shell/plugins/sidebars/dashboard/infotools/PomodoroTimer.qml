import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.commons
import qs.services
import qs.services.shell
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            id: ringHost
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: M3Tokens.dp(200)
            implicitHeight: M3Tokens.dp(200)
            readonly property real value: TimerState.pomodoroLapDuration > 0 ? Math.max(0, Math.min(1, TimerState.pomodoroSecondsLeft / TimerState.pomodoroLapDuration)) : 0
            readonly property real lineWidth: M3Tokens.dp(8)
            readonly property real arcRadius: Math.max(1, Math.min(width, height) / 2 - lineWidth / 2)

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: M3Tokens.color.m3secondaryContainer
                    strokeWidth: ringHost.lineWidth
                    capStyle: ShapePath.RoundCap

                    PathAngleArc {
                        centerX: ringHost.width / 2
                        centerY: ringHost.height / 2
                        radiusX: ringHost.arcRadius
                        radiusY: ringHost.arcRadius
                        startAngle: 0
                        sweepAngle: 360
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: M3Tokens.color.m3primary
                    strokeWidth: ringHost.lineWidth
                    capStyle: ShapePath.RoundCap

                    PathAngleArc {
                        centerX: ringHost.width / 2
                        centerY: ringHost.height / 2
                        radiusX: ringHost.arcRadius
                        radiusY: ringHost.arcRadius
                        startAngle: -90
                        sweepAngle: 360 * ringHost.value
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0

                M3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    role: "displaySmall"
                    fontKind: "numeric"
                    text: {
                        const minutes = Math.floor(TimerState.pomodoroSecondsLeft / 60).toString().padStart(2, "0");
                        const seconds = Math.floor(TimerState.pomodoroSecondsLeft % 60).toString().padStart(2, "0");
                        return `${minutes}:${seconds}`;
                    }
                    color: M3Tokens.color.m3onSurface
                }

                M3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    role: "bodyMedium"
                    text: TimerState.pomodoroLongBreak ? I18n.tr("Long break") : TimerState.pomodoroBreak ? I18n.tr("Break") : I18n.tr("Focus")
                    color: M3Tokens.color.m3onSurfaceVariant
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitWidth: M3Tokens.dp(36)
                implicitHeight: M3Tokens.dp(36)
                radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                color: BlurService.opaqueBackgroundColor(M3Tokens.color.m3surfaceContainer)

                M3.Label {
                    anchors.centerIn: parent
                    role: "bodyMedium"
                    fontKind: "numeric"
                    text: String(TimerState.pomodoroCycle + 1)
                    color: M3Tokens.color.m3onSurface
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: M3Tokens.spacing.small

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(92)
                variant: TimerState.pomodoroRunning ? "tonal" : "filled"
                text: TimerState.pomodoroRunning ? I18n.tr("Pause") : TimerState.pomodoroSecondsLeft === TimerState.pomodoroLapDuration ? I18n.tr("Start") : I18n.tr("Resume")
                accessibleName: TimerState.pomodoroRunning ? I18n.tr("Pause Pomodoro") : I18n.tr("Start Pomodoro")
                onClicked: TimerState.togglePomodoro()
            }

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(92)
                variant: "tonal"
                tone: "error"
                enabled: TimerState.pomodoroSecondsLeft < TimerState.pomodoroLapDuration || TimerState.pomodoroCycle > 0 || TimerState.pomodoroBreak
                text: I18n.tr("Reset")
                accessibleName: I18n.tr("Reset Pomodoro")
                onClicked: TimerState.resetPomodoro()
            }
        }
    }
}
