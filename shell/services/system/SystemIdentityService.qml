pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property int supportedSchemaVersion: 1
    property string commandName: Paths.stableKey
    property var system: ({})
    property bool ready: false
    property bool _initializationStarted: false
    property string errorMessage: ""
    property var _uptimeConsumers: ({})
    property real _baseUptimeSeconds: 0
    property double _uptimeAnchorMs: 0
    property real uptimeSeconds: 0
    property bool _uptimeBaseReady: false
    readonly property bool uptimeActive: Object.keys(_uptimeConsumers).length > 0
    readonly property string accountName: system.systemUser || "user"
    readonly property string hostName: system.hostName || "host"
    readonly property string accountIdentity: accountName + "@" + hostName
    readonly property string wmName: system.wmName || "unknown"
    readonly property string shellName: system.shellName || "unknown"
    readonly property string kernelRelease: system.kernel || "unknown"
    readonly property string architecture: system.architecture || "unknown"
    readonly property string chassis: system.chassis || I18n.tr("Computer")
    readonly property string vendor: system.vendor || ""
    readonly property string productName: system.productName || ""
    readonly property string boardName: system.boardName || ""
    readonly property string biosVersion: system.biosVersion || ""
    readonly property string cpuModelName: system.cpuModelName || ""
    property string gpuModelName: ""
    property string quickshellVersion: ""
    property bool _versionProbeStarted: false
    readonly property int physicalCoreCount: Number(system.physicalCoreCount) || 0
    readonly property int logicalCpuCount: Number(system.logicalCpuCount) || 0
    readonly property real bootTimeMs: Number(system.bootTimeMs) || 0
    readonly property string osAgeText: system.osAgeText || ""
    readonly property string distroId: system.distroId || "linux"
    readonly property string distroName: system.osName || "Linux"
    readonly property string uptimeText: formatUptime(uptimeSeconds)
    readonly property string uptimeCompactText: formatUptimeCompact(uptimeSeconds)

    function setUptimeConsumer(owner, active) {
        const key = String(owner || "").trim();
        if (key === "")
            return;

        const next = Object.assign({}, root._uptimeConsumers);
        if (active)
            next[key] = true;
        else
            delete next[key];
        root._uptimeConsumers = next;
    }

    function _startUptimeSession() {
        root._uptimeBaseReady = false;
        root.uptimeSeconds = 0;
        uptimeFile.path = "";
        uptimeFile.path = "/proc/uptime";
    }

    function _finishUptimeRead() {
        const fields = String(uptimeFile.text() || "").trim().split(/\s+/);
        const value = Number(fields[0]);
        if (!isFinite(value) || value < 0)
            return;

        root._baseUptimeSeconds = value;
        root.uptimeSeconds = value;
        root._uptimeBaseReady = true;
        root._uptimeAnchorMs = Date.now();
    }

    function _updateUptime() {
        if (root._uptimeBaseReady)
            root.uptimeSeconds = root._baseUptimeSeconds + Math.max(0, (Date.now() - root._uptimeAnchorMs) / 1000);
    }

    property var _identityHandle: null
    property var _gpuHandle: null
    property var _versionHandle: null
    function _consumeIdentity(rawText) {
        try {
            const payload = JSON.parse(String(rawText || "").trim());
            if (payload.schemaVersion !== root.supportedSchemaVersion || !payload.system || typeof payload.system !== "object")
                throw new Error("schemaVersion or system field is invalid");

            root.system = payload.system;
            root.ready = true;
            root.errorMessage = "";
        } catch (error) {
            root.errorMessage = I18n.tr("Unable to read system identity");
            console.warn("SystemIdentityService:", error);
        }
    }

    function initialize() {
        if (root._initializationStarted)
            return;

        root._initializationStarted = true;
        root._identityHandle = CommandRunner.run([root.commandName, "sysmon", "system", "--format", "json"], {}, result => {
            root._identityHandle = null;
            if (result.exitCode === 0)
                root._consumeIdentity(result.stdout);
            else
                root.errorMessage = I18n.tr("Unable to read system identity");
        });
    }

    // GPU enumeration is only needed by the Dashboard system-information card.
    // Keep it out of the core identity startup path; the result remains cached
    // for every later consumer and the public gpuModelName API is unchanged.
    function ensureGpuModel() {
        if (!root._gpuHandle && root.gpuModelName === "") {
            root._gpuHandle = CommandRunner.run(["lspci", "-mm"], {}, result => {
                root._gpuHandle = null;
                if (result.exitCode === 0)
                    root.gpuModelName = root._parseGpuModel(result.stdout);
            });
        }
    }

    // On-demand runtime version probe (About page): spawns once, caches.
    function ensureRuntimeVersions() {
        if (root._versionProbeStarted)
            return;
        root._versionProbeStarted = true;
        const envBin = String(Quickshell.env("QS_BIN") || "").trim();
        const candidates = envBin ? [envBin] : ["/opt/qs-rs/bin/qs", "qs-rs", "quickshell"];
        root._probeRuntimeVersion(candidates, 0);
    }

    function _probeRuntimeVersion(candidates, index) {
        if (index >= candidates.length) {
            root._versionHandle = null;
            return;
        }
        root._versionHandle = CommandRunner.run([candidates[index], "--version"], {}, result => {
            root._versionHandle = null;
            if (result.exitCode === 0) {
                const raw = String(result.stdout || "").trim();
                const qsRsMatch = raw.match(/distributed by\s+qs-rs\s+([^\s),]+)/i);
                root.quickshellVersion = qsRsMatch
                    ? ("qs-rs " + qsRsMatch[1])
                    : (raw.split(/\s+/)[1] || "").replace(/,$/, "");
                return;
            }
            root._probeRuntimeVersion(candidates, index + 1);
        });
    }

    function _parseGpuModel(output) {
        const lines = String(output || "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const fields = lines[i].match(/"((?:[^"\\]|\\.)*)"/g);
            if (!fields || fields.length < 4)
                continue;
            if (!/(vga|3d|display)/i.test(fields[0].slice(1, -1)))
                continue;
            return fields[2].slice(1, -1).trim();
        }
        return "";
    }

    function formatUptimeCompact(value) {
        const total = Math.max(0, Math.floor(Number(value) || 0));
        const days = Math.floor(total / 86400);
        const hours = Math.floor((total % 86400) / 3600);
        const minutes = Math.floor((total % 3600) / 60);
        let formatted = "";
        if (days > 0)
            formatted += `${days}d`;
        if (hours > 0)
            formatted += `${formatted ? ", " : ""}${hours}h`;
        if (minutes > 0 || !formatted)
            formatted += `${formatted ? ", " : ""}${minutes}m`;
        return formatted;
    }

    function formatUptime(value) {
        const total = Math.max(0, Math.floor(Number(value) || 0));
        const days = Math.floor(total / 86400);
        const hours = Math.floor((total % 86400) / 3600);
        const minutes = Math.floor((total % 3600) / 60);
        if (days > 0)
            return I18n.tr("%1 days %2 hours").arg(days).arg(hours);

        if (hours > 0)
            return I18n.tr("%1 hours %2 minutes").arg(hours).arg(minutes);

        return I18n.tr("%1 minutes").arg(minutes);
    }

    onUptimeActiveChanged: {
        if (uptimeActive) {
            root._startUptimeSession();
        } else {
            root._uptimeBaseReady = false;
            uptimeFile.path = "";
        }
    }
    Component.onCompleted: ShellStartupService.scheduleBackground("system-identity", () => root.initialize())

    Timer {
        interval: 1000
        repeat: true
        running: root.uptimeActive && root._uptimeBaseReady
        onTriggered: root._updateUptime()
    }

    FileView {
        id: uptimeFile

        path: ""
        watchChanges: false
        blockLoading: true
        onLoaded: root._finishUptimeRead()
        onLoadFailed: error => {
            return console.warn("SystemIdentityService /proc/uptime:", error);
        }
    }

    Component.onDestruction: {
        if (root._identityHandle && typeof root._identityHandle.cancel === "function")
            root._identityHandle.cancel();
        if (root._gpuHandle && typeof root._gpuHandle.cancel === "function")
            root._gpuHandle.cancel();
        if (root._versionHandle && typeof root._versionHandle.cancel === "function")
            root._versionHandle.cancel();
        root._identityHandle = null;
        root._gpuHandle = null;
        root._versionHandle = null;
    }
}
