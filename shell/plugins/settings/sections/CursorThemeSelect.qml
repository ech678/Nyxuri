import QtQuick
import qs.commons.i18n
import qs.ui
import qs.ui.preferences

PreferenceSelect {
    id: root

    property var cursorThemes: []
    property string currentCursorTheme: ""

    label: I18n.tr("Cursor theme")
    model: root.cursorThemes
    currentValue: root.currentCursorTheme
    fallbackText: I18n.tr("Choose cursor theme")
    onSelected: value => root.accepted(value)

    signal accepted(string value)
}
