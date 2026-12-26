import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Action/navigation row (Caelestia Nexus proportions on M3Tokens): leading icon,
// bodyMedium title + labelSmall supporting text, trailing chevron.
ConnectedRect {
    id: root

    property alias icon: iconLabel.text
    property alias text: titleLabel.text
    property alias subtext: subLabel.text
    property string trailingIcon: "chevron_right"

    signal clicked

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + M3Tokens.padding.medium * 2
    opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    Behavior on opacity {
        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }

    M3.StateLayer {
        id: stateLayer

        anchors.fill: parent
        color: M3Tokens.color.m3onSurface
        hovered: rowPress.containsMouse
        pressed: rowPress.pressed
    }

    MouseArea {
        id: rowPress

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            id: iconLabel

            visible: text.length > 0
            Layout.preferredWidth: text.length > 0 ? implicitWidth : 0
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: M3Tokens.color.m3onSurfaceVariant
        }

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: titleLabel

                Layout.fillWidth: true
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                id: subLabel

                Layout.fillWidth: true
                visible: text.length > 0
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
                animateChange: true
            }
        }

        MaterialSymbol {
            visible: root.trailingIcon.length > 0
            Layout.preferredWidth: root.trailingIcon.length > 0 ? implicitWidth : 0
            text: root.trailingIcon
            iconSize: M3Tokens.size.iconM
            color: M3Tokens.color.m3onSurfaceVariant
        }
    }
}
