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
    property var levels: [0, 0, 0, 0]
    property bool signal: false

    readonly property bool hasSignal: root._acquired && IslandVisualizerService.cavaAvailable && root.signal

    visible: root.hasSignal
    implicitWidth: root.hasSignal ? 14 : 0
    implicitHeight: Math.max(8, Math.round(root.maxBarHeight))

    function applyPoints(points): void {
        if (!points || points.length === 0) {
            if (root.signal)
                root.signal = false;
            if (root.levels[0] !== 0 || root.levels[1] !== 0 || root.levels[2] !== 0 || root.levels[3] !== 0)
                root.levels = [0, 0, 0, 0];
            return;
        }
        const next = [0, 0, 0, 0];
        let any = false;
        for (let i = 0; i < 4; i += 1) {
            const idx = Math.min(points.length - 1, Math.floor((i + 0.5) * points.length / 4));
            const raw = Number(points[idx]) || 0;
            next[i] = Math.max(0, Math.min(1, raw / 100.0));
        }
        for (let i = 0; i < points.length; i += 1) {
            if (Number(points[i]) > 0) {
                any = true;
                break;
            }
        }
        if (root.signal !== any)
            root.signal = any;
        const current = root.levels;
        if (current && current[0] === next[0] && current[1] === next[1] && current[2] === next[2] && current[3] === next[3])
            return;
        root.levels = next;
    }

    function syncLease(): void {
        if (root.active && !root._acquired) {
            root._acquired = true;
            IslandVisualizerService.acquire();
            root.applyPoints(IslandVisualizerService.points);
        } else if (!root.active && root._acquired) {
            root._acquired = false;
            IslandVisualizerService.release();
            root.applyPoints([]);
        }
    }

    onActiveChanged: root.syncLease()
    Component.onCompleted: root.syncLease()
    Component.onDestruction: {
        if (root._acquired) {
            root._acquired = false;
            IslandVisualizerService.release();
            root.applyPoints([]);
        }
    }

    Connections {
        target: IslandVisualizerService
        function onPointsChanged() {
            if (root._acquired)
                root.applyPoints(IslandVisualizerService.points);
        }
    }

    Row {
        anchors.centerIn: parent
        height: root.height
        spacing: 2

        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index

                readonly property real sampleValue: {
                    if (!root.hasSignal)
                        return 0;
                    return root.levels[index] ?? 0;
                }

                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: Math.round(Math.max(3, 3 + (root.maxBarHeight - 3) * sampleValue))
                radius: 1
                color: root.barColor
                opacity: 0.9

                Behavior on height {
                    enabled: root.hasSignal
                    NumberAnimation {
                        duration: 85
                        easing.type: Easing.OutQuad
                    }
                }
            }
        }
    }
}
