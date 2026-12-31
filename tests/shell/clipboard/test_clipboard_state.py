import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
STATE = REPO / "shell" / "services" / "input" / "ClipboardState.js"
PARSER = REPO / "shell" / "services" / "input" / "ClipboardParser.js"
SERVICE = REPO / "shell" / "services" / "input" / "ClipboardService.qml"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    return "\n".join(lines)


def run_state(expr):
    script = load_lib(PARSER) + "\n" + load_lib(STATE) + "\n" + expr
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ClipboardStateTest(unittest.TestCase):
    def test_error_normalization_limits_and_state_codec(self):
        out = run_state("""
const tr = s => "T:" + s;
const errorKeys = Object.keys(ERROR_MESSAGES).length;
console.log(JSON.stringify({
  errorKeys: errorKeys,
  known: normalizeError(null, "cliphist_list_failed", "fallback", tr),
  objectCode: normalizeError({code: "wl_copy_failed", message: "raw"}, "cliphist_list_failed", "fallback", tr),
  custom: normalizeError({code: "custom_code", message: "detail"}, "fallback_code", "fallback", tr),
  fallback: normalizeError("plain", "fallback_code", "fallback", tr),
  limits: ["50", "500", 50, 100, 550, 75, "x", null, 500].map(validHistoryLimit),
  encoded: encodeState(150, [{id: "pin:1", text: "hi"}]),
  decoded: decodeState(encodeState(150, [{id: "pin:1", text: "hi"}])),
  badJson: decodeState("{oops"),
  badLimit: decodeState('{"maxItems": 75, "pins": [{"id": "a", "text": "x"}, {"id": "b", "text": ""}, null]}'),
  empty: decodeState("")
}));
""")
        self.assertEqual(out["errorKeys"], 24)
        self.assertEqual(out["known"], {"code": "cliphist_list_failed", "message": "T:Unable to read clipboard history"})
        self.assertEqual(out["objectCode"], {"code": "wl_copy_failed", "message": "T:wl-copy failed to write the system clipboard"})
        self.assertEqual(out["custom"], {"code": "custom_code", "message": "detail"})
        self.assertEqual(out["fallback"], {"code": "fallback_code", "message": "fallback"})
        self.assertEqual(out["limits"], [True, True, True, True, False, False, False, False, True])
        self.assertEqual(out["decoded"], {"valid": True, "limit": 150, "pins": [{"id": "pin:1", "text": "hi"}]})
        self.assertEqual(out["badJson"], {"valid": False, "limit": None, "pins": []})
        self.assertEqual(out["badLimit"], {"valid": True, "limit": None, "pins": [{"id": "a", "text": "x"}]})
        self.assertEqual(out["empty"], {"valid": True, "limit": None, "pins": []})

    def test_list_lines_and_pin_matching(self):
        out = run_state("""
const many = Array.from({length: 60}, (_, i) => (i + 1) + "\\trow" + i).join("\\n");
const lines = listLines("1\\tfirst\\n\\nno-tab\\n2\\tsecond\\n3\\tthird", 2);
const capped = listLines(many, 50);
const pins = [{id: "pin:1", text: "hello world"}, {id: "pin:2", text: "x".repeat(120)}];
const pinKeys = pinKeyEntries(pins, previewKey);
const entries = [
  {id: "1", preview: "hello world", rawLine: "1\\thello world"},
  {id: "2", preview: "x".repeat(120), rawLine: "2\\t" + "x".repeat(120)},
  {id: "3", preview: "other", rawLine: "3\\tother"},
  {id: "4", payloadKind: "image", preview: "PNG", rawLine: ""},
  {id: "5", payloadKind: "binary", preview: "bin", rawLine: ""}
];
const before = entries[3];
const next = recomputePinFlags(entries, pins, previewKey, bodyTruncated);
console.log(JSON.stringify({
  lines: lines,
  capped: [capped.length, capped[0], capped[49]],
  keys: pinKeys,
  match: [matchPinId(false, "hello world", pinKeys), matchPinId(false, "nope", pinKeys), matchPinId(true, "x".repeat(120), pinKeys)],
  next: next.map(e => ({id: e.id, pinned: e.pinned, pinId: e.pinId})),
  imageSame: next[3] === before,
  plainSame: next[2] === entries[2]
}));
""")
        self.assertEqual(out["lines"], ["1\tfirst", "2\tsecond", "3\tthird"])
        self.assertEqual(out["capped"], [50, "1\trow0", "50\trow49"])
        self.assertEqual(out["keys"], [{"id": "pin:1", "key": "hello world"}, {"id": "pin:2", "key": "x" * 120}])
        self.assertEqual(out["match"], ["pin:1", "", "pin:2"])
        self.assertEqual(out["next"], [
            {"id": "1", "pinned": True, "pinId": "pin:1"},
            {"id": "2", "pinned": True, "pinId": "pin:2"},
            {"id": "3", "pinned": False, "pinId": ""},
            {"id": "4"},
            {"id": "5"},
        ])
        self.assertTrue(out["imageSame"])
        self.assertFalse(out["plainSame"])

    def test_paste_shortcut_matrix(self):
        out = run_state("""
console.log(JSON.stringify({
  explicit: ["ctrl_v", "ctrl_shift_v", "shift_insert", "auto"].map(m => pasteShortcut(m, "whatever")),
  terminals: ["kitty", "org.wezfurlong.wezterm", "com.mitchellh.ghostty"].map(a => pasteShortcut("auto", a)),
  other: [pasteShortcut("auto", "firefox"), pasteShortcut("", ""), pasteShortcut("auto", "org.gnome.Console")].map(v => v)
}));
""")
        self.assertEqual(out["explicit"], ["ctrl_v", "ctrl_shift_v", "shift_insert", "ctrl_v"])
        self.assertEqual(out["terminals"], ["ctrl_shift_v", "ctrl_shift_v", "ctrl_shift_v"])
        self.assertEqual(out["other"], ["ctrl_v", "ctrl_v", "ctrl_shift_v"])

    def test_service_delegates_to_state_library(self):
        service = SERVICE.read_text(encoding="utf-8")
        self.assertIn('import "ClipboardState.js" as ClipboardState', service)
        for call in (
            "return ClipboardState.normalizeError(value, fallbackCode, fallbackMessage, text => I18n.tr(text));",
            "stateFile.setText(ClipboardState.encodeState(root.historyLimit, root.pins));",
            "ClipboardState.pinKeyEntries(root.pins, root._previewKey)",
            "ClipboardState.listLines(stdoutText, root.historyLimit)",
            "return ClipboardState.pasteShortcut(mode, appId);",
            "root.entries = ClipboardState.recomputePinFlags(root.entries, root.pins, root._previewKey, root._bodyTruncated);",
            "const decoded = ClipboardState.decodeState(stateFile.text());",
        ):
            self.assertIn(call, service)
        self.assertNotIn("cliphist_watcher_inactive:", service)


if __name__ == "__main__":
    unittest.main()
