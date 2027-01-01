// Fork & Trim: end4-pC modules/ii/bar/DiNotifs.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.services.theme
import qs.commons
import qs.ui
import "../common"
import "../components"
import qs.ui.effects

Item {
    id: diNotifsRoot
    required property Item di
    anchors.fill: parent

    readonly property var notif: di.latestNotification

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (!diNotifsRoot.notif)
                return;
            if (mouse.button === Qt.RightButton) {
                NotificationService.dismissPopup(diNotifsRoot.notif.notificationId);
            } else {
                NotificationService.invokeDefaultAction(diNotifsRoot.notif.notificationId);
            }
        }
    }

    // D4g batch three: the rail face is the icon compact face — the
    // summary/body text face waits for the window-growth infra (D-9).
    ColumnLayout {
        visible: di.vertical
        anchors.centerIn: parent
        spacing: 4

        Item {
            width: 20
            height: 20
            Layout.alignment: Qt.AlignHCenter

            Image {
                id: railNotifIcon
                anchors.fill: parent
                source: IconThemeService.resolveIcon(diNotifsRoot.notif?.appIcon ?? "")
                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                visible: (diNotifsRoot.notif?.appIcon ?? "") !== "" && status !== Image.Error
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }

            MaterialShapeWrappedMaterialSymbol {
                anchors.fill: parent
                wrappedShape: MaterialShapeCanvas.Shape.Cookie12Sided
                color: Appearance.colors.colPrimary
                colSymbol: Appearance.colors.colOnPrimary
                text: "notifications"
                iconSize: (di.isMaterial ? 20 : 14) * BarScale.iconFor(di.widgetBar)
                fill: 1
                padding: 2
                visible: !railNotifIcon.visible
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: DateTime.hours + ":" + DateTime.minutes
            font.pixelSize: M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
            opacity: 0.8
        }
    }

    Item {
        id: iconWrapper
        width: 20
        height: 20
        visible: !di.vertical
        anchors {
            left: parent.left
            // end4 anchors the two icons separately (4/12 vs 0/4); the wrapper
            // reproduces that per visible child.
            leftMargin: notifIcon.visible ? (di.isMaterial ? 4 : 12) : (di.isMaterial ? 0 : 4)
            verticalCenter: parent.verticalCenter
        }

        Image {
            id: notifIcon
            anchors.fill: parent
            source: IconThemeService.resolveIcon(diNotifsRoot.notif?.appIcon ?? "")
            sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
            visible: (diNotifsRoot.notif?.appIcon ?? "") !== "" && status !== Image.Error
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
        }

        MaterialShapeWrappedMaterialSymbol {
            id: notifMaterialIcon
            anchors.fill: parent
            wrappedShape: MaterialShapeCanvas.Shape.Cookie12Sided
            color: Appearance.colors.colPrimary
            colSymbol: Appearance.colors.colOnPrimary
            text: "notifications"
            iconSize: (di.isMaterial ? 20 : 14) * BarScale.iconFor(di.widgetBar)
            fill: 1
            padding: 2
            visible: !notifIcon.visible
        }
    }

    ColumnLayout {
        id: notifTextColumn
        visible: !di.vertical
        anchors {
            left: iconWrapper.right
            leftMargin: di.isMaterial ? 14 : 2
            verticalCenter: parent.verticalCenter
            right: nowLabel.left
            rightMargin: 8
        }
        spacing: di.isMaterial ? -2 : -4

        StyledText {
            Layout.fillWidth: true
            text: (diNotifsRoot.notif?.summary ?? "").replace(/\n/g, " ")
            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(di.widgetBar)
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            maximumLineCount: 1
        }
        StyledText {
            Layout.fillWidth: true
            text: (diNotifsRoot.notif?.body ?? "").replace(/\n/g, " ")
            font.pixelSize: M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(di.widgetBar)
            color: Appearance.colors.colOnLayer0
            opacity: 0.7
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            maximumLineCount: 1
        }
    }

    StyledText {
        id: nowLabel
        anchors {
            right: parent.right
            top: parent.top
            rightMargin: 10
            topMargin: 8
        }
        visible: !di.vertical
        text: DateTime.hours + ":" + DateTime.minutes
        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontFor(di.widgetBar) - 2
        color: Appearance.colors.colOnLayer0
        opacity: 0.8
    }
}
