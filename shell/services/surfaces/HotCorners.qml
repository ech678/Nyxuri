pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services

Item {
    id: root

    property bool locked: false
    signal triggered(string action, string screenName)

    function cornerAction(id) {
        return String((PersonalizationConfig.hotCornerActions || {})[id] || "disabled");
    }

    function cornerActive(id) {
        return root.cornerAction(id) !== "disabled";
    }

    readonly property bool hasTopCorner: root.cornerActive("top-left") || root.cornerActive("top-right")
    readonly property bool hasBottomCorner: root.cornerActive("bottom-left") || root.cornerActive("bottom-right")
    readonly property bool hasLeftCorner: root.cornerActive("top-left") || root.cornerActive("bottom-left")
    readonly property bool hasRightCorner: root.cornerActive("top-right") || root.cornerActive("bottom-right")
    readonly property bool anyCornerEnabled: root.hasTopCorner || root.hasBottomCorner

    // The compositor owns its native corners until the user explicitly sets
    // up the managed integration. Never compete with its overview gesture.
    // At most ONE PanelWindow per screen using the tightest bounding box:
    // 8x8 for a single corner, a narrow edge strip for two corners on one edge,
    // and fullscreen only when corners span both axes — avoiding idle swapchain VRAM.
    Variants {
        model: (CompositorDriver.hotCornersReady && root.anyCornerEnabled) ? Quickshell.screens : []

        LazyLoader {
            id: outputLoader

            required property var modelData
            readonly property bool fullscreenHidden: !!(CompositorDriver.fullscreenOutputs || {})[String(outputLoader.modelData ? outputLoader.modelData.name : "")]

            active: !outputLoader.fullscreenHidden

            component: PanelWindow {
                id: cornerWindow

                readonly property bool blocked: !CompositorDriver.connected || root.locked
                readonly property real cornerSize: M3Tokens.dp(8)

                screen: outputLoader.modelData
                implicitWidth: cornerWindow.cornerSize
                implicitHeight: cornerWindow.cornerSize
                color: "transparent"
                visible: true
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "nyxuri-shell-hot-corner"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                anchors {
                    top: root.hasTopCorner
                    bottom: root.hasBottomCorner
                    left: root.hasLeftCorner
                    right: root.hasRightCorner
                }

                mask: Region {
                    Region {
                        item: topLeftCorner.visible ? topLeftCorner : null
                    }
                    Region {
                        item: topRightCorner.visible ? topRightCorner : null
                    }
                    Region {
                        item: bottomLeftCorner.visible ? bottomLeftCorner : null
                    }
                    Region {
                        item: bottomRightCorner.visible ? bottomRightCorner : null
                    }
                }

                // Other shell surfaces exclude these corners from their
                // input masks, so opening a sidebar cannot synthesize a
                // leave/enter cycle or consume the next physical entry.
                MouseArea {
                    id: topLeftCorner
                    width: cornerWindow.cornerSize
                    height: cornerWindow.cornerSize
                    anchors.top: parent.top
                    anchors.left: parent.left
                    visible: root.cornerActive("top-left")
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: {
                        if (!cornerWindow.blocked)
                            root.triggered(root.cornerAction("top-left"), cornerWindow.screen.name);
                    }
                }

                MouseArea {
                    id: topRightCorner
                    width: cornerWindow.cornerSize
                    height: cornerWindow.cornerSize
                    anchors.top: parent.top
                    anchors.right: parent.right
                    visible: root.cornerActive("top-right")
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: {
                        if (!cornerWindow.blocked)
                            root.triggered(root.cornerAction("top-right"), cornerWindow.screen.name);
                    }
                }

                MouseArea {
                    id: bottomLeftCorner
                    width: cornerWindow.cornerSize
                    height: cornerWindow.cornerSize
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    visible: root.cornerActive("bottom-left")
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: {
                        if (!cornerWindow.blocked)
                            root.triggered(root.cornerAction("bottom-left"), cornerWindow.screen.name);
                    }
                }

                MouseArea {
                    id: bottomRightCorner
                    width: cornerWindow.cornerSize
                    height: cornerWindow.cornerSize
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    visible: root.cornerActive("bottom-right")
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: {
                        if (!cornerWindow.blocked)
                            root.triggered(root.cornerAction("bottom-right"), cornerWindow.screen.name);
                    }
                }
            }
        }
    }
}
