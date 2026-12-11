pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons.i18n

Singleton {
    id: root

    readonly property string clientBinary: String(Quickshell.env("NYXURI_AWWW_CMD") || "awww")
    readonly property string daemonBinary: String(Quickshell.env("NYXURI_AWWW_DAEMON_CMD") || "awww-daemon")
    readonly property bool overridden: String(Quickshell.env("NYXURI_AWWW_CMD") || "").length > 0

    property bool probeChecked: false
    property bool clientAvailable: false
    property bool daemonAvailable: false
    property string errorMessage: ""
    property var applied: ({})
    property var rendererState: ({})
    property var _pending: ({})

    function reportRenderer(screenName, hidden) {
        const name = String(screenName || "");
        if (name.length === 0)
            return;
        const next = {};
        for (const key in root.rendererState)
            next[key] = root.rendererState[key];
        next[name] = hidden === true;
        root.rendererState = next;
    }

    readonly property bool requested: PersonalizationConfig.desktopWallpaperBackend === "awww"
    readonly property bool active: root.requested && root.clientAvailable && root.daemonAvailable
    readonly property string stateLabel: {
        if (!root.requested)
            return I18n.tr("Quickshell renderer");
        if (!root.clientAvailable)
            return I18n.tr("awww not found (Quickshell fallback)");
        if (!root.daemonAvailable)
            return I18n.tr("awww-daemon not found (Quickshell fallback)");
        return "awww";
    }

    function localPath(value) {
        return WallpaperSource.localPath(String(value || ""));
    }

    function probe() {
        root.probeChecked = true;
        const clientIsPath = root.overridden && root.clientBinary.startsWith("/");
        const daemonIsPath = root.overridden && root.daemonBinary.startsWith("/");
        clientProbe.command = clientIsPath ? ["test", "-f", root.clientBinary] : ["which", root.clientBinary];
        clientProbe.running = false;
        clientProbe.running = true;
        daemonProbe.command = daemonIsPath ? ["test", "-f", root.daemonBinary] : ["which", root.daemonBinary];
        daemonProbe.running = false;
        daemonProbe.running = true;
        fallbackTimer.restart();
    }

    function startDaemon() {
        if (!root.active || daemonProcess.running)
            return;
        daemonProcess.command = [root.daemonBinary];
        daemonProcess.running = true;
    }

    function applyScreen(screenName, source) {
        if (!root.active)
            return false;
        const path = root.localPath(source);
        if (path.length === 0 || !WallpaperSource.isImage(path))
            return false;
        if (String(root.applied[String(screenName)] || "") === path)
            return false;
        root._pending[String(screenName)] = path;
        imageProcess.command = [root.clientBinary, "img", path, "--outputs", String(screenName)];
        imageProcess.running = false;
        imageProcess.running = true;
        return true;
    }

    function handleImageExit(exitCode) {
        const pending = root._pending;
        root._pending = ({});
        if (exitCode !== 0) {
            root.errorMessage = I18n.tr("awww failed to apply the wallpaper");
            return;
        }
        const next = {};
        for (const key in root.applied)
            next[key] = root.applied[key];
        for (const key in pending)
            next[key] = pending[key];
        root.applied = next;
        root.errorMessage = "";
        root.appliedChanged();
    }

    function refresh() {
        if (!root.requested) {
            if (Object.keys(root.applied).length > 0)
                root.applied = ({});
            if (daemonProcess.running)
                daemonProcess.running = false;
            return;
        }
        if (!root.probeChecked)
            root.probe();
        if (!root.active)
            return;
        root.startDaemon();
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; i += 1) {
            const name = String(screens[i].name || "");
            if (name.length === 0)
                continue;
            root.applyScreen(name, WallpaperService.wallpaperForScreen(name));
        }
    }

    function statusJson() {
        return JSON.stringify({
            requested: root.requested,
            active: root.active,
            clientAvailable: root.clientAvailable,
            daemonAvailable: root.daemonAvailable,
            label: root.stateLabel,
            error: root.errorMessage,
            applied: root.applied,
            renderer: root.rendererState
        });
    }

    Component.onCompleted: {
        root.probe();
        refreshTimer.start();
    }

    Component.onDestruction: {
        refreshTimer.stop();
        fallbackTimer.stop();
        clientProbe.running = false;
        daemonProbe.running = false;
        imageProcess.running = false;
        daemonProcess.running = false;
    }

    Timer {
        id: fallbackTimer

        interval: 600
        repeat: false
        onTriggered: {
            if (!root.requested || root.active)
                return;
            root.errorMessage = I18n.tr("awww is unavailable; using the Quickshell renderer");
            PersonalizationConfig.setDesktopWallpaperBackend("quickshell");
            root.refresh();
        }
    }

    Timer {
        id: refreshTimer

        interval: 1500
        repeat: true
        running: false
        onTriggered: root.refresh()
    }

    Process {
        id: clientProbe
        command: ["which", "awww"]
        onExited: exitCode => {
            root.clientAvailable = exitCode === 0;
            refreshTimer.restart();
        }
    }

    Process {
        id: daemonProbe
        command: ["which", "awww-daemon"]
        onExited: exitCode => {
            root.daemonAvailable = exitCode === 0;
            refreshTimer.restart();
        }
    }

    Process {
        id: imageProcess
        command: ["awww", "img"]
        onExited: exitCode => root.handleImageExit(exitCode)
    }

    Process {
        id: daemonProcess
        command: ["awww-daemon"]
        onExited: exitCode => {
            if (exitCode !== 0 && root.active)
                root.errorMessage = I18n.tr("awww-daemon exited unexpectedly");
        }
    }
}
