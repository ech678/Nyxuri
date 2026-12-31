import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences
import ".."

ColumnLayout {
    id: root

    property var page: null

    readonly property var visualizationModes: [
        {
            value: "value",
            label: I18n.tr("Value readout")
        },
        {
            value: "ring",
            label: I18n.tr("Circular gauge ring")
        },
        {
            value: "iconOnly",
            label: I18n.tr("Icon only")
        }
    ]

    readonly property var memoryFormats: [
        {
            value: "percent",
            label: I18n.tr("Percentage (0%)")
        },
        {
            value: "used",
            label: I18n.tr("Used GiB (7.5 GiB)")
        },
        {
            value: "usedAndTotal",
            label: I18n.tr("Used / Total (7.5 / 32 GiB)")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Metric readout")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Visualization")
            model: root.visualizationModes
            currentValue: String(root.page.value("visualization") || "value")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("visualization")
            onSelected: value => root.page.set("visualization", String(value))
            onResetRequested: root.page.reset("visualization")
        }

        PreferenceSelect {
            label: I18n.tr("Format")
            visible: root.page && root.page.widgetId === "memoryUsage" && String(root.page.value("visualization") || "value") === "value"
            model: root.memoryFormats
            currentValue: String(root.page.value("displayFormat") || "percent")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("displayFormat")
            onSelected: value => root.page.set("displayFormat", String(value))
            onResetRequested: root.page.reset("displayFormat")
        }

        PreferenceToggle {
            text: I18n.tr("Show icon")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("showIcon") !== false
            modified: root.page.isModified("showIcon")
            onToggled: checked => root.page.set("showIcon", checked)
            onResetRequested: root.page.reset("showIcon")
        }

        PreferenceToggle {
            text: I18n.tr("Show unit")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("showUnit") !== false
            modified: root.page.isModified("showUnit")
            onToggled: checked => root.page.set("showUnit", checked)
            onResetRequested: root.page.reset("showUnit")
        }

        PreferenceToggle {
            text: I18n.tr("Monospace font")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("useMonospaceFont") !== false
            modified: root.page.isModified("useMonospaceFont")
            onToggled: checked => root.page.set("useMonospaceFont", checked)
            onResetRequested: root.page.reset("useMonospaceFont")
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
