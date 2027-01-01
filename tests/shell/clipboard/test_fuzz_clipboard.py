import os
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT
from tests.shell._clipboard import read_clipboard_service

ROOT = REPO_ROOT
SHELL = ROOT / "shell"
CLIPBOARD_PARSER = SHELL / "services" / "input" / "ClipboardParser.js"


def _run_clipboard_parser(expr):
    lines = CLIPBOARD_PARSER.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    script = "\n".join(lines) + "\n" + expr
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ClipboardOpsHelperTest(unittest.TestCase):
    def test_probe_backup_undo_clear_and_inspect(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            state_dir = root / "state"
            cache_dir = root / "cache"
            undo_dir = root / "undo"
            bin_dir.mkdir()
            cache_dir.mkdir()
            store_log = root / "store.log"
            cliphist = bin_dir / "cliphist"
            cliphist.write_text(
                "#!/bin/sh\n"
                "if [ \"$1\" = \"-max-items\" ]; then shift 2; fi\n"
                "case \"$1\" in\n"
                "  decode) printf 'hello ops' ;;\n"
                "  store) cat > \"$STORE_LOG\"; echo stored >> \"$STORE_LOG\" ;;\n"
                "  wipe) echo wiped >> \"$STORE_LOG\" ;;\n"
                "  *) exit 0 ;;\n"
                "esac\n",
                encoding="utf-8",
            )
            cliphist.chmod(0o755)
            wl_copy = bin_dir / "wl-copy"
            wl_copy.write_text("#!/bin/sh\ncat >/dev/null\n", encoding="utf-8")
            wl_copy.chmod(0o755)
            wl_paste = bin_dir / "wl-paste"
            wl_paste.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            wl_paste.chmod(0o755)
            env = dict(os.environ)
            env["PATH"] = str(bin_dir) + os.pathsep + env.get("PATH", "")
            env["STORE_LOG"] = str(store_log)
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"

            def run(*args):
                return subprocess.run(
                    [sys.executable, str(ops), *args],
                    capture_output=True,
                    text=True,
                    timeout=15,
                    env=env,
                )

            probe = run("probe", str(state_dir), str(cache_dir), str(SHELL / "scripts" / "system" / "clipboard-paste.py"))
            self.assertEqual(probe.returncode, 0, probe.stderr)
            for line in ("cliphist=1", "wlCopy=1", "wlPaste=1"):
                self.assertIn(line, probe.stdout)

            backup = run("backup-delete", str(undo_dir), "1", str(undo_dir / "last.bin"))
            self.assertEqual(backup.returncode, 0, backup.stderr)
            self.assertEqual((undo_dir / "last.bin").read_bytes(), b"hello ops")

            undo = run("undo-delete", str(undo_dir), "250", str(undo_dir / "last.bin"))
            self.assertEqual(undo.returncode, 0, undo.stderr)
            self.assertIn("stored", store_log.read_text(encoding="utf-8"))
            self.assertFalse((undo_dir / "last.bin").exists())

            (cache_dir / "1.png").write_bytes(b"cached")
            clear = run("clear", str(cache_dir))
            self.assertEqual(clear.returncode, 0, clear.stderr)
            self.assertEqual(list(cache_dir.iterdir()), [])

            inspect = run("inspect-image", str(cache_dir), "1", str(cache_dir / "1.png"))
            self.assertEqual(inspect.returncode, 0, inspect.stderr)
            self.assertEqual((cache_dir / "1.png").read_bytes(), b"hello ops")


class ClipboardOpsFailureTest(unittest.TestCase):
    def test_undo_failure_keeps_backup_and_reports_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            undo_dir = root / "undo"
            bin_dir.mkdir()
            undo_dir.mkdir()
            backup = undo_dir / "last.bin"
            backup.write_bytes(b"important")
            cliphist = bin_dir / "cliphist"
            cliphist.write_text("#!/bin/sh\ncat >/dev/null\nexit 1\n", encoding="utf-8")
            cliphist.chmod(0o755)
            env = dict(os.environ)
            env["PATH"] = str(bin_dir) + os.pathsep + env.get("PATH", "")
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"
            result = subprocess.run(
                [sys.executable, str(ops), "undo-delete", str(undo_dir), "250", str(backup)],
                capture_output=True,
                text=True,
                timeout=15,
                env=env,
            )
            self.assertEqual(result.returncode, 1)
            self.assertTrue(backup.exists())
            self.assertEqual(backup.read_bytes(), b"important")

    def test_invalid_entry_id_is_rejected_by_inspect(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache_dir = root / "cache"
            cache_dir.mkdir()
            ops = SHELL / "scripts" / "system" / "clipboard-ops.py"
            result = subprocess.run(
                [sys.executable, str(ops), "inspect-image", str(cache_dir), "../evil", str(root / "evil.png")],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((root / "evil.png").exists())


class ClipboardParserTest(unittest.TestCase):
    def test_parsing_helpers_are_pure_and_classify_payloads(self):
        out = _run_clipboard_parser('''
console.log(JSON.stringify({
  hash: hashText("hello"),
  hashLength: hashText("hello").split("_")[1],
  ids: ["abc_1.2", "a b", "../x", ""].map(v => validEntryId(v)),
  truncated: [bodyTruncated("1\\t" + "x".repeat(98)), bodyTruncated("1\\t" + "x".repeat(97))],
  key: previewKey("  a\\n b\\t c  "),
  colors: ["#abc", "rgb(255, 0, 16)", "rgba(1, 2, 3, 0.5)", "nope"].map(v => normalizeColorHex(v)),
  bytes: ["1.5 KiB", "2 MB", "512 B", "1 GiB"].map(v => parseHumanBytes(v)),
  markup: stripBrowserMarkup('<meta http-equiv="content-type" content="text/html"><!--StartFragment--><p>Hello<br>World &amp; more</p><!--EndFragment-->'),
  classes: [
    classifyText("rgb(255, 0, 16)"),
    classifyText("https://example.com/a"),
    classifyText("file:///tmp/a.txt\\nfile:///tmp/b.txt"),
    classifyText("function x() {\\n  return 1;\\n}"),
    classifyText("<div>hi</div>"),
    classifyText("hello world")
  ].map(v => ({subtype: v.textSubtype, kind: v.payloadKind || "text", icon: v.icon, preview: v.preview, files: v.fileCount || 0}))
}));
''')
        self.assertEqual(out['hash'], _run_clipboard_parser('console.log(JSON.stringify(hashText("hello")));'))
        self.assertEqual(out['hashLength'], '5')
        self.assertEqual(out['ids'], [True, False, False, False])
        self.assertEqual(out['truncated'], [True, False])
        self.assertEqual(out['key'], 'a b c')
        self.assertEqual(out['colors'], ['#abc', '#ff0010', '#010203', ''])
        self.assertEqual(out['bytes'], [1536, 2000000, 512, 1073741824])
        self.assertEqual(out['markup'], 'Hello\nWorld & more')
        self.assertEqual([c['subtype'] for c in out['classes']], ['color', 'link', 'file', 'code', 'html', 'plain'])
        self.assertEqual(out['classes'][2]['files'], 2)
        self.assertEqual(out['classes'][2]['preview'], 'a.txt, b.txt')
        self.assertEqual(out['classes'][5]['preview'], 'hello world')

    def test_cliphist_lines_and_pins_parse_in_the_library(self):
        out = _run_clipboard_parser('''
console.log(JSON.stringify({
  text: parseCliphistLine("42\\thello world", [], {}),
  image: parseCliphistLine("7\\t[[ binary data 1.5 KiB PNG 1920x1080 ]]", [], {}),
  binary: parseCliphistLine("8\\t[[ binary data 2 KiB blob ]]", [], {}),
  invalid: parseCliphistLine("no-tab", [], {}),
  pinned: (() => {
    const line = "9\\t" + "x".repeat(120);
    const entry = parseCliphistLine(line, [{id: "pin:1", key: "x".repeat(120)}], {});
    return {id: entry.id, pinned: entry.pinned, pinId: entry.pinId};
  })(),
  pin: buildPinEntry({id: "p1", text: "https://example.com", pinnedAt: 5}),
  categories: [null, {payloadKind: "image"}, {colorHex: "#abc"}, {textSubtype: "link"}, {textSubtype: "code"}, {payloadKind: "file"}, {payloadKind: "file-list"}, {}].map(entryCategory)
}));
''')
        self.assertEqual(out['text']['id'], '42')
        self.assertEqual(out['text']['preview'], 'hello world')
        self.assertEqual(out['text']['payloadKind'], 'text')
        self.assertEqual(out['image']['payloadKind'], 'image')
        self.assertEqual(out['image']['mimeType'], 'image/png')
        self.assertEqual(out['image']['byteSize'], 1536)
        self.assertEqual((out['image']['width'], out['image']['height']), (1920, 1080))
        self.assertEqual(out['image']['preview'], 'PNG 1920×1080')
        self.assertEqual(out['binary']['payloadKind'], 'binary')
        self.assertEqual(out['binary']['byteSize'], 2048)
        self.assertIsNone(out['invalid'])
        self.assertEqual(out['pinned'], {'id': '9', 'pinned': True, 'pinId': 'pin:1'})
        self.assertEqual(out['pin']['icon'], 'link')
        self.assertEqual(out['pin']['characterCount'], 19)
        self.assertEqual(out['pin']['pinId'], 'p1')
        self.assertEqual(out['categories'], ['text', 'image', 'color', 'link', 'code', 'file', 'file', 'text'])


class ClipboardRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_clipboard_scripts_hardening(self):
        clipboard_ops = self.read("scripts/system/clipboard-ops.py")
        self.assertIn("def undo_delete(undo_dir, max_items, file_path):", clipboard_ops)
        self.assertIn('os.path.basename(file_path) != "last.bin"', clipboard_ops)
        self.assertIn('prefix = entry_id + "."', clipboard_ops)
        store = self.read("scripts/system/clipboard-store.sh")
        self.assertIn("tr -dc", store)
        self.assertNotIn("grep -qUa", store)
        copy = self.read("scripts/system/clipboard-copy.sh")
        self.assertIn("trap 'rm -f", copy)


    def test_clipboard_service_uses_argv_helper_not_shell_strings(self):
        source = read_clipboard_service(str(SHELL / "services" / "input" / "ClipboardService.qml"))
        self.assertNotIn('"sh"', source)
        self.assertNotIn("sh -c", source)
        self.assertGreaterEqual(source.count("clipboard-ops.py"), 5)
        self.assertTrue((SHELL / "scripts" / "system" / "clipboard-ops.py").is_file())

    def test_clipboard_pin_dedup_validation_and_watchdogs(self):
        window = self.read("plugins/clipboard/ClipboardWindow.qml")
        self.assertIn("if (entry.pinned === true)", window)
        service = read_clipboard_service(str(SHELL / "services" / "input" / "ClipboardService.qml"))
        self.assertIn("function _validEntryId(value)", service)
        self.assertIn('import "ClipboardParser.js" as ClipboardParser', service)
        parser = self.read("services/input/ClipboardParser.js")
        for fn in ("function validEntryId", "function classifyText", "function parseCliphistLine", "function buildPinEntry"):
            self.assertIn(fn, parser)
        self.assertIn("function entryCategory", parser)
        self.assertNotIn("function _normalizeColorHex", service)
        self.assertIn("return ClipboardParser.parseCliphistLine(rawLine, limitPinnedKeys, root.detailsById);", service)
        window = self.read("plugins/clipboard/ClipboardWindow.qml")
        self.assertIn('import "../../services/input/ClipboardParser.js" as ClipboardParser', window)
        self.assertIn("return ClipboardParser.entryCategory(entry);", window)
        self.assertIn("clipboard_backup_failed", service)
        self.assertIn("clipboard_undo_failed", service)
        self.assertIn("clipboard_pin_failed", service)
        procs = self.read("services/input/ClipboardProcesses.qml")
        self.assertIn("listWatchdog", procs)
        self.assertIn("inspectWatchdog", procs)
        self.assertIn("actionWatchdog", procs)
        self.assertIn("undoRestoreWatchdog", procs)
        self.assertIn("deletePrepWatchdog", procs)
        self.assertIn("pinDecodeWatchdog", procs)
        ops = self.read("scripts/system/clipboard-ops.py")
        self.assertIn(r"clipboard-store\.sh", ops)
        self.assertIn("def private_dir(", ops)

    def test_clipboard_keyboard_menu_and_masonry_guards(self):
        window = self.read("plugins/clipboard/ClipboardWindow.qml")
        self.assertIn("Keys.priority: Keys.BeforeItem", window)
        self.assertIn("root.handleOverlayKey(event)", window)
        self.assertIn("property string _menuEntryId", window)
        self.assertIn("function menuIndex()", window)
        self.assertIn("onCopyTextRequested", window)
        self.assertIn("actionErrorToast", window)
        self.assertIn("ClipboardView.resolveEffectiveCategory(root.activeCategory, counts)", window)
        view = self.read("plugins/clipboard/ClipboardView.js")
        self.assertIn('activeCategory !== "all" && (counts[activeCategory] || 0) === 0', view)
        self.assertIn("ClipboardView.filterEntries(source, effectiveCategory, needle, root.entryCategory)", window)
        masonry = self.read("plugins/clipboard/components/ClipboardMasonryView.qml")
        self.assertIn("function resetView()", masonry)
        self.assertIn("function ensureIndexAvailable(idx: int)", masonry)
        self.assertIn("onVisibleEntriesChanged: recomputeLayout()", masonry)
        preview = self.read("plugins/clipboard/components/ClipboardPreviewPane.qml")
        self.assertIn("signal copyTextRequested(string value)", preview)
        self.assertIn("enabled: root.modalSheet", preview)


if __name__ == "__main__":
    unittest.main()
