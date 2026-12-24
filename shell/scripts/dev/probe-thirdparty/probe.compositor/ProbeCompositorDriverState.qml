import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property string mountMarker: Quickshell.env("NYXURI_PROBE_COMPOSITOR_MARKER") || ""

    FileView {
        id: marker

        path: root.mountMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    Component.onCompleted: marker.setText("mounted")
    Component.onDestruction: marker.setText("unmounted")
}
