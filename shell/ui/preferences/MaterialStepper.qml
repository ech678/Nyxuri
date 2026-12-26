import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

M3.Surface {
    id: root

    property int value: 0
    property int from: 0
    property int to: 100
    property int stepSize: 1
    // Pause value requests without canceling a held pointer during async saves.
    property bool busy: false

    signal valueModified(int value)

    function setValue(nextValue) {
        if (!root.enabled || root.busy)
            return;
        const normalized = Math.max(root.from, Math.min(root.to, Math.round(nextValue)));
        if (normalized === root.value)
            return;

        root.valueModified(normalized);
    }

    implicitWidth: M3Tokens.dp(180)
    implicitHeight: M3Tokens.dp(44)
    tonalElevation: 3
    radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
    animateRadius: false

    StepButton {
        anchors.left: parent.left
        increase: false
    }

    M3.Label {
        anchors.centerIn: parent
        role: "titleLarge"
        fontKind: "numeric"
        text: root.value
        color: M3Tokens.color.m3onSurface
    }

    StepButton {
        anchors.right: parent.right
        increase: true
    }

    component StepButton: Item {
        id: button

        required property bool increase
        readonly property bool canChange: increase ? root.value < root.to : root.value > root.from
        readonly property real outerRadius: root.radius

        width: Math.min(M3Tokens.dp(54), Math.max(M3Tokens.dp(32), Math.floor(root.width * 0.3)))
        height: root.height
        opacity: canChange ? 1 : M3Tokens.stateOpacity.disabledContent
        Accessible.role: Accessible.Button
        Accessible.name: increase ? I18n.tr("Increase") : I18n.tr("Decrease")
        Accessible.onPressAction: root.setValue(root.value + (increase ? root.stepSize : -root.stepSize))

        M3.StateLayer {
            id: btnState

            anchors.fill: parent
            enabled: button.canChange
            color: M3Tokens.color.m3onSurface
            hovered: pointer.containsMouse
            pressed: pointer.pressed
            topLeftRadius: !button.increase ? button.outerRadius : 0
            bottomLeftRadius: !button.increase ? button.outerRadius : 0
            topRightRadius: button.increase ? button.outerRadius : 0
            bottomRightRadius: button.increase ? button.outerRadius : 0
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: button.increase ? "add" : "remove"
            iconSize: M3Tokens.size.iconM
            color: M3Tokens.color.m3onSurface
            font.weight: Font.Medium
        }

        MouseArea {
            id: pointer

            property bool repeated: false

            anchors.fill: parent
            enabled: button.canChange
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                repeated = false;
                btnState.startRipple(mouse.x, mouse.y);
            }
            onReleased: btnState.finishRipple()
            onCanceled: btnState.clearRipple()
            onClicked: {
                if (!repeated)
                    root.setValue(root.value + (button.increase ? root.stepSize : -root.stepSize));
            }

            Timer {
                interval: pointer.repeated ? 100 : 400
                repeat: true
                running: pointer.pressed && pointer.containsMouse && pointer.enabled && pointer.visible
                onTriggered: {
                    pointer.repeated = true;
                    root.setValue(root.value + (button.increase ? root.stepSize : -root.stepSize));
                }
            }
        }
    }
}
