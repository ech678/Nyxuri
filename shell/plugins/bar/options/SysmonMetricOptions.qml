import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    readonly property var visualizationModes: [
        { value: "value", label: I18n.tr("Value readout") },
        { value: "ring", label: I18n.tr("Circular gauge ring") },
        { value: "iconOnly", label: I18n.tr("Icon only") }
    ]

    readonly property var memoryFormats: [
        { value: "percent", label: I18n.tr("Percentage (0%)") },
        { value: "used", label: I18n.tr("Used GiB (7.5 GiB)") },
        { value: "usedAndTotal", label: I18n.tr("Used / Total (7.5 / 32 GiB)") }
    ]

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Metric readout")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Visualization")
            model: root.visualizationModes
            currentValue: String(root.page.value("visualization") || "value")
            onSelected: value => root.page.set("visualization", String(value))
        }

        PreferenceSelect {
            label: I18n.tr("Format")
            visible: root.page && root.page.widgetId === "memoryUsage" && String(root.page.value("visualization") || "value") === "value"
            model: root.memoryFormats
            currentValue: String(root.page.value("displayFormat") || "percent")
            onSelected: value => root.page.set("displayFormat", String(value))
        }

        PreferenceToggle {
            text: I18n.tr("Show icon")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("showIcon") !== false
            onToggled: checked => root.page.set("showIcon", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show unit")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("showUnit") !== false
            onToggled: checked => root.page.set("showUnit", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Monospace font")
            visible: String(root.page.value("visualization") || "value") === "value"
            checked: root.page.value("useMonospaceFont") !== false
            onToggled: checked => root.page.set("useMonospaceFont", checked)
        }

        PreferenceInput {
            label: I18n.tr("Icon override")
            placeholderText: I18n.tr("Automatic")
            value: root.page.value("iconName") ?? ""
            emptyIsValid: true
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
        }
    }

    WidgetClickRows {
        page: root.page
        actionOptions: root.page.genericClickActions
    }
}
