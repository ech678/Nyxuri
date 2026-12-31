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
    widgetId: "swapUsage"
    defaultDisplayMode: "always"
    icon: "swap_horiz"
    readonly property real totalBytes: Number(SystemMonitorService.swapTotalBytes ?? 0)
    readonly property real usedBytes: Number(SystemMonitorService.swapUsedBytes ?? 0)
    readonly property int pct: totalBytes > 0 ? Math.round((usedBytes / totalBytes) * 100) : 0
    readonly property bool showUnit: BarWidgetDefaults.option("swapUsage", root.widgetEntry, "showUnit") !== false
    readonly property bool useMono: BarWidgetDefaults.option("swapUsage", root.widgetEntry, "useMonospaceFont") !== false
    showIcon: BarWidgetDefaults.option("swapUsage", root.widgetEntry, "showIcon") !== false
    visualization: String(BarWidgetDefaults.option("swapUsage", root.widgetEntry, "visualization") || "value")
    progressValue: Math.max(0, Math.min(1, pct / 100))
    fontFamily: root.useMono ? Appearance.font.monospace : Appearance.font.main
    widgetVisible: totalBytes > 0
    text: root.showUnit ? `${pct}%` : `${pct}`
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
