pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

// Fork & Trim from references/caelestia/components/controls/SearchBar.qml
// Adapted to Nyxuri L1/L2 tokens (M3Tokens + M3.Surface + M3.StateLayer + M3.IconButton).
Item {
    id: root

    property string placeholderText: ""
    property alias text: input.text
    property string modeBadge: ""

    signal edited(string text)
    signal accepted
    signal clearModeRequested
    signal keyRouted(var event)

    function forceInputFocus(): void {
        input.forceActiveFocus();
    }

    function clear(): void {
        input.text = "";
    }

    readonly property int verticalPad: Math.round((M3Tokens.padding.medium + M3Tokens.padding.large) / 2)
    readonly property int leftPad: searchIcon.width + searchIcon.anchors.leftMargin + M3Tokens.spacing.medium + (modeChip.visible ? modeChip.width + M3Tokens.spacing.small : 0)
    readonly property int rightPad: clearIcon.width + clearIcon.anchors.rightMargin + M3Tokens.spacing.medium

    implicitHeight: Math.max(M3Tokens.size.touchTarget, input.implicitHeight + verticalPad * 2)

    M3.Surface {
        id: bg
        anchors.fill: parent
        tonalElevation: 2
        radius: M3Tokens.shape.full
        animateRadius: false

        M3.StateLayer {
            id: bgState
            anchors.fill: parent
            radius: bg.height / 2
            hovered: bgMouse.containsMouse && !input.activeFocus
            pressed: bgMouse.pressed && !input.activeFocus
            color: M3Tokens.color.m3onSurface
        }

        MouseArea {
            id: bgMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onPressed: mouse => {
                if (!input.activeFocus)
                    bgState.startRipple(mouse.x, mouse.y);
            }
            onReleased: bgState.finishRipple()
            onCanceled: bgState.clearRipple()
            onClicked: root.forceInputFocus()
        }
    }

    MaterialSymbol {
        id: searchIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.large
        text: "search"
        iconSize: M3Tokens.size.iconS
        color: M3Tokens.color.m3onSurfaceVariant
    }

    Rectangle {
        id: modeChip
        visible: root.modeBadge !== ""
        anchors.left: searchIcon.right
        anchors.leftMargin: M3Tokens.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: chipLabel.implicitWidth + M3Tokens.padding.medium
        implicitHeight: M3Tokens.dp(28)
        radius: M3Tokens.shape.full
        color: M3Tokens.color.m3secondaryContainer

        M3.Label {
            id: chipLabel
            anchors.centerIn: parent
            text: root.modeBadge
            role: "labelMedium"
            color: M3Tokens.color.m3onSecondaryContainer
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clearModeRequested()
        }
    }

    M3.Label {
        id: placeholder
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        text: root.placeholderText
        color: M3Tokens.color.m3onSurfaceVariant
        role: "bodyMedium"
        elide: Text.ElideRight
        opacity: input.text.length > 0 ? 0 : 1

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.normal
            }
        }
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        color: M3Tokens.color.m3onSurface
        selectionColor: M3Tokens.color.m3primary
        selectedTextColor: M3Tokens.color.m3onPrimary
        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
        renderType: M3Tokens.font.renderType
        font.hintingPreference: M3Tokens.font.hintingPreference
        clip: true
        focus: true
        onTextChanged: root.edited(text)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.accepted();
                event.accepted = true;
            } else {
                root.keyRouted(event);
            }
        }
    }

    M3.IconButton {
        id: clearIcon
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: M3Tokens.padding.small
        size: "xs"
        variant: "standard"
        icon: "close"
        accessibleName: I18n.tr("Clear")
        enabled: input.text.length > 0
        opacity: input.text.length > 0 ? 1 : 0
        onClicked: root.clear()

        PopupToolTip {
            extraVisibleCondition: clearIcon.hovered && clearIcon.enabled
            text: I18n.tr("Clear")
        }

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.normal
            }
        }
    }
}
