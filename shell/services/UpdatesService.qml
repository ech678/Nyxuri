pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    property string state: "idle"
    property int officialCount: 0
    property int aurCount: 0
    property var officialPackages: []
    property var aurPackages: []
    property string errorMessage: ""
    property double lastCheckedAt: 0

    property string officialBinary: ""
    property string aurBinary: ""
    property bool _officialProbing: false
    property int _aurIndex: 0
    property int _generation: 0
    property int _officialProbeGeneration: 0
    property int _officialProcessGeneration: 0
    property int _aurProbeGeneration: 0
    property int _aurProcessGeneration: 0

    readonly property int count: root.officialCount + root.aurCount
    readonly property bool ready: root.state === "ready"
    readonly property bool hasUpdates: root.count > 0
    readonly property bool updateAdvised: root.hasUpdates
    readonly property bool updateStronglyAdvised: root.officialPackages.concat(root.aurPackages).some(name => root.criticalPackages.indexOf(String(name)) !== -1)

    readonly property var criticalPackages: ["linux", "linux-lts", "linux-zen", "linux-hardened", "linux-firmware", "glibc", "systemd", "pacman", "openssl", "sudo", "nss", "polkit", "nvidia", "nvidia-dkms", "nvidia-utils", "mesa", "wayland", "quickshell"]

    readonly property var aurCandidates: ["yay", "paru"]
    readonly property int refreshIntervalMs: 6 * 60 * 60 * 1000
    property var _leaseOwners: ({})
    property int leaseCount: 0
    property int _leaseSequence: 0

    signal refreshed

    function parsePackages(text) {
        const names = [];
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; i += 1) {
            const line = lines[i].trim();
            if (line.length === 0)
                continue;
            const name = line.split(/\s+/)[0];
            if (name.length > 0 && names.indexOf(name) === -1)
                names.push(name);
        }
        return names;
    }

    function envValue(name) {
        return String(Quickshell.env(name) || "");
    }

    function beginRefresh() {
        if (root.state === "checking")
            return false;
        root.state = "checking";
        root.errorMessage = "";
        root.officialPackages = [];
        root.aurPackages = [];
        root._aurIndex = 0;
        root._generation += 1;
        refreshTimeout.restart();
        root.startOfficial();
        return true;
    }

    function refresh() {
        return root.beginRefresh();
    }

    function allocateLeaseId(prefix) {
        root._leaseSequence += 1;
        return String(prefix || "updates") + ":" + root._leaseSequence;
    }

    function acquire(owner) {
        const key = String(owner || "");
        if (key === "" || root._leaseOwners[key] === true)
            return;
        const next = Object.assign({}, root._leaseOwners);
        next[key] = true;
        root._leaseOwners = next;
        root.leaseCount = Object.keys(next).length;
        if (root.leaseCount === 1) {
            refreshTimer.start();
            if (root.state === "idle" && root.lastCheckedAt === 0)
                scheduleTimer.restart();
        }
    }

    function release(owner) {
        const key = String(owner || "");
        if (root._leaseOwners[key] !== true)
            return;
        const next = Object.assign({}, root._leaseOwners);
        delete next[key];
        root._leaseOwners = next;
        root.leaseCount = Object.keys(next).length;
        if (root.leaseCount === 0) {
            scheduleTimer.stop();
            refreshTimer.stop();
        }
    }

    function startOfficial() {
        const override = root.envValue("NYXURI_UPDATES_OFFICIAL_CMD");
        if (override.length > 0) {
            root.runOfficial(override);
            return;
        }
        root._officialProbing = true;
        root._officialProbeGeneration = root._generation;
        root.probeOfficial("checkupdates");
    }

    function probeOfficial(binary) {
        officialProbe.command = ["which", binary];
        officialProbe.running = true;
    }

    function runOfficial(binary) {
        root.officialBinary = binary;
        const args = binary === "pacman" ? ["pacman", "-Qu"] : [binary];
        officialProcess.running = false;
        officialProcess.command = args;
        root._officialProcessGeneration = root._generation;
        officialProcess.running = true;
    }

    function finishOfficial(exitCode) {
        if (exitCode === 0 || exitCode === 1 || exitCode === 2) {
            root.officialPackages = root.parsePackages(officialOutput.text);
            root.officialCount = root.officialPackages.length;
            root.startAur();
            return;
        }
        root.errorMessage = I18n.tr("Update check failed");
        root.state = "error";
        refreshTimeout.stop();
    }

    function startAur() {
        const override = root.envValue("NYXURI_UPDATES_AUR_HELPER");
        if (override.length > 0) {
            root.runAur(override);
            return;
        }
        root.probeAur();
    }

    function probeAur() {
        if (root._aurIndex >= root.aurCandidates.length) {
            root.finishAur(-1);
            return;
        }
        aurProbe.command = ["which", root.aurCandidates[root._aurIndex]];
        root._aurProbeGeneration = root._generation;
        aurProbe.running = true;
    }

    function runAur(binary) {
        root.aurBinary = binary;
        aurProcess.running = false;
        aurProcess.command = [binary, "-Qu", "--aur"];
        root._aurProcessGeneration = root._generation;
        aurProcess.running = true;
    }

    function finishAur(exitCode) {
        if (exitCode !== -1 && exitCode !== 0 && exitCode !== 1 && exitCode !== 2) {
            root.errorMessage = I18n.tr("Update check failed");
            root.state = "error";
            refreshTimeout.stop();
            return;
        }
        if (exitCode === 0 || exitCode === 1 || exitCode === 2)
            root.aurPackages = root.parsePackages(aurOutput.text);
        else
            root.aurPackages = [];
        root.aurCount = root.aurPackages.length;
        root.state = "ready";
        root.lastCheckedAt = Date.now();
        refreshTimeout.stop();
        root.refreshed();
    }

    Component.onCompleted: {
        if (root.state === "idle" && root.lastCheckedAt === 0)
            scheduleTimer.restart();
    }

    Component.onDestruction: {
        scheduleTimer.stop();
        refreshTimer.stop();
        refreshTimeout.stop();
        root._leaseOwners = ({});
        root.leaseCount = 0;
        root._generation += 1;
        officialProbe.running = false;
        aurProbe.running = false;
        officialProcess.running = false;
        aurProcess.running = false;
    }

    Timer {
        id: scheduleTimer
        interval: 4000
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshTimer
        interval: root.refreshIntervalMs
        repeat: true
        running: false
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshTimeout
        interval: 12000
        repeat: false
        onTriggered: {
            if (root.state !== "checking")
                return;
            root._officialProbing = false;
            officialProbe.running = false;
            aurProbe.running = false;
            officialProcess.running = false;
            aurProcess.running = false;
            root._generation += 1;
            root.officialPackages = root.parsePackages(officialOutput.text);
            root.officialCount = root.officialPackages.length;
            root.aurPackages = root.parsePackages(aurOutput.text);
            root.aurCount = root.aurPackages.length;
            root.state = "ready";
            root.lastCheckedAt = Date.now();
            root.refreshed();
        }
    }

    Process {
        id: officialProbe
        command: ["which", "checkupdates"]
        onExited: exitCode => {
            if (root._officialProbeGeneration !== root._generation)
                return;
            if (exitCode === 0)
                root.runOfficial("checkupdates");
            else if (root._officialProbing)
                root.runOfficial("pacman");
            root._officialProbing = false;
        }
    }

    Process {
        id: aurProbe
        command: ["which", "yay"]
        onExited: exitCode => {
            if (root._aurProbeGeneration !== root._generation)
                return;
            if (exitCode === 0) {
                root.runAur(root.aurCandidates[root._aurIndex]);
                return;
            }
            root._aurIndex += 1;
            root.probeAur();
        }
    }

    Process {
        id: officialProcess
        command: ["checkupdates"]
        stdout: StdioCollector {
            id: officialOutput
        }
        onExited: exitCode => {
            if (root._officialProcessGeneration === root._generation)
                root.finishOfficial(exitCode);
        }
    }

    Process {
        id: aurProcess
        command: ["yay", "-Qu", "--aur"]
        stdout: StdioCollector {
            id: aurOutput
        }
        onExited: exitCode => {
            if (root._aurProcessGeneration === root._generation)
                root.finishAur(exitCode);
        }
    }
}
