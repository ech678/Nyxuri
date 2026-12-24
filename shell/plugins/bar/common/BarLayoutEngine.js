.pragma library

function primaryImplicit(layout, vertical) {
    return vertical ? layout.implicitHeight : layout.implicitWidth;
}

function filterLayout(entries, root) {
    let filtered = Array.from(entries ?? []).filter(entry => entry && entry.enabled !== false);
    if (typeof root.widgetAvailable === "function")
        filtered = filtered.filter(entry => root.widgetAvailable(entry.widgetId));
    if (!root.trayHasItems)
        filtered = filtered.filter(entry => entry.widgetId !== "tray");
    if (!root.batteryAvailable)
        filtered = filtered.filter(entry => entry.widgetId !== "battery");
    return filtered;
}

function overflowMeasure(entries, repeater, zone, root, OverflowLayout) {
    const fallback = root.axes[zone + "OverflowMode"] === "bar" ? "bar" : "auto";
    const list = [];
    for (let i = 0; i < entries.length; i += 1) {
        const group = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
        const flat = Object.assign({
            widgetId: entries[i].widgetId
        }, entries[i].overrides || {});
        list.push({
            size: group ? group.overflowEntrySize : 0,
            min: group ? group.overflowEntryMin : 0,
            mode: OverflowLayout.placement(flat, fallback),
            priority: OverflowLayout.priority(flat)
        });
    }
    return list;
}

function sameGroups(a, b) {
    if (!Array.isArray(a) || a.length !== (b ? b.length : -1))
        return false;
    for (let i = 0; i < a.length; i += 1) {
        if (a[i] !== b[i])
            return false;
    }
    return true;
}

function shouldPaintMaterialPill(name, root) {
    if (!root.styleContext.tint)
        return false;
    if (typeof root.materialPillOverride === "function") {
        const override = root.materialPillOverride(name);
        if (typeof override === "boolean")
            return override;
    }
    const blacklist = ["workspaces", "separator", "powerButton", "docktoPanel", "leftSidebarButton", "rightSidebarButton", "activeWindow", "island"];
    return !blacklist.includes(name);
}

function getScrollIcon(action) {
    if (action === "brightness")
        return "light_mode";
    if (action === "volume")
        return "volume_up";
    if (action === "workspace")
        return "workspaces";
    if (action === "content")
        return "swap_horiz";
    return "";
}

function scrollTooltipKey(action) {
    if (action === "brightness")
        return "Scroll to change brightness";
    if (action === "volume")
        return "Scroll to change volume";
    if (action === "workspace")
        return "Scroll to switch workspaces";
    if (action === "content")
        return "Scroll to pan columns";
    return "";
}
