.pragma library

function declaredAnchor(anchors, anchorId) {
    var list = Array.isArray(anchors) ? anchors : [];
    for (var i = 0; i < list.length; i += 1) {
        var entry = list[i];
        if (!entry || entry.id !== anchorId)
            continue;
        if (typeof entry.pluginId !== "string" || entry.pluginId === "")
            continue;
        return entry;
    }
    return null;
}

function declaredOwner(anchors, anchorId) {
    var entry = declaredAnchor(anchors, anchorId);
    return entry ? String(entry.pluginId) : "";
}

function canRegister(anchors, registered, anchor) {
    if (!anchor || typeof anchor !== "object")
        return {ok: false, owner: "", reason: "invalid anchor registration"};
    var anchorId = String(anchor.anchorId || "");
    if (!anchorId)
        return {ok: false, owner: "", reason: "anchors need a non-empty anchorId"};
    var entry = declaredAnchor(anchors, anchorId);
    if (!entry)
        return {
            ok: false,
            owner: "",
            reason: "anchor '" + anchorId + "' is not declared by any installed plugin manifest"
        };
    var owner = String(entry.pluginId);
    if (typeof anchor.owner !== "string" || anchor.owner === "")
        return {
            ok: false,
            owner: owner,
            reason: "anchor '" + anchorId + "' registration is missing its owner (declared owner '" + owner + "')"
        };
    if (anchor.owner !== owner)
        return {
            ok: false,
            owner: owner,
            reason: "anchor '" + anchorId + "' is owned by '" + owner + "', not '" + anchor.owner + "'"
        };
    if (registered && typeof registered === "object"
            && Object.prototype.hasOwnProperty.call(registered, anchorId)) {
        if (registered[anchorId] === anchor)
            return {ok: true, owner: owner, reason: ""};
        return {
            ok: false,
            owner: owner,
            reason: "anchor '" + anchorId + "' is already registered; keeping the first registration"
        };
    }
    return {ok: true, owner: owner, reason: ""};
}
