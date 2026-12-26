import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
MATH_JS = REPO / "shell" / "services" / "FilePickerMath.js"
WINDOW = REPO / "shell" / "services" / "FilePickerWindow.qml"
PATH_BAR = REPO / "shell" / "services" / "FilePickerPathBar.qml"


def run_math(expr):
    lines = MATH_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    result = subprocess.run(["node", "-"], input="\n".join(lines) + "\n" + expr,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class FilePickerMathTest(unittest.TestCase):
    def test_paths_urls_and_breadcrumbs(self):
        out = run_math("""
const home = "/home/u";
console.log(JSON.stringify({
  norm: [
    normalizePath("/a//b/../c", home),
    normalizePath("file:///tmp/a%20b", home),
    normalizePath("~", home),
    normalizePath("~/docs/../x", home),
    normalizePath("relative", home),
    normalizePath("/", home),
    normalizePath("file:///bad%ZZ", home)
  ],
  urls: [encodeFileUrl("/tmp/a b", home), encodeFileUrl("", home)],
  inside: breadcrumbModel("/home/u/docs/../pics/a.png", home),
  outside: breadcrumbModel("/usr/local//bin/", home),
  root: breadcrumbModel("/", home),
  images: [".jpg", "A.JPEG", "x.png", "x.svg", "", null].map(v => isImageName(v))
}));
""")
        self.assertEqual(out["norm"], ["/a/c", "/tmp/a b", "/home/u", "/home/u/x", "", "/", "/bad%ZZ"])
        self.assertEqual(out["urls"], ["file:///tmp/a%20b", ""])
        self.assertEqual(out["inside"], {
            "normalized": "/home/u/pics/a.png",
            "homePath": "/home/u",
            "insideHome": True,
            "parts": [
                {"label": "pics", "path": "/home/u/pics"},
                {"label": "a.png", "path": "/home/u/pics/a.png"},
            ],
        })
        self.assertEqual(out["outside"], {
            "normalized": "/usr/local/bin",
            "homePath": "/home/u",
            "insideHome": False,
            "parts": [
                {"label": "usr", "path": "/usr"},
                {"label": "local", "path": "/usr/local"},
                {"label": "bin", "path": "/usr/local/bin"},
            ],
        })
        self.assertEqual(out["root"], {
            "normalized": "/",
            "homePath": "/home/u",
            "insideHome": False,
            "parts": [],
        })
        self.assertEqual(out["images"], [True, True, True, False, False, False])

    def test_window_delegates_and_imports_are_clean(self):
        window = WINDOW.read_text(encoding="utf-8")
        self.assertIn('import "FilePickerMath.js" as FilePickerMath', window)
        self.assertIn("return FilePickerMath.encodeFileUrl(path, root.homeDir);", window)
        self.assertIn("return FilePickerMath.normalizePath(path, root.homeDir);", window)
        self.assertIn("const model = FilePickerMath.breadcrumbModel(path, root.homeDir);", window)
        self.assertIn("return FilePickerMath.isImageName(name);", window)
        self.assertEqual(window.count("import qs.ui\n"), 1)

    def test_keyboard_shortcuts_cover_escape_enter_and_path_editing(self):
        window = WINDOW.read_text(encoding="utf-8")
        path_bar = PATH_BAR.read_text(encoding="utf-8")
        self.assertIn('sequence: "Escape"', window)
        self.assertIn("onActivated: root.handleEscape()", window)
        self.assertIn('sequences: ["Return", "Enter"]', window)
        self.assertIn("onActivated: root.handleReturn()", window)
        self.assertIn("enabled: root.visible", window)
        self.assertIn("function handleEscape()", window)
        self.assertIn("if (pathEditing)\n            cancelPathEditing();\n        else\n            dismiss();", window)
        self.assertIn("function handleReturn()", window)
        self.assertIn("if (pathEditing) {\n            commitPathEditing();\n            return;\n        }", window)
        self.assertIn("if (selectionValid)\n            acceptSelection();", window)
        self.assertIn("Keys.onEscapePressed", path_bar)
        self.assertIn("Keys.onEscapePressed: event => {\n            root.handleEscape();", window)
        self.assertIn("Keys.onReturnPressed: event => {\n            root.handleReturn();", window)
        self.assertIn("Keys.onEnterPressed: event => {\n            root.handleReturn();", window)
        self.assertNotIn("onActiveFocusChanged", path_bar,
                         "path editing must survive transient window focus loss while typing")

    def test_window_requests_activation_and_restores_focus(self):
        window = WINDOW.read_text(encoding="utf-8")
        self.assertIn("function activateWindow()", window)
        self.assertIn("ToplevelManager.toplevels.values.find(window => window.title === root.title)", window)
        self.assertIn("target.activate();", window)
        self.assertIn("function restoreFocus()", window)
        self.assertIn("if (pathEditing) {\n            pathBar.pathEditor.forceActiveFocus();\n            return;\n        }", window)
        self.assertIn("dialogFocus.forceActiveFocus();\n        fileGrid.forceActiveFocus();", window)
        self.assertIn("function requestActivation()", window)
        self.assertIn("target: dialogFocus.Window", window)
        self.assertIn("if (dialogFocus.Window.active)\n                root.restoreFocus();", window)
        self.assertIn("activationRetry.restart();", window)
        self.assertIn("Qt.callLater(root.restoreFocus);", window)
        self.assertNotIn("dialogFocus.forceActiveFocus();\n            fileGrid.forceActiveFocus();\n        });", window)


if __name__ == "__main__":
    unittest.main()
