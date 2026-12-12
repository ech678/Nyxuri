.pragma library

// config.toml version chain (D4a). The file carries its version in two
// places: the "# nyxuri-config-schema: N" header stamp (the fast-path
// probe in ConfigService) and the real configVersion key (added in v3).
// Every step receives the parsed file, mutates it in place and returns
// whether it changed anything. Steps must be idempotent and must preserve
// user keys they do not own.

// v2: the schema-2 file without a configVersion key (pre-D4a).
var LEGACY_VERSION = 2;
var CURRENT_VERSION = 8;

// Explicit key map for the v3 step (dux MIGRATED_GLOBALS pattern): the
// layout keys [[bar.configs]] supersedes. A key rename can never silently
// strand an old file — it has to be edited here.
var LEGACY_LAYOUT_KEYS = [
    "barLayoutLeft",
    "barLayoutMiddle",
    "barLayoutRight",
    "barLeadingComponents",
    "barTrailingComponents"
];

// v4 explicit key map (dux MIGRATED_GLOBALS pattern): per-widget axes
// move from the flat [bar] keys onto the lane entries themselves.
// Shape: widget id -> { entryKey: [section, flatKey] } with "" section
// meaning the key sits directly under [bar]. The clock dateFormat is the
// one axis that lived outside [bar] ([time]).
// A key rename can never silently strand an old file — it has to be
// edited here.
var MIGRATED_WIDGET_GLOBALS = {
    separator: {
        style: ["", "dividerStyle"],
        spacing: ["", "dividerSpacing"]
    },
    workspaces: {
        showAppIcons: ["", "showAppIcons"],
        alwaysShowNumbers: ["", "alwaysShowNumbers"],
        indicatorStyle: ["", "workspaceIndicatorStyle"],
        style: ["", "workspaceStyle"],
        numberStyle: ["", "numberStyle"],
        shown: ["", "workspaceShown"]
    },
    systemMonitor: {
        cpu: ["resources", "alwaysShowCpu"],
        cpuTemp: ["resources", "alwaysShowCpuTemp"],
        ram: ["resources", "alwaysShowRam"],
        disk: ["resources", "alwaysShowDisk"],
        swap: ["resources", "alwaysShowSwap"],
        iconStyle: ["resources", "style"],
        showValue: ["resources", "showValue"]
    },
    utilButtons: {
        screenSnip: ["utilButtons", "showScreenSnip"],
        colorPicker: ["utilButtons", "showColorPicker"],
        keyboardToggle: ["utilButtons", "showKeyboardToggle"],
        micToggle: ["utilButtons", "showMicToggle"],
        wallpaperToggle: ["utilButtons", "showWallpaperToggle"],
        darkModeToggle: ["utilButtons", "showDarkModeToggle"],
        performanceProfile: ["utilButtons", "showPerformanceProfile"]
    },
    tray: {
        tintIcons: ["tray", "monochromeIcons"],
        hidePassive: ["tray", "filterPassive"],
        showItemId: ["tray", "showItemId"]
    }
};

// quickSettings and utilButtons are one component (BarWidgetDefaults
// aliases their axes tables), so they share the migration map too — a
// quickSettings entry folds the utilButtons keys.
MIGRATED_WIDGET_GLOBALS.quickSettings = MIGRATED_WIDGET_GLOBALS.utilButtons;

// v5 explicit key map (D4c): bar-level axes move from the flat [bar]
// keys onto the [[bar.configs]] entry itself (same names, pure move — a
// rename still has to be edited here). Behavior keys ride along for the
// D4e multi-bar future; they are not style math.
var MIGRATED_BAR_GLOBALS = {
    position: "position",
    autoHide: "autoHide",
    screenList: "screenList",
    showBackground: "showBackground",
    cornerStyle: "cornerStyle",
    borderless: "borderless",
    groupColor: "groupColor",
    barThickness: "barThickness",
    verticalThickness: "verticalThickness",
    edgeMargin: "edgeMargin",
    sideMargin: "sideMargin"
};

// The style-popup overrides that fold from the per-(mode, widget)
// bar.widgetStyles array onto the lane entries (D4c: styles follow the
// entry instance, dux per-widget axis lineage). Keys keep their names —
// they become plain entry overrides.
var WIDGET_STYLE_KEYS = ["color", "borderColor", "radius", "borderWidth", "padding"];

// v6 explicit key map (D4e e5): [island] widget appearance axes fold onto
// the singleton island lane entry; horizontalClock and keyboardIndicators
// stay in their own sections.
var MIGRATED_ISLAND_KEYS = {
    satellite: "satellite",
    showAvatar: "showAvatar",
    showMediaControls: "showMediaControls",
    visualizerStyle: "visualizerStyle",
    hideDate: "hideDate"
};

// v7 explicit key map (D4f): cornerStyle (0..5), borderless (5 modes) and
// showBackground fold into the atomic axes and leave the entry.
var MIGRATED_STYLE_KEYS = ["cornerStyle", "borderless", "showBackground"];

var STYLE_PRESET_MAP = {
    0: {
        shellMode: "standard",
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 0
    },
    1: {
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 5
    },
    2: {
        shellMode: "standard",
        backplate: false,
        lanePill: false,
        tint: false,
        edgeMargin: 0,
        groupColor: "layer0"
    },
    3: {
        backplate: false,
        lanePill: true,
        tint: true,
        edgeMargin: 5
    },
    4: {
        shellMode: "standard",
        backplate: false,
        lanePill: true,
        tint: true,
        edgeMargin: 0
    },
    5: {
        shellMode: "standard",
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 0,
        squareCorners: true,
        capsuleRadius: "rounded"
    }
};

var BORDERLESS_AXIS_MAP = {
    pills: {
        widgetStyle: "fused"
    },
    separated: {
        widgetStyle: "separate"
    },
    segmented: {
        widgetStyle: "fused",
        widgetOutlineEnabled: true,
        widgetOutlineColor: "layer0Border"
    },
    transparent: {
        widgetStyle: "fused",
        groupColor: "transparent"
    },
    flat: {
        widgetStyle: "flat"
    }
};

// Runs every pending step. seed carries what the caller (who owns the pure
// resolve helpers and the widget whitelist) resolved from the legacy keys:
// { lanes: {left, middle, right}, allowedIds, defaults } — defaults is the
// BarWidgetDefaults.DEFAULTS table so the v4 step can skip default-equal
// values (a defaults-equal override would self-delete at write anyway).
function migrateConfig(parsed, seed) {
    const config = parsed && typeof parsed === "object" ? parsed : {};
    let version = Number(config.configVersion) || LEGACY_VERSION;
    let changed = false;
    if (version < 3) {
        changed = migrateBarConfigs(config, seed) || changed;
        version = 3;
        config.configVersion = version;
    }
    if (version < 4) {
        changed = migrateWidgetGlobals(config, seed) || changed;
        version = 4;
        config.configVersion = version;
    }
    if (version < 5) {
        changed = migrateBarGlobals(config, seed) || changed;
        version = 5;
        config.configVersion = version;
    }
    if (version < 6) {
        changed = migrateIslandGlobals(config, seed) || changed;
        version = 6;
        config.configVersion = version;
    }
    if (version < 7) {
        changed = migrateBarStyleAxes(config, seed) || changed;
        version = 7;
        config.configVersion = version;
    }
    if (version < 8) {
        changed = migrateV8DecoupledBar(config, seed) || changed;
        version = 8;
        config.configVersion = version;
    }
    changed = migrateIdleBehaviors(config) || changed;
    return {
        config: config,
        changed: changed
    };
}

// v3: bar lane arrays become the [[bar.configs]] entry list. The caller
// already resolved the effective lanes (one-shot island seed, legacy
// leading/trailing zones); this step only reshapes them and strips the
// superseded keys. Entries serialize as plain strings: enabled/overrides
// did not exist pre-v3, so there is nothing else to carry.
function migrateBarConfigs(config, seed) {
    const bar = config.bar;
    if (!bar || typeof bar !== "object" || Array.isArray(bar))
        return false;

    let changed = false;
    if (Array.isArray(bar.configs)) {
        // Already v3-shaped (a stamped file that kept the key): only strip
        // any legacy layout keys that rode along.
        changed = stripLegacyLayoutKeys(bar);
    } else if (seed && seed.lanes) {
        const lanes = seed.lanes;
        bar.configs = [{
            id: "default",
            name: "Bar",
            lanes: {
                left: strings(lanes.left),
                middle: strings(lanes.middle),
                right: strings(lanes.right)
            }
        }];
        // The configs key itself is the change; stripping any legacy keys
        // that rode along only adds to it.
        stripLegacyLayoutKeys(bar);
        changed = true;
    } else {
        changed = stripLegacyLayoutKeys(bar);
    }
    return changed;
}

function stripLegacyLayoutKeys(bar) {
    let changed = false;
    for (let i = 0; i < LEGACY_LAYOUT_KEYS.length; i++) {
        const key = LEGACY_LAYOUT_KEYS[i];
        if (bar[key] !== undefined) {
            delete bar[key];
            changed = true;
        }
    }
    return changed;
}

function strings(values) {
    return Array.isArray(values) ? values.map(value => String(value)) : [];
}

// v4 (dux migrateBarWidgetGlobals semantics): per-widget flat keys fold
// onto every lane entry of that widget. Deviations copy onto the entry
// (default-equal values skip — the minimal writer would drop them); keys
// already present on an entry win; the superseded globals are stripped
// afterwards. Idempotent by construction: after one run the globals are
// gone, and entries only ever gain keys they did not have.
function migrateWidgetGlobals(config, seed) {
    const bar = config.bar;
    if (!bar || typeof bar !== "object" || Array.isArray(bar) || !Array.isArray(bar.configs))
        return false;
    const defaults = seed && seed.defaults ? seed.defaults : {};
    let touched = false;

    // [time].dateFormat is the one migrated axis outside [bar].
    const timeSection = config.time && typeof config.time === "object" ? config.time : null;
    const legacyDateFormat = timeSection && typeof timeSection.dateFormat === "string" ? timeSection.dateFormat : "";

    for (let b = 0; b < bar.configs.length; b++) {
        const lanes = bar.configs[b] && bar.configs[b].lanes;
        if (!lanes || typeof lanes !== "object")
            continue;
        for (const zone of ["left", "middle", "right"]) {
            const lane = lanes[zone];
            if (!Array.isArray(lane))
                continue;
            for (let i = 0; i < lane.length; i++) {
                const raw = lane[i];
                const id = typeof raw === "string" ? raw : (raw && typeof raw === "object" ? raw.id : null);
                const map = MIGRATED_WIDGET_GLOBALS[id];
                const wantsDateFormat = id === "clock" && legacyDateFormat !== "" && legacyDateFormat !== (defaults.clock ? defaults.clock.dateFormat : undefined);
                if (!map && !wantsDateFormat)
                    continue;
                const entry = typeof raw === "string" ? {
                    id: raw
                } : raw;
                let copied = false;
                for (const entryKey in map) {
                    const section = map[entryKey][0] === "" ? bar : (bar[map[entryKey][0]] && typeof bar[map[entryKey][0]] === "object" ? bar[map[entryKey][0]] : null);
                    if (!section)
                        continue;
                    const value = section[map[entryKey][1]];
                    if (value === undefined || entry[entryKey] !== undefined)
                        continue;
                    if (defaults[id] && defaults[id][entryKey] !== undefined && value === defaults[id][entryKey])
                        continue;
                    entry[entryKey] = value;
                    copied = true;
                }
                if (wantsDateFormat && entry.dateFormat === undefined) {
                    entry.dateFormat = legacyDateFormat;
                    copied = true;
                }
                if (copied) {
                    lane[i] = entry;
                    touched = true;
                }
            }
        }
    }

    // Strip the superseded globals (nested tables too — an emptied table
    // is left for the minimal writer to drop).
    for (const widgetId in MIGRATED_WIDGET_GLOBALS) {
        const map = MIGRATED_WIDGET_GLOBALS[widgetId];
        for (const entryKey in map) {
            const sectionKey = map[entryKey][0];
            const section = sectionKey === "" ? bar : (bar[sectionKey] && typeof bar[sectionKey] === "object" ? bar[sectionKey] : null);
            if (section && section[map[entryKey][1]] !== undefined) {
                delete section[map[entryKey][1]];
                touched = true;
            }
        }
    }
    if (timeSection && timeSection.dateFormat !== undefined) {
        delete timeSection.dateFormat;
        touched = true;
    }
    return touched;
}

// v5 (D4c): bar-level axes fold from the flat [bar] keys onto the first
// [[bar.configs]] entry; the per-(mode, widget) widgetStyles array folds
// onto the lane entries of the active borderless mode. Same semantics as
// v4: default-equal values skip (the minimal writer drops them), keys
// already on the target win, the superseded globals strip afterwards.
// Idempotent by construction: after one run the flat keys are gone.
function migrateBarGlobals(config, seed) {
    const bar = config.bar;
    if (!bar || typeof bar !== "object" || Array.isArray(bar) || !Array.isArray(bar.configs))
        return false;
    const entry = bar.configs[0] && typeof bar.configs[0] === "object" ? bar.configs[0] : null;
    if (!entry)
        return false;
    const defaults = seed && seed.barDefaults ? seed.barDefaults : {};
    let touched = false;

    for (const entryKey in MIGRATED_BAR_GLOBALS) {
        const flatKey = MIGRATED_BAR_GLOBALS[entryKey];
        const value = bar[flatKey];
        if (value === undefined)
            continue;
        if (entry[entryKey] === undefined && !isDefaultAxis(defaults[entryKey], value))
            entry[entryKey] = value;
        delete bar[flatKey];
        touched = true;
    }

    // Style-popup fold: only the entries of the ACTIVE borderless mode
    // survive (the settled D4c decision — styles follow the instance, the
    // per-mode dimension retires). Every instance of the widget class
    // receives the style, matching the old class-wide semantics.
    if (Array.isArray(bar.widgetStyles)) {
        const currentMode = typeof entry.borderless === "string" ? entry.borderless : (typeof bar.borderless === "string" ? bar.borderless : "pills");
        const byWidget = {};
        for (let i = 0; i < bar.widgetStyles.length; i++) {
            const style = bar.widgetStyles[i];
            if (style && typeof style === "object" && style.mode === currentMode && typeof style.widget === "string")
                byWidget[style.widget] = style;
        }
        const lanes = entry.lanes && typeof entry.lanes === "object" ? entry.lanes : null;
        if (lanes) {
            for (const zone of ["left", "middle", "right"]) {
                const lane = lanes[zone];
                if (!Array.isArray(lane))
                    continue;
                for (let i = 0; i < lane.length; i++) {
                    const raw = lane[i];
                    const id = typeof raw === "string" ? raw : (raw && typeof raw === "object" ? raw.id : null);
                    const style = id ? byWidget[id] : null;
                    if (!style)
                        continue;
                    const laneEntry = typeof raw === "string" ? {
                        id: raw
                    } : raw;
                    let copied = false;
                    for (let k = 0; k < WIDGET_STYLE_KEYS.length; k++) {
                        const key = WIDGET_STYLE_KEYS[k];
                        if (style[key] !== undefined && laneEntry[key] === undefined) {
                            laneEntry[key] = style[key];
                            copied = true;
                        }
                    }
                    if (copied) {
                        lane[i] = laneEntry;
                        touched = true;
                    }
                }
            }
        }
        delete bar.widgetStyles;
        touched = true;
    }
    return touched;
}

// v6 (D4e e5): fold [island] widget appearance axes into the singleton
// "island" lane entry across [[bar.configs]], skipping defaults, keeping
// any value already on the entry, and stripping the legacy keys + obsolete
// layoutMigrated marker afterwards.
function migrateIslandGlobals(config, seed) {
    const island = config.island;
    if (!island || typeof island !== "object" || Array.isArray(island))
        return false;
    const defaults = seed && seed.defaults && seed.defaults.island ? seed.defaults.island : {};
    const bar = config.bar && typeof config.bar === "object" && !Array.isArray(config.bar) ? config.bar : null;
    const configs = bar && Array.isArray(bar.configs) ? bar.configs : [];
    let touched = false;

    for (let b = 0; b < configs.length; b++) {
        const lanes = configs[b] && configs[b].lanes;
        if (!lanes || typeof lanes !== "object")
            continue;
        for (const zone of ["left", "middle", "right"]) {
            const lane = lanes[zone];
            if (!Array.isArray(lane))
                continue;
            for (let i = 0; i < lane.length; i++) {
                const raw = lane[i];
                const id = typeof raw === "string" ? raw : (raw && typeof raw === "object" ? raw.id : null);
                if (id !== "island" && id !== "dynamicIsland")
                    continue;
                const entry = typeof raw === "string" ? {
                    id: raw
                } : raw;
                let copied = false;
                for (const entryKey in MIGRATED_ISLAND_KEYS) {
                    const flatKey = MIGRATED_ISLAND_KEYS[entryKey];
                    const value = island[flatKey];
                    if (value === undefined || entry[entryKey] !== undefined)
                        continue;
                    if (defaults[entryKey] !== undefined && value === defaults[entryKey])
                        continue;
                    entry[entryKey] = value;
                    copied = true;
                }
                if (copied) {
                    lane[i] = entry;
                    touched = true;
                }
            }
        }
    }

    for (const entryKey in MIGRATED_ISLAND_KEYS) {
        const flatKey = MIGRATED_ISLAND_KEYS[entryKey];
        if (island[flatKey] !== undefined) {
            delete island[flatKey];
            touched = true;
        }
    }
    if (island.layoutMigrated !== undefined) {
        delete island.layoutMigrated;
        touched = true;
    }
    if (Object.keys(island).length === 0)
        delete config.island;
    return touched;
}

function isDefaultAxis(def, value) {
    if (Array.isArray(def) && Array.isArray(value))
        return JSON.stringify(def) === JSON.stringify(value);
    return def === value;
}

// v7 (D4f): fold cornerStyle (0..5), borderless (5 modes) and
// showBackground onto the atomic axes (backplate, lanePill, tint,
// widgetStyle, capsuleRadius, groupColor, edgeMargin, squareCorners,
// widgetOutline*). Already-present atomic keys win; default-equal keys
// skip; the retired keys are stripped afterwards. Idempotent.
function migrateBarStyleAxes(config, seed) {
    const bar = config.bar;
    if (!bar || typeof bar !== "object" || Array.isArray(bar) || !Array.isArray(bar.configs))
        return false;
    const defaults = seed && seed.barDefaults ? seed.barDefaults : {};
    let touched = false;

    for (let i = 0; i < bar.configs.length; i += 1) {
        const entry = bar.configs[i];
        if (!entry || typeof entry !== "object")
            continue;
        const hasCorner = entry.cornerStyle !== undefined;
        const hasBorderless = entry.borderless !== undefined;
        const hasShowBg = entry.showBackground !== undefined;
        if (!hasCorner && !hasBorderless && !hasShowBg)
            continue;

        const cs = hasCorner ? Math.max(0, Math.min(5, Number(entry.cornerStyle) || 0)) : 1;
        const showBg = hasShowBg ? entry.showBackground === true : true;
        const styleAxes = Object.assign({}, STYLE_PRESET_MAP[cs] || STYLE_PRESET_MAP[1]);
        if (cs === 0 || cs === 1 || cs === 5)
            styleAxes.backplate = showBg;

        const bl = hasBorderless ? String(entry.borderless) : "";
        const blAxes = BORDERLESS_AXIS_MAP[bl] || null;
        if (blAxes) {
            for (const k in blAxes)
                styleAxes[k] = blAxes[k];
        }

        for (const axisKey in styleAxes) {
            if (entry[axisKey] !== undefined)
                continue;
            const val = styleAxes[axisKey];
            if (defaults[axisKey] !== undefined && isDefaultAxis(defaults[axisKey], val))
                continue;
            entry[axisKey] = val;
        }

        for (let k = 0; k < MIGRATED_STYLE_KEYS.length; k += 1) {
            const oldKey = MIGRATED_STYLE_KEYS[k];
            if (entry[oldKey] !== undefined) {
                delete entry[oldKey];
                touched = true;
            }
        }
    }
    for (let k = 0; k < MIGRATED_STYLE_KEYS.length; k += 1) {
        const oldKey = MIGRATED_STYLE_KEYS[k];
        if (bar[oldKey] !== undefined) {
            delete bar[oldKey];
            touched = true;
        }
    }
    return touched;
}

var V8_ALIASES = {
    clockWidget: "clock",
    sysTray: "tray",
    resources: "systemMonitor",
    batteryIndicator: "battery",
    divider: "separator",
    divisor: "separator",
    dynamicIsland: "island"
};

function expandV8Bundled(id, obj) {
    const o = obj || {};
    const members = [];
    if (id === "systemIcons") {
        if (o.showVolume !== false)
            members.push({ id: "volume", displayMode: "onhover" });
        if (o.showMic !== false)
            members.push({ id: "microphone", displayMode: "onhover" });
        if (o.showKeyboard !== false)
            members.push({ id: "keyboardLayout" });
        if (o.showWifi !== false)
            members.push({ id: "network", displayMode: "onhover" });
        if (o.showBluetooth !== false)
            members.push({ id: "bluetooth", displayMode: "onhover" });
        if (o.showNotifications !== false)
            members.push({ id: "notificationHistory", displayMode: "onhover" });
        return members;
    }
    if (id === "utilButtons" || id === "quickSettings") {
        if (o.screenSnip !== false)
            members.push("screenSnip");
        if (o.colorPicker !== false)
            members.push("colorPicker");
        if (o.darkModeToggle !== false)
            members.push("darkMode");
        if (o.micToggle === true)
            members.push("microphone");
        if (o.performanceProfile === true)
            members.push("powerProfile");
        return members;
    }
    if (id === "systemMonitor") {
        const vis = o.showValue === true ? "value" : "ring";
        const mono = o.useMonospaceFont === false ? false : undefined;
        const make = metricId => {
            const item = { id: metricId, visualization: vis };
            if (mono === false)
                item.useMonospaceFont = false;
            return item;
        };
        if (o.ram !== false)
            members.push(make("memoryUsage"));
        if (o.cpu !== false)
            members.push(make("cpuUsage"));
        if (o.cpuTemp === true)
            members.push(make("cpuTemp"));
        if (o.disk === true)
            members.push(make("diskUsage"));
        if (o.swap === true)
            members.push(make("swapUsage"));
        return members;
    }
    return members;
}

function collapseV8Entry(obj) {
    if (!obj || typeof obj !== "object")
        return obj;
    const keys = Object.keys(obj);
    if (keys.length === 1 && keys[0] === "id" && obj.id !== "capsuleGroup")
        return obj.id;
    return obj;
}

function migrateV8WidgetEntry(raw, isTint, m3) {
    if (typeof raw === "string") {
        const id = V8_ALIASES[raw] || raw;
        return migrateV8WidgetEntry({ id: id }, isTint, m3);
    }
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return null;
    const copy = Object.assign({}, raw);
    const id = V8_ALIASES[String(copy.id || "")] || String(copy.id || "");
    if (!id)
        return null;
    copy.id = id;

    if (id === "systemIcons" || id === "utilButtons" || id === "quickSettings" || id === "systemMonitor") {
        const members = expandV8Bundled(id, copy).map(m => migrateV8WidgetEntry(m, isTint, m3)).filter(m => m !== null);
        const group = { id: "capsuleGroup", members: members };
        if (copy.enabled === false)
            group.enabled = false;
        const styleCarry = ["color", "borderColor", "borderWidth", "textColor", "iconColor", "padding", "verticalInset", "radius", "opacity"];
        for (let k = 0; k < styleCarry.length; k += 1) {
            const sk = styleCarry[k];
            if (copy[sk] !== undefined)
                group[sk] = copy[sk];
        }
        return group;
    }

    if (id === "capsuleGroup") {
        const rawMembers = Array.isArray(copy.members) ? copy.members : [];
        copy.members = rawMembers.map(m => migrateV8WidgetEntry(m, isTint, m3)).filter(m => m !== null);
        return copy;
    }

    if (id === "tray" && copy.chevronEnabled !== undefined) {
        if (copy.chevronEnabled === true && copy.drawerMode === undefined)
            copy.drawerMode = "drawer";
        delete copy.chevronEnabled;
    }
    if (id === "workspaces") {
        if (copy.style === "default")
            copy.style = "end4";
        if (copy.showBadge !== undefined)
            delete copy.showBadge;
        if (m3 && m3.workspaces && typeof m3.workspaces.monochromeIcons === "boolean" && copy.monochromeIcons === undefined && m3.workspaces.monochromeIcons === true)
            copy.monochromeIcons = true;
    }
    if (id === "media") {
        if (copy.showVisualizer !== undefined)
            delete copy.showVisualizer;
        if (isTint && copy.idleMode === undefined)
            copy.idleMode = "avatar";
    }
    if (id === "clock") {
        if (isTint && copy.style === undefined)
            copy.style = "accentPill";
    }
    if (id === "powerButton") {
        if (isTint && copy.style === undefined)
            copy.style = "cookie";
    }
    return collapseV8Entry(copy);
}

// v8: normalize auto->floating/standard, separate->capsule, expand monolithic
// bundled widgets into reversible capsuleGroup containers, and fold visual
// defaults so legacy tint setups preserve identical appearance.
function migrateV8DecoupledBar(config, seed) {
    const bar = config && config.bar;
    if (!bar || typeof bar !== "object" || Array.isArray(bar))
        return false;
    let touched = false;
    const m3 = bar.m3 && typeof bar.m3 === "object" ? bar.m3 : null;
    const entries = Array.isArray(bar.configs) ? bar.configs : [];
    for (let i = 0; i < entries.length; i += 1) {
        const entry = entries[i];
        if (!entry || typeof entry !== "object")
            continue;
        const isTint = entry.tint !== false;
        if (entry.shellMode === "auto") {
            const margin = typeof entry.edgeMargin === "number" ? entry.edgeMargin : 12;
            entry.shellMode = margin > 0 ? "floating" : "standard";
            touched = true;
        }
        if (entry.widgetStyle === "separate") {
            entry.widgetStyle = "capsule";
            touched = true;
        }
        const lanes = entry.lanes;
        if (lanes && typeof lanes === "object") {
            const zoneNames = ["left", "middle", "right"];
            for (let z = 0; z < zoneNames.length; z += 1) {
                const zn = zoneNames[z];
                if (!Array.isArray(lanes[zn]))
                    continue;
                const migrated = [];
                for (let j = 0; j < lanes[zn].length; j += 1) {
                    const next = migrateV8WidgetEntry(lanes[zn][j], isTint, m3);
                    if (next !== null)
                        migrated.push(next);
                }
                if (JSON.stringify(lanes[zn]) !== JSON.stringify(migrated)) {
                    lanes[zn] = migrated;
                    touched = true;
                }
            }
        }
    }
    return touched;
}

// Legacy flat [idle] keys (policyEnabled, lock*, displayOff*, suspend*, dim*,
// pluggedIn) fold into the unified { enabled, fadeDuration, behaviors } model.
function migrateIdleBehaviors(config) {
    const idle = config && config.idle;
    if (!idle || typeof idle !== "object" || Array.isArray(idle))
        return false;

    const legacyKeys = [
        "policyEnabled", "dimEnabled", "dimTimeout", "dimRespectInhibitors", "dimFraction",
        "lockEnabled", "lockTimeout", "lockRespectInhibitors",
        "displayOffEnabled", "displayOffTimeout", "displayOffRespectInhibitors",
        "suspendEnabled", "suspendTimeout", "suspendRespectInhibitors",
        "pluggedIn"
    ];
    let hasLegacy = false;
    for (let i = 0; i < legacyKeys.length; i += 1) {
        if (idle[legacyKeys[i]] !== undefined) {
            hasLegacy = true;
            break;
        }
    }
    if (!hasLegacy)
        return false;

    if (idle.enabled === undefined && typeof idle.policyEnabled === "boolean")
        idle.enabled = idle.policyEnabled;

    if (!Array.isArray(idle.behaviors)) {
        idle.behaviors = [
            {
                id: "lock",
                name: "Lock",
                preset: "lock",
                timeout: Number.isFinite(Number(idle.lockTimeout)) ? Math.max(0, Math.round(Number(idle.lockTimeout))) : 300,
                enabled: typeof idle.lockEnabled === "boolean" ? idle.lockEnabled : true,
                command: [],
                resumeCommand: []
            },
            {
                id: "screenOff",
                name: "Screen Off",
                preset: "screenOff",
                timeout: Number.isFinite(Number(idle.displayOffTimeout)) ? Math.max(0, Math.round(Number(idle.displayOffTimeout))) : 360,
                enabled: typeof idle.displayOffEnabled === "boolean" ? idle.displayOffEnabled : true,
                command: [],
                resumeCommand: []
            },
            {
                id: "lockAndSuspend",
                name: "Lock & Suspend",
                preset: "suspend",
                timeout: Number.isFinite(Number(idle.suspendTimeout)) ? Math.max(0, Math.round(Number(idle.suspendTimeout))) : 900,
                enabled: typeof idle.suspendEnabled === "boolean" ? idle.suspendEnabled : false,
                command: [],
                resumeCommand: []
            }
        ];
    }

    for (let i = 0; i < legacyKeys.length; i += 1) {
        if (idle[legacyKeys[i]] !== undefined)
            delete idle[legacyKeys[i]];
    }
    return true;
}
