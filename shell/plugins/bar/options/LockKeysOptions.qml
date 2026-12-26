import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// LockKeys entry options (D4i).
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Lock Keys")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show Caps Lock")
            checked: root.page.value("showCapsLock")
            modified: root.page.isModified("showCapsLock")
            onToggled: checked => root.page.set("showCapsLock", checked)
            onResetRequested: root.page.reset("showCapsLock")
        }

        PreferenceToggle {
            text: I18n.tr("Show Num Lock")
            checked: root.page.value("showNumLock")
            modified: root.page.isModified("showNumLock")
            onToggled: checked => root.page.set("showNumLock", checked)
            onResetRequested: root.page.reset("showNumLock")
        }

        PreferenceToggle {
            text: I18n.tr("Hide when inactive")
            checked: root.page.value("hideWhenInactive")
            modified: root.page.isModified("hideWhenInactive")
            onToggled: checked => root.page.set("hideWhenInactive", checked)
            onResetRequested: root.page.reset("hideWhenInactive")
        }
    }
}
