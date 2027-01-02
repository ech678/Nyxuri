.pragma library

.import "../../commons/lib/SidebarPolicy.js" as SidebarPolicy
.import "../../commons/i18n/Languages.js" as Languages

// Canonical declarative schema for all Nyxuri Shell configuration domains.
// Built-in defaults reflect the curated Nyxuri baseline (no machine-local paths
// or ephemeral session state; dynamic XDG defaults resolve via `ctx`).

var FILL_MODES = ["Stretch", "Fit", "Fill", "Tile", "TileVertically", "TileHorizontally", "Pad"];
var DESKTOP_FILL_MODES = FILL_MODES.concat(["panorama"]);
var TRANSITION_TYPES = ["random", "none", "fade", "wipe", "disc", "stripes", "iris bloom", "pixelate", "portal"];
var BASE_TRANSITIONS = ["fade", "wipe", "disc", "stripes", "iris bloom", "pixelate", "portal"];
var EASING_MODES = ["linear", "quad", "cubic", "quart", "quint", "sine", "expo", "circ", "customBezier"];
var MATUGEN_SCHEMES = [
    "scheme-tonal-spot", "scheme-vibrant", "scheme-content", "scheme-expressive",
    "scheme-fidelity", "scheme-fruit-salad", "scheme-monochrome", "scheme-neutral", "scheme-rainbow"
];
var HOT_CORNER_ACTIONS = ["disabled", "overview", "spread"].concat(SidebarPolicy.configTargets());

var HORIZONTAL_CLOCK_AXIS_BOUNDS = {
    wght: [1, 1000, 900],
    wdth: [25, 151, 85],
    opsz: [6, 144, 18],
    GRAD: [0, 100, 0],
    ROND: [0, 100, 25],
    slnt: [-10, 0, 0]
};

var HORIZONTAL_CLOCK_DIGIT_DEFAULTS = {
    separator: { x: 0, y: 0, rotation: 0, colorRole: "primary", customColor: "" },
    h0: { x: 0, y: -2, rotation: -3, colorRole: "inversePrimary", customColor: "" },
    h1: { x: 0, y: 1, rotation: 3, colorRole: "primary", customColor: "" },
    m0: { x: 0, y: -1, rotation: -2, colorRole: "inversePrimary", customColor: "" },
    m1: { x: 0, y: 1, rotation: 2, colorRole: "primary", customColor: "" },
    ap: { x: 1, y: -2, rotation: -2, colorRole: "inversePrimary", customColor: "" },
    periodM: { x: 1, y: 1, rotation: 2, colorRole: "primary", customColor: "" }
};

function isObj(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function normalizeStringMap(raw) {
    const out = {};
    if (!isObj(raw))
        return out;
    const keys = Object.keys(raw);
    for (let i = 0; i < keys.length; ++i)
        out[String(keys[i])] = String(raw[keys[i]] || "");
    return out;
}

function normalizeFillModeMap(raw, validValues) {
    const out = {};
    if (!isObj(raw))
        return out;
    const list = validValues || DESKTOP_FILL_MODES;
    const keys = Object.keys(raw);
    for (let i = 0; i < keys.length; ++i) {
        const k = String(keys[i]);
        const v = String(raw[k] || "");
        out[k] = list.indexOf(v) !== -1 ? v : "Fill";
    }
    return out;
}

function normalizeBezier(raw) {
    const fallback = [0.43, 1.19, 1, 0.4, 1, 1];
    if (!Array.isArray(raw) || raw.length < 4)
        return fallback;
    const src = raw.length === 4 ? [raw[0], raw[1], raw[2], raw[3], 1, 1] : raw;
    const out = [];
    for (let i = 0; i < 6; ++i) {
        const n = Number(src[i]);
        out.push(isFinite(n) ? n : fallback[i]);
    }
    return out;
}

function normalizeMatugenTemplates(raw) {
    const out = {};
    if (!isObj(raw))
        return out;
    const keys = Object.keys(raw);
    for (let i = 0; i < keys.length; ++i) {
        const id = keys[i];
        if (/^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*$/.test(id) && id !== "quickshell" && typeof raw[id] === "boolean")
            out[id] = raw[id];
    }
    return out;
}

function normalizeClockAxes(raw) {
    const out = {};
    const src = isObj(raw) ? raw : {};
    const keys = Object.keys(HORIZONTAL_CLOCK_AXIS_BOUNDS);
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const b = HORIZONTAL_CLOCK_AXIS_BOUNDS[k];
        const n = Number(src[k]);
        out[k] = isFinite(n) ? Math.max(b[0], Math.min(b[1], Math.round(n))) : b[2];
    }
    return out;
}

function normalizeClockDigits(raw) {
    const out = {};
    const src = isObj(raw) ? raw : {};
    const keys = Object.keys(HORIZONTAL_CLOCK_DIGIT_DEFAULTS);
    for (let i = 0; i < keys.length; ++i) {
        const id = keys[i];
        const def = HORIZONTAL_CLOCK_DIGIT_DEFAULTS[id];
        const entry = isObj(src[id]) ? src[id] : {};
        const clamp = (v, fb, lo, hi) => {
            const n = Number(v);
            return isFinite(n) ? Math.max(lo, Math.min(hi, Math.round(n))) : fb;
        };
        const hex = String(entry.customColor || "").trim().toLowerCase();
        const hexValid = /^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(hex);
        const role = String(entry.colorRole || "");
        const validRole = role === "primary" || role === "inversePrimary" || (role === "custom" && hexValid);
        out[id] = {
            x: clamp(entry.x, def.x, -8, 8),
            y: clamp(entry.y, def.y, -6, 6),
            rotation: clamp(entry.rotation, def.rotation, -12, 12),
            colorRole: validRole ? role : def.colorRole,
            customColor: hexValid ? hex : ""
        };
    }
    return out;
}

function normalizePath(raw, fallback) {
    let s = typeof raw === "string" ? raw.trim() : "";
    if (s.startsWith("file://")) {
        try {
            s = decodeURIComponent(s.substring(7));
        } catch (e) {
            s = s.substring(7);
        }
    }
    if (!s.startsWith("/"))
        return fallback;
    return s === "/" ? s : s.replace(/\/+$/, "");
}

function normalizeLanguage(raw, fallback) {
    const s = String(raw || "").trim();
    if (!s)
        return fallback || Languages.SOURCE_LANGUAGE;
    return Languages.normalizeLanguage(s);
}

function normalizeTimeHHMM(raw) {
    const s = String(raw || "");
    return /^([0-1][0-9]|2[0-3]):[0-5][0-9]$/.test(s) ? s : "06:00";
}

function normalizeSidebarSide(raw, fallback) {
    return SidebarPolicy.normalizeSide(raw, fallback);
}

function buildSidebarSection() {
    const section = {
        keepLoaded: { type: "bool", default: true }
    };
    SidebarPolicy.roles().forEach(function (entry) {
        section[entry.sideKey] = {
            type: "custom",
            default: entry.defaultSide,
            normalize: function (raw, fallback) {
                return SidebarPolicy.normalizeSide(raw, fallback);
            }
        };
    });
    section.width = { type: "int", min: 320, max: 640, default: 420 };
    section.framed = { type: "bool", default: true };
    section.dashboardWidth = { type: "int", min: 340, max: 560, default: 420 };
    section.quickSettingsWidth = { type: "int", min: 340, max: 560, default: 440 };
    section.quickSettingsHeightMode = { type: "enum", values: ["full", "auto"], default: "auto" };
    section.opacity = { type: "real", min: 0, max: 1, sentinel: -1, default: -1 };
    section.blurEnabled = { type: "bool", default: true };
    section.mediaCardCompact = { type: "bool", default: false };
    section.collapseEmptyNotifications = { type: "bool", default: false };
    return section;
}

var IDLE_PRESETS = ["lock", "screenOff", "suspend", "custom"];

function defaultIdleBehaviors() {
    return [
        { id: "lock", name: "Lock", preset: "lock", timeout: 300, enabled: true, command: [], resumeCommand: [] },
        { id: "screenOff", name: "Screen Off", preset: "screenOff", timeout: 360, enabled: true, command: [], resumeCommand: [] },
        { id: "lockAndSuspend", name: "Lock & Suspend", preset: "suspend", timeout: 900, enabled: true, command: [], resumeCommand: [] }
    ];
}

function normalizeArgv(raw) {
    if (Array.isArray(raw))
        return raw.map(part => String(part || "").trim()).filter(part => part.length > 0);
    if (typeof raw === "string") {
        const s = raw.trim();
        return s.length > 0 ? s.split(/\s+/).filter(part => part.length > 0) : [];
    }
    return [];
}

function normalizeIdleBehaviors(raw, fallback) {
    if (!Array.isArray(raw))
        return Array.isArray(fallback) ? fallback.slice() : defaultIdleBehaviors();
    const out = [];
    const seen = {};
    for (let i = 0; i < raw.length; ++i) {
        const item = raw[i];
        if (!isObj(item))
            continue;
        let id = String(item.id || "").trim();
        if (!id)
            id = "behavior-" + (i + 1);
        while (seen[id])
            id = id + "_" + (i + 1);
        seen[id] = true;
        const presetRaw = String(item.preset || "custom");
        const preset = IDLE_PRESETS.indexOf(presetRaw) !== -1 ? presetRaw : "custom";
        const defaultName = preset === "lock" ? "Lock" : preset === "screenOff" ? "Screen Off" : preset === "suspend" ? "Lock & Suspend" : "Custom";
        const name = String(item.name || "").trim() || defaultName;
        const t = Number(item.timeout);
        const timeout = isFinite(t) ? Math.max(0, Math.min(86400, Math.round(t))) : 300;
        const enabled = typeof item.enabled === "boolean" ? item.enabled : true;
        out.push({
            id: id,
            name: name,
            preset: preset,
            timeout: timeout,
            enabled: enabled,
            command: normalizeArgv(item.command),
            resumeCommand: normalizeArgv(item.resumeCommand)
        });
    }
    return out;
}

var SCHEMA = {
    wallpaper: {
        bannerSource: { type: "string", default: "" },
        folder: {
            type: "custom",
            default: function (ctx) { return ctx.defaultWallpaperFolder || ""; },
            normalize: function (raw, fb) { return (typeof raw === "string" && raw !== "") ? raw : fb; }
        },
        path: {
            type: "custom",
            default: "",
            normalize: function (raw, fb, ctx) {
                const s = typeof raw === "string" ? raw : "";
                return (ctx && ctx.currentWallpaper && s === ctx.currentWallpaper) ? "" : s;
            }
        },
        pathLight: { type: "string", default: "" },
        pathDark: { type: "string", default: "" },
        perMode: { type: "bool", default: false },
        perMonitor: { type: "bool", default: false },
        monitorWallpapers: { type: "custom", default: function () { return {}; }, normalize: function (r) { return normalizeStringMap(r); } },
        monitorFillModes: { type: "custom", default: function () { return {}; }, normalize: function (r) { return normalizeFillModeMap(r, DESKTOP_FILL_MODES); } },
        fillMode: { type: "enum", values: DESKTOP_FILL_MODES, default: "Fill" },
        desktopBackend: { type: "enum", values: ["quickshell"], default: "quickshell" },
        autoCycle: {
            enabled: { type: "bool", default: false },
            mode: { type: "enum", values: ["interval", "time"], default: "interval" },
            interval: { type: "int", min: 5, max: 1440, default: 300 },
            time: { type: "custom", default: "06:00", normalize: function (r) { return normalizeTimeHHMM(r); } }
        },
        transition: {
            type: { type: "enum", values: TRANSITION_TYPES, default: "fade" },
            included: { type: "stringList", allowed: BASE_TRANSITIONS, unique: true, fallbackIfEmpty: true, default: function () { return BASE_TRANSITIONS.slice(); } },
            durationMs: { type: "int", min: 150, max: 5000, default: 1000 },
            easingMode: { type: "enum", values: EASING_MODES, default: "sine" },
            bezierCurve: { type: "custom", default: function () { return [0.43, 1.19, 1, 0.4, 1, 1]; }, normalize: function (r) { return normalizeBezier(r); } }
        },
        overview: {
            enabled: { type: "bool", default: false },
            useDesktopWallpaper: { type: "bool", default: true },
            path: { type: "string", default: "" },
            fillMode: { type: "enum", values: FILL_MODES, default: "Fill" },
            perMonitor: { type: "bool", default: false },
            monitorWallpapers: { type: "custom", default: function () { return {}; }, normalize: function (r) { return normalizeStringMap(r); } },
            monitorFillModes: { type: "custom", default: function () { return {}; }, normalize: function (r) { return normalizeFillModeMap(r, FILL_MODES); } },
            transitionType: { type: "enum", values: TRANSITION_TYPES, default: "fade" },
            blurRadius: { type: "real", min: 0, max: 100, default: 0 },
            dim: { type: "real", min: 0, max: 1, default: 0 },
            saturation: { type: "real", min: 0, max: 2, default: 1 },
            contrast: { type: "real", min: 0.5, max: 2, default: 1 }
        },
        parallax: {
            verticalEnabled: { type: "bool", default: false },
            followWorkspaces: { type: "bool", default: true },
            followSidebars: { type: "bool", default: false },
            followTiledColumns: { type: "bool", default: false },
            preferredScale: { type: "real", min: 1, max: 1.35, default: 1.1 },
            tiledColumnSpan: { type: "int", min: 2, max: 12, default: 6 }
        }
    },

    theme: {
        matugenScheme: { type: "enum", values: MATUGEN_SCHEMES, default: "scheme-content" },
        matugenTemplates: { type: "custom", default: function () { return {}; }, normalize: function (r) { return normalizeMatugenTemplates(r); } },
        mode: { type: "enum", values: ["dark", "light"], default: "dark" },
        shellMode: { type: "enum", values: ["follow", "dark", "light"], default: "follow" },
        pureBlackDark: { type: "bool", default: false },
        terminalColors: { type: "enum", values: ["harmonized", "standard"], default: "harmonized" },
        lockScreenStyle: { type: "enum", values: ["default", "caelestia"], default: "default" },
        settingsPanelStyle: { type: "enum", values: ["default"], default: "default" },
        lyricSource: { type: "enum", values: ["kugou", "lrclib"], default: "kugou" },
        lyricOffsetMs: { type: "int", min: -5000, max: 5000, default: 0 },
        lyricFontSize: { type: "int", min: 16, max: 40, default: 26 },
        lyricAlbumArtTint: { type: "bool", default: false },
        lyricShowTranslation: { type: "bool", default: true },
        lyricSecondaryMode: { type: "enum", values: ["auto", "translation", "romaji"], default: "auto" },
        islandShowLyrics: { type: "bool", default: true },
        lyricMediaFaceEnabled: { type: "bool", default: false },
        cursorTheme: { type: "string", default: "", trim: true, maxLength: 256, noControl: true },
        cursorSize: { type: "int", min: 12, max: 128, default: 24 },
        cursorHideWhenTyping: { type: "bool", default: false },
        cursorHideAfterInactiveMs: { type: "int", min: 0, max: 5000, default: 0 },
        iconTheme: { type: "string", default: "" },
        fonts: {
            ui: { type: "string", default: "Noto Sans", trim: true },
            mono: { type: "string", default: "JetBrainsMono Nerd Font", trim: true },
            numeric: { type: "string", default: "JetBrainsMono Nerd Font", trim: true },
            expressive: { type: "string", default: "Google Sans Flex", trim: true },
            renderType: { type: "enum", values: ["native", "curve", "qt"], default: "native" },
            hinting: { type: "enum", values: ["default", "vertical", "none"], default: "default" },
            uiWeight: { type: "enum", values: ["regular", "medium"], default: "regular" }
        }
    },

    effects: {
        shellMaterialMode: { type: "enum", values: ["solid", "frost", "glass"], default: "frost" },
        shellBackgroundOpacity: { type: "real", min: 0, max: 1, sentinel: -1, default: -1 },
        shellContentTransparency: { type: "real", min: 0, max: 0.95, default: 0.9 },
        shellCornerRadiusScale: { type: "real", min: 0.0, max: 2.0, default: 1.0 },
        shellDensityScale: { type: "real", min: 0.75, max: 1.25, default: 1.0 },
        shellMotionScheme: { type: "enum", values: ["expressive", "standard"], default: "expressive" },
        shellReducedMotion: { type: "bool", default: false },
        shellBlurEnabled: { type: "bool", default: true },
        shellBlurXray: { type: "bool", default: true }
    },

    keyboardIndicators: {
        showPopup: { type: "bool", default: true },
        popup: {
            layout: { type: "bool", default: true },
            caps: { type: "bool", default: true },
            num: { type: "bool", default: true }
        }
    },

    island: {
        horizontalClock: {
            fontSize: { type: "int", min: 16, max: 28, default: 22 },
            axes: { type: "custom", default: function () { return normalizeClockAxes({}); }, normalize: function (r) { return normalizeClockAxes(r); } },
            digits: { type: "custom", default: function () { return normalizeClockDigits({}); }, normalize: function (r) { return normalizeClockDigits(r); } }
        }
    },

    sidebar: buildSidebarSection(),

    notifications: {
        position: { type: "enum", values: ["top-right", "top-left", "top-center", "bottom-right", "bottom-left", "bottom-center"], default: "top-right" },
        width: { type: "int", min: 280, max: 560, default: 380 },
        opacity: { type: "real", min: 0, max: 1, sentinel: -1, default: -1 },
        blurEnabled: { type: "bool", default: true },
        timeoutMs: { type: "int", min: 1000, max: 30000, default: 5000 }
    },

    clipboard: {
        opacity: { type: "real", min: 0, max: 1, sentinel: -1, default: -1 },
        blurEnabled: { type: "bool", default: true }
    },

    spotlight: {
        opacity: { type: "real", min: 0, max: 1, sentinel: -1, default: -1 },
        blurEnabled: { type: "bool", default: true },
        gridColumns: { type: "int", min: 3, max: 8, default: 5 },
        iconSize: { type: "int", min: 36, max: 96, default: 56 }
    },

    hotCorners: {
        "top-left": { type: "enum", values: HOT_CORNER_ACTIONS, default: "overview" },
        "top-right": { type: "enum", values: HOT_CORNER_ACTIONS, default: "disabled" },
        "bottom-left": { type: "enum", values: HOT_CORNER_ACTIONS, default: "disabled" },
        "bottom-right": { type: "enum", values: HOT_CORNER_ACTIONS, default: "disabled" }
    },

    desktopCards: {
        gridSnapEnabled: { type: "bool", default: true },
        gridVisibleWhileDragging: { type: "bool", default: true }
    },

    preferences: {
        language: {
            type: "custom",
            default: function (ctx) { return ctx.systemLanguage || Languages.SOURCE_LANGUAGE; },
            normalize: function (r, fb) { return normalizeLanguage(r, fb); }
        },
        weatherTemperatureUnit: { type: "enum", values: ["celsius", "fahrenheit"], default: "celsius" },
        weatherLocationMode: { type: "enum", values: ["auto", "manual"], default: "auto" },
        weatherManualLatitude: { type: "real", min: -90, max: 90, default: 0.0 },
        weatherManualLongitude: { type: "real", min: -180, max: 180, default: 0.0 },
        weatherManualLocationName: { type: "string", default: "", trim: true },
        systemTemperatureUnit: { type: "enum", values: ["celsius", "fahrenheit"], default: "celsius" },
        launcherStyle: { type: "enum", values: ["spotlight", "edge"], default: "spotlight" },
        spotlightSearchEngine: { type: "string", default: "google", trim: true, nonEmpty: true },
        spotlightAppStyle: { type: "enum", values: ["list", "grid"], default: "list" },
        spotlightAppOrder: { type: "enum", values: ["smart", "most-used", "recently-used", "name"], default: "name" },
        spotlightClipboardStyle: { type: "enum", values: ["notes", "details", "default"], default: "notes" },
        clipboardAutoPasteMode: { type: "enum", values: ["auto", "ctrl_v", "ctrl_shift_v", "shift_insert"], default: "auto" },
        clipboardOrderOnUse: { type: "enum", values: ["keep", "promote"], default: "keep" },
        systemMonitorGpuId: { type: "string", default: "auto", trim: true, nonEmpty: true },
        systemMonitorDiskDevice: { type: "string", default: "", trim: true },
        systemMonitorNetworkInterface: { type: "string", default: "", trim: true },
        storageCapacityDiskDevice: { type: "string", default: "follow-io", trim: true, nonEmpty: true },
        systemMonitorIntervalMs: { type: "int", min: 100, max: 60000, default: 2000 },
        useTwelveHourClock: { type: "bool", default: true },
        sidebarClockStyle: { type: "enum", values: ["digital", "cookie"], default: "digital" },
        sidebarCookieSides: { type: "int", min: 0, max: 40, default: 14 },
        sidebarCookieConstantlyRotate: { type: "bool", default: true },
        sidebarCookieHourMarks: { type: "bool", default: false },
        sidebarCookieTimeIndicators: { type: "bool", default: true },
        sidebarCookieDialStyle: { type: "enum", values: ["none", "dots", "full", "numbers"], default: "full" },
        sidebarCookieHourHandStyle: { type: "enum", values: ["hide", "classic", "hollow", "fill"], default: "fill" },
        sidebarCookieMinuteHandStyle: { type: "enum", values: ["hide", "classic", "thin", "medium", "bold"], default: "medium" },
        sidebarCookieSecondHandStyle: { type: "enum", values: ["hide", "classic", "line", "dot"], default: "dot" },
        sidebarCookieDateStyle: { type: "enum", values: ["hide", "bubble", "border", "rect"], default: "bubble" },
        recordingVideoDirectory: {
            type: "custom",
            default: function (ctx) { return ctx.defaultRecordingVideoDirectory || ""; },
            normalize: function (r, fb) { return normalizePath(r, fb); }
        },
        recordingGifDirectory: {
            type: "custom",
            default: function (ctx) { return ctx.defaultRecordingGifDirectory || ""; },
            normalize: function (r, fb) { return normalizePath(r, fb); }
        },
        recordingMicrophoneDirectory: {
            type: "custom",
            default: function (ctx) { return ctx.defaultRecordingMicrophoneDirectory || ""; },
            normalize: function (r, fb) { return normalizePath(r, fb); }
        },
        recordingSystemAudioDirectory: {
            type: "custom",
            default: function (ctx) { return ctx.defaultRecordingSystemAudioDirectory || ""; },
            normalize: function (r, fb) { return normalizePath(r, fb); }
        }
    },

    idle: {
        enabled: { type: "bool", default: true },
        fadeDuration: { type: "int", min: 0, max: 60, default: 2 },
        behaviors: {
            type: "custom",
            default: function () { return defaultIdleBehaviors(); },
            normalize: function (r, fb) { return normalizeIdleBehaviors(r, fb); }
        }
    },

    display: {
        gamma: { type: "real", min: 0.5, max: 2.0, default: 1.0 },
        contrast: { type: "real", min: 0.5, max: 2.0, default: 1.0 },
        dimming: { type: "real", min: 0.25, max: 1.0, default: 1.0 },
        nightEnabled: { type: "bool", default: false },
        nightTemperature: { type: "int", min: 1000, max: 6500, default: 5500 },
        dayTemperature: { type: "int", min: 1000, max: 10000, default: 6500 },
        useIP: { type: "bool", default: false },
        mode: { type: "enum", values: ["fixed", "time", "location"], default: "fixed" },
        start: { type: "int", min: 0, max: 1439, default: 1200 },
        end: { type: "int", min: 0, max: 1439, default: 420 },
        transition: { type: "int", min: 0, max: 180, default: 30 },
        latitude: {
            type: "custom",
            default: null,
            normalize: function (raw) {
                return typeof raw === "number" && isFinite(raw) && Math.abs(raw) <= 90 ? raw : null;
            }
        },
        longitude: {
            type: "custom",
            default: null,
            normalize: function (raw) {
                return typeof raw === "number" && isFinite(raw) && Math.abs(raw) <= 180 ? raw : null;
            }
        }
    },

    dock: {
        type: "custom",
        default: function () {
            return {
                schemaVersion: 1,
                options: {
                    position: "bottom",
                    style: "float",
                    revealMode: "hover",
                    iconSize: 40,
                    dockHeight: 68,
                    showBackground: true,
                    opacity: -1,
                    blurEnabled: true,
                    edgeMargin: 8,
                    enableDragReorder: true,
                    smartIndicator: true,
                    showAllWindowDots: true,
                    showOnOverview: true,
                    revealDelayMs: 80
                },
                pinned: [{ kind: "app", desktopId: "org.nyxuri.Settings" }]
            };
        },
        normalize: function (raw, fb) { return isObj(raw) ? raw : fb; }
    },

    bar: {
        type: "custom",
        default: function () {
            return {
                tray: {
                    pinnedItems: [],
                    invertPinnedItems: true
                },
                media: {
                    blockBrowsers: false,
                    blockedPlayers: []
                },
                quickToggles: [
                    { type: "network", size: 2 },
                    { type: "bluetooth", size: 2 },
                    { type: "caffeine", size: 1 },
                    { type: "mic", size: 1 },
                    { type: "audio", size: 2 },
                    { type: "theme", size: 2 },
                    { type: "dnd", size: 1 },
                    { type: "night", size: 2 }
                ]
            };
        },
        normalize: function (raw, fb) { return isObj(raw) ? raw : fb; }
    }
};
