.pragma library

var root = null;
var BarDefaults = null;
var BarWidgetDefaults = null;
var ConfigService = null;
var FontService = null;
var Paths = null;
var SidebarPolicy = null;

function bind(host, barDefaults, barWidgetDefaults, configService, fontService, paths, sidebarPolicy) {
    root = host;
    BarDefaults = barDefaults;
    BarWidgetDefaults = barWidgetDefaults;
    ConfigService = configService;
    FontService = fontService;
    Paths = paths;
    SidebarPolicy = sidebarPolicy;
}

function normalizedBezier(value) { return root.normalizedBezier(value); }

function normalizedBoundedInt(value, fallback, minimum, maximum) { return root.normalizedBoundedInt(value, fallback, minimum, maximum); }

function normalizedBoundedReal(value, fallback, minimum, maximum) { return root.normalizedBoundedReal(value, fallback, minimum, maximum); }

function normalizedDurationMs(value, fallback) { return root.normalizedDurationMs(value, fallback); }

function normalizedEasingMode(value) { return root.normalizedEasingMode(value); }

function normalizedEdgePosition(value) { return root.normalizedEdgePosition(value); }

function normalizedFillModeMap(value, options) { return root.normalizedFillModeMap(value, options); }

function normalizedIncluded(value) { return root.normalizedIncluded(value); }

function normalizedMatugenTemplates(value) { return root.normalizedMatugenTemplates(value); }

function normalizedOption(options, value, fallback) { return root.normalizedOption(options, value, fallback); }

function normalizedStringMap(value, defaults, normalize) { return root.normalizedStringMap(value, defaults, normalize); }

function normalizedTransition(value) { return root.normalizedTransition(value); }

    function defaultBarLayoutsFor(position) {
        if (position === "left" || position === "right")
            return {
                left: root.defaultRailLayoutLeft,
                middle: root.defaultRailLayoutMiddle,
                right: root.defaultRailLayoutRight
            };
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
                axes: root.normalizeBarAxes({}),
                lanes: root.normalizeConfigLanes({}, undefined, undefined, BarDefaults.DEFAULTS.position)
            }
        ];
    }

    function normalizeBarConfigs(rawConfigs) {
        const source = Array.isArray(rawConfigs) && rawConfigs.length > 0 ? rawConfigs : [
            {}
        ];
        const seenIds = [];
        const usedSingletons = [];
        const out = [];
        for (let index = 0; index < source.length; index += 1) {
            const bar = source[index] && typeof source[index] === "object" && !Array.isArray(source[index]) ? source[index] : {};
            let id = typeof bar.id === "string" && bar.id !== "" ? bar.id : "";
            if (id === "" || seenIds.indexOf(id) !== -1) {
                // Deterministic free id: same file, same ids, every load.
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
            out.push({
                id: id,
                name: typeof bar.name === "string" && bar.name !== "" ? bar.name : "Bar",
                enabled: bar.enabled !== false,
                axes: root.normalizeBarAxes(bar),
                lanes: root.normalizeConfigLanes(rawLanes, usedSingletons, id, root.normalizedEdgePosition(bar.position))
            });
        }
        return out.length > 0 ? out : root.defaultBarConfigs();
    }

    function normalizeBarAxes(raw) {
        const d = BarDefaults.DEFAULTS;
        const scaled = (value, fallback) => {
            const numeric = Number(value);
            return isFinite(numeric) ? Math.max(0.5, Math.min(2.0, Math.round(numeric * 100) / 100)) : fallback;
        };
        const fraction = (value, fallback) => {
            const numeric = Number(value);
            return isFinite(numeric) ? Math.max(0, Math.min(1, numeric)) : fallback;
        };
        const edgeVal = root.normalizedBoundedInt(raw.edgeMargin, d.edgeMargin, 0, 48);
        const resolvedShellMode = BarDefaults.SHELL_MODES.indexOf(raw.shellMode) !== -1 ? raw.shellMode : d.shellMode;
        const rawWidgetStyle = raw.widgetStyle;
        return {
            position: normalizedEdgePosition(raw.position),
            autoHide: raw.autoHide === true,
            nonExclusive: raw.nonExclusive === true,
            screenList: root.normalizedScreenList(raw.screenList),
            shellMode: resolvedShellMode,
            frameThickness: root.clampedBarInt(raw.frameThickness, 4, 32, d.frameThickness),
            frameRadius: root.clampedBarInt(raw.frameRadius, 0, 32, d.frameRadius),
            outerCorners: raw.outerCorners !== false,
            shadowEnabled: raw.shadowEnabled === true,
            shadowOpacity: fraction(raw.shadowOpacity, d.shadowOpacity),
            backplate: typeof raw.backplate === "boolean" ? raw.backplate : d.backplate,
            lanePill: typeof raw.lanePill === "boolean" ? raw.lanePill : d.lanePill,
            tint: typeof raw.tint === "boolean" ? raw.tint : d.tint,
            widgetStyle: BarDefaults.WIDGET_STYLES.indexOf(rawWidgetStyle) !== -1 ? rawWidgetStyle : d.widgetStyle,
            capsuleRadius: BarDefaults.CAPSULE_RADII.indexOf(raw.capsuleRadius) !== -1 ? raw.capsuleRadius : d.capsuleRadius,
            widgetRadius: root.clampedBarSentinelInt(raw.widgetRadius, d.widgetRadius, 0, 32),
            groupColor: BarDefaults.isCustomColor(String(raw.groupColor || "")) ? String(raw.groupColor) : normalizedOption(root.barGroupColorOptions, raw.groupColor, d.groupColor),
            barThickness: root.clampedBarInt(raw.barThickness, 20, 64, d.barThickness),
            verticalThickness: root.clampedBarInt(raw.verticalThickness, 20, 64, d.verticalThickness),
            edgeMargin: edgeVal,
            innerMargin: root.normalizedBoundedInt(raw.innerMargin, d.innerMargin, 0, 48),
            sideMargin: root.clampedBarSentinelInt(raw.sideMargin, d.sideMargin, 0, 96),
            sideMarginPercent: root.normalizedBoundedInt(raw.sideMarginPercent, 0, 0, 49),
            lengthMode: BarDefaults.LENGTH_MODES.indexOf(raw.lengthMode) !== -1 ? raw.lengthMode : d.lengthMode,
            spacing: root.clampedBarSentinelInt(raw.spacing, -1, 0, 64),
            innerPadding: root.clampedBarSentinelInt(raw.innerPadding, -1, 0, 64),
            widgetPadding: root.clampedBarSentinelInt(raw.widgetPadding, -1, 0, 32),
            squareCorners: raw.squareCorners === true,
            radius: root.clampedBarSentinelInt(raw.radius, -1, 0, 32),
            fontScale: scaled(raw.fontScale, 1),
            iconScale: scaled(raw.iconScale, 1),
            fontFamily: typeof raw.fontFamily === "string" && raw.fontFamily.trim().length <= 128 ? raw.fontFamily.trim() : d.fontFamily,
            fontWeight: [-1, 300, 400, 500, 600, 700, 800].indexOf(Math.round(Number(raw.fontWeight))) !== -1 ? Math.round(Number(raw.fontWeight)) : d.fontWeight,
            barOpacity: fraction(raw.barOpacity, d.barOpacity),
            blurEnabled: typeof raw.blurEnabled === "boolean" ? raw.blurEnabled : d.blurEnabled,
            surfaceColor: typeof raw.surfaceColor === "string" && raw.surfaceColor.length <= 32 ? raw.surfaceColor : "default",
            surfaceTransparency: raw.surfaceTransparency === -1 ? -1 : fraction(raw.surfaceTransparency, -1),
            borderEnabled: raw.borderEnabled === true,
            borderColor: typeof raw.borderColor === "string" && raw.borderColor !== "" ? raw.borderColor : "outlineVariant",
            borderOpacity: fraction(raw.borderOpacity, 1),
            borderThickness: root.clampedBarInt(raw.borderThickness, 0, 4, 1),
            widgetTransparency: fraction(raw.widgetTransparency, 1),
            capsuleVerticalInset: root.clampedBarInt(raw.capsuleVerticalInset, 0, 12, d.capsuleVerticalInset),
            widgetTextColor: typeof raw.widgetTextColor === "string" && raw.widgetTextColor.length > 0 && raw.widgetTextColor.length <= 32 ? raw.widgetTextColor : d.widgetTextColor,
            widgetOutlineEnabled: raw.widgetOutlineEnabled === true,
            widgetOutlineColor: typeof raw.widgetOutlineColor === "string" && raw.widgetOutlineColor !== "" ? raw.widgetOutlineColor : "outline",
            widgetOutlineOpacity: fraction(raw.widgetOutlineOpacity, 1),
            widgetOutlineThickness: root.clampedBarInt(raw.widgetOutlineThickness, 0, 4, 1),
            hoverHighlight: raw.hoverHighlight !== false,
            leftScrollAction: BarDefaults.SCROLL_ACTIONS.indexOf(raw.leftScrollAction) !== -1 ? raw.leftScrollAction : d.leftScrollAction,
            rightScrollAction: BarDefaults.SCROLL_ACTIONS.indexOf(raw.rightScrollAction) !== -1 ? raw.rightScrollAction : d.rightScrollAction,
            showScrollHints: raw.showScrollHints !== false,
            reverseScroll: raw.reverseScroll === true,
            scrollWrap: raw.scrollWrap !== false,
            middleClickAction: BarDefaults.CLICK_ACTIONS.indexOf(raw.middleClickAction) !== -1 ? raw.middleClickAction : "none",
            middleClickCommand: root.normalizedBarCommandList(raw.middleClickCommand),
            rightClickAction: BarDefaults.CLICK_ACTIONS.indexOf(raw.rightClickAction) !== -1 ? raw.rightClickAction : "none",
            rightClickCommand: root.normalizedBarCommandList(raw.rightClickCommand),
            // D4d behavior axes: every clamp accepts the default through the
            // same door (load or setter), and the hover-popout default is
            // opt-OUT (`!== false`) because the pre-D4d behavior was
            // hover-opens.
            autoHideDelay: root.clampedBarInt(raw.autoHideDelay, 0, 2000, 0),
            autoShowDelay: root.clampedBarInt(raw.autoShowDelay, 0, 1000, 0),
            autoHideStrict: raw.autoHideStrict === true,
            autoHideSmart: raw.autoHideSmart === true,
            pushWindows: raw.pushWindows === true,
            superReveal: raw.superReveal === true,
            peekOnWorkspaceSwitch: raw.peekOnWorkspaceSwitch === true,
            hideOnFullscreen: raw.hideOnFullscreen === true,
            hideOnOverview: raw.hideOnOverview === true,
            bleedInset: raw.bleedInset === true,
            clickThrough: raw.clickThrough === true,
            hoverPopouts: raw.hoverPopouts !== false,
            hoverPopoutDelay: root.clampedBarInt(raw.hoverPopoutDelay, 0, 1000, 150),
            leftOverflowMode: normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, raw.leftOverflowMode, "auto"),
            middleOverflowMode: normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, raw.middleOverflowMode, "auto"),
            rightOverflowMode: normalizedOption(BarDefaults.LANE_OVERFLOW_MODES, raw.rightOverflowMode, "auto")
        };
    }

    function normalizeConfigLanes(rawLanes, sharedSingletons, barId, position) {
        const usedSingletons = sharedSingletons || [];
        const scope = barId !== undefined && barId !== "" ? barId : "default";
        const defaults = root.defaultBarLayoutsFor(position);
        const lanes = {};
        ["left", "middle", "right"].forEach(zone => {
            // Missing lane -> the orientation's default lane (D4g 批四); an
            // explicitly empty lane stays empty.
            const raw = rawLanes && Array.isArray(rawLanes[zone]) ? rawLanes[zone] : defaults[zone];
            lanes[zone] = root.normalizeLaneEntries(raw, zone, usedSingletons, scope);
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
                const rawMem = srcMembers[m];
                const mem = root.normalizeSingleEntry(rawMem, uidString + ".m" + m, usedSingletons, scope, zone, true);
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
            const entry = root.normalizeSingleEntry(source[index], String(index), usedSingletons, scope, zone, false);
            if (entry)
                entries.push(entry);
        }
        return entries;
    }

    function serializeBarEntry(entry) {
        const isGroup = entry.widgetId === "capsuleGroup";
        const overrides = entry.overrides || {};
        const keys = Object.keys(overrides).filter(key => key !== "members" && overrides[key] !== BarWidgetDefaults.option(entry.widgetId, null, key)).sort();
        if (!isGroup && entry.enabled !== false && keys.length === 0)
            return entry.widgetId;
        const out = {
            id: entry.widgetId
        };
        if (entry.enabled === false)
            out.enabled = false;
        keys.forEach(key => {
            out[key] = overrides[key];
        });
        if (isGroup)
            out.members = (Array.isArray(entry.members) ? entry.members : []).map(root.serializeBarEntry);
        return out;
    }

    function sparseBarConfigs() {
        const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
        if (configs.length === 0)
            return null;
        const rederived = root.normalizeBarConfigs(ConfigService.declarativeSection("bar.configs", []));
        if (root.barConfigsEqual(rederived, configs))
            return null;
        const fallback = root.defaultBarConfigs()[0];
        return configs.map(truth => root.sparseBarConfigEntry(truth, fallback));
    }

    function barConfigsEqual(left, right) {
        const a = Array.isArray(left) ? left : [];
        const b = Array.isArray(right) ? right : [];
        if (a.length !== b.length)
            return false;
        for (let index = 0; index < a.length; ++index) {
            if (!root.barEntriesEqual(a[index], b[index]))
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
            const lv = left.axes[key];
            const rv = right.axes[key];
            const same = Array.isArray(lv) ? JSON.stringify(lv) === JSON.stringify(rv) : lv === rv;
            if (!same)
                return false;
        }
        const zones = ["left", "middle", "right"];
        for (let zoneIndex = 0; zoneIndex < zones.length; ++zoneIndex) {
            const zone = zones[zoneIndex];
            const mine = (left.lanes[zone] || []).map(root.serializeBarEntry);
            const theirs = (right.lanes[zone] || []).map(root.serializeBarEntry);
            if (JSON.stringify(mine) !== JSON.stringify(theirs))
                return false;
        }
        return true;
    }

    function sparseBarConfigEntry(truth, fallback) {
        // Axes: only deviations from the factory table persist (sorted for
        // stable diffs); screenList compares by content.
        const axes = {};
        Object.keys(BarDefaults.DEFAULTS).sort().forEach(key => {
            const mine = truth.axes[key];
            const dflt = fallback.axes[key];
            const same = Array.isArray(mine) ? JSON.stringify(mine) === JSON.stringify(dflt) : mine === dflt;
            if (!same)
                axes[key] = mine;
        });
        // Lane defaults are orientation-aware (D4g 批四): the compare asks
        // for THIS entry's defaults — a factory-equal rail zone must not
        // persist the whole lane set.
        const laneDefaults = root.defaultBarLayoutsFor(truth.axes.position);
        const lanes = {};
        ["left", "middle", "right"].forEach(zone => {
            const mine = truth.lanes[zone].map(root.serializeBarEntry);
            const dflt = root.normalizeLaneEntries(laneDefaults[zone], zone, [], truth.id).map(root.serializeBarEntry);
            if (JSON.stringify(mine) !== JSON.stringify(dflt))
                lanes[zone] = mine;
        });
        const out = {
            id: truth.id
        };
        if (truth.name !== fallback.name)
            out.name = truth.name;
        if (truth.enabled === false)
            out.enabled = false;
        Object.assign(out, axes);
        if (Object.keys(lanes).length > 0)
            out.lanes = lanes;
        return out;
    }

    function barConfigById(id) {
        if (id === "" || !Array.isArray(root.barConfigs))
            return null;
        for (let index = 0; index < root.barConfigs.length; index += 1) {
            if (root.barConfigs[index].id === id)
                return root.barConfigs[index];
        }
        return null;
    }

    function activeBarConfig() {
        const selected = root.barConfigById(root.selectedBarId);
        if (selected)
            return selected;
        if (Array.isArray(root.barConfigs) && root.barConfigs.length > 0)
            return root.barConfigs[0];
        return root.defaultBarConfigs()[0];
    }

    function laneEntries(zone) {
        const config = root.activeBarConfig();
        return config.lanes[root.canonicalZone(zone)] || [];
    }

    function laneIds(zone) {
        return root.laneEntries(zone).map(entry => entry.widgetId);
    }

    function barLayoutEnabledIds(zone) {
        return root.laneEntries(zone).filter(entry => entry.enabled !== false).map(entry => entry.widgetId);
    }

    function anyBarUsesWidget(widgetId) {
        const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
        const hasMatch = entry => {
            if (!entry)
                return false;
            if (entry.widgetId === widgetId)
                return true;
            if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members))
                return entry.members.some(mem => mem && mem.widgetId === widgetId);
            return false;
        };
        for (let c = 0; c < configs.length; c += 1) {
            const lanes = configs[c].lanes || {};
            const zones = Object.keys(lanes);
            for (let z = 0; z < zones.length; z += 1) {
                const lane = lanes[zones[z]];
                if (Array.isArray(lane) && lane.some(hasMatch))
                    return true;
            }
        }
        return false;
    }

    function islandEntry() {
        const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
        for (let c = 0; c < configs.length; c += 1) {
            const lanes = configs[c].lanes || {};
            for (const zone of ["left", "middle", "right"]) {
                const lane = lanes[zone];
                if (!Array.isArray(lane))
                    continue;
                for (let i = 0; i < lane.length; i += 1) {
                    if (lane[i].widgetId === "island")
                        return lane[i];
                }
            }
        }
        return null;
    }

    function capsuleMembers(entry) {
        const raw = entry && typeof entry === "object" ? entry.members : null;
        if (!raw || raw.length === undefined || typeof raw === "string")
            return [];
        const out = [];
        for (let i = 0; i < raw.length; i += 1)
            out.push(raw[i]);
        return out;
    }

    function barConfigsForLookup() {
        if (Array.isArray(root.barConfigs) && root.barConfigs.length > 0)
            return root.barConfigs;
        const current = root.activeBarConfig();
        return current ? [current] : [];
    }

    function barConfigIdForUid(uid) {
        const configs = root.barConfigsForLookup();
        for (let c = 0; c < configs.length; c += 1) {
            const config = configs[c];
            if (!config || !config.lanes)
                continue;
            let found = false;
            ["left", "middle", "right"].forEach(zone => {
                (config.lanes[zone] || []).forEach(entry => {
                    if (entry.uid === uid)
                        found = true;
                    if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members) && entry.members.some(mem => mem && mem.uid === uid))
                        found = true;
                });
            });
            if (found)
                return config.id;
        }
        return "";
    }

    function withBarConfigForUid(uid, mutator) {
        const barId = root.barConfigIdForUid(String(uid || ""));
        if (barId === "")
            return false;
        return root.withBarConfig(barId, mutator);
    }

    function barEntryZone(uid) {
        const configs = root.barConfigsForLookup();
        for (let c = 0; c < configs.length; c += 1) {
            const config = configs[c];
            if (!config || !config.lanes)
                continue;
            const zones = ["left", "middle", "right"];
            for (let z = 0; z < zones.length; z += 1) {
                const lane = config.lanes[zones[z]] || [];
                for (let i = 0; i < lane.length; i += 1) {
                    const entry = lane[i];
                    if (entry.uid === uid)
                        return zones[z];
                    if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members) && entry.members.some(mem => mem && mem.uid === uid))
                        return zones[z];
                }
            }
        }
        return "";
    }

    function barEntryByUid(uid, barId) {
        const configs = barId ? [root.barConfigById(String(barId))] : root.barConfigsForLookup();
        for (let c = 0; c < configs.length; c += 1) {
            const config = configs[c];
            if (!config || !config.lanes)
                continue;
            const zones = ["left", "middle", "right"];
            for (let z = 0; z < zones.length; z += 1) {
                const lane = config.lanes[zones[z]] || [];
                for (let i = 0; i < lane.length; i += 1) {
                    const entry = lane[i];
                    if (entry.uid === uid)
                        return entry;
                    if (entry.widgetId === "capsuleGroup") {
                        const members = root.capsuleMembers(entry);
                        for (let m = 0; m < members.length; m += 1) {
                            if (members[m].uid === uid)
                                return members[m];
                        }
                    }
                }
            }
        }
        return null;
    }

    function barEntryParentGroupUid(uid, barId) {
        const configs = barId ? [root.barConfigById(String(barId))] : root.barConfigsForLookup();
        for (let c = 0; c < configs.length; c += 1) {
            const config = configs[c];
            if (!config || !config.lanes)
                continue;
            const zones = ["left", "middle", "right"];
            for (let z = 0; z < zones.length; z += 1) {
                const lane = config.lanes[zones[z]] || [];
                for (let i = 0; i < lane.length; i += 1) {
                    const entry = lane[i];
                    if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members)) {
                        if (entry.members.some(mem => mem && mem.uid === uid))
                            return entry.uid;
                    }
                }
            }
        }
        return "";
    }

    function canonicalZone(zone) {
        if (zone === "middle" || zone === "center")
            return "middle";
        if (zone === "right" || zone === "trailing")
            return "right";
        return "left";
    }

    function withBarConfigs(mutator) {
        return root.withBarConfig(root.activeBarConfig().id, mutator);
    }

    function withBarConfig(barId, mutator) {
        const next = JSON.parse(JSON.stringify(Array.isArray(root.barConfigs) && root.barConfigs.length > 0 ? root.barConfigs : [root.activeBarConfig()]));
        let index = -1;
        for (let i = 0; i < next.length; i += 1) {
            if (next[i].id === barId) {
                index = i;
                break;
            }
        }
        if (index === -1)
            return false;
        const changed = mutator(next[index], next);
        if (changed) {
            root.barConfigs = next;
            root.save();
        }
        return changed;
    }

    function singletonIdsInUse(configs, exceptConfig, exceptZone) {
        const used = [];
        const zones = ["left", "middle", "right"];
        (configs || []).forEach(config => {
            zones.forEach(zone => {
                if (config === exceptConfig && (exceptZone === undefined || zone === exceptZone))
                    return;
                const lane = config.lanes && config.lanes[zone];
                if (!Array.isArray(lane))
                    return;
                lane.forEach(entry => {
                    if (BarWidgetDefaults.SINGLETON_IDS.indexOf(entry.widgetId) !== -1 && used.indexOf(entry.widgetId) === -1)
                        used.push(entry.widgetId);
                });
            });
        });
        return used;
    }

    function setBarLayouts(left, middle, right) {
        const zones = {
            left: left,
            middle: middle,
            right: right
        };
        return root.withBarConfigs((config, all) => {
            const usedSingletons = root.singletonIdsInUse(all, config, undefined);
            let changed = false;
            ["left", "middle", "right"].forEach(zone => {
                const next = root.normalizeLaneEntries(Array.isArray(zones[zone]) ? zones[zone] : [], zone, usedSingletons, config.id);
                const mine = config.lanes[zone];
                const same = next.length === mine.length && JSON.stringify(next.map(root.serializeBarEntry)) === JSON.stringify(mine.map(root.serializeBarEntry));
                if (!same) {
                    config.lanes[zone] = next;
                    changed = true;
                }
            });
            return changed;
        });
    }

    function setBarLaneEntries(zone, entries) {
        const target = root.canonicalZone(zone);
        return root.withBarConfigs((config, all) => {
            const usedSingletons = root.singletonIdsInUse(all, config, target);
            const source = Array.isArray(entries) ? entries : [];
            const next = [];
            for (let index = 0; index < source.length; index += 1) {
                const normalized = root.normalizeSingleEntry(source[index], index + "+", usedSingletons, config.id, target, false);
                if (normalized)
                    next.push(normalized);
            }
            const mine = config.lanes[target];
            const same = JSON.stringify(next) === JSON.stringify(mine);
            if (!same)
                config.lanes[target] = next;
            return !same;
        });
    }

    function forEachEntryRecursive(config, callback) {
        ["left", "middle", "right"].forEach(zone => {
            (config.lanes[zone] || []).forEach(entry => {
                callback(entry, zone, null);
                if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members))
                    entry.members.forEach(mem => callback(mem, zone, entry));
            });
        });
    }

    function setBarEntryEnabled(uid, enabled) {
        return root.withBarConfigForUid(uid, config => {
            let changed = false;
            root.forEachEntryRecursive(config, entry => {
                if (entry.uid === uid && entry.enabled !== (enabled === true)) {
                    entry.enabled = enabled === true;
                    changed = true;
                }
            });
            return changed;
        });
    }

    function setBarEntryOverride(uid, key, value) {
        if (key === "members")
            return false;
        return root.withBarConfigForUid(uid, config => {
            let changed = false;
            root.forEachEntryRecursive(config, entry => {
                if (entry.uid !== uid)
                    return;
                const dflt = BarWidgetDefaults.option(entry.widgetId, null, key);
                const next = Object.assign({}, entry.overrides);
                if (value === undefined || value === null || value === dflt)
                    delete next[key];
                else
                    next[key] = value;
                if (JSON.stringify(next) !== JSON.stringify(entry.overrides)) {
                    entry.overrides = next;
                    changed = true;
                }
            });
            return changed;
        });
    }

    function moveBarComponent(componentId, targetZone, targetIndex) {
        const canonical = String(componentId || "");
        if (!BarWidgetDefaults.isKnownId(canonical))
            return false;
        const zone = root.canonicalZone(targetZone);
        return root.withBarConfigs((config, all) => {
            const moving = [];
            Object.keys(config.lanes).forEach(source => {
                config.lanes[source] = config.lanes[source].filter(entry => {
                    if (entry.widgetId === canonical) {
                        moving.push(entry);
                        return false;
                    }
                    return true;
                });
            });
            // Singleton owned by another bar: refuse. The island re-entry
            // path (setIslandInLayout) already no-ops on any-bar presence,
            // so this only stops a second island via a foreign editor.
            if (moving.length === 0 && BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && root.singletonIdsInUse(all, config, undefined).indexOf(canonical) !== -1)
                return false;
            const numericIndex = Number(targetIndex);
            const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(config.lanes[zone].length, Math.round(numericIndex))) : config.lanes[zone].length;
            if (moving.length === 0) {
                // Not placed anywhere: move doubles as add — the island
                // re-entry path (setIslandInLayout(true)) relies on it.
                config.lanes[zone].splice(insertionIndex, 0, {
                    widgetId: canonical,
                    uid: canonical + "@" + config.id + "." + zone + insertionIndex + "+" + Date.now(),
                    enabled: true,
                    overrides: {}
                });
                return true;
            }
            for (let index = 0; index < moving.length; index += 1)
                config.lanes[zone].splice(insertionIndex + index, 0, moving[index]);
            return true;
        });
    }

    function removeBarComponent(componentId) {
        const canonical = String(componentId || "");
        if (!BarWidgetDefaults.isKnownId(canonical))
            return false;
        return root.withBarConfigs(config => {
            let removed = false;
            Object.keys(config.lanes).forEach(zone => {
                const next = config.lanes[zone].filter(entry => entry.widgetId !== canonical);
                if (next.length !== config.lanes[zone].length)
                    removed = true;
                config.lanes[zone] = next;
            });
            return removed;
        });
    }

    function addBarEntry(zone, widgetId, index, targetGroupUid) {
        const canonical = String(widgetId || "");
        if (!BarWidgetDefaults.isKnownId(canonical))
            return false;
        const target = root.canonicalZone(zone);
        const mutator = (config, all) => {
            if (BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && (targetGroupUid || root.singletonIdsInUse(all).indexOf(canonical) !== -1))
                return false;
            if (targetGroupUid) {
                if (canonical === "capsuleGroup")
                    return false;
                let added = false;
                ["left", "middle", "right"].forEach(z => {
                    (config.lanes[z] || []).forEach(entry => {
                        if (entry.uid === targetGroupUid && entry.widgetId === "capsuleGroup") {
                            if (!Array.isArray(entry.members))
                                entry.members = [];
                            const numericIndex = Number(index);
                            const ins = isFinite(numericIndex) ? Math.max(0, Math.min(entry.members.length, Math.round(numericIndex))) : entry.members.length;
                            entry.members.splice(ins, 0, {
                                widgetId: canonical,
                                uid: canonical + "@" + config.id + "." + z + ".m" + ins + "+" + Date.now(),
                                enabled: true,
                                overrides: {}
                            });
                            added = true;
                        }
                    });
                });
                return added;
            }
            const numericIndex = Number(index);
            const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(config.lanes[target].length, Math.round(numericIndex))) : config.lanes[target].length;
            const created = {
                widgetId: canonical,
                uid: canonical + "@" + config.id + "." + target + insertionIndex + "+" + Date.now(),
                enabled: true,
                overrides: {}
            };
            if (canonical === "capsuleGroup")
                created.members = [];
            config.lanes[target].splice(insertionIndex, 0, created);
            return true;
        };
        return targetGroupUid ? root.withBarConfigForUid(targetGroupUid, mutator) : root.withBarConfigs(mutator);
    }

    function addBarEntryToGroup(groupUid, widgetId, index) {
        return root.addBarEntry("left", widgetId, index, groupUid);
    }

    function moveBarEntry(uid, zone, index, targetGroupUid) {
        const target = root.canonicalZone(zone);
        return root.withBarConfigForUid(uid, config => {
            let moving = null;
            let sourceGroup = null;
            ["left", "middle", "right"].forEach(source => {
                if (moving)
                    return;
                const lane = config.lanes[source] || [];
                const at = lane.findIndex(entry => entry.uid === uid);
                if (at !== -1) {
                    moving = lane[at];
                    lane.splice(at, 1);
                    return;
                }
                for (let i = 0; i < lane.length; i += 1) {
                    const grp = lane[i];
                    if (grp.widgetId === "capsuleGroup" && Array.isArray(grp.members)) {
                        const mat = grp.members.findIndex(m => m.uid === uid);
                        if (mat !== -1) {
                            moving = grp.members[mat];
                            grp.members.splice(mat, 1);
                            sourceGroup = grp;
                            return;
                        }
                    }
                }
            });
            if (!moving)
                return false;
            if (targetGroupUid) {
                if (moving.widgetId === "capsuleGroup" || BarWidgetDefaults.SINGLETON_IDS.indexOf(moving.widgetId) !== -1)
                    return false;
                let inserted = false;
                ["left", "middle", "right"].forEach(z => {
                    (config.lanes[z] || []).forEach(entry => {
                        if (entry.uid === targetGroupUid && entry.widgetId === "capsuleGroup") {
                            if (!Array.isArray(entry.members))
                                entry.members = [];
                            const numericIndex = Number(index);
                            const ins = isFinite(numericIndex) ? Math.max(0, Math.min(entry.members.length, Math.round(numericIndex))) : entry.members.length;
                            entry.members.splice(ins, 0, moving);
                            inserted = true;
                        }
                    });
                });
                if (!inserted)
                    return false;
            } else {
                const numericIndex = Number(index);
                const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(config.lanes[target].length, Math.round(numericIndex))) : config.lanes[target].length;
                config.lanes[target].splice(insertionIndex, 0, moving);
            }
            if (sourceGroup && (!sourceGroup.members || sourceGroup.members.length === 0)) {
                ["left", "middle", "right"].forEach(z => {
                    config.lanes[z] = config.lanes[z].filter(e => e !== sourceGroup);
                });
            }
            return true;
        });
    }

    function removeBarEntry(uid) {
        return root.withBarConfigForUid(uid, config => {
            let removed = false;
            Object.keys(config.lanes).forEach(zone => {
                const next = [];
                (config.lanes[zone] || []).forEach(entry => {
                    if (entry.uid === uid) {
                        removed = true;
                        return;
                    }
                    if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members)) {
                        const filtered = entry.members.filter(mem => mem.uid !== uid);
                        if (filtered.length !== entry.members.length) {
                            removed = true;
                            entry.members = filtered;
                            if (filtered.length === 0)
                                return;
                        }
                    }
                    next.push(entry);
                });
                config.lanes[zone] = next;
            });
            return removed;
        });
    }

    function toggleBarEntryEnabled(uid) {
        return root.withBarConfigForUid(uid, config => {
            let changed = false;
            root.forEachEntryRecursive(config, entry => {
                if (entry.uid === uid) {
                    entry.enabled = entry.enabled === false;
                    changed = true;
                }
            });
            return changed;
        });
    }

    function createBarCapsuleGroup(zone, index, memberIdsOrUids) {
        const target = root.canonicalZone(zone);
        let createdUid = "";
        const ok = root.withBarConfigs(config => {
            const lane = config.lanes[target] || [];
            const members = [];
            let insertAt = Number.isFinite(Number(index)) ? Math.max(0, Math.min(lane.length, Math.round(Number(index)))) : lane.length;
            const list = Array.isArray(memberIdsOrUids) ? memberIdsOrUids : [];
            const extractedUids = {};
            list.forEach((item, mIdx) => {
                if (typeof item === "string") {
                    // Could be an existing entry uid or a widgetId.
                    let found = null;
                    ["left", "middle", "right"].forEach(z => {
                        const zLane = config.lanes[z] || [];
                        const at = zLane.findIndex(e => e.uid === item);
                        if (at !== -1 && zLane[at].widgetId !== "capsuleGroup" && BarWidgetDefaults.SINGLETON_IDS.indexOf(zLane[at].widgetId) === -1) {
                            found = zLane[at];
                            if (z === target && at < insertAt && !extractedUids[item])
                                insertAt -= 1;
                            extractedUids[item] = true;
                            zLane.splice(at, 1);
                        }
                    });
                    if (found) {
                        members.push(found);
                        return;
                    }
                    const canonical = String(item || "");
                    if (BarWidgetDefaults.isKnownId(canonical) && canonical !== "capsuleGroup" && BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) === -1) {
                        members.push({
                            widgetId: canonical,
                            uid: canonical + "@" + config.id + "." + target + ".m" + mIdx + "+" + Date.now(),
                            enabled: true,
                            overrides: {}
                        });
                    }
                } else if (item && typeof item === "object") {
                    const canonical = String(item.widgetId !== undefined ? item.widgetId : (item.id || ""));
                    if (BarWidgetDefaults.isKnownId(canonical) && canonical !== "capsuleGroup" && BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) === -1) {
                        const ov = {};
                        Object.keys(item).forEach(k => {
                            if (k !== "id" && k !== "widgetId" && k !== "uid" && k !== "enabled" && k !== "overrides" && k !== "members")
                                ov[k] = item[k];
                        });
                        if (item.overrides && typeof item.overrides === "object")
                            Object.assign(ov, item.overrides);
                        members.push({
                            widgetId: canonical,
                            uid: item.uid || (canonical + "@" + config.id + "." + target + ".m" + mIdx + "+" + Date.now()),
                            enabled: item.enabled !== false,
                            overrides: ov
                        });
                    }
                }
            });
            createdUid = "capsuleGroup@" + config.id + "." + target + insertAt + "+" + Date.now();
            lane.splice(Math.max(0, Math.min(lane.length, insertAt)), 0, {
                widgetId: "capsuleGroup",
                uid: createdUid,
                enabled: true,
                overrides: {},
                members: members
            });
            config.lanes[target] = lane;
            return true;
        });
        return ok ? createdUid : "";
    }

    function groupBarEntriesInZone(zone, uids) {
        const target = root.canonicalZone(zone);
        const uidList = Array.isArray(uids) ? uids : [];
        if (uidList.length === 0)
            return "";
        const lane = root.laneEntries(target);
        let earliest = lane.length;
        uidList.forEach(uid => {
            const idx = lane.findIndex(e => e.uid === uid);
            if (idx !== -1 && idx < earliest)
                earliest = idx;
        });
        return root.createBarCapsuleGroup(target, earliest, uidList);
    }

    function groupEntryWithAdjacent(uid) {
        let result = false;
        root.withBarConfigForUid(uid, config => {
            ["left", "middle", "right"].forEach(zone => {
                if (result)
                    return;
                const lane = config.lanes[zone] || [];
                const idx = lane.findIndex(e => e.uid === uid);
                if (idx === -1)
                    return;
                const entry = lane[idx];
                if (entry.widgetId === "capsuleGroup" || BarWidgetDefaults.SINGLETON_IDS.indexOf(entry.widgetId) !== -1)
                    return;
                const prev = idx > 0 ? lane[idx - 1] : null;
                const next = idx + 1 < lane.length ? lane[idx + 1] : null;
                if (prev && prev.widgetId === "capsuleGroup") {
                    lane.splice(idx, 1);
                    prev.members.push(entry);
                    result = true;
                    return;
                }
                if (next && next.widgetId === "capsuleGroup") {
                    lane.splice(idx, 1);
                    next.members.unshift(entry);
                    result = true;
                    return;
                }
                const partner = (next && BarWidgetDefaults.SINGLETON_IDS.indexOf(next.widgetId) === -1) ? next : ((prev && BarWidgetDefaults.SINGLETON_IDS.indexOf(prev.widgetId) === -1) ? prev : null);
                const members = partner ? (partner === next ? [entry, partner] : [partner, entry]) : [entry];
                const startIdx = partner === prev ? idx - 1 : idx;
                lane.splice(startIdx, partner ? 2 : 1, {
                    widgetId: "capsuleGroup",
                    uid: "capsuleGroup@" + config.id + "." + zone + startIdx + "+" + Date.now(),
                    enabled: true,
                    overrides: {},
                    members: members
                });
                result = true;
            });
            return result;
        });
        return result;
    }

    function ungroupBarCapsuleGroup(groupUid) {
        return root.withBarConfigForUid(groupUid, config => {
            let changed = false;
            ["left", "middle", "right"].forEach(zone => {
                const lane = config.lanes[zone] || [];
                const at = lane.findIndex(e => e.uid === groupUid && e.widgetId === "capsuleGroup");
                if (at === -1)
                    return;
                const grp = lane[at];
                const members = Array.isArray(grp.members) ? grp.members : [];
                lane.splice(at, 1, ...members);
                changed = true;
            });
            return changed;
        });
    }

    function ejectFromBarCapsuleGroup(uid) {
        return root.withBarConfigForUid(uid, config => {
            let changed = false;
            ["left", "middle", "right"].forEach(zone => {
                const lane = config.lanes[zone] || [];
                for (let i = 0; i < lane.length; i += 1) {
                    const grp = lane[i];
                    if (grp.widgetId !== "capsuleGroup" || !Array.isArray(grp.members))
                        continue;
                    const at = grp.members.findIndex(m => m.uid === uid);
                    if (at === -1)
                        continue;
                    const member = grp.members.splice(at, 1)[0];
                    if (grp.members.length === 0)
                        lane.splice(i, 1, member);
                    else
                        lane.splice(i + 1, 0, member);
                    changed = true;
                    break;
                }
            });
            return changed;
        });
    }

    function setBarCapsuleGroupStyle(groupUid, key, value) {
        return root.setBarEntryOverride(groupUid, key, value);
    }

    function resetBarCapsuleGroupStyle(groupUid) {
        return root.withBarConfigForUid(groupUid, config => {
            let changed = false;
            ["left", "middle", "right"].forEach(zone => {
                (config.lanes[zone] || []).forEach(entry => {
                    if (entry.uid === groupUid && entry.widgetId === "capsuleGroup" && Object.keys(entry.overrides || {}).length > 0) {
                        entry.overrides = {};
                        changed = true;
                    }
                });
            });
            return changed;
        });
    }

    function addBarConfig(name) {
        const source = Array.isArray(root.barConfigs) ? root.barConfigs.slice() : [];
        const usedIds = source.map(config => config.id);
        const usedSingletons = [];
        source.forEach(config => ["left", "middle", "right"].forEach(zone => (config.lanes[zone] || []).forEach(entry => {
                    if (BarWidgetDefaults.SINGLETON_IDS.indexOf(entry.widgetId) !== -1)
                        usedSingletons.push(entry.widgetId);
                })));
        let serial = source.length + 1;
        let id = "bar" + serial;
        while (usedIds.indexOf(id) !== -1) {
            serial += 1;
            id = "bar" + serial;
        }
        source.push({
            id: id,
            name: typeof name === "string" && name !== "" ? name : "Bar " + serial,
            enabled: true,
            axes: root.normalizeBarAxes({}),
            lanes: root.normalizeConfigLanes({}, usedSingletons, id)
        });
        root.barConfigs = source;
        root.save();
        return id;
    }

    function deleteBarConfig(barId) {
        if (!Array.isArray(root.barConfigs) || root.barConfigs.length <= 1 || barId === "default")
            return false;
        const next = root.barConfigs.filter(config => config.id !== barId);
        if (next.length === root.barConfigs.length)
            return false;
        root.barConfigs = next;
        if (root.selectedBarId === barId)
            root.selectedBarId = "";
        root.save();
        return true;
    }

    function setBarEnabled(barId, enabled) {
        return root.withBarConfig(barId, config => {
            const next = enabled === true;
            if (config.enabled === next)
                return false;
            config.enabled = next;
            return true;
        });
    }

    function renameBarConfig(barId, name) {
        return root.withBarConfig(barId, config => {
            const next = typeof name === "string" && name !== "" ? name : "Bar";
            if (config.name === next)
                return false;
            config.name = next;
            return true;
        });
    }

    function barLayoutStateJson() {
        const vertical = position => position === "left" || position === "right";
        const mapped = (Array.isArray(root.barConfigs) ? root.barConfigs : []).map(config => ({
                    id: config.id,
                    enabled: config.enabled !== false,
                    position: config.axes.position,
                    screens: config.axes.screenList
                })).sort((a, b) => {
            const aVertical = vertical(a.position) ? 1 : 0;
            const bVertical = vertical(b.position) ? 1 : 0;
            return aVertical - bVertical || String(a.id).localeCompare(String(b.id));
        });
        return JSON.stringify(mapped);
    }

    function toJson() {
        const json = {
            "wallpaper": {
                "bannerSource": root.bannerSource,
                "folder": root.wallpaperFolder,
                "path": root.wallpaperPath,
                "pathLight": root.wallpaperPathLight,
                "pathDark": root.wallpaperPathDark,
                "perMode": root.perModeWallpaper,
                "perMonitor": root.perMonitorWallpaper,
                "monitorWallpapers": root.monitorWallpapers,
                "monitorFillModes": root.monitorWallpaperFillModes,
                "fillMode": root.wallpaperFillMode,
                "desktopBackend": root.desktopWallpaperBackend,
                "autoCycle": {
                    "enabled": root.autoCycleEnabled,
                    "mode": root.autoCycleMode,
                    "interval": root.autoCycleInterval,
                    "time": root.autoCycleTime
                },
                "transition": {
                    "type": root.wallpaperTransitionType,
                    "included": root.includedTransitions,
                    "durationMs": root.transitionDurationMs,
                    "easingMode": root.transitionEasingMode,
                    "bezierCurve": root.transitionBezierCurve
                },
                "overview": {
                    "enabled": root.overviewEnabled,
                    "useDesktopWallpaper": root.overviewUseDesktopWallpaper,
                    "path": root.overviewWallpaperPath,
                    "fillMode": root.overviewWallpaperFillMode,
                    "perMonitor": root.overviewPerMonitorWallpaper,
                    "monitorWallpapers": root.overviewMonitorWallpapers,
                    "monitorFillModes": root.overviewMonitorFillModes,
                    "transitionType": root.overviewTransitionType,
                    "blurRadius": root.overviewBlurRadius,
                    "dim": root.overviewDim,
                    "saturation": root.overviewSaturation,
                    "contrast": root.overviewContrast
                },
                "parallax": {
                    "verticalEnabled": root.parallaxVerticalEnabled,
                    "followWorkspaces": root.parallaxFollowWorkspaces,
                    "followSidebars": root.parallaxFollowSidebars,
                    "followTiledColumns": root.parallaxFollowTiledColumns,
                    "preferredScale": root.parallaxPreferredScale,
                    "tiledColumnSpan": root.parallaxTiledColumnSpan
                }
            },
            "theme": {
                "matugenScheme": root.matugenScheme,
                "matugenTemplates": root.normalizedMatugenTemplates(root.matugenTemplates),
                "mode": root.themeMode,
                "lockScreenStyle": root.lockScreenStyle,
                "settingsPanelStyle": root.settingsPanelStyle,
                "lyricSource": root.lyricSource,
                "lyricOffsetMs": root.lyricOffsetMs,
                "lyricFontSize": root.lyricFontSize,
                "lyricAlbumArtTint": root.lyricAlbumArtTint,
                "lyricShowTranslation": root.lyricShowTranslation,
                "lyricSecondaryMode": root.lyricSecondaryMode,
                "islandShowLyrics": root.islandShowLyrics,
                "lyricMediaFaceEnabled": root.lyricMediaFaceEnabled,
                "cursorTheme": root.cursorTheme,
                "cursorSize": root.cursorSize,
                "cursorHideWhenTyping": root.cursorHideWhenTyping,
                "cursorHideAfterInactiveMs": root.cursorHideAfterInactiveMs,
                "iconTheme": root.iconTheme,
                "fonts": {
                    "ui": root.uiFontFamily,
                    "mono": root.monoFontFamily,
                    "numeric": root.numericFontFamily,
                    "expressive": root.expressiveFontFamily,
                    "renderType": root.fontRenderType,
                    "hinting": root.fontHinting,
                    "uiWeight": root.fontUiWeight
                }
            },
            "effects": {
                "shellBackgroundOpacity": root.shellBackgroundOpacity,
                "shellContentTransparency": root.shellContentTransparency,
                "shellCornerRadiusScale": root.shellCornerRadiusScale,
                "shellDensityScale": root.shellDensityScale,
                "shellMotionScheme": root.shellMotionScheme,
                "shellReducedMotion": root.shellReducedMotion,
                "shellGlobalBorderEnabled": root.shellGlobalBorderEnabled,
                "shellGlobalBorderOpacity": root.shellGlobalBorderOpacity,
                "shellBlurEnabled": root.shellBlurEnabled,
                "shellBlurXray": root.shellBlurXray
            },
            "keyboardIndicators": {
                "showPopup": root.keyboardShowPopup,
                "popup": {
                    "layout": root.keyboardPopupLayout,
                    "caps": root.keyboardPopupCaps,
                    "num": root.keyboardPopupNum
                }
            },
            "island": {
                "horizontalClock": {
                    "fontSize": root.horizontalClockFontSize,
                    "axes": root.cloneMap(root.horizontalClockAxes),
                    "digits": root.horizontalClockDigits
                }
            },
            "bar": root.barSectionJson(),
            "sidebar": {
                "keepLoaded": root.keepSidebarsLoaded,
                "dashboardSide": root.dashboardSidebarSide,
                "quickSettingsSide": root.quickSettingsSidebarSide,
                "width": root.sidebarWidth,
                "opacity": root.sidebarOpacity,
                "blurEnabled": root.sidebarBlurEnabled,
                "mediaCardCompact": root.sidebarMediaCardCompact,
                "collapseEmptyNotifications": root.collapseEmptyNotifications
            },
            "notifications": {
                "position": root.notificationPosition,
                "width": root.notificationWidth,
                "opacity": root.notificationOpacity,
                "timeoutMs": root.notificationTimeoutMs
            },
            "spotlight": {
                "opacity": root.spotlightOpacity,
                "blurEnabled": root.spotlightBlurEnabled,
                "gridColumns": root.spotlightGridColumns,
                "iconSize": root.spotlightIconSize
            },
            "hotCorners": root.normalizedHotCornerActions(root.hotCornerActions),
            "desktopCards": {
                "gridSnapEnabled": root.desktopCardGridSnapEnabled,
                "gridVisibleWhileDragging": root.desktopCardGridVisibleWhileDragging
            },
            "configVersion": ConfigService.schemaVersion
        };
        // Minimal write: an all-default [bar] disappears entirely instead of
        // serializing as a bare empty table header. The section still ships
        // as `{}` here (D4g fix): updateSections merges by key, so deleting
        // the key outright would let a stale previous section survive in
        // rawConfig and re-enter the file on the debounced write. The empty
        // object is dropped at the file boundary (ConfigService.saveNow).
        return json;
    }

    function barSectionJson() {
        return root.diffSparseSection(root.barSectionRaw(), root.barSectionDefaults());
    }

    function barSectionRaw() {
        const sparseConfigs = root.sparseBarConfigs();
        const section = {
            // Tray shared state only: the per-instance tray axes ride the
            // lane entries (D4b). The bar-level axes (position, styles,
            // thickness, margins...) live on the configs entry (D4c).
            "tray": {
                "pinnedItems": root.barTrayPinnedItems.slice(),
                "invertPinnedItems": root.barTrayInvertPinnedItems
            },
            "media": {
                "blockBrowsers": root.barMediaBlockBrowsers,
                "blockedPlayers": root.barMediaBlockedPlayers.slice()
            }
        };
        if (sparseConfigs)
            section.configs = sparseConfigs;
        const quickToggles = ConfigService.getSection("bar.quickToggles", null);
        if (Array.isArray(quickToggles))
            section.quickToggles = quickToggles;
        return section;
    }

    function barSectionDefaults() {
        return {
            "tray": {
                "pinnedItems": [],
                "invertPinnedItems": true
            },
            "media": {
                "blockBrowsers": false,
                "blockedPlayers": []
            },
            "quickToggles": [
                {
                    "type": "network",
                    "size": 2
                },
                {
                    "type": "bluetooth",
                    "size": 2
                },
                {
                    "type": "caffeine",
                    "size": 1
                },
                {
                    "type": "mic",
                    "size": 1
                },
                {
                    "type": "audio",
                    "size": 2
                },
                {
                    "type": "theme",
                    "size": 2
                },
                {
                    "type": "dnd",
                    "size": 1
                },
                {
                    "type": "night",
                    "size": 2
                }
            ]
        };
    }

    function diffSparseSection(value, defaults) {
        if (value === null || typeof value !== "object" || Array.isArray(value))
            return JSON.stringify(value) === JSON.stringify(defaults) ? {} : value;
        const out = {};
        Object.keys(value).forEach(key => {
            const diffed = root.diffSparseSection(value[key], defaults && typeof defaults === "object" ? defaults[key] : undefined);
            if (diffed === null || diffed === undefined)
                return;
            if (typeof diffed === "object" && !Array.isArray(diffed) && Object.keys(diffed).length === 0)
                return;
            out[key] = diffed;
        });
        return out;
    }

    function configSection(value) {
        return value && typeof value === "object" && !Array.isArray(value) ? value : {};
    }

    function loadFromObject(parsed) {
        const source = configSection(parsed);
        const wallpaper = configSection(source.wallpaper);
        const theme = configSection(source.theme);
        const effects = configSection(source.effects);
        const island = configSection(source.island);
        const keyboard = configSection(source.keyboardIndicators);
        const keyboardPopup = configSection(keyboard.popup);
        const bar = configSection(source.bar);
        const tray = configSection(bar.tray);
        const media = configSection(bar.media);
        const sidebar = configSection(source.sidebar);
        const desktopCards = configSection(source.desktopCards);
        const transition = configSection(wallpaper.transition);
        const overview = configSection(wallpaper.overview);
        const parallax = configSection(wallpaper.parallax);
        const autoCycle = configSection(wallpaper.autoCycle);
        const fonts = configSection(theme.fonts);
        const horizontalClock = configSection(island.horizontalClock);
        root.bannerSource = typeof wallpaper.bannerSource === "string" ? wallpaper.bannerSource : "";
        root.wallpaperFolder = typeof wallpaper.folder === "string" && wallpaper.folder !== "" ? wallpaper.folder : root.defaultWallpaperFolder;
        const wallpaperPath = typeof wallpaper.path === "string" ? wallpaper.path : "";
        root.wallpaperPath = wallpaperPath === Paths.currentWallpaper ? "" : wallpaperPath;
        root.wallpaperPathLight = typeof wallpaper.pathLight === "string" ? wallpaper.pathLight : "";
        root.wallpaperPathDark = typeof wallpaper.pathDark === "string" ? wallpaper.pathDark : "";
        root.perModeWallpaper = !!wallpaper.perMode;
        root.perMonitorWallpaper = !!wallpaper.perMonitor;
        root.monitorWallpapers = normalizedStringMap(wallpaper.monitorWallpapers);
        root.monitorWallpaperFillModes = normalizedFillModeMap(wallpaper.monitorFillModes);
        root.wallpaperFillMode = normalizedOption(root.desktopFillModes, wallpaper.fillMode, "Fill");
        root.desktopWallpaperBackend = "quickshell";
        root.autoCycleEnabled = !!autoCycle.enabled;
        root.autoCycleMode = autoCycle.mode === "time" ? "time" : "interval";
        root.autoCycleInterval = root.normalizedBoundedInt(autoCycle.interval, 300, 5, 1440);
        const validTime = /^([0-1][0-9]|2[0-3]):[0-5][0-9]$/.test(autoCycle.time || "");
        root.autoCycleTime = validTime ? autoCycle.time : "06:00";

        root.wallpaperTransitionType = normalizedTransition(transition.type || "fade");
        root.includedTransitions = normalizedIncluded(transition.included);
        root.transitionDurationMs = normalizedDurationMs(transition.durationMs, 1000);
        root.transitionEasingMode = normalizedEasingMode(transition.easingMode || "sine");
        root.transitionBezierCurve = normalizedBezier(transition.bezierCurve);
        root.overviewEnabled = overview.enabled === undefined ? false : !!overview.enabled;
        root.overviewUseDesktopWallpaper = overview.useDesktopWallpaper === undefined ? true : !!overview.useDesktopWallpaper;
        root.overviewWallpaperPath = typeof overview.path === "string" ? overview.path : "";
        root.overviewWallpaperFillMode = normalizedOption(root.fillModes, overview.fillMode, "Fill");
        root.overviewPerMonitorWallpaper = !!overview.perMonitor;
        root.overviewMonitorWallpapers = normalizedStringMap(overview.monitorWallpapers);
        root.overviewMonitorFillModes = normalizedFillModeMap(overview.monitorFillModes, root.fillModes);
        root.overviewTransitionType = normalizedTransition(overview.transitionType || "fade");
        root.overviewBlurRadius = normalizedBoundedReal(overview.blurRadius, 0, 0, 100);
        root.overviewDim = normalizedBoundedReal(overview.dim, 0, 0, 1);
        root.overviewSaturation = normalizedBoundedReal(overview.saturation, 1, 0, 2);
        root.overviewContrast = normalizedBoundedReal(overview.contrast, 1, 0.5, 2);
        root.parallaxVerticalEnabled = !!parallax.verticalEnabled;
        root.parallaxFollowWorkspaces = parallax.followWorkspaces === undefined ? true : !!parallax.followWorkspaces;
        root.parallaxFollowSidebars = !!parallax.followSidebars;
        root.parallaxFollowTiledColumns = !!parallax.followTiledColumns;
        root.parallaxPreferredScale = normalizedBoundedReal(parallax.preferredScale, 1.1, 1, 1.35);
        root.parallaxTiledColumnSpan = normalizedBoundedInt(parallax.tiledColumnSpan, 6, 2, 12);
        root.matugenScheme = normalizedOption(root.matugenSchemes, theme.matugenScheme, "scheme-content");
        root.matugenTemplates = normalizedMatugenTemplates(theme.matugenTemplates);
        root.lockScreenStyle = normalizedOption(root.lockScreenStyles, theme.lockScreenStyle, "default");
        root.settingsPanelStyle = normalizedOption(root.settingsPanelStyles, theme.settingsPanelStyle, "default");
        root.lyricSource = normalizedOption(root.lyricSources, theme.lyricSource, "kugou");
        root.lyricOffsetMs = normalizedBoundedInt(theme.lyricOffsetMs, 0, root.lyricOffsetMinMs, root.lyricOffsetMaxMs);
        root.lyricFontSize = normalizedBoundedInt(theme.lyricFontSize, 26, root.lyricFontSizeMin, root.lyricFontSizeMax);
        root.lyricAlbumArtTint = theme.lyricAlbumArtTint === true;
        // Absent in older configs; default to on rather than mirroring the
        // `=== true` pattern used above, which would read a missing key as off.
        root.lyricShowTranslation = theme.lyricShowTranslation !== false;
        root.lyricSecondaryMode = normalizedOption(root.lyricSecondaryModes, theme.lyricSecondaryMode, "auto");
        root.islandShowLyrics = theme.islandShowLyrics !== false;
        root.lyricMediaFaceEnabled = theme.lyricMediaFaceEnabled === true;
        root.themeMode = theme.mode === "light" ? "light" : "dark";
        root.cursorTheme = root.normalizedCursorTheme(theme.cursorTheme);
        root.cursorSize = root.normalizedBoundedInt(theme.cursorSize, 24, 12, 128);
        root.cursorHideWhenTyping = typeof theme.cursorHideWhenTyping === "boolean" ? theme.cursorHideWhenTyping : false;
        root.cursorHideAfterInactiveMs = root.normalizedBoundedInt(theme.cursorHideAfterInactiveMs, 0, 0, 5000);
        root.iconTheme = typeof theme.iconTheme === "string" ? theme.iconTheme : "";
        FontService.setConfiguredFamilies(fonts.ui, fonts.mono, fonts.numeric, fonts.expressive);
        FontService.setConfiguredRenderOptions(fonts.renderType, fonts.hinting, fonts.uiWeight);
        root.shellBackgroundOpacity = normalizedBoundedReal(effects.shellBackgroundOpacity, 1, 0, 1);
        root.shellContentTransparency = normalizedBoundedReal(effects.shellContentTransparency, 0.9, 0, 0.95);
        root.shellCornerRadiusScale = normalizedBoundedReal(effects.shellCornerRadiusScale, 1.0, 0.0, 2.0);
        root.shellDensityScale = normalizedBoundedReal(effects.shellDensityScale, 1.0, 0.75, 1.25);
        root.shellMotionScheme = effects.shellMotionScheme === "standard" ? "standard" : "expressive";
        root.shellReducedMotion = effects.shellReducedMotion === true;
        root.shellGlobalBorderEnabled = effects.shellGlobalBorderEnabled === true;
        root.shellGlobalBorderOpacity = normalizedBoundedReal(effects.shellGlobalBorderOpacity, 0.35, 0, 1);
        root.shellBlurEnabled = typeof effects.shellBlurEnabled === "boolean" ? effects.shellBlurEnabled : true;
        root.shellBlurXray = typeof effects.shellBlurXray === "boolean" ? effects.shellBlurXray : true;
        root.sidebarWidth = root.normalizedBoundedInt(sidebar.width, 420, 320, 640);
        root.sidebarOpacity = (sidebar.opacity === undefined || Number(sidebar.opacity) < 0) ? -1 : normalizedBoundedReal(sidebar.opacity, 1, 0, 1);
        root.sidebarBlurEnabled = sidebar.blurEnabled !== false;
        root.sidebarMediaCardCompact = sidebar.mediaCardCompact === true;
        root.collapseEmptyNotifications = sidebar.collapseEmptyNotifications === true;
        const notif = configSection(source.notifications);
        const validNotifPos = ["top-right", "top-left", "top-center", "bottom-right", "bottom-left", "bottom-center"];
        const notifPosition = typeof notif.position === "string" ? notif.position : "";
        root.notificationPosition = validNotifPos.indexOf(notifPosition) !== -1 ? notifPosition : "top-right";
        root.notificationWidth = root.normalizedBoundedInt(notif.width, 380, 280, 560);
        root.notificationOpacity = (notif.opacity === undefined || Number(notif.opacity) < 0) ? -1 : normalizedBoundedReal(notif.opacity, 1, 0, 1);
        root.notificationTimeoutMs = root.normalizedBoundedInt(notif.timeoutMs, 5000, 1000, 30000);
        const spot = configSection(source.spotlight);
        root.spotlightOpacity = (spot.opacity === undefined || Number(spot.opacity) < 0) ? -1 : normalizedBoundedReal(spot.opacity, 1, 0, 1);
        root.spotlightBlurEnabled = spot.blurEnabled !== false;
        root.spotlightGridColumns = root.normalizedBoundedInt(spot.gridColumns, 5, 3, 8);
        root.spotlightIconSize = root.normalizedBoundedInt(spot.iconSize, 56, 36, 96);
        // D4e e5: island appearance axes live on the singleton "island" lane
        root.keyboardShowPopup = typeof keyboard.showPopup === "boolean" ? keyboard.showPopup : true;
        root.keyboardPopupLayout = typeof keyboardPopup.layout === "boolean" ? keyboardPopup.layout : true;
        root.keyboardPopupCaps = typeof keyboardPopup.caps === "boolean" ? keyboardPopup.caps : true;
        root.keyboardPopupNum = typeof keyboardPopup.num === "boolean" ? keyboardPopup.num : true;
        root.horizontalClockFontSize = root.normalizedBoundedInt(horizontalClock.fontSize, 22, 16, 28);
        root.horizontalClockAxes = root.normalizedHorizontalClockAxes(horizontalClock.axes);
        root.horizontalClockDigits = root.normalizedHorizontalClockDigits(horizontalClock.digits);
        root.barTrayPinnedItems = root.normalizedTrayPinnedItems(tray.pinnedItems);
        // Absent keys must keep the shipped default (pin new items by
        // default); `=== true` would read a fresh config as "do not pin".
        root.barTrayInvertPinnedItems = typeof tray.invertPinnedItems === "boolean" ? tray.invertPinnedItems : true;
        root.barMediaBlockBrowsers = typeof media.blockBrowsers === "boolean" ? media.blockBrowsers : false;
        root.barMediaBlockedPlayers = root.normalizedBlockedMediaPlayers(media.blockedPlayers);
        // D4a truth: lanes live in [[bar.configs]] entries. A lane missing
        // from storage reads as the default lane; an explicitly empty lane
        // stays empty.
        root.barConfigs = root.normalizeBarConfigs(bar.configs);
        root.keepSidebarsLoaded = sidebar.keepLoaded === undefined ? true : !!sidebar.keepLoaded;
        root.sidebarPositions = SidebarPolicy.restoredPositions(sidebar);
        root.hotCornerActions = root.normalizedHotCornerActions(source.hotCorners);
        root.desktopCardGridSnapEnabled = desktopCards.gridSnapEnabled === undefined ? true : !!desktopCards.gridSnapEnabled;
        root.desktopCardGridVisibleWhileDragging = desktopCards.gridVisibleWhileDragging === undefined ? true : !!desktopCards.gridVisibleWhileDragging;
    }
