import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences
import ".."

// Battery entry options (D4b): display mode, percent/wattage readout, thresholds, and click actions.
ColumnLayout {
    id: root

    property var page: null

    spacing: M3Tokens.dp(2)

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
            text: I18n.tr("Show percentage")
            checked: root.page.value("showPercent")
            modified: root.page.isModified("showPercent")
            onToggled: checked => root.page.set("showPercent", checked)
            onResetRequested: root.page.reset("showPercent")
        }

        PreferenceToggle {
            text: I18n.tr("Show power draw")
            subtext: I18n.tr("Wattage while plugged in")
            checked: root.page.value("showPower")
            modified: root.page.isModified("showPower")
            onToggled: checked => root.page.set("showPower", checked)
            onResetRequested: root.page.reset("showPower")
        }

        PreferenceSlider {
            label: I18n.tr("Low battery threshold")
            value: root.page.value("warningThreshold")
            valueLabel: Math.round(root.page.value("warningThreshold")) + "%"
            from: 5
            to: 50
            stepSize: 5
            modified: root.page.isModified("warningThreshold")
            onMoved: value => root.page.set("warningThreshold", Math.round(value))
            onResetRequested: root.page.reset("warningThreshold")
        }

        PreferenceToggle {
            text: I18n.tr("Hide when no battery")
            checked: root.page.value("hideIfNotDetected")
            modified: root.page.isModified("hideIfNotDetected")
            onToggled: checked => root.page.set("hideIfNotDetected", checked)
            onResetRequested: root.page.reset("hideIfNotDetected")
        }

        PreferenceToggle {
            text: I18n.tr("Hide when full / idle")
            checked: root.page.value("hideIfIdle")
            modified: root.page.isModified("hideIfIdle")
            onToggled: checked => root.page.set("hideIfIdle", checked)
            onResetRequested: root.page.reset("hideIfIdle")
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
