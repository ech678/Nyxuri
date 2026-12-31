import re
import unittest

from tests.shell._clipboard import CLIPBOARD_SERVICE_MODULES, CLIPBOARD_WINDOW_MODULES
from tests.utils import SHELL_DIR

PLUGIN = SHELL_DIR / "plugins" / "clipboard"
SERVICES = SHELL_DIR / "services"
WINDOW = PLUGIN / "ClipboardWindow.qml"
SERVICE = SERVICES / "input" / "ClipboardService.qml"
RUNTIME = SERVICES / "input" / "ClipboardProcesses.qml"


class ClipboardSplitStructureTest(unittest.TestCase):
    def test_root_files_stay_within_line_budget(self):
        for path in (WINDOW, SERVICE):
            lines = len(path.read_text(encoding="utf-8").splitlines())
            self.assertLessEqual(lines, 850, f"{path.name} exceeds the 850-line budget: {lines}")
        for relative in CLIPBOARD_WINDOW_MODULES:
            self.assertTrue((PLUGIN / relative).is_file(), f"missing window module: {relative}")
        for relative in CLIPBOARD_SERVICE_MODULES:
            self.assertTrue((SERVICES / relative).is_file(), f"missing service module: {relative}")

    def test_window_composes_sibling_components(self):
        window = WINDOW.read_text(encoding="utf-8")
        for name in (
            "ClipboardHeaderBar",
            "ClipboardCategoryBar",
            "ClipboardEntryList",
            "ClipboardEmptyState",
            "ClipboardQuickPreview",
            "ClipboardActionMenu",
            "ClipboardActionToast",
            "ClipboardUndoSnackbar",
        ):
            self.assertIn(f"{name} {{", window, f"window must instantiate {name}")
        for token in (
            "id: headerBar",
            "id: categoryBar",
            "id: entryList",
            "id: entryContextMenu",
            "id: actionErrorToast",
            "function handleOverlayKey(event): void",
            "ClipboardKeys.resolveKeyAction(",
            "ClipboardService.triggerPasteKeystroke(pendingPasteId, pendingPasteShortcut)",
            "Keys.onPressed: event => root.handleOverlayKey(event)",
            'import "../../services/input/ClipboardParser.js" as ClipboardParser',
            "focusInput()",
            "headerBar.focusSearch()",
        ):
            self.assertIn(token, window, f"window root lost contract token: {token}")
        self.assertIn("focusSearch", (PLUGIN / "components" / "ClipboardHeaderBar.qml").read_text(encoding="utf-8"))

    def test_service_keeps_orchestration_and_delegates_process_owner(self):
        service = SERVICE.read_text(encoding="utf-8")
        runtime = RUNTIME.read_text(encoding="utf-8")
        self.assertIn("ClipboardProcesses {", service)
        self.assertIn("property alias clipProcesses: clipboardProcesses", service)
        self.assertIn("id: clipboardProcesses", service)
        for call in (
            "clipProcesses.startProbe(",
            "root.clipProcesses.startList(",
            "root.clipProcesses.startInspect(",
            "root.clipProcesses.startAction(",
            "root.clipProcesses.startDeletePrep(",
            "root.clipProcesses.startUndoRestore(",
            "root.clipProcesses.startPinDecode(",
            "root.clipProcesses.startPaste(",
            "root.clipProcesses.startTextWatcher(",
            "root.clipProcesses.startImageWatcher(",
            "root.clipProcesses.stopWatchers()",
        ):
            self.assertIn(call, service, f"service orchestration must call {call}")
        for token in (
            "function _syncWatchers()",
            "function _restartWatchersForLimit()",
            "function _onWatcherExited()",
            "function _finishList(",
            "function _finishInspect(",
            "function _finishDeletePrep(",
            "function _finishUndo(",
            "function _finishPinDecode(",
            "function _finishPaste(",
            "function _completeAction(",
            "watcherRestartTimer",
            "clipboardDebounceTimer",
            "selfCopyResetTimer",
            "undoExpireTimer",
            "pasteSettleTimer",
            "FileView {",
        ):
            self.assertIn(token, service, f"service root lost orchestration token: {token}")
        for token in (
            "readonly property bool watcherActive",
            "function startProbe(",
            "function startTextWatcher(",
            "function startImageWatcher(",
            "function stopWatchers(",
            "function startList(",
            "function startInspect(",
            "function startPaste(",
            "function startDeletePrep(",
            "function startUndoRestore(",
            "function startPinDecode(",
            "function startAction(",
            "function shutdown()",
            "Component.onDestruction: root.shutdown()",
            "listWatchdog",
            "inspectWatchdog",
            "deletePrepWatchdog",
            "undoRestoreWatchdog",
            "pinDecodeWatchdog",
            "actionWatchdog",
        ):
            self.assertIn(token, runtime, f"runtime owner lost token: {token}")
        self.assertNotIn("Process {", service)
        self.assertNotIn("FileView {", runtime)
        procs = re.findall(r"^    Process \{", runtime, re.M)
        envs = re.findall(r'"XDG_CACHE_HOME": Paths\.xdgCacheHome', runtime)
        self.assertEqual(len(procs), 10)
        self.assertEqual(len(envs), len(procs))
        self.assertIn("Quickshell.Io", service)


if __name__ == "__main__":
    unittest.main()
