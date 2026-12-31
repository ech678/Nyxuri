import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
MATH_JS = REPO / "shell" / "services" / "system" / "SystemMonitorMath.js"
SERVICE = REPO / "shell" / "services" / "system" / "SystemMonitorService.qml"


def run_math(expr):
    lines = MATH_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    result = subprocess.run(["node", "-"], input="\n".join(lines) + "\n" + expr,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class SystemMonitorMathTest(unittest.TestCase):
    def test_history_validation_and_gpu_resolution(self):
        out = run_math("""
const devices = [
  {device: "/dev/nvme0", readBytesPerSecond: 10, writeBytesPerSecond: 20},
  {device: "", readBytesPerSecond: 99, writeBytesPerSecond: 99},
  {device: "/dev/sda", readBytesPerSecond: 30, writeBytesPerSecond: 40}
];
const gpus = [{id: " gpu-b "}, {id: "gpu-a"}, {}, {id: ""}];
console.log(JSON.stringify({
  objs: [isObject({}), isObject([]), isObject(null), isObject("x")],
  numbers: [isFiniteNumber(1), isFiniteNumber(NaN), isFiniteNumber("1"), isFiniteNumber(Infinity)],
  history: [appendHistory([1, 2, 3], 4, 3), appendHistory([1, 2], "bad", 3), appendHistory([1, 2], 3, 10)],
  disks: updateDiskHistories(devices, {"/dev/sda": [1]}, {"/dev/nvme0": [2]}, 3),
  ids: [gpuId(gpus[0]), gpuId(null), gpuId({}), gpuId({id: 7})],
  byId: [gpuById(gpus, "gpu-a"), gpuById(gpus, "missing"), hasGpuId(gpus, "gpu-b"), hasGpuId(gpus, "missing")],
  auto: [resolveAutoGpuId(gpus, ""), resolveAutoGpuId(gpus, "gpu-b"), resolveAutoGpuId([], "")],
  selected: [resolveSelectedGpuId(gpus, "gpu-b", "gpu-a"), resolveSelectedGpuId(gpus, "auto", "gpu-a"), resolveSelectedGpuId(gpus, "missing", "gpu-b")]
}));
""")
        self.assertEqual(out["objs"], [True, False, False, False])
        self.assertEqual(out["numbers"], [True, False, False, False])
        self.assertEqual(out["history"], [[2, 3, 4], [1, 2], [1, 2, 3]])
        self.assertEqual(out["disks"], {
            "reads": {"/dev/nvme0": [10], "/dev/sda": [1, 30]},
            "writes": {"/dev/nvme0": [2, 20], "/dev/sda": [40]},
        })
        self.assertEqual(out["ids"], ["gpu-b", "", "", "7"])
        self.assertEqual(out["byId"], [{"id": "gpu-a"}, {}, True, False])
        self.assertEqual(out["auto"], ["gpu-a", "gpu-b", ""])
        self.assertEqual(out["selected"], [
            {"autoId": "gpu-a", "selected": "gpu-b"},
            {"autoId": "gpu-a", "selected": "gpu-a"},
            {"autoId": "gpu-b", "selected": "gpu-b"},
        ])

    def test_service_delegates_and_keeps_contract_functions(self):
        service = SERVICE.read_text(encoding="utf-8")
        for call in (
            "SystemMonitorMath.appendHistory(values, value, root.historyLimit)",
            "SystemMonitorMath.updateDiskHistories(devices, root.diskReadHistories, root.diskWriteHistories, root.historyLimit)",
            "SystemMonitorMath.resolveAutoGpuId(devices, root._autoGpuId)",
            "SystemMonitorMath.resolveSelectedGpuId(devices, preferred, root._autoGpuId)",
        ):
            self.assertIn(call, service)
        self.assertIn("function allocateConsumerId(prefix)", service)
        self.assertIn("function _readSwapMeminfo(textMeminfo: string): void", service)

    def test_snapshot_validation_and_commit(self):
        out = run_math("""
const tr = s => "T:" + s;
const valid = {schemaVersion: 1, timestampMs: 10, sequence: 2, intervalMs: 1000, cpu: {}, memory: {}, network: {}, gpus: [], disks: [], errors: []};
const errors = {
  notObject: validateSnapshot([], ["cpu"], 1, tr),
  schema: validateSnapshot(Object.assign({}, valid, {schemaVersion: 2}), ["cpu"], 1, tr),
  timestamp: validateSnapshot(Object.assign({}, valid, {timestampMs: "x"}), ["cpu"], 1, tr),
  interval: validateSnapshot(Object.assign({}, valid, {intervalMs: -1}), ["cpu"], 1, tr),
  cpu: validateSnapshot(Object.assign({}, valid, {cpu: null}), ["cpu"], 1, tr),
  memory: validateSnapshot(Object.assign({}, valid, {memory: []}), ["memory"], 1, tr),
  network: validateSnapshot(Object.assign({}, valid, {network: null}), ["network"], 1, tr),
  gpu: validateSnapshot(Object.assign({}, valid, {gpus: {}}), ["gpu"], 1, tr),
  disk: validateSnapshot(Object.assign({}, valid, {disks: "x"}), ["disk"], 1, tr),
  errors: validateSnapshot(Object.assign({}, valid, {errors: {}}), ["cpu"], 1, tr),
  skipped: validateSnapshot({schemaVersion: 1, timestampMs: 10, sequence: 2, intervalMs: 1000, memory: {}, errors: []}, ["memory"], 1, tr),
  valid: validateSnapshot(valid, ["cpu", "memory", "network", "gpu", "disk"], 1, tr)
};
const root = {
  effectiveModules: ["cpu", "memory"],
  effectiveGpuId: "gpu-a", gpuHistory: [1], cpu: null, memory: null, gpus: [], disks: [], network: null, errors: [],
  cpuHistory: [], memoryHistory: [], gpuHistory: [1], networkDownloadHistory: [], networkUploadHistory: [],
  _resolveSelectedGpuId: devices => "gpu-a",
  _updateDiskHistories() {},
  _appendHistory(values, value) { if (typeof value !== "number") return values; const next = values.slice(-2); next.push(value); return next; },
  _gpuById() { return {}; },
  _gpuId() { return ""; }
};
let reloads = 0;
const snapshot = {cpu: {usagePercent: 20}, memory: {usagePercent: 30}, gpus: [{id: "gpu-a"}], disks: [{device: "/dev/sda"}], network: {downloadBytesPerSecond: 5, uploadBytesPerSecond: 6}, errors: [{module: "gpu"}, {module: "cpu"}], timestampMs: 100, sequence: 2, intervalMs: 1000};
commitSnapshot(root, snapshot, () => { reloads += 1; });
console.log(JSON.stringify({
  errors: errors, reloads: reloads,
  originalGpus: snapshot.gpus.length,
  cpu: root.cpu, memory: root.memory, gpus: root.gpus, disks: root.disks, network: root.network,
  errorsKept: root.errors, cpuHistory: root.cpuHistory, memoryHistory: root.memoryHistory,
  gpuHistory: root.gpuHistory, networkHistory: root.networkDownloadHistory,
  state: root.state, timestamp: root.sourceTimestampMs, sequence: root.sequence, interval: root.sourceIntervalMs,
  hasData: root._hasData, errorMessage: root.errorMessage, errorDetails: root.errorDetails
}));
""")
        self.assertEqual(out["errors"], {
            "notObject": "T:The top-level JSON value must be an object",
            "schema": "schemaVersion",
            "timestamp": "T:The timestamp, sequence number, or sampling interval is invalid",
            "interval": "T:The timestamp, sequence number, or sampling interval is invalid",
            "cpu": "T:Missing or invalid CPU data fields",
            "memory": "T:Missing or invalid memory data fields",
            "network": "T:Missing or invalid network data fields",
            "gpu": "T:Missing or invalid GPU data fields",
            "disk": "T:Missing or invalid disk data fields",
            "errors": "T:The devices and errors fields must be arrays",
            "skipped": "",
            "valid": "",
        })
        self.assertEqual(out["reloads"], 1)
        self.assertEqual(out["originalGpus"], 1)
        self.assertEqual(out["cpu"], {"usagePercent": 20})
        self.assertEqual(out["memory"], {"usagePercent": 30})
        self.assertEqual(out["gpus"], [])
        self.assertEqual(out["disks"], [])
        self.assertIsNone(out["network"])
        self.assertEqual(out["errorsKept"], [{"module": "cpu"}])
        self.assertEqual(out["cpuHistory"], [20])
        self.assertEqual(out["memoryHistory"], [30])
        self.assertEqual(out["networkHistory"], [])
        self.assertEqual(out["state"], "ready")
        self.assertEqual((out["timestamp"], out["sequence"], out["interval"]), (100, 2, 1000))
        self.assertTrue(out["hasData"])
        self.assertEqual((out["errorMessage"], out["errorDetails"]), ("", ""))

        service = SERVICE.read_text(encoding="utf-8")
        self.assertIn("return SystemMonitorMath.validateSnapshot(snapshot, modules, root.supportedSchemaVersion, text => I18n.tr(text));", service)
        self.assertIn("SystemMonitorMath.commitSnapshot(root, snapshot, () => swapMeminfo.reload());", service)


if __name__ == "__main__":
    unittest.main()
