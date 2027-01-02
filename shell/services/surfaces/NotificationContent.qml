pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import qs.ui.containers

Item {
    id: root

    required property var manager

    visible: !UiPreferences.dndEnabled && manager.hasNotifs

    StyledListView {
        anchors.fill: parent
        model: root.manager.popupList
        spacing: M3Tokens.dp(10)
        clip: true
        interactive: false
        animateMovement: true
        showVerticalScrollBar: false

        delegate: Item {
            id: delegateRoot

            required property var modelData
            readonly property var normalActions: root.manager.normalActions(delegateRoot.modelData)
            readonly property bool hasDefaultAction: root.manager.defaultAction(delegateRoot.modelData) !== null
            readonly property bool hasExpiry: delegateRoot.modelData && delegateRoot.modelData.popupExpiresAt > 0
            readonly property bool actionOverflows: actionFlick.width > 0 && actionRow.implicitWidth > actionFlick.width + 0.5
            property real expiryProgress: 0

            function sanitizedBody() {
                return (modelData ? modelData.body : "").replace(/<img\b[^>]*>/gi, "");
            }

            function restartProgress() {
                progressAnimation.stop();
                if (!delegateRoot.hasExpiry) {
                    delegateRoot.expiryProgress = 0;
                    return;
                }
                const total = Math.max(1, delegateRoot.modelData.popupExpiresAt - delegateRoot.modelData.popupStartedAt);
                const remaining = Math.max(0, delegateRoot.modelData.popupExpiresAt - Date.now());
                delegateRoot.expiryProgress = Math.min(1, remaining / total);
                progressAnimation.duration = remaining;
                progressAnimation.restart();
            }

            width: ListView.view.width
            height: normalActions.length > 0 ? M3Tokens.dp(104) : M3Tokens.dp(64)
            Component.onCompleted: restartProgress()
            onModelDataChanged: restartProgress()

            NumberAnimation {
                id: progressAnimation
                target: delegateRoot
                property: "expiryProgress"
                to: 0
                easing.type: Easing.Linear
            }

            MouseArea {
                anchors.fill: card
                enabled: delegateRoot.hasDefaultAction
                cursorShape: Qt.PointingHandCursor
                onClicked: root.manager.invokeDefaultAction(delegateRoot.modelData.notificationId)
            }

            RowLayout {
                id: card
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: progressTrack.top
                anchors.bottomMargin: M3Tokens.spacing.extraSmall
                spacing: M3Tokens.spacing.medium

                NotificationVisual {
                    resolvedAppIcon: IconThemeService.resolveIcon(appIcon)
                    Layout.preferredWidth: M3Tokens.dp(44)
                    Layout.preferredHeight: M3Tokens.dp(44)
                    Layout.alignment: Qt.AlignTop
                    appIcon: delegateRoot.modelData ? delegateRoot.modelData.appIcon : ""
                    image: delegateRoot.modelData ? delegateRoot.modelData.image : ""
                    summary: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                    urgency: delegateRoot.modelData ? delegateRoot.modelData.urgency : ""
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: M3Tokens.dp(2)

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodyMedium"
                        emphasized: true
                        text: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        text: delegateRoot.sanitizedBody()
                        textFormat: Text.StyledText
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                        maximumLineCount: delegateRoot.normalActions.length > 0 ? 1 : 2
                        onLinkActivated: link => ApplicationService.openUrl(link)
                    }

                    HorizontalFadeFlickable {
                        id: actionFlick
                        Layout.fillWidth: true
                        Layout.preferredHeight: M3Tokens.dp(34)
                        visible: delegateRoot.normalActions.length > 0
                        fadeWidth: M3Tokens.dp(20)
                        property real edgePadding: delegateRoot.actionOverflows ? fadeWidth : 0
                        contentWidth: actionRow.implicitWidth + edgePadding * 2
                        contentHeight: height
                        flickableDirection: Flickable.HorizontalFlick
                        boundsBehavior: Flickable.StopAtBounds
                        showVerticalScrollBar: false

                        RowLayout {
                            id: actionRow
                            x: actionFlick.edgePadding
                            height: parent.height
                            spacing: M3Tokens.dp(6)

                            Repeater {
                                model: delegateRoot.normalActions

                                M3.Button {
                                    id: actionButton
                                    required property var modelData
                                    size: "xs"
                                    variant: "text"
                                    text: actionButton.modelData.text
                                    accessibleName: actionButton.modelData.text
                                    onActiveFocusChanged: {
                                        if (activeFocus)
                                            actionFlick.revealItem(actionButton, actionFlick.fadeWidth);
                                    }
                                    onClicked: root.manager.invokeAction(actionButton.modelData)
                                }
                            }
                        }
                    }
                }

                M3.IconButton {
                    Layout.alignment: Qt.AlignTop
                    size: "s"
                    variant: "standard"
                    icon: "close"
                    accessibleName: I18n.tr("Close")
                    onClicked: root.manager.dismissPopup(delegateRoot.modelData.notificationId)
                }
            }

            Rectangle {
                id: progressTrack
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: delegateRoot.hasExpiry ? M3Tokens.dp(2) : 0
                radius: M3Tokens.dp(1)
                color: M3Tokens.color.m3surfaceContainerHigh
                visible: delegateRoot.hasExpiry

                Rectangle {
                    width: parent.width * delegateRoot.expiryProgress
                    height: parent.height
                    radius: parent.radius
                    color: M3Tokens.color.m3primary
                }
            }
        }
    }
}
