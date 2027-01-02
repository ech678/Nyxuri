pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.services.theme
import qs.commons.i18n

Singleton {
    id: root

    property var applications: []
    property string _scopeSupport: "unknown"
    property var _appIndex: ({
            applications: null,
            byId: new Map(),
            byCommand: null
        })
    property var _iconCache: ({
            revision: -1,
            values: new Map()
        })
    readonly property string settingsIconName: {
        // Re-evaluate availability after Qt has applied the selected theme.
        const revision = IconThemeService.iconThemeRevision;
        for (const name of ["preferences-system", "preferences-desktop"]) {
            if (Quickshell.hasThemeIcon(name))
                return name;
        }
        return "";
    }
    readonly property var settingsApplication: ({
            id: "org.nyxuri.Settings",
            name: I18n.tr("Settings", "ControlCenterWindow"),
            genericName: "Nyxuri",
            keywords: ["Nyxuri", "settings", "preferences", "control center"],
            symbol: root.settingsIconName ? "" : "settings",
            icon: root.settingsIconName
        })
    readonly property var spaceApplication: ({
            id: "org.nyxuri.Space",
            name: I18n.tr("Space"),
            genericName: I18n.tr("Drag to Dock to add a blank space"),
            keywords: ["space", "spacer", "blank", "dock"],
            symbol: "check_box_outline_blank",
            icon: "",
            dragOnly: true
        })
    readonly property var smallSpaceApplication: ({
            id: "org.nyxuri.SmallSpace",
            name: I18n.tr("Small Space"),
            genericName: I18n.tr("Drag to Dock to add a blank space"),
            keywords: ["space", "spacer", "blank", "dock", "small", "narrow"],
            symbol: "check_box_outline_blank",
            icon: "",
            dragOnly: true
        })
    // Internal shell entries belong in the launcher, not in default-app or
    // autostart pickers that require an installed desktop application.
    readonly property var launcherApplications: applications.concat([settingsApplication, spaceApplication, smallSpaceApplication])

    function launchCommand(command, workingDirectory) {
        const argv = Array.from(command || []);
        if (argv.length === 0 || !String(argv[0]).trim())
            return false;

        if (root._scopeSupport === "available") {
            const scopedCommand = ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice", "--expand-environment=no"];
            if (workingDirectory)
                scopedCommand.push("--working-directory=" + String(workingDirectory));
            return ActionGateway.execute(scopedCommand.concat(["--"], argv), "app-service:launch");
        }
        if (root._scopeSupport === "unknown")
            root.probeScope();
        if (workingDirectory && String(workingDirectory).length > 0)
            return ActionGateway.execute(["env", "-C", String(workingDirectory), "--"].concat(argv), "app-service:launch");
        return ActionGateway.execute(argv, "app-service:launch");
    }

    function probeScope() {
        if (root._scopeSupport !== "unknown" || scopeProbe.running)
            return;
        scopeProbe.running = true;
        scopeProbeTimeout.restart();
    }

    function launchApplication(application) {
        if (!application || application.dragOnly)
            return false;
        if (application.id === root.settingsApplication.id)
            return ActionGateway.requestSettingsOpen();
        return root.launchApplicationCommand(application, application.command);
    }

    function actionsForApplication(identifier) {
        const application = root.findById(identifier);
        // Preserve the native list's order, labels and DesktopAction objects.
        const actions = Array.from(application ? application.actions || [] : []);
        return actions.filter(action => {
            if (!action || !String(action.id || "").trim() || !String(action.name || "").trim())
                return false;
            return Array.isArray(action.command) && action.command.length > 0 && String(action.command[0]).trim() !== "";
        });
    }

    function launchApplicationAction(identifier, actionId) {
        const application = root.findById(identifier);
        if (!application || application.dragOnly)
            return false;
        // Resolve again on activation: an open menu may outlive an entry refresh.
        const action = root.actionsForApplication(identifier).find(candidate => candidate.id === actionId);
        return !!action && root.launchApplicationCommand(application, action.command);
    }

    function launchApplicationCommand(application, argumentsList) {
        const command = Array.from(argumentsList || []);
        if (command.length === 0 || !String(command[0]).trim())
            return false;
        if (application.runInTerminal) {
            const terminal = ["xdg-terminal-exec"];
            if (application.workingDirectory)
                terminal.push("--dir=" + String(application.workingDirectory));
            // Optional terminal support: let Dock match a TUI's window to its
            // desktop entry without guessing from the window title.
            const appId = String(application.startupClass || application.id || "").replace(/\.desktop$/, "");
            if (appId)
                terminal.push("--app-id=" + appId);
            return root.launchCommand(terminal.concat(["--"], command), application.workingDirectory);
        }
        return root.launchCommand(command, application.workingDirectory);
    }

    function openUrl(url) {
        const value = String(url || "");
        if (!/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(value))
            return false;
        return root.launchCommand(/^trash:/i.test(value) ? ["gio", "open", value] : ["xdg-open", value]);
    }

    function isVisibleApplication(application) {
        if (!application)
            return false;
        if (application.noDisplay === true || application.hidden === true)
            return false;
        return String(application.id || "").trim() !== "" && String(application.execString || application.exec || "").trim() !== "";
    }

    function refresh() {
        const source = DesktopEntries.applications.values || [];
        const seen = new Set();
        const next = [];
        for (const application of source) {
            if (!root.isVisibleApplication(application))
                continue;
            const id = String(application.id);
            if (seen.has(id))
                continue;
            seen.add(id);
            next.push(application);
        }
        next.sort((left, right) => {
            const byName = String(left.name || left.id).localeCompare(String(right.name || right.id));
            return byName !== 0 ? byName : String(left.id).localeCompare(String(right.id));
        });
        root._appIndex.applications = null;
        root._appIndex.byId.clear();
        root._appIndex.byCommand = null;
        root.applications = next;
    }

    function getVisibleApplications() {
        return root.applications.slice();
    }

    function _ensureAppIndex() {
        const applications = root.applications;
        const index = root._appIndex;
        if (index.applications === applications)
            return index;
        index.applications = applications;
        index.byId.clear();
        index.byCommand = null;
        for (const application of applications) {
            const id = String(application.id || "");
            if (!index.byId.has(id))
                index.byId.set(id, application);
            const withSuffix = id + ".desktop";
            if (!index.byId.has(withSuffix))
                index.byId.set(withSuffix, application);
            if (id.endsWith(".desktop")) {
                const withoutSuffix = id.substring(0, id.length - 8);
                if (!withoutSuffix.endsWith(".desktop") && !index.byId.has(withoutSuffix))
                    index.byId.set(withoutSuffix, application);
            }
        }
        return index;
    }

    function _commandIndex() {
        const index = root._ensureAppIndex();
        if (index.byCommand)
            return index.byCommand;
        const byCommand = new Map();
        for (const application of root.applications) {
            const command = String(application.execString || application.exec || "").trim().split(/\s+/)[0];
            const commandName = command.substring(command.lastIndexOf("/") + 1);
            if (commandName !== "" && !byCommand.has(commandName))
                byCommand.set(commandName, application);
        }
        index.byCommand = byCommand;
        return byCommand;
    }

    function findById(identifier) {
        const value = String(identifier || "");
        if (value === root.smallSpaceApplication.id)
            return root.smallSpaceApplication;
        if (value === root.spaceApplication.id)
            return root.spaceApplication;
        if (value === root.settingsApplication.id)
            return root.settingsApplication;
        const application = root._ensureAppIndex().byId.get(value);
        return application || null;
    }

    function iconSource(iconName) {
        const revision = IconThemeService.iconThemeRevision;
        const value = String(iconName || "");
        if (value.startsWith("file://") || value.startsWith("image://"))
            return value;
        if (value.startsWith("/"))
            return Paths.fileUrl(value);
        const key = value || "application-x-executable";
        const cache = root._iconCache;
        if (cache.revision !== revision) {
            cache.revision = revision;
            cache.values.clear();
        }
        if (cache.values.has(key))
            return cache.values.get(key);
        const resolved = Quickshell.iconPath(key, "application-x-executable");
        const source = resolved && resolved !== "" ? resolved : "image://icon/application-x-executable";
        if (cache.values.size >= 512)
            cache.values.clear();
        cache.values.set(key, source);
        return source;
    }

    function iconSourceForEntry(entry) {
        if (!entry)
            return root.iconSource("");
        const application = root.findById(entry.id);
        if (application && application.icon)
            return root.iconSource(application.icon);
        if (entry.icon)
            return root.iconSource(entry.icon);

        const command = String(entry.exec || "").trim().split(/\s+/)[0];
        const commandName = command.substring(command.lastIndexOf("/") + 1);
        if (commandName) {
            const candidate = root._commandIndex().get(commandName);
            if (candidate)
                return root.iconSource(candidate.icon);
        }
        return root.iconSource("");
    }

    Connections {
        target: DesktopEntries

        function onApplicationsChanged() {
            root.refresh();
        }
    }

    Timer {
        id: scopeProbeTimeout
        interval: 3000
        repeat: false
        onTriggered: {
            if (scopeProbe.running)
                scopeProbe.running = false;
            root._scopeSupport = "unavailable";
        }
    }

    Process {
        id: scopeProbe
        command: ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--", "true"]
        onExited: exitCode => {
            scopeProbeTimeout.stop();
            root._scopeSupport = exitCode === 0 ? "available" : "unavailable";
        }
    }

    Component.onCompleted: {
        if (typeof ShellStartupService !== "undefined" && ShellStartupService && typeof ShellStartupService.scheduleBackground === "function")
            ShellStartupService.scheduleBackground("applications-refresh", () => root.refresh());
        else
            Qt.callLater(() => root.refresh());
    }

    Component.onDestruction: {
        scopeProbeTimeout.stop();
        if (scopeProbe.running)
            scopeProbe.running = false;
    }
}
