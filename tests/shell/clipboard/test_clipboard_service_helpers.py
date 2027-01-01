import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SERVICES = REPO / "shell" / "services" / "input"
PARSER = SERVICES / "ClipboardParser.js"
HISTORY = SERVICES / "ClipboardHistory.js"
PROBE = SERVICES / "ClipboardProbe.js"
ACTIONS = SERVICES / "ClipboardActions.js"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    lines = [ln for ln in lines if not ln.strip().startswith(".import ")]
    return "\n".join(lines)


def run_helpers(expr):
    script = "\n".join([
        load_lib(PARSER),
        "const ClipboardParser = { stripBrowserMarkup, classifyText, hashText, previewKey, entryCategory, parseCliphistLine, buildPinEntry };",
        load_lib(HISTORY),
        load_lib(PROBE),
        load_lib(ACTIONS),
        expr,
    ])
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ClipboardHistoryHelperTest(unittest.TestCase):
    def test_prune_builds_inspect_results_and_pin_plans(self):
        out = run_helpers("""
const active = [
  {id: "1", payloadKind: "text", preview: "raw"},
  {id: "7", payloadKind: "image", preview: "PNG"},
  {id: "8", payloadKind: "text", preview: "keep"}
];
const detailsById = {1: {searchText: "old"}, 7: {preview: "old"}, 9: {searchText: "drop"}};
const pruned = pruneDetails(detailsById, active);
const prunedSame = pruneDetails({1: detailsById[1]}, [{id: "1"}]);
const textResult = inspectResult({
  id: "1",
  entry: active[0],
  stdoutText: "<!--StartFragment--><p>Hello &amp; World</p><!--EndFragment-->",
  exitCode: 0,
  cachePath: "",
  fileUrl: "",
  detailsById: detailsById,
  entries: active,
  discard: false
});
const imageResult = inspectResult({
  id: "7",
  entry: active[1],
  stdoutText: "",
  exitCode: 0,
  cachePath: "/cache/7.png",
  fileUrl: "file:///cache/7.png",
  detailsById: {},
  entries: active,
  discard: false
});
const malformedImage = inspectResult({
  id: "7",
  entry: active[1],
  stdoutText: "fallback text",
  exitCode: 0,
  cachePath: "",
  fileUrl: "",
  detailsById: {},
  entries: active,
  discard: false
});
const failed = inspectResult({
  id: "1", entry: active[0], stdoutText: "x", exitCode: 1,
  cachePath: "", fileUrl: "", detailsById: {}, entries: active, discard: false
});
const discarded = inspectResult({
  id: "1", entry: active[0], stdoutText: "x", exitCode: 0,
  cachePath: "", fileUrl: "", detailsById: {}, entries: active, discard: true
});
const pins = [{id: "pin:p1", text: "pinned text"}, {id: "pin:p2", text: "other"}];
const buildPin = p => ({id: p.id, isPin: true, preview: p.text});
const toggle = [
  togglePinPlan(active, pins, "pin:p1", buildPin),
  togglePinPlan(active, pins, "1", buildPin),
  togglePinPlan(active, pins, "7", buildPin),
  togglePinPlan(active, pins, "missing", buildPin),
  togglePinPlan(active, pins, "", buildPin),
  togglePinPlan([Object.assign({}, active[0], {pinned: true, pinId: "pin:p1"})], pins, "1", buildPin)
];
console.log(JSON.stringify({
  prunedChanged: pruned.changed,
  prunedKeys: Object.keys(pruned.details).sort(),
  prunedSameChanged: prunedSame.changed,
  text: textResult,
  image: imageResult,
  malformed: {ok: malformedImage.ok, kind: malformedImage.kind, subtype: malformedImage.detailsById["7"].textSubtype},
  failed: failed,
  discarded: discarded,
  findEntry: findEntry(active, pins, "8", buildPin),
  findPin: findEntry(active, pins, "pin:p2", buildPin),
  findMissing: findEntry(active, pins, "missing", buildPin),
  detail: detailEntry(active, pins, {1: {searchText: "detail"}}, "1", buildPin),
  detailPin: detailEntry(active, pins, {}, "pin:p1", buildPin),
  toggle: toggle,
  canPin: [
    canPinEntry(active, pins, "1", buildPin),
    canPinEntry(active, pins, "7", buildPin),
    canPinEntry(active, pins, "pin:p1", buildPin),
    canPinEntry(active, pins, "missing", buildPin)
  ]
}));
""")
        self.assertTrue(out["prunedChanged"])
        self.assertEqual(out["prunedKeys"], ["1", "7"])
        self.assertFalse(out["prunedSameChanged"])
        self.assertTrue(out["text"]["ok"])
        self.assertEqual(out["text"]["kind"], "text")
        self.assertNotIn("entries", out["text"])
        detail = out["text"]["detailsById"]["1"]
        self.assertEqual(detail["searchText"], "Hello & World")
        self.assertEqual(detail["preview"], "Hello & World")
        self.assertEqual(detail["wordCount"], 3)
        self.assertEqual(detail["textLineCount"], 1)
        self.assertEqual(detail["characterCount"], len("Hello & World"))
        self.assertEqual(detail["byteSize"], detail["characterCount"])
        self.assertEqual(detail["textSubtype"], "plain")
        self.assertTrue(out["image"]["ok"])
        self.assertEqual(out["image"]["kind"], "image")
        self.assertEqual(out["image"]["detailsById"]["7"]["previewUrl"], "file:///cache/7.png")
        self.assertEqual(out["image"]["entries"][1]["previewUrl"], "file:///cache/7.png")
        self.assertNotIn("previewUrl", out["image"]["entries"][2])
        self.assertEqual(out["malformed"], {"ok": True, "kind": "text", "subtype": "plain"})
        self.assertEqual(out["failed"], {"ok": False})
        self.assertEqual(out["discarded"], {"ok": False})
        self.assertEqual(out["findEntry"]["id"], "8")
        self.assertEqual(out["findPin"], {"id": "pin:p2", "isPin": True, "preview": "other"})
        self.assertIsNone(out["findMissing"])
        self.assertEqual(out["detail"], {"searchText": "detail"})
        self.assertEqual(out["detailPin"]["id"], "pin:p1")
        self.assertEqual(out["toggle"], [
            {"action": "unpin", "id": "pin:p1"},
            {"action": "pin", "id": "1"},
            None,
            None,
            None,
            {"action": "unpin", "id": "pin:p1"},
        ])
        self.assertEqual(out["canPin"], [True, False, False, False])

    def test_pin_dedup_and_inspect_queue_selection(self):
        out = run_helpers("""
const hash = s => "h" + s.length;
const first = addPin([], "hello", hash);
const duplicateId = addPin(first.pins, "hello", hash);
const duplicateText = addPin([{id: "pin:other", text: "hello"}], "hello", hash);
const prepended = addPin([{id: "pin:x", text: "keep"}], "new", hash);
const find = id => (id === "9" ? {id: "9", payloadKind: "image"} : null);
const prioritized = nextInspect(["2", "3", "9"], "9", find);
const queued = nextInspect(["2", "3", "2"], "", find);
const empty = nextInspect([], "", find);
console.log(JSON.stringify({
  first: first,
  duplicateId: duplicateId,
  duplicateText: duplicateText,
  prepended: prepended,
  prioritized: {id: prioritized.id, queue: prioritized.queue, entry: prioritized.entry},
  queued: {id: queued.id, queue: queued.queue, entry: queued.entry},
  empty: empty
}));
""")
        self.assertTrue(out["first"]["changed"])
        self.assertEqual(out["first"]["pins"][0]["id"], "pin:h5")
        self.assertEqual(out["first"]["pins"][0]["text"], "hello")
        self.assertIsInstance(out["first"]["pins"][0]["pinnedAt"], int)
        self.assertFalse(out["duplicateId"]["changed"])
        self.assertFalse(out["duplicateText"]["changed"])
        self.assertTrue(out["prepended"]["changed"])
        self.assertEqual([p["id"] for p in out["prepended"]["pins"]], ["pin:h3", "pin:x"])
        self.assertEqual(out["prioritized"], {"id": "9", "queue": ["2", "3"], "entry": {"id": "9", "payloadKind": "image"}})
        self.assertEqual(out["queued"], {"id": "2", "queue": ["3"], "entry": None})
        self.assertEqual(out["empty"], {"id": "", "queue": [], "entry": None})


class ClipboardProbeHelperTest(unittest.TestCase):
    def test_probe_output_parses_dependencies_capabilities_and_paste(self):
        out = run_helpers("""
const full = parseProbeOutput([
  "cliphist=1",
  "wlCopy=1",
  "wlPaste=1",
  "setpriv=1",
  "extWatcher=1",
  'pasteJson={"supported":true,"backend":"wtype","tools":{"wtype":true,"virtualKeyboard":false,"ydotool":true}}'
].join("\\n"));
const missingPaste = parseProbeOutput("cliphist=1\\nwlCopy=1\\nwlPaste=0\\n");
const unsupported = parseProbeOutput("cliphist=1\\nwlCopy=1\\nwlPaste=1\\npasteJson={\\"supported\\":false,\\"backend\\":\\"none\\"}\\n");
const malformed = parseProbeOutput("cliphist=1\\npasteJson={oops\\n");
console.log(JSON.stringify({full: full, missingPaste: missingPaste, unsupported: unsupported, malformed: malformed}));
""")
        self.assertEqual(out["full"]["dependencies"], {
            "cliphist": True,
            "wlCopy": True,
            "wlPaste": True,
            "virtualKeyboard": False,
            "wtype": True,
            "ydotool": True,
        })
        self.assertTrue(out["full"]["canPaste"])
        self.assertEqual(out["full"]["pasteBackend"], "wtype")
        self.assertEqual(out["full"]["capabilities"], {
            "inspect": True,
            "preview": True,
            "mimeRestore": True,
            "mimeAwareStore": True,
            "autoPaste": True,
        })
        self.assertTrue(out["full"]["hasSetpriv"])
        self.assertTrue(out["full"]["externalWatcherDetected"])
        self.assertEqual(out["missingPaste"]["dependencies"]["wlPaste"], False)
        self.assertFalse(out["missingPaste"]["canPaste"])
        self.assertEqual(out["missingPaste"]["pasteBackend"], "none")
        self.assertFalse(out["missingPaste"]["capabilities"]["inspect"])
        self.assertFalse(out["missingPaste"]["capabilities"]["autoPaste"])
        self.assertFalse(out["unsupported"]["canPaste"])
        self.assertFalse(out["unsupported"]["capabilities"]["autoPaste"])
        self.assertTrue(out["unsupported"]["capabilities"]["inspect"])
        self.assertEqual(out["malformed"]["pasteBackend"], "none")
        self.assertFalse(out["malformed"]["canPaste"])
        self.assertFalse(out["malformed"]["externalWatcherDetected"])


class ClipboardActionsHelperTest(unittest.TestCase):
    def test_restore_plans_keep_command_arguments_and_stdin(self):
        out = run_helpers("""
console.log(JSON.stringify({
  copy: restorePlan("/bin/copy.sh", "42", false, true),
  copyPlain: restorePlan("/bin/copy.sh", "42", true, false),
  pin: restorePinPlan("/bin/copy.sh", "pin:1", "pinned", true),
  pinPlainFalse: restorePinPlan("/bin/copy.sh", "pin:1", "pinned", false),
  text: restoreTextPlan("/bin/copy.sh", "body", true),
  textKeep: restoreTextPlan("/bin/copy.sh", "body", false)
}));
""")
        self.assertEqual(out["copy"], {
            "name": "restore",
            "id": "42",
            "command": ["/bin/copy.sh", "--id", "42", "--skip-history"],
            "stdinPayload": "",
            "stdinEnabled": False,
            "selfCopy": True,
        })
        self.assertEqual(out["copyPlain"]["command"], ["/bin/copy.sh", "--id", "42", "--plain"])
        self.assertEqual(out["pin"]["command"], ["/bin/copy.sh", "--skip-history", "--plain"])
        self.assertEqual(out["pin"]["stdinPayload"], "pinned")
        self.assertTrue(out["pin"]["stdinEnabled"])
        self.assertEqual(out["pinPlainFalse"]["command"], ["/bin/copy.sh", "--skip-history"])
        self.assertEqual(out["text"]["command"], ["/bin/copy.sh", "--plain", "--skip-history"])
        self.assertEqual(out["text"]["id"], "text")
        self.assertEqual(out["text"]["stdinPayload"], "body")
        self.assertTrue(out["text"]["stdinEnabled"])
        self.assertEqual(out["textKeep"]["command"], ["/bin/copy.sh", "--plain"])


if __name__ == "__main__":
    unittest.main()
