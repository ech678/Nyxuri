pragma Singleton
import QtQuick
import qs.commons
import qs.services

// Noctalia v5 2-scale typography & geometry model:
// - `scale` scales icons, text, and widget geometry uniformly
// - `fontScale` scales text only on top of `scale` (effective font = scale * fontScale)
QtObject {
    readonly property real font: fontFor(null, null)
    readonly property real icon: iconFor(null, null)

    function scaleFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.scale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.scale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? Math.max(0.5, Math.min(3.0, barVal)) : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.2, Math.min(2.5, entryVal)) : 1;
        return safeBar * safeEntry;
    }

    function fontFor(widgetBar, widgetEntry): real {
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barVal = Number(axes ? axes.fontScale : 1);
        const entryVal = Number(widgetEntry && widgetEntry.overrides ? widgetEntry.overrides.fontScale : 1);
        const safeBar = isFinite(barVal) && barVal > 0 ? Math.max(0.5, Math.min(3.0, barVal)) : 1;
        const safeEntry = isFinite(entryVal) && entryVal > 0 ? Math.max(0.2, Math.min(2.5, entryVal)) : 1;
        return scaleFor(widgetBar, widgetEntry) * safeBar * safeEntry;
    }

    function iconFor(widgetBar, widgetEntry): real {
        return scaleFor(widgetBar, widgetEntry);
    }

    function fontFamilyFor(widgetBar, widgetEntry): string {
        const ov = widgetEntry && widgetEntry.overrides ? widgetEntry.overrides : null;
        const entryFont = ov ? String(ov.fontFamily || ov.customFont || "").trim() : "";
        if (entryFont !== "")
            return entryFont;
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barFont = axes ? String(axes.fontFamily || "").trim() : "";
        return barFont !== "" ? barFont : (Fonts.ui || "sans-serif");
    }

    function fontWeightFor(widgetBar, widgetEntry, fallbackWeight): int {
        const ov = widgetEntry && widgetEntry.overrides ? widgetEntry.overrides : null;
        const entryW = Number(ov ? ov.fontWeight : -1);
        if (isFinite(entryW) && entryW > 0)
            return Math.round(entryW);
        const axes = widgetBar && widgetBar.axes ? widgetBar.axes : PersonalizationConfig.barAxes;
        const barW = Number(axes ? axes.fontWeight : -1);
        if (isFinite(barW) && barW > 0)
            return Math.round(barW);
        if (fallbackWeight !== undefined && fallbackWeight > 0)
            return fallbackWeight;
        return (Fonts.uiWeight !== undefined && Fonts.uiWeight > 0) ? Fonts.uiWeight : Font.Normal;
    }
}
