
from __future__ import annotations

import json
import os
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT

HARNESS = r"""
const fs = require("fs");
const path = require("path");
const REPO = process.env.NYXURI_REPO;
function libSource(rel) {
  return fs.readFileSync(path.join(REPO, rel), "utf8").split("\n")
    .filter(line => line.trim() !== ".pragma library" && !line.trim().startsWith(".import "))
    .join("\n");
}
function loadLib(rel, re, globals) {
  const src = libSource(rel);
  const names = [...new Set(Array.from(src.matchAll(re), m => m[1]))];
  const gKeys = globals ? Object.keys(globals) : [];
  return new Function(...gKeys, src + "\nreturn {" + names.map(n => JSON.stringify(n) + ":" + n).join(",") + "};")(...gKeys.map(k => globals[k]));
}
const BarDefaults = loadLib("shell/services/bar/BarDefaults.js", /^(?:var|function) ([A-Za-z_]\w*)/gm);
const BarWidgetDefaults = loadLib("shell/services/bar/BarWidgetDefaults.js", /^(?:var|function) ([A-Za-z_]\w*)/gm);
const GestureActions = loadLib("shell/services/bar/BarGestureActions.js", /^(?:var|function) ([A-Za-z_]\w*)/gm);
const Normalize = loadLib("shell/services/PersonalizationNormalize.js", /^(?:var|function) ([A-Za-z_]\w*)/gm);
const ImplPaths = {
  BarNormalize: "shell/services/personalization/PersonalizationBarNormalize.js",
  BarStore: "shell/services/personalization/PersonalizationBarStore.js",
  BarLanes: "shell/services/personalization/PersonalizationBarLanes.js",
  BarCodec: "shell/services/personalization/PersonalizationBarCodec.js"
};
const implModules = {};
const implFns = {};
const movedNames = [];
for (const [name, rel] of Object.entries(ImplPaths)) {
  const src = libSource(rel);
  const deps = { Normalize, GestureActions };
  if (name === "BarStore" || name === "BarLanes") deps.BarNormalize = implModules.BarNormalize;
  if (name === "BarLanes") deps.BarStore = implModules.BarStore;
  implModules[name] = loadLib(rel, /^\s*function ([A-Za-z_]\w*)\(/gm, deps);
  for (const m of src.matchAll(/^(?:    )?function ([A-Za-z_]\w*)\(/gm)) movedNames.push(m[1]);
  Object.assign(implFns, implModules[name]);
}
function loadFacade(modules) {
  const src = libSource("shell/services/personalization/PersonalizationBar.js");
  const names = [...new Set(Array.from(src.matchAll(/^\s*function ([A-Za-z_]\w*)\(/gm), m => m[1]))];
  const args = Object.keys(modules);
  const body = src + "\nreturn {" + names.map(n => JSON.stringify(n) + ":" + n).join(",") + "};";
  return new Function(...args, body)(...args.map(name => modules[name]));
}
const module = loadFacade(implModules);
const host = {
  edgePositions: [{value:"top"},{value:"left"},{value:"bottom"},{value:"right"}],
  defaultBarLayoutLeft: ["workspaces", "media"], defaultBarLayoutMiddle: ["island"], defaultBarLayoutRight: ["tray", "powerButton"],
  defaultRailLayoutLeft: ["launcherButton", "workspaces"], defaultRailLayoutMiddle: ["island"], defaultRailLayoutRight: ["tray", "powerButton"],
  barTrayPinnedItems: [], barTrayInvertPinnedItems: true,
  barMediaBlockBrowsers: false, barMediaBlockedPlayers: [],
  barConfigs: [], selectedBarId: "", saveCalls: 0,
  save() { this.saveCalls += 1; },
  normalizedEdgePosition(v) { return Normalize.normalizedEdgePosition(this.edgePositions, v); },
  normalizedOption(options, value, fallback) { return Normalize.normalizedOption(options, value, fallback); },
  normalizedBoundedInt(v, f, a, b) { return Normalize.normalizedBoundedInt(v, f, a, b); },
  normalizedBoundedReal(v, f, a, b) { return Normalize.normalizedBoundedReal(v, f, a, b); },
  normalizedDurationMs(v) { return Normalize.normalizedDurationMs(v, 0); },
  normalizedEasingMode(v) { return Normalize.normalizedEasingMode([], v); },
  normalizedFillModeMap(v) { return Normalize.normalizedFillModeMap(v, []); },
  normalizedIncluded(v) { return Normalize.normalizedIncluded([], v); },
  normalizedMatugenTemplates(v) { return Normalize.normalizedMatugenTemplates(v); },
  normalizedStringMap(v) { return Normalize.normalizedStringMap(v); },
  normalizedTransition(v) { return Normalize.normalizedTransition([], v); },
  normalizedBezier(v) { return Normalize.normalizedBezier(v); },
  normalizedScreenList(v) { return Normalize.uniqueStrings(v, false); },
  normalizedTrayPinnedItems(v) { return Normalize.uniqueStrings(v, false); },
  normalizedBarCommandList(v) { return Normalize.normalizedBarCommandList(v); },
  normalizedBlockedMediaPlayers(v) { return Normalize.uniqueStrings(v, true); },
  normalizedCursorTheme(v) { return Normalize.normalizedCursorTheme(v); },
  normalizedHorizontalClockAxes(v) { return Normalize.normalizedHorizontalClockAxes(v, {}, {}, {}); },
  normalizedHorizontalClockDigits(v) { return Normalize.normalizedHorizontalClockDigits(v, {}); },
  normalizedHotCornerActions(v) { return Normalize.normalizedHotCornerActions(v, [], []); },
  clampedBarInt(v, a, b, f) { return Normalize.clampedInt(v, a, b, f); },
  cloneMap(m) { return Normalize.cloneMap(m); },
  getSection() { return null; }
};
module.bind(host, BarDefaults, BarWidgetDefaults, {getSection: () => null, declarativeSection: () => null, schemaVersion: 8}, {}, {}, {restoredPositions: x => x});
for (const n of movedNames) host[n] = (...args) => implFns[n](...args);
const laneIds = (bar, zone) => (bar.lanes[zone] || []).map(e => e.widgetId);
const entryUid = (bar, zone, widgetId) => (bar.lanes[zone] || []).find(e => e.widgetId === widgetId).uid;
"""


def run_bar(expr):
    script = HARNESS + "\n" + expr
    env = {**os.environ, "NYXURI_REPO": str(REPO)}
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, env=env, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class PersonalizationBarModelTest(unittest.TestCase):
    def test_defaults_and_normalization(self):
        out = run_bar(r"""
const initial = module.defaultBarConfigs();
host.barConfigs = initial;
const normalized = module.normalizeBarConfigs([
  {
    id: "default", name: "Main", position: "left", layer: "bogus",
    frameThickness: 999, screenList: ["a", "a", "b"],
    lanes: {
      left: ["clock", {id: "tray", enabled: false}, "island"],
      middle: [],
      right: ["island", "island"]
    }
  },
  {id: "default", name: "", lanes: {}},
  {id: "bar2", lanes: {right: ["battery"]}}
]);
const serialized = module.serializeBarEntry(normalized[0].lanes.left[1]);
const sparseEntry = module.sparseBarConfigEntry(normalized[0], {id: "default", name: "Bar", enabled: true, axes: module.normalizeBarAxes({position: "top"}), lanes: module.normalizeConfigLanes({}, [], "default", "top")});
console.log(JSON.stringify({
  initial: initial.map(b => ({id: b.id, name: b.name, left: laneIds(b, "left"), mid: laneIds(b, "middle"), right: laneIds(b, "right"), uid: b.lanes.left[0].uid})),
  ids: normalized.map(b => b.id),
  names: normalized.map(b => b.name),
  first: {
    position: normalized[0].axes.position,
    layer: normalized[0].axes.layer,
    splitSections: normalized[0].axes.splitSections,
    marginEdge: normalized[0].axes.marginEdge,
    frameThickness: normalized[0].axes.frameThickness,
    screens: normalized[0].axes.screenList,
    left: laneIds(normalized[0], "left"),
    middle: laneIds(normalized[0], "middle"),
    right: laneIds(normalized[0], "right"),
    trayEnabled: normalized[0].lanes.left.find(e => e.widgetId === "tray").enabled
  },
  second: {get left() { return laneIds(normalized[1], "left"); }, right: laneIds(normalized[1], "right")},
  third: {right: laneIds(normalized[2], "right")},
  serialized: serialized,
  sparseKeys: Object.keys(sparseEntry),
  sparseHasUid: JSON.stringify(sparseEntry).includes("uid")
}));
""")
        self.assertEqual(out["initial"], [{
            "id": "default", "name": "Bar", "left": ["workspaces", "media"], "mid": ["island"],
            "right": ["tray", "powerButton"], "uid": "workspaces@default.left0",
        }])
        self.assertEqual(out["ids"], ["default", "bar2", "bar3"])
        self.assertEqual(out["names"], ["Main", "Bar", "Bar"])
        self.assertEqual(out["first"]["position"], "left")
        self.assertEqual(out["first"]["layer"], "top")
        self.assertTrue(out["first"]["splitSections"])
        self.assertEqual(out["first"]["marginEdge"], 12)
        self.assertEqual(out["first"]["frameThickness"], 32)
        self.assertEqual(out["first"]["screens"], ["a", "b"])
        self.assertEqual(out["first"]["left"], ["clock", "tray", "island"])
        self.assertEqual(out["first"]["middle"], [])
        self.assertEqual(out["first"]["right"], [])
        self.assertFalse(out["first"]["trayEnabled"])
        self.assertEqual(out["second"], {"left": ["workspaces", "media"], "right": ["tray", "powerButton"]})
        self.assertEqual(out["third"], {"right": ["battery"]})
        self.assertEqual(out["serialized"]["id"], "tray")
        self.assertEqual(out["serialized"]["enabled"], False)
        self.assertNotIn("uid", out["serialized"])
        self.assertIn("lanes", out["sparseKeys"])
        self.assertFalse(out["sparseHasUid"])


class PersonalizationBarStoreTest(unittest.TestCase):
    def test_entry_and_group_mutations_clone_reassign_and_save(self):
        out = run_bar(r"""
host.barConfigs = module.defaultBarConfigs();
host.saveCalls = 0;
const before = host.barConfigs;
const clockUid = entryUid(host.barConfigs[0], "left", "workspaces");
const mediaUid = entryUid(host.barConfigs[0], "left", "media");
const added = module.addBarEntry("right", "battery", 0, "");
const afterAdd = host.barConfigs;
const batteryUid = entryUid(afterAdd[0], "right", "battery");
module.setBarEntryEnabled(batteryUid, false);
const disabled = host.barConfigs[0].lanes.right.find(e => e.widgetId === "battery").enabled;
module.setBarEntryOverride(batteryUid, "displayMode", "always");
const overrideValue = host.barConfigs[0].lanes.right.find(e => e.widgetId === "battery").overrides.displayMode;
module.removeBarEntry(batteryUid);
const afterRemove = laneIds(host.barConfigs[0], "right");
const grouped = module.createBarCapsuleGroup("left", 0, [clockUid, mediaUid]);
const groupUid = host.barConfigs[0].lanes.left[0].uid;
const groupMembers = module.capsuleMembers(host.barConfigs[0].lanes.left[0]).map(e => e.widgetId);
const ungrouped = module.ungroupBarCapsuleGroup(groupUid);
const afterUngroup = laneIds(host.barConfigs[0], "left");
const moved = module.moveBarEntry(clockUid, "middle", 0, "");
const afterMove = laneIds(host.barConfigs[0], "middle");
const checked = module.moveBarEntry(clockUid, "left", 0, "");
console.log(JSON.stringify({
  added, cloneReassigned: before !== afterAdd, saveCalls: host.saveCalls,
  afterAdd: laneIds(afterAdd[0], "right"), disabled, overrideValue,
  afterRemove, grouped, groupUidPrefix: groupUid.startsWith("capsuleGroup@"),
  groupMembers, ungrouped, afterUngroup, moved, afterMove, checked,
  canonical: [module.canonicalZone("left"), module.canonicalZone("right"), module.canonicalZone("unknown")],
  zoneOf: [module.barEntryZone(batteryUid), module.barEntryZone(clockUid)]
}));
""")
        self.assertTrue(out["added"])
        self.assertTrue(out["cloneReassigned"])
        self.assertGreaterEqual(out["saveCalls"], 6)
        self.assertEqual(out["afterAdd"], ["battery", "tray", "powerButton"])
        self.assertFalse(out["disabled"])
        self.assertEqual(out["overrideValue"], "always")
        self.assertEqual(out["afterRemove"], ["tray", "powerButton"])
        self.assertTrue(out["grouped"])
        self.assertTrue(out["groupUidPrefix"])
        self.assertEqual(out["groupMembers"], ["workspaces", "media"])
        self.assertTrue(out["ungrouped"])
        self.assertEqual(out["afterUngroup"], ["workspaces", "media"])
        self.assertTrue(out["moved"])
        self.assertEqual(out["afterMove"], ["workspaces", "island"])
        self.assertTrue(out["checked"])
        self.assertEqual(out["canonical"], ["left", "right", "left"])
        self.assertEqual(out["zoneOf"], ["", "left"])

    def test_multi_bar_store_and_sparse_writer(self):
        out = run_bar(r"""
host.barConfigs = module.defaultBarConfigs();
const secondId = module.addBarConfig("Second");
module.setBarEnabled(secondId, false);
const renamed = module.renameBarConfig(secondId, "Right Rail");
const second = module.barConfigById(secondId);
const selected = module.activeBarConfig().id;
host.selectedBarId = secondId;
const selectedAfter = module.activeBarConfig().id;
const state = JSON.parse(module.barLayoutStateJson());
const deletedDefault = module.deleteBarConfig("default");
const sparseBefore = module.sparseBarConfigs();
module.addBarEntry("left", "battery", 0, "");
const sparseAfter = module.sparseBarConfigs();
const deletedSecond = module.deleteBarConfig(secondId);
const remain = host.barConfigs.map(b => b.id);
const deletedLast = module.deleteBarConfig("default");
console.log(JSON.stringify({
  secondId, renamed, secondEnabled: second.enabled, secondName: second.name,
  secondIsland: laneIds(second, "middle"),
  selected, selectedAfter, state,
  deletedDefault, sparseBefore, sparseAfter,
  deletedSecond, remain, deletedLast,
  selectedNow: host.selectedBarId
}));
""")
        self.assertEqual(out["secondId"], "bar2")
        self.assertTrue(out["renamed"])
        self.assertFalse(out["secondEnabled"])
        self.assertEqual(out["secondName"], "Right Rail")
        self.assertEqual(out["secondIsland"], [])
        self.assertEqual(out["selected"], "default")
        self.assertEqual(out["selectedAfter"], "bar2")
        self.assertEqual([row["id"] for row in out["state"]], ["bar2", "default"])
        self.assertEqual(out["state"][0]["enabled"], False)
        self.assertFalse(out["deletedDefault"])
        self.assertEqual([row["id"] for row in out["sparseBefore"]], ["default", "bar2"])
        self.assertEqual(out["sparseBefore"][0], {"id": "default"})
        self.assertEqual(out["sparseBefore"][1]["enabled"], False)
        self.assertEqual(out["sparseAfter"][0], {"id": "default"})
        self.assertIn("left", out["sparseAfter"][1]["lanes"])
        self.assertTrue(out["deletedSecond"])
        self.assertEqual(out["remain"], ["default"])
        self.assertFalse(out["deletedLast"])
        self.assertEqual(out["selectedNow"], "")

    def test_lane_helpers_and_island_override(self):
        out = run_bar(r"""
host.barConfigs = module.defaultBarConfigs();
host.saveCalls = 0;
const workspacesUid = entryUid(host.barConfigs[0], "left", "workspaces");
module.setBarEntryStyle(workspacesUid, "color", "#ff0000");
const styled = host.barConfigs[0].lanes.left.find(e => e.uid === workspacesUid).overrides.color;
module.setIslandEntryOverride("hideDate", false);
const islandOverrides = host.barConfigs[0].lanes.middle[0].overrides;
module.resetBarWidgetOverrides(workspacesUid);
const cleared = Object.keys(host.barConfigs[0].lanes.left.find(e => e.uid === workspacesUid).overrides).length;
const moved = module.moveBarEntry(workspacesUid, "right", 0, "");
const beforeReset = laneIds(host.barConfigs[0], "right");
const reset = module.resetBarLanes();
console.log(JSON.stringify({
  styled, islandOverrides, cleared, moved, beforeReset, reset,
  afterReset: {left: laneIds(host.barConfigs[0], "left"), right: laneIds(host.barConfigs[0], "right")},
  saveCalls: host.saveCalls
}));
""")
        self.assertEqual(out["styled"], "#ff0000")
        self.assertEqual(out["islandOverrides"], {"hideDate": False})
        self.assertEqual(out["cleared"], 0)
        self.assertTrue(out["moved"])
        self.assertEqual(out["beforeReset"], ["workspaces", "tray", "powerButton"])
        self.assertTrue(out["reset"])
        self.assertEqual(out["afterReset"], {"left": ["workspaces", "media"], "right": ["tray", "powerButton"]})
        self.assertEqual(out["saveCalls"], 5)


class PersonalizationBarCodecTest(unittest.TestCase):
    def test_sparse_diff_and_section_codec(self):
        out = run_bar(r"""
host.barConfigs = module.defaultBarConfigs();
const defaults = module.barSectionDefaults();
const rawDefault = module.barSectionRaw();
const emptySection = module.barSectionJson();
host.barTrayPinnedItems = ["notif"];
host.barMediaBlockedPlayers = ["firefox"];
module.addBarEntry("left", "battery", 0, "");
const raw = module.barSectionRaw();
const sparse = module.barSectionJson();
console.log(JSON.stringify({
  defaultsHasTray: Array.isArray(defaults.tray.pinnedItems),
  rawDefaultEmpty: Object.keys(rawDefault).sort(),
  emptySection,
  rawKeys: Object.keys(raw).sort(),
  rawTray: raw.tray,
  rawMedia: raw.media,
  sparseKeys: Object.keys(sparse).sort(),
  sparseTray: sparse.tray,
  sparseMedia: sparse.media,
  sparseConfigs: sparse.configs,
  configSection: [module.configSection(null), module.configSection([]), module.configSection({a: 1})],
  diff: module.diffSparseSection({a: 1, b: 2, c: [1, 2], nested: {keep: 1, same: true}}, {a: 1, b: 3, c: [1], nested: {same: true}})
}));
""")
        self.assertTrue(out["defaultsHasTray"])
        self.assertEqual(out["rawDefaultEmpty"], ["media", "tray"])
        self.assertEqual(out["emptySection"], {})
        self.assertEqual(out["rawKeys"], ["configs", "media", "tray"])
        self.assertEqual(out["rawTray"], {"pinnedItems": ["notif"], "invertPinnedItems": True})
        self.assertEqual(out["rawMedia"], {"blockBrowsers": False, "blockedPlayers": ["firefox"]})
        self.assertEqual(out["sparseTray"], {"pinnedItems": ["notif"]})
        self.assertEqual(out["sparseMedia"], {"blockedPlayers": ["firefox"]})
        self.assertEqual([c["id"] for c in out["sparseConfigs"]], ["default"])
        self.assertEqual(out["configSection"], [{}, {}, {"a": 1}])
        self.assertEqual(out["diff"], {"b": 2, "c": [1, 2], "nested": {"keep": 1}})


if __name__ == "__main__":
    unittest.main()
