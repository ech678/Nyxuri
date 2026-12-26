import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property string pageMarker: Quickshell.env("NYXURI_PROBE_PAGE_MARKER") || ""

    FileView {
        id: marker

        path: root.pageMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    Component.onCompleted: marker.setText("page")
    Component.onDestruction: marker.setText("closed")
}
