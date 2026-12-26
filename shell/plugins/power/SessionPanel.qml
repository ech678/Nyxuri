import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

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

            Rectangle {
                id: menuBackground

                anchors.centerIn: parent
                width: actionRow.implicitWidth + 56
                height: actionRow.implicitHeight + 56
                radius: Appearance.rounding.extraLarge
                color: Appearance.colors.colLayer0

            MouseArea {
                anchors.fill: parent
            }

            RowLayout {
                id: actionRow

                anchors.centerIn: parent
                spacing: 16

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

                    delegate: Rectangle {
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
                        radius: Appearance.rounding.large
                        color: actionMouse.pressed ? Appearance.colors.colPrimaryActive : (actionButton.selected ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer1)

                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 18
                            height: 18
                            radius: Appearance.rounding.small
                            color: actionButton.selected ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2

                            StyledText {
                                anchors.centerIn: parent
                                text: actionButton.modelData.key
                                font.family: Fonts.mono
                                font.pixelSize: NexusStyle.font.monoSmall
                                font.weight: Font.Bold
                                color: actionButton.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 5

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
                                    color: actionButton.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                    scale: actionMouse.pressed ? 50 / 54 : (actionButton.selected ? 1 : 44 / 54)
                                    transformOrigin: Item.Center
                                    smooth: true
                                    layer.enabled: true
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

                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: actionButton.modelData.label
                                color: actionButton.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.bodyLarge
                                font.weight: Font.DemiBold
                            }
                        }

                        MouseArea {
                            id: actionMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = actionButton.index
                            onClicked: root.trigger(actionButton.modelData.action)
                        }

                        Behavior on color {
                            M3.ColorAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }
                }
            }
        }
        }

        CompositorBlurRegion {
            targetWindow: root
            backgroundItem: menuBackground
            radius: menuBackground.radius
        }
    }

    mask: Region {
        item: interactionArea
    }
}
