import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO = REPO_ROOT
BAR_DIR = REPO / "shell" / "plugins" / "bar"
MODEL = bar_path("BarModel.js")
BAR = bar_path("Bar.qml")


def run_model(expr):
    lines = MODEL.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "horizontalWanted", "screenSnapshots", "screenSummary",
        "countReadyHorizontalHosts", "hostStatusReport", "probeHostReport",
        "probeHostWindow",
    ]
    script = (
        "const BarModel = (() => {\n" + "\n".join(lines) + "\nreturn {" + ",".join(names) + "}; })();\n"
        "const {" + ",".join(names) + "} = BarModel;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class BarModelTest(unittest.TestCase):
    def test_horizontal_wanted_and_screen_reporting(self):
        out = run_model("""
const state = JSON.stringify([
  {id: "default", enabled: true, position: "top"},
  {id: "bar2", enabled: true, position: "left"},
  {id: "bar3", enabled: false, position: "top"},
  {id: "bar4", enabled: true, position: "right"},
  {id: "bar5", enabled: true, position: "bottom"}
]);
const screens = [
  {name: "HDMI-A-1", width: 1920.4, height: 1080.6},
  {name: "", width: "1280", height: 720},
  {name: null, width: null, height: undefined},
  null
];
console.log(JSON.stringify({
  wanted: horizontalWanted(state),
  screens: screenSnapshots(screens),
  emptyScreens: screenSnapshots(null),
  summary: screenSummary(screenSnapshots(screens)),
  emptySummary: screenSummary([])
}));
""")
        self.assertEqual(out["wanted"], 2)
        self.assertEqual(out["screens"], [
            {"name": "HDMI-A-1", "width": 1920, "height": 1081},
            {"name": "", "width": 1280, "height": 720},
            {"name": "", "width": 0, "height": 0},
            {"name": "", "width": 0, "height": 0},
        ])
        self.assertEqual(out["emptyScreens"], [])
        self.assertEqual(out["summary"], "HDMI-A-1:1920x1081, <empty>:1280x720, <empty>:0x0, <empty>:0x0")
        self.assertEqual(out["emptySummary"], "")

    def test_host_repeater_reports(self):
        out = run_model("""
const items = [
  {hostReady: true, entryVertical: false, modelData: {id: "default", enabled: true, position: "top"}, windowCount: 2, probeWindow: {w: 1280}, statusSnapshot: () => ({id: "default", windows: 2})},
  {hostReady: true, entryVertical: true, modelData: {id: "bar2", enabled: true, position: "left"}, windowCount: 1, probeWindow: {w: 40}, statusSnapshot: () => ({id: "bar2", windows: 1})},
  {hostReady: false, entryVertical: false, modelData: {id: "bar3", enabled: false, position: "top"}, windowCount: 0, probeWindow: null, statusSnapshot: () => ({id: "bar3", windows: 0})},
  null
];
const repeater = {count: items.length, itemAt: i => items[i]};
console.log(JSON.stringify({
  ready: countReadyHorizontalHosts(repeater),
  readyEmpty: countReadyHorizontalHosts({count: 0, itemAt: () => null}),
  statuses: hostStatusReport(repeater),
  probe: JSON.parse(probeHostReport(repeater)),
  probeEmpty: probeHostReport({count: 0, itemAt: () => null}),
  window: probeHostWindow(repeater, "bar2"),
  windowMissing: probeHostWindow(repeater, "missing"),
  windowNull: probeHostWindow(repeater, "bar3")
}));
""")
        self.assertEqual(out["ready"], 1)
        self.assertEqual(out["readyEmpty"], 0)
        self.assertEqual(out["statuses"], [
            {"id": "default", "windows": 2},
            {"id": "bar2", "windows": 1},
            {"id": "bar3", "windows": 0},
        ])
        self.assertEqual(out["probe"], [
            {"id": "default", "enabled": True, "position": "top", "windows": 2},
            {"id": "bar2", "enabled": True, "position": "left", "windows": 1},
            {"id": "bar3", "enabled": False, "position": "top", "windows": 0},
        ])
        self.assertEqual(out["probeEmpty"], "[]")
        self.assertEqual(out["window"], {"w": 40})
        self.assertIsNone(out["windowMissing"])
        self.assertIsNone(out["windowNull"])

    def test_bar_delegates_to_model(self):
        bar = BAR.read_text(encoding="utf-8")
        self.assertIn('import "common/lib/BarModel.js" as BarModel', bar)
        for call in (
            "readonly property int horizontalWanted: BarModel.horizontalWanted(bar.layoutState)",
            "bar.horizontalReady = BarModel.countReadyHorizontalHosts(hostRepeater);",
            "return BarModel.screenSnapshots(Quickshell.screens);",
            "return BarModel.screenSummary(bar.screenSnapshots());",
            "return BarModel.hostStatusReport(hostRepeater);",
            "return BarModel.probeHostReport(hostRepeater);",
            "return BarModel.probeHostWindow(hostRepeater, id);",
        ):
            self.assertIn(call, bar)
        for signature in (
            "function syncHorizontalReady(): void",
            "function screenSnapshots(): var",
            "function screenSummary(): string",
            "function hostStatusReport(): var",
            "function probeHostReport(): string",
            "function probeHostWindow(id): var",
        ):
            self.assertIn(signature, bar)


if __name__ == "__main__":
    unittest.main()
