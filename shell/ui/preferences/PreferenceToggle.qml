import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Full-row toggle (Caelestia Nexus proportions on M3Tokens): icon + bodyMedium
// title + labelSmall supporting text on the left, canonical M3Switch on the right.
ConnectedRect {
    id: root

    property string text: ""
    property string subtext: ""
    property string icon: ""
    property alias checked: toggleItem.checked
    property bool modified: false
    property string resetTooltip: ""

    signal toggled(bool checked)
    signal resetRequested

    function toggle(): void {
        if (!enabled)
            return;
        toggleItem.checked = !toggleItem.checked;
        root.toggled(toggleItem.checked);
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(column.implicitHeight, toggleItem.implicitHeight) + M3Tokens.padding.medium * 2
    opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    M3.StateLayer {
        id: stateLayer

        anchors.fill: parent
        color: M3Tokens.color.m3onSurface
        hovered: rowPress.containsMouse || toggleItem.hovered
        pressed: rowPress.pressed || toggleItem.pressed
    }

    // Below the content row in z so the switch keeps its own drag/click hit area.
    MouseArea {
        id: rowPress

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.toggle()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            visible: root.icon.length > 0
            Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
            text: root.icon
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: M3Tokens.color.m3onSurfaceVariant
        }

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.text
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext.length > 0
                text: root.subtext
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
            }
        }

        Loader {
            active: root.modified
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: M3.IconButton {
                id: resetBtn

                size: "xs"
                variant: "standard"
                icon: "restart_alt"
                accessibleName: root.resetTooltip.length > 0 ? root.resetTooltip : I18n.tr("Reset to default")
                onClicked: root.resetRequested()

                PopupToolTip {
                    extraVisibleCondition: resetBtn.hovered
                    text: resetBtn.accessibleName
                }
            }
        }

        M3.Switch {
            id: toggleItem

            Layout.alignment: Qt.AlignVCenter
            checkedIcon: "check"
            enabled: root.enabled
            accessibleName: root.text
            onToggled: root.toggled(toggleItem.checked)
        }
    }
}
