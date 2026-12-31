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
        isVisible: rawWindow.is_visible !== false && rawWindow.isVisible !== false,
        is_visible: rawWindow.is_visible !== false && rawWindow.isVisible !== false,
        contentType: rawWindow.content_type || rawWindow.contentType || "",
        content_type: rawWindow.content_type || rawWindow.contentType || "",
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
        if (ws.output === name && ws.isActive !== false && ws.is_active !== false)
            ids[Number(ws.id)] = true;
    }
    return windows.some(w => w.isFullscreen && !w.isMinimized && w.isVisible !== false && w.is_visible !== false && ids[Number(w.workspaceId || w.workspace_id)]);
}

const GAME_APP_IDS = new Set([
    "gamescope",
    "com.valvesoftware.steam.utility.gamescope",
    "cs2",
    "dota2",
    "factorio",
    "rimworldlinux",
    "deadcells",
    "celeste",
    "victoria3",
    "hoi4",
    "ck3",
    "stellaris",
    "eu4",
    "net-minecraft-client-main-main",
    "terraria.bin.x86_64",
    "stardewvalley.bin.x86_64",
    "hollow_knight.x86_64",
    "org.duckstation.duckstation",
    "org.ppsspp.ppsspp",
    "org.libretro.retroarch",
    "org.dolphinemu.dolphin-emu",
    "org.citra_emu.citra",
    "org.azahar_emu.azahar",
    "org.desmume.desmume",
    "net.pcsx2.pcsx2",
    "net.rpcs3.rpcs3",
    "net.shadps4.shadps4",
    "net.kuribo64.melonds",
    "io.github.simple64.simple64",
    "io.github.lime3ds.lime3ds",
    "io.github.ryubing.ryujinx",
    "io.github.streetpea.chiaki4deck",
    "duckstation-qt",
    "duckstation-nogui",
    "pcsx2",
    "pcsx2-qt",
    "rpcs3",
    "shadps4",
    "ppssppqt",
    "ppssppsdl",
    "ryujinx",
    "cemu",
    "dolphin-emu",
    "retroarch",
    "mame",
    "com.moonlight_stream.moonlight",
    "moonlight",
    "chiaki",
    "chiaki-ng",
    "com.parsecgaming.parsec",
    "parsecd",
]);

const GAME_APP_PREFIXES = ["steam_app_", "minecraft"];

function isGameWindow(window) {
    if (!window)
        return false;
    const contentType = String(window.contentType || window.content_type || "").toLowerCase();
    if (contentType === "game")
        return true;
    const appId = String(window.appId || window.app_id || "").toLowerCase();
    if (!appId)
        return false;
    if (GAME_APP_IDS.has(appId) || appId === "wine" || appId.endsWith(".exe"))
        return true;
    return GAME_APP_PREFIXES.some(prefix => appId.startsWith(prefix));
}

function anyFullscreen(windows) {
    return Array.isArray(windows) && windows.some(w => w && w.isFullscreen && !w.isMinimized && w.isVisible !== false && w.is_visible !== false);
}

function anyGameFullscreen(windows) {
    return Array.isArray(windows) && windows.some(w => w && w.isFullscreen && !w.isMinimized && w.isVisible !== false && w.is_visible !== false && isGameWindow(w));
}

function fullscreenOutputs(windows, workspaceList) {
    const result = {};
    const outputByWorkspace = {};
    for (const ws of (workspaceList || [])) {
        if (ws && ws.isActive !== false && ws.is_active !== false)
            outputByWorkspace[Number(ws.id)] = ws.output;
    }
    for (const w of (windows || [])) {
        if (!w || !w.isFullscreen || w.isMinimized || w.isVisible === false || w.is_visible === false)
            continue;
        const output = outputByWorkspace[Number(w.workspaceId || w.workspace_id)];
        if (output)
            result[output] = true;
    }
    return result;
}

function gameOutputs(windows, workspaceList) {
    const result = {};
    const outputByWorkspace = {};
    for (const ws of (workspaceList || [])) {
        if (ws && ws.isActive !== false && ws.is_active !== false)
            outputByWorkspace[Number(ws.id)] = ws.output;
    }
    for (const w of (windows || [])) {
        if (!w || !w.isFullscreen || w.isMinimized || w.isVisible === false || w.is_visible === false || !isGameWindow(w))
            continue;
        const output = outputByWorkspace[Number(w.workspaceId || w.workspace_id)];
        if (output)
            result[output] = true;
    }
    return result;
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
