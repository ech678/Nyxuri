.pragma library

var GROUP_ID = "capsuleGroup";
var BLACKLIST = ["workspaces", "separator", "powerButton", "docktoPanel", "leftSidebarButton", "rightSidebarButton", "activeWindow", "island"];
var MONITOR_IDS = ["cpuUsage", "memoryUsage", "cpuTemp", "diskUsage", "swapUsage"];
var INDICATOR_IDS = ["volume", "microphone", "network", "bluetooth", "keyboardLayout", "notificationHistory"];

function entryOf(entryOrName) {
    if (entryOrName && typeof entryOrName === "object")
        return entryOrName;
    return {widgetId: String(entryOrName || "")};
}

function widgetIdOf(entry) {
    var value = entry && typeof entry === "object" ? entry.widgetId : entry;
    return String(value || "");
}

function overridesOf(entry) {
    return entry && typeof entry === "object" && entry.overrides && typeof entry.overrides === "object"
        ? entry.overrides : {};
}

function isGroup(entry) {
    return widgetIdOf(entry) === GROUP_ID;
}

function membersOf(entry, context) {
    if (!isGroup(entry))
        return [];
    var source = context && Array.isArray(context.members) ? context.members : [];
    var out = [];
    for (var i = 0; i < source.length; i += 1) {
        var member = source[i];
        var id = widgetIdOf(member);
        if (!id)
            continue;
        if (member && typeof member === "object" && member.enabled === false)
            continue;
        out.push(id);
    }
    return out;
}

function builtinBucket(memberIds) {
    var list = Array.isArray(memberIds) ? memberIds : [];
    for (var i = 0; i < list.length; i += 1) {
        if (MONITOR_IDS.indexOf(list[i]) >= 0)
            return "monitor";
        if (INDICATOR_IDS.indexOf(list[i]) >= 0)
            return "indicators";
    }
    return "default";
}

function declaredPalette(id, context) {
    if (!context || typeof context.paletteFor !== "function")
        return "";
    var value = context.paletteFor(id);
    return value === undefined || value === null ? "" : String(value);
}

function declaredMaterialPill(id, context) {
    if (!context || typeof context.materialPillFor !== "function")
        return undefined;
    var value = context.materialPillFor(id);
    return typeof value === "boolean" ? value : undefined;
}

function groupPalette(overrides, memberIds, context) {
    var override = String(overrides.palette || "");
    if (override !== "")
        return override;
    var agreed = memberIds.length > 0;
    var first = "";
    for (var i = 0; i < memberIds.length && agreed; i += 1) {
        var value = declaredPalette(memberIds[i], context);
        if (value === "" || value === "default") {
            agreed = false;
            break;
        }
        if (i === 0)
            first = value;
        else if (value !== first)
            agreed = false;
    }
    return agreed ? first : builtinBucket(memberIds);
}

function groupMaterialPill(overrides, memberIds, context) {
    if (typeof overrides.materialPill === "boolean")
        return overrides.materialPill;
    if (memberIds.length > 0) {
        var allOff = true;
        for (var i = 0; i < memberIds.length; i += 1) {
            if (declaredMaterialPill(memberIds[i], context) !== false) {
                allOff = false;
                break;
            }
        }
        if (allOff)
            return false;
    }
    return BLACKLIST.indexOf(GROUP_ID) < 0;
}

function entryMaterialPill(entry, context) {
    var id = widgetIdOf(entry);
    var declared = declaredMaterialPill(id, context);
    if (declared !== undefined)
        return declared;
    return BLACKLIST.indexOf(id) < 0;
}

function entryPalette(entry, context) {
    var id = widgetIdOf(entry);
    var declared = declaredPalette(id, context);
    return declared !== "" ? declared : id;
}

function resolve(entryOrName, context) {
    var entry = entryOf(entryOrName);
    var ctx = context && typeof context === "object" ? context : {};
    var group = isGroup(entry);
    var overrides = overridesOf(entry);
    var memberIds = membersOf(entry, ctx);
    var palette = group ? groupPalette(overrides, memberIds, ctx) : entryPalette(entry, ctx);
    var paint = ctx.tint === true && (group ? groupMaterialPill(overrides, memberIds, ctx) : entryMaterialPill(entry, ctx));
    return {group: group, paint: paint, palette: palette};
}
