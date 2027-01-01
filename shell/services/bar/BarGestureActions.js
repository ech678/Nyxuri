.pragma library

// 9-gesture, 4-layer action resolution ported from Noctalia v5:
// references/noctalia/src/shell/bar/widget_gesture.h
// references/noctalia/src/shell/bar/widget_action.h
// references/noctalia/src/shell/bar/widget_gesture_defaults.cpp
// SPDX-License-Identifier: MIT
//
// Resolution layers (last wins):
//   1. BUILTIN_GLOBAL_DEFAULTS (middle -> widget-settings)
//   2. TYPE_DEFAULTS[widgetId]
//   3. Bar-level axes.actions
//   4. Widget instance entry.overrides.actions
//
// Custom shell commands MUST be pure argv arrays: { exec: ["prog", "arg1", ...] }.
// Shell strings and "sh -c" are intentionally rejected.

var GESTURES = [
    "left",
    "right",
    "middle",
    "back",
    "forward",
    "scroll_up",
    "scroll_down",
    "scroll_left",
    "scroll_right"
];

var BUILTIN_GLOBAL_DEFAULTS = {
    middle: "widget-settings"
};

var DEAD_ZONE_DEFAULTS = {
    right: "quicksettings"
};

var TYPE_DEFAULTS = {
    volume: {
        left: "quicksettings",
        right: "volume-mute",
        scroll_up: "volume-up",
        scroll_down: "volume-down"
    },
    microphone: {
        left: "quicksettings",
        right: "mic-mute",
        scroll_up: "mic-volume-up",
        scroll_down: "mic-volume-down"
    },
    brightness: {
        left: "quicksettings",
        scroll_up: "brightness-up",
        scroll_down: "brightness-down"
    },
    media: {
        right: "media-toggle",
        back: "media-prev",
        forward: "media-next",
        scroll_up: "media-next",
        scroll_down: "media-prev"
    },
    workspaces: {
        scroll_up: "workspace-prev",
        scroll_down: "workspace-next"
    },
    bluetooth: {
        left: "quicksettings",
        right: "bluetooth-toggle"
    },
    network: {
        left: "quicksettings",
        right: "network-toggle"
    },
    notificationHistory: {
        left: "dashboard",
        right: "dnd-toggle"
    },
    powerProfile: {
        left: "power-profile-next",
        right: "power-profile-prev",
        scroll_up: "power-profile-next",
        scroll_down: "power-profile-prev"
    },
    darkMode: {
        left: "theme-mode-toggle"
    },
    keepAwake: {
        left: "caffeine-toggle"
    },
    nightLight: {
        left: "nightlight-toggle"
    },
    keyboardLayout: {
        left: "keyboard-layout-cycle"
    },
    launcherButton: {
        left: "launcher"
    },
    powerButton: {
        left: "power-menu"
    },
    settingsButton: {
        left: "settings"
    },
    screenSnip: {
        left: "screenshot-region"
    },
    colorPicker: {
        left: "color-pick"
    },
    leftSidebarButton: {
        left: "dashboard"
    },
    rightSidebarButton: {
        left: "quicksettings"
    },
    cpuUsage: {
        left: "dashboard"
    },
    cpuTemp: {
        left: "dashboard"
    },
    memoryUsage: {
        left: "dashboard"
    },
    diskUsage: {
        left: "dashboard"
    },
    swapUsage: {
        left: "dashboard"
    }
};

var ACTION_IDS = [
    "none",
    "widget-settings",
    "dashboard",
    "quicksettings",
    "launcher",
    "settings",
    "overview",
    "power-menu",
    "lock",
    "clipboard",
    "volume-up",
    "volume-down",
    "volume-mute",
    "mic-volume-up",
    "mic-volume-down",
    "mic-mute",
    "brightness-up",
    "brightness-down",
    "media-toggle",
    "media-next",
    "media-prev",
    "workspace-prev",
    "workspace-next",
    "workspace-content-prev",
    "workspace-content-next",
    "dnd-toggle",
    "bluetooth-toggle",
    "network-toggle",
    "caffeine-toggle",
    "nightlight-toggle",
    "theme-mode-toggle",
    "power-profile-next",
    "power-profile-prev",
    "keyboard-layout-cycle",
    "screenshot-region",
    "color-pick"
];

var ACTION_CATEGORIES = [
    {
        id: "general",
        actions: ["none", "widget-settings"]
    },
    {
        id: "surfaces",
        actions: ["dashboard", "quicksettings", "launcher", "settings", "overview", "clipboard", "power-menu", "lock"]
    },
    {
        id: "audio_display",
        actions: ["volume-up", "volume-down", "volume-mute", "mic-volume-up", "mic-volume-down", "mic-mute", "brightness-up", "brightness-down", "nightlight-toggle"]
    },
    {
        id: "media_workspaces",
        actions: ["media-toggle", "media-next", "media-prev", "workspace-prev", "workspace-next", "workspace-content-prev", "workspace-content-next"]
    },
    {
        id: "system",
        actions: ["dnd-toggle", "bluetooth-toggle", "network-toggle", "caffeine-toggle", "theme-mode-toggle", "power-profile-next", "power-profile-prev", "keyboard-layout-cycle", "screenshot-region", "color-pick"]
    }
];

function isValidGesture(gesture) {
    return typeof gesture === "string" && GESTURES.indexOf(gesture) !== -1;
}

function isExecSpec(spec) {
    if (!spec || typeof spec !== "object" || Array.isArray(spec))
        return false;
    const argv = spec.exec;
    return Array.isArray(argv) && argv.length > 0 && argv.every(part => typeof part === "string" && part.length > 0);
}

// Validates a gesture action value: either a known action id string or { exec: [non-empty strings] }.
// Returns null for invalid values (including raw shell command strings).
function normalizeActionSpec(raw) {
    if (typeof raw === "string") {
        const trimmed = raw.trim();
        if (ACTION_IDS.indexOf(trimmed) !== -1)
            return trimmed;
        return null;
    }
    if (isExecSpec(raw)) {
        const copy = [];
        for (let i = 0; i < raw.exec.length; i += 1)
            copy.push(String(raw.exec[i]));
        return { exec: copy };
    }
    return null;
}

function normalizeActionMap(raw) {
    const out = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return out;
    const keys = Object.keys(raw);
    for (let i = 0; i < keys.length; i += 1) {
        const g = keys[i];
        if (!isValidGesture(g))
            continue;
        const spec = normalizeActionSpec(raw[g]);
        if (spec !== null)
            out[g] = spec;
    }
    return out;
}

function sameActionSpec(a, b) {
    if (a === b)
        return true;
    if (typeof a === "string" || typeof b === "string")
        return false;
    if (!a || !b)
        return false;
    return JSON.stringify(a) === JSON.stringify(b);
}

// Returns the inherited default action for a widget gesture (layers 1..3),
// excluding widget instance override (layer 4). Used by settings UI placeholders.
function inheritedActionFor(widgetId, gesture, barActions) {
    if (!isValidGesture(gesture))
        return "none";
    let resolved = BUILTIN_GLOBAL_DEFAULTS[gesture] || "none";
    const typeMap = TYPE_DEFAULTS[String(widgetId || "")];
    if (typeMap && typeMap[gesture] !== undefined)
        resolved = typeMap[gesture];
    if (barActions && typeof barActions === "object" && barActions[gesture] !== undefined) {
        const spec = normalizeActionSpec(barActions[gesture]);
        if (spec !== null)
            resolved = spec;
    }
    return resolved;
}

// 4-layer last-wins resolution. Gestures listed in `reservedGestures` are omitted.
function resolveBindings(widgetId, barActions, widgetActions, reservedGestures) {
    const reserved = Array.isArray(reservedGestures) ? reservedGestures : [];
    const out = {};
    const typeMap = TYPE_DEFAULTS[String(widgetId || "")] || null;
    const applyLayer = layer => {
        if (!layer || typeof layer !== "object" || Array.isArray(layer))
            return;
        const keys = Object.keys(layer);
        for (let i = 0; i < keys.length; i += 1) {
            const g = keys[i];
            if (!isValidGesture(g) || reserved.indexOf(g) !== -1)
                continue;
            const spec = normalizeActionSpec(layer[g]);
            if (spec === null)
                continue;
            if (spec === "none")
                delete out[g];
            else
                out[g] = spec;
        }
    };
    applyLayer(BUILTIN_GLOBAL_DEFAULTS);
    applyLayer(typeMap);
    applyLayer(barActions);
    applyLayer(widgetActions);
    return out;
}

function resolveDeadZoneBindings(deadZoneActions) {
    const out = {};
    const applyLayer = layer => {
        if (!layer || typeof layer !== "object" || Array.isArray(layer))
            return;
        const keys = Object.keys(layer);
        for (let i = 0; i < keys.length; i += 1) {
            const g = keys[i];
            if (!isValidGesture(g))
                continue;
            const spec = normalizeActionSpec(layer[g]);
            if (spec === null)
                continue;
            if (spec === "none")
                delete out[g];
            else
                out[g] = spec;
        }
    };
    applyLayer(DEAD_ZONE_DEFAULTS);
    applyLayer(deadZoneActions);
    return out;
}

function isScrollGesture(gesture) {
    return gesture === "scroll_up" || gesture === "scroll_down" || gesture === "scroll_left" || gesture === "scroll_right";
}

function actionCycles(spec) {
    if (typeof spec !== "string")
        return false;
    return spec === "workspace-prev"
        || spec === "workspace-next"
        || spec === "workspace-content-prev"
        || spec === "workspace-content-next"
        || spec === "media-next"
        || spec === "media-prev"
        || spec === "power-profile-next"
        || spec === "power-profile-prev"
        || spec === "keyboard-layout-cycle";
}

function scrollRepeatsEveryStep(mode, spec) {
    if (mode === "steps")
        return true;
    if (mode === "gesture")
        return false;
    return !actionCycles(spec);
}
