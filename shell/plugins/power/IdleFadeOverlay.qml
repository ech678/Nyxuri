// Fork & Trim: references/noctalia-legacy-v4/Modules/Background/FadeOverlay.qml
// SPDX-License-Identifier: MIT
//
// Fullscreen dim-to-black overlay shown during IdleBackend.fadeDuration before
// an idle behavior executes. Loader + Variants keep per-screen windows at zero
// VRAM when idle fade is not active.

import QtQuick
import Quickshell
import Quickshell.Wayland

Item {
    id: root

    required property var backend

    Loader {
        active: Boolean(root.backend && root.backend.fadePending !== "" && root.backend.fadeDuration > 0)
        asynchronous: false

        sourceComponent: Variants {
            model: Quickshell.screens

            delegate: PanelWindow {
                id: overlay

                required property ShellScreen modelData

                screen: modelData
                color: Qt.rgba(0, 0, 0, 0)

                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "nyxuri-idle-fade-overlay"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                WlrLayershell.exclusionMode: ExclusionMode.Ignore

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                ColorAnimation on color {
                    running: true
                    from: Qt.rgba(0, 0, 0, 0)
                    to: Qt.rgba(0, 0, 0, 1)
                    duration: Math.max(100, (root.backend ? root.backend.fadeDuration : 2) * 1000)
                    easing.type: Easing.InQuad
                }
            }
        }
    }
}
