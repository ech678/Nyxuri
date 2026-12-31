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

    function setBarLayouts(left, middle, right) {
        const zones = {
            left: left,
            middle: middle,
            right: right
        };
        return BarStore.withBarConfigs((config, all) => {
            const usedSingletons = BarStore.singletonIdsInUse(all, config, undefined);
            let changed = false;
            ["left", "middle", "right"].forEach(zone => {
                const next = BarNormalize.normalizeLaneEntries(Array.isArray(zones[zone]) ? zones[zone] : [], zone, usedSingletons, config.id);
                const mine = config.lanes[zone];
                const same = next.length === mine.length && JSON.stringify(next.map(BarNormalize.serializeBarEntry)) === JSON.stringify(mine.map(BarNormalize.serializeBarEntry));
                if (!same) {
                    config.lanes[zone] = next;
                    changed = true;
                }
            });
            return changed;
        });
    }

    // Entry-level replacement (drag reorder): entries arrive verbatim from
    // the live views, so uids, enabled and overrides survive. Unknown ids
    // and duplicate singletons drop (singleton scope: every lane of every
    // bar except the one being replaced).
    function setBarLaneEntries(zone, entries) {
        const target = BarStore.canonicalZone(zone);
        return BarStore.withBarConfigs((config, all) => {
            const usedSingletons = BarStore.singletonIdsInUse(all, config, target);
            const source = Array.isArray(entries) ? entries : [];
            const next = [];
            for (let index = 0; index < source.length; index += 1) {
                const normalized = BarNormalize.normalizeSingleEntry(source[index], index + "+", usedSingletons, config.id, target, false);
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
        return BarStore.withBarConfigForUid(uid, config => {
            let changed = false;
            forEachEntryRecursive(config, entry => {
                if (entry.uid === uid && entry.enabled !== (enabled === true)) {
                    entry.enabled = enabled === true;
                    changed = true;
                }
            });
            return changed;
        });
    }

    // D4b write side of the injection protocol: an override equal to the
    // widget default removes itself, so the file only ever carries real
    // deviations. Applies cleanly to top-level entries, capsuleGroups, and members.
    function setBarEntryOverride(uid, key, value) {
        if (key === "members")
            return false;
        return BarStore.withBarConfigForUid(uid, config => {
            let changed = false;
            forEachEntryRecursive(config, entry => {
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

    function resetBarWidgetOverrides(uid) {
        if (!uid)
            return false;
        return BarStore.withBarConfigForUid(uid, config => {
            let changed = false;
            forEachEntryRecursive(config, entry => {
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
        return BarStore.withBarConfigs((config, all) => {
            const usedSingletons = BarStore.singletonIdsInUse(all, config, undefined);
            const next = BarNormalize.normalizeConfigLanes({}, usedSingletons, config.id, config.axes.position);
            if (JSON.stringify(next) === JSON.stringify(config.lanes))
                return false;
            config.lanes = next;
            return true;
        });
    }

    // Right-click style editor (BarGroupStylePopup) persistence, D4c
    // shape: the style keys are plain overrides on the lane entry (uid
    // addressed, so duplicate widgets style independently — dux per-widget
    // axis lineage). Writers search every zone; a uid only ever matches
    // one entry.
    function setBarEntryStyle(uid, key, value) {
        if (!uid || !key)
            return;
        BarStore.withBarConfigForUid(uid, config => {
            let result = false;
            forEachEntryRecursive(config, entry => {
                if (result || entry.uid !== uid)
                    return;
                if (value === undefined || value === "") {
                    if (entry.overrides[key] !== undefined) {
                        delete entry.overrides[key];
                        result = true;
                    }
                    return;
                }
                if (entry.overrides[key] !== value) {
                    entry.overrides[key] = value;
                    result = true;
                }
            });
            return result;
        });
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

    // The drag layout only accepts widgets the bar actually renders. The set is
    // exactly BarComponentLoader's dispatch table, so ids the project has not
    // implemented are rejected rather than silently stored and ignored.
    function moveBarComponent(componentId, targetZone, targetIndex) {
        const canonical = String(componentId || "");
        if (!BarWidgetDefaults.isKnownId(canonical))
            return false;
        const zone = BarStore.canonicalZone(targetZone);
        return BarStore.withBarConfigs((config, all) => {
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
            if (moving.length === 0 && BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && BarStore.singletonIdsInUse(all, config, undefined).indexOf(canonical) !== -1)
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
        return BarStore.withBarConfigs(config => {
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

    // ---- entry-granular mutations (the settings card's chip operations) ---
    function addBarEntry(zone, widgetId, index, targetGroupUid) {
        const canonical = String(widgetId || "");
        if (!BarWidgetDefaults.isKnownId(canonical))
            return false;
        const target = BarStore.canonicalZone(zone);
        const mutator = (config, all) => {
            if (BarWidgetDefaults.SINGLETON_IDS.indexOf(canonical) !== -1 && (targetGroupUid || BarStore.singletonIdsInUse(all).indexOf(canonical) !== -1))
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
        return targetGroupUid ? BarStore.withBarConfigForUid(targetGroupUid, mutator) : BarStore.withBarConfigs(mutator);
    }

    function addBarEntryToGroup(groupUid, widgetId, index) {
        return root.addBarEntry("left", widgetId, index, groupUid);
    }

    function moveBarEntry(uid, zone, index, targetGroupUid) {
        const target = BarStore.canonicalZone(zone);
        return BarStore.withBarConfigForUid(uid, config => {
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
        return BarStore.withBarConfigForUid(uid, config => {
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
        return BarStore.withBarConfigForUid(uid, config => {
            let changed = false;
            forEachEntryRecursive(config, entry => {
                if (entry.uid === uid) {
                    entry.enabled = entry.enabled === false;
                    changed = true;
                }
            });
            return changed;
        });
    }

    // ---- Noctalia v5 reversible capsuleGroup lifecycle ------------------
    function createBarCapsuleGroup(zone, index, memberIdsOrUids) {
        const target = BarStore.canonicalZone(zone);
        let createdUid = "";
        const ok = BarStore.withBarConfigs(config => {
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
        return BarStore.withBarConfigForUid(groupUid, config => {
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
        return BarStore.withBarConfigForUid(uid, config => {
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
        return BarStore.withBarConfigForUid(groupUid, config => {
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
