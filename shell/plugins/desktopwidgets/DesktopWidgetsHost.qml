import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons
import qs.services

// shell.desktopwidgets host (surface:desktop, order = 25).
// Cold-start isolation: empty canvas spawns zero PanelWindows unless editing.
// Dynamic click-through mask adapted from noctalia-legacy-v4 DesktopWidgets.qml.
Scope {
    id: hostRoot

    IpcHandler {
        target: "desktop-widgets"

        function edit(): string {
            DesktopWidgetState.startEditing("", false);
            return "OK";
        }

        function close(): string {
            DesktopWidgetState.stopEditing();
            return "OK";
        }

        function toggleEdit(): string {
            DesktopWidgetState.toggleEditing("");
            return DesktopWidgetState.editing ? "EDITING" : "VIEW";
        }

        function add(key: string): string {
            const inst = DesktopWidgetState.addInstance(key, "all");
            return inst ? inst.id : "UNKNOWN_WIDGET";
        }

        function remove(id: string): string {
            DesktopWidgetState.removeInstances([id]);
            return "OK";
        }

        function list(): string {
            return JSON.stringify(DesktopWidgetState.instances);
        }

        function lock(): string {
            DesktopWidgetState.setLocked(true);
            return "LOCKED";
        }

        function unlock(): string {
            DesktopWidgetState.setLocked(false);
            return "UNLOCKED";
        }
    }

    Variants {
        // Cold-start isolation: only mount a window for outputs that actually
        // have widgets, or on all outputs while the editor is open.
        model: DesktopWidgetState.editing
            ? Quickshell.screens
            : Quickshell.screens.filter(s => DesktopWidgetState.hasInstancesOnScreen(s.name))

        PanelWindow {
            id: window

            required property var modelData
            readonly property string screenKey: String(modelData.name)
            readonly property var screenInstances: DesktopWidgetState.instancesForScreen(window.screenKey)
            readonly property bool isEditing: DesktopWidgetState.editing

            screen: modelData
            visible: true
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.namespace: "nyxuri-desktop-widgets"
            WlrLayershell.layer: window.isEditing ? WlrLayer.Overlay : WlrLayer.Bottom
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: window.isEditing
                ? WlrKeyboardFocus.Exclusive
                : (DesktopWidgetState.keyboardFocus ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Dynamic click-through mask: only widget frames receive input in view mode;
            // null in edit mode so marquee select / dragging works across the whole output.
            property var _maskRegions: []

            Component {
                id: maskRegionComponent
                Region {}
            }

            Region {
                id: widgetsMask
                regions: window._maskRegions
            }

            mask: window.isEditing ? null : widgetsMask

            function rebuildMask() {
                const old = window._maskRegions;
                const next = [];
                const widgets = widgetCanvas.registeredWidgets || [];
                for (let i = 0; i < widgets.length; ++i) {
                    const item = widgets[i];
                    if (!item || !item.visible)
                        continue;
                    next.push(maskRegionComponent.createObject(window, { item: item }));
                }
                window._maskRegions = next;
                for (let j = 0; j < old.length; ++j) {
                    if (old[j])
                        old[j].destroy();
                }
            }

            Component.onDestruction: {
                const old = window._maskRegions;
                window._maskRegions = [];
                for (let j = 0; j < old.length; ++j) {
                    if (old[j])
                        old[j].destroy();
                }
            }

            // Subtle backdrop tint while editing
            Rectangle {
                anchors.fill: parent
                visible: window.isEditing
                color: Appearance.applyAlpha(Appearance.colors.colShadow, 0.28)
            }

            WidgetCanvas {
                id: widgetCanvas

                anchors.fill: parent
                screenName: window.screenKey
                onWidgetsChanged: Qt.callLater(window.rebuildMask)

                Repeater {
                    id: widgetRepeater

                    model: ScriptModel {
                        objectProp: "id"
                        values: window.screenInstances
                    }

                    delegate: WidgetFrame {
                        required property var modelData
                        instanceData: modelData
                        canvasItem: widgetCanvas
                    }
                }
            }

            // On-demand editor overlay — zero memory/GPU cost when not editing
            Loader {
                id: editorLoader

                anchors.fill: parent
                active: window.isEditing
                source: Qt.resolvedUrl("editor/WidgetEditorOverlay.qml")
                onLoaded: {
                    if (item) {
                        item.canvasItem = widgetCanvas;
                        item.screenName = window.screenKey;
                    }
                }
            }
        }
    }
}
