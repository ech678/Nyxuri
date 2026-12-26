pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import "CalendarLayout.js" as CalendarLayout
import "../../../../commons/DateFormat.js" as DateFormat
import qs.commons.i18n

Item {
    id: root

    property int monthShift: 0
    property bool compact: false
    readonly property date viewingDate: CalendarLayout.getDateInXMonthsTime(monthShift)
    readonly property var calendarLayout: CalendarLayout.getCalendarLayout(viewingDate, monthShift === 0)
    readonly property var weekDays: DateFormat.calendarWeekdays(I18nService.language)
    readonly property int rowHeight: root.compact ? M3Tokens.dp(32) : M3Tokens.dp(38)
    readonly property int daySize: root.compact ? M3Tokens.dp(30) : M3Tokens.dp(38)

    function monthTitle(date) {
        return DateFormat.monthTitle(date, I18nService.language, Qt.locale());
    }

    implicitHeight: calendarColumn.implicitHeight + (root.compact ? M3Tokens.padding.extraSmall * 2 : M3Tokens.padding.small * 2)
    focus: true

    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier)
            return;
        if (event.key === Qt.Key_PageDown) {
            root.monthShift += 1;
            event.accepted = true;
        } else if (event.key === Qt.Key_PageUp) {
            root.monthShift -= 1;
            event.accepted = true;
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.monthShift -= 1;
            else if (event.angleDelta.y < 0)
                root.monthShift += 1;
        }
    }

    ColumnLayout {
        id: calendarColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        anchors.leftMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        anchors.rightMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        spacing: root.compact ? M3Tokens.dp(2) : M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.dp(4)

            M3.Button {
                size: "xs"
                variant: "text"
                text: `${root.monthShift !== 0 ? "• " : ""}${root.monthTitle(root.viewingDate)}`
                onClicked: root.monthShift = 0

                PopupToolTip {
                    text: I18n.tr("Jump to current month")
                    extraVisibleCondition: root.monthShift !== 0 && parent.hovered
                }
            }

            Item {
                Layout.fillWidth: true
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: "chevron_left"
                accessibleName: I18n.tr("Previous month")
                onClicked: root.monthShift -= 1
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: "chevron_right"
                accessibleName: I18n.tr("Next month")
                onClicked: root.monthShift += 1
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            Repeater {
                model: root.weekDays

                delegate: Item {
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: M3Tokens.dp(26)

                    M3.Label {
                        anchors.centerIn: parent
                        role: "labelSmall"
                        emphasized: true
                        text: parent.modelData
                        color: M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }
        }

        Repeater {
            model: 6

            delegate: RowLayout {
                id: weekRow
                required property int index
                readonly property int weekIndex: index
                Layout.fillWidth: true
                spacing: 0

                Repeater {
                    model: 7

                    delegate: Item {
                        required property int index
                        readonly property var cell: root.calendarLayout[weekRow.weekIndex][index]
                        Layout.fillWidth: true
                        implicitHeight: root.rowHeight

                        DayButton {
                            anchors.centerIn: parent
                            day: String(parent.cell.day)
                            todayState: parent.cell.today
                        }
                    }
                }
            }
        }
    }

    component DayButton: M3.Surface {
        id: dayButton
        property string day: ""
        property int todayState: 0

        implicitWidth: root.daySize
        implicitHeight: root.daySize
        radius: M3Tokens.resolvedRadius(dayButton.todayState === 1 ? M3Tokens.shape.full : M3Tokens.shape.small, width, height)
        animateRadius: false
        surfaceColor: dayButton.todayState === 1 ? M3Tokens.color.m3primary : "transparent"

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            radius: dayButton.radius
            hovered: pointer.containsMouse
            pressed: pointer.pressed
            color: dayButton.todayState === 1 ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
        }

        M3.Label {
            anchors.centerIn: parent
            role: root.compact ? "labelMedium" : "bodyMedium"
            emphasized: dayButton.todayState === 1
            fontKind: "numeric"
            text: dayButton.day
            color: dayButton.todayState === 1
                ? M3Tokens.color.m3onPrimary
                : (dayButton.todayState === 0 ? M3Tokens.color.m3onSurface : M3Tokens.color.m3outlineVariant)
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
            onReleased: stateLayer.finishRipple()
            onCanceled: stateLayer.clearRipple()
        }
    }
}
