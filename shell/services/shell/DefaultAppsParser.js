.pragma library

function localPath(value) {
    let path = String(value || "");
    if (path.startsWith("file://"))
        path = path.substring("file://".length);
    try {
        return decodeURIComponent(path);
    } catch (error) {
        return path;
    }
}

function emptyState(definition) {
    return {
        "currentId": "",
        "candidates": [],
        "loading": false,
        "busy": false,
        "error": "",
        "icon": definition ? definition.icon : "apps"
    };
}

function normalizeDesktopId(identifier) {
    let value = String(identifier || "").trim();
    if (value === "" || value.indexOf("/") >= 0 || value.indexOf("\\") >= 0 || value.indexOf("..") >= 0 || /[\u0000-\u001f\u007f\s]/.test(value))
        return "";
    while (value.toLowerCase().endsWith(".desktop"))
        value = value.substring(0, value.length - ".desktop".length);
    if (value === "" || !/^[A-Za-z0-9][A-Za-z0-9_.+-]*$/.test(value))
        return "";
    return value + ".desktop";
}

function parseGioApplications(output) {
    const ids = [];
    for (const line of String(output || "").split("\n")) {
        const match = line.trim().match(/([A-Za-z0-9][A-Za-z0-9_.+-]*\.desktop)(?:\s|$)/);
        if (match)
            ids.push(match[1]);
    }
    return ids;
}

function terminalLineId(rawLine) {
    const line = String(rawLine || "").replace(/\r$/, "").trim();
    if (line === "" || line.startsWith("#") || line.startsWith("+") || line.startsWith("-"))
        return "";
    return normalizeDesktopId(line.split(":", 1)[0]);
}

function terminalDefault(content) {
    for (const rawLine of String(content || "").split("\n")) {
        const id = terminalLineId(rawLine);
        if (id !== "")
            return id;
    }
    return "";
}

function rewriteTerminalList(content, selectedId, invalidMsg) {
    const normalizedSelected = normalizeDesktopId(selectedId);
    if (normalizedSelected === "")
        throw new Error(invalidMsg);

    const lines = String(content || "").split("\n");
    const result = [];
    let firstTerminalIndex = -1;
    for (const rawLine of lines) {
        const id = terminalLineId(rawLine);
        if (id !== "") {
            if (firstTerminalIndex < 0)
                firstTerminalIndex = result.length;
            if (id === normalizedSelected)
                continue;
        }
        result.push(rawLine);
    }

    const selectedLine = normalizedSelected;
    if (firstTerminalIndex < 0)
        result.push(selectedLine);
    else
        result.splice(firstTerminalIndex, 0, selectedLine);

    let rewritten = result.join("\n");
    if (!rewritten.endsWith("\n"))
        rewritten += "\n";
    return rewritten;
}
