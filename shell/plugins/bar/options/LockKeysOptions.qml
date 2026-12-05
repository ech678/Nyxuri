import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// LockKeys entry options (D4i).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Lock Keys")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Show Caps Lock")
        checked: root.page.value("showCapsLock")
        onToggled: checked => root.page.set("showCapsLock", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show Num Lock")
        checked: root.page.value("showNumLock")
        onToggled: checked => root.page.set("showNumLock", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Hide when inactive")
        checked: root.page.value("hideWhenInactive")
        onToggled: checked => root.page.set("hideWhenInactive", checked || undefined)
    }
}
