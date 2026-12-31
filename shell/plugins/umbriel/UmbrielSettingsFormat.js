.pragma library

function stateLabel(state, tr) {
    if (state === "ready")
        return tr("Ready");
    if (state === "loading")
        return tr("Checking…");
    if (state === "unsupported")
        return tr("Unsupported");
    return tr("Needs setup");
}

function applicationName(application, tr) {
    const name = String(application || "");
    return name.length > 0 ? name : tr("Unidentified application");
}

function globalShortcutSubtext(application, tr) {
    const parts = [application.live ? tr("Live") : tr("Remembered")];
    const shortcuts = Array.isArray(application.shortcuts) ? application.shortcuts : [];
    for (let i = 0; i < shortcuts.length; i++) {
        const shortcut = shortcuts[i];
        const label = shortcut.description || shortcut.id || tr("Unassigned");
        let line = label + " · " + (shortcut.trigger || tr("Unassigned"));
        if (shortcut.pending)
            line += " · " + tr("Pending approval");
        parts.push(line);
    }
    return parts.join(" · ");
}

function capabilityText(keys, tr) {
    const names = keys.map(key => key === "keyboard" ? tr("Keyboard") : key === "pointer" ? tr("Pointer") : tr("Unknown"));
    return names.length > 0 ? names.join(" + ") : tr("Unknown");
}

function persistText(key, tr) {
    if (key === "remembered")
        return tr("Remembered");
    if (key === "application")
        return tr("While the application runs");
    return tr("Unknown");
}
