pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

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
                    font.pixelSize: NexusStyle.font.bodySmall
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

    component PickerActionButton: RippleButton {
        id: actionButton

        required property string label
        property string iconName: ""
        property bool primary: false

        implicitWidth: Math.max(92, actionContent.implicitWidth + 30)
        implicitHeight: 44
        padding: 0
        buttonRadius: Appearance.rounding.full
        containerColor: primary ? Appearance.colors.colPrimary : Appearance.colors.colSurfaceContainerHighest
        stateLayerColor: primary ? Appearance.colors.colPrimaryHover : Appearance.colors.colSurfaceContainerHighestHover
        rippleColor: primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface

        contentItem: Item {
            RowLayout {
                id: actionContent

                anchors.centerIn: parent
                spacing: 7

                MaterialSymbol {
                    Layout.preferredWidth: actionButton.iconName === "" ? 0 : 19
                    Layout.preferredHeight: 19
                    visible: actionButton.iconName !== ""
                    text: actionButton.iconName
                    iconSize: 18
                    color: actionButton.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
                }

                StyledText {
                    Layout.alignment: Qt.AlignVCenter
                    text: actionButton.label
                    color: actionButton.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodySmall
                    font.weight: Font.DemiBold
                }
            }
        }
    }
}
