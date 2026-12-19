// Fork & Trim: end4-pC modules/ii/background/widgets/todo/TodoWidget.qml
// Wired to promoted shell/services/TodoService singleton.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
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

    property bool addingTask: false

    onAddingTaskChanged: DesktopWidgetState.keyboardFocus = root.addingTask
    Component.onDestruction: {
        if (root.addingTask)
            DesktopWidgetState.keyboardFocus = false;
    }

    function submitTask() {
        const text = taskInput.text.trim();
        if (text.length > 0)
            TodoService.addTask(text);
        taskInput.text = "";
        root.addingTask = false;
    }

    implicitWidth: 276
    implicitHeight: 252

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.large
        spacing: NexusStyle.spacing.small

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("To-Do")
                font.pixelSize: NexusStyle.font.titleLarge
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurface
            }

            IconButton {
                controlSize: 32
                iconSize: 18
                variant: "tonal"
                iconName: root.addingTask ? "close" : "add"
                tooltipText: root.addingTask ? I18n.tr("Cancel") : I18n.tr("Add task")
                onClicked: {
                    root.addingTask = !root.addingTask;
                    if (root.addingTask)
                        taskInput.forceActiveFocus();
                }
            }
        }

        // Quick inline add field
        RowLayout {
            visible: root.addingTask
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.extraSmall

            TextField {
                id: taskInput

                Layout.fillWidth: true
                placeholderText: I18n.tr("New task...")
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3onSurface
                onAccepted: root.submitTask()
                Keys.onEscapePressed: root.addingTask = false
            }

            IconButton {
                controlSize: 30
                iconSize: 18
                variant: "filled"
                iconName: "check"
                onClicked: root.submitTask()
            }
        }

        StyledText {
            visible: TodoService.list.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            text: I18n.tr("All caught up")
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.m3colors.m3onSurfaceVariant
        }

        StyledListView {
            visible: TodoService.list.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: NexusStyle.spacing.extraSmall
            model: TodoService.list

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: ListView.view ? ListView.view.width : 240
                height: Math.max(36, taskLabel.implicitHeight + NexusStyle.padding.small * 2)
                radius: NexusStyle.rounding.medium
                color: Appearance.m3colors.m3surfaceContainerHighest

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: NexusStyle.padding.extraSmall
                    anchors.rightMargin: NexusStyle.padding.extraSmall
                    spacing: NexusStyle.spacing.extraSmall

                    IconButton {
                        controlSize: 28
                        iconSize: 18
                        iconName: row.modelData.done ? "check_circle" : "radio_button_unchecked"
                        iconColor: row.modelData.done ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                        onClicked: {
                            if (row.modelData.done)
                                TodoService.markUnfinished(row.index);
                            else
                                TodoService.markDone(row.index);
                        }
                    }

                    StyledText {
                        id: taskLabel

                        Layout.fillWidth: true
                        text: row.modelData.content
                        font.pixelSize: NexusStyle.font.bodySmall
                        font.strikeout: row.modelData.done === true
                        color: row.modelData.done ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface
                        opacity: row.modelData.done ? 0.65 : 1.0
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.WordWrap
                    }

                    IconButton {
                        controlSize: 26
                        iconSize: 16
                        iconName: "delete"
                        onClicked: TodoService.deleteItem(row.index)
                    }
                }
            }
        }
    }
}
