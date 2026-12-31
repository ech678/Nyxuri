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

    // The settings-facing entry: the selected bar when its id still
    // resolves, the first entry otherwise. "" is "no selection yet"
    // (fresh boot, deleted selection) and reads as the first entry.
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
        return config.lanes[canonicalZone(zone)] || [];
    }

    function laneIds(zone) {
        return root.laneEntries(zone).map(entry => entry.widgetId);
    }

    // Enabled-only id view: what the bar actually instantiates. The Config
    // bridge serves this so vendor widgets asking "is X on this side" never
    // count a disabled entry.
    function barLayoutEnabledIds(zone) {
        return root.laneEntries(zone).filter(entry => entry.enabled !== false).map(entry => entry.widgetId);
    }

    // D4e: membership scan across EVERY entry (the island lives on exactly
    // one bar, whichever it is). Membership semantics as before — the
    // enabled chip flag is visibility, not arbitration.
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

    // D4e e5: locate the unique singleton island entry across barConfigs.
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

    // QML Repeater marshals nested JS arrays in modelData into QVariantList
    // sequences where Array.isArray() is false; copy by index into a JS array.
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
        const configs = barConfigsForLookup();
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
        const barId = barConfigIdForUid(String(uid || ""));
        if (barId === "")
            return false;
        return withBarConfig(barId, mutator);
    }

    function barEntryZone(uid) {
        const configs = barConfigsForLookup();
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

    // D4b: entry lookup by uid across top-level entries and capsuleGroup members.
    function barEntryByUid(uid, barId) {
        const configs = barId ? [root.barConfigById(String(barId))] : barConfigsForLookup();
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
        const configs = barId ? [root.barConfigById(String(barId))] : barConfigsForLookup();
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

    // Clone-edit-reassign helpers: mutator returns whether anything
    // changed; a change reassigns barConfigs (single notification) and
    // saves. withBarConfigs targets the settings-facing entry; withBarConfig
    // is the per-id core (mutator receives the entry AND the whole array —
    // cross-bar singleton guards need to see the siblings).
    function withBarConfigs(mutator) {
        return withBarConfig(root.activeBarConfig().id, mutator);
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

    // D4e: singleton widgets (island) exist at most once across EVERY bar.
    // The settings paths seed/reject against this scan. exceptZone names the
    // single lane being replaced (its entries re-normalize and may re-claim
    // their own singleton); omit it to scope the whole exceptConfig out
    // (setBarLayouts replaces all three lanes).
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

    // ---- D4e multi-bar store APIs -----------------------------------------
    // addBarConfig appends a factory-default entry; the island stays with
    // its current owner (the shared singleton bucket drops it from the new
    // entry's default lanes). Returns the generated id. deleteBarConfig
    // refuses the factory entry and the last standing bar — the shell
    // always has exactly one bar minimum.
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
            lanes: BarNormalize.normalizeConfigLanes({}, usedSingletons, id)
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

    // D4e: window rebuild signature (dux ShellCore _barLayoutStateJson
    // pattern). Only identity/routing changes rebuild windows — id,
    // enabled, position, screen list; horizontal entries sort before
    // vertical ones (stable exclusive-zone claim order), then by id.
    // Everything else (styles, lanes, widget axes) hot-updates through the
    // existing bindings.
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
