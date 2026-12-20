.pragma library

function _text(value) {
    return value === null || value === undefined ? "" : String(value);
}

function _trigger(value) {
    return typeof value === "string" && value.length > 0 ? value : null;
}

function _shortcut(raw) {
    const s = raw && typeof raw === "object" ? raw : {};
    return {
        id: _text(s.id),
        description: _text(s.description),
        trigger: _trigger(s.trigger),
        candidate: _trigger(s.candidate),
        source: _text(s.source),
        conflict: _text(s.conflict),
        session: s.session === null || s.session === undefined ? null : Number(s.session),
        pending: !!s.pending
    };
}

function parseGlobalShortcuts(list) {
    if (!Array.isArray(list))
        return [];
    return list
        .filter(raw => raw && typeof raw === "object")
        .map(raw => ({
            application: _text(raw.application),
            live: !!raw.live,
            shortcuts: Array.isArray(raw.shortcuts)
                ? raw.shortcuts.filter(s => s && typeof s === "object").map(_shortcut)
                : []
        }));
}

function parseInputCapturePermissions(list) {
    if (!Array.isArray(list))
        return [];
    return list
        .filter(raw => raw && typeof raw === "object")
        .map(raw => {
            const capabilities = Number(raw.capabilities);
            const persistMode = Number(raw.persist_mode ?? raw.persistMode);
            return {
                id: _text(raw.id),
                application: _text(raw.application),
                capabilities: Number.isFinite(capabilities) ? capabilities : 0,
                persistMode: Number.isFinite(persistMode) ? persistMode : 0
            };
        })
        .filter(permission => permission.id.length > 0);
}

function inputCaptureCapabilityKeys(mask) {
    const value = Number(mask) || 0;
    const keys = [];
    if ((value & 1) !== 0)
        keys.push("keyboard");
    if ((value & 2) !== 0)
        keys.push("pointer");
    return keys;
}

function inputCapturePersistModeKey(mode) {
    const value = Number(mode);
    if (value === 1)
        return "application";
    if (value === 2)
        return "remembered";
    return "unknown";
}
