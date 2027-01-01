import QtQuick
import qs.commons
import qs.services

import qs.services.surfaces
Item {
    id: root

    property var parentModal: null
    property bool presentationActive: true
    readonly property var searchLeaf: null

    ProbePageState {}

    Item {
        id: anchorTarget

        width: 240
        height: 48
    }

    SettingsSearchAnchor {
        anchorId: "probe-thirdparty.section.overlay"
        target: anchorTarget
    }

    SettingsSearchAnchor {
        anchorId: "probe-thirdparty.section.undeclared"
        target: anchorTarget
    }

    SettingsSearchAnchor {
        anchorId: "shell.section.log"
        target: anchorTarget
    }

    Text {
        anchors.centerIn: parent
        color: "#f4f4f8"
        font.pixelSize: M3Tokens.type.baseline.titleMedium.size
        text: "third-party probe page"
    }
}
