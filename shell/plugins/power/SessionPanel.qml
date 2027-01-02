import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.effects

PanelWindow {
    id: root

    required property var targetScreen
    readonly property real buttonSize: Math.max(72, Math.min(128, (width - 112 - actionRow.spacing * 4) / 5))

    property int selectedIndex: 0
    property bool closing: false

    signal actionTriggered(string action)
    signal dismissRequested
    signal dismissFinished

    function requestDismiss() {
        if (root.closing)
            return;
        root.closing = true;
    }

    function trigger(action) {
        if (root.closing)
            return;
        root.closing = true;
        root.actionTriggered(action);
    }

    screen: targetScreen
    visible: true
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "nyxuri-shell-session"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    Component.onCompleted: {
        root.selectedIndex = 0;
        interactionArea.forceActiveFocus(Qt.OtherFocusReason);
    }

    Item {
        id: interactionArea

        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (root.closing) {
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                root.selectedIndex = (root.selectedIndex + actionRepeater.count - 1) % actionRepeater.count;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                root.selectedIndex = (root.selectedIndex + 1) % actionRepeater.count;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat) {
                    const selected = actionRepeater.itemAt(root.selectedIndex);
                    if (selected)
                        root.trigger(selected.modelData.action);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape) {
                root.requestDismiss();
                event.accepted = true;
                return;
            }
            // Number shortcuts 1..N map onto the visible actions; the mapping
            // follows the model so the list can change without breaking keys.
            const shortcutIndex = event.key - Qt.Key_1;
            if (shortcutIndex < 0 || shortcutIndex >= actionRepeater.count)
                return;
            const shortcutItem = actionRepeater.itemAt(shortcutIndex);
            if (shortcutItem)
                root.trigger(shortcutItem.modelData.action);
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.requestDismiss()
        }

        M3.RevealContainer {
            id: menuReveal
            anchors.centerIn: parent
            width: menuBackground.width
            height: menuBackground.height
            open: !root.closing
            originEdge: "center"
            revealMode: "grow"
            speed: M3Motion.fast
            collapsedScale: 0.92
            slideDistance: 0
            onClosed: {
                if (root.closing)
                    root.dismissFinished();
            }

            M3.Surface {
                id: menuBackground

                anchors.centerIn: parent
                width: actionRow.implicitWidth + 56
                height: actionRow.implicitHeight + 56
                radius: M3Tokens.shape.extraLarge
                tonalElevation: 2
                surfaceColor: BlurService.backgroundColor(M3Tokens.color.m3surfaceContainer)
                animateRadius: false

            MouseArea {
                anchors.fill: parent
            }

            RowLayout {
                id: actionRow

                anchors.centerIn: parent
                spacing: M3Tokens.spacing.large

                Repeater {
                    id: actionRepeater
                    model: [
                        {
                            "action": "lock",
                            "icon": "lock",
                            "label": I18n.tr("Lock screen"),
                            "key": "1"
                        },
                        {
                            "action": "logout",
                            "icon": "logout",
                            "label": I18n.tr("Log out"),
                            "key": "2"
                        },
                        {
                            "action": "suspend",
                            "icon": "pause",
                            "label": I18n.tr("Lock and suspend"),
                            "key": "3"
                        },
                        {
                            "action": "reboot",
                            "icon": "restart_alt",
                            "label": I18n.tr("Restart"),
                            "key": "4"
                        },
                        {
                            "action": "poweroff",
                            "icon": "power_settings_new",
                            "label": I18n.tr("Shut down"),
                            "key": "5"
                        }
                    ]

                    delegate: M3.Surface {
                        id: actionButton

                        required property int index
                        required property var modelData
                        readonly property bool selected: root.selectedIndex === index

                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.label
                        Accessible.focused: selected && interactionArea.activeFocus
                        Accessible.onPressAction: root.trigger(modelData.action)

                        Layout.preferredWidth: root.buttonSize
                        Layout.preferredHeight: root.buttonSize
                        radius: M3Tokens.shape.large
                        animateRadius: false
                        colorAnimSpeed: M3Motion.fast
                        surfaceColor: actionButton.selected ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHigh

                        M3.StateLayer {
                            id: actionState

                            anchors.fill: parent
                            color: actionButton.selected ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                            hovered: actionMouse.containsMouse
                            pressed: actionMouse.pressed
                        }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 18
                            height: 18
                            radius: M3Tokens.shape.small
                            color: actionButton.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHighest

                            M3.Label {
                                anchors.centerIn: parent
                                role: "labelSmall"
                                fontKind: "mono"
                                font.weight: Font.Bold
                                text: actionButton.modelData.key
                                color: actionButton.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: M3Tokens.dp(5)

                            Item {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 60
                                Layout.preferredHeight: 60

                                MaterialSymbol {
                                    id: actionIcon

                                    anchors.centerIn: parent
                                    text: actionButton.modelData.icon
                                    iconSize: 54
                                    fill: 0
                                    color: actionButton.selected ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                                    scale: actionMouse.pressed ? 50 / 54 : (actionButton.selected ? 1 : 44 / 54)
                                    transformOrigin: Item.Center
                                    smooth: true
                                    layer.enabled: visible && Math.abs(scale - 1) > 0.001
                                    layer.smooth: true
                                    layer.mipmap: true

                                    Behavior on scale {
                                        M3.SpatialAnim {
                                            speed: M3Motion.fast
                                        }
                                    }

                                    Behavior on color {
                                        M3.ColorAnim {
                                            speed: M3Motion.fast
                                        }
                                    }
                                }
                            }

                            M3.Label {
                                Layout.alignment: Qt.AlignHCenter
                                role: "bodyLarge"
                                font.weight: Font.DemiBold
                                text: actionButton.modelData.label
                                color: actionButton.selected ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                            }
                        }

                        MouseArea {
                            id: actionMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = actionButton.index
                            onPressed: mouse => actionState.startRipple(mouse.x, mouse.y)
                            onReleased: actionState.finishRipple()
                            onCanceled: actionState.clearRipple()
                            onClicked: root.trigger(actionButton.modelData.action)
                        }
                    }
                }
            }
        }
        }

        CompositorBlurRegion {
            targetWindow: root
            backgroundItem: menuBackground
            blurEnabled: true
            regionActive: menuReveal.settled
            radius: menuBackground.radius
        }
    }

    mask: Region {
        item: interactionArea
    }
}
