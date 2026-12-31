import QtQuick
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.system
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "cpuTemp"
    defaultDisplayMode: "always"
    icon: "thermostat"
    readonly property int tempC: Math.round(Number(SystemMonitorService.cpu?.packageTemperatureCelsius ?? SystemMonitorService.cpu?.temperatureCelsius ?? 0))
    readonly property bool showUnit: BarWidgetDefaults.option("cpuTemp", root.widgetEntry, "showUnit") !== false
    readonly property bool useMono: BarWidgetDefaults.option("cpuTemp", root.widgetEntry, "useMonospaceFont") !== false
    showIcon: BarWidgetDefaults.option("cpuTemp", root.widgetEntry, "showIcon") !== false
    visualization: String(BarWidgetDefaults.option("cpuTemp", root.widgetEntry, "visualization") || "value")
    progressValue: Math.max(0, Math.min(1, tempC / 100))
    fontFamily: root.useMono ? Appearance.font.monospace : Appearance.font.main
    text: root.showUnit ? `${tempC}°C` : `${tempC}`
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
