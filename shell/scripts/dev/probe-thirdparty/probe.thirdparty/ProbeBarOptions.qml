import QtQuick
import qs.commons

Item {
    property var page: null

    implicitWidth: 240
    implicitHeight: 48

    Text {
        anchors.centerIn: parent
        color: "#f4f4f8"
        font.pixelSize: NexusStyle.font.bodyMedium
        text: "third-party probe options"
    }
}
