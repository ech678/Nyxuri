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
        onSelected: value => {
            const widgetDefault = String(BarWidgetDefaults.option(root.page.widgetId, null, "displayMode") || "onhover");
            root.page.set("displayMode", String(value) === widgetDefault ? undefined : String(value));
        }
    }

    PreferenceInput {
        last: true
        label: I18n.tr("Icon override")
        placeholderText: I18n.tr("Automatic")
        value: root.page.value("iconName") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("iconName", String(value || "").trim() || undefined)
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
