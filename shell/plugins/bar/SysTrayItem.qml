pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import Qt5Compat.GraphicalEffects
import qs.services
import qs.commons
import qs.ui

MouseArea {
    id: trayItemRoot
    required property SystemTrayItem item
    property bool targetMenuOpen: false
    readonly property bool tintIcon: Config.options?.bar?.m3?.tray?.monochromeIcons ?? true
    readonly property bool isDnd: NotificationService.silent || UiPreferences.dndEnabled
    readonly property bool isDarkMode: PersonalizationConfig.themeMode === "dark"
    property bool alertActive: false

    function matchesNotification(notif) {
        if (!notif || !item)
            return false;
        const itemId = String(item.id || "").toLowerCase();
        const itemTitle = String(item.title || "").toLowerCase();
        const itemTooltip = String(item.tooltipTitle || "").toLowerCase();
        const itemTokens = [itemId, itemTitle, itemTooltip].filter(s => s.length >= 2);
        const notifTokens = [
            String(notif.appName || "").toLowerCase(),
            String(notif.appIcon || "").toLowerCase(),
            String(notif.notification && notif.notification.desktopEntry ? notif.notification.desktopEntry : "").toLowerCase()
        ].filter(s => s.length >= 2);
        for (let i = 0; i < itemTokens.length; i += 1) {
            for (let j = 0; j < notifTokens.length; j += 1) {
                if (itemTokens[i] === notifTokens[j]
                        || itemTokens[i].indexOf(notifTokens[j]) >= 0
                        || notifTokens[j].indexOf(itemTokens[i]) >= 0) {
                    return true;
                }
            }
        }
        // Electron/Chromium SNI (e.g. LinuxQQ) registers as "chrome_status_icon_*" with empty title/tooltip.
        if (itemId.indexOf("chrome_status_icon") === 0 && itemTitle.length === 0 && itemTooltip.length === 0) {
            const electronApps = ["qq", "linuxqq", "wechat", "discord", "telegram", "slack", "element"];
            for (let j = 0; j < notifTokens.length; j += 1) {
                for (let k = 0; k < electronApps.length; k += 1) {
                    if (notifTokens[j].indexOf(electronApps[k]) >= 0)
                        return true;
                }
            }
        }
        return false;
    }

    Timer {
        id: alertTimer
        interval: 4500
        repeat: false
        onTriggered: trayItemRoot.alertActive = false
    }

    Connections {
        target: NotificationService

        function onNotify(notification) {
            if (trayItemRoot.isDnd)
                return;
            if (trayItemRoot.matchesNotification(notification)) {
                trayItemRoot.alertActive = true;
                alertTimer.restart();
            }
        }
    }

    onIsDndChanged: {
        if (isDnd) {
            alertTimer.stop();
            alertActive = false;
        }
    }

    signal menuOpened(qsWindow: var)
    signal menuClosed

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: 20
    implicitHeight: 20
    onPressed: event => {
        trayItemRoot.alertActive = false;
        alertTimer.stop();
        console.log("[SysTrayItem] onPressed: button=" + event.button + " id=" + (item ? item.id : "null") + " hasMenu=" + (item ? item.hasMenu : "null"));
        switch (event.button) {
        case Qt.LeftButton:
            item.activate();
            break;
        case Qt.RightButton:
            console.log("[SysTrayItem] right-click! hasMenu=" + item.hasMenu + " menu.item=" + menu.item);
            if (item.hasMenu) {
                if (menu.item && menu.item.visible)
                    menu.item.close();
                else
                    menu.open();
            }
            break;
        }
        event.accepted = true;
    }
    onEntered: {
        tooltip.text = TrayService.getTooltipForItem(trayItemRoot.item);
    }

    readonly property bool barVertical: Config.options?.bar?.vertical ?? false
    readonly property bool barAtEnd: Config.options?.bar?.edge === "bottom" || Config.options?.bar?.edge === "right"

    Loader {
        id: menu
        function open() {
            if (menu.item) {
                menu.item.open();
            } else {
                menu.active = true;
            }
        }
        active: false
        sourceComponent: SysTrayMenu {
            id: trayMenuInstance
            Component.onCompleted: trayMenuInstance.open()
            trayItemMenuHandle: trayItemRoot.item.menu
            trayItemId: trayItemRoot.item.id
            anchor {
                window: trayItemRoot.QsWindow.window
                item: trayItemRoot
                gravity: trayItemRoot.barVertical ? (trayItemRoot.barAtEnd ? Edges.Left : Edges.Right) : (trayItemRoot.barAtEnd ? Edges.Top : Edges.Bottom)
                edges: trayItemRoot.barVertical ? (trayItemRoot.barAtEnd ? Edges.Left : Edges.Right) : (trayItemRoot.barAtEnd ? Edges.Top : Edges.Bottom)
                adjustment: trayItemRoot.barVertical ? PopupAdjustment.SlideY : PopupAdjustment.SlideX
            }
            onMenuOpened: window => trayItemRoot.menuOpened(window)
            onMenuClosed: {
                trayItemRoot.menuClosed();
                menu.active = false;
            }
        }
    }

    // Blinking rounded-rectangle indicator behind the tray icon (non-DND only)
    Rectangle {
        id: alertBg
        anchors.fill: parent
        anchors.margins: -3
        radius: 7
        z: -1
        visible: trayItemRoot.alertActive
        color: trayItemRoot.isDarkMode
               ? Qt.lighter(Appearance.m3colors.m3primary, 1.35)
               : Qt.darker(Appearance.m3colors.m3primary, 1.35)
        border.width: 1
        border.color: ColorUtils.transparentize(trayItemRoot.isDarkMode ? "#ffffff" : "#000000", 0.75)

        SequentialAnimation on opacity {
            running: trayItemRoot.alertActive
            loops: Animation.Infinite
            NumberAnimation {
                from: 0.95
                to: 0.2
                duration: 420
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                from: 0.2
                to: 0.95
                duration: 420
                easing.type: Easing.InOutSine
            }
        }
    }

    IconImage {
        id: trayIcon
        source: TrayService.getSafeIcon(trayItemRoot.item)
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
    }

    Loader {
        active: trayItemRoot.tintIcon
        anchors.fill: trayIcon
        sourceComponent: Item {
            Desaturate {
                id: desaturatedIcon
                visible: false
                anchors.fill: parent
                source: trayIcon
                desaturation: 0.8
            }
            ColorOverlay {
                anchors.fill: desaturatedIcon
                source: desaturatedIcon
                color: ColorUtils.transparentize(M3Palette.pillInk("sysTray"), 0.9)
            }
        }
    }

    M3ToolTip {
        id: tooltip
        extraVisibleCondition: trayItemRoot.containsMouse
        alternativeVisibleCondition: extraVisibleCondition
        anchorEdges: (!Config.options.bar.bottom && !Config.options.bar.vertical) ? Edges.Bottom : Edges.Top
    }
}
