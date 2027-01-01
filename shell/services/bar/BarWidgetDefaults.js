.pragma library

// Fork & Trim: dux-shell quickshell/Common/settings/BarWidgetDefaults.js
// Upgraded to Noctalia v5 universal widget options & 9-gesture `actions` table.
// Zero legacy per-widget clickAction/middleClickAction/rightClickAction/clickCommand keys.

var IDS = [
    "island",
    "clock",
    "tray",
    "weather",
    "visualizer",
    "battery",
    "launcherButton",
    "powerButton",
    "workspaces",
    "activeWindow",
    "media",
    "separator",
    "spacer",
    "customButton",
    "taskbar",
    "lockKeys",
    "volume",
    "brightness",
    "microphone",
    "network",
    "bluetooth",
    "keyboardLayout",
    "notificationHistory",
    "darkMode",
    "keepAwake",
    "nightLight",
    "powerProfile",
    "settingsButton",
    "cpuUsage",
    "memoryUsage",
    "cpuTemp",
    "diskUsage",
    "swapUsage",
    "screenSnip",
    "colorPicker",
    "networkSpeed",
    "leftSidebarButton",
    "rightSidebarButton",
    "updatesCount"
];

var CONTAINER_IDS = ["capsuleGroup"];

// Universal per-widget options shared by every widget (Noctalia v5 CommonWidgetOptions).
var COMMON_DEFAULTS = {
    // Content
    customLabel: "",
    showGlyph: true,
    iconName: "",
    customImage: "",
    customImageColorize: false,
    // Colors
    color: "",
    iconColor: "",
    // Sizing & typography (2-scale model: effective font = scale * fontScale)
    scale: 1.0,
    fontScale: 1.0,
    fontFamily: "",
    fontWeight: -1,
    // Per-widget capsule overrides (capsule: null = inherit bar.capsule)
    capsule: null,
    capsuleFill: "",
    capsuleForeground: "",
    capsuleBorder: "",
    capsuleBorderWidth: -1,
    capsulePadding: -1,
    capsuleRadius: -1,
    capsuleOpacity: -1,
    capsuleThickness: -1,
    // Behavior & layout
    anchor: false,
    interactive: true,
    showTooltip: null,
    scrollRepeat: "auto",
    // 9-gesture action override map (layer 4 of BarGestureActions resolution)
    actions: {}
};

// Keep GLOBAL_DEFAULTS alias pointing to COMMON_DEFAULTS for concise readers.
var GLOBAL_DEFAULTS = COMMON_DEFAULTS;

var DEFAULTS = {
    spacer: {
        size: 20,
        expand: false
    },
    separator: {
        style: "rect",
        spacing: 4
    },
    capsuleGroup: {
        name: "",
        capsuleFill: "",
        capsuleForeground: "",
        capsuleBorder: "",
        capsuleBorderWidth: -1,
        capsulePadding: -1,
        capsuleRadius: -1,
        capsuleOpacity: -1,
        widgetSpacing: -1,
        accordion: false,
        accordionDirection: "end",
        accordionDurationMs: 220,
        accordionDelayMs: 0
    },
    clock: {
        style: "plain",
        format: "",
        showTime: true,
        timeFormat: "",
        showDate: true,
        dateFormat: "",
        usePrimaryColor: false
    },
    tray: {
        tintIcons: true,
        hidePassive: true,
        showItemId: false,
        drawerMode: "auto",
        iconSizeScale: 1.0
    },
    battery: {
        showPercent: true,
        showPower: false,
        displayMode: "inline",
        glyphPosition: "before",
        peekDelayMs: 0,
        warningThreshold: 20,
        hideIfNotDetected: false,
        hideIfIdle: false
    },
    media: {
        layoutStyle: "stacked",
        minWidth: 160,
        maxWidth: 300,
        showTitle: true,
        showArtist: true,
        artistFirst: false,
        showAlbumArt: true,
        artSize: 22,
        showProgressRing: false,
        idleMode: "hide",
        alwaysVisible: false,
        compactMode: false,
        showControls: true,
        popupMode: "dock"
    },
    activeWindow: {
        maxWidth: 280,
        showIcon: false,
        colorizeIcons: true,
        compactMode: false,
        hideWhenEmpty: false,
        useFixedWidth: false
    },
    weather: {
        showTemp: true,
        showConditionIcon: true,
        compactMode: false,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    launcherButton: {
        iconName: "search",
        usePrimaryColor: false
    },
    powerButton: {
        style: "icon",
        iconName: "power_settings_new"
    },
    workspaces: {
        showAppIcons: false,
        alwaysShowNumbers: true,
        hideEmpty: false,
        invertScroll: false,
        monochromeIcons: false,
        indicatorStyle: "dot",
        style: "end4",
        numberStyle: "normal",
        labelMode: "index",
        labelsOnlyWhenOccupied: false,
        pillSize: 0.6,
        activePillSize: 2.2,
        inactivePillSize: 1.0,
        followFocusedScreen: false,
        iconScale: 0.8,
        shown: 10,
        activeColorMode: "theme",
        activeCustomColor: "#6750A4",
        occupiedColorMode: "theme",
        occupiedCustomColor: "#625B71",
        emptyColorMode: "theme",
        emptyCustomColor: "#49454F"
    },
    island: {
        satellite: "clock",
        showAvatar: false,
        badgeMode: "inline",
        showMediaArt: true,
        lyricsAutoSwitch: false,
        lyricsKeepClock: false,
        hideDate: true,
        lyricsMaxWidth: 380,
        lyricsWidthMode: "adaptive",
        lyricsLayout: "inline",
        lyricsKaraoke: true,
        lyricsVisualizer: true
    },
    visualizer: {
        hideWhenIdle: false,
        barCount: 20,
        spectrumMirrored: false,
        dotSize: 3,
        dotSpacing: 3
    },
    customButton: {
        icon: "terminal",
        textCollapse: "",
        hideMode: "alwaysExpanded",
        maxTextLength: 16,
        textCommand: [],
        textIntervalMs: 5000,
        parseJson: false,
        textKey: "text"
    },
    taskbar: {
        onlySameOutput: true,
        onlyActiveWorkspace: true,
        showTitle: false,
        maxWidth: 140,
        hideMode: "hideEmpty"
    },
    lockKeys: {
        showCapsLock: true,
        showNumLock: true,
        hideWhenInactive: false
    },
    volume: {
        displayMode: "onhover",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    brightness: {
        displayMode: "onhover",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    microphone: {
        displayMode: "onhover",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    network: {
        displayMode: "onhover",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    bluetooth: {
        displayMode: "onhover",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    keyboardLayout: {
        displayMode: "always",
        glyphPosition: "before",
        peekDelayMs: 0
    },
    notificationHistory: {
        displayMode: "onhover",
        badgeStyle: "dot",
        hideWhenEmpty: false
    },
    darkMode: {
        displayMode: "alwaysHide"
    },
    keepAwake: {
        displayMode: "onhover"
    },
    nightLight: {
        displayMode: "onhover"
    },
    powerProfile: {
        displayMode: "onhover"
    },
    settingsButton: {
        displayMode: "alwaysHide"
    },
    cpuUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    memoryUsage: {
        displayMode: "always",
        visualization: "value",
        displayFormat: "percent",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    cpuTemp: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    diskUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    swapUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        glyphPosition: "before",
        peekDelayMs: 0
    },
    screenSnip: {
        displayMode: "alwaysHide"
    },
    colorPicker: {
        displayMode: "alwaysHide"
    },
    networkSpeed: {
        displayMode: "always",
        showIcon: true
    },
    leftSidebarButton: {
        displayMode: "alwaysHide"
    },
    rightSidebarButton: {
        displayMode: "alwaysHide"
    },
    updatesCount: {
        displayMode: "always"
    }
};

var SINGLETON_IDS = ["island"];
var PLUGIN_NAMESPACE_RE = /^[A-Za-z0-9][A-Za-z0-9.:-]*\.[A-Za-z0-9.:-]*$/;
var _BUILTIN_SINGLETON_IDS = ["island"];

function setPluginSingletonIds(ids) {
    var out = _BUILTIN_SINGLETON_IDS.slice();
    var list = Array.isArray(ids) ? ids : [];
    for (var i = 0; i < list.length; i += 1) {
        var id = String(list[i] || "");
        if (id && out.indexOf(id) === -1)
            out.push(id);
    }
    SINGLETON_IDS = out;
}

function isContainerId(id) {
    return CONTAINER_IDS.indexOf(String(id || "")) !== -1;
}

function isKnownId(id) {
    const key = String(id || "");
    return IDS.indexOf(key) !== -1 || isContainerId(key) || PLUGIN_NAMESPACE_RE.test(key);
}

// Single option resolution: entry override -> widget default -> common default.
function option(widgetId, entry, key) {
    if (entry && entry.overrides && entry.overrides[key] !== undefined)
        return entry.overrides[key];
    const defaults = DEFAULTS[widgetId];
    if (defaults && defaults[key] !== undefined)
        return defaults[key];
    return COMMON_DEFAULTS[key];
}

var _NUMBER_HAN = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十"];
var _NUMBER_ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"];

function workspaceNumberMap(style) {
    if (style === "han")
        return _NUMBER_HAN;
    if (style === "roman")
        return _NUMBER_ROMAN;
    return [];
}
