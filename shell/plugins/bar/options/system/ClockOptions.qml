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

    readonly property var clockStyles: [
        {
            value: "plain",
            label: I18n.tr("Plain (single or multiline)")
        },
        {
            value: "accentPill",
            label: I18n.tr("Accent time pill (end4)")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Clock")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Clock style")
            model: root.clockStyles
            currentValue: String(root.page.value("style") || "plain")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("style")
            onSelected: value => root.page.set("style", String(value))
            onResetRequested: root.page.reset("style")
        }

        PreferenceInput {
            label: I18n.tr("Custom format")
            subtext: I18n.tr("Overrides date/time toggles (e.g. MM/dd/yy HH:mm or HH:mm\\ndd/MM)")
            value: String(root.page.value("format") ?? "")
            placeholderText: "MM/dd/yy HH:mm"
            modified: root.page.isModified("format")
            onEditingFinished: text => root.page.set("format", String(text ?? "").trim())
            onResetRequested: root.page.reset("format")
        }

        PreferenceToggle {
            text: I18n.tr("Show time")
            visible: String(root.page.value("format") || "") === ""
            checked: root.page.value("showTime") !== false
            modified: root.page.isModified("showTime")
            onToggled: checked => root.page.set("showTime", checked)
            onResetRequested: root.page.reset("showTime")
        }

        PreferenceInput {
            label: I18n.tr("Time format")
            subtext: I18n.tr("Qt format string (empty follows system clock format)")
            visible: String(root.page.value("format") || "") === "" && root.page.value("showTime") !== false
            value: String(root.page.value("timeFormat") ?? "")
            placeholderText: "HH:mm"
            modified: root.page.isModified("timeFormat")
            onEditingFinished: text => root.page.set("timeFormat", String(text ?? "").trim())
            onResetRequested: root.page.reset("timeFormat")
        }

        PreferenceToggle {
            text: I18n.tr("Show date")
            visible: String(root.page.value("format") || "") === ""
            checked: root.page.value("showDate") !== false
            modified: root.page.isModified("showDate")
            onToggled: checked => root.page.set("showDate", checked)
            onResetRequested: root.page.reset("showDate")
        }

        PreferenceInput {
            label: I18n.tr("Date format")
            subtext: I18n.tr("Qt date pattern (empty uses dddd, dd/MM)")
            visible: String(root.page.value("format") || "") === "" && root.page.value("showDate") !== false
            value: String(root.page.value("dateFormat") ?? "")
            placeholderText: "dddd, dd/MM"
            modified: root.page.isModified("dateFormat")
            onEditingFinished: text => root.page.set("dateFormat", String(text ?? "").trim())
            onResetRequested: root.page.reset("dateFormat")
        }

        PreferenceInput {
            label: I18n.tr("Custom font family")
            subtext: I18n.tr("Empty inherits shell UI font")
            value: String(root.page.value("customFont") ?? "")
            placeholderText: M3Tokens.font.ui
            modified: root.page.isModified("customFont")
            onEditingFinished: text => root.page.set("customFont", String(text ?? "").trim())
            onResetRequested: root.page.reset("customFont")
        }

        PreferenceToggle {
            text: I18n.tr("Use primary color")
            checked: root.page.value("usePrimaryColor") === true
            modified: root.page.isModified("usePrimaryColor")
            onToggled: checked => root.page.set("usePrimaryColor", checked)
            onResetRequested: root.page.reset("usePrimaryColor")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Actions")
    }

    WidgetClickRows {
        Layout.fillWidth: true
        page: root.page
        includeDefault: false
    }
}
