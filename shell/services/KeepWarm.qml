pragma ComponentBehavior: Bound

// Fork & Trim from references/iNiR/modules/common/KeepWarm.qml
// Keeps heavy closed surfaces warm for fast reopen, then unloads after keepMs.
// Drops immediately when MemoryPressureService reports system memory pressure
// (MemAvailable < max(768 MiB, 10% MemTotal)).
import QtQuick
import qs.services.system

QtObject {
    id: root

    property bool active: false
    property int keepMs: 60000
    property bool warm: false
    property bool _holdingPressure: false
    readonly property bool retained: root.active || root.warm

    function _syncPressureWatch(): void {
        const want = root.warm && !root.active;
        if (want && !root._holdingPressure) {
            root._holdingPressure = true;
            MemoryPressureService.acquirePressure();
        } else if (!want && root._holdingPressure) {
            root._holdingPressure = false;
            MemoryPressureService.releasePressure();
        }
    }

    property var _pressureWatcher: Connections {
        target: MemoryPressureService
        function onSystemPressureOverChanged() {
            if (MemoryPressureService.systemPressureOver && !root.active && root.warm) {
                root._release.stop();
                root.warm = false;
            }
        }
    }

    property Timer _release: Timer {
        repeat: false
        interval: Math.max(1, root.keepMs)
        onTriggered: {
            if (!root.active)
                root.warm = false;
        }
    }

    function dropNow(): void {
        root._release.stop();
        if (!root.active)
            root.warm = false;
    }

    onWarmChanged: root._syncPressureWatch()

    onActiveChanged: {
        if (root.active) {
            root._release.stop();
            root.warm = true;
        } else if (root.warm) {
            if (MemoryPressureService.systemPressureOver) {
                root._release.stop();
                Qt.callLater(root.dropNow);
            } else {
                root._release.restart();
            }
        }
        root._syncPressureWatch();
    }

    Component.onCompleted: {
        if (root.active)
            root.warm = true;
        root._syncPressureWatch();
    }

    Component.onDestruction: {
        root._release.stop();
        if (root._holdingPressure) {
            root._holdingPressure = false;
            MemoryPressureService.releasePressure();
        }
    }
}
