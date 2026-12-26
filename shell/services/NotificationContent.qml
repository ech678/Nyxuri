import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

Item {
    id: root

    required property var manager

    visible: !UiPreferences.dndEnabled && manager.hasNotifs

    StyledListView {
        anchors.fill: parent
        model: root.manager.popupList
        spacing: 10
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
            height: normalActions.length > 0 ? 104 : 64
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
                anchors.bottomMargin: 4
                spacing: 12

                NotificationVisual {
                    resolvedAppIcon: IconThemeService.resolveIcon(appIcon)
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    Layout.alignment: Qt.AlignTop
                    appIcon: delegateRoot.modelData ? delegateRoot.modelData.appIcon : ""
                    image: delegateRoot.modelData ? delegateRoot.modelData.image : ""
                    summary: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                    urgency: delegateRoot.modelData ? delegateRoot.modelData.urgency : ""
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 2

                    StyledText {
                        text: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                        color: Appearance.colors.colOnSurface
                        font.family: Fonts.ui
                        font.bold: true
                        font.pixelSize: NexusStyle.font.bodyMedium
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    StyledText {
                        text: delegateRoot.sanitizedBody()
                        textFormat: Text.StyledText
                        color: Appearance.colors.colOnSurfaceVariant
                        font.family: Fonts.ui
                        font.pixelSize: NexusStyle.font.bodySmall
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        maximumLineCount: delegateRoot.normalActions.length > 0 ? 1 : 2
                        onLinkActivated: link => {
                            return ApplicationService.openUrl(link);
                        }
                    }

                    HorizontalFadeFlickable {
                        id: actionFlick

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        visible: delegateRoot.normalActions.length > 0
                        fadeWidth: 20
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
                            spacing: 6

                            Repeater {
                                model: delegateRoot.normalActions

                                RippleButton {
                                    id: actionButton

                                    required property var modelData

                                    implicitHeight: 34
                                    implicitWidth: Math.max(64, actionLabel.implicitWidth + 24)
                                    buttonRadius: Appearance.rounding.full
                                    containerColor: "transparent"
                                    stateLayerColor: Appearance.colors.colOnSurfaceVariant
                                    hoverStateLayerOpacity: 0.08
                                    focusStateLayerOpacity: 0.1
                                    pressedStateLayerOpacity: 0.12
                                    rippleColor: Appearance.colors.colOnSurfaceVariant
                                    Accessible.name: actionButton.modelData.text
                                    onActiveFocusChanged: {
                                        if (activeFocus)
                                            actionFlick.revealItem(actionButton, actionFlick.fadeWidth);
                                    }
                                    onClicked: root.manager.invokeAction(actionButton.modelData)

                                    contentItem: StyledText {
                                        id: actionLabel

                                        text: actionButton.modelData.text
                                        color: Appearance.colors.colOnSurfaceVariant
                                        font.family: Fonts.ui
                                        font.pixelSize: NexusStyle.font.bodySmall
                                        font.weight: Font.Medium
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }
                            }
                        }
                    }
                }

                RippleButton {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    Layout.alignment: Qt.AlignTop
                    buttonRadius: Appearance.rounding.full
                    containerColor: "transparent"
                    stateLayerColor: Appearance.colors.colOnSurfaceVariant
                    hoverStateLayerOpacity: 0.08
                    focusStateLayerOpacity: 0.1
                    pressedStateLayerOpacity: 0.12
                    rippleColor: Appearance.colors.colOnSurfaceVariant
                    Accessible.name: I18n.tr("Close")
                    onClicked: root.manager.dismissPopup(delegateRoot.modelData.notificationId)

                    contentItem: Text {
                        text: "close"
                        renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: Appearance.colors.colOnSurfaceVariant
                        font.family: Fonts.materialSymbolsRounded
                        font.pixelSize: NexusStyle.icon.small
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Rectangle {
                id: progressTrack

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: delegateRoot.hasExpiry ? 2 : 0
                radius: 1
                color: Appearance.colors.colLayer2
                visible: delegateRoot.hasExpiry

                Rectangle {
                    width: parent.width * delegateRoot.expiryProgress
                    height: parent.height
                    radius: parent.radius
                    color: Appearance.colors.colPrimary
                }
            }
        }
    }
}
