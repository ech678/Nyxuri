.pragma library

function entryGate(entry, context) {
    if (!entry || typeof entry !== "object")
        return {allowed: false, reason: "invalid-entry"};
    var env = context || {};
    if (typeof entry.pluginId === "string" && entry.pluginId !== ""
            && typeof env.isEnabled === "function" && !env.isEnabled(entry.pluginId))
        return {allowed: false, reason: "plugin-disabled"};
    if (entry.pluginCategory === "compositor"
            && entry.pluginDomain !== (env.sessionCompositor || ""))
        return {allowed: false, reason: "compositor-mismatch"};
    if (entry.confirmation === "power-menu" && entry.target !== "power-menu")
        return {allowed: false, reason: "confirmation-target"};
    return {allowed: true, reason: ""};
}
