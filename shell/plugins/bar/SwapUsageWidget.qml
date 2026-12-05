import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "swapUsage"
    defaultDisplayMode: "always"
    icon: "swap_horiz"
    readonly property real totalBytes: Number(SystemMonitorService.swapTotalBytes ?? 0)
    readonly property real usedBytes: Number(SystemMonitorService.swapUsedBytes ?? 0)
    readonly property int pct: totalBytes > 0 ? Math.round((usedBytes / totalBytes) * 100) : 0
    widgetVisible: totalBytes > 0
    text: `${pct}%`
    tooltipText: `${I18n.tr("Swap")}: ${pct}%`
    activeTint: pct >= 70
    property QtObject _lease: ResourceUsageMonitor {
        target: root
        ownerId: "shell.bar.swapUsage"
        modules: ["memory"]
    }
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
}
