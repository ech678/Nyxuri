import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    property var notification: null

    implicitWidth: 380
    implicitHeight: content.implicitHeight + 24
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1
    border.width: 1
    border.color: Appearance.colors.colOutlineVariant

    ColumnLayout {
        id: content

        anchors {
            fill: parent
            margins: 12
        }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2

                Image {
                    anchors.fill: parent
                    anchors.margins: 6
                    source: root.notification ? ThemeService.resolveIcon(root.notification.appIcon ?? "") : ""
                    visible: source !== "" && status !== Image.Error
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "notifications"
                    iconSize: 22
                    fill: 1
                    color: Appearance.colors.colOnLayer2
                    visible: !root.notification || !root.notification.appIcon
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: root.notification ? String(root.notification.appName || "") : ""
                    visible: text.length > 0
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnLayer2
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.notification ? String(root.notification.summary || "") : I18n.tr("Notifications")
                    font.pixelSize: NexusStyle.font.bodyMedium * BarScale.font
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.notification ? String(root.notification.body || "") : ""
            font.pixelSize: NexusStyle.font.bodySmall * BarScale.font
            color: Appearance.colors.colOnLayer2
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                Layout.fillWidth: true
            }

            Rectangle {
                width: 108
                height: 34
                radius: 17
                color: dismissArea.containsMouse ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer2

                StyledText {
                    anchors.centerIn: parent
                    text: I18n.tr("Dismiss")
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnLayer2
                }

                MouseArea {
                    id: dismissArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.notification)
                            NotificationService.dismissPopup(root.notification.notificationId);
                    }
                }
            }

            Rectangle {
                width: 100
                height: 34
                radius: 17
                color: Appearance.colors.colPrimary
                opacity: openArea.containsMouse ? 0.9 : 1

                StyledText {
                    anchors.centerIn: parent
                    text: I18n.tr("Open")
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnPrimary
                }

                MouseArea {
                    id: openArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.notification)
                            NotificationService.invokeDefaultAction(root.notification.notificationId);
                    }
                }
            }
        }
    }
}
