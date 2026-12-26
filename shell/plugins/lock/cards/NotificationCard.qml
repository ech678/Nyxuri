import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property bool compact: false
    property bool veryCompact: false
    readonly property var notifications: NotificationService.list.slice().sort((a, b) => {
        return b.receivedAt - a.receivedAt;
    })
    readonly property int notificationCount: notifications.length
    readonly property int cardMargin: Metrics.lockOuterPadding
    readonly property real listTopLeftRadius: Math.max(0, root.topLeftRadius - root.cardMargin)
    readonly property real listTopRightRadius: Math.max(0, root.topRightRadius - root.cardMargin)
    readonly property real listBottomLeftRadius: Math.max(0, root.bottomLeftRadius - root.cardMargin)
    readonly property real listBottomRightRadius: Math.max(0, root.bottomRightRadius - root.cardMargin)
    readonly property real listBottomSpacer: NexusStyle.rounding.large + NexusStyle.spacing.small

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
    color: Appearance.colors.colLayer2
    radius: Metrics.lockCardRadius
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.cardMargin
        spacing: Metrics.spacingM

        Text {
            Layout.fillWidth: true
            text: root.notificationCount > 0 ? I18n.tr("%1 notifications").arg(root.notificationCount) : I18n.tr("Notifications")
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference

            color: Appearance.colors.colOutline
            font.family: Fonts.numeric
            font.pixelSize: NexusStyle.font.bodyLarge
            font.weight: 500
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
                spacing: Metrics.spacingXL
                opacity: root.notificationCount > 0 ? 0 : 1
                scale: root.notificationCount > 0 ? 0.96 : 1
                visible: opacity > 0

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "notifications_off"
                    iconSize: 48
                    color: Appearance.colors.colOutlineVariant
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: I18n.tr("No notifications")
                    renderType: Fonts.renderType
                    font.hintingPreference: Fonts.hintingPreference
                    color: Appearance.colors.colOutlineVariant
                    font.family: Fonts.numeric
                    font.pixelSize: NexusStyle.font.headlineSmall
                    font.weight: 500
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
                layer.enabled: true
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
                spacing: Metrics.spacingS
                animateMovement: true
                model: root.notifications

                delegate: Rectangle {
                    id: delegateRoot

                    required property var modelData

                    width: ListView.view ? ListView.view.width : 0
                    height: Math.max(84, contentRow.implicitHeight + 14)
                    radius: Metrics.lockCardRadiusSmall
                    color: Appearance.colors.colLayer3

                    RowLayout {
                        id: contentRow

                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 12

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
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: delegateRoot.modelData ? delegateRoot.modelData.appName : ""
                                    renderType: Fonts.renderType
                                    font.hintingPreference: Fonts.hintingPreference
                                    color: Appearance.colors.colPrimary
                                    font.family: Fonts.numeric
                                    font.pixelSize: NexusStyle.font.bodySmall
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: delegateRoot.modelData ? root.formatTime(delegateRoot.modelData.receivedAt) : ""
                                    renderType: Fonts.renderType
                                    font.hintingPreference: Fonts.hintingPreference
                                    color: Appearance.colors.colOnSurfaceVariant
                                    font.family: Fonts.numeric
                                    font.pixelSize: NexusStyle.font.bodySmall
                                    opacity: 0.7
                                }
                            }

                            Text {
                                text: delegateRoot.modelData ? delegateRoot.modelData.summary : ""
                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                color: Appearance.colors.colOnSurface
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.bodyLarge
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: delegateRoot.modelData ? root.sanitizedBody(delegateRoot.modelData.body) : ""
                                textFormat: Text.StyledText
                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.bodyLarge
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

        Text {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.veryCompact
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            text: root.notificationCount > 0 ? I18n.tr("%1 notifications").arg(root.notificationCount) : I18n.tr("No notifications")

            color: Appearance.colors.colOnSurfaceVariant
            font.family: Fonts.numeric
            font.pixelSize: NexusStyle.font.titleLarge
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
