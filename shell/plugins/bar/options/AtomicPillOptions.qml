import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Shared per-instance options for standalone atomic pill widgets.
ColumnLayout {
    id: root

    property var page: null

    readonly property var displayModes: [
        {
            value: "onhover",
            label: I18n.tr("Expand on hover")
        },
        {
            value: "always",
            label: I18n.tr("Always expanded")
        },
        {
            value: "alwaysHide",
            label: I18n.tr("Icon only")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Widget display")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Display mode")
            model: root.displayModes
            currentValue: root.page.value("displayMode")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("displayMode")
            onSelected: value => root.page.set("displayMode", String(value))
            onResetRequested: root.page.reset("displayMode")
        }

        PreferenceToggle {
            visible: root.page && root.page.widgetId === "networkSpeed"
            text: I18n.tr("Show direction icons")
            checked: root.page.value("showIcon") !== false
            modified: root.page.isModified("showIcon")
            onToggled: checked => root.page.set("showIcon", checked)
            onResetRequested: root.page.reset("showIcon")
        }

        PreferenceInput {
            label: I18n.tr("Icon override")
            placeholderText: I18n.tr("Automatic")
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
