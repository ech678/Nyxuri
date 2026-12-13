.pragma library

// Fork & Trim: dux-shell quickshell/Common/settings/BarWidgetDefaults.js
// (references/dux-shell, MIT, D4a). Kept: the per-widget DEFAULTS table and
// the option() fallback chain. Trimmed: the dux per-widget axes (island
// routing, workspace colors, tray expansion...) — Nyxuri widgets still read
// their flat bar.* axes through the Config bridge; D4b moves them into
// entry overrides one widget at a time, filling this table as it goes.
//
// This file is registration point 1 of 3 for a new bar widget (the others:
// shell/ui/BarWidgetCatalog.qml for label/icon, shell/plugins/bar/
// BarWidgetFiles.js for the component). IDS is also the storage-side
// whitelist: PersonalizationConfig normalizes lane entries against it, so
// an id missing here cannot be persisted, and an id missing from either of
// the other two registries fails the D4a contract test instead of silently
// rendering nothing.

// Canonical atomic widget ids (the full renderable set, spacer/separator included).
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
    "updatesCount",
    "dockToPanel"
];

// First-class container entries allowed in lanes (1-level nesting max).
var CONTAINER_IDS = ["capsuleGroup"];

// Retired monolithic bundled widget ids; migrated & normalized into capsuleGroup.
var LEGACY_BUNDLED_IDS = ["systemMonitor", "systemIcons", "utilButtons", "quickSettings"];

// Per-widget defaults (D4b axes). Every default equals the pre-D4b
// behavior: migrated flat keys carry their shipped values, new axes
// default to the current visual (B-2/D-1 lineage). The engine defines no
// aesthetics of its own — changes here are config-visible and must ride
// a configVersion bump with a MIGRATED_GLOBALS entry.
var DEFAULTS = {
    // design-system spacing.largeIncreased
    spacer: {
        size: 20
    },
    // end4 divider contract: rect | dot | space; spacing is the
    // space-style width (even px, 4..400).
    separator: {
        style: "rect",
        spacing: 4
    },
    capsuleGroup: {
        name: "",
        color: "",
        borderColor: "",
        borderWidth: -1,
        textColor: "",
        iconColor: "",
        padding: -1,
        verticalInset: -1,
        radius: -1,
        opacity: -1,
        widgetSpacing: -1,
        accordion: false,
        accordionDirection: "end"
    },
    clock: {
        style: "plain",
        format: "",
        showTime: true,
        timeFormat: "",
        showDate: true,
        // Qt date pattern for the long form; empty keeps "dddd, dd/MM".
        dateFormat: "",
        customFont: "",
        usePrimaryColor: false,
        clickAction: "none",
        middleClickAction: "none",
        rightClickAction: "none",
        // argv array — never a shell string (shell/AGENTS.md red line).
        clickCommand: []
    },
    // Tray-domain shared state (pinnedItems, invertPinnedItems) stays in
    // PersonalizationConfig [bar.tray]: pinning is one tray-wide fact, not
    // a per-instance aesthetic.
    tray: {
        tintIcons: true,
        hidePassive: true,
        showItemId: false,
        drawerMode: "auto",
        iconSizeScale: 1.0,
        iconName: ""
    },
    battery: {
        showPercent: true,
        showPower: false,
        displayMode: "inline",
        warningThreshold: 20,
        hideIfNotDetected: false,
        hideIfIdle: false,
        clickAction: "none",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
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
        popupMode: "dock",
        scrollAction: "none"
    },
    activeWindow: {
        maxWidth: 280,
        showIcon: false,
        colorizeIcons: true,
        compactMode: false,
        hideWhenEmpty: false,
        useFixedWidth: false,
        clickAction: "none",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    weather: {
        showTemp: true,
        showConditionIcon: true,
        compactMode: false,
        // "default" keeps the built-in behavior (popup / right-refresh).
        clickAction: "default",
        middleClickAction: "default",
        rightClickAction: "default",
        clickCommand: []
    },
    launcherButton: {
        iconName: "search",
        usePrimaryColor: false,
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    powerButton: {
        style: "icon",
        iconName: "power_settings_new",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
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
        // State color modes: theme | none | custom.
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
        textKey: "text",
        clickAction: "default",
        middleClickAction: "default",
        rightClickAction: "default",
        clickCommand: [],
        middleClickCommand: [],
        rightClickCommand: [],
        wheelUpCommand: [],
        wheelDownCommand: []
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
        iconName: "",
        clickAction: "default",
        middleClickAction: "default",
        rightClickAction: "none",
        clickCommand: []
    },
    brightness: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    microphone: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "default",
        rightClickAction: "none",
        clickCommand: []
    },
    network: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    bluetooth: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    keyboardLayout: {
        displayMode: "always",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    notificationHistory: {
        displayMode: "onhover",
        badgeStyle: "dot",
        hideWhenEmpty: false,
        iconName: "",
        clickAction: "default",
        middleClickAction: "default",
        rightClickAction: "none",
        clickCommand: []
    },
    darkMode: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    keepAwake: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    nightLight: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    powerProfile: {
        displayMode: "onhover",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    settingsButton: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    cpuUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    memoryUsage: {
        displayMode: "always",
        visualization: "value",
        displayFormat: "percent",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    cpuTemp: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    diskUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    swapUsage: {
        displayMode: "always",
        visualization: "value",
        showIcon: true,
        showUnit: true,
        useMonospaceFont: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    screenSnip: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    colorPicker: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    networkSpeed: {
        displayMode: "always",
        showIcon: true,
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    leftSidebarButton: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    rightSidebarButton: {
        displayMode: "alwaysHide",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    updatesCount: {
        displayMode: "always",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    },
    dockToPanel: {
        displayMode: "always",
        iconName: "",
        clickAction: "default",
        middleClickAction: "none",
        rightClickAction: "none",
        clickCommand: []
    }
};

// Retired bundled widget defaults kept solely for v8 migration & lazy normalization.
var LEGACY_BUNDLED_DEFAULTS = {
    systemMonitor: {
        cpu: true,
        cpuTemp: false,
        ram: true,
        disk: false,
        swap: false,
        iconStyle: "outline",
        showValue: false,
        useMonospaceFont: true,
        compactMode: false
    },
    systemIcons: {
        showVolume: true,
        showMic: true,
        showKeyboard: true,
        showWifi: true,
        showBluetooth: true,
        showNotifications: true
    },
    utilButtons: {
        screenSnip: true,
        colorPicker: true,
        keyboardToggle: false,
        micToggle: false,
        wallpaperToggle: false,
        darkModeToggle: true,
        performanceProfile: false
    }
};
LEGACY_BUNDLED_DEFAULTS.quickSettings = LEGACY_BUNDLED_DEFAULTS.utilButtons;

function expandLegacyBundledMembers(bundledId, overrides) {
    const id = canonicalId(bundledId);
    const o = (overrides && typeof overrides === "object") ? overrides : {};
    const members = [];
    if (id === "systemIcons") {
        const d = LEGACY_BUNDLED_DEFAULTS.systemIcons;
        if ((o.showVolume !== undefined ? o.showVolume : d.showVolume) !== false)
            members.push({ id: "volume", displayMode: "onhover" });
        if ((o.showMic !== undefined ? o.showMic : d.showMic) !== false)
            members.push({ id: "microphone", displayMode: "onhover" });
        if ((o.showKeyboard !== undefined ? o.showKeyboard : d.showKeyboard) !== false)
            members.push({ id: "keyboardLayout" });
        if ((o.showWifi !== undefined ? o.showWifi : d.showWifi) !== false)
            members.push({ id: "network", displayMode: "onhover" });
        if ((o.showBluetooth !== undefined ? o.showBluetooth : d.showBluetooth) !== false)
            members.push({ id: "bluetooth", displayMode: "onhover" });
        if ((o.showNotifications !== undefined ? o.showNotifications : d.showNotifications) !== false)
            members.push({ id: "notificationHistory", displayMode: "onhover" });
        return members;
    }
    if (id === "utilButtons" || id === "quickSettings") {
        const d = LEGACY_BUNDLED_DEFAULTS.utilButtons;
        if ((o.screenSnip !== undefined ? o.screenSnip : d.screenSnip) !== false)
            members.push({ id: "screenSnip" });
        if ((o.colorPicker !== undefined ? o.colorPicker : d.colorPicker) !== false)
            members.push({ id: "colorPicker" });
        if ((o.darkModeToggle !== undefined ? o.darkModeToggle : d.darkModeToggle) !== false)
            members.push({ id: "darkMode" });
        if ((o.micToggle !== undefined ? o.micToggle : d.micToggle) === true)
            members.push({ id: "microphone" });
        if ((o.performanceProfile !== undefined ? o.performanceProfile : d.performanceProfile) === true)
            members.push({ id: "powerProfile" });
        return members;
    }
    if (id === "systemMonitor") {
        const d = LEGACY_BUNDLED_DEFAULTS.systemMonitor;
        const showValue = o.showValue !== undefined ? o.showValue === true : d.showValue === true;
        const vis = showValue ? "value" : "ring";
        const mono = o.useMonospaceFont !== undefined ? o.useMonospaceFont === true : d.useMonospaceFont;
        const base = {};
        if (vis !== "value")
            base.visualization = vis;
        if (mono !== true)
            base.useMonospaceFont = mono;
        if ((o.ram !== undefined ? o.ram : d.ram) !== false)
            members.push(Object.assign({ id: "memoryUsage" }, base));
        if ((o.cpu !== undefined ? o.cpu : d.cpu) !== false)
            members.push(Object.assign({ id: "cpuUsage" }, base));
        if ((o.cpuTemp !== undefined ? o.cpuTemp : d.cpuTemp) === true)
            members.push(Object.assign({ id: "cpuTemp" }, base));
        if ((o.disk !== undefined ? o.disk : d.disk) === true)
            members.push(Object.assign({ id: "diskUsage" }, base));
        if ((o.swap !== undefined ? o.swap : d.swap) === true)
            members.push(Object.assign({ id: "swapUsage" }, base));
        return members;
    }
    return members;
}

// Third fallback layer for option(): keys valid for every widget's capsule & scaling overrides.
var GLOBAL_DEFAULTS = {
    color: "",
    borderColor: "",
    borderWidth: -1,
    textColor: "",
    iconColor: "",
    padding: -1,
    verticalInset: -1,
    radius: -1,
    opacity: -1,
    fontScale: -1,
    iconScale: -1,
    fontFamily: "",
    fontWeight: -1
};

// Widgets that may appear at most once per bar. The island owns the
// notification-host slot; a second instance would steal islandHost and
// double its service consumers.
var SINGLETON_IDS = ["island"];

// Legacy widget ids (pre-D4a configs and end4 vendor names) -> canonical
// ids. Applied once at load/normalize time; never at render time.
var LEGACY_ID_ALIASES = {
    clockWidget: "clock",
    sysTray: "tray",
    resources: "systemMonitor",
    batteryIndicator: "battery",
    divider: "separator",
    divisor: "separator",
    dynamicIsland: "island"
};

function canonicalId(id) {
    const key = String(id || "");
    return LEGACY_ID_ALIASES[key] || key;
}

function isLegacyBundledId(id) {
    return LEGACY_BUNDLED_IDS.indexOf(canonicalId(id)) !== -1;
}

function isContainerId(id) {
    return CONTAINER_IDS.indexOf(String(id || "")) !== -1;
}

function isKnownId(id) {
    const key = String(id || "");
    return IDS.indexOf(key) !== -1 || isContainerId(key);
}

// The single option entry point (D4a contract): widgets never read storage
// directly — the host injects their entry and every axis resolves through
// here. Layer order: entry override -> widget default -> global default.
function option(widgetId, entry, key) {
    if (entry && entry.overrides && entry.overrides[key] !== undefined)
        return entry.overrides[key];
    const defaults = DEFAULTS[widgetId];
    if (defaults && defaults[key] !== undefined)
        return defaults[key];
    return GLOBAL_DEFAULTS[key];
}

// Workspace number glyphs (D4b, moved from PersonalizationConfig's derived
// property): numberStyle "han"/"roman" render 1-20 as their glyph maps;
// anything else falls back to plain digits.
var _NUMBER_HAN = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十"];
var _NUMBER_ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"];

function workspaceNumberMap(style) {
    if (style === "han")
        return _NUMBER_HAN;
    if (style === "roman")
        return _NUMBER_ROMAN;
    return [];
}
