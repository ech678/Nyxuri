import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Active window entry options (D4b): the end4 280px title clamp and click
// actions.
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Active Window")
    }

    PreferenceSlider {
        first: true
        label: I18n.tr("Maximum width")
        value: root.page.value("maxWidth")
        valueLabel: Math.round(root.page.value("maxWidth")) + " px"
        from: 120
        to: 600
        stepSize: 4
        onMoved: value => root.page.set("maxWidth", Math.round(value) === 280 ? undefined : Math.round(value))
    }

    PreferenceToggle {
        text: I18n.tr("Show app icon")
        checked: root.page.value("showIcon")
        onToggled: checked => root.page.set("showIcon", checked || undefined)
    }

    PreferenceToggle {
        visible: root.page.value("showIcon")
        text: I18n.tr("Colorize app icon")
        checked: root.page.value("colorizeIcons")
        onToggled: checked => root.page.set("colorizeIcons", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Compact single-line")
        checked: root.page.value("compactMode")
        onToggled: checked => root.page.set("compactMode", checked || undefined)
    }

    PreferenceToggle {
        text: I18n.tr("Fixed maximum width")
        checked: root.page.value("useFixedWidth")
        onToggled: checked => root.page.set("useFixedWidth", checked || undefined)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Hide when no window focused")
        checked: root.page.value("hideWhenEmpty")
        onToggled: checked => root.page.set("hideWhenEmpty", checked || undefined)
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
