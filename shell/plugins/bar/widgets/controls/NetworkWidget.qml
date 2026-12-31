import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

import qs.services.net
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "network"
    icon: NetworkService.wifiMaterialSymbol
    text: !NetworkService.available ? I18n.tr("Off") : (NetworkService.wiredConnected ? I18n.tr("Eth") : (NetworkService.wifiConnected ? (NetworkService.activeSsid || I18n.tr("Wi-Fi")) : I18n.tr("Off")))
    tooltipText: NetworkService.connected ? (NetworkService.activeSsid || I18n.tr("Network")) : I18n.tr("Wi-Fi")
    activeTint: NetworkService.connected
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", "network", screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }
}
