import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Fork & Trim: iNiR modules/common/widgets/StyledImage.qml
// Asynchronous image with fade-in and fallbacks
Image {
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

    onStatusChanged: {
        if (status === Image.Error && currentFallbackIndex < fallbacks.length) {
            source = fallbacks[currentFallbackIndex];
            currentFallbackIndex += 1;
        }
    }
}
