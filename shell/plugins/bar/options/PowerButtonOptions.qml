import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    readonly property var styles: [
        { value: "icon", label: I18n.tr("Circular icon (Noctalia)") },
        { value: "cookie", label: I18n.tr("Cookie badge (end4)") }
    ]

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Power")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Appearance style")
            model: root.styles
            currentValue: String(root.page.value("style") || "icon")
            onSelected: value => root.page.set("style", String(value))
        }

        PreferenceInput {
            label: I18n.tr("Icon name")
            placeholderText: "power_settings_new"
            value: root.page.value("iconName") ?? ""
            emptyIsValid: true
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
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
