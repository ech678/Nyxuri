import QtQuick
import QtQuick.Layouts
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
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: M3Tokens.dp(200)
            implicitHeight: M3Tokens.dp(200)
            readonly property real value: TimerState.pomodoroLapDuration > 0 ? TimerState.pomodoroSecondsLeft / TimerState.pomodoroLapDuration : 0
            readonly property real lineWidth: M3Tokens.dp(8)
            onValueChanged: ringCanvas.requestPaint()

            Canvas {
                id: ringCanvas
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const lw = parent.lineWidth;
                    const r = Math.min(width, height) / 2 - lw / 2;
                    const cx = width / 2;
                    const cy = height / 2;
                    ctx.lineWidth = lw;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = M3Tokens.color.m3secondaryContainer;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                    ctx.stroke();
                    ctx.strokeStyle = M3Tokens.color.m3primary;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0, Math.min(1, parent.value)));
                    ctx.stroke();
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
