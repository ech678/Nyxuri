import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property bool editMode: false

    signal editToggled()
    signal settingsRequested()
    signal powerRequested()

    implicitHeight: M3Tokens.dp(40)

    RowLayout {
        anchors.fill: parent
        spacing: M3Tokens.spacing.small

        Item {
            Layout.fillWidth: true
        }

        M3.IconButton {
            id: editButton

            size: "s"
            variant: "tonal"
            toggleable: true
            autoToggle: false
            checked: root.editMode
            icon: root.editMode ? "check" : "edit"
            accessibleName: root.editMode ? I18n.tr("Done") : I18n.tr("Edit tiles")
            onClicked: root.editToggled()

            PopupToolTip {
                extraVisibleCondition: editButton.hovered
                text: editButton.accessibleName
            }
        }

        M3.IconButton {
            id: settingsButton

            size: "s"
            variant: "tonal"
            icon: "settings"
            accessibleName: I18n.tr("Settings")
            onClicked: root.settingsRequested()

            PopupToolTip {
                extraVisibleCondition: settingsButton.hovered
                text: settingsButton.accessibleName
            }
        }

        M3.IconButton {
            id: powerButton

            size: "s"
            variant: "tonal"
            tone: "error"
            icon: "power_settings_new"
            accessibleName: I18n.tr("Power")
            onClicked: root.powerRequested()

            PopupToolTip {
                extraVisibleCondition: powerButton.hovered
                text: powerButton.accessibleName
            }
        }
    }
}
