// Fork & Trim: end4-pC modules/ii/bar/DiNotifs.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.commons
import qs.ui

Item {
    id: diNotifsRoot
    required property Item di
    anchors.fill: parent

    readonly property var notif: di.latestNotification

    property bool growthPopupVisible: false
    property bool _growthPopupClosing: false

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

    HoverHandler {
        id: notificationGrowthHover

        enabled: diNotifsRoot.di ? diNotifsRoot.di.vertical : false
        onHoveredChanged: {
            if (hovered) {
                notificationGrowthHideTimer.stop();
                notificationGrowthShowTimer.restart();
            } else {
                notificationGrowthShowTimer.stop();
                notificationGrowthHideTimer.restart();
            }
        }
    }

    Timer {
        id: notificationGrowthShowTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (!diNotifsRoot.di)
                return;
            diNotifsRoot.di.notificationGrowthRequested = true;
        }
    }

    Timer {
        id: notificationGrowthHideTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (!diNotifsRoot.di)
                return;
            diNotifsRoot.di.notificationGrowthRequested = false;
        }
    }

    Connections {
        target: diNotifsRoot.di

        function onNotificationGrowthRequestedChanged() {
            if (!diNotifsRoot.di)
                return;
            diNotifsRoot._growthPopupClosing = false;
            diNotifsRoot.growthPopupVisible = diNotifsRoot.di.notificationGrowthRequested;
        }
    }

    RailGrowthPopup {
        anchorItem: diNotifsRoot
        contentComponent: notificationGrowthComponent
        presented: diNotifsRoot.growthPopupVisible
        closing: diNotifsRoot._growthPopupClosing
        barAxes: diNotifsRoot.di && diNotifsRoot.di.widgetBar ? diNotifsRoot.di.widgetBar.axes : PersonalizationConfig.barAxes
    }

    Component {
        id: notificationGrowthComponent

        NotificationGrowthPopup {
            notification: diNotifsRoot.notif
        }
    }

    // D4g batch three: the rail face is the icon compact face; the
    // summary/body text face grows out of it through RailGrowthPopup.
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
                source: ThemeService.resolveIcon(diNotifsRoot.notif?.appIcon ?? "")
                visible: (diNotifsRoot.notif?.appIcon ?? "") !== "" && status !== Image.Error
                fillMode: Image.PreserveAspectFit
                asynchronous: true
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
            text: TimeService.hours + ":" + TimeService.minutes
            font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(di.widgetBar)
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
            source: ThemeService.resolveIcon(diNotifsRoot.notif?.appIcon ?? "")
            visible: (diNotifsRoot.notif?.appIcon ?? "") !== "" && status !== Image.Error
            fillMode: Image.PreserveAspectFit
            asynchronous: true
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
            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(di.widgetBar)
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            maximumLineCount: 1
        }
        StyledText {
            Layout.fillWidth: true
            text: (diNotifsRoot.notif?.body ?? "").replace(/\n/g, " ")
            font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(di.widgetBar)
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
        text: TimeService.hours + ":" + TimeService.minutes
        font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(di.widgetBar) - 2
        color: Appearance.colors.colOnLayer0
        opacity: 0.8
    }
}
