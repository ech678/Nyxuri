"""Boundary unit tests for pure JS helper modules extracted across Pillars 10-12."""

from __future__ import annotations

import json
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

NODE = shutil.which("node")


def _run_js(rel_path: str, expr: str, exports: list[str]) -> object:
    if not NODE:
        raise unittest.SkipTest("node is not installed")
    src = (SHELL_DIR / rel_path).read_text(encoding="utf-8")
    lines = [
        ln for ln in src.splitlines()
        if not ln.startswith(".pragma ") and not ln.startswith(".import ")
    ]
    export_obj = ", ".join(exports)
    code = (
        f"const M = (() => {{\n{chr(10).join(lines)}\nreturn {{{export_obj}}};\n}})();\n"
        f"console.log(JSON.stringify(({expr})));\n"
    )
    proc = subprocess.run([NODE, "-e", code], capture_output=True, text=True, timeout=15)
    if proc.returncode != 0:
        raise AssertionError(f"node failed for {rel_path}:\n{proc.stderr}\n{proc.stdout}")
    return json.loads(proc.stdout.strip())


@unittest.skipUnless(NODE, "node is required for JS boundary tests")
class TestExtractedJsModules(unittest.TestCase):
    def test_notification_model(self):
        out = _run_js(
            "services/NotificationModel.js",
            """(() => {
              const items = [
                { notificationId: 1, appName: 'AppA', appIcon: 'image://qsimage/1', image: 'file:///x.png', body: 'hi', summary: 's', receivedAt: 10, popup: true, isTransient: false, urgency: 1 },
                { notificationId: 2, appName: '', appIcon: 'icon', image: '', body: null, summary: undefined, receivedAt: 20, popup: false, isTransient: true, urgency: 0 },
                { notificationId: 3, appName: 'AppA', appIcon: '', image: '', body: 'new', summary: 's2', receivedAt: 30, popup: true, isTransient: false, urgency: 2 },
              ];
              const idx = M.buildDerivedIndexes(items, 'System');
              return {
                timeout0: M.popupTimeoutMs(0, 5000),
                timeoutNeg: M.popupTimeoutMs(-10, 5000),
                timeoutPos: M.popupTimeoutMs(1234.6, 5000),
                qsimg: M.durableHistorySource('image://qsimage/abc'),
                normal: M.durableHistorySource('file:///a.png'),
                parsedCount: JSON.parse(M.stringifyList(items)).length,
                popupIds: idx.popupList.map(n => n.notificationId),
                appOrder: idx.appNameList,
                bodyNull: M.notifToJSON(items[1]).body,
              };
            })()""",
            ["popupTimeoutMs", "durableHistorySource", "notifToJSON", "stringifyList", "appNameListForGroups", "groupsForList", "buildDerivedIndexes"],
        )
        self.assertEqual(out["timeout0"], 5000)
        self.assertEqual(out["timeoutNeg"], 5000)
        self.assertEqual(out["timeoutPos"], 1235)
        self.assertEqual(out["qsimg"], "")
        self.assertEqual(out["normal"], "file:///a.png")
        self.assertEqual(out["parsedCount"], 2)
        self.assertEqual(out["popupIds"], [3, 1])
        self.assertEqual(out["appOrder"], ["AppA", "System"])
        self.assertEqual(out["bodyNull"], "")

    def test_niri_protocol(self):
        out = _run_js(
            "plugins/niri/NiriProtocol.js",
            """(() => {
              const r1 = M.projectWorkspacesChanged({}, [
                { id: 2, idx: 2, output: 'DP-1', is_active: true, is_focused: true, active_window_id: 9 },
                { id: 1, idx: 1, output: 'DP-1', is_active: false, is_focused: false },
              ]);
              const r2 = M.projectWorkspaceActivated(r1.workspacesMap, { id: 1, focused: true });
              const miss = M.projectWorkspaceActivated(r1.workspacesMap, { id: 99, focused: true });
              const w1 = M.projectWindowOpenedOrChanged([{ id: 10, title: 'a' }], { id: 10, title: 'b' });
              const w2 = M.projectWindowOpenedOrChanged(w1, { id: 11, title: 'c' });
              const l1 = M.projectWindowLayoutsChanged(w2, [[10, { pos_in_scrolling_layout: [2, 1] }]]);
              return {
                sortedIds: r1.sorted.map(w => w.id),
                activeAfter: r2.workspacesMap[1].isActive,
                prevActiveAfter: r2.workspacesMap[2].isActive,
                miss,
                wLen: w2.length,
                wTitle: w2[0].title,
                col: l1[0].layoutColumn,
                row: l1[0].layoutRow,
                noChange: M.projectWindowLayoutsChanged(w2, null),
              };
            })()""",
            ["projectWorkspacesChanged", "projectWorkspaceActivated", "projectWindowOpenedOrChanged", "projectWindowLayoutsChanged"],
        )
        self.assertEqual(out["sortedIds"], [1, 2])
        self.assertTrue(out["activeAfter"])
        self.assertFalse(out["prevActiveAfter"])
        self.assertIsNone(out["miss"])
        self.assertEqual(out["wLen"], 2)
        self.assertEqual(out["wTitle"], "b")
        self.assertEqual((out["col"], out["row"]), (2, 1))
        self.assertIsNone(out["noChange"])

    def test_umbriel_protocol(self):
        out = _run_js(
            "plugins/umbriel/UmbrielProtocol.js",
            """(() => {
              const inc = M.extractIncludePaths({ include: { files: ['~/a.toml', 'b.toml', '/c.toml', 'b.toml'] } }, '/base', '/home/u', '/cfg');
              const merged = M.mergeIncludePaths(['/cfg/main.toml'], ['/cfg/main.toml', '/home/u/a.toml'], '/cfg/main.toml');
              const noMerge = M.mergeIncludePaths(['/home/u/a.toml'], ['/home/u/a.toml'], '/cfg/main.toml');
              const outs = M.mapOutputs([{ name: 'DP-1', logical: { scale: 1.5 } }, { bad: true }]);
              const ws = M.projectWorkspaces({}, [{ id: 5, idx: 1, output: 'DP-1', is_active: true, is_focused: true }]);
              return { inc, merged, noMerge, dir: M.dirOf('/a/b/c.toml', '/cfg'), scale: outs['DP-1'].scale, count: Object.keys(outs).length, outName: ws.currentOutput };
            })()""",
            ["resolveConfigPath", "extractIncludePaths", "dirOf", "mergeIncludePaths", "mapOutputs", "projectWorkspaces"],
        )
        self.assertEqual(out["inc"], ["/home/u/a.toml", "/base/b.toml", "/c.toml"])
        self.assertEqual(out["merged"], ["/cfg/main.toml", "/home/u/a.toml"])
        self.assertIsNone(out["noMerge"])
        self.assertEqual(out["dir"], "/a/b")
        self.assertEqual(out["scale"], 1.5)
        self.assertEqual(out["count"], 1)
        self.assertEqual(out["outName"], "DP-1")

    def test_default_apps_parser(self):
        out = _run_js(
            "services/shell/DefaultAppsParser.js",
            """(() => {
              const rw = M.rewriteTerminalList('# comment\\nfoot.desktop\\nkitty.desktop\\n', 'kitty.desktop', 'bad');
              let err = '';
              try { M.rewriteTerminalList('', '../bad', 'invalid'); } catch (e) { err = e.message; }
              return {
                local: M.localPath('file:///tmp/a%20b.txt'),
                norm: M.normalizeDesktopId('kitty.desktop.desktop'),
                bad: M.normalizeDesktopId('../etc/passwd'),
                gio: M.parseGioApplications('Default: firefox.desktop\\nOther: code.desktop\\n'),
                termDefault: M.terminalDefault('# c\\n+skip\\n-skip\\nalacritty.desktop:args\\n'),
                rw,
                err,
              };
            })()""",
            ["localPath", "emptyState", "normalizeDesktopId", "parseGioApplications", "terminalLineId", "terminalDefault", "rewriteTerminalList"],
        )
        self.assertEqual(out["local"], "/tmp/a b.txt")
        self.assertEqual(out["norm"], "kitty.desktop")
        self.assertEqual(out["bad"], "")
        self.assertEqual(out["gio"], ["firefox.desktop", "code.desktop"])
        self.assertEqual(out["termDefault"], "alacritty.desktop")
        self.assertEqual(out["rw"], "# comment\nkitty.desktop\nfoot.desktop\n")
        self.assertEqual(out["err"], "invalid")

    def test_template_wallpaper_umbriel_bar_launcher_ui_prefs(self):
        tpl = _run_js(
            "services/theme/TemplateServiceLogic.js",
            """M.buildDisplayEntries([
              { id: 'a', group: 'g1', valid: true, origin: 'builtin', hasPostHook: true, postHook: 'h1', outputPath: '/o1' },
              { id: 'b', group: 'g1', valid: false, error: 'bad', origin: 'builtin', hasPostHook: false, outputPath: '/o2' },
              { id: 'solo', group: '', valid: true, origin: 'user', hasPostHook: false, outputPath: '/o3' }
            ], { b: 'errB' }, () => true)""",
            ["buildDisplayEntries"],
        )
        self.assertEqual(len(tpl), 2)
        self.assertFalse(tpl[0]["valid"])
        self.assertEqual(tpl[0]["memberIds"], ["a", "b"])
        self.assertIn("errB", tpl[0]["renderError"])

        wp = _run_js(
            "plugins/wallpaper/WallpaperServiceLogic.js",
            "({ s: M.shaderFillMode('Fit'), d: M.shaderFillMode('unknown'), p: M.parentFolder('/a/b/c.png'), q: M.qtFillMode('Tile', { Stretch: 0, PreserveAspectFit: 1, PreserveAspectCrop: 2, Tile: 3, TileVertically: 4, TileHorizontally: 5, Pad: 6 }) })",
            ["shaderFillMode", "parentFolder", "qtFillMode"],
        )
        self.assertEqual(wp, {"s": 1, "d": 2, "p": "/a/b", "q": 3})

        uf = _run_js(
            "plugins/umbriel/UmbrielSettingsFormat.js",
            "({ s: M.stateLabel('ready', x => x), n: M.applicationName('', x => x), c: M.capabilityText(['keyboard', 'pointer'], x => x), p: M.persistText('remembered', x => x) })",
            ["stateLabel", "applicationName", "globalShortcutSubtext", "capabilityText", "persistText"],
        )
        self.assertEqual(uf, {"s": "Ready", "n": "Unidentified application", "c": "Keyboard + Pointer", "p": "Remembered"})

        bg = _run_js(
            "plugins/bar/settings/BarSectionGridMath.js",
            "({ h: M.resolveGroupColorToken('#112233', { m3primary: 'P' }), f: M.resolveGroupColorToken('bogus', { m3primary: 'P' }), d1: M.hasDistinctGroupColor('layer1'), d2: M.hasDistinctGroupColor('primaryContainer') })",
            ["resolveGroupColorToken", "hasDistinctGroupColor"],
        )
        self.assertEqual(bg, {"h": "#112233", "f": "P", "d1": False, "d2": True})

        ln = _run_js(
            "plugins/launcher/components/LauncherNavMath.js",
            "({ m: M.normalizedMode('APPS'), bad: M.normalizedMode('nope'), i: M.modeIndex('files'), f: M.modeForIndex(99, 3) })",
            ["normalizedMode", "modeIndex", "modeForIndex"],
        )
        self.assertEqual(ln, {"m": "apps", "bad": "", "i": 2, "f": "files"})

        up = _run_js(
            "services/UiPreferencesMath.js",
            "({ gpu: M.normalizedSystemMonitorGpuId('  '), d: M.normalizedDiskDevice('', 'follow-io'), iv1: M.normalizedSystemMonitorIntervalMs(10), iv2: M.normalizedSystemMonitorIntervalMs('x'), a: M.allowedValue('z', ['a', 'b'], 'a') })",
            ["normalizedSystemMonitorGpuId", "normalizedDiskDevice", "normalizedSystemMonitorIntervalMs", "allowedValue"],
        )
        self.assertEqual(up, {"gpu": "auto", "d": "follow-io", "iv1": 100, "iv2": -1, "a": "a"})

    def test_commons_file_utils_and_date_format(self):
        fu = _run_js(
            "commons/lib/FileUtils.js",
            "({ b0: M.humanReadableSize(0), kb: M.humanReadableSize(2048), mb: M.humanReadableSize(5 * 1024 * 1024) })",
            ["humanReadableSize"],
        )
        self.assertTrue(fu["b0"])
        self.assertIn("2", str(fu["kb"]))
        df = _run_js(
            "commons/lib/DateFormat.js",
            "({ zh: M.isChinese('zh_CN'), en: M.isChinese('en_US'), wd: M.shortWeekdays('zh_CN').length, cwd: M.calendarWeekdays('en_US').length })",
            ["isChinese", "isTraditionalChinese", "shortWeekdays", "compactDate", "calendarWeekdays", "monthTitle"],
        )
        self.assertTrue(df["zh"])
        self.assertFalse(df["en"])
        self.assertEqual((df["wd"], df["cwd"]), (7, 7))


if __name__ == "__main__":
    unittest.main()
