.pragma library

function projectWorkspacesChanged(prevMap, workspaces) {
    const newWorkspaces = {};
    const list = workspaces || [];
    for (let i = 0; i < list.length; i++) {
        const ws = list[i];
        const oldWs = prevMap[ws.id];
        const updatedWs = Object.assign({}, ws);
        updatedWs.index = ws.idx;
        updatedWs.isActive = !!ws.is_active;
        updatedWs.isFocused = !!ws.is_focused;
        updatedWs.activeWindowId = ws.active_window_id || (oldWs ? oldWs.activeWindowId : 0);
        newWorkspaces[ws.id] = updatedWs;
    }
    const sorted = Object.values(newWorkspaces).sort((a, b) => a.idx - b.idx);
    const focused = sorted.find(w => w.isFocused || w.is_focused) || null;
    return {
        workspacesMap: newWorkspaces,
        sorted: sorted,
        currentOutput: focused ? (focused.output || "") : null
    };
}

function projectWorkspaceActivated(prevMap, data) {
    const ws = prevMap[data.id];
    if (!ws)
        return null;
    const output = ws.output;
    const updatedWorkspaces = {};
    let hasChanges = false;
    for (const id in prevMap) {
        const workspace = prevMap[id];
        const gotActivated = workspace.id === data.id;
        const needsUpdate = (workspace.output === output) || data.focused;
        if (!needsUpdate) {
            updatedWorkspaces[id] = workspace;
            continue;
        }
        const updatedWs = Object.assign({}, workspace);
        if (workspace.output === output) {
            updatedWs.is_active = gotActivated;
            updatedWs.isActive = gotActivated;
        }
        if (data.focused) {
            updatedWs.is_focused = gotActivated;
            updatedWs.isFocused = gotActivated;
        }
        updatedWorkspaces[id] = updatedWs;
        hasChanges = true;
    }
    if (!hasChanges)
        return null;
    const sorted = Object.values(updatedWorkspaces).sort((a, b) => a.idx - b.idx);
    const focused = sorted.find(w => w.isFocused || w.is_focused) || null;
    return {
        workspacesMap: updatedWorkspaces,
        sorted: sorted,
        currentOutput: focused ? (focused.output || "") : null
    };
}

function projectWindowOpenedOrChanged(currentList, window) {
    const existingIndex = currentList.findIndex(w => w.id === window.id);
    if (existingIndex >= 0) {
        const next = currentList.slice();
        next[existingIndex] = window;
        return next;
    }
    return currentList.concat([window]);
}

function projectWindowLayoutsChanged(currentList, changes) {
    if (!changes)
        return null;
    const updatedWindows = currentList.slice();
    let hasChanges = false;
    for (let i = 0; i < changes.length; i++) {
        const change = changes[i];
        const windowId = change[0];
        const layoutData = change[1];
        const windowIndex = updatedWindows.findIndex(w => w.id === windowId);
        if (windowIndex < 0)
            continue;
        const updatedWindow = Object.assign({}, updatedWindows[windowIndex]);
        updatedWindow.layout = layoutData;
        const pos = layoutData && layoutData.pos_in_scrolling_layout;
        if (Array.isArray(pos)) {
            updatedWindow.layoutColumn = pos[0];
            updatedWindow.layoutRow = pos[1];
            updatedWindow.hasLayoutPosition = true;
        }
        updatedWindows[windowIndex] = updatedWindow;
        hasChanges = true;
    }
    return hasChanges ? updatedWindows : null;
}
