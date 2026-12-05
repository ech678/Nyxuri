import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Launcher button entry options (D4b): "default" keeps the launcher
// toggle (the button's identity).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Launcher")
    }

    PreferenceInput {
        first: true
        label: I18n.tr("Icon name")
        placeholderText: "search"
        value: root.page.value("iconName") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("iconName", String(value || "").trim() || undefined)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Use primary accent color")
        checked: root.page.value("usePrimaryColor")
        onToggled: checked => root.page.set("usePrimaryColor", checked || undefined)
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
