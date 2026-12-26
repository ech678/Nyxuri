import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical LoadingIndicator (7-shape morph loop + dual
// rotation, 48dp container / 38dp active indicator, contained or uncontained).
// Reuses shell/ui/MaterialShapeCanvas.qml (AndroidX rounded-polygon JS port).
// Exact tokens from .agents/skills/m3-expressive/references/component-tokens.md (LoadingIndicator v0_7_0).
Item {
    id: root

    property bool running: true
    property bool contained: false
    property real size: M3Tokens.dp(48)
    property color containerColor: M3Tokens.color.m3primaryContainer
    property color indicatorColor: root.contained ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3primary
    property string accessibleName: "Loading"
    property int shapeIndex: 0

    readonly property real clampedSize: Math.max(M3Tokens.dp(24), Math.min(M3Tokens.dp(240), root.size))
    readonly property real activeSize: Math.round(root.clampedSize * (38 / 48))
    readonly property bool activeMotion: root.running && root.visible && M3Motion.enabled

    // Official 7-shape M3 Expressive loading morph sequence.
    readonly property var shapes: [
        MaterialShapeCanvas.Shape.SoftBurst,
        MaterialShapeCanvas.Shape.Cookie9Sided,
        MaterialShapeCanvas.Shape.Pentagon,
        MaterialShapeCanvas.Shape.Pill,
        MaterialShapeCanvas.Shape.Sunny,
        MaterialShapeCanvas.Shape.Cookie4Sided,
        MaterialShapeCanvas.Shape.Oval
    ]

    property real _stepRotation: 0
    property real _continuousRotation: 0
    property bool _ready: false

    implicitWidth: root.clampedSize
    implicitHeight: root.clampedSize
    width: implicitWidth
    height: implicitHeight

    Accessible.role: Accessible.ProgressBar
    Accessible.name: root.accessibleName

    Component.onCompleted: Qt.callLater(() => {
        if (root) root._ready = true;
    })

    M3Surface {
        anchors.fill: parent
        visible: root.contained
        radius: height / 2
        animateRadius: false
        surfaceColor: root.containerColor
    }

    Behavior on _stepRotation {
        enabled: root._ready && root.activeMotion
        M3SpatialAnim {
            speed: M3Motion.slow
        }
    }

    Item {
        id: shapeHost

        anchors.centerIn: parent
        width: root.activeSize
        height: root.activeSize
        rotation: root._continuousRotation + root._stepRotation

        MaterialShapeCanvas {
            id: shapeCanvas

            anchors.fill: parent
            implicitSize: root.activeSize
            shape: root.shapes[root.shapeIndex % root.shapes.length]
            color: root.indicatorColor
            animation: M3SpatialAnim {
                speed: M3Motion.slow
            }
        }
    }

    Timer {
        id: morphTimer

        interval: Math.max(120, M3Motion.scaledDuration(M3Motion.loadingMorphInterval))
        repeat: true
        running: root.activeMotion
        onTriggered: {
            root.shapeIndex = (root.shapeIndex + 1) % root.shapes.length;
            root._stepRotation += 60;
        }
    }

    RotationAnimation on _continuousRotation {
        id: spinAnim

        running: root.activeMotion
        from: 0
        to: 360
        easing.type: Easing.Linear
        loops: Animation.Infinite
        duration: Math.max(400, M3Motion.scaledDuration(M3Motion.loadingRotationDuration))
    }
}
