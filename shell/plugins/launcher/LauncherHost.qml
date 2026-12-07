import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "../../commons/SpotlightCommands.js" as Commands

Scope {
    id: root

    property bool active: false
    property string initialMode: ""
    property string initialCommand: ""

    // Cross-domain handle for the gateway (bar launcher button): the unit
    // registers itself, the gateway only knows "ask the launcher to toggle".
    Component.onCompleted: ActionGateway.launcherHost = root
    Component.onDestruction: {
        if (ActionGateway.launcherHost === root)
            ActionGateway.launcherHost = null;
    }

    readonly property var launcherItem: launcherLoader.item
    readonly property string windowPhase: launcherItem ? launcherItem.windowPhase : "hidden"

    function toggleWindow(): void {
        if (!root.active) {
            root.initialMode = "";
            root.initialCommand = "";
            root.active = true;
        } else if (launcherItem) {
            launcherItem.toggleWindow();
        }
    }

    function openSpotlight(mode: string): void {
        root.initialMode = mode || "search";
        root.initialCommand = "";
        if (!root.active) {
            root.active = true;
        } else if (launcherItem) {
            launcherItem.openSpotlight(root.initialMode);
        }
    }

    function openWebMode(): void {
        if (!root.active) {
            root.initialMode = "web";
            root.initialCommand = "";
            root.active = true;
        } else if (launcherItem) {
            launcherItem.openWebMode();
        }
    }

    function requestClose(): void {
        if (launcherItem) {
            launcherItem.requestClose();
        }
    }

    function runCommand(name: string): string {
        const commandEntry = typeof Commands !== "undefined" ? Commands.exact(String(name || "")) : null;
        if (typeof Commands !== "undefined" && (!commandEntry || commandEntry.kind === "override"))
            return "INVALID_COMMAND";
        if (!root.active) {
            root.initialCommand = name;
            root.initialMode = "";
            root.active = true;
            return "EXECUTED";
        }
        return launcherItem ? launcherItem.runCommand(name) : "FAILED";
    }

    function normalizedMode(mode: string): string {
        const requested = String(mode || "").toLowerCase();
        return requested === "search" || requested === "apps" || requested === "wallpapers" || requested
                === "clipboard" || requested === "files" || requested === "commands" ? requested : "";
    }

    function openMode(mode: string): string {
        const localMode = root.normalizedMode(mode || "");
        if (localMode === "")
            return "INVALID_MODE";
        root.openSpotlight(localMode);
        return localMode.toUpperCase();
    }

    // Unit-owned IPC surface (unit-model.md §6): the launcher's spotlight
    // target exists exactly while the unit is loaded.
    IpcHandler {
        target: "spotlight"

        function lifecycle(): string {
            return JSON.stringify({
                phase: root.windowPhase,
                window_loaded: root.launcherItem !== null,
                results_loaded: root.launcherItem ? root.launcherItem.resultsLoaded : false,
                visible: root.launcherItem ? root.launcherItem.visible : false
            });
        }

        function toggle(): string {
            root.toggleWindow();
            return root.windowPhase.toUpperCase();
        }

        function open(): string {
            root.openSpotlight();
            return root.windowPhase.toUpperCase();
        }

        function search(): string {
            root.openSpotlight("search");
            return "SEARCH";
        }

        function close(): string {
            root.requestClose();
            return root.windowPhase.toUpperCase();
        }

        function web(): string {
            root.openWebMode();
            return "WEB";
        }

        function command(name: string): string {
            return root.runCommand(name);
        }

        function commands(): string {
            return root.openMode("commands");
        }

        function files(): string {
            return root.openMode("files");
        }

        function openMode(mode: string): string {
            return root.openMode(mode);
        }

        function gridState(): string {
            const panel = root.launcherItem ? root.launcherItem.resultsPanel : null;
            return JSON.stringify({
                phase: root.windowPhase,
                visible: root.launcherItem ? root.launcherItem.visible : false,
                mode: root.launcherItem ? root.launcherItem.mode : "",
                layout: root.launcherItem ? root.launcherItem.appsLayout : "",
                columns: panel ? panel.appGridColumns : 0,
                configured: PersonalizationConfig.spotlightGridColumns
            });
        }
    }

    LazyLoader {
        id: launcherLoader
        active: root.active

        LauncherWindow {
            id: window

            Component.onCompleted: {
                if (root.initialCommand !== "") {
                    window.runCommand(root.initialCommand);
                    root.initialCommand = "";
                } else if (root.initialMode !== "") {
                    window.openSpotlight(root.initialMode);
                    root.initialMode = "";
                } else {
                    window.openSpotlight();
                }
            }
        }
    }
}
