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
    widgetId: "memoryUsage"
    defaultDisplayMode: "always"
    icon: "memory"
    readonly property var memSnap: SystemMonitorService.memory ?? ({})
    readonly property int pct: Math.round(Number(root.memSnap.usagePercent ?? 0))
    readonly property real usedGiB: Number(root.memSnap.usedBytes ?? 0) / (1024 * 1024 * 1024)
    readonly property real totalGiB: Number(root.memSnap.totalBytes ?? 0) / (1024 * 1024 * 1024)
    readonly property string displayFormat: String(BarWidgetDefaults.option("memoryUsage", root.widgetEntry, "displayFormat") || "percent")
    readonly property bool showUnit: BarWidgetDefaults.option("memoryUsage", root.widgetEntry, "showUnit") !== false
    readonly property bool useMono: BarWidgetDefaults.option("memoryUsage", root.widgetEntry, "useMonospaceFont") !== false
    showIcon: BarWidgetDefaults.option("memoryUsage", root.widgetEntry, "showIcon") !== false
    visualization: String(BarWidgetDefaults.option("memoryUsage", root.widgetEntry, "visualization") || "value")
    progressValue: Math.max(0, Math.min(1, pct / 100))
    fontFamily: root.useMono ? Appearance.font.monospace : Appearance.font.main
    text: {
        if (root.displayFormat === "used")
            return root.showUnit ? `${root.usedGiB.toFixed(1)} GiB` : root.usedGiB.toFixed(1);
        if (root.displayFormat === "usedAndTotal")
            return root.showUnit ? `${root.usedGiB.toFixed(1)} / ${Math.round(root.totalGiB)} GiB` : `${root.usedGiB.toFixed(1)}/${Math.round(root.totalGiB)}`;
        return root.showUnit ? `${root.pct}%` : `${root.pct}`;
    }
    tooltipText: `${I18n.tr("Memory")}: ${root.pct}% (${root.usedGiB.toFixed(1)} / ${Math.round(root.totalGiB)} GiB)`
    activeTint: pct >= 80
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
