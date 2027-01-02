.pragma library

.import "../PersonalizationNormalize.js" as Normalize
.import "../bar/BarGestureActions.js" as GestureActions

var root = null;
var BarDefaults = null;
var BarWidgetDefaults = null;
var ConfigService = null;

function bind(host, barDefaults, barWidgetDefaults, configService) {
    root = host;
    BarDefaults = barDefaults;
    BarWidgetDefaults = barWidgetDefaults;
    ConfigService = configService;
}

function defaultBarLayoutsFor(position) {
    if (position === "left" || position === "right") {
        return {
            left: root.defaultRailLayoutLeft,
            middle: root.defaultRailLayoutMiddle,
            right: root.defaultRailLayoutRight
        };
    }
    return {
        left: root.defaultBarLayoutLeft,
        middle: root.defaultBarLayoutMiddle,
        right: root.defaultBarLayoutRight
    };
}

function defaultBarConfigs() {
    return [
        {
            id: "default",
            name: "Bar",
            enabled: true,
            axes: normalizeBarAxes({}),
            lanes: normalizeConfigLanes({}, undefined, undefined, BarDefaults.DEFAULTS.position),
            monitorOverrides: []
        }
    ];
}

function cloneColorSpec(value, fallback) {
    if (typeof value !== "string")
        return fallback;
    const trimmed = value.trim();
    if (trimmed.length > 32)
        return fallback;
    return trimmed;
}

function normalizedScale(value, fallback, minVal, maxVal) {
    const numeric = Number(value);
    if (!isFinite(numeric))
        return fallback;
    return Math.max(minVal, Math.min(maxVal, Math.round(numeric * 100) / 100));
}

function normalizedFraction(value, fallback) {
    const numeric = Number(value);
    if (!isFinite(numeric))
        return fallback;
    return Math.max(0, Math.min(1, Math.round(numeric * 100) / 100));
}

function normalizedOpacitySentinel(value, fallback) {
    const numeric = Number(value);
    if (!isFinite(numeric))
        return fallback;
    if (numeric < 0)
        return -1;
    return Math.max(0, Math.min(1, Math.round(numeric * 100) / 100));
}

function normalizedFontWeight(value, fallback) {
    const allowed = [-1, 300, 400, 500, 600, 700, 800];
    const numeric = Math.round(Number(value));
    return allowed.indexOf(numeric) !== -1 ? numeric : fallback;
}

function normalizedCapsuleRadius(value) {
    if (value === null || value === undefined || value === "")
        return null;
    const numeric = Number(value);
    if (!isFinite(numeric) || numeric < 0)
        return null;
    return Math.min(80, Math.round(numeric));
}

function normalizeBarAxes(raw) {
    const src = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const d = BarDefaults.DEFAULTS;
    const masterRadius = root.clampedBarInt(src.radius, 0, 80, d.radius);
    const corner = v => root.clampedBarInt(v, 0, 80, masterRadius);
    return {
        // Routing, layer & space reservation
        position: Normalize.normalizedEdgePosition(root.edgePositions, src.position),
        layer: BarDefaults.LAYERS.indexOf(src.layer) !== -1 ? src.layer : d.layer,
        reserveSpace: src.reserveSpace !== false,
        autoHide: src.autoHide === true,
        autoHideSmart: src.autoHideSmart === true,
        autoHideDelay: root.clampedBarInt(src.autoHideDelay, 0, 600000, d.autoHideDelay),
        autoShowDelay: root.clampedBarInt(src.autoShowDelay, 0, 1000, d.autoShowDelay),
        autoHideStrict: src.autoHideStrict === true,
        autoHideReserveSpace: src.autoHideReserveSpace === true,
        superReveal: src.superReveal === true,
        peekOnWorkspaceSwitch: src.peekOnWorkspaceSwitch === true,
        hideOnFullscreen: src.hideOnFullscreen === true,
        hideOnOverview: src.hideOnOverview === true,
        screenList: root.normalizedScreenList(src.screenList),

        // Geometry & margins (zero -1 sentinels)
        thickness: root.clampedBarInt(src.thickness, 10, 120, d.thickness),
        marginEdge: root.clampedBarInt(src.marginEdge, 0, 64, d.marginEdge),
        marginEnds: BarDefaults.parseLengthSpec(src.marginEnds, d.marginEnds),
        marginOppositeEdge: root.clampedBarInt(src.marginOppositeEdge, 0, 64, d.marginOppositeEdge),
        fitContent: src.fitContent === true,
        padding: root.clampedBarInt(src.padding, 0, 80, d.padding),
        widgetSpacing: root.clampedBarInt(src.widgetSpacing, 0, 32, d.widgetSpacing),

        // Scale & typography (Noctalia 2-scale model)
        scale: normalizedScale(src.scale, d.scale, 0.5, 3.0),
        fontScale: normalizedScale(src.fontScale, d.fontScale, 0.5, 3.0),
        fontFamily: typeof src.fontFamily === "string" && src.fontFamily.trim().length <= 128 ? src.fontFamily.trim() : d.fontFamily,
        fontWeight: normalizedFontWeight(src.fontWeight, d.fontWeight),

        // Bar canvas, corners & effects
        splitSections: typeof src.splitSections === "boolean" ? src.splitSections : d.splitSections,
        backgroundOpacity: normalizedOpacitySentinel(src.backgroundOpacity, d.backgroundOpacity),
        surfaceColor: cloneColorSpec(src.surfaceColor, d.surfaceColor) || d.surfaceColor,
        blurEnabled: typeof src.blurEnabled === "boolean" ? src.blurEnabled : d.blurEnabled,
        shadow: src.shadow === true,
        shadowOpacity: normalizedFraction(src.shadowOpacity, d.shadowOpacity),
        radius: masterRadius,
        radiusTopLeft: corner(src.radiusTopLeft),
        radiusTopRight: corner(src.radiusTopRight),
        radiusBottomLeft: corner(src.radiusBottomLeft),
        radiusBottomRight: corner(src.radiusBottomRight),
        concaveEdgeCorners: typeof src.concaveEdgeCorners === "boolean" ? src.concaveEdgeCorners : d.concaveEdgeCorners,
        border: cloneColorSpec(src.border, d.border) || d.border,
        borderWidth: normalizedScale(src.borderWidth, d.borderWidth, 0, 20),
        screenFrame: src.screenFrame === true,
        frameThickness: root.clampedBarInt(src.frameThickness, 4, 32, d.frameThickness),
        frameRadius: root.clampedBarInt(src.frameRadius, 0, 32, d.frameRadius),
        bleedInset: src.bleedInset === true,

        // Widget capsules
        capsule: typeof src.capsule === "boolean" ? src.capsule : d.capsule,
        capsuleJoin: BarDefaults.CAPSULE_JOINS.indexOf(src.capsuleJoin) !== -1 ? src.capsuleJoin : d.capsuleJoin,
        capsuleTint: typeof src.capsuleTint === "boolean" ? src.capsuleTint : d.capsuleTint,
        capsuleThickness: normalizedScale(src.capsuleThickness, d.capsuleThickness, 0.1, 1.0),
        capsuleRadius: normalizedCapsuleRadius(src.capsuleRadius),
        capsuleFill: cloneColorSpec(src.capsuleFill, d.capsuleFill) || d.capsuleFill,
        capsuleForeground: cloneColorSpec(src.capsuleForeground, d.capsuleForeground),
        capsuleBorder: cloneColorSpec(src.capsuleBorder, d.capsuleBorder),
        capsuleBorderWidth: normalizedScale(src.capsuleBorderWidth, d.capsuleBorderWidth, 0, 8),
        capsulePadding: root.clampedBarInt(src.capsulePadding, 0, 48, d.capsulePadding),
        capsuleOpacity: normalizedFraction(src.capsuleOpacity, d.capsuleOpacity),
        widgetColor: cloneColorSpec(src.widgetColor, d.widgetColor),
        widgetIconColor: cloneColorSpec(src.widgetIconColor, d.widgetIconColor),
        hoverHighlight: src.hoverHighlight !== false,
        showTooltip: src.showTooltip !== false,
        hoverPopouts: src.hoverPopouts !== false,
        hoverPopoutDelay: root.clampedBarInt(src.hoverPopoutDelay, 0, 1000, d.hoverPopoutDelay),

        // Dead zone & bar-wide widget actions
        deadZone: Object.assign(BarDefaults.cloneDeadZone(src.deadZone), {
            actions: GestureActions.normalizeActionMap(src.deadZone && src.deadZone.actions)
        }),
        actions: GestureActions.normalizeActionMap(src.actions),

        // Lane overflow defaults
        leftOverflowMode: Normalize.normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, src.leftOverflowMode, d.leftOverflowMode),
        middleOverflowMode: Normalize.normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, src.middleOverflowMode, d.middleOverflowMode),
        rightOverflowMode: Normalize.normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, src.rightOverflowMode, d.rightOverflowMode)
    };
}

// Sparse per-monitor override normalization: stores ONLY explicitly provided keys.
function normalizeMonitorOverrideAxes(raw, baseAxes) {
    const src = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const out = {};
    const keys = Object.keys(src);
    if (keys.length === 0)
        return out;
    const merged = normalizeBarAxes(Object.assign({}, baseAxes || BarDefaults.DEFAULTS, src));
    for (let i = 0; i < keys.length; i += 1) {
        const key = keys[i];
        if (key === "match" || key === "enabled" || key === "lanes" || key === "axes")
            continue;
        if (key === "deadZone") {
            const rawDz = src.deadZone && typeof src.deadZone === "object" && !Array.isArray(src.deadZone) ? src.deadZone : {};
            const dzOut = {};
            Object.keys(rawDz).forEach(dk => {
                if (dk === "actions") {
                    const act = GestureActions.normalizeActionMap(rawDz.actions);
                    if (Object.keys(act).length > 0)
                        dzOut.actions = act;
                } else if (BarDefaults.DEFAULT_DEAD_ZONE[dk] !== undefined) {
                    dzOut[dk] = merged.deadZone[dk];
                }
            });
            if (Object.keys(dzOut).length > 0)
                out.deadZone = dzOut;
            continue;
        }
        if (key === "actions") {
            const act = GestureActions.normalizeActionMap(src.actions);
            if (Object.keys(act).length > 0)
                out.actions = act;
            continue;
        }
        if (BarDefaults.DEFAULTS[key] !== undefined)
            out[key] = merged[key];
    }
    return out;
}

function normalizeMonitorOverrides(rawOverrides, baseAxes, barId) {
    if (!Array.isArray(rawOverrides) || rawOverrides.length === 0)
        return [];
    const seen = [];
    const out = [];
    for (let i = 0; i < rawOverrides.length; i += 1) {
        const item = rawOverrides[i];
        if (!item || typeof item !== "object" || Array.isArray(item))
            continue;
        const match = typeof item.match === "string" ? item.match.trim() : "";
        if (match === "" || seen.indexOf(match) !== -1)
            continue;
        seen.push(match);
        const flat = Object.assign({}, item, item.axes && typeof item.axes === "object" && !Array.isArray(item.axes) ? item.axes : {});
        const entry = {
            match: match,
            axes: normalizeMonitorOverrideAxes(flat, baseAxes)
        };
        if (typeof item.enabled === "boolean")
            entry.enabled = item.enabled;
        if (item.lanes && typeof item.lanes === "object" && !Array.isArray(item.lanes)) {
            const lanes = {};
            let hasAny = false;
            const pos = entry.axes.position || (baseAxes ? baseAxes.position : BarDefaults.DEFAULTS.position);
            ["left", "middle", "right"].forEach(zone => {
                if (Array.isArray(item.lanes[zone])) {
                    lanes[zone] = normalizeLaneEntries(item.lanes[zone], zone, [], barId + ":" + match);
                    hasAny = true;
                }
            });
            if (hasAny)
                entry.lanes = lanes;
            void pos;
        }
        out.push(entry);
    }
    return out;
}

function tokenMatchesWordBoundary(haystack, needle) {
    const h = String(haystack || "").toLowerCase();
    const n = String(needle || "").trim().toLowerCase();
    if (!h || !n)
        return false;
    const escaped = n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const re = new RegExp("(^|[^a-z0-9])" + escaped + "([^a-z0-9]|$)");
    return re.test(h);
}

// Output selector matching (Noctalia v5 outputMatchesSelector): exact connector
// name first, then word-boundary token match against model / description.
function outputMatchesSelector(match, screen) {
    const selector = typeof match === "string" ? match.trim() : "";
    if (!selector || !screen)
        return false;
    const name = typeof screen === "string" ? screen : String(screen.name || "");
    if (name !== "" && name === selector)
        return true;
    if (typeof screen === "object") {
        if (tokenMatchesWordBoundary(screen.model, selector))
            return true;
        if (tokenMatchesWordBoundary(screen.description, selector))
            return true;
    }
    return false;
}

function findMonitorOverride(barConfig, matchOrScreen) {
    const overrides = barConfig && Array.isArray(barConfig.monitorOverrides) ? barConfig.monitorOverrides : [];
    if (overrides.length === 0 || !matchOrScreen)
        return null;
    if (typeof matchOrScreen === "string") {
        for (let i = 0; i < overrides.length; i += 1) {
            if (overrides[i].match === matchOrScreen)
                return overrides[i];
        }
    }
    for (let i = 0; i < overrides.length; i += 1) {
        if (outputMatchesSelector(overrides[i].match, matchOrScreen))
            return overrides[i];
    }
    return null;
}

function mergeAxesWithOverride(baseAxes, ovrAxes) {
    if (!ovrAxes || typeof ovrAxes !== "object")
        return baseAxes;
    const keys = Object.keys(ovrAxes);
    if (keys.length === 0)
        return baseAxes;
    const merged = Object.assign({}, baseAxes);
    for (let i = 0; i < keys.length; i += 1) {
        const key = keys[i];
        if (key === "deadZone" && ovrAxes.deadZone && typeof ovrAxes.deadZone === "object") {
            const dz = BarDefaults.cloneDeadZone(baseAxes.deadZone);
            Object.keys(ovrAxes.deadZone).forEach(dk => {
                if (dk === "actions")
                    dz.actions = Object.assign({}, dz.actions, ovrAxes.deadZone.actions);
                else
                    dz[dk] = ovrAxes.deadZone[dk];
            });
            merged.deadZone = dz;
        } else if (key === "actions" && ovrAxes.actions && typeof ovrAxes.actions === "object") {
            merged.actions = Object.assign({}, baseAxes.actions || {}, ovrAxes.actions);
        } else {
            merged[key] = ovrAxes[key];
        }
    }
    return merged;
}

function resolveBarConfigForScreen(barConfig, screen) {
    if (!barConfig)
        return null;
    const ovr = findMonitorOverride(barConfig, screen);
    if (!ovr)
        return barConfig;
    const lanes = {
        left: (ovr.lanes && Array.isArray(ovr.lanes.left)) ? ovr.lanes.left : barConfig.lanes.left,
        middle: (ovr.lanes && Array.isArray(ovr.lanes.middle)) ? ovr.lanes.middle : barConfig.lanes.middle,
        right: (ovr.lanes && Array.isArray(ovr.lanes.right)) ? ovr.lanes.right : barConfig.lanes.right
    };
    return {
        id: barConfig.id,
        name: barConfig.name,
        enabled: typeof ovr.enabled === "boolean" ? ovr.enabled : (barConfig.enabled !== false),
        axes: mergeAxesWithOverride(barConfig.axes, ovr.axes),
        lanes: lanes,
        monitorOverrides: barConfig.monitorOverrides,
        activeMonitorOverride: ovr.match
    };
}

function normalizeBarConfigs(rawConfigs) {
    const source = Array.isArray(rawConfigs) && rawConfigs.length > 0 ? rawConfigs : [{}];
    const seenIds = [];
    const usedSingletons = [];
    const out = [];
    for (let index = 0; index < source.length; index += 1) {
        const bar = source[index] && typeof source[index] === "object" && !Array.isArray(source[index]) ? source[index] : {};
        let id = typeof bar.id === "string" && bar.id !== "" ? bar.id : "";
        if (id === "" || seenIds.indexOf(id) !== -1) {
            let serial = index + 1;
            let candidate = serial === 1 ? "default" : "bar" + serial;
            while (seenIds.indexOf(candidate) !== -1 || candidate === id) {
                serial += 1;
                candidate = "bar" + serial;
            }
            id = candidate;
        }
        seenIds.push(id);
        const rawLanes = bar.lanes && typeof bar.lanes === "object" && !Array.isArray(bar.lanes) ? bar.lanes : {};
        const axes = normalizeBarAxes(bar);
        out.push({
            id: id,
            name: typeof bar.name === "string" && bar.name !== "" ? bar.name : "Bar",
            enabled: bar.enabled !== false,
            axes: axes,
            lanes: normalizeConfigLanes(rawLanes, usedSingletons, id, axes.position),
            monitorOverrides: normalizeMonitorOverrides(bar.monitorOverrides, axes, id)
        });
    }
    return out.length > 0 ? out : root.defaultBarConfigs();
}

function normalizeConfigLanes(rawLanes, sharedSingletons, barId, position) {
    const usedSingletons = sharedSingletons || [];
    const scope = barId !== undefined && barId !== "" ? barId : "default";
    const defaults = root.defaultBarLayoutsFor(position);
    const lanes = {};
    ["left", "middle", "right"].forEach(zone => {
        const raw = rawLanes && Array.isArray(rawLanes[zone]) ? rawLanes[zone] : defaults[zone];
        lanes[zone] = normalizeLaneEntries(raw, zone, usedSingletons, scope);
    });
    return lanes;
}

function normalizeSingleEntry(raw, uidString, usedSingletons, scope, zone, isNested) {
    let widgetId;
    let enabled = true;
    let overrides = {};
    let rawMembers = null;
    if (raw && typeof raw === "object") {
        widgetId = raw.widgetId !== undefined ? raw.widgetId : raw.id;
        enabled = raw.enabled !== false;
        rawMembers = Array.isArray(raw.members) ? raw.members : null;
        const flat = {};
        Object.keys(raw).forEach(key => {
            if (key !== "id" && key !== "widgetId" && key !== "enabled" && key !== "overrides" && key !== "uid" && key !== "members")
                flat[key] = raw[key];
        });
        const enveloped = raw.overrides && typeof raw.overrides === "object" && !Array.isArray(raw.overrides) ? raw.overrides : {};
        Object.assign(overrides, flat, enveloped);
        delete overrides.members;
        if (overrides.actions !== undefined)
            overrides.actions = GestureActions.normalizeActionMap(overrides.actions);
    } else {
        widgetId = raw;
    }
    const normalizedId = String(widgetId ?? "");
    if (normalizedId === "capsuleGroup") {
        if (isNested)
            return null;
        const srcMembers = rawMembers || [];
        const members = [];
        for (let m = 0; m < srcMembers.length; m += 1) {
            const mem = normalizeSingleEntry(srcMembers[m], uidString + ".m" + m, usedSingletons, scope, zone, true);
            if (mem)
                members.push(mem);
        }
        const groupUid = (raw && typeof raw === "object" && typeof raw.uid === "string" && raw.uid !== "") ? raw.uid : ("capsuleGroup@" + scope + "." + zone + uidString);
        return {
            widgetId: "capsuleGroup",
            uid: groupUid,
            enabled: enabled,
            overrides: overrides,
            members: members
        };
    }
    if (!BarWidgetDefaults.isKnownId(normalizedId))
        return null;
    if (BarWidgetDefaults.SINGLETON_IDS.indexOf(normalizedId) !== -1) {
        if (isNested)
            return null;
        if (usedSingletons.indexOf(normalizedId) !== -1)
            return null;
        usedSingletons.push(normalizedId);
    }
    const leafUid = (raw && typeof raw === "object" && typeof raw.uid === "string" && raw.uid !== "") ? raw.uid : (normalizedId + "@" + scope + "." + zone + uidString);
    return {
        widgetId: normalizedId,
        uid: leafUid,
        enabled: enabled,
        overrides: overrides
    };
}

function normalizeLaneEntries(rawLane, zone, usedSingletons, barScope) {
    const source = Array.isArray(rawLane) ? rawLane : [];
    const scope = barScope !== undefined && barScope !== "" ? barScope : "default";
    const entries = [];
    for (let index = 0; index < source.length; index += 1) {
        const entry = normalizeSingleEntry(source[index], String(index), usedSingletons, scope, zone, false);
        if (entry)
            entries.push(entry);
    }
    return entries;
}

function sameJsonValue(a, b) {
    if (a === b)
        return true;
    if (typeof a !== "object" || typeof b !== "object" || a === null || b === null)
        return false;
    return JSON.stringify(a) === JSON.stringify(b);
}

function serializeBarEntry(entry) {
    const isGroup = entry.widgetId === "capsuleGroup";
    const overrides = entry.overrides || {};
    const keys = Object.keys(overrides).filter(key => {
        if (key === "members")
            return false;
        const val = overrides[key];
        const dflt = BarWidgetDefaults.option(entry.widgetId, null, key);
        if (key === "actions")
            return val && typeof val === "object" && Object.keys(val).length > 0;
        return !sameJsonValue(val, dflt);
    }).sort();
    if (!isGroup && entry.enabled !== false && keys.length === 0)
        return entry.widgetId;
    const out = { id: entry.widgetId };
    if (entry.enabled === false)
        out.enabled = false;
    keys.forEach(key => {
        out[key] = overrides[key];
    });
    if (isGroup)
        out.members = (Array.isArray(entry.members) ? entry.members : []).map(serializeBarEntry);
    return out;
}

function serializeDeadZoneSparse(dz, dflt) {
    const out = {};
    const keys = Object.keys(dflt).sort();
    for (let i = 0; i < keys.length; i += 1) {
        const k = keys[i];
        const val = dz ? dz[k] : undefined;
        if (k === "actions") {
            const norm = GestureActions.normalizeActionMap(val);
            if (Object.keys(norm).length > 0)
                out.actions = norm;
        } else if (val !== undefined && val !== dflt[k]) {
            out[k] = val;
        }
    }
    return out;
}

function serializeMonitorOverride(ovr) {
    const out = { match: ovr.match };
    if (typeof ovr.enabled === "boolean")
        out.enabled = ovr.enabled;
    const axes = ovr.axes || {};
    Object.keys(axes).sort().forEach(key => {
        if (key === "deadZone") {
            const dz = serializeDeadZoneSparse(axes.deadZone, {});
            if (Object.keys(dz).length > 0)
                out.deadZone = dz;
        } else if (key === "actions") {
            const act = GestureActions.normalizeActionMap(axes.actions);
            if (Object.keys(act).length > 0)
                out.actions = act;
        } else if (axes[key] !== undefined) {
            out[key] = axes[key];
        }
    });
    if (ovr.lanes && typeof ovr.lanes === "object") {
        const lanes = {};
        ["left", "middle", "right"].forEach(zone => {
            if (Array.isArray(ovr.lanes[zone]))
                lanes[zone] = ovr.lanes[zone].map(serializeBarEntry);
        });
        if (Object.keys(lanes).length > 0)
            out.lanes = lanes;
    }
    return out;
}

function sparseBarConfigs() {
    const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
    if (configs.length === 0)
        return null;
    const rederived = root.normalizeBarConfigs(ConfigService.declarativeSection("bar.configs", []));
    if (barConfigsEqual(rederived, configs))
        return null;
    const fallback = root.defaultBarConfigs()[0];
    return configs.map(truth => sparseBarConfigEntry(truth, fallback));
}

function barConfigsEqual(left, right) {
    const a = Array.isArray(left) ? left : [];
    const b = Array.isArray(right) ? right : [];
    if (a.length !== b.length)
        return false;
    for (let index = 0; index < a.length; ++index) {
        if (!barEntriesEqual(a[index], b[index]))
            return false;
    }
    return true;
}

function barEntriesEqual(left, right) {
    if (!left || !right || left.id !== right.id || left.name !== right.name || (left.enabled === false) !== (right.enabled === false))
        return false;
    const keys = Object.keys(BarDefaults.DEFAULTS);
    for (let index = 0; index < keys.length; ++index) {
        const key = keys[index];
        if (!sameJsonValue(left.axes[key], right.axes[key]))
            return false;
    }
    const zones = ["left", "middle", "right"];
    for (let zoneIndex = 0; zoneIndex < zones.length; ++zoneIndex) {
        const zone = zones[zoneIndex];
        const mine = (left.lanes[zone] || []).map(serializeBarEntry);
        const theirs = (right.lanes[zone] || []).map(serializeBarEntry);
        if (JSON.stringify(mine) !== JSON.stringify(theirs))
            return false;
    }
    const ovrL = (left.monitorOverrides || []).map(serializeMonitorOverride);
    const ovrR = (right.monitorOverrides || []).map(serializeMonitorOverride);
    return JSON.stringify(ovrL) === JSON.stringify(ovrR);
}

function sparseBarConfigEntry(truth, fallback) {
    const axes = {};
    Object.keys(BarDefaults.DEFAULTS).sort().forEach(key => {
        const mine = truth.axes[key];
        const dflt = fallback.axes[key];
        if (key === "deadZone") {
            const dz = serializeDeadZoneSparse(mine, dflt);
            if (Object.keys(dz).length > 0)
                axes.deadZone = dz;
            return;
        }
        if (key === "actions") {
            const act = GestureActions.normalizeActionMap(mine);
            if (Object.keys(act).length > 0)
                axes.actions = act;
            return;
        }
        if (!sameJsonValue(mine, dflt))
            axes[key] = mine;
    });
    const laneDefaults = root.defaultBarLayoutsFor(truth.axes.position);
    const lanes = {};
    ["left", "middle", "right"].forEach(zone => {
        const mine = truth.lanes[zone].map(serializeBarEntry);
        const dflt = normalizeLaneEntries(laneDefaults[zone], zone, [], truth.id).map(serializeBarEntry);
        if (JSON.stringify(mine) !== JSON.stringify(dflt))
            lanes[zone] = mine;
    });
    const out = { id: truth.id };
    if (truth.name !== fallback.name)
        out.name = truth.name;
    if (truth.enabled === false)
        out.enabled = false;
    Object.assign(out, axes);
    if (Object.keys(lanes).length > 0)
        out.lanes = lanes;
    const ovr = Array.isArray(truth.monitorOverrides) ? truth.monitorOverrides : [];
    if (ovr.length > 0)
        out.monitorOverrides = ovr.map(serializeMonitorOverride);
    return out;
}
