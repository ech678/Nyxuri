import QtQuick
import qs.services
import qs.commons

// On-demand 4-bar micro audio spectrum for the Dynamic Island lyrics face.
// Acquires IslandVisualizerService strictly while enabled and playing; collapses
// to zero width (no static dead dots) when cava is unavailable or silent.
Item {
    id: root

    property bool active: false
    property color barColor: Appearance.colors.colPrimary
    property real maxBarHeight: 14

    property bool _acquired: false
    property var points: []

    readonly property bool hasSignal: root._acquired && IslandVisualizerService.cavaAvailable && root.points.length > 0 && root.points.some(p => Number(p) > 0)

    visible: root.hasSignal
    implicitWidth: root.hasSignal ? 14 : 0
    implicitHeight: Math.max(8, Math.round(root.maxBarHeight))

    function syncLease(): void {
        if (root.active && !root._acquired) {
            root._acquired = true;
            IslandVisualizerService.acquire();
            root.points = IslandVisualizerService.points;
        } else if (!root.active && root._acquired) {
            root._acquired = false;
            IslandVisualizerService.release();
            root.points = [];
        }
    }

    onActiveChanged: root.syncLease()
    Component.onCompleted: root.syncLease()
    Component.onDestruction: {
        if (root._acquired) {
            root._acquired = false;
            IslandVisualizerService.release();
            root.points = [];
        }
    }

    Connections {
        target: IslandVisualizerService
        function onPointsChanged() {
            if (root._acquired)
                root.points = IslandVisualizerService.points;
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index

                readonly property real sampleValue: {
                    if (!root.hasSignal)
                        return 0;
                    const idx = Math.min(root.points.length - 1, Math.floor((index + 0.5) * root.points.length / 4));
                    return Math.max(0, Math.min(1, (Number(root.points[idx]) || 0) / 100.0));
                }

                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: Math.round(Math.max(3, 3 + (root.maxBarHeight - 3) * sampleValue))
                radius: 1
                color: root.barColor
                opacity: 0.9

                Behavior on height {
                    NumberAnimation {
                        duration: 85
                        easing.type: Easing.OutQuad
                    }
                }
            }
        }
    }
}
