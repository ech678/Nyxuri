.pragma library

.import "PersonalizationBarNormalize.js" as BarNormalize
.import "PersonalizationBarStore.js" as BarStore

var root = null;
var BarDefaults = null;
var BarWidgetDefaults = null;

function bind(host, barDefaults, barWidgetDefaults) {
    root = host;
    BarDefaults = barDefaults;
    BarWidgetDefaults = barWidgetDefaults;
}

// Returns the mutable lanes object for either the base bar OR the selected
// monitor override (auto-cloning base lanes on first edit for that monitor).
function editableLanesOf(config) {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (!match)
        return config.lanes;
    const ovr = BarStore.ensureMonitorOverride(config, match);
    if (!ovr.lanes || typeof ovr.lanes !== "object")
        ovr.lanes = JSON.parse(JSON.stringify(config.lanes));
    return ovr.lanes;
}

function setBarLayouts(left, middle, right) {
    const zones = { left: left, middle: middle, right: right };
    return BarStore.withBarConfigs((config, all) => {
        const targetLanes = editableLanesOf(config);
        const usedSingletons = BarStore.singletonIdsInUse(all, config, undefined);
        let changed = false;
        ["left", "middle", "right"].forEach(zone => {
            const next = BarNormalize.normalizeLaneEntries(Array.isArray(zones[zone]) ? zones[zone] : [], zone, usedSingletons, config.id);
            const mine = targetLanes[zone] || [];
            const same = next.length === mine.length && JSON.stringify(next.map(BarNormalize.serializeBarEntry)) === JSON.stringify(mine.map(BarNormalize.serializeBarEntry));
            if (!same) {
                targetLanes[zone] = next;
                changed = true;
            }
        });
        return changed;
    });
}

function setBarLaneEntries(zone, entries) {
    const target = BarStore.canonicalZone(zone);
    return BarStore.withBarConfigs((config, all) => {
        const targetLanes = editableLanesOf(config);
        const usedSingletons = BarStore.singletonIdsInUse(all, config, target);
        const source = Array.isArray(entries) ? entries : [];
        const next = [];
        for (let index = 0; index < source.length; index += 1) {
            const normalized = BarNormalize.normalizeSingleEntry(source[index], index + "+", usedSingletons, config.id, target, false);
            if (normalized)
                next.push(normalized);
        }
        const mine = targetLanes[target] || [];
        const same = JSON.stringify(next) === JSON.stringify(mine);
        if (!same)
            targetLanes[target] = next;
        return !same;
    });
}

function forEachEntryInLanes(lanes, callback) {
    ["left", "middle", "right"].forEach(zone => {
        (lanes && lanes[zone] ? lanes[zone] : []).forEach(entry => {
            callback(entry, zone, null);
            if (entry.widgetId === "capsuleGroup" && Array.isArray(entry.members))
                entry.members.forEach(mem => callback(mem, zone, entry));
        });
    });
}

function forEachEntryRecursive(config, callback) {
    forEachEntryInLanes(config.lanes, callback);
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (match && Array.isArray(config.monitorOverrides)) {
        const ovr = config.monitorOverrides.find(o => o.match === match);
        if (ovr && ovr.lanes)
            forEachEntryInLanes(ovr.lanes, callback);
    }
}

function setBarEntryEnabled(uid, enabled) {
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        forEachEntryInLanes(lanes, entry => {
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
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        forEachEntryInLanes(lanes, entry => {
            if (entry.uid !== uid)
                return;
            const dflt = BarWidgetDefaults.option(entry.widgetId, null, key);
            const next = Object.assign({}, entry.overrides);
            const isEmptyActionMap = key === "actions" && value && typeof value === "object" && Object.keys(value).length === 0;
            if (value === undefined || value === null || isEmptyActionMap || JSON.stringify(value) === JSON.stringify(dflt))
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

function resetBarWidgetOverrides(uid) {
    if (!uid)
        return false;
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        forEachEntryInLanes(lanes, entry => {
            if (entry.uid !== uid)
                return;
            if (entry.overrides && Object.keys(entry.overrides).length > 0) {
                entry.overrides = {};
                changed = true;
            }
        });
        return changed;
    });
}

function resetBarLanes() {
    const match = typeof root.selectedMonitorMatch === "string" ? root.selectedMonitorMatch : "";
    if (match)
        return BarStore.clearBarMonitorLanes();
    return BarStore.withBarConfigs((config, all) => {
        const usedSingletons = BarStore.singletonIdsInUse(all, config, undefined);
        const next = BarNormalize.normalizeConfigLanes({}, usedSingletons, config.id, config.axes.position);
        if (JSON.stringify(next) === JSON.stringify(config.lanes))
            return false;
        config.lanes = next;
        return true;
    });
}

function setBarEntryStyle(uid, key, value) {
    if (!uid || !key)
        return;
    setBarEntryOverride(uid, key, value === "" ? undefined : value);
}

function setIslandEntryOverride(key, value) {
    const configs = Array.isArray(root.barConfigs) ? root.barConfigs : [];
    for (let c = 0; c < configs.length; c += 1) {
        const lanes = configs[c].lanes || {};
        for (const zone of ["left", "middle", "right"]) {
            const lane = lanes[zone];
            if (!Array.isArray(lane))
                continue;
            for (let i = 0; i < lane.length; i += 1) {
                if (lane[i].widgetId !== "island")
                    continue;
                const uid = lane[i].uid;
                const barId = configs[c].id;
                return BarStore.withBarConfig(barId, config => {
                    let changed = false;
                    ["left", "middle", "right"].forEach(z => {
                        config.lanes[z].forEach(entry => {
                            if (entry.uid !== uid)
                                return;
                            const defaults = BarWidgetDefaults.DEFAULTS.island || {};
                            const next = Object.assign({}, entry.overrides);
                            if (value === undefined || value === null || value === defaults[key])
                                delete next[key];
                            else
                                next[key] = value;
                            if (JSON.stringify(next) !== JSON.stringify(entry.overrides)) {
                                entry.overrides = next;
                                changed = true;
                            }
                        });
                    });
                    return changed;
                });
            }
        }
    }
    return false;
}

function moveBarComponent(componentId, targetZone, targetIndex) {
    const canonical = String(componentId || "");
    if (!BarWidgetDefaults.isKnownId(canonical))
        return false;
    const zone = BarStore.canonicalZone(targetZone);
    return BarStore.withBarConfigs((config, all) => {
        const lanes = editableLanesOf(config);
        const moving = [];
        Object.keys(lanes).forEach(source => {
            lanes[source] = lanes[source].filter(entry => {
                if (entry.widgetId === canonical) {
                    moving.push(entry);
                    return false;
                }
                return true;
            });
        });
        if (moving.length === 0 && BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && BarStore.singletonIdsInUse(all, config, undefined).indexOf(canonical) !== -1)
            return false;
        const numericIndex = Number(targetIndex);
        const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(lanes[zone].length, Math.round(numericIndex))) : lanes[zone].length;
        if (moving.length === 0) {
            lanes[zone].splice(insertionIndex, 0, {
                widgetId: canonical,
                uid: canonical + "@" + config.id + "." + zone + insertionIndex + "+" + Date.now(),
                enabled: true,
                overrides: {}
            });
            return true;
        }
        for (let index = 0; index < moving.length; index += 1)
            lanes[zone].splice(insertionIndex + index, 0, moving[index]);
        return true;
    });
}

function removeBarComponent(componentId) {
    const canonical = String(componentId || "");
    if (!BarWidgetDefaults.isKnownId(canonical))
        return false;
    return BarStore.withBarConfigs(config => {
        const lanes = editableLanesOf(config);
        let removed = false;
        Object.keys(lanes).forEach(zone => {
            const next = lanes[zone].filter(entry => entry.widgetId !== canonical);
            if (next.length !== lanes[zone].length)
                removed = true;
            lanes[zone] = next;
        });
        return removed;
    });
}

function addBarEntry(zone, widgetId, index, targetGroupUid) {
    const canonical = String(widgetId || "");
    if (!BarWidgetDefaults.isKnownId(canonical))
        return false;
    const target = BarStore.canonicalZone(zone);
    const mutator = (config, all) => {
        const lanes = editableLanesOf(config);
        if (BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && (targetGroupUid || BarStore.singletonIdsInUse(all).indexOf(canonical) !== -1))
            return false;
        if (targetGroupUid) {
            if (canonical === "capsuleGroup")
                return false;
            let added = false;
            ["left", "middle", "right"].forEach(z => {
                (lanes[z] || []).forEach(entry => {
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
        const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(lanes[target].length, Math.round(numericIndex))) : lanes[target].length;
        const created = {
            widgetId: canonical,
            uid: canonical + "@" + config.id + "." + target + insertionIndex + "+" + Date.now(),
            enabled: true,
            overrides: {}
        };
        if (canonical === "capsuleGroup")
            created.members = [];
        lanes[target].splice(insertionIndex, 0, created);
        return true;
    };
    return targetGroupUid ? BarStore.withBarConfigForUid(targetGroupUid, mutator) : BarStore.withBarConfigs(mutator);
}

function addBarEntryToGroup(groupUid, widgetId, index) {
    return root.addBarEntry("left", widgetId, index, groupUid);
}

function moveBarEntry(uid, zone, index, targetGroupUid) {
    const target = BarStore.canonicalZone(zone);
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let moving = null;
        let sourceGroup = null;
        ["left", "middle", "right"].forEach(source => {
            if (moving)
                return;
            const lane = lanes[source] || [];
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
                (lanes[z] || []).forEach(entry => {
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
            const insertionIndex = isFinite(numericIndex) ? Math.max(0, Math.min(lanes[target].length, Math.round(numericIndex))) : lanes[target].length;
            lanes[target].splice(insertionIndex, 0, moving);
        }
        if (sourceGroup && (!sourceGroup.members || sourceGroup.members.length === 0)) {
            ["left", "middle", "right"].forEach(z => {
                lanes[z] = lanes[z].filter(e => e !== sourceGroup);
            });
        }
        return true;
    });
}

function removeBarEntry(uid) {
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let removed = false;
        Object.keys(lanes).forEach(zone => {
            const next = [];
            (lanes[zone] || []).forEach(entry => {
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
            lanes[zone] = next;
        });
        return removed;
    });
}

function toggleBarEntryEnabled(uid) {
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        forEachEntryInLanes(lanes, entry => {
            if (entry.uid === uid) {
                entry.enabled = entry.enabled === false;
                changed = true;
            }
        });
        return changed;
    });
}

function createBarCapsuleGroup(zone, index, memberIdsOrUids) {
    const target = BarStore.canonicalZone(zone);
    let createdUid = "";
    const ok = BarStore.withBarConfigs(config => {
        const lanes = editableLanesOf(config);
        const lane = lanes[target] || [];
        const members = [];
        let insertAt = Number.isFinite(Number(index)) ? Math.max(0, Math.min(lane.length, Math.round(Number(index)))) : lane.length;
        const list = Array.isArray(memberIdsOrUids) ? memberIdsOrUids : [];
        const extractedUids = {};
        list.forEach((item, mIdx) => {
            if (typeof item === "string") {
                let found = null;
                ["left", "middle", "right"].forEach(z => {
                    const zLane = lanes[z] || [];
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
        lanes[target] = lane;
        return true;
    });
    return ok ? createdUid : "";
}

function groupBarEntriesInZone(zone, uids) {
    const target = BarStore.canonicalZone(zone);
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
    BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        ["left", "middle", "right"].forEach(zone => {
            if (result)
                return;
            const lane = lanes[zone] || [];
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
    return BarStore.withBarConfigForUid(groupUid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        ["left", "middle", "right"].forEach(zone => {
            const lane = lanes[zone] || [];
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
    return BarStore.withBarConfigForUid(uid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        ["left", "middle", "right"].forEach(zone => {
            const lane = lanes[zone] || [];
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
    return BarStore.withBarConfigForUid(groupUid, config => {
        const lanes = editableLanesOf(config);
        let changed = false;
        ["left", "middle", "right"].forEach(zone => {
            (lanes[zone] || []).forEach(entry => {
                if (entry.uid === groupUid && entry.widgetId === "capsuleGroup" && Object.keys(entry.overrides || {}).length > 0) {
                    entry.overrides = {};
                    changed = true;
                }
            });
        });
        return changed;
    });
}
