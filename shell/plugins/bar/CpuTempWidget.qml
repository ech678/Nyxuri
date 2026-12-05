import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "cpuTemp"
    defaultDisplayMode: "always"
    icon: "thermostat"
    readonly property int tempC: Math.round(Number(SystemMonitorService.cpu?.packageTemperatureCelsius ?? SystemMonitorService.cpu?.temperatureCelsius ?? 0))
    text: `${tempC}°C`
    tooltipText: `${I18n.tr("CPU temperature")}: ${tempC}°C`
    activeTint: tempC >= 80
    property QtObject _lease: ResourceUsageMonitor {
        target: root
        ownerId: "shell.bar.cpuTemp"
        modules: ["cpu"]
    }
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
}
