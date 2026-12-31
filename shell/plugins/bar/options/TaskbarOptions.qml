import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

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

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Taskbar")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Only current screen")
            checked: root.page.value("onlySameOutput")
            modified: root.page.isModified("onlySameOutput")
            onToggled: checked => root.page.set("onlySameOutput", checked)
            onResetRequested: root.page.reset("onlySameOutput")
        }

        PreferenceToggle {
            text: I18n.tr("Only active workspace")
            checked: root.page.value("onlyActiveWorkspace")
            modified: root.page.isModified("onlyActiveWorkspace")
            onToggled: checked => root.page.set("onlyActiveWorkspace", checked)
            onResetRequested: root.page.reset("onlyActiveWorkspace")
        }

        PreferenceToggle {
            text: I18n.tr("Show window titles")
            checked: root.page.value("showTitle")
            modified: root.page.isModified("showTitle")
            onToggled: checked => root.page.set("showTitle", checked)
            onResetRequested: root.page.reset("showTitle")
        }

        PreferenceSlider {
            visible: root.page.value("showTitle")
            label: I18n.tr("Maximum item width")
            value: root.page.value("maxWidth")
            valueLabel: Math.round(root.page.value("maxWidth")) + " px"
            from: 80
            to: 260
            stepSize: 10
            modified: root.page.isModified("maxWidth")
            onMoved: value => root.page.set("maxWidth", Math.round(value))
            onResetRequested: root.page.reset("maxWidth")
        }

        PreferenceSelect {
            label: I18n.tr("Visibility")
            model: root.hideModes
            currentValue: root.page.value("hideMode")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("hideMode")
            onSelected: value => root.page.set("hideMode", String(value))
            onResetRequested: root.page.reset("hideMode")
        }
    }
}
