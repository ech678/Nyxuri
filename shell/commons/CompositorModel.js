.pragma library

// Shared pure-JS window/workspace/output normalization & query helpers used by
// compositor drivers (Niri / Umbriel) so projection logic is defined once.

function enrichWindow(rawWindow, lookupApp) {
    if (!rawWindow)
        return null;
    const appId = rawWindow.app_id || rawWindow.appId || "";
    const resolved = lookupApp ? lookupApp(appId, rawWindow.title || "") : null;
    const icon = resolved && resolved.iconPath ? resolved.iconPath : "";
    const appName = resolved && resolved.appName ? resolved.appName : (appId || rawWindow.title || "");
    const pos = rawWindow.layout && rawWindow.layout.pos_in_scrolling_layout;
    const col = (Array.isArray(pos) && pos.length >= 1) ? pos[0] : 999999;
    const row = (Array.isArray(pos) && pos.length >= 2) ? pos[1] : 999999;

    return {
        id: rawWindow.id,
        title: rawWindow.title || "",
        appId: appId,
        app_id: appId,
        appName: appName,
        iconPath: icon,
        workspaceId: rawWindow.workspace_id,
        workspace_id: rawWindow.workspace_id,
        isFocused: !!rawWindow.is_focused,
        is_focused: !!rawWindow.is_focused,
        isFullscreen: !!rawWindow.is_fullscreen,
        is_fullscreen: !!rawWindow.is_fullscreen,
        isFloating: !!rawWindow.is_floating,
        is_floating: !!rawWindow.is_floating,
        isMinimized: !!rawWindow.is_minimized,
        is_minimized: !!rawWindow.is_minimized,
        layout: rawWindow.layout || {},
        layoutColumn: col,
        layoutRow: row,
        hasLayoutPosition: Array.isArray(pos) && pos.length >= 2
    };
}

function normalizeWindowFocus(windowList, latestFocusedWindowId) {
    if (!Array.isArray(windowList) || latestFocusedWindowId === undefined)
        return windowList;
    let changed = false;
    const normalized = windowList.map(window => {
        const shouldBeFocused = latestFocusedWindowId !== null && window.id === latestFocusedWindowId;
        if (window.isFocused === shouldBeFocused)
            return window;
        changed = true;
        const copy = Object.assign({}, window);
        copy.isFocused = shouldBeFocused;
        copy.is_focused = shouldBeFocused;
        return copy;
    });
    return changed ? normalized : windowList;
}

function sortWindowsByLayout(windowList, workspacesMap, outputs) {
    const wsMap = workspacesMap || {};
    const outMap = outputs || {};
    const enriched = (windowList || []).map(w => {
        const ws = wsMap[w.workspace_id];
        if (!ws) {
            return {
                window: w,
                outputX: 999999,
                outputY: 999999,
                wsIdx: 999999,
                col: 999999,
                row: 999999
            };
        }
        const outputInfo = outMap[ws.output];
        const outputX = (outputInfo && outputInfo.logical) ? outputInfo.logical.x : 999999;
        const outputY = (outputInfo && outputInfo.logical) ? outputInfo.logical.y : 999999;
        const pos = w.layout && w.layout.pos_in_scrolling_layout;
        const col = (pos && pos.length >= 2) ? pos[0] : 999999;
        const row = (pos && pos.length >= 2) ? pos[1] : 999999;
        return {
            window: w,
            outputX: outputX,
            outputY: outputY,
            wsIdx: ws.idx !== undefined ? ws.idx : 999999,
            col: col,
            row: row
        };
    });

    enriched.sort((a, b) => {
        if (a.outputX !== b.outputX)
            return a.outputX - b.outputX;
        if (a.outputY !== b.outputY)
            return a.outputY - b.outputY;
        if (a.wsIdx !== b.wsIdx)
            return a.wsIdx - b.wsIdx;
        if (a.col !== b.col)
            return a.col - b.col;
        if (a.row !== b.row)
            return a.row - b.row;
        return Number(a.window.id) - Number(b.window.id);
    });
    return enriched.map(e => e.window);
}

function outputSnapshot(outputs) {
    const result = [];
    if (!outputs)
        return result;
    for (const name in outputs) {
        if (name === "count")
            continue;
        const out = outputs[name];
        if (!out || typeof out !== "object")
            continue;
        const logical = out.logical || {};
        const modes = out.modes || [];
        const curModeIdx = out.current_mode;
        let curModeStr = "";
        if (curModeIdx !== undefined && curModeIdx !== null && modes[curModeIdx]) {
            const m = modes[curModeIdx];
            curModeStr = m.width + "x" + m.height + "@" + (Number(m.refresh_rate || 0) / 1000).toFixed(3);
        }
        result.push({
            name: name,
            make: out.make || "Unknown",
            model: out.model || "Unknown",
            serial: out.serial || "Unknown",
            logicalX: logical.x !== undefined ? logical.x : 0,
            logicalY: logical.y !== undefined ? logical.y : 0,
            logicalWidth: logical.width !== undefined ? logical.width : 0,
            logicalHeight: logical.height !== undefined ? logical.height : 0,
            scale: logical.scale !== undefined ? logical.scale : 1.0,
            transform: logical.transform || "normal",
            currentMode: curModeStr,
            modes: modes.map(m => ({
                width: m.width,
                height: m.height,
                refreshMilliHz: m.refresh_rate,
                preferred: !!m.is_preferred
            })),
            enabled: !!out.logical,
            vrrSupported: !!out.vrr_supported,
            vrrEnabled: !!out.vrr_enabled
        });
    }
    return result;
}

function windowById(list, id) {
    const numId = Number(id);
    return (list || []).find(w => Number(w.id) === numId) || null;
}

function workspacesForOutput(workspacesMap, outputName) {
    const all = Object.values(workspacesMap || {}).sort((a, b) => a.idx - b.idx);
    if (!outputName)
        return all;
    return all.filter(w => w.output === outputName);
}

function activeWorkspaceForOutput(workspacesMap, outputName) {
    return Object.values(workspacesMap || {}).find(w => w.output === outputName && (w.isActive || w.is_active)) || null;
}

function windowsForWorkspace(windows, wsId) {
    const numId = Number(wsId);
    return (windows || []).filter(w => Number(w.workspaceId || w.workspace_id) === numId);
}

function fullscreenToplevelOnScreen(windows, workspacesMap, outputName) {
    const name = String(outputName || "");
    if (!name || !Array.isArray(windows))
        return false;
    const ids = {};
    for (const ws of Object.values(workspacesMap || {})) {
        if (ws.output === name)
            ids[Number(ws.id)] = true;
    }
    return windows.some(w => w.isFullscreen && !w.isMinimized && ids[Number(w.workspaceId || w.workspace_id)]);
}

function searchWindows(windows, query) {
    if (!windows || windows.length === 0)
        return [];
    if (!query || String(query).trim() === "")
        return windows.slice();
    const q = String(query).toLowerCase().trim();
    return windows.filter(w => {
        return (w.title && w.title.toLowerCase().includes(q)) || (w.appName && w.appName.toLowerCase().includes(q)) || (w.appId && w.appId.toLowerCase().includes(q));
    });
}
