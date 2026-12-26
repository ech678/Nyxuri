import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Active window entry options (D4b): the end4 280px title clamp and click actions.
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Active Window")
    }

    PreferenceGroup {
        PreferenceSlider {
            label: I18n.tr("Maximum width")
            value: root.page.value("maxWidth")
            valueLabel: Math.round(root.page.value("maxWidth")) + " px"
            from: 120
            to: 600
            stepSize: 4
            modified: root.page.isModified("maxWidth")
            onMoved: value => root.page.set("maxWidth", Math.round(value))
            onResetRequested: root.page.reset("maxWidth")
        }

        PreferenceToggle {
            text: I18n.tr("Show app icon")
            checked: root.page.value("showIcon")
            modified: root.page.isModified("showIcon")
            onToggled: checked => root.page.set("showIcon", checked)
            onResetRequested: root.page.reset("showIcon")
        }

        PreferenceToggle {
            visible: root.page.value("showIcon")
            text: I18n.tr("Colorize app icon")
            checked: root.page.value("colorizeIcons")
            modified: root.page.isModified("colorizeIcons")
            onToggled: checked => root.page.set("colorizeIcons", checked)
            onResetRequested: root.page.reset("colorizeIcons")
        }

        PreferenceToggle {
            text: I18n.tr("Compact single-line")
            checked: root.page.value("compactMode")
            modified: root.page.isModified("compactMode")
            onToggled: checked => root.page.set("compactMode", checked)
            onResetRequested: root.page.reset("compactMode")
        }

        PreferenceToggle {
            text: I18n.tr("Fixed maximum width")
            checked: root.page.value("useFixedWidth")
            modified: root.page.isModified("useFixedWidth")
            onToggled: checked => root.page.set("useFixedWidth", checked)
            onResetRequested: root.page.reset("useFixedWidth")
        }

        PreferenceToggle {
            text: I18n.tr("Hide when no window focused")
            checked: root.page.value("hideWhenEmpty")
            modified: root.page.isModified("hideWhenEmpty")
            onToggled: checked => root.page.set("hideWhenEmpty", checked)
            onResetRequested: root.page.reset("hideWhenEmpty")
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
