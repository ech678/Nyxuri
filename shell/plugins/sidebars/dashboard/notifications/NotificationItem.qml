import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Services.Notifications
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

Item {
    id: root

    property int delegateIndex: -1
    property var notificationObject
    property bool expanded: false
    property bool onlyNotification: false
    property real fontSize: 12
    property real padding: onlyNotification ? 0 : M3Tokens.padding.small
    property real summaryElideRatio: 0.85
    property real dragConfirmThreshold: 70
    property real dismissOvershoot: notificationIcon.implicitWidth + 20
    property var dragHost
    property int parentDragIndex: dragHost ? dragHost.dragIndex : -1
    property real parentDragDistance: dragHost ? dragHost.dragDistance : 0
    property int dragIndexDiff: Math.abs(parentDragIndex - delegateIndex)
    property real xOffset: dragIndexDiff === 0 ? parentDragDistance : Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 : dragIndexDiff === 1 ? parentDragDistance * 0.3 : dragIndexDiff === 2 ? parentDragDistance * 0.1 : 0
    readonly property var notificationActions: NotificationService.normalActions(notificationObject)
    readonly property var notificationUrgency: notificationObject ? notificationObject.urgency : NotificationUrgency.Normal

    signal dismissGroup(bool left)

    function isCriticalUrgency(urgency) {
        return urgency === NotificationUrgency.Critical || String(urgency).endsWith("Critical");
    }

    function processedBody() {
        const body = root.notificationObject ? root.notificationObject.body : "";
        return notifUtils.processNotificationBody(body).replace(/\n/g, "<br/>");
    }

    function processedSingleLineBody() {
        const body = root.notificationObject ? root.notificationObject.body : "";
        return notifUtils.processNotificationBody(body).replace(/[\r\n]+/g, " ");
    }

    function destroyWithAnimation(left = false) {
        if (root.dragHost)
            root.dragHost.resetDrag();
        dragManager.resetDrag();
        background.anchors.leftMargin = background.anchors.leftMargin;
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }

    implicitHeight: background.implicitHeight

    NotificationUtils {
        id: notifUtils
    }

    TextMetrics {
        id: summaryTextMetrics
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
        text: root.notificationObject ? root.notificationObject.summary : ""
    }

    SequentialAnimation {
        id: destroyAnimation
        property bool left: true
        running: false
        onFinished: {
            if (!root.notificationObject)
                return;
            if (root.onlyNotification) {
                root.dismissGroup(destroyAnimation.left);
                return;
            }
            NotificationService.discardNotification(root.notificationObject.notificationId);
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
        anchors.leftMargin: root.expanded ? -notificationIcon.implicitWidth : 0
        interactive: root.expanded
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton)
                root.destroyWithAnimation();
            else if (mouse.button === Qt.LeftButton && root.notificationObject)
                NotificationService.invokeDefaultAction(root.notificationObject.notificationId);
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

    NotificationAppIcon {
        id: notificationIcon
        opacity: (!root.onlyNotification && root.notificationObject && root.notificationObject.image !== "" && root.expanded) ? 1 : 0
        visible: opacity > 0
        image: root.notificationObject ? root.notificationObject.image : ""
        appIcon: root.notificationObject ? root.notificationObject.appIcon : ""
        summary: root.notificationObject ? root.notificationObject.summary : ""
        urgency: root.notificationUrgency
        anchors.right: background.left
        anchors.top: background.top
        anchors.rightMargin: M3Tokens.spacing.small

        Behavior on opacity {
            enabled: M3Motion.activeFor(root)
            M3.EffectsAnim {
                speed: M3Motion.normal
            }
        }
    }

    M3.Surface {
        id: background
        width: parent.width
        anchors.left: parent.left
        anchors.leftMargin: root.xOffset
        radius: M3Tokens.shape.small
        animateRadius: false
        surfaceColor: (root.expanded && !root.onlyNotification)
            ? (root.isCriticalUrgency(root.notificationUrgency) ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerHighest)
            : "transparent"
        implicitHeight: root.expanded ? contentColumn.implicitHeight + root.padding * 2 : root.onlyNotification ? notificationBodyText.implicitHeight : summaryRow.implicitHeight

        ColumnLayout {
            id: contentColumn
            anchors.fill: parent
            anchors.margins: root.expanded ? root.padding : 0
            spacing: M3Tokens.dp(3)

            RowLayout {
                id: summaryRow
                visible: !root.onlyNotification
                Layout.fillWidth: true
                implicitHeight: Math.max(summaryText.implicitHeight, summaryBodyText.implicitHeight)
                clip: true

                M3.Label {
                    id: summaryText
                    Layout.fillWidth: summaryTextMetrics.width >= summaryRow.implicitWidth * root.summaryElideRatio
                    visible: !root.onlyNotification
                    role: "bodySmall"
                    emphasized: true
                    text: root.notificationObject ? root.notificationObject.summary : ""
                    color: M3Tokens.color.m3onSurface
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                M3.Label {
                    id: summaryBodyText
                    opacity: !root.expanded ? 1 : 0
                    visible: opacity > 0
                    Layout.fillWidth: true
                    role: "bodySmall"
                    text: root.processedSingleLineBody()
                    textFormat: Text.StyledText
                    wrapMode: Text.NoWrap
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: M3Tokens.color.m3onSurfaceVariant

                    Behavior on opacity {
                        enabled: M3Motion.activeFor(root)
                        M3.EffectsAnim {
                            speed: M3Motion.normal
                        }
                    }
                }
            }

            ColumnLayout {
                id: expandedContentColumn
                Layout.fillWidth: true
                opacity: root.onlyNotification || root.expanded ? 1 : 0
                visible: root.onlyNotification || opacity > 0

                M3.Label {
                    id: notificationBodyText
                    Layout.fillWidth: true
                    role: "bodySmall"
                    text: root.processedBody()
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.onlyNotification && !root.expanded ? 1 : 2147483647
                    elide: root.onlyNotification && !root.expanded ? Text.ElideRight : Text.ElideNone
                    color: M3Tokens.color.m3onSurfaceVariant
                    onLinkActivated: link => ApplicationService.openUrl(link)
                }

                Item {
                    Layout.fillWidth: true
                    implicitWidth: actionsFlickable.implicitWidth
                    implicitHeight: actionsFlickable.implicitHeight
                    opacity: root.expanded ? 1 : 0
                    visible: root.expanded || opacity > 0
                    layer.enabled: root.expanded && opacity > 0 && opacity < 1

                    StyledFlickable {
                        id: actionsFlickable
                        anchors.fill: parent
                        implicitHeight: actionRowLayout.implicitHeight
                        contentWidth: actionRowLayout.implicitWidth
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick
                        showVerticalScrollBar: false

                        RowLayout {
                            id: actionRowLayout
                            Layout.alignment: Qt.AlignBottom
                            spacing: M3Tokens.dp(6)

                            NotificationActionButton {
                                Layout.fillWidth: true
                                iconName: "close"
                                urgency: root.notificationUrgency
                                onClicked: root.destroyWithAnimation()
                            }

                            Repeater {
                                model: root.notificationActions

                                NotificationActionButton {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    buttonText: modelData.text
                                    urgency: root.notificationUrgency
                                    onClicked: NotificationService.invokeAction(modelData)
                                }
                            }

                            NotificationActionButton {
                                id: copyButton
                                Layout.fillWidth: true
                                iconName: "content_copy"
                                urgency: root.notificationUrgency
                                onClicked: {
                                    Quickshell.clipboardText = root.notificationObject ? root.notificationObject.body : "";
                                    copyButton.iconName = "inventory";
                                    copyIconTimer.restart();
                                }

                                Timer {
                                    id: copyIconTimer
                                    interval: 1500
                                    repeat: false
                                    onTriggered: copyButton.iconName = "content_copy"
                                }
                            }
                        }
                    }

                    Behavior on opacity {
                        enabled: M3Motion.activeFor(root)
                        M3.EffectsAnim {
                            speed: M3Motion.normal
                        }
                    }

                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: actionsFlickable.width
                            height: actionsFlickable.height
                            radius: M3Tokens.shape.small
                        }
                    }
                }

                Behavior on opacity {
                    enabled: M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.normal
                    }
                }
            }

            Behavior on anchors.margins {
                enabled: M3Motion.activeFor(root)
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }
        }

        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging && !destroyAnimation.running
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }
    }
}
