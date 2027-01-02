.pragma library

function startSystemMove(win) {
    if (!win)
        return false;
    if (typeof win.startSystemMove === "function")
        return Boolean(win.startSystemMove());
    if (win._backingWindow && typeof win._backingWindow.startSystemMove === "function")
        return Boolean(win._backingWindow.startSystemMove());
    return false;
}

function syncTransientParent(win, parentModal) {
    if (!win)
        return false;
    if ("parentWindow" in win) {
        win.parentWindow = parentModal || null;
        return true;
    }
    const backing = win._backingWindow || null;
    if (!backing || !("transientParent" in backing))
        return false;
    const parentBacking = parentModal ? (parentModal._backingWindow || parentModal) : null;
    try {
        backing.transientParent = parentBacking;
        return true;
    } catch (e) {
        return false;
    }
}
