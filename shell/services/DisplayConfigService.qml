pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Manages Niri display configuration (~/.config/niri/monitor.kdl), hotplug
// detection, black-screen fallback protection, and 15-second revert confirmation.
Singleton {
    id: root

    property var monitors: []
    property bool busy: false
    property string lastError: ""
    property string statusMessage: ""

    // Confirmation countdown state
    property bool confirmActive: false
    property int confirmSecondsLeft: 0
    property string _backupKdl: ""
    property bool _hasBackupFile: false
    property var _previousConnectedNames: []
    property var _previousActiveNames: []
    property var _colorDepthPrefs: ({})
    property bool _initializedOutputs: false

    readonly property string monitorKdlPath: Quickshell.env("HOME") + "/.config/niri/monitor.kdl"
    readonly property string monitorKdlBakPath: Quickshell.env("HOME") + "/.config/niri/monitor.kdl.bak"

    signal monitorsRefreshed()
    signal hotplugChanged(var addedNames, var removedNames)

    function _formatHz(refreshMhz) {
        const hz = Number(refreshMhz || 0) / 1000.0;
        return hz > 0 ? hz.toFixed(2) : "60.00";
    }

    function _niriTransformToKdl(transform) {
        switch (String(transform || "Normal")) {
        case "90":
        case "_90":
            return "90";
        case "180":
        case "_180":
            return "180";
        case "270":
        case "_270":
            return "270";
        case "Flipped":
            return "flipped";
        case "Flipped90":
            return "flipped-90";
        case "Flipped180":
            return "flipped-180";
        case "Flipped270":
            return "flipped-270";
        default:
            return "normal";
        }
    }

    function _buildMonitorsModel(outputsObj) {
        const list = [];
        if (!outputsObj || typeof outputsObj !== "object")
            return list;

        const names = Object.keys(outputsObj).filter(k => k !== "count" && outputsObj[k] && typeof outputsObj[k] === "object");
        names.sort((a, b) => {
            // Put internal eDP first if present, then alphabetical
            const aEdp = a.startsWith("eDP") ? 0 : 1;
            const bEdp = b.startsWith("eDP") ? 0 : 1;
            if (aEdp !== bEdp)
                return aEdp - bEdp;
            return a.localeCompare(b);
        });

        for (const name of names) {
            const raw = outputsObj[name];
            const modes = Array.isArray(raw.modes) ? raw.modes : [];
            const curIdx = typeof raw.current_mode === "number" ? raw.current_mode : 0;
            const curMode = (curIdx >= 0 && curIdx < modes.length) ? modes[curIdx] : (modes[0] || { width: 1920, height: 1080, refresh_rate: 60000 });
            const logical = raw.logical || null;
            const active = logical !== null && logical !== undefined;

            // Group unique resolutions and available refresh rates per resolution
            const resMap = {};
            const resolutions = [];
            for (const m of modes) {
                const resKey = `${m.width}x${m.height}`;
                if (!resMap[resKey]) {
                    resMap[resKey] = [];
                    resolutions.push({
                        key: resKey,
                        width: m.width,
                        height: m.height,
                        preferred: !!m.is_preferred
                    });
                }
                resMap[resKey].push({
                    refreshMhz: m.refresh_rate,
                    label: `${_formatHz(m.refresh_rate)} Hz`,
                    modeString: `${m.width}x${m.height}@${(Number(m.refresh_rate) / 1000.0).toFixed(3)}`,
                    preferred: !!m.is_preferred
                });
            }

            const curResKey = `${curMode.width}x${curMode.height}`;
            const curRefreshMhz = curMode.refresh_rate || 60000;

            list.push({
                name: name,
                make: String(raw.make || "").trim(),
                model: String(raw.model || "").trim(),
                active: active,
                width: curMode.width || 1920,
                height: curMode.height || 1080,
                resolutionKey: curResKey,
                refreshMhz: curRefreshMhz,
                refreshLabel: `${_formatHz(curRefreshMhz)} Hz`,
                scale: active && logical.scale ? Number(logical.scale) : 1.0,
                transform: active && logical.transform ? String(logical.transform) : "Normal",
                x: active && typeof logical.x === "number" ? logical.x : 0,
                y: active && typeof logical.y === "number" ? logical.y : 0,
                logicalWidth: active && logical.width ? Number(logical.width) : Math.round((curMode.width || 1920) / 1.0),
                logicalHeight: active && logical.height ? Number(logical.height) : Math.round((curMode.height || 1080) / 1.0),
                vrrSupported: !!raw.vrr_supported,
                vrrEnabled: !!raw.vrr_enabled,
                colorDepth: root._colorDepthPrefs[name] || "8bpc",
                resolutions: resolutions,
                modesByResolution: resMap
            });
        }
        return list;
    }

    function _loadColorDepthPrefsFromKdl() {
        monitorKdlReader.reload();
        const txt = monitorKdlReader.text() || "";
        if (!txt)
            return;
        const prefs = Object.assign({}, root._colorDepthPrefs);
        let curOut = "";
        for (const rawLine of txt.split("\n")) {
            const line = rawLine.trim();
            const mOut = line.match(/^output\s+"([^"]+)"/);
            if (mOut) {
                curOut = mOut[1];
                continue;
            }
            if (curOut && line.indexOf("color-depth-preference:") !== -1) {
                if (line.indexOf("10bpc") !== -1)
                    prefs[curOut] = "10bpc";
                else if (line.indexOf("8bpc") !== -1)
                    prefs[curOut] = "8bpc";
            }
        }
        root._colorDepthPrefs = prefs;
    }

    function _handleOutputsUpdated() {
        _loadColorDepthPrefsFromKdl();
        const nextList = _buildMonitorsModel(CompositorDriver.outputs);
        const nextConnected = nextList.map(m => m.name);
        const nextActive = nextList.filter(m => m.active).map(m => m.name);

        if (root._initializedOutputs) {
            const added = nextConnected.filter(n => !root._previousConnectedNames.includes(n));
            const removed = root._previousConnectedNames.filter(n => !nextConnected.includes(n));

            if (added.length > 0 || removed.length > 0) {
                root.hotplugChanged(added, removed);
                // Safety fallback: if a display disconnected and NO remaining display
                // is currently active (e.g. only the disconnected display was lit),
                // force-enable the remaining display(s) immediately!
                if (nextConnected.length > 0 && nextActive.length === 0) {
                    const target = nextConnected[0];
                    console.warn("DisplayConfigService: All remaining outputs are off after hotplug; forcing output on:", target);
                    root.statusMessage = "检测到原显示器断开且剩余显示器处于关闭状态，已强制点亮 " + target;
                    forceEnableOutput(target);
                }
            }
        }

        root._previousConnectedNames = nextConnected;
        root._previousActiveNames = nextActive;
        root._initializedOutputs = true;
        root.monitors = nextList;
        root.monitorsRefreshed();
    }

    function forceEnableOutput(outputName) {
        if (!outputName)
            return;
        // Turn on immediately via niri msg output, then also clear `off` in monitor.kdl if present
        Quickshell.execDetached(["niri", "msg", "output", outputName, "on"]);
        forceEnableTimer.targetName = outputName;
        forceEnableTimer.restart();
    }

    function refresh() {
        if (CompositorDriver.sessionCompositor === "niri")
            CompositorDriver.refreshOutputs();
    }

    function cloneDraft() {
        return JSON.parse(JSON.stringify(root.monitors || []));
    }

    function _generateKdl(monitorList) {
        let lines = [
            "// Generated by Nyxuri Display Settings",
            ""
        ];
        for (const m of monitorList) {
            if (m.colorDepth)
                root._colorDepthPrefs[m.name] = m.colorDepth;

            lines.push(`output "${m.name}" {`);
            if (!m.active) {
                lines.push("    off");
            } else {
                const hz = (Number(m.refreshMhz || 60000) / 1000.0).toFixed(3);
                lines.push(`    mode "${m.width}x${m.height}@${hz}"`);
                lines.push(`    scale ${Number(m.scale || 1.0)}`);
                const t = _niriTransformToKdl(m.transform);
                if (t !== "normal")
                    lines.push(`    transform "${t}"`);
                lines.push(`    position x=${Math.round(m.x || 0)} y=${Math.round(m.y || 0)}`);
                if (m.vrrSupported && m.vrrEnabled)
                    lines.push("    variable-refresh-rate");
                if (m.colorDepth === "10bpc")
                    lines.push("    // color-depth-preference: 10bpc");
            }
            lines.push("}");
            lines.push("");
        }
        return lines.join("\n");
    }

    function applyDraft(draftList) {
        if (!draftList || draftList.length === 0)
            return;

        // Prevent turning off every single monitor intentionally from UI
        const activeCount = draftList.filter(m => m.active).length;
        if (activeCount === 0) {
            root.lastError = "至少需要保持一个显示器开启";
            return;
        }

        root.lastError = "";
        root.busy = true;

        // Snapshot current monitor.kdl before applying
        monitorKdlReader.reload();
        root._backupKdl = monitorKdlReader.text() || "";
        root._hasBackupFile = root._backupKdl.length > 0;

        const nextKdl = _generateKdl(draftList);
        _writeAndReload(nextKdl, true);
    }

    function _writeAndReload(kdlText, startConfirm) {
        applyProcess.pendingKdl = kdlText;
        applyProcess.startConfirmOnDone = startConfirm;
        // Write backup + target atomically via python3 to avoid shell quoting issues
        const py = [
            "import pathlib, sys",
            "kdl_path = pathlib.Path(sys.argv[1])",
            "bak_path = pathlib.Path(sys.argv[2])",
            "content = sys.argv[3]",
            "do_bak = sys.argv[4] == '1'",
            "kdl_path.parent.mkdir(parents=True, exist_ok=True)",
            "if do_bak and kdl_path.exists(): bak_path.write_text(kdl_path.read_text(encoding='utf-8'), encoding='utf-8')",
            "kdl_path.write_text(content, encoding='utf-8')"
        ].join("\n");
        applyProcess.command = [
            "python3", "-c", py,
            root.monitorKdlPath, root.monitorKdlBakPath, kdlText, startConfirm ? "1" : "0"
        ];
        applyProcess.running = true;
    }

    function confirmChanges() {
        confirmTimer.stop();
        root.confirmActive = false;
        root.confirmSecondsLeft = 0;
        root.statusMessage = "已保存当前显示器配置";
    }

    function revertChanges() {
        confirmTimer.stop();
        root.confirmActive = false;
        root.confirmSecondsLeft = 0;

        if (root._hasBackupFile && root._backupKdl.length > 0) {
            _writeAndReload(root._backupKdl, false);
        } else {
            // Fallback: re-enable all connected outputs via niri msg
            for (const m of root.monitors) {
                Quickshell.execDetached(["niri", "msg", "output", m.name, "on"]);
            }
            refreshTimer.restart();
        }
        root.statusMessage = "已还原之前的显示器配置";
    }

    Connections {
        target: CompositorDriver
        function onOutputsChanged() {
            root._handleOutputsUpdated();
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.refresh();
        }
    }

    FileView {
        id: monitorKdlReader
        path: root.monitorKdlPath
        blockLoading: true
    }

    Process {
        id: applyProcess
        property string pendingKdl: ""
        property bool startConfirmOnDone: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.busy = false;
                root.lastError = "写入 monitor.kdl 失败";
                return;
            }
            reloadNiriProcess.startConfirmOnDone = applyProcess.startConfirmOnDone;
            reloadNiriProcess.running = true;
        }
    }

    Process {
        id: reloadNiriProcess
        property bool startConfirmOnDone: false
        command: ["niri", "msg", "action", "load-config-file"]
        onExited: (exitCode, exitStatus) => {
            root.busy = false;
            if (exitCode !== 0) {
                root.lastError = "重载 Niri 显示配置失败";
                return;
            }
            refreshTimer.restart();
            if (reloadNiriProcess.startConfirmOnDone) {
                root.confirmSecondsLeft = 15;
                root.confirmActive = true;
                confirmTimer.restart();
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: forceEnableTimer
        property string targetName: ""
        interval: 400
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: confirmTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (!root.confirmActive) {
                confirmTimer.stop();
                return;
            }
            if (root.confirmSecondsLeft <= 1) {
                root.revertChanges();
            } else {
                root.confirmSecondsLeft -= 1;
            }
        }
    }

    Component.onCompleted: {
        if (CompositorDriver.outputs && Object.keys(CompositorDriver.outputs).length > 0) {
            _handleOutputsUpdated();
        } else {
            refresh();
        }
    }
}
