import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Taskbar entry options (D4i).
ColumnLayout {
    id: root

    property var page: null

    readonly property var hideModes: [
        {
            value: "hideEmpty",
            label: I18n.tr("Hide when empty")
        },
        {
            value: "alwaysShow",
            label: I18n.tr("Always show")
        }
    ]

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Taskbar")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Only current screen")
        checked: root.page.value("onlySameOutput")
        onToggled: checked => root.page.set("onlySameOutput", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Only active workspace")
        checked: root.page.value("onlyActiveWorkspace")
        onToggled: checked => root.page.set("onlyActiveWorkspace", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show window titles")
        checked: root.page.value("showTitle")
        onToggled: checked => root.page.set("showTitle", checked || undefined)
    }

    PreferenceSlider {
        visible: root.page.value("showTitle")
        label: I18n.tr("Maximum item width")
        value: root.page.value("maxWidth")
        valueLabel: Math.round(root.page.value("maxWidth")) + " px"
        from: 80
        to: 260
        stepSize: 10
        onMoved: value => root.page.set("maxWidth", Math.round(value) === 140 ? undefined : Math.round(value))
    }

    PreferenceSelect {
        last: true
        label: I18n.tr("Visibility")
        model: root.hideModes
        currentValue: root.page.value("hideMode")
        inputRegionService: PopupInputRegionService
        onSelected: value => root.page.set("hideMode", String(value) === "hideEmpty" ? undefined : String(value))
    }
}
