import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Weather entry options (D4b): "default" keeps the built-in behavior
// (popup on clickForDetails, right-press refresh).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Weather")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Show temperature")
        checked: root.page.value("showTemp")
        onToggled: checked => root.page.set("showTemp", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show weather icon")
        checked: root.page.value("showConditionIcon")
        onToggled: checked => root.page.set("showConditionIcon", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Compact mode")
        checked: root.page.value("compactMode")
        onToggled: checked => root.page.set("compactMode", checked || undefined)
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
