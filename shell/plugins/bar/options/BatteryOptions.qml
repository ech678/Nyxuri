import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Battery entry options (D4b, dux BatteryOptions trimmed to the axes this
// widget paints): the percent readout, the wattage line and click actions.
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    readonly property var displayModes: [
        {
            value: "inline",
            label: I18n.tr("Progress pill (default)")
        },
        {
            value: "hoverPill",
            label: I18n.tr("Hover expand pill")
        },
        {
            value: "iconOnly",
            label: I18n.tr("Icon only")
        }
    ]

    PreferenceHeader {
        first: true
        text: I18n.tr("Battery")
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
        text: I18n.tr("Show percentage")
        checked: root.page.value("showPercent")
        onToggled: checked => root.page.set("showPercent", checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show power draw")
        subtext: I18n.tr("Wattage while plugged in")
        checked: root.page.value("showPower")
        onToggled: checked => root.page.set("showPower", checked)
    }

    PreferenceSlider {
        label: I18n.tr("Low battery threshold")
        value: root.page.value("warningThreshold")
        valueLabel: Math.round(root.page.value("warningThreshold")) + "%"
        from: 5
        to: 50
        stepSize: 5
        onMoved: value => root.page.set("warningThreshold", Math.round(value))
    }

    PreferenceToggle {
        text: I18n.tr("Hide when no battery")
        checked: root.page.value("hideIfNotDetected")
        onToggled: checked => root.page.set("hideIfNotDetected", checked)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Hide when full / idle")
        checked: root.page.value("hideIfIdle")
        onToggled: checked => root.page.set("hideIfIdle", checked)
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
