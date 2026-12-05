.pragma library

function defaults() {
    return {
        position: "bottom",
        style: "float",
        revealMode: "hover",
        iconSize: 40,
        dockHeight: 68,
        showBackground: true,
        blurEnabled: true,
        edgeMargin: 8,
        enableDragReorder: true,
        smartIndicator: true,
        showAllWindowDots: true,
        showOnOverview: true,
        revealDelayMs: 80
    };
}

function desktopId(value) {
    const id = String(value || "").trim();
    return id.endsWith(".desktop") ? id.slice(0, -8) : id;
}

function validDesktopId(value) {
    return typeof value === "string" && value.trim() === value && value.length > 0
            && desktopId(value).length > 0 && value.length <= 512 && !/[\u0000-\u001f/\\]/.test(value);
}

function option(name, value) {
    const standard = defaults();
    if (!Object.prototype.hasOwnProperty.call(standard, name)) return undefined;
    if (typeof standard[name] === "boolean") return typeof value === "boolean" ? value : undefined;
    if (name === "position") return ["bottom", "top", "left", "right"].indexOf(value) >= 0 ? value : undefined;
    if (name === "style") {
        if (value === "macos") return "float";
        return ["float", "panel", "pill"].indexOf(value) >= 0 ? value : undefined;
    }
    if (name === "revealMode") return ["hover", "desktop", "pinned"].indexOf(value) >= 0 ? value : undefined;
    if (typeof value !== "number" || !isFinite(value)) return undefined;
    if (name === "iconSize") return Math.round(Math.max(28, Math.min(64, value)));
    if (name === "dockHeight") return Math.round(Math.max(48, Math.min(100, value)));
    if (name === "edgeMargin") return Math.round(Math.max(0, Math.min(32, value)));
    if (name === "revealDelayMs") return Math.round(Math.max(0, Math.min(600, value)));
    return undefined;
}

function decodeConfig(text) {
    try {
        const value = typeof text === "string" ? JSON.parse(text) : text;
        if (!value || value.schemaVersion !== 1 || !Array.isArray(value.pinned)
                || value.pinned.length > 128 || !value.options || typeof value.options !== "object"
                || Array.isArray(value.options)) return null;
        const options = defaults();
        const rawOptions = value.options;

        // Legacy option mappings when new keys are absent.
        if (rawOptions.revealMode === undefined && typeof rawOptions.autoHide === "boolean") {
            options.revealMode = rawOptions.autoHide ? "hover" : "pinned";
        }
        if (rawOptions.style === undefined && typeof rawOptions.surfaceStyle === "string") {
            options.style = rawOptions.surfaceStyle === "notch" ? "panel" : "float";
        }

        for (const name of Object.keys(rawOptions)) {
            if (!Object.prototype.hasOwnProperty.call(options, name)) continue;
            const normalized = option(name, rawOptions[name]);
            if (normalized === undefined) return null;
            options[name] = normalized;
        }

        const pinned = [];
        const keys = new Set();
        for (const entry of value.pinned) {
            if (!entry || typeof entry !== "object") return null;
            // Silently drop retired file/folder/spacer entries on upgrade.
            if (entry.kind !== "app") continue;
            if (!validDesktopId(entry.desktopId)) return null;
            const normalized = { kind: "app", desktopId: desktopId(entry.desktopId) };
            const key = pinnedKey(normalized);
            if (keys.has(key)) continue;
            keys.add(key);
            pinned.push(normalized);
        }
        return { schemaVersion: 1, options: options, pinned: pinned };
    } catch (error) {
        return null;
    }
}

function pinnedKey(entry) {
    return "app:" + desktopId(entry.desktopId);
}

function applicationForWindow(window, applications) {
    if (window.title === "nyxuri-settings" || window.title === "nyxuri-control-center") {
        return applications.find(application => application.id === "org.nyxuri.Settings") || null;
    }
    const rawId = String(window.appId || window.app_id || "");
    const identity = desktopId(rawId);
    if (!identity || identity === "unknown") return null;
    const exact = applications.find(application => desktopId(application.id) === identity);
    if (exact) return exact;
    const byClass = applications.filter(application => String(application.startupClass || "") === rawId);
    if (byClass.length === 1) return byClass[0];
    const folded = identity.toLowerCase();
    const fallback = applications.filter(application => desktopId(application.id).toLowerCase() === folded
            || String(application.startupClass || "").toLowerCase() === folded);
    return fallback.length === 1 ? fallback[0] : null;
}

function windowKey(window, application) {
    if (application) return "app:" + desktopId(application.id);
    const identity = String(window.appId || window.app_id || "");
    return identity && identity !== "unknown" ? "window-app:" + identity.toLowerCase() : "window:" + window.id;
}

function groupWindows(windows, applications, focusOrder) {
    const groups = Object.create(null);
    for (const window of windows) {
        const application = applicationForWindow(window, applications);
        const key = windowKey(window, application);
        if (!groups[key]) groups[key] = { application: application, windows: [] };
        groups[key].windows.push(window);
    }
    for (const key of Object.keys(groups)) {
        groups[key].windows.sort((left, right) => {
            if (!!left.isFocused !== !!right.isFocused) return left.isFocused ? -1 : 1;
            const delta = Number(focusOrder[right.id] || 0) - Number(focusOrder[left.id] || 0);
            return delta || Number(left.id) - Number(right.id);
        });
    }
    return groups;
}

function pendingLaunches(pending, groups, now) {
    const result = Object.create(null);
    for (const key of Object.keys(pending)) {
        const launch = pending[key];
        const windows = groups[key] ? groups[key].windows : [];
        if (launch.deadline > now && !windows.some(window => launch.windowIds.indexOf(String(window.id)) < 0))
            result[key] = launch;
    }
    return result;
}

function movePinned(pinned, fromKey, toKey) {
    const fromIndex = pinned.findIndex(entry => pinnedKey(entry) === fromKey);
    const toIndex = pinned.findIndex(entry => pinnedKey(entry) === toKey);
    if (fromIndex < 0 || toIndex < 0 || fromIndex === toIndex) return null;
    const next = pinned.slice();
    const moved = next.splice(fromIndex, 1)[0];
    next.splice(toIndex, 0, moved);
    return next;
}

function itemsEqual(oldItems, newItems) {
    if (oldItems.length !== newItems.length) return false;
    for (let i = 0; i < oldItems.length; i++) {
        const o = oldItems[i];
        const n = newItems[i];
        if (o.key !== n.key || o.pinned !== n.pinned || o.isSeparator !== n.isSeparator
                || o.desktopId !== n.desktopId || o.name !== n.name || o.icon !== n.icon) {
            return false;
        }
    }
    return true;
}
