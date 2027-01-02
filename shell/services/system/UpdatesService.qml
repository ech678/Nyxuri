pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    property int _refCount: 0
    readonly property bool hasConsumers: root._refCount > 0

    property string state: "idle"
    property int officialCount: 0
    property int aurCount: 0
    property var officialPackages: []
    property var aurPackages: []
    property string errorMessage: ""
    property double lastCheckedAt: 0

    property string officialBinary: ""
    property string aurBinary: ""
    property int _aurIndex: 0
    property int _generation: 0
    property var _activeHandle: null

    readonly property int count: root.officialCount + root.aurCount
    readonly property bool ready: root.state === "ready"
    readonly property bool hasUpdates: root.count > 0
    readonly property bool updateAdvised: root.hasUpdates
    readonly property bool updateStronglyAdvised: root.officialPackages.concat(root.aurPackages).some(name => root.criticalPackages.indexOf(String(name)) !== -1)

    readonly property var criticalPackages: ["linux", "linux-lts", "linux-zen", "linux-hardened", "linux-firmware", "glibc", "systemd", "pacman", "openssl", "sudo", "nss", "polkit", "nvidia", "nvidia-dkms", "nvidia-utils", "mesa", "wayland", "qs-rs-bin", "qs-rs", "quickshell"]

    readonly property var aurCandidates: ["yay", "paru"]
    readonly property int refreshIntervalMs: 6 * 60 * 60 * 1000

    signal refreshed

    function acquire() {
        root._refCount += 1;
        if (root._refCount === 1 && root.lastCheckedAt === 0)
            scheduleTimer.restart();
    }

    function release() {
        root._refCount = Math.max(0, root._refCount - 1);
        if (!root.hasConsumers)
            scheduleTimer.stop();
    }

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

    function _cancelActive() {
        const handle = root._activeHandle;
        root._activeHandle = null;
        if (handle && typeof handle.cancel === "function")
            handle.cancel();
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
        root.startOfficial(root._generation);
        return true;
    }

    function refresh() {
        return root.beginRefresh();
    }

    function startOfficial(gen) {
        const override = root.envValue("NYXURI_UPDATES_OFFICIAL_CMD");
        if (override.length > 0) {
            root.runOfficial(override, gen);
            return;
        }
        root._activeHandle = CommandRunner.run(["which", "checkupdates"], { timeoutMs: 4000 }, result => {
            if (gen !== root._generation)
                return;
            root._activeHandle = null;
            root.runOfficial(result.exitCode === 0 ? "checkupdates" : "pacman", gen);
        });
    }

    function runOfficial(binary, gen) {
        root.officialBinary = binary;
        const args = binary === "pacman" ? ["pacman", "-Qu"] : [binary];
        root._activeHandle = CommandRunner.run(args, { timeoutMs: 12000 }, result => {
            if (gen !== root._generation)
                return;
            root._activeHandle = null;
            if (result.timedOut) {
                root.officialPackages = root.parsePackages(result.stdout);
                root.officialCount = root.officialPackages.length;
                root.state = "ready";
                root.lastCheckedAt = Date.now();
                root.refreshed();
                return;
            }
            if (result.exitCode === 0 || result.exitCode === 1 || result.exitCode === 2) {
                root.officialPackages = root.parsePackages(result.stdout);
                root.officialCount = root.officialPackages.length;
                root.startAur(gen);
                return;
            }
            root.errorMessage = I18n.tr("Update check failed");
            root.state = "error";
        });
    }

    function startAur(gen) {
        const override = root.envValue("NYXURI_UPDATES_AUR_HELPER");
        if (override.length > 0) {
            root.runAur(override, gen);
            return;
        }
        root.probeAur(gen);
    }

    function probeAur(gen) {
        if (root._aurIndex >= root.aurCandidates.length) {
            root.finishAur(-1, "", gen);
            return;
        }
        const candidate = root.aurCandidates[root._aurIndex];
        root._activeHandle = CommandRunner.run(["which", candidate], { timeoutMs: 4000 }, result => {
            if (gen !== root._generation)
                return;
            root._activeHandle = null;
            if (result.exitCode === 0) {
                root.runAur(candidate, gen);
                return;
            }
            root._aurIndex += 1;
            root.probeAur(gen);
        });
    }

    function runAur(binary, gen) {
        root.aurBinary = binary;
        root._activeHandle = CommandRunner.run([binary, "-Qu", "--aur"], { timeoutMs: 12000 }, result => {
            if (gen !== root._generation)
                return;
            root._activeHandle = null;
            if (result.timedOut) {
                root.aurPackages = root.parsePackages(result.stdout);
                root.aurCount = root.aurPackages.length;
                root.state = "ready";
                root.lastCheckedAt = Date.now();
                root.refreshed();
                return;
            }
            root.finishAur(result.exitCode, result.stdout, gen);
        });
    }

    function finishAur(exitCode, stdoutText, gen) {
        if (gen !== root._generation)
            return;
        if (exitCode !== -1 && exitCode !== 0 && exitCode !== 1 && exitCode !== 2) {
            root.errorMessage = I18n.tr("Update check failed");
            root.state = "error";
            return;
        }
        if (exitCode === 0 || exitCode === 1 || exitCode === 2)
            root.aurPackages = root.parsePackages(stdoutText);
        else
            root.aurPackages = [];
        root.aurCount = root.aurPackages.length;
        root.state = "ready";
        root.lastCheckedAt = Date.now();
        root.refreshed();
    }

    Component.onDestruction: {
        scheduleTimer.stop();
        root._generation += 1;
        root._cancelActive();
    }

    Timer {
        id: scheduleTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root.hasConsumers)
                root.refresh();
        }
    }

    Timer {
        interval: root.refreshIntervalMs
        repeat: true
        running: root.hasConsumers
        onTriggered: root.refresh()
    }
}
