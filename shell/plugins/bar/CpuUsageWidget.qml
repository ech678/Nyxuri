import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "cpuUsage"
    defaultDisplayMode: "always"
    icon: "planner_review"
    text: `${Math.round(Number(SystemMonitorService.cpu?.usagePercent ?? 0))}%`
    tooltipText: `${I18n.tr("CPU")}: ${Math.round(Number(SystemMonitorService.cpu?.usagePercent ?? 0))}%`
    activeTint: Number(SystemMonitorService.cpu?.usagePercent ?? 0) >= 80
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
