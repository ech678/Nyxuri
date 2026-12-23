import QtQuick
import qs.commons

// Always reserves its layout slot. Only the existing spinner changes visibility.
Item {
    id: root

    property bool busy: false
    property color spinnerColor: Appearance.colors.colPrimary

    implicitWidth: Metrics.iconM
    implicitHeight: Metrics.iconM
    Accessible.ignored: true

    Item {
        id: spinner

        property bool running: root.busy && root.visible
        property int frameIndex: 0
        readonly property var spiralOrder: [2, 1, 0, 3, 6, 7, 8, 5, 4]

        function spiralPosition(dotIndex) {
            return spiralOrder.indexOf(dotIndex);
        }

        anchors.centerIn: parent
        visible: root.busy
        implicitWidth: 15
        implicitHeight: 15
        onRunningChanged: {
            if (!running)
                frameIndex = 0;
        }

        Timer {
            interval: 90
            repeat: true
            running: spinner.running
            onTriggered: spinner.frameIndex = (spinner.frameIndex + 1) % (spinner.spiralOrder.length * 2 + 1)
        }

        Grid {
            anchors.centerIn: parent
            rows: 3
            columns: 3
            spacing: 3

            Repeater {
                model: 9

                delegate: Rectangle {
                    required property int index
                    readonly property int spiralPosition: spinner.spiralPosition(index)
                    readonly property bool lightingPhase: spinner.frameIndex < spinner.spiralOrder.length
                    readonly property int activeStep: lightingPhase ? spinner.frameIndex : spinner.spiralOrder.length - 1
                    readonly property int fadeStep: lightingPhase ? 0 : spinner.frameIndex - spinner.spiralOrder.length
                    readonly property int trailDistance: activeStep - spiralPosition
                    readonly property bool illuminated: lightingPhase ? spiralPosition <= activeStep : spiralPosition >= fadeStep

                    width: 3
                    height: 3
                    radius: width / 2
                    color: root.spinnerColor
                    opacity: !illuminated ? 0.18 : trailDistance === 0 ? 1 : trailDistance === 1 ? 0.8 : trailDistance === 2 ? 0.64 : 0.48
                    scale: trailDistance === 0 ? 1.35 : 1

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }
}
