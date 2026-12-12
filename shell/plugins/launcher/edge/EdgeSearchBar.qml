pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui
import qs.commons.i18n

// Fork & Trim from references/caelestia/components/controls/SearchBar.qml
// Adapted to Nyxuri L1/L2 tokens (NexusStyle + Appearance + StateLayer + IconButton).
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

    readonly property int verticalPad: Math.round((NexusStyle.padding.medium + NexusStyle.padding.large) / 2)
    readonly property int leftPad: searchIcon.width + searchIcon.anchors.leftMargin + NexusStyle.spacing.medium + (modeChip.visible ? modeChip.width + NexusStyle.spacing.small : 0)
    readonly property int rightPad: clearIcon.width + clearIcon.anchors.rightMargin + NexusStyle.spacing.medium

    implicitHeight: Math.max(46, input.implicitHeight + verticalPad * 2)

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.m3colors.m3surfaceContainer
        radius: NexusStyle.rounding.full

        StateLayer {
            anchors.fill: parent
            layerRadius: bg.radius
            hovered: bgMouse.containsMouse && !input.activeFocus
            pressed: bgMouse.pressed && !input.activeFocus
            color: Appearance.colors.colOnSurface
        }

        MouseArea {
            id: bgMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: root.forceInputFocus()
        }
    }

    MaterialSymbol {
        id: searchIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: NexusStyle.padding.large
        text: "search"
        iconSize: NexusStyle.icon.small
        color: Appearance.colors.colOnSurfaceVariant
    }

    Rectangle {
        id: modeChip
        visible: root.modeBadge !== ""
        anchors.left: searchIcon.right
        anchors.leftMargin: NexusStyle.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: chipLabel.implicitWidth + NexusStyle.padding.medium
        implicitHeight: 26
        radius: NexusStyle.rounding.full
        color: Appearance.colors.colSecondaryContainer

        StyledText {
            id: chipLabel
            anchors.centerIn: parent
            text: root.modeBadge
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.labelMedium
            font.weight: NexusStyle.font.labelMediumWeight
            color: Appearance.colors.colOnSecondaryContainer
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clearModeRequested()
        }
    }

    StyledText {
        id: placeholder
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        text: root.placeholderText
        color: Appearance.m3colors.m3outline
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodyMedium
        elide: Text.ElideRight
        opacity: input.text.length > 0 ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: Animations.durations.expressiveDefaultEffects
                easing.type: Appearance.animation.expressiveDefaultEffects.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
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
        color: Appearance.colors.colOnSurface
        selectionColor: Appearance.colors.colPrimary
        selectedTextColor: Appearance.colors.colOnPrimary
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodyMedium
        renderType: Fonts.renderType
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

    IconButton {
        id: clearIcon
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: NexusStyle.padding.medium
        controlSize: 28
        iconSize: NexusStyle.icon.small
        iconName: "close"
        tooltipText: I18n.tr("Clear")
        enabled: input.text.length > 0
        opacity: input.text.length > 0 ? 1 : 0
        onClicked: root.clear()

        Behavior on opacity {
            NumberAnimation {
                duration: Animations.durations.expressiveDefaultEffects
                easing.type: Appearance.animation.expressiveDefaultEffects.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
            }
        }
    }
}
