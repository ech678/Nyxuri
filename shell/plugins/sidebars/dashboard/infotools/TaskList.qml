pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.shell
import qs.commons.i18n
import qs.ui.containers

// Single-row M3 Expressive segmented checklist (16dp outer / 4dp inner, 2dp gap).
Item {
    id: root

    required property var taskList
    property string emptyPlaceholderIcon: "check_circle"
    property string emptyPlaceholderText: I18n.tr("Nothing here yet")
    property int itemSpacing: M3Tokens.dp(2)
    property int listBottomPadding: M3Tokens.spacing.small

    StyledListView {
        id: listView
        anchors.fill: parent
        anchors.bottomMargin: root.listBottomPadding
        spacing: root.itemSpacing
        animateAppearance: true
        animateMovement: true

        model: ScriptModel {
            values: root.taskList
        }

        delegate: Item {
            id: taskItem
            required property var modelData
            required property int index
            readonly property bool isFirst: index === 0
            readonly property bool isLast: ListView.view ? (index === ListView.view.count - 1) : true
            readonly property bool isDone: !!modelData.done
            width: ListView.view.width
            implicitHeight: taskCard.implicitHeight

            M3.MorphSurface {
                id: taskCard
                anchors.left: parent.left
                anchors.right: parent.right
                implicitHeight: Math.max(M3Tokens.dp(44), rowLayout.implicitHeight + M3Tokens.padding.small * 2)
                surfaceColor: M3Tokens.color.m3surfaceContainer
                animateRadius: false
                topLeftRadius: taskItem.isFirst ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                topRightRadius: taskItem.isFirst ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                bottomLeftRadius: taskItem.isLast ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                bottomRightRadius: taskItem.isLast ? M3Tokens.shape.large : M3Tokens.shape.extraSmall

                RowLayout {
                    id: rowLayout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.extraSmall
                    anchors.rightMargin: M3Tokens.padding.extraSmall
                    spacing: M3Tokens.spacing.extraSmall

                    M3.IconButton {
                        size: "xs"
                        variant: "standard"
                        icon: taskItem.isDone ? "check_circle" : "radio_button_unchecked"
                        accessibleName: taskItem.isDone ? I18n.tr("Mark unfinished") : I18n.tr("Mark complete")
                        onClicked: {
                            if (taskItem.isDone)
                                TodoService.markUnfinished(taskItem.modelData.originalIndex);
                            else
                                TodoService.markDone(taskItem.modelData.originalIndex);
                        }
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodyMedium"
                        text: taskItem.modelData.content
                        color: taskItem.isDone ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3onSurface
                        font.strikeout: taskItem.isDone
                        wrapMode: Text.Wrap
                    }

                    M3.IconButton {
                        size: "xs"
                        variant: "standard"
                        icon: "close"
                        accessibleName: I18n.tr("Delete task")
                        onClicked: TodoService.deleteItem(taskItem.modelData.originalIndex)
                    }
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.taskList.length === 0 ? 1 : 0

        Behavior on opacity {
            enabled: M3Motion.activeFor(root)
            M3.EffectsAnim {
                speed: M3Motion.normal
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: M3Tokens.spacing.extraSmall

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: root.emptyPlaceholderIcon
                iconSize: M3Tokens.dp(32)
                color: M3Tokens.color.m3onSurfaceVariant
            }

            M3.Label {
                Layout.alignment: Qt.AlignHCenter
                role: "bodySmall"
                text: root.emptyPlaceholderText
                color: M3Tokens.color.m3onSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
