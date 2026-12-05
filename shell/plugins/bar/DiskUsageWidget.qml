import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "diskUsage"
    defaultDisplayMode: "always"
    icon: "hard_drive"
    readonly property var diskEntry: (SystemMonitorService.disks && SystemMonitorService.disks.length > 0) ? SystemMonitorService.disks[0] : ({})
    readonly property int pct: Math.round(Number(diskEntry?.usagePercent ?? 0))
    text: `${pct}%`
    tooltipText: `${I18n.tr("Disk")}: ${pct}%`
    activeTint: pct >= 85
    property QtObject _lease: ResourceUsageMonitor {
        target: root
        ownerId: "shell.bar.diskUsage"
        modules: ["disk"]
    }
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
}
