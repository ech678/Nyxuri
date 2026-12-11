import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Launcher")
    }

    PreferenceGroup {
        PreferenceInput {
            label: I18n.tr("Icon name")
            placeholderText: "search"
            value: root.page.value("iconName") ?? ""
            emptyIsValid: true
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
        }

        PreferenceToggle {
            text: I18n.tr("Use primary accent color")
            checked: root.page.value("usePrimaryColor") === true
            onToggled: checked => root.page.set("usePrimaryColor", checked)
        }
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
