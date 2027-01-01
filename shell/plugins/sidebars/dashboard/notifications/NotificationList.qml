import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.commons.i18n
import qs.ui.containers
import qs.ui.effects

// Clean, borderless Android 16 × M3 Expressive Notifications view.
// Removes the duplicate big title header in favor of a quiet 32dp utility strip
// and uses a Cookie9Sided M3E shape backdrop for the calm empty state.
Item {
    id: root

    property bool collapsed: false
    readonly property int count: NotificationService.list.length
    readonly property real desiredContentHeight: root.count === 0
        ? M3Tokens.dp(240)
        : Math.max(M3Tokens.dp(180), utilityRow.implicitHeight + M3Tokens.spacing.small + listView.contentHeight + M3Tokens.dp(16))

    implicitHeight: desiredContentHeight

    ColumnLayout {
        anchors.fill: parent
        spacing: M3Tokens.spacing.small

        // Quiet 32dp utility strip (replaces redundant title header)
        RowLayout {
            id: utilityRow
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(32)
            spacing: M3Tokens.spacing.extraSmall

            M3.Label {
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: NotificationService.silent
                    ? I18n.tr("Notifications muted")
                    : (root.count > 0 ? I18n.tr("%n notification(s)", root.count) : I18n.tr("All caught up"))
            }

            Item {
                Layout.fillWidth: true
            }

            M3.IconButton {
                id: dndBtn
                size: "xs"
                variant: NotificationService.silent ? "filled" : "standard"
                toggleable: true
                autoToggle: false
                checked: NotificationService.silent
                icon: NotificationService.silent ? "notifications_paused" : "notifications"
                accessibleName: NotificationService.silent ? I18n.tr("Unmute notifications") : I18n.tr("Mute notifications")
                onClicked: NotificationService.setSilent(!NotificationService.silent)

                PopupToolTip {
                    text: NotificationService.silent ? I18n.tr("Unmute notifications") : I18n.tr("Mute notifications")
                    extraVisibleCondition: dndBtn.hovered
                }
            }

            M3.Button {
                size: "xs"
                variant: "text"
                enabled: root.count > 0
                text: I18n.tr("Clear all")
                onClicked: NotificationService.discardAllNotifications()
            }
        }

        // Scrollable connected notification stack or expressive empty state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            NotificationListView {
                id: listView
                visible: !root.collapsed && root.count > 0
                anchors.fill: parent
                clip: true
                footer: Item {
                    width: 1
                    height: listView.popup ? 0 : 16
                }
                layer.enabled: listView.visible && listView.count > 0 && !listView.popup
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: listView.width
                        height: listView.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: 20
                        topRightRadius: 20
                        bottomLeftRadius: 20
                        bottomRightRadius: 20
                    }
                }
                popup: false
            }

            Item {
                id: emptyState
                readonly property bool shown: !root.collapsed && root.count === 0
                anchors.fill: parent
                opacity: shown ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    enabled: M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.medium

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: M3Tokens.dp(88)
                        height: M3Tokens.dp(88)

                        MaterialShapeCanvas {
                            anchors.fill: parent
                            shape: MaterialShapeCanvas.Shape.Cookie9Sided
                            implicitSize: M3Tokens.dp(88)
                            color: M3Tokens.color.m3secondaryContainer
                        }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: NotificationService.silent ? "notifications_paused" : "notifications_none"
                            iconSize: M3Tokens.dp(32)
                            color: M3Tokens.color.m3onSecondaryContainer
                        }
                    }

                    M3.Label {
                        Layout.alignment: Qt.AlignHCenter
                        role: "titleMedium"
                        emphasized: true
                        text: NotificationService.silent ? I18n.tr("Notifications muted") : I18n.tr("All caught up")
                        color: M3Tokens.color.m3onSurface
                    }

                    M3.Label {
                        Layout.alignment: Qt.AlignHCenter
                        role: "bodySmall"
                        text: NotificationService.silent
                            ? I18n.tr("New notifications arrive silently")
                            : I18n.tr("No notifications")
                        color: M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }
        }
    }
}
