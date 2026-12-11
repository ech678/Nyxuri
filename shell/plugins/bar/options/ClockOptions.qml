import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    readonly property var clockStyles: [
        { value: "plain", label: I18n.tr("Plain (single or multiline)") },
        { value: "accentPill", label: I18n.tr("Accent time pill (end4)") }
    ]

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Clock")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Clock style")
            model: root.clockStyles
            currentValue: String(root.page.value("style") || "plain")
            onSelected: value => root.page.set("style", String(value))
        }

        PreferenceInput {
            label: I18n.tr("Custom format")
            subtext: I18n.tr("Overrides date/time toggles (e.g. MM/dd/yy HH:mm or HH:mm\\ndd/MM)")
            value: String(root.page.value("format") ?? "")
            placeholderText: "MM/dd/yy HH:mm"
            onEditingFinished: text => root.page.set("format", String(text ?? "").trim())
        }

        PreferenceToggle {
            text: I18n.tr("Show time")
            visible: String(root.page.value("format") || "") === ""
            checked: root.page.value("showTime") !== false
            onToggled: checked => root.page.set("showTime", checked)
        }

        PreferenceInput {
            label: I18n.tr("Time format")
            subtext: I18n.tr("Qt format string (empty follows system clock format)")
            visible: String(root.page.value("format") || "") === "" && root.page.value("showTime") !== false
            value: String(root.page.value("timeFormat") ?? "")
            placeholderText: "HH:mm"
            onEditingFinished: text => root.page.set("timeFormat", String(text ?? "").trim())
        }

        PreferenceToggle {
            text: I18n.tr("Show date")
            visible: String(root.page.value("format") || "") === ""
            checked: root.page.value("showDate") !== false
            onToggled: checked => root.page.set("showDate", checked)
        }

        PreferenceInput {
            label: I18n.tr("Date format")
            subtext: I18n.tr("Qt date pattern (empty uses dddd, dd/MM)")
            visible: String(root.page.value("format") || "") === "" && root.page.value("showDate") !== false
            value: String(root.page.value("dateFormat") ?? "")
            placeholderText: "dddd, dd/MM"
            onEditingFinished: text => root.page.set("dateFormat", String(text ?? "").trim())
        }

        PreferenceInput {
            label: I18n.tr("Custom font family")
            subtext: I18n.tr("Empty inherits shell UI font")
            value: String(root.page.value("customFont") ?? "")
            placeholderText: Appearance.font.main
            onEditingFinished: text => root.page.set("customFont", String(text ?? "").trim())
        }

        PreferenceToggle {
            text: I18n.tr("Use primary color")
            checked: root.page.value("usePrimaryColor") === true
            onToggled: checked => root.page.set("usePrimaryColor", checked)
        }
    }

    WidgetClickRows {
        page: root.page
        actionOptions: root.page.genericClickActions
    }
}
