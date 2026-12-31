import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    property var page: null

    readonly property var badgeStyles: [
        {
            value: "dot",
            label: I18n.tr("Unread dot badge")
        },
        {
            value: "count",
            label: I18n.tr("Unread count pill")
        },
        {
            value: "none",
            label: I18n.tr("None (icon only)")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Notifications")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Unread indicator")
            model: root.badgeStyles
            currentValue: String(root.page.value("badgeStyle") || "dot")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("badgeStyle")
            onSelected: value => root.page.set("badgeStyle", String(value))
            onResetRequested: root.page.reset("badgeStyle")
        }

        PreferenceToggle {
            text: I18n.tr("Hide when empty")
            checked: root.page.value("hideWhenEmpty") === true
            modified: root.page.isModified("hideWhenEmpty")
            onToggled: checked => root.page.set("hideWhenEmpty", checked)
            onResetRequested: root.page.reset("hideWhenEmpty")
        }

        PreferenceInput {
            label: I18n.tr("Icon override")
            placeholderText: I18n.tr("Automatic")
            value: root.page.value("iconName") ?? ""
            emptyIsValid: true
            modified: root.page.isModified("iconName")
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
            onResetRequested: root.page.reset("iconName")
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
