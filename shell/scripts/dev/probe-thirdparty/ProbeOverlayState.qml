import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.services

import qs.services.bar
import qs.services.shell
PanelWindow {
    id: root

    visible: true
    anchors {
        top: true
        left: true
    }
    implicitWidth: 220
    implicitHeight: 64
    color: "#20242c"
    WlrLayershell.namespace: "nyxuri-probe-thirdparty"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property string mountMarker: Quickshell.env("NYXURI_PROBE_MOUNT_MARKER") || ""
    readonly property string actionMarker: Quickshell.env("NYXURI_PROBE_ACTION_MARKER") || ""

    FileView {
        id: marker

        path: root.mountMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    FileView {
        id: actionMarkerFile

        path: root.actionMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    Text {
        anchors.centerIn: parent
        color: "#f4f4f8"
        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
        text: "third-party probe"
    }

    IpcHandler {
        target: "probe-thirdparty"

        function ping(): string {
            return "pong";
        }

        function version(): string {
            return "PROBE_QML_V1";
        }

        function defaults(): string {
            return JSON.stringify([
                PluginSettings.value("probe-thirdparty", "enabled"),
                PluginSettings.value("probe-thirdparty", "mode"),
                PluginSettings.value("probe-thirdparty", "level"),
                PluginSettings.value("probe-thirdparty", "label")
            ]);
        }

        function i18n(): string {
            const language = I18nService.language;
            const probes = [
                ["Probe ping", "SpotlightActions"],
                ["Probe mark", "SpotlightActions"],
                ["Conflict probe sentinel", ""]
            ];
            const values = probes.map(probe => I18n.tr(probe[0], probe[1]));
            values.push(language);
            return JSON.stringify(values);
        }

        function actions(): string {
            return JSON.stringify((SpotlightCatalog.actions || []).map(entry => entry.id));
        }

        function execute(id: string): string {
            return SpotlightCatalog.execute(id) ? "ACCEPTED" : "REJECTED";
        }

        function mark(): string {
            actionMarkerFile.setText("executed");
            return "marked";
        }

        function barOptions(): string {
            return JSON.stringify([
                BarWidgetRegistry.hasOptions("probe.thirdparty"),
                BarWidgetRegistry.optionsUrl("probe.thirdparty")
            ]);
        }

        function anchors(): string {
            return JSON.stringify(Object.keys(SettingsSearch.searchAnchors || {}).sort());
        }

        function searchIndex(): string {
            return JSON.stringify((SpotlightCatalog.settings || [])
                .filter(entry => String(entry.id || "").indexOf("probe-thirdparty") === 0)
                .map(entry => ({ id: entry.id, anchor: entry.anchor === true })));
        }

        function searchAnchor(id: string): string {
            ActionGateway.requestSettingsSearch(id);
            return "REQUESTED";
        }

        function searchState(): string {
            const anchor = (SettingsSearch.searchAnchors || {})["probe-thirdparty.section.overlay"];
            return JSON.stringify({
                error: SettingsSearch.searchError,
                target: SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "",
                serial: SettingsSearch.searchSerial,
                revealed: !!anchor && anchor.requestSerial === SettingsSearch.searchSerial
            });
        }
    }

    Component.onCompleted: marker.setText("mounted")
    Component.onDestruction: marker.setText("unmounted")
}
