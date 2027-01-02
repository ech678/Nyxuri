import Quickshell
import qs.commons

Region {
    id: root

    required property real surfaceWidth
    required property real surfaceHeight
    property bool topEdge: true
    property bool bottomEdge: true
    property bool leftEdge: true
    property bool rightEdge: true
    property bool active: false
    property var cornerActions: ({})

    function cornerSize(corner, onEdge) {
        return active && onEdge && root.cornerActions[corner] && root.cornerActions[corner] !== "disabled" ? M3Tokens.dp(8) : 0;
    }

    readonly property real tlSize: root.cornerSize("top-left", root.topEdge && root.leftEdge)
    readonly property real trSize: root.cornerSize("top-right", root.topEdge && root.rightEdge)
    readonly property real blSize: root.cornerSize("bottom-left", root.bottomEdge && root.leftEdge)
    readonly property real brSize: root.cornerSize("bottom-right", root.bottomEdge && root.rightEdge)

    intersection: Intersection.Subtract

    Region {
        x: 0
        y: 0
        width: root.tlSize
        height: root.tlSize
    }

    Region {
        x: root.surfaceWidth - root.trSize
        y: 0
        width: root.trSize
        height: root.trSize
    }

    Region {
        x: 0
        y: root.surfaceHeight - root.blSize
        width: root.blSize
        height: root.blSize
    }

    Region {
        x: root.surfaceWidth - root.brSize
        y: root.surfaceHeight - root.brSize
        width: root.brSize
        height: root.brSize
    }
}
