import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui.m3 as M3

// Lightweight M3 Expressive section header for sidebar segmented lists.
// Replaces heavy nested SettingsSection cards with clean typographic hierarchy.
RowLayout {
    id: root

    property string text: ""
    property string supportingText: ""
    property bool first: false

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : M3Tokens.spacing.medium
    Layout.bottomMargin: M3Tokens.spacing.extraSmall
    Layout.leftMargin: M3Tokens.padding.extraSmall
    Layout.rightMargin: M3Tokens.padding.extraSmall
    spacing: M3Tokens.spacing.small

    M3.Label {
        Layout.fillWidth: true
        role: "labelLarge"
        emphasized: true
        text: root.text
        color: M3Tokens.color.m3primary
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    M3.Label {
        visible: root.supportingText.length > 0
        role: "labelSmall"
        fontKind: "numeric"
        text: root.supportingText
        color: M3Tokens.color.m3onSurfaceVariant
        maximumLineCount: 1
    }
}
