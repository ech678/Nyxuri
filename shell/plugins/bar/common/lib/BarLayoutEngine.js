.pragma library

.import "BarCapsulePaintPolicy.js" as CapsulePaint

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

function capsulePaint(entryOrName, root) {
    const entry = entryOrName && typeof entryOrName === "object" ? entryOrName : {widgetId: String(entryOrName || "")};
    const members = root && typeof root.capsuleMembersFor === "function" ? root.capsuleMembersFor(entry) : [];
    const tint = !!(root && root.styleContext && root.styleContext.capsuleTint === true);
    return CapsulePaint.resolve(entry, {
        tint: tint,
        members: members,
        paletteFor: root ? root.paletteFor : undefined,
        materialPillFor: root ? root.materialPillOverride : undefined
    });
}

function shouldPaintMaterialPill(entryOrName, root) {
    return capsulePaint(entryOrName, root).paint;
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
