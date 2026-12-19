import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n

Item {
    id: root

    property var cursorThemes: []
    property string currentCursorTheme: ""
    property int fieldWidth: 240

    signal accepted(string value)

    Layout.fillWidth: true
    Layout.preferredHeight: 58

    RowLayout {
        anchors.fill: parent
        spacing: 16

        StyledText {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: I18n.tr("Cursor theme")
            color: M3Tokens.color.m3onSurface
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
            font.weight: M3Tokens.type.baseline.bodyLarge.weight
            elide: Text.ElideRight
        }

        SearchSelectMenuField {
            closeOnAccept: false
            Layout.preferredWidth: root.fieldWidth
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignVCenter
            options: root.cursorThemes
            value: root.currentCursorTheme
            placeholder: I18n.tr("Choose cursor theme")
            textRole: "label"
            valueRole: "value"
            onAccepted: value => root.accepted(value)
        }
    }
}
