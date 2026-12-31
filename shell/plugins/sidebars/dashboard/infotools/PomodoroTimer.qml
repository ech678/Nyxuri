import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ToolCircularProgress {
            Layout.alignment: Qt.AlignHCenter
            implicitSize: M3Tokens.dp(200)
            lineWidth: M3Tokens.dp(8)
            value: TimerService.pomodoroLapDuration > 0 ? TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration : 0
            enableAnimation: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0

                M3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    role: "displaySmall"
                    fontKind: "numeric"
                    text: {
                        const minutes = Math.floor(TimerService.pomodoroSecondsLeft / 60).toString().padStart(2, "0");
                        const seconds = Math.floor(TimerService.pomodoroSecondsLeft % 60).toString().padStart(2, "0");
                        return `${minutes}:${seconds}`;
                    }
                    color: M3Tokens.color.m3onSurface
                }

                M3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    role: "bodyMedium"
                    text: TimerService.pomodoroLongBreak ? I18n.tr("Long break") : TimerService.pomodoroBreak ? I18n.tr("Break") : I18n.tr("Focus")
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
                    text: String(TimerService.pomodoroCycle + 1)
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
                variant: TimerService.pomodoroRunning ? "tonal" : "filled"
                text: TimerService.pomodoroRunning ? I18n.tr("Pause") : TimerService.pomodoroSecondsLeft === TimerService.pomodoroLapDuration ? I18n.tr("Start") : I18n.tr("Resume")
                accessibleName: TimerService.pomodoroRunning ? I18n.tr("Pause Pomodoro") : I18n.tr("Start Pomodoro")
                onClicked: TimerService.togglePomodoro()
            }

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(92)
                variant: "tonal"
                tone: "error"
                enabled: TimerService.pomodoroSecondsLeft < TimerService.pomodoroLapDuration || TimerService.pomodoroCycle > 0 || TimerService.pomodoroBreak
                text: I18n.tr("Reset")
                accessibleName: I18n.tr("Reset Pomodoro")
                onClicked: TimerService.resetPomodoro()
            }
        }
    }
}
