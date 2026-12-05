import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Clock entry options (D4b): date line, the per-instance long-date
// pattern (the old [time].dateFormat key) and the click actions.
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Clock")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Show time")
        checked: root.page.value("showTime")
        onToggled: checked => root.page.set("showTime", checked === true ? undefined : checked)
    }

    PreferenceInput {
        label: I18n.tr("Time format")
        subtext: I18n.tr("Qt time pattern, e.g. hh:mm or hh:mm AP")
        placeholderText: "hh:mm"
        value: root.page.value("timeFormat") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("timeFormat", String(value || "").trim() || undefined)
    }

    PreferenceToggle {
        text: I18n.tr("Show date")
        checked: root.page.value("showDate")
        onToggled: checked => root.page.set("showDate", checked || undefined)
    }

    PreferenceInput {
        label: I18n.tr("Date format")
        subtext: I18n.tr("Qt date pattern, e.g. ddd, dd/MM")
        placeholderText: "dddd, dd/MM"
        value: root.page.value("dateFormat") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("dateFormat", String(value || "").trim() || undefined)
    }

    PreferenceInput {
        label: I18n.tr("Custom font")
        placeholderText: I18n.tr("Theme default")
        value: root.page.value("customFont") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("customFont", String(value || "").trim() || undefined)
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
        includeDefault: false
    }
}
