import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import ".."
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

Rectangle {
    id: root

    property bool compact: false
    property bool veryCompact: false
    readonly property var notifications: NotificationService.list.slice().sort((a, b) => {
        return b.receivedAt - a.receivedAt;
    })
    readonly property int notificationCount: notifications.length
    readonly property int cardMargin: LockMetrics.outerPadding
    readonly property real listTopLeftRadius: Math.max(0, root.topLeftRadius - root.cardMargin)
    readonly property real listTopRightRadius: Math.max(0, root.topRightRadius - root.cardMargin)
    readonly property real listBottomLeftRadius: Math.max(0, root.bottomLeftRadius - root.cardMargin)
    readonly property real listBottomRightRadius: Math.max(0, root.bottomRightRadius - root.cardMargin)
    readonly property real listBottomSpacer: M3Tokens.shape.large + M3Tokens.spacing.small

    function formatTime(timestamp) {
        const date = new Date(Number(timestamp));
        if (isNaN(date.getTime()))
            return "";

        const now = new Date();
        if (date.toDateString() === now.toDateString())
            return UiPreferences.shortTime(date);

        return Qt.formatDate(date, "MM/dd") + " " + UiPreferences.shortTime(date);
    }

    function sanitizedBody(body) {
        return (body || "").replace(/<img\b[^>]*>/gi, "");
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    color: M3Tokens.color.m3surfaceContainer
    radius: LockMetrics.cardRadius
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.cardMargin
        spacing: M3Tokens.spacing.medium

        M3.Label {
            Layout.fillWidth: true
            role: "bodyLarge"
            emphasized: true
            fontKind: "numeric"
            text: root.notificationCount > 0 ? I18n.tr("%1 notifications").arg(root.notificationCount) : I18n.tr("Notifications")
            color: M3Tokens.color.m3onSurfaceVariant
            elide: Text.ElideRight
        }

        Item {
            id: clipRect

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            visible: !root.veryCompact

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width
                spacing: M3Tokens.spacing.extraLarge
                opacity: root.notificationCount > 0 ? 0 : 1
                scale: root.notificationCount > 0 ? 0.96 : 1
                visible: opacity > 0

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "notifications_off"
                    iconSize: M3Tokens.size.iconXL
                    color: M3Tokens.color.m3outlineVariant
                }

                M3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    role: "headlineSmall"
                    fontKind: "numeric"
                    text: I18n.tr("No notifications")
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                Behavior on opacity {
                    M3.EffectsAnim {
                        speed: M3Motion.slow
                    }
                }

                Behavior on scale {
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
            }

            StyledListView {
                id: listView

                anchors.fill: parent
                visible: root.notificationCount > 0
                clip: true
                layer.enabled: false
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: listView.width
                        height: listView.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: root.listTopLeftRadius
                        topRightRadius: root.listTopRightRadius
                        bottomLeftRadius: root.listBottomLeftRadius
                        bottomRightRadius: root.listBottomRightRadius
                    }
                }
                footer: Item {
                    width: listView.width
                    height: root.listBottomSpacer
                }
                spacing: M3Tokens.spacing.small
                animateMovement: true
                model: root.notifications

                delegate: Rectangle {
                    id: delegateRoot

                    required property var modelData

                    width: ListView.view ? ListView.view.width : 0
                    height: Math.max(84, contentRow.implicitHeight + 14)
                    radius: LockMetrics.cardRadiusSmall
                    color: M3Tokens.color.m3surfaceContainerHigh

                    RowLayout {
                        id: contentRow

                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: M3Tokens.spacing.medium

                        NotificationVisual {
                            resolvedAppIcon: IconThemeService.resolveIcon(appIcon)
                            Layout.preferredWidth: 56
                            Layout.preferredHeight: 56
                            Layout.alignment: Qt.AlignTop
                            appIcon: delegateRoot.modelData ? delegateRoot.modelData.appIcon : ""
                            image: delegateRoot.modelData ? delegateRoot.modelData.image : ""
                            summary: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                            urgency: delegateRoot.modelData ? delegateRoot.modelData.urgency : ""
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: M3Tokens.spacing.extraSmall

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small

                                M3.Label {
                                    role: "bodySmall"
                                    fontKind: "numeric"
                                    font.bold: true
                                    text: delegateRoot.modelData ? delegateRoot.modelData.appName : ""
                                    color: M3Tokens.color.m3primary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                M3.Label {
                                    Layout.alignment: Qt.AlignVCenter
                                    role: "bodySmall"
                                    fontKind: "numeric"
                                    text: delegateRoot.modelData ? root.formatTime(delegateRoot.modelData.receivedAt) : ""
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    opacity: 0.7
                                }
                            }

                            M3.Label {
                                role: "bodyLarge"
                                font.bold: true
                                text: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                                color: M3Tokens.color.m3onSurface
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            M3.Label {
                                role: "bodyLarge"
                                text: delegateRoot.modelData ? root.sanitizedBody(delegateRoot.modelData.body) : ""
                                textFormat: Text.StyledText
                                color: M3Tokens.color.m3onSurfaceVariant
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                maximumLineCount: 2
                                visible: !root.compact
                                opacity: 0.8
                            }
                        }
                    }
                }

                add: Transition {
                    ParallelAnimation {
                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            property: "opacity"
                            from: 0
                            to: 1
                        }

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            property: "scale"
                            from: 0.92
                            to: 1
                        }
                    }
                }

                remove: Transition {
                    ParallelAnimation {
                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            property: "opacity"
                            to: 0
                        }

                        M3.SpatialAnim {
                            speed: M3Motion.fast
                            property: "scale"
                            to: 0.6
                        }
                    }
                }

                displaced: Transition {
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                        property: "y"
                    }
                }
            }
        }

        M3.Label {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.veryCompact
            role: "titleLarge"
            fontKind: "numeric"
            text: root.notificationCount > 0 ? I18n.tr("%1 notifications").arg(root.notificationCount) : I18n.tr("No notifications")
            color: M3Tokens.color.m3onSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
