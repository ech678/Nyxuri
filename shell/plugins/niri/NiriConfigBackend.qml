pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.services.theme
import qs.commons.i18n
import "./NiriActionNames.js" as ActionNames

// Niri KDL configuration backend scoped to shell.niri.
// Owns niri_config.py invocations, niri-actions.json catalog, and binds projection.
Scope {
    id: root

    readonly property string sessionDesktop: (Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("XDG_SESSION_DESKTOP") || "").toLowerCase()
    readonly property bool supported: sessionDesktop.indexOf("niri") !== -1 || (Quickshell.env("NIRI_SOCKET") || "") !== ""
    property var snapshot: ({
            fragments: {},
            files: [],
            bindings: []
        })
    property var actionCatalog: []
    property bool catalogChecked: false
    property var pendingUpdates: ({})
    property string error: ""
    property string readError: ""
    property string errorFeature: ""
    readonly property string operationMessage: error === "" ? "" : I18n.tr("Unable to save changes")
    readonly property var diagnostics: snapshot.diagnostics || ({})
    readonly property string configurationMessage: readError !== "" ? I18n.tr("Unable to check configuration") : diagnostics.invalid ? I18n.tr("Configuration is invalid") : diagnostics.writable === false ? I18n.tr("Configuration is not writable") : ""

    property string activeFeature: ""
    property bool refreshPending: false
    readonly property bool busy: operation.running
    readonly property string revision: snapshot.revision || ""
    readonly property var bindings: snapshot.bindings || []
    readonly property var outputs: snapshot.outputs || []
    readonly property string minimizeEffect: snapshot.minimizeAnimation?.effect || "scale"
    readonly property bool minimizeAnimationsDisabled: snapshot.minimizeAnimation?.disabled === true

    readonly property string shortcutModKey: snapshot.modKey || "Super"
    readonly property var shortcutEntries: {
        const names = {};
        root.actionCatalog.forEach(action => {
            names[action.expression + ";"] = ActionNames.translated(action.name);
        });
        return root.bindings.map(binding => ({
            key: binding.key,
            category: root._shortcutCategory(binding.action),
            name: binding.props["hotkey-overlay-title"] || names[binding.group] || root._shortcutActionName(binding.action)
        }));
    }

    signal saved

    function _shortcutCategory(expression) {
        const command = String(expression || "").split(/\s/)[0].replace(/;$/, "");
        if (command === "spawn" || command === "spawn-sh")
            return /"(?:qs|key|nyxuri-shell)".*(?:"ipc"|"--ipc"|"--action")/.test(expression) ? I18n.tr("Shell") : I18n.tr("Applications and custom actions");
        if (/workspace/.test(command))
            return I18n.tr("Workspaces");
        if (/screenshot|cast/.test(command))
            return I18n.tr("Screenshots and recording");
        if (/quit|suspend|power-off|power-on/.test(command))
            return I18n.tr("Session");
        if (/monitor|output/.test(command))
            return I18n.tr("Displays");
        if (/debug|overlay|inhibit|layout/.test(command))
            return I18n.tr("System");
        return I18n.tr("Windows");
    }

    function _shortcutActionName(expression) {
        const knownCommand = ActionNames.commandName(expression);
        if (knownCommand)
            return knownCommand;
        const command = String(expression || "").split(/\s/)[0];
        const entry = root.actionCatalog.find(action => action.category === "niri" && action.expression.split(/\s/)[0] === command);
        if (entry) {
            const argumentsText = expression.substring(command.length).replace(/;\s*$/, "").trim();
            return argumentsText ? I18n.tr("%1: %2").arg(ActionNames.translated(entry.name)).arg(argumentsText) : ActionNames.translated(entry.name);
        }
        const program = String(expression || "").match(/^spawn\s+"([^"]+)"/);
        return program ? I18n.tr("Run %1").arg(program[1].split("/").pop()) : expression;
    }

    function clearEditError() {
        if (errorFeature === "binds" || errorFeature === "") {
            error = "";
            errorFeature = "";
        }
    }

    function state(feature) {
        if (!supported)
            return "unsupported";
        return snapshot.fragments && snapshot.fragments[feature] ? snapshot.fragments[feature].state : "loading";
    }

    function ready(feature) {
        return state(feature) === "ready";
    }

    function refresh(force) {
        if (!force && root.snapshot && root.snapshot.revision && Array.isArray(root.snapshot.files) && root.snapshot.files.length > 0)
            return;
        if (operation.running) {
            refreshPending = true;
            return;
        }
        invoke({
            operation: "status"
        });
    }

    function options(feature) {
        if (feature === "hot-corners")
            return {
                revision: revision
            };
        if (feature === "minimize-animation")
            return {
                effect: minimizeEffect,
                revision: revision
            };
        if (feature === "effects")
            return {
                xray: PersonalizationConfig.shellBlurXray
            };
        if (feature === "cursor")
            return {
                theme: IconThemeService.effectiveCursorTheme(),
                size: PersonalizationConfig.cursorSize,
                hideTyping: PersonalizationConfig.cursorHideWhenTyping,
                hideAfter: PersonalizationConfig.cursorHideAfterInactiveMs
            };
        return {};
    }

    function setup(feature) {
        invoke(Object.assign(options(feature), {
            operation: "setup",
            feature: feature
        }));
    }

    function update(feature) {
        if (!ready(feature))
            return;
        if (busy) {
            pendingUpdates = Object.assign({}, pendingUpdates, {
                [feature]: true
            });
            return;
        }
        invoke(Object.assign(options(feature), {
            operation: "update",
            feature: feature
        }));
    }

    function save(request) {
        invoke(Object.assign({}, request, {
            feature: "binds"
        }));
    }

    function setMinimizeEffect(effect) {
        if (!ready("minimize-animation") || busy || ["scale", "genie"].indexOf(effect) < 0)
            return;
        invoke({
            operation: "update",
            feature: "minimize-animation",
            effect: effect,
            revision: revision
        });
    }

    function invoke(request) {
        if (!supported || operation.running)
            return;
        activeFeature = request.feature || "";
        operation.writing = request.operation !== "status" && request.operation !== "catalog";
        operation.command = ["python3", Paths.systemScriptsDir + "/niri_config.py", JSON.stringify(request)];
        operation.running = true;
    }

    Component.onCompleted: refresh()
    onSupportedChanged: refresh()

    Process {
        id: operation
        property bool writing: false
        stdout: StdioCollector {
            id: result
        }
        stderr: StdioCollector {
            id: diagnostic
        }
        onExited: code => {
            let response = {};
            try {
                response = JSON.parse(result.text);
                if (response.schemaVersion !== 1)
                    throw new Error("Unsupported configuration response");
                if (writing) {
                    if (code !== 0) {
                        root.error = response.error || I18n.tr("Unable to save changes");
                        root.errorFeature = root.activeFeature;
                    } else if (root.errorFeature === root.activeFeature) {
                        root.error = "";
                        root.errorFeature = "";
                    }
                }
                if (response.fragments)
                    root.readError = response.error || "";
                if (!writing && (code !== 0 || response.error)) {
                    root.readError = response.error || diagnostic.text.trim() || I18n.tr("Unable to check configuration");
                    root.error = root.readError;
                    root.errorFeature = "";
                } else if (!writing && code === 0 && !response.error) {
                    root.readError = "";
                    if (root.errorFeature === "")
                        root.error = "";
                }
                if (response.catalog) {
                    root.actionCatalog = response.catalog;
                    root.catalogChecked = true;
                }
                if (response.fragments) {
                    if (response.error) {
                        root.snapshot = Object.assign({}, root.snapshot, {
                            files: response.files,
                            fragments: response.fragments
                        });
                    } else {
                        root.snapshot = response;
                    }
                }
                if (code === 0 && writing)
                    root.saved();
            } catch (e) {
                if (writing) {
                    root.error = diagnostic.text.trim() || String(e);
                    root.errorFeature = root.activeFeature;
                } else {
                    root.readError = diagnostic.text.trim() || String(e);
                    root.error = root.readError;
                    root.errorFeature = "";
                }
            }
            root.activeFeature = "";
            const pending = Object.keys(root.pendingUpdates);
            if (pending.length > 0) {
                root.pendingUpdates = {};
                Qt.callLater(function () {
                    pending.forEach(feature => root.update(feature));
                });
            } else if (!root.catalogChecked && code === 0 && !response.catalog) {
                Qt.callLater(function () {
                    root.invoke({
                        operation: "catalog"
                    });
                });
            } else if (root.refreshPending) {
                root.refreshPending = false;
                Qt.callLater(() => root.refresh(true));
            }
        }
    }

    FileView {
        id: actionCatalogFile
        path: Paths.systemScriptsDir + "/niri-actions.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const previous = {};
                root.actionCatalog.forEach(entry => previous[entry.id] = entry);
                root.actionCatalog = JSON.parse(text()).map(entry => Object.assign({}, entry, {
                        supported: entry.category === "nyxuri" || !!(previous[entry.id] && previous[entry.id].supported)
                    }));
                root.catalogChecked = false;
                Qt.callLater(() => root.refresh(true));
            } catch (e) {
                root.error = String(e);
            }
        }
        onLoadFailed: error => {
            root.error = "cannot read niri-actions.json: " + error;
            console.warn("[NiriConfigBackend] " + root.error);
        }
    }

    Instantiator {
        model: root.snapshot.watchFiles || root.snapshot.files || []
        delegate: FileView {
            required property string modelData
            path: modelData
            watchChanges: true
            printErrors: false
            onFileChanged: Qt.callLater(() => root.refresh(true))
        }
    }

    Component.onDestruction: {
        if (operation)
            operation.running = false;
    }
}
