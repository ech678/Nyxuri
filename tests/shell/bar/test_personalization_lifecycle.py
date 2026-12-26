import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
LIFECYCLE = REPO / "shell" / "services" / "personalization" / "PersonalizationLifecycle.js"
PC = REPO / "shell" / "services" / "PersonalizationConfig.qml"


def run_lifecycle(expr):
    lines = LIFECYCLE.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    script = (
        "const Lifecycle = (() => {\n" + "\n".join(lines) + "\n"
        "return {bind, mergeDirty, save, finishLoad}; })();\n"
        "const {bind: lcBind, mergeDirty, save: lcSave, finishLoad: lcFinishLoad} = Lifecycle;\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class PersonalizationLifecycleTest(unittest.TestCase):
    def test_merge_dirty(self):
        out = run_lifecycle("""
const target = {a: {x: 1, y: 2}, b: 1, c: [1], t: true};
const baseline = {a: {x: 1, y: 2}, b: 1, c: [1], t: false};
const pending = {a: {y: 9, z: 3}, b: 1, c: [2], d: 4};
const same = {x: 1};
console.log(JSON.stringify({
  identity: mergeDirty(same, baseline, null) === same,
  nonObjectPending: mergeDirty(same, baseline, "x") === same,
  merged: mergeDirty(target, baseline, pending),
  emptyPending: mergeDirty(target, baseline, {}),
  noBaseline: mergeDirty(target, null, {b: 5, n: {k: 1}}),
  noTarget: mergeDirty(null, baseline, {b: 5}),
  arraysReplace: mergeDirty({list: [1, 2, 3]}, {list: [1]}, {list: [1, 2]})
}));
""")
        self.assertTrue(out["identity"])
        self.assertTrue(out["nonObjectPending"])
        self.assertEqual(out["merged"], {
            "a": {"x": 1, "y": 9, "z": 3},
            "b": 1,
            "c": [2],
            "t": True,
            "d": 4,
        })
        self.assertEqual(out["emptyPending"], {"a": {"x": 1, "y": 2}, "b": 1, "c": [1], "t": True})
        self.assertEqual(out["noBaseline"], {"a": {"x": 1, "y": 2}, "b": 5, "c": [1], "t": True, "n": {"k": 1}})
        self.assertEqual(out["noTarget"], {"b": 5})
        self.assertEqual(out["arraysReplace"], {"list": [1, 2]})

    def test_save_deferred_and_immediate(self):
        out = run_lifecycle("""
const tree = {bar: {}};
const updates = [];
const root = {
  storeReady: false, loading: false, _hasUnpersistedPreview: true,
  pendingTree: null, toJson: () => tree,
  save() { Lifecycle.bind(root, ConfigService); Lifecycle.save(); }
};
const ConfigService = {updateSections: sections => updates.push(sections)};
Lifecycle.bind(root, ConfigService);
Lifecycle.save();
const deferred = {pending: root.pendingTree, preview: root._hasUnpersistedPreview, updates: updates.length};
root.storeReady = true;
root.pendingTree = null;
root._hasUnpersistedPreview = true;
Lifecycle.save();
const immediate = {pending: root.pendingTree, preview: root._hasUnpersistedPreview, updates: updates.length, last: updates[updates.length - 1]};
root.loading = true;
root._hasUnpersistedPreview = true;
Lifecycle.save();
const loading = {pending: root.pendingTree, preview: root._hasUnpersistedPreview, updates: updates.length};
console.log(JSON.stringify({deferred, immediate, loading}));
""")
        self.assertEqual(out["deferred"], {"pending": {"bar": {}}, "preview": False, "updates": 0})
        self.assertEqual(out["immediate"], {"pending": None, "preview": False, "updates": 1, "last": {"bar": {}}})
        self.assertEqual(out["loading"], {"pending": {"bar": {}}, "preview": False, "updates": 1})

    def test_finish_load_merge_and_events(self):
        out = run_lifecycle("""
const events = [];
const ConfigService = {rawConfig: {a: 1, nested: {x: 1, y: 2}, base: "raw"}};
const root = {
  pendingTree: null, baselineTree: null, loading: false, loaded: false,
  loadFromObject(parsed) { events.push(["load", parsed]); },
  save() { events.push(["save", this.pendingTree, this.baselineTree]); },
  settingsLoaded() { events.push(["loaded", this.loading, this.loaded]); }
};
Lifecycle.bind(root, ConfigService);
root.finishLoad = () => { Lifecycle.bind(root, ConfigService); Lifecycle.finishLoad(); };
root.pendingTree = null;
root.baselineTree = {stale: true};
root.finishLoad();
const noPending = {events: events.slice(), pending: root.pendingTree, baseline: root.baselineTree, loading: root.loading, loaded: root.loaded};
events.length = 0;
root.pendingTree = {a: 9, nested: {y: 7, z: 8}, pendingOnly: true};
root.baselineTree = {a: 1, nested: {x: 1, y: 2}};
root.loaded = false;
root.finishLoad();
const withPending = {events: events.slice(), pending: root.pendingTree, baseline: root.baselineTree, loading: root.loading, loaded: root.loaded};
console.log(JSON.stringify({noPending, withPending}));
""")
        self.assertEqual(out["noPending"]["events"], [
            ["load", {"a": 1, "nested": {"x": 1, "y": 2}, "base": "raw"}],
            ["loaded", False, True],
        ])
        self.assertIsNone(out["noPending"]["pending"])
        self.assertIsNone(out["noPending"]["baseline"])
        self.assertFalse(out["noPending"]["loading"])
        self.assertTrue(out["noPending"]["loaded"])
        self.assertEqual(out["withPending"]["events"], [
            ["load", {"a": 9, "nested": {"x": 1, "y": 7, "z": 8}, "base": "raw", "pendingOnly": True}],
            ["save", None, None],
            ["loaded", False, True],
        ])
        self.assertIsNone(out["withPending"]["pending"])
        self.assertIsNone(out["withPending"]["baseline"])
        self.assertFalse(out["withPending"]["loading"])
        self.assertTrue(out["withPending"]["loaded"])

    def test_config_host_delegates_lifecycle(self):
        source = PC.read_text(encoding="utf-8")
        self.assertIn('import "personalization/PersonalizationLifecycle.js" as PersonalizationLifecycle', source)
        for call in (
            "PersonalizationLifecycle.bind(root, ConfigService);",
            "return PersonalizationLifecycle.mergeDirty(target, baseline, pending);",
            "PersonalizationLifecycle.save();",
            "PersonalizationLifecycle.finishLoad();",
        ):
            self.assertIn(call, source)
        for signature in (
            "function mergeDirty(target, baseline, pending)",
            "function save()",
            "function finishLoad()",
        ):
            self.assertIn(signature, source)


if __name__ == "__main__":
    unittest.main()
