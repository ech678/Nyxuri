.pragma library

function buildDisplayEntries(templates, renderErrors, isSupportedFn) {
    const result = [];
    const groups = {};
    for (const t of templates) {
        const groupKey = String(t.group || "").trim();
        if (groupKey === "") {
            const renderErr = String(renderErrors[t.id] || "");
            const supported = isSupportedFn(t);
            result.push({
                "key": t.id,
                "title": t.title || t.id,
                "category": t.category || (t.origin === "user" ? "user" : "misc"),
                "icon": t.icon || "palette",
                "description": t.description || "",
                "origin": t.origin,
                "compositor": t.compositor || "",
                "compositorSupported": supported,
                "members": [t],
                "memberIds": [t.id],
                "valid": t.valid,
                "error": t.error || "",
                "renderError": renderErr,
                "hasPostHook": !!t.hasPostHook,
                "postHooks": t.postHook ? [t.postHook] : [],
                "outputPaths": t.outputPath ? [t.outputPath] : [],
                "primaryOutput": t.outputPath || ""
            });
            continue;
        }
        if (!groups[groupKey]) {
            const entry = {
                "key": groupKey,
                "title": t.title || groupKey,
                "category": t.category || "misc",
                "icon": t.icon || "palette",
                "description": t.description || "",
                "origin": t.origin,
                "compositor": t.compositor || "",
                "compositorSupported": isSupportedFn(t),
                "members": [],
                "memberIds": [],
                "valid": true,
                "error": "",
                "renderError": "",
                "hasPostHook": false,
                "postHooks": [],
                "outputPaths": [],
                "primaryOutput": ""
            };
            groups[groupKey] = entry;
            result.push(entry);
        }
        const g = groups[groupKey];
        g.members.push(t);
        g.memberIds.push(t.id);
        if (!t.valid) {
            g.valid = false;
            if (t.error && g.error.indexOf(t.error) === -1)
                g.error = g.error ? (g.error + "; " + t.error) : t.error;
        }
        const memberErr = String(renderErrors[t.id] || "");
        if (memberErr !== "")
            g.renderError = g.renderError ? (g.renderError + "\n" + t.id + ": " + memberErr) : memberErr;
        if (t.hasPostHook) {
            g.hasPostHook = true;
            if (t.postHook && g.postHooks.indexOf(t.postHook) === -1)
                g.postHooks.push(t.postHook);
        }
        if (t.outputPath && g.outputPaths.indexOf(t.outputPath) === -1) {
            g.outputPaths.push(t.outputPath);
            if (g.primaryOutput === "")
                g.primaryOutput = t.outputPath;
        }
        if (!isSupportedFn(t))
            g.compositorSupported = false;
    }
    return result;
}
