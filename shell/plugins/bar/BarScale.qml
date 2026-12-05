pragma Singleton
import QtQuick
import qs.services

// D4c/D4e: barConfigs fontScale & iconScale multipliers (default 1.0 = the
// NexusStyle type scale and end4 icon baselines untouched). Multi-bar surfaces
// pass their injected `widgetBar` through fontFor()/iconFor() so each bar
// scales independently; settings/uninjected callers fall back to activeBarConfig.
QtObject {
    readonly property real font: fontFor(null, null)
    readonly property real icon: iconFor(null, null)

    function fontFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.fontScale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.fontScale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? barVal : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.5, Math.min(2.0, entryVal)) : 1;
        return safeBar * safeEntry;
    }

    function iconFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.iconScale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.iconScale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? barVal : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.5, Math.min(2.0, entryVal)) : 1;
        return safeBar * safeEntry;
    }
}
