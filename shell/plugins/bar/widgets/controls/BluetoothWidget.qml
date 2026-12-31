import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

import qs.services.net
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "bluetooth"
    widgetVisible: BluetoothService.available
    icon: BluetoothService.connected ? "bluetooth_connected" : (BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled")
    text: !BluetoothService.enabled ? I18n.tr("Off") : (BluetoothService.connected ? (BluetoothService.connectedName || String(BluetoothService.connectedDevices.length)) : "0")
    tooltipText: BluetoothService.connected ? (BluetoothService.connectedName || I18n.tr("Bluetooth")) : I18n.tr("Bluetooth")
    activeTint: BluetoothService.connected
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", "bluetooth", screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }
}
