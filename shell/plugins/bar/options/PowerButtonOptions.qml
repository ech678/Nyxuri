import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    property var page: null

    readonly property var styles: [
        {
            value: "icon",
            label: I18n.tr("Circular icon (Noctalia)")
        },
        {
            value: "cookie",
            label: I18n.tr("Cookie badge (end4)")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Power")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Appearance style")
            model: root.styles
            currentValue: String(root.page.value("style") || "icon")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("style")
            onSelected: value => root.page.set("style", String(value))
            onResetRequested: root.page.reset("style")
        }

        PreferenceInput {
            label: I18n.tr("Icon name")
            placeholderText: "power_settings_new"
            value: root.page.value("iconName") ?? ""
            emptyIsValid: true
            modified: root.page.isModified("iconName")
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
            onResetRequested: root.page.reset("iconName")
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
