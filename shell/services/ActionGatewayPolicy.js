.pragma library

.import "plugins/PluginHostContract.js" as HostContract

var HOST_ROLE_DOMAINS = {
    sessionLocker: "lock",
    settingsHost: "settings",
    sidebarHost: "sidebars",
    islandHost: "bar",
    launcherHost: "launcher",
    clipboardHost: "clipboard",
    wallpaperHost: "wallpaper",
    sceneHost: "wallpaper",
    powerHost: "power",
    sessionHost: "power"
};

var RESERVED_INTENT_OWNERS = {
    "shortcut-map": "shell",
    "wallpaper": "shell.wallpaper"
};

function hostOwner(role) {
    var key = String(role || "");
    var domain = Object.prototype.hasOwnProperty.call(HOST_ROLE_DOMAINS, key)
        ? HOST_ROLE_DOMAINS[key] : "";
    return domain ? "shell." + domain : "";
}

function isFirstPartyOwner(owner) {
    var key = String(owner || "").trim();
    return key === "shell" || key.indexOf("shell.") === 0;
}

function checkHostRegistration(role, owner) {
    var expected = hostOwner(role);
    if (!expected)
        return {ok: false, reason: "unknown-role"};
    var key = String(owner || "").trim();
    if (!key)
        return {ok: false, reason: "missing-owner"};
    if (key !== expected)
        return {ok: false, reason: "reserved-host"};
    return {ok: true, reason: ""};
}

function checkIntentRegistration(target, owner, existingOwner) {
    var key = String(target || "").trim();
    if (!key)
        return {ok: false, reason: "invalid-target"};
    var ownerKey = String(owner || "").trim();
    if (HostContract.isReservedTarget(key)) {
        var expected = Object.prototype.hasOwnProperty.call(RESERVED_INTENT_OWNERS, key)
            ? RESERVED_INTENT_OWNERS[key] : "";
        if (!expected)
            return {ok: false, reason: "reserved-target"};
        if (ownerKey !== expected)
            return {ok: false, reason: "reserved-target-owner"};
    }
    if (existingOwner !== undefined && existingOwner !== null) {
        var existingKey = String(existingOwner).trim();
        if (existingKey !== ownerKey)
            return {ok: false, reason: isFirstPartyOwner(existingKey) ? "first-party-owned" : "owner-conflict"};
    }
    return {ok: true, reason: ""};
}

function checkIntentRemoval(target, owner, existingOwner) {
    var key = String(target || "").trim();
    if (!key)
        return {ok: false, reason: "invalid-target"};
    if (existingOwner === undefined || existingOwner === null)
        return {ok: false, reason: "missing-handler"};
    var existingKey = String(existingOwner).trim();
    if (owner === undefined || owner === null || String(owner).trim() === "") {
        if (existingKey !== "")
            return {ok: false, reason: "owner-required"};
        return {ok: true, reason: ""};
    }
    if (String(owner).trim() !== existingKey)
        return {ok: false, reason: "owner-mismatch"};
    return {ok: true, reason: ""};
}

function unregisterHandlersFor(handlers, owner) {
    var source = handlers && typeof handlers === "object" ? handlers : {};
    var key = String(owner === undefined || owner === null ? "" : owner).trim();
    var out = {};
    var removed = false;
    var targets = Object.keys(source);
    for (var i = 0; i < targets.length; i += 1) {
        var target = targets[i];
        var entry = source[target];
        var entryOwner = entry && typeof entry === "object" ? String(entry.owner || "") : "";
        if (entryOwner === key) {
            removed = true;
            continue;
        }
        out[target] = entry;
    }
    return {handlers: out, removed: removed};
}
