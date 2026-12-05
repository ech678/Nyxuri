import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "memoryUsage"
    defaultDisplayMode: "always"
    icon: "memory"
    text: `${Math.round(Number(SystemMonitorService.memory?.usagePercent ?? 0))}%`
    tooltipText: `${I18n.tr("Memory")}: ${Math.round(Number(SystemMonitorService.memory?.usagePercent ?? 0))}%`
    activeTint: Number(SystemMonitorService.memory?.usagePercent ?? 0) >= 80
    property QtObject _lease: ResourceUsageMonitor {
        target: root
        ownerId: "shell.bar.memoryUsage"
        modules: ["memory"]
    }
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
}
