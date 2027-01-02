import json
import re
import shutil
import subprocess
import unittest

from tests.utils import REPO_ROOT

SERVICE_PATH = REPO_ROOT / "shell" / "services" / "system" / "MemoryPressureService.qml"
DIAG_JS_PATH = REPO_ROOT / "shell" / "services" / "shell" / "ShellDiagnostics.js"


def _extract_fn(text: str, name: str) -> str:
    start = text.index(f"function {name}(")
    brace = text.index("{", start)
    depth = 1
    end = brace + 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


@unittest.skipUnless(shutil.which("node"), "Node required for MemoryPressureService JS tests")
class MemoryPressureServiceTest(unittest.TestCase):
    def test_parses_status_smaps_rollup_and_maps(self):
        src = SERVICE_PATH.read_text(encoding="utf-8")
        fns = "\n".join(
            _extract_fn(src, name)
            for name in ("_parseKbField", "_parseStatus", "_parseSmapsRollup", "_parseMaps")
        )
        script = f"""
const assert = require('node:assert/strict');
const root = {{
    rssKb: 0, vmHwmKb: 0, rssAnonKb: 0, rssFileKb: 0, rssShmemKb: 0,
    threadCount: 0, pssKb: 0, pssDirtyKb: 0, anonHugePagesKb: 0,
    deletedMemfdCount: 0, lastSampledAt: 0, warningHighRss: false,
    warningThresholdKb: 512 * 1024
}};
{fns}
Object.assign(root, {{ _parseKbField, _parseStatus, _parseSmapsRollup, _parseMaps }});
root._parseStatus(`Name:\\tqs
VmHWM:\\t 976196 kB
VmRSS:\\t 764484 kB
RssAnon:\\t 418728 kB
RssFile:\\t 285372 kB
RssShmem:\\t  60384 kB
Threads:\\t27
`);
root._parseSmapsRollup(`Rss: 764484 kB
Pss: 650525 kB
Pss_Dirty: 509328 kB
AnonHugePages: 225280 kB
`);
root._parseMaps(`/memfd:JSGCHeap:QtQml (deleted)
/usr/lib/libc.so.6
/memfd:JITCode:QtQml (deleted)
`);
assert.equal(root.rssKb, 764484);
assert.equal(root.vmHwmKb, 976196);
assert.equal(root.rssAnonKb, 418728);
assert.equal(root.rssFileKb, 285372);
assert.equal(root.rssShmemKb, 60384);
assert.equal(root.threadCount, 27);
assert.equal(root.warningHighRss, true);
assert.equal(root.pssKb, 650525);
assert.equal(root.pssDirtyKb, 509328);
assert.equal(root.anonHugePagesKb, 225280);
assert.equal(root.deletedMemfdCount, 2);
console.log(JSON.stringify({{ok: true}}));
"""
        proc = subprocess.run(["node", "-"], input=script, text=True, capture_output=True, check=True, timeout=10)
        self.assertEqual(json.loads(proc.stdout), {"ok": True})

    def test_shell_diagnostics_allowlist_includes_memory_fields(self):
        js = "\n".join(
            line for line in DIAG_JS_PATH.read_text(encoding="utf-8").splitlines()
            if not line.strip().startswith(".pragma")
        )
        script = f"""
{js}
const payload = buildDiagnostics({{
    homePath: "/home/alice",
    samplingEnabled: true,
    samplingRssKb: 300000,
    samplingVmHwmKb: 420000,
    samplingRssAnonKb: 150000,
    samplingRssFileKb: 120000,
    samplingRssShmemKb: 30000,
    samplingThreadCount: 12,
    samplingPssKb: 250000,
    samplingPssDirtyKb: 160000,
    samplingAnonHugePagesKb: 0,
    secretShouldNotLeak: "nope"
}});
console.log(JSON.stringify(payload));
"""
        proc = subprocess.run(["node", "-"], input=script, text=True, capture_output=True, check=True, timeout=10)
        payload = json.loads(proc.stdout)
        sampling = payload["sampling"]
        self.assertEqual(sampling["vmHwmKb"], 420000)
        self.assertEqual(sampling["rssAnonKb"], 150000)
        self.assertEqual(sampling["rssFileKb"], 120000)
        self.assertEqual(sampling["rssShmemKb"], 30000)
        self.assertEqual(sampling["threadCount"], 12)
        self.assertEqual(sampling["pssKb"], 250000)
        self.assertEqual(sampling["pssDirtyKb"], 160000)
        self.assertEqual(sampling["anonHugePagesKb"], 0)
        self.assertNotIn("secretShouldNotLeak", payload)
        self.assertNotIn("secretShouldNotLeak", sampling)


    def test_pressure_timer_is_demand_gated_and_keepwarm_is_clean(self):
        src = SERVICE_PATH.read_text(encoding="utf-8")
        self.assertIsNone(
            re.search(r"Timer\s*\{[^}]*\brunning\s*:\s*true\b", src, re.S),
            "MemoryPressureService must not keep an always-running Timer",
        )
        for token in (
            "function acquirePressure()",
            "function releasePressure()",
            "running: root.hasPressureWatchers",
        ):
            self.assertIn(token, src)
        self.assertIsNotNone(re.search(r"readonly property bool hasPressureWatchers:\s*root\.\w+\s*>\s*0", src))

        keep_warm = (REPO_ROOT / "shell" / "services" / "KeepWarm.qml").read_text(encoding="utf-8")
        self.assertIn("pragma ComponentBehavior: Bound", keep_warm)
        self.assertIn("MemoryPressureService.acquirePressure()", keep_warm)
        self.assertIn("MemoryPressureService.releasePressure()", keep_warm)
        self.assertIn("Component.onDestruction:", keep_warm)
        self.assertIsNone(
            re.search(r"\binterval\s*:\s*[^\n]*(?:\?\s*0\b|:\s*0\b)", keep_warm),
            "KeepWarm must not disguise a zero-interval Timer via ternary",
        )

        page_host = (REPO_ROOT / "shell" / "plugins" / "settings" / "SettingsPageHost.qml").read_text(encoding="utf-8")
        self.assertIn("comp.destroy()", page_host)
        self.assertIsNotNone(re.search(r"currentLayer\.pageSource\)\s*===\s*key", page_host))
        self.assertIn("property int prewarmLimit: 6", page_host)


if __name__ == "__main__":
    unittest.main()
