.pragma library

function deriveTemplateId(path) {
    if (!path)
        return "";
    const slash = path.lastIndexOf("/");
    let base = slash >= 0 ? path.substring(slash + 1) : path;
    const dot = base.lastIndexOf(".");
    if (dot > 0)
        base = base.substring(0, dot);
    return base.replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^[.-]+|[.-]+$/g, "").toLowerCase();
}

function shortPath(path, homeDir) {
    const value = String(path || "");
    if (value === "")
        return "";
    const home = homeDir || "";
    if (home !== "" && value.indexOf(home + "/") === 0)
        return "~" + value.substring(home.length);
    return value;
}

function categoryLabel(category, translate) {
    switch (category) {
    case "":
        return translate("All");
    case "terminal":
        return translate("Terminal");
    case "audio":
        return translate("Audio");
    case "editor":
        return translate("Editor");
    case "launcher":
        return translate("Launcher");
    case "system":
        return translate("System");
    case "compositor":
        return translate("Compositor");
    case "input":
        return translate("Input");
    case "browser":
        return translate("Browser");
    case "user":
        return translate("User templates");
    default:
        return translate("Other");
    }
}

function isEntryActive(entry, isTemplateEnabled) {
    if (!entry || !entry.valid)
        return false;
    for (let i = 0; i < entry.memberIds.length; i += 1) {
        if (!isTemplateEnabled(entry.memberIds[i]))
            return false;
    }
    return entry.memberIds.length > 0;
}

function isEntryRendering(entry, renderingId) {
    if (!entry || renderingId === "")
        return false;
    return entry.memberIds.indexOf(renderingId) !== -1;
}

function entryTooltip(entry, shortPathFn, translate) {
    if (!entry)
        return "";
    const lines = [];
    if (entry.outputPaths && entry.outputPaths.length > 0) {
        for (let i = 0; i < entry.outputPaths.length; i += 1)
            lines.push(shortPathFn(entry.outputPaths[i]));
    } else if (entry.description) {
        lines.push(entry.description);
    }
    if (!entry.compositorSupported && entry.compositor)
        lines.push(translate("Compositor: %1").replace("%1", entry.compositor));
    if (entry.renderError) {
        lines.push(entry.renderError);
    } else if (!entry.valid && entry.error) {
        lines.push(entry.error);
    }
    return lines.join("\n");
}

function entrySubtitle(entry, opts) {
    if (opts.isRendering)
        return opts.translate("Rendering…");
    if (entry.renderError !== "")
        return opts.translate("Render failed");
    if (!entry.valid)
        return opts.translate("Missing file");
    if (!entry.compositorSupported)
        return entry.compositor ? entry.compositor : opts.translate("Unavailable");
    if (entry.origin === "user")
        return opts.shortPath(entry.primaryOutput);
    if (entry.memberIds.length > 1)
        return opts.translate("%1 files").replace("%1", String(entry.memberIds.length));
    return opts.categoryLabel(entry.category);
}
