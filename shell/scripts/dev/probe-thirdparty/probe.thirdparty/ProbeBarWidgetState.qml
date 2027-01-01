import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services

import qs.services.bar
Item {
    id: root

    property var widgetEntry
    property var widgetBar
    property bool vertical: false

    readonly property string mountMarker: Quickshell.env("NYXURI_PROBE_BAR_MARKER") || ""
    readonly property string leftClickAxis: BarClickActions.gestureForButton(Qt.LeftButton)

    implicitWidth: 116
    implicitHeight: 28

    FileView {
        id: marker

        path: root.mountMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    Text {
        anchors.centerIn: parent
        color: "#f4f4f8"
        font.pixelSize: M3Tokens.type.baseline.bodySmall.size
        text: "plugin bar"
    }

    Component.onCompleted: marker.setText("mounted")
    Component.onDestruction: marker.setText("unmounted")
}
