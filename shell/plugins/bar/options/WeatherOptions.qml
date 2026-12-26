import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Weather entry options (D4b): "default" keeps the built-in behavior.
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Weather")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show temperature")
            checked: root.page.value("showTemp")
            modified: root.page.isModified("showTemp")
            onToggled: checked => root.page.set("showTemp", checked)
            onResetRequested: root.page.reset("showTemp")
        }

        PreferenceToggle {
            text: I18n.tr("Show weather icon")
            checked: root.page.value("showConditionIcon")
            modified: root.page.isModified("showConditionIcon")
            onToggled: checked => root.page.set("showConditionIcon", checked)
            onResetRequested: root.page.reset("showConditionIcon")
        }

        PreferenceToggle {
            text: I18n.tr("Compact mode")
            checked: root.page.value("compactMode")
            modified: root.page.isModified("compactMode")
            onToggled: checked => root.page.set("compactMode", checked)
            onResetRequested: root.page.reset("compactMode")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Actions")
    }

    WidgetClickRows {
        Layout.fillWidth: true
        page: root.page
        includeDefault: true
    }
}
