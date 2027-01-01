pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string selectedPath: ""
    property string selectedName: ""
    property bool selectedIsDir: false
    property bool selectionValid: false
    property string currentPath: ""
    property bool currentFolderIsSelection: false
    property string selectionPrompt: ""
    property string acceptLabel: ""
    property bool hasSelection: false

    signal clearRequested
    signal acceptRequested

    Layout.fillWidth: true
    Layout.preferredHeight: 64
    radius: Appearance.rounding.large
    color: Appearance.colors.colSurfaceContainerHigh

    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.full
            color: Appearance.colors.colSurfaceContainerHighest

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 13
                spacing: 8

                MaterialSymbol {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    text: root.selectedIsDir ? "folder" : root.selectionValid ? "image" : "info"
                    iconSize: 20
                    color: root.selectionValid ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.selectedPath === "" ? root.currentFolderIsSelection ? I18n.tr("Current folder: %1").arg(root.currentPath) : root.selectionPrompt : root.selectedIsDir ? I18n.tr("Double-click to open ") + root.selectedName : root.selectedName
                    color: Appearance.colors.colOnSurfaceVariant
                    font.family: Fonts.ui
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                    elide: Text.ElideMiddle
                }
            }
        }

        PickerActionButton {
            label: I18n.tr("Cancel")
            iconName: "close"
            enabled: root.hasSelection
            onClicked: root.clearRequested()
        }

        PickerActionButton {
            label: root.acceptLabel
            iconName: "check"
            primary: root.selectionValid
            enabled: root.selectionValid
            onClicked: root.acceptRequested()
        }
    }

    component PickerActionButton: Item {
        id: actionButton

        required property string label
        property string iconName: ""
        property bool primary: false

        signal clicked()

        implicitWidth: Math.max(92, actionContent.implicitWidth + 30)
        implicitHeight: 44

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) / 2
            color: !actionButton.enabled
                ? Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledButtonContainer)
                : (actionButton.primary ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHighest)

            M3.StateLayer {
                id: actionState
                anchors.fill: parent
                enabled: actionButton.enabled
                radius: Math.min(width, height) / 2
                hovered: actionMouse.containsMouse
                pressed: actionMouse.pressed
                color: actionButton.primary ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
            }
        }

        RowLayout {
            id: actionContent

            anchors.centerIn: parent
            spacing: 7
            opacity: actionButton.enabled ? 1 : M3Tokens.stateOpacity.disabledContent

            MaterialSymbol {
                Layout.preferredWidth: actionButton.iconName === "" ? 0 : 19
                Layout.preferredHeight: 19
                visible: actionButton.iconName !== ""
                text: actionButton.iconName
                iconSize: 18
                color: actionButton.primary ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
            }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                text: actionButton.label
                color: actionButton.primary ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                font.weight: Font.DemiBold
            }
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            enabled: actionButton.enabled
            hoverEnabled: true
            cursorShape: actionButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => actionState.startRipple(mouse.x, mouse.y)
            onReleased: actionState.finishRipple()
            onCanceled: actionState.clearRipple()
            onClicked: actionButton.clicked()
        }
    }
}
