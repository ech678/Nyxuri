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
    widgetId: "cpuUsage"
    defaultDisplayMode: "always"
    icon: "planner_review"
    readonly property int pct: Math.round(Number(SystemMonitorService.cpu?.usagePercent ?? 0))
    readonly property bool showUnit: BarWidgetDefaults.option("cpuUsage", root.widgetEntry, "showUnit") !== false
    readonly property bool useMono: BarWidgetDefaults.option("cpuUsage", root.widgetEntry, "useMonospaceFont") !== false
    showIcon: BarWidgetDefaults.option("cpuUsage", root.widgetEntry, "showIcon") !== false
    visualization: String(BarWidgetDefaults.option("cpuUsage", root.widgetEntry, "visualization") || "value")
    progressValue: Math.max(0, Math.min(1, pct / 100))
    fontFamily: root.useMono ? Appearance.font.monospace : Appearance.font.main
    text: root.showUnit ? `${pct}%` : `${pct}`
    tooltipText: `${I18n.tr("CPU")}: ${pct}%`
    activeTint: pct >= 80
    property QtObject _lease: ResourceUsageMonitor {
        target: root
        ownerId: "shell.bar.cpuUsage"
        modules: ["cpu"]
    }
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
}
