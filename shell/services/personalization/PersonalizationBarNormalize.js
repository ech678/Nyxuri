.pragma library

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

function normalizedEdgePosition(value) { return root.normalizedEdgePosition(value); }

function normalizedOption(options, value, fallback) { return root.normalizedOption(options, value, fallback); }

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

    // Normalizes a parsed [[bar.configs]] array. A lane missing from storage
    // reads as the DEFAULT lane; an explicitly empty lane stays empty (the
    // minimal writer omits default-equal lanes only). D4e lifts the
    // single-bar gate: every entry survives, ids dedupe (first wins,
    // id-less entries get a deterministic generated id), and singleton
    // widgets (island) claim at most once across the WHOLE array — the
    // first entry wins, later copies drop. The bar-level axes are flat keys
    // on the entry (everything except id/name/enabled/lanes), normalized
    // through the same clamp table the setters use.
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

    // barId scopes the session uid (widgetId@barId.zoneindex — unique
    // across every bar); sharedSingletons carries the cross-bar singleton
    // bucket (load passes one array down all entries so the first island
    // wins; a solo caller passes nothing and gets a fresh scope).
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

    // Lane entries may be plain widget-id strings, {id, enabled, ...overrides},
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

    // Minimal-write entry serialization: entries with no state beyond their
    // id collapse to plain strings; override keys equal to the widget
    // defaults drop. capsuleGroup entries serialize their members cleanly.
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

    // D4e minimal write, array-level. The override layer REPLACES the
    // declarative [[bar.configs]] array wholesale (LayerEngine deepMerge:
    // arrays replace), so any key or lane zone omitted from an emitted
    // entry falls back to the factory default on reload — the former
    // per-entry diff against the declarative baseline silently erased
    // declarative-only lanes and axes after the first GUI write. Two
    // baselines with distinct jobs:
    //   · omission — the whole configs key drops only when the declarative
    //     layer alone re-derives the exact truth (a fresh config writes
    //     nothing; a promote leaves overrides.toml empty);
    //   · emission — every entry serializes factory-diffed (axes keys,
    //     orientation-aware lane zones, name, enabled): factory-equal
    //     values re-load as the same factory value, so emission is
    //     lossless for any declarative ⊕ GUI state.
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

    // Factory-diffed entry emission (lossless under array replace; see
    // sparseBarConfigs). uids never persist; entries with no state beyond
    // their id collapse through serializeBarEntry.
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
