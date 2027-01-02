.pragma library

.import "PersonalizationBarNormalize.js" as BarNormalize

var root = null;
var BarDefaults = null;
var BarWidgetDefaults = null;

function bind(host, barDefaults, barWidgetDefaults) {
    root = host;
    BarDefaults = barDefaults;
    BarWidgetDefaults = barWidgetDefaults;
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

// Base bar config selected in settings (ignores selectedMonitorMatch).
function selectedBaseBarConfig() {
    const selected = root.barConfigById(root.selectedBarId);
    if (selected)
        return selected;
    if (Array.isArray(root.barConfigs) && root.barConfigs.length > 0)
        return root.barConfigs[0];
    return root.defaultBarConfigs()[0];
}

// Settings-facing active bar config: overlays selectedMonitorMatch when active.
function activeBarConfig() {
    const base = selectedBaseBarConfig();
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return base;
    return BarNormalize.resolveBarConfigForScreen(base, match);
}

function laneEntries(zone) {
    const config = root.activeBarConfig();
    return config.lanes[canonicalZone(zone)] || [];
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
        for (const zone of ["left", "middle", "right"]) {
            const lane = lanes[zone];
            if (Array.isArray(lane) && lane.some(hasMatch))
                return true;
        }
        const ovrs = configs[c].monitorOverrides || [];
        for (let o = 0; o < ovrs.length; o += 1) {
            const ol = ovrs[o].lanes || {};
            for (const zone of ["left", "middle", "right"]) {
                if (Array.isArray(ol[zone]) && ol[zone].some(hasMatch))
                    return true;
            }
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
    const active = root.activeBarConfig();
    if (Array.isArray(root.barConfigs) && root.barConfigs.length > 0) {
        if (!active || !active.activeMonitorOverride)
            return root.barConfigs;
        return root.barConfigs.map(cfg => cfg.id === active.id ? active : cfg);
    }
    return active ? [active] : [];
}

function findEntryInLanes(lanes, uid) {
    const zones = ["left", "middle", "right"];
    for (let z = 0; z < zones.length; z += 1) {
        const lane = lanes && lanes[zones[z]] ? lanes[zones[z]] : [];
        for (let i = 0; i < lane.length; i += 1) {
            const entry = lane[i];
            if (entry.uid === uid)
                return { entry: entry, zone: zones[z], parentGroupUid: "" };
            if (entry.widgetId === "capsuleGroup") {
                const members = root.capsuleMembers(entry);
                for (let m = 0; m < members.length; m += 1) {
                    if (members[m].uid === uid)
                        return { entry: members[m], zone: zones[z], parentGroupUid: entry.uid };
                }
            }
        }
    }
    return null;
}

function barConfigIdForUid(uid) {
    const configs = barConfigsForLookup();
    for (let c = 0; c < configs.length; c += 1) {
        if (findEntryInLanes(configs[c].lanes, uid))
            return configs[c].id;
    }
    return "";
}

function withBarConfigForUid(uid, mutator) {
    const barId = barConfigIdForUid(String(uid || ""));
    if (barId === "")
        return false;
    return withBarConfig(barId, mutator);
}

function barEntryZone(uid) {
    const configs = barConfigsForLookup();
    for (let c = 0; c < configs.length; c += 1) {
        const hit = findEntryInLanes(configs[c].lanes, uid);
        if (hit)
            return hit.zone;
    }
    return "";
}

function barEntryByUid(uid, barId) {
    const configs = barId ? [root.barConfigById(String(barId))] : barConfigsForLookup();
    for (let c = 0; c < configs.length; c += 1) {
        const hit = configs[c] ? findEntryInLanes(configs[c].lanes, uid) : null;
        if (hit)
            return hit.entry;
    }
    return null;
}

function barEntryParentGroupUid(uid, barId) {
    const configs = barId ? [root.barConfigById(String(barId))] : barConfigsForLookup();
    for (let c = 0; c < configs.length; c += 1) {
        const hit = configs[c] ? findEntryInLanes(configs[c].lanes, uid) : null;
        if (hit)
            return hit.parentGroupUid;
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

function withBarConfigs(mutator, persist) {
    return withBarConfig(selectedBaseBarConfig().id, mutator, persist);
}

function withBarConfig(barId, mutator, persist) {
    const next = JSON.parse(JSON.stringify(Array.isArray(root.barConfigs) && root.barConfigs.length > 0 ? root.barConfigs : [selectedBaseBarConfig()]));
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
        if (persist !== false) {
            root._hasUnpersistedPreview = false;
            root.save();
        } else {
            root._hasUnpersistedPreview = true;
        }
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

// Multi-bar CRUD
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
        axes: BarNormalize.normalizeBarAxes({}),
        lanes: BarNormalize.normalizeConfigLanes({}, usedSingletons, id),
        monitorOverrides: []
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
    if (root.selectedBarId === barId) {
        root.selectedBarId = "";
        root.selectedMonitorMatch = "";
    }
    root.save();
    return true;
}

function setBarEnabled(barId, enabled) {
    return withBarConfig(barId, config => {
        const next = enabled === true;
        if (config.enabled === next)
            return false;
        config.enabled = next;
        return true;
    });
}

function renameBarConfig(barId, name) {
    return withBarConfig(barId, config => {
        const next = typeof name === "string" && name !== "" ? name : "Bar";
        if (config.name === next)
            return false;
        config.name = next;
        return true;
    });
}

// Per-monitor sparse override CRUD
function addBarMonitorOverride(barId, match) {
    const trimmed = typeof match === "string" ? match.trim() : "";
    if (!trimmed)
        return false;
    const targetId = barId || selectedBaseBarConfig().id;
    return withBarConfig(targetId, config => {
        if (!Array.isArray(config.monitorOverrides))
            config.monitorOverrides = [];
        if (config.monitorOverrides.some(o => o.match === trimmed))
            return false;
        config.monitorOverrides.push({ match: trimmed, axes: {} });
        return true;
    });
}

function renameBarMonitorOverride(barId, oldMatch, newMatch) {
    const from = typeof oldMatch === "string" ? oldMatch.trim() : "";
    const to = typeof newMatch === "string" ? newMatch.trim() : "";
    if (!from || !to || from === to)
        return false;
    const targetId = barId || selectedBaseBarConfig().id;
    const ok = withBarConfig(targetId, config => {
        const list = config.monitorOverrides || [];
        if (list.some(o => o.match === to))
            return false;
        const found = list.find(o => o.match === from);
        if (!found)
            return false;
        found.match = to;
        return true;
    });
    if (ok && root.selectedMonitorMatch === from)
        root.selectedMonitorMatch = to;
    return ok;
}

function deleteBarMonitorOverride(barId, match) {
    const target = typeof match === "string" ? match.trim() : "";
    if (!target)
        return false;
    const targetId = barId || selectedBaseBarConfig().id;
    const ok = withBarConfig(targetId, config => {
        const list = config.monitorOverrides || [];
        const next = list.filter(o => o.match !== target);
        if (next.length === list.length)
            return false;
        config.monitorOverrides = next;
        return true;
    });
    if (ok && root.selectedMonitorMatch === target)
        root.selectedMonitorMatch = "";
    return ok;
}

function ensureMonitorOverride(config, match) {
    if (!Array.isArray(config.monitorOverrides))
        config.monitorOverrides = [];
    let ovr = config.monitorOverrides.find(o => o.match === match);
    if (!ovr) {
        ovr = { match: match, axes: {} };
        config.monitorOverrides.push(ovr);
    }
    if (!ovr.axes || typeof ovr.axes !== "object")
        ovr.axes = {};
    return ovr;
}

function clearBarMonitorAxis(key) {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return false;
    return withBarConfigs(config => {
        const ovr = (config.monitorOverrides || []).find(o => o.match === match);
        if (!ovr || !ovr.axes || ovr.axes[key] === undefined)
            return false;
        delete ovr.axes[key];
        return true;
    });
}

function clearBarMonitorLanes() {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return false;
    return withBarConfigs(config => {
        const ovr = (config.monitorOverrides || []).find(o => o.match === match);
        if (!ovr || ovr.lanes === undefined)
            return false;
        delete ovr.lanes;
        return true;
    });
}

function setBarMonitorEnabled(enabled) {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return setBarEnabled(selectedBaseBarConfig().id, enabled);
    return withBarConfigs(config => {
        const ovr = ensureMonitorOverride(config, match);
        const next = enabled === true;
        if (ovr.enabled === next)
            return false;
        ovr.enabled = next;
        return true;
    });
}

function isAxisOverriddenOnSelectedMonitor(key) {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return false;
    const base = selectedBaseBarConfig();
    const ovr = (base.monitorOverrides || []).find(o => o.match === match);
    return !!(ovr && ovr.axes && ovr.axes[key] !== undefined);
}

function selectedMonitorHasLanesOverride() {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return false;
    const base = selectedBaseBarConfig();
    const ovr = (base.monitorOverrides || []).find(o => o.match === match);
    return !!(ovr && ovr.lanes && typeof ovr.lanes === "object");
}

function barLayoutStateJson() {
    const vertical = position => position === "left" || position === "right";
    const mapped = (Array.isArray(root.barConfigs) ? root.barConfigs : []).map(config => ({
        id: config.id,
        enabled: config.enabled !== false,
        position: config.axes.position,
        screens: config.axes.screenList,
        monitors: (config.monitorOverrides || []).map(o => ({
            match: o.match,
            enabled: o.enabled,
            position: o.axes ? o.axes.position : undefined
        }))
    })).sort((a, b) => {
        const aVertical = vertical(a.position) ? 1 : 0;
        const bVertical = vertical(b.position) ? 1 : 0;
        return aVertical - bVertical || String(a.id).localeCompare(String(b.id));
    });
    return JSON.stringify(mapped);
}
