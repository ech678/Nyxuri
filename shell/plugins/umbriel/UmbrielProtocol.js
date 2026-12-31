.pragma library

function resolveConfigPath(raw, baseDir, homeDir, fallbackDir) {
    let p = String(raw || "").trim();
    if (!p)
        return "";
    if (p.startsWith("~/"))
        p = homeDir + "/" + p.slice(2);
    else if (!p.startsWith("/"))
        p = (baseDir || fallbackDir) + "/" + p;
    return p;
}

function extractIncludePaths(parsed, baseDir, homeDir, fallbackDir) {
    const out = [];
    const groups = [
        parsed && parsed.include ? parsed.include.files : null,
        parsed && parsed.include && parsed.include.optional ? parsed.include.optional.files : null
    ];
    for (let g = 0; g < groups.length; g++) {
        const list = Array.isArray(groups[g]) ? groups[g] : [];
        for (let i = 0; i < list.length; i++) {
            const p = resolveConfigPath(list[i], baseDir, homeDir, fallbackDir);
            if (p && out.indexOf(p) < 0)
                out.push(p);
        }
    }
    return out;
}

function dirOf(filePath, fallbackDir) {
    const idx = String(filePath || "").lastIndexOf("/");
    return idx > 0 ? String(filePath).slice(0, idx) : fallbackDir;
}

function mergeIncludePaths(existing, extra, mainConfig) {
    if (!extra || extra.length === 0)
        return null;
    const merged = existing.slice();
    let added = false;
    for (let i = 0; i < extra.length; i++) {
        const p = extra[i];
        if (p && p !== mainConfig && merged.indexOf(p) < 0) {
            merged.push(p);
            added = true;
        }
    }
    return added ? merged : null;
}

function mapOutputs(outputsData) {
    const out = {};
    for (const o of (outputsData || [])) {
        if (!o || !o.name)
            continue;
        out[o.name] = {
            name: o.name,
            make: o.make || "",
            model: o.model || "",
            serial: o.serial || "",
            logical: o.logical || null,
            current_mode: o.current_mode !== undefined ? o.current_mode : 0,
            modes: o.modes || [],
            scale: o.scale || (o.logical && o.logical.scale ? o.logical.scale : 1.0),
            transform: o.transform || "Normal"
        };
    }
    return out;
}

function projectWorkspaces(prevMap, list) {
    const newMap = {};
    for (const ws of (list || [])) {
        const oldWs = prevMap[ws.id];
        newMap[ws.id] = {
            id: ws.id,
            idx: ws.idx !== undefined ? ws.idx : ws.id,
            index: ws.idx !== undefined ? ws.idx : ws.id,
            name: ws.name || "",
            output: ws.output || "",
            isActive: !!ws.is_active,
            is_active: !!ws.is_active,
            isFocused: !!ws.is_focused,
            is_focused: !!ws.is_focused,
            activeWindowId: ws.active_window_id || (oldWs ? oldWs.activeWindowId : 0),
            active_window_id: ws.active_window_id || (oldWs ? oldWs.activeWindowId : 0),
            windowCount: ws.window_count !== undefined ? ws.window_count : (oldWs ? oldWs.windowCount : 0)
        };
    }
    const sorted = Object.values(newMap).sort((a, b) => a.idx - b.idx);
    const focused = sorted.find(w => w.isFocused) || null;
    return {
        workspacesMap: newMap,
        sorted: sorted,
        currentOutput: focused ? (focused.output || "") : null
    };
}
