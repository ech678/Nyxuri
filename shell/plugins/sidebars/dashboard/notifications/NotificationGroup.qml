import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

MouseArea {
    id: root

    property int delegateIndex: -1
    property bool firstInList: true
    property bool lastInList: true
    property var notificationGroup
    property var notifications: notificationGroup && notificationGroup.notifications ? notificationGroup.notifications : []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    property real padding: M3Tokens.padding.medium
    property real dragConfirmThreshold: 70
    property real dismissOvershoot: 20
    property var dragHost
    property int parentDragIndex: dragHost ? dragHost.dragIndex : -1
    property real parentDragDistance: dragHost ? dragHost.dragDistance : 0
    property int dragIndexDiff: Math.abs(parentDragIndex - delegateIndex)
    property real xOffset: dragIndexDiff === 0 ? parentDragDistance : Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 : dragIndexDiff === 1 ? parentDragDistance * 0.3 : dragIndexDiff === 2 ? parentDragDistance * 0.1 : 0
    readonly property bool latestNotificationHasImage: notificationCount > 0 && notifications[notificationCount - 1].image !== ""

    function isCriticalUrgency(urgency) {
        return urgency === NotificationUrgency.Critical || String(urgency).endsWith("Critical");
    }

    function destroyWithAnimation(left = false) {
        if (root.dragHost)
            root.dragHost.resetDrag();
        dragManager.resetDrag();
        background.anchors.leftMargin = background.anchors.leftMargin;
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }

    function toggleExpanded() {
        implicitHeightAnim.enabled = !root.multipleNotifications || root.expanded;
        root.expanded = !root.expanded;
    }

    implicitHeight: background.implicitHeight
    hoverEnabled: true

    NotificationUtils {
        id: notifUtils
    }

    SequentialAnimation {
        id: destroyAnimation
        property bool left: true
        running: false
        onFinished: {
            NotificationService.discardNotifications(root.notifications.map(notif => notif.notificationId));
        }
        M3.SpatialAnim {
            speed: M3Motion.normal
            target: background.anchors
            property: "leftMargin"
            to: (root.width + root.dismissOvershoot) * (destroyAnimation.left ? -1 : 1)
        }
    }

    DragManager {
        id: dragManager
        anchors.fill: parent
        interactive: !root.expanded
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton)
                root.toggleExpanded();
        }
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton)
                root.destroyWithAnimation();
            else if (mouse.button === Qt.LeftButton && root.notificationCount === 1)
                NotificationService.invokeDefaultAction(root.notifications[0].notificationId);
        }
        onDraggingChanged: {
            if (dragging && root.dragHost)
                root.dragHost.dragIndex = root.delegateIndex;
        }
        onDragDiffXChanged: {
            if (root.dragHost)
                root.dragHost.dragDistance = dragDiffX;
        }
        onDragReleased: diffX => {
            if (Math.abs(diffX) > root.dragConfirmThreshold) {
                root.destroyWithAnimation(diffX < 0);
            } else {
                dragManager.resetDrag();
                if (root.dragHost)
                    root.dragHost.resetDrag();
            }
        }
    }

    M3.MorphSurface {
        id: background
        anchors.left: parent.left
        anchors.leftMargin: root.xOffset
        width: parent.width
        surfaceColor: root.popup ? M3Tokens.color.m3surfaceContainer : M3Tokens.color.m3surfaceContainerHigh
        topLeftRadius: (root.firstInList || root.expanded || root.popup) ? M3Tokens.shape.largeIncreased : M3Tokens.shape.extraSmall
        topRightRadius: (root.firstInList || root.expanded || root.popup) ? M3Tokens.shape.largeIncreased : M3Tokens.shape.extraSmall
        bottomLeftRadius: (root.lastInList || root.expanded || root.popup) ? M3Tokens.shape.largeIncreased : M3Tokens.shape.extraSmall
        bottomRightRadius: (root.lastInList || root.expanded || root.popup) ? M3Tokens.shape.largeIncreased : M3Tokens.shape.extraSmall
        animateRadius: M3Motion.activeFor(root)
        radiusAnimSpeed: M3Motion.fast
        clip: true
        implicitHeight: root.expanded ? row.implicitHeight + root.padding * 2 : Math.min(M3Tokens.dp(80), row.implicitHeight + root.padding * 2)

        RowLayout {
            id: row
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.padding
            spacing: M3Tokens.spacing.small

            NotificationAppIcon {
                Layout.alignment: Qt.AlignTop
                image: root.multipleNotifications || root.notificationCount === 0 ? "" : root.notifications[0].image
                appIcon: root.notificationGroup ? root.notificationGroup.appIcon : ""
                summary: root.notificationCount > 0 ? root.notifications[root.notificationCount - 1].summary : ""
                urgency: root.notifications.some(notif => root.isCriticalUrgency(notif.urgency)) ? NotificationUrgency.Critical : NotificationUrgency.Normal
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.fillWidth: true
                spacing: root.expanded ? (root.multipleNotifications ? (root.latestNotificationHasImage ? M3Tokens.dp(35) : M3Tokens.spacing.extraSmall) : 0) : 0

                Item {
                    id: topRow
                    property bool showAppName: root.multipleNotifications
                    Layout.fillWidth: true
                    implicitHeight: Math.max(topTextRow.implicitHeight, expandButton.implicitHeight)

                    RowLayout {
                        id: topTextRow
                        anchors.left: parent.left
                        anchors.right: expandButton.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: M3Tokens.spacing.extraSmall

                        M3.Label {
                            Layout.fillWidth: true
                            role: topRow.showAppName ? "bodySmall" : "labelLarge"
                            emphasized: !topRow.showAppName
                            text: (topRow.showAppName ? (root.notificationGroup ? root.notificationGroup.appName : "") : (root.notificationCount > 0 ? root.notifications[0].summary : "")) || ""
                            color: topRow.showAppName ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3onSurface
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        M3.Label {
                            Layout.rightMargin: M3Tokens.spacing.small
                            role: "labelSmall"
                            fontKind: "numeric"
                            text: notifUtils.getFriendlyNotifTimeString(root.notificationGroup ? root.notificationGroup.receivedAt : 0, DateTime.now)
                            color: M3Tokens.color.m3onSurfaceVariant
                        }
                    }

                    NotificationGroupExpandButton {
                        id: expandButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        count: root.notificationCount
                        expanded: root.expanded
                        onClicked: root.toggleExpanded()
                        altAction: () => root.toggleExpanded()
                    }
                }

                StyledListView {
                    id: notificationsColumn
                    property int dragIndex: -1
                    property real dragDistance: 0

                    function resetDrag() {
                        dragIndex = -1;
                        dragDistance = 0;
                    }

                    Layout.fillWidth: true
                    implicitHeight: contentHeight
                    spacing: root.expanded ? M3Tokens.dp(5) : M3Tokens.dp(3)
                    interactive: false
                    animateAppearance: false
                    animateMovement: false
                    showVerticalScrollBar: false
                    clip: true

                    add: Transition {}
                    addDisplaced: Transition {}
                    remove: Transition {}
                    removeDisplaced: Transition {}

                    Behavior on spacing {
                        enabled: M3Motion.activeFor(root)
                        M3.SpatialAnim {
                            speed: M3Motion.normal
                        }
                    }

                    model: ScriptModel {
                        values: root.expanded ? root.notifications.slice().reverse().slice(0, 20) : root.notifications.slice().reverse().slice(0, 2)
                        objectProp: "notificationId"
                    }

                    delegate: NotificationItem {
                        required property int index
                        required property var modelData
                        delegateIndex: index
                        dragHost: notificationsColumn
                        width: notificationsColumn.width
                        height: implicitHeight
                        notificationObject: modelData
                        expanded: root.expanded
                        onlyNotification: root.notificationCount === 1
                        opacity: (!root.expanded && index === 1 && root.notificationCount > 2) ? 0.5 : 1
                        visible: root.expanded || index < 2
                        onDismissGroup: left => root.destroyWithAnimation(left)
                    }
                }

                Behavior on spacing {
                    enabled: M3Motion.activeFor(root)
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging && !destroyAnimation.running
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Behavior on implicitHeight {
            id: implicitHeightAnim
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }
    }
}
