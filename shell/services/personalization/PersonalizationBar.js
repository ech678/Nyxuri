.pragma library

.import "PersonalizationBarNormalize.js" as BarNormalize
.import "PersonalizationBarStore.js" as BarStore
.import "PersonalizationBarLanes.js" as BarLanes
.import "PersonalizationBarCodec.js" as BarCodec

var root = null;

function bind(host, barDefaults, barWidgetDefaults, configService, fontService, paths, sidebarPolicy) {
    root = host;
    BarNormalize.bind(host, barDefaults, barWidgetDefaults, configService);
    BarStore.bind(host, barDefaults, barWidgetDefaults);
    BarLanes.bind(host, barDefaults, barWidgetDefaults);
    BarCodec.bind(host, barDefaults, barWidgetDefaults, configService, fontService, paths, sidebarPolicy);
}

function defaultBarLayoutsFor(position) { return BarNormalize.defaultBarLayoutsFor(position); }
function defaultBarConfigs() { return BarNormalize.defaultBarConfigs(); }
function normalizeBarConfigs(rawConfigs) { return BarNormalize.normalizeBarConfigs(rawConfigs); }
function normalizeBarAxes(raw) { return BarNormalize.normalizeBarAxes(raw); }
function normalizeConfigLanes(rawLanes, sharedSingletons, barId, position) { return BarNormalize.normalizeConfigLanes(rawLanes, sharedSingletons, barId, position); }
function normalizeSingleEntry(raw, uidString, usedSingletons, scope, zone, isNested) { return BarNormalize.normalizeSingleEntry(raw, uidString, usedSingletons, scope, zone, isNested); }
function normalizeLaneEntries(rawLane, zone, usedSingletons, barScope) { return BarNormalize.normalizeLaneEntries(rawLane, zone, usedSingletons, barScope); }
function serializeBarEntry(entry) { return BarNormalize.serializeBarEntry(entry); }
function sparseBarConfigs() { return BarNormalize.sparseBarConfigs(); }
function barConfigsEqual(left, right) { return BarNormalize.barConfigsEqual(left, right); }
function sparseBarConfigEntry(truth, fallback) { return BarNormalize.sparseBarConfigEntry(truth, fallback); }
function outputMatchesSelector(match, screen) { return BarNormalize.outputMatchesSelector(match, screen); }
function resolveBarConfigForScreen(barConfig, screen) { return BarNormalize.resolveBarConfigForScreen(barConfig, screen); }
function barConfigById(id) { return BarStore.barConfigById(id); }
function selectedBaseBarConfig() { return BarStore.selectedBaseBarConfig(); }
function activeBarConfig() { return BarStore.activeBarConfig(); }
function laneEntries(zone) { return BarStore.laneEntries(zone); }
function laneIds(zone) { return BarStore.laneIds(zone); }
function barLayoutEnabledIds(zone) { return BarStore.barLayoutEnabledIds(zone); }
function anyBarUsesWidget(widgetId) { return BarStore.anyBarUsesWidget(widgetId); }
function islandEntry() { return BarStore.islandEntry(); }
function setIslandEntryOverride(key, value) { return BarLanes.setIslandEntryOverride(key, value); }
function capsuleMembers(entry) { return BarStore.capsuleMembers(entry); }
function barConfigIdForUid(uid) { return BarStore.barConfigIdForUid(uid); }
function withBarConfigForUid(uid, mutator) { return BarStore.withBarConfigForUid(uid, mutator); }
function barEntryZone(uid) { return BarStore.barEntryZone(uid); }
function barEntryByUid(uid, barId) { return BarStore.barEntryByUid(uid, barId); }
function barEntryParentGroupUid(uid, barId) { return BarStore.barEntryParentGroupUid(uid, barId); }
function canonicalZone(zone) { return BarStore.canonicalZone(zone); }
function withBarConfigs(mutator) { return BarStore.withBarConfigs(mutator); }
function withBarConfig(barId, mutator) { return BarStore.withBarConfig(barId, mutator); }
function ensureMonitorOverride(config, match) { return BarStore.ensureMonitorOverride(config, match); }
function singletonIdsInUse(configs, exceptConfig, exceptZone) { return BarStore.singletonIdsInUse(configs, exceptConfig, exceptZone); }
function setBarLayouts(left, middle, right) { return BarLanes.setBarLayouts(left, middle, right); }
function setBarLaneEntries(zone, entries) { return BarLanes.setBarLaneEntries(zone, entries); }
function forEachEntryRecursive(config, callback) { return BarLanes.forEachEntryRecursive(config, callback); }
function setBarEntryEnabled(uid, enabled) { return BarLanes.setBarEntryEnabled(uid, enabled); }
function setBarEntryOverride(uid, key, value) { return BarLanes.setBarEntryOverride(uid, key, value); }
function setBarEntryStyle(uid, key, value) { return BarLanes.setBarEntryStyle(uid, key, value); }
function resetBarWidgetOverrides(uid) { return BarLanes.resetBarWidgetOverrides(uid); }
function moveBarComponent(componentId, targetZone, targetIndex) { return BarLanes.moveBarComponent(componentId, targetZone, targetIndex); }
function removeBarComponent(componentId) { return BarLanes.removeBarComponent(componentId); }
function resetBarLanes() { return BarLanes.resetBarLanes(); }
function addBarEntry(zone, widgetId, index, targetGroupUid) { return BarLanes.addBarEntry(zone, widgetId, index, targetGroupUid); }
function addBarEntryToGroup(groupUid, widgetId, index) { return BarLanes.addBarEntryToGroup(groupUid, widgetId, index); }
function moveBarEntry(uid, zone, index, targetGroupUid) { return BarLanes.moveBarEntry(uid, zone, index, targetGroupUid); }
function removeBarEntry(uid) { return BarLanes.removeBarEntry(uid); }
function toggleBarEntryEnabled(uid) { return BarLanes.toggleBarEntryEnabled(uid); }
function createBarCapsuleGroup(zone, index, memberIdsOrUids) { return BarLanes.createBarCapsuleGroup(zone, index, memberIdsOrUids); }
function groupBarEntriesInZone(zone, uids) { return BarLanes.groupBarEntriesInZone(zone, uids); }
function groupEntryWithAdjacent(uid) { return BarLanes.groupEntryWithAdjacent(uid); }
function ungroupBarCapsuleGroup(groupUid) { return BarLanes.ungroupBarCapsuleGroup(groupUid); }
function ejectFromBarCapsuleGroup(uid) { return BarLanes.ejectFromBarCapsuleGroup(uid); }
function setBarCapsuleGroupStyle(groupUid, key, value) { return BarLanes.setBarCapsuleGroupStyle(groupUid, key, value); }
function resetBarCapsuleGroupStyle(groupUid) { return BarLanes.resetBarCapsuleGroupStyle(groupUid); }
function addBarConfig(name) { return BarStore.addBarConfig(name); }
function deleteBarConfig(barId) { return BarStore.deleteBarConfig(barId); }
function setBarEnabled(barId, enabled) { return BarStore.setBarEnabled(barId, enabled); }
function renameBarConfig(barId, name) { return BarStore.renameBarConfig(barId, name); }
function addBarMonitorOverride(barId, match) { return BarStore.addBarMonitorOverride(barId, match); }
function renameBarMonitorOverride(barId, oldMatch, newMatch) { return BarStore.renameBarMonitorOverride(barId, oldMatch, newMatch); }
function deleteBarMonitorOverride(barId, match) { return BarStore.deleteBarMonitorOverride(barId, match); }
function clearBarMonitorAxis(key) { return BarStore.clearBarMonitorAxis(key); }
function clearBarMonitorLanes() { return BarStore.clearBarMonitorLanes(); }
function setBarMonitorEnabled(enabled) { return BarStore.setBarMonitorEnabled(enabled); }
function isAxisOverriddenOnSelectedMonitor(key) { return BarStore.isAxisOverriddenOnSelectedMonitor(key); }
function selectedMonitorHasLanesOverride() { return BarStore.selectedMonitorHasLanesOverride(); }
function barLayoutStateJson() { return BarStore.barLayoutStateJson(); }
function toJson() { return BarCodec.toJson(); }
function barSectionJson() { return BarCodec.barSectionJson(); }
function barSectionRaw() { return BarCodec.barSectionRaw(); }
function barSectionDefaults() { return BarCodec.barSectionDefaults(); }
function diffSparseSection(value, defaults) { return BarCodec.diffSparseSection(value, defaults); }
function configSection(value) { return BarCodec.configSection(value); }
function loadFromObject(parsed) { return BarCodec.loadFromObject(parsed); }
