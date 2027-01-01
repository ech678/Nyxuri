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
    readonly property bool retained: root.active || root.warm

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
        interval: MemoryPressureService.systemPressureOver ? 0 : Math.max(0, root.keepMs)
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

    onActiveChanged: {
        if (root.active) {
            root._release.stop();
            root.warm = true;
        } else if (root.warm) {
            root._release.restart();
        }
    }

    Component.onCompleted: {
        if (root.active)
            root.warm = true;
    }

    Component.onDestruction: {
        root._release.stop();
    }
}
