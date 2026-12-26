pragma ComponentBehavior: Bound

import QtQuick
import qs.commons.i18n
import qs.ui.m3 as M3

// Thin compatibility wrapper over canonical M3.TextField (outlined variant)
// for network/location settings forms. Zero legacy dependencies.
Item {
    id: root

    property alias text: field.text
    property alias labelText: field.label
    property alias placeholderText: field.placeholderText
    property int echoMode: TextInput.Normal
    property alias validator: field.validator
    property alias inputMethodHints: field.inputMethodHints
    property alias readOnly: field.readOnly
    property alias supportingText: field.supportingText
    property alias errorText: field.errorText
    property bool error: root.errorText.length > 0
    property bool passwordToggle: false
    property bool passwordVisible: false
    readonly property alias fieldItem: field.inputItem

    signal accepted
    signal editingFinished

    implicitWidth: field.implicitWidth
    implicitHeight: field.implicitHeight

    M3.TextField {
        id: field

        anchors.left: parent.left
        anchors.right: parent.right
        y: 0
        variant: "outlined"
        error: root.error
        echoMode: root.passwordToggle
            ? (root.passwordVisible ? TextInput.Normal : TextInput.Password)
            : root.echoMode
        trailingIcon: root.passwordToggle ? (root.passwordVisible ? "visibility_off" : "visibility") : ""
        trailingClickable: root.passwordToggle
        onTrailingClicked: root.passwordVisible = !root.passwordVisible
        onAccepted: root.accepted()
        onEditingFinished: root.editingFinished()
    }
}
