import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

import qs.services.media
Item {
    id: root

    property bool active: false
    property int sampleCount: 20
    property list<real> points: []
    property real normalizationCeiling: 100
    readonly property bool audioSignalActive: points.length > 0 && points.some(p => p > 0)

    ServiceRef {
        service: IslandVisualizerService
        active: root.active
    }

    onActiveChanged: {
        if (!active)
            root.points = [];
    }

    Connections {
        target: IslandVisualizerService
        function onPointsChanged() {
            if (root.active) {
                root.points = IslandVisualizerService.points;
            }
        }
    }
}
