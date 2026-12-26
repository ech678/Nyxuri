import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.ui

Item {
    id: root

    property string roleId: ""
    property int panelWidth: 360
    property var panelScreen: null
    readonly property bool panelPresented: WidgetState.isSidebarOpen(root.roleId)
    readonly property string sidebarMarker: Quickshell.env("NYXURI_PROBE_SIDEBAR_MARKER") || ""
    readonly property var blurBackgroundItems: [card]

    function finishClosing() {
        WidgetState.setSidebarOpen(root.roleId, false);
    }

    FileView {
        id: markerFile

        path: root.sidebarMarker
        blockLoading: true
        watchChanges: false
        atomicWrites: true
    }

    Rectangle {
        id: card

        anchors.fill: parent
        anchors.margins: 12
        color: "#20242c"
        radius: 24

        StyledText {
            anchors.centerIn: parent
            color: "#f4f4f8"
            text: "Probe sidebar panel"
        }
    }

    Component.onCompleted: markerFile.setText("sidebar-mounted")
    Component.onDestruction: markerFile.setText("sidebar-unmounted")
}
