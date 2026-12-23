import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
PLUGIN = REPO / "shell" / "plugins" / "clipboard"
KEYS_JS = PLUGIN / "ClipboardKeys.js"
WINDOW = PLUGIN / "ClipboardWindow.qml"

KEY_MAP = {
    "Key_1": 49, "Key_9": 57, "Menu": 16777259, "Escape": 16777216,
    "Backtab": 16777218, "Tab": 16777217, "Down": 16777233, "Up": 16777235,
    "J": 74, "N": 78, "K": 75, "P": 80, "Left": 16777234, "Right": 16777236,
    "Space": 32, "Return": 16777220, "Enter": 16777221, "V": 86, "C": 67,
    "Z": 90, "Backslash": 92, "Delete": 16777223, "D": 68,
}


def run_keys(expr):
    lines = KEYS_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    script = (
        "const ClipboardKeys = (() => {\n" + "\n".join(lines) + "\nreturn {resolveKeyAction}; })();\n"
        "const K = " + json.dumps(KEY_MAP) + ";\n"
        "const base = {notesMode: false, menuOpened: false, quickPreviewOpen: false, showClearConfirm: false, searchText: '', activeCategory: 'all', currentIndex: 1, count: 5, selectedEntryId: 'e1'};\n"
        "function act(key, mods, over) { return ClipboardKeys.resolveKeyAction(Object.assign({key: key, ctrl: false, shift: false, alt: false}, mods || {}), K, Object.assign({}, base, over || {})); }\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ClipboardKeysTest(unittest.TestCase):
    def test_quick_index_menu_and_escape_precedence(self):
        out = run_keys("""
console.log(JSON.stringify({
  alt1: act(K.Key_1, {alt: true}),
  alt5: act(K.Key_1 + 4, {alt: true}),
  alt9: act(K.Key_9, {alt: true}),
  altShift: act(K.Key_1 + 2, {alt: true, shift: true}),
  altOut: act(K.Key_1 + 9, {alt: true}),
  menuOk: act(K.Menu),
  menuEmpty: act(K.Menu, {}, {currentIndex: -1}),
  escMenu: act(K.Escape, {}, {menuOpened: true, quickPreviewOpen: true, showClearConfirm: true, searchText: 'x', activeCategory: 'image'}),
  escPreview: act(K.Escape, {}, {quickPreviewOpen: true, showClearConfirm: true, searchText: 'x', activeCategory: 'image'}),
  escClear: act(K.Escape, {}, {showClearConfirm: true, searchText: 'x', activeCategory: 'image'}),
  escSearch: act(K.Escape, {}, {searchText: 'x', activeCategory: 'image'}),
  escCategory: act(K.Escape, {}, {activeCategory: 'image'}),
  escClose: act(K.Escape)
}));
""")
        self.assertEqual(out["alt1"], {"action": "activate", "select": True, "index": 0, "keepOpen": False, "plainText": False, "autoPaste": True, "accepted": True})
        self.assertEqual(out["alt5"], {"action": "activate", "select": True, "index": 4, "keepOpen": False, "plainText": False, "autoPaste": True, "accepted": True})
        self.assertEqual(out["alt9"], {"action": "", "accepted": True})
        self.assertEqual(out["altShift"], {"action": "activate", "select": True, "index": 2, "keepOpen": True, "plainText": False, "autoPaste": False, "accepted": True})
        self.assertEqual(out["altOut"], {"action": "", "accepted": False})
        self.assertEqual(out["menuOk"], {"action": "contextMenu", "index": 1, "accepted": True})
        self.assertEqual(out["menuEmpty"], {"action": "", "accepted": True})
        self.assertEqual(out["escMenu"], {"action": "closeMenu", "accepted": True})
        self.assertEqual(out["escPreview"], {"action": "closePreview", "accepted": True})
        self.assertEqual(out["escClear"], {"action": "cancelClear", "accepted": True})
        self.assertEqual(out["escSearch"], {"action": "clearSearch", "accepted": True})
        self.assertEqual(out["escCategory"], {"action": "resetCategory", "accepted": True})
        self.assertEqual(out["escClose"], {"action": "requestClose", "accepted": True})

    def test_navigation_and_notes_mode_conditions(self):
        out = run_keys("""
console.log(JSON.stringify({
  tab: act(K.Tab),
  backtab: act(K.Backtab),
  shiftTab: act(K.Tab, {shift: true}),
  ctrlShiftTab: act(K.Tab, {ctrl: true, shift: true}),
  notesTab: act(K.Tab, {}, {notesMode: true}),
  notesBacktab: act(K.Backtab, {}, {notesMode: true}),
  down: act(K.Down),
  ctrlJ: act(K.J, {ctrl: true}),
  ctrlN: act(K.N, {ctrl: true}),
  up: act(K.Up),
  ctrlK: act(K.K, {ctrl: true}),
  ctrlP: act(K.P, {ctrl: true}),
  right: act(K.Right, {}, {notesMode: true}),
  left: act(K.Left, {}, {notesMode: true}),
  rightSearch: act(K.Right, {}, {notesMode: true, searchText: 'x'}),
  rightCtrlSearch: act(K.Right, {ctrl: true}, {notesMode: true, searchText: 'x'}),
  rightAltSearch: act(K.Right, {alt: true}, {notesMode: true, searchText: 'x'}),
  rightNonNotes: act(K.Right, {}, {notesMode: false}),
  space: act(K.Space, {}, {notesMode: true}),
  spaceSearch: act(K.Space, {}, {notesMode: true, searchText: 'x'}),
  spaceCtrlSearch: act(K.Space, {ctrl: true}, {notesMode: true, searchText: 'x'}),
  spaceNoSelection: act(K.Space, {}, {notesMode: true, selectedEntryId: ''}),
  spaceNonNotes: act(K.Space),
  enter: act(K.Return),
  enterShift: act(K.Enter, {shift: true})
}));
""")
        self.assertEqual(out["tab"], {"action": "cycleCategory", "delta": 1, "accepted": True})
        self.assertEqual(out["backtab"], {"action": "cycleCategory", "delta": -1, "accepted": True})
        self.assertEqual(out["shiftTab"], {"action": "cycleCategory", "delta": -1, "accepted": True})
        self.assertEqual(out["ctrlShiftTab"], {"action": "cycleCategory", "delta": -1, "accepted": True})
        self.assertEqual(out["notesTab"], {"action": "", "accepted": True})
        self.assertEqual(out["notesBacktab"], {"action": "", "accepted": True})
        self.assertEqual(out["down"], {"action": "moveVertical", "delta": 1, "accepted": True})
        self.assertEqual(out["ctrlJ"], {"action": "moveVertical", "delta": 1, "accepted": True})
        self.assertEqual(out["ctrlN"], {"action": "moveVertical", "delta": 1, "accepted": True})
        self.assertEqual(out["up"], {"action": "moveVertical", "delta": -1, "accepted": True})
        self.assertEqual(out["ctrlK"], {"action": "moveVertical", "delta": -1, "accepted": True})
        self.assertEqual(out["ctrlP"], {"action": "pinAt", "index": 1, "accepted": True})
        self.assertEqual(out["right"], {"action": "moveHorizontal", "delta": 1, "accepted": True})
        self.assertEqual(out["left"], {"action": "moveHorizontal", "delta": -1, "accepted": True})
        self.assertEqual(out["rightSearch"], {"action": "", "accepted": False})
        self.assertEqual(out["rightCtrlSearch"], {"action": "moveHorizontal", "delta": 1, "accepted": True})
        self.assertEqual(out["rightAltSearch"], {"action": "moveHorizontal", "delta": 1, "accepted": True})
        self.assertEqual(out["rightNonNotes"], {"action": "", "accepted": False})
        self.assertEqual(out["space"], {"action": "toggleQuickPreview", "accepted": True})
        self.assertEqual(out["spaceSearch"], {"action": "", "accepted": False})
        self.assertEqual(out["spaceCtrlSearch"], {"action": "toggleQuickPreview", "accepted": True})
        self.assertEqual(out["spaceNoSelection"], {"action": "", "accepted": True})
        self.assertEqual(out["spaceNonNotes"], {"action": "", "accepted": False})
        self.assertEqual(out["enter"], {"action": "activate", "select": False, "index": 1, "keepOpen": False, "plainText": False, "autoPaste": True, "accepted": True})
        self.assertEqual(out["enterShift"], {"action": "activate", "select": False, "index": 1, "keepOpen": True, "plainText": False, "autoPaste": False, "accepted": True})

    def test_actions_delete_undo_and_unknown(self):
        out = run_keys("""
console.log(JSON.stringify({
  ctrlShiftV: act(K.V, {ctrl: true, shift: true}),
  ctrlShiftC: act(K.C, {ctrl: true, shift: true}),
  ctrlV: act(K.V, {ctrl: true}),
  ctrlZ: act(K.Z, {ctrl: true}),
  ctrlShiftZ: act(K.Z, {ctrl: true, shift: true}),
  ctrlBackslash: act(K.Backslash, {ctrl: true}),
  backslash: act(K.Backslash),
  delShiftFirst: act(K.Delete, {shift: true}),
  delShiftConfirm: act(K.Delete, {shift: true}, {showClearConfirm: true}),
  delShiftEmpty: act(K.Delete, {shift: true}, {count: 0}),
  del: act(K.Delete),
  ctrlD: act(K.D, {ctrl: true}),
  ctrlShiftD: act(K.D, {ctrl: true, shift: true}),
  unknown: act(999),
  ctrlUnknown: act(999, {ctrl: true}),
  menuOnEmpty: act(K.Menu, {}, {count: 0})
}));
""")
        self.assertEqual(out["ctrlShiftV"], {"action": "activate", "select": False, "index": 1, "keepOpen": False, "plainText": True, "autoPaste": True, "accepted": True})
        self.assertEqual(out["ctrlShiftC"], {"action": "activate", "select": False, "index": 1, "keepOpen": False, "plainText": True, "autoPaste": False, "accepted": True})
        self.assertEqual(out["ctrlV"], {"action": "", "accepted": False})
        self.assertEqual(out["ctrlZ"], {"action": "undoDelete", "accepted": True})
        self.assertEqual(out["ctrlShiftZ"], {"action": "undoDelete", "accepted": True})
        self.assertEqual(out["ctrlBackslash"], {"action": "cycleLayout", "accepted": True})
        self.assertEqual(out["backslash"], {"action": "", "accepted": False})
        self.assertEqual(out["delShiftFirst"], {"action": "askClear", "accepted": True})
        self.assertEqual(out["delShiftConfirm"], {"action": "clearAll", "accepted": True})
        self.assertEqual(out["delShiftEmpty"], {"action": "", "accepted": True})
        self.assertEqual(out["del"], {"action": "deleteAt", "index": 1, "accepted": True})
        self.assertEqual(out["ctrlD"], {"action": "deleteAt", "index": 1, "accepted": True})
        self.assertEqual(out["ctrlShiftD"], {"action": "deleteAt", "index": 1, "accepted": True})
        self.assertEqual(out["unknown"], {"action": "", "accepted": False})
        self.assertEqual(out["ctrlUnknown"], {"action": "", "accepted": False})
        self.assertEqual(out["menuOnEmpty"], {"action": "", "accepted": True})

    def test_window_delegates_keys_and_keeps_dispatch(self):
        window = WINDOW.read_text(encoding="utf-8")
        self.assertIn('import "ClipboardKeys.js" as ClipboardKeys', window)
        normalized = "".join(window.split())
        self.assertIn("ClipboardKeys.resolveKeyAction({key:event.key,ctrl:ctrl,shift:shift,alt:alt},root._keyConstants,{", normalized)
        for action in (
            "activate", "contextMenu", "closeMenu", "closePreview", "cancelClear",
            "clearSearch", "resetCategory", "requestClose", "cycleCategory",
            "moveVertical", "pinAt", "moveHorizontal", "toggleQuickPreview",
            "undoDelete", "cycleLayout", "clearAll", "askClear", "deleteAt",
        ):
            self.assertIn(f'case "{action}":', window)
        for token in (
            "Keys.onPressed: event => root.handleOverlayKey(event)",
            "function handleOverlayKey(event): void",
            "function menuIndex()",
            "property string _menuEntryId",
            "readonly property var _keyConstants:",
        ):
            self.assertIn(token, window)
        self.assertNotIn("event.key === Qt.Key_Escape", window)
if __name__ == "__main__":
    unittest.main()
