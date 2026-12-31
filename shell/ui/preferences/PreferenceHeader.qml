import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Section label above a connected card group (Caelestia Nexus SectionHeader on
// M3Tokens). Calm secondary color & labelMedium type keep focus on cards;
// optional reset button is lazy-loaded only when showReset is true.
RowLayout {
    id: root

    property bool first: false
    property alias text: label.text
    property bool showReset: false
    property string resetText: ""
    default property alias actions: actionsRow.data

    signal resetRequested

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : M3Tokens.padding.medium - ((parent as ColumnLayout)?.spacing ?? 0)
    Layout.bottomMargin: M3Tokens.padding.extraSmall
    Layout.leftMargin: M3Tokens.padding.extraSmall
    Layout.rightMargin: M3Tokens.padding.extraSmall
    spacing: M3Tokens.padding.extraSmall

    StyledText {
        id: label

        Layout.fillWidth: true
        color: M3Tokens.color.m3onSurfaceVariant
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelMedium.size)
        font.weight: M3Tokens.type.baseline.labelMedium.weight
        elide: Text.ElideRight
    }

    RowLayout {
        id: actionsRow

        spacing: M3Tokens.padding.extraSmall
    }

    Loader {
        active: root.showReset
        visible: active
        Layout.alignment: Qt.AlignVCenter
        sourceComponent: M3.IconButton {
            id: resetBtn

            size: "xs"
            variant: "standard"
            icon: "restart_alt"
            accessibleName: root.resetText.length > 0 ? root.resetText : I18n.tr("Reset")
            onClicked: root.resetRequested()

            PopupToolTip {
                extraVisibleCondition: resetBtn.hovered
                text: resetBtn.accessibleName
            }
        }
    }
}
