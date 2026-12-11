import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Shared per-instance options for standalone atomic pill widgets (volume,
// brightness, microphone, network, bluetooth, keyboardLayout,
// notificationHistory, darkMode, keepAwake, nightLight, powerProfile,
// settingsButton, cpuUsage, memoryUsage, cpuTemp, diskUsage, swapUsage,
// screenSnip, colorPicker).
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

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Widget display")
    }

    PreferenceSelect {
        first: true
        label: I18n.tr("Display mode")
        model: root.displayModes
        currentValue: root.page.value("displayMode")
        inputRegionService: PopupInputRegionService
        onSelected: value => root.page.set("displayMode", String(value))
    }

    PreferenceToggle {
        visible: root.page && root.page.widgetId === "networkSpeed"
        text: I18n.tr("Show direction icons")
        checked: root.page.value("showIcon") !== false
        onToggled: checked => root.page.set("showIcon", checked)
    }

    PreferenceInput {
        last: true
        label: I18n.tr("Icon override")
        placeholderText: I18n.tr("Automatic")
        value: root.page.value("iconName") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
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
