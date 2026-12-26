import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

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
            modified: root.page.isModified("iconName")
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
            onResetRequested: root.page.reset("iconName")
        }

        PreferenceToggle {
            text: I18n.tr("Use primary accent color")
            checked: root.page.value("usePrimaryColor") === true
            modified: root.page.isModified("usePrimaryColor")
            onToggled: checked => root.page.set("usePrimaryColor", checked)
            onResetRequested: root.page.reset("usePrimaryColor")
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
