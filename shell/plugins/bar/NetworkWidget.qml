import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "network"
    icon: {
        if (!NetworkService.available)
            return "signal_wifi_off";
        if (NetworkService.wiredConnected)
            return "settings_ethernet";
        if (!NetworkService.wifiConnected)
            return "signal_wifi_0_bar";
        if (NetworkService.signalStrength >= 75)
            return "signal_wifi_4_bar";
        if (NetworkService.signalStrength >= 50)
            return "signal_wifi_3_bar";
        if (NetworkService.signalStrength >= 25)
            return "signal_wifi_2_bar";
        return "signal_wifi_1_bar";
    }
    text: !NetworkService.available ? I18n.tr("Off") : (NetworkService.wiredConnected ? I18n.tr("Eth") : (NetworkService.wifiConnected ? (NetworkService.activeSsid || I18n.tr("Wi-Fi")) : I18n.tr("Off")))
    tooltipText: NetworkService.connected ? (NetworkService.activeSsid || I18n.tr("Network")) : I18n.tr("Wi-Fi")
    activeTint: NetworkService.connected
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", "network", screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }
}
