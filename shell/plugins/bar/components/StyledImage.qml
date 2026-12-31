import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Fork & Trim: iNiR modules/common/widgets/StyledImage.qml
// Asynchronous image with fade-in and fallbacks
Image {
    id: root

    asynchronous: true
    retainWhileLoading: true
    visible: opacity > 0
    opacity: (status === Image.Ready) ? 1 : 0
    Behavior on opacity {
        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }

    property list<string> fallbacks: []
    property int currentFallbackIndex: 0
    property int maxSourceDimension: 1024
    readonly property real _sourceScale: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    sourceSize: Qt.size(Math.max(1, Math.min(root.maxSourceDimension, Math.ceil(width * root._sourceScale))), Math.max(1, Math.min(root.maxSourceDimension, Math.ceil(height * root._sourceScale))))

    onStatusChanged: {
        if (status === Image.Error && currentFallbackIndex < fallbacks.length) {
            source = fallbacks[currentFallbackIndex];
            currentFallbackIndex += 1;
        }
    }
}
