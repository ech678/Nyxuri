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
    widgetId: "diskUsage"
    defaultDisplayMode: "always"
    icon: "hard_drive"
    readonly property var diskEntry: (SystemMonitorService.disks && SystemMonitorService.disks.length > 0) ? SystemMonitorService.disks[0] : ({})
    readonly property int pct: Math.round(Number(diskEntry?.usagePercent ?? 0))
    readonly property bool showUnit: BarWidgetDefaults.option("diskUsage", root.widgetEntry, "showUnit") !== false
    readonly property bool useMono: BarWidgetDefaults.option("diskUsage", root.widgetEntry, "useMonospaceFont") !== false
    showIcon: BarWidgetDefaults.option("diskUsage", root.widgetEntry, "showIcon") !== false
    visualization: String(BarWidgetDefaults.option("diskUsage", root.widgetEntry, "visualization") || "value")
    progressValue: Math.max(0, Math.min(1, pct / 100))
    fontFamily: root.useMono ? Appearance.font.monospace : Appearance.font.main
    text: root.showUnit ? `${pct}%` : `${pct}`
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
