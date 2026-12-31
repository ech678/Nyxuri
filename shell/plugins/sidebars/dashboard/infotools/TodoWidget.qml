pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.shell
import qs.commons.i18n
import qs.ui.containers

// Clean M3 Expressive To-do widget inside Planner card.
// Replaces the stacked ButtonGroup + floating FAB with a crisp 36dp header:
//   "To-do" | spacer | compact "Completed (N)" toggle button | inline "+" button.
Item {
    id: root

    property bool showAddDialog: false
    property bool showCompleted: false
    readonly property int dialogMargins: M3Tokens.padding.large
    readonly property var unfinishedTasks: TodoService.list.map((item, index) => Object.assign({}, item, { "originalIndex": index })).filter(item => !item.done)
    readonly property var completedTasks: TodoService.list.map((item, index) => Object.assign({}, item, { "originalIndex": index })).filter(item => item.done)

    focus: true

    function addTask() {
        if (!TodoService.addTask(todoInput.text))
            return;
        todoInput.clear();
        root.showAddDialog = false;
        root.showCompleted = false;
    }

    onShowAddDialogChanged: {
        if (showAddDialog) {
            Qt.callLater(() => todoInput.focusInput());
        } else {
            todoInput.clear();
            Qt.callLater(() => root.forceActiveFocus());
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_N) {
            root.showAddDialog = true;
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape && root.showAddDialog) {
            root.showAddDialog = false;
            event.accepted = true;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: M3Tokens.spacing.small

        // Crisp 36dp card header (zero nested ButtonGroup, zero floating FAB)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(36)
            spacing: M3Tokens.spacing.small

            M3.Label {
                role: "titleSmall"
                emphasized: true
                text: I18n.tr("To-do")
                color: M3Tokens.color.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            M3.Button {
                size: "xs"
                variant: root.showCompleted ? "tonal" : "text"
                icon: root.showCompleted ? "check" : ""
                text: root.completedTasks.length > 0
                    ? (I18n.tr("Completed") + " (" + root.completedTasks.length + ")")
                    : I18n.tr("Completed")
                accessibleName: I18n.tr("Completed")
                onClicked: root.showCompleted = !root.showCompleted
            }

            M3.IconButton {
                size: "xs"
                variant: "tonal"
                icon: "add"
                accessibleName: I18n.tr("Add task")
                onClicked: root.showAddDialog = true

                PopupToolTip {
                    text: I18n.tr("Add task")
                    extraVisibleCondition: parent.hovered
                }
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: TodoService.saveError !== ""
            tone: "error"
            message: I18n.tr("Tasks could not be saved; changes will be lost on restart")
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TaskList {
                anchors.fill: parent
                listBottomPadding: M3Tokens.spacing.small
                emptyPlaceholderIcon: root.showCompleted ? "checklist" : "check_circle"
                emptyPlaceholderText: root.showCompleted ? I18n.tr("Completed tasks will appear here") : I18n.tr("Nothing here yet")
                taskList: root.showCompleted ? root.completedTasks : root.unfinishedTasks
            }
        }
    }

    // Inline add-task modal overlay
    Item {
        z: 20
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.showAddDialog ? 1 : 0

        Behavior on opacity {
            enabled: M3Motion.activeFor(root)
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: M3Tokens.shape.large
            color: Qt.alpha(M3Tokens.color.m3scrim, 0.45)

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                onClicked: root.showAddDialog = false
            }
        }

        M3.Surface {
            id: dialog
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.dialogMargins
            implicitHeight: dialogColumn.implicitHeight
            radius: M3Tokens.shape.large
            animateRadius: false
            surfaceColor: M3Tokens.color.m3surfaceContainerHighest

            ColumnLayout {
                id: dialogColumn
                anchors.fill: parent
                spacing: M3Tokens.spacing.medium

                M3.Label {
                    Layout.topMargin: M3Tokens.padding.large
                    Layout.leftMargin: M3Tokens.padding.large
                    Layout.rightMargin: M3Tokens.padding.large
                    role: "titleSmall"
                    emphasized: true
                    text: I18n.tr("Add task")
                    color: M3Tokens.color.m3onSurface
                }

                M3.TextField {
                    id: todoInput
                    Layout.fillWidth: true
                    Layout.leftMargin: M3Tokens.padding.large
                    Layout.rightMargin: M3Tokens.padding.large
                    variant: "outlined"
                    placeholderText: I18n.tr("Task description")
                    onAccepted: root.addTask()
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    Layout.leftMargin: M3Tokens.padding.large
                    Layout.rightMargin: M3Tokens.padding.large
                    Layout.bottomMargin: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.small

                    M3.Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: root.showAddDialog = false
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        text: I18n.tr("Add")
                        enabled: todoInput.text.trim().length > 0
                        onClicked: root.addTask()
                    }
                }
            }
        }
    }
}
