import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    property var page: null

    readonly property var drawerModes: [
        {
            value: "auto",
            label: I18n.tr("Pinned inline + overflow drawer")
        },
        {
            value: "drawer",
            label: I18n.tr("Single drawer button (all in popup)")
        },
        {
            value: "inline",
            label: I18n.tr("All icons inline")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Tray")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Display mode")
            model: root.drawerModes
            currentValue: String(root.page.value("drawerMode") || "auto")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("drawerMode")
            onSelected: value => root.page.set("drawerMode", String(value))
            onResetRequested: root.page.reset("drawerMode")
        }

        PreferenceToggle {
            id: trayTintToggle

            text: I18n.tr("Tint icons")
            checked: root.page.value("tintIcons") !== false
            modified: root.page.isModified("tintIcons")
            onToggled: checked => root.page.set("tintIcons", checked)
            onResetRequested: root.page.reset("tintIcons")

            SettingsSearchAnchor {
                target: trayTintToggle
                anchorId: "bar.modules.tray"
            }
        }

        PreferenceToggle {
            text: I18n.tr("Hide passive items")
            checked: root.page.value("hidePassive") !== false
            modified: root.page.isModified("hidePassive")
            onToggled: checked => root.page.set("hidePassive", checked)
            onResetRequested: root.page.reset("hidePassive")
        }

        PreferenceToggle {
            text: I18n.tr("Show item id in tooltip")
            checked: root.page.value("showItemId") === true
            modified: root.page.isModified("showItemId")
            onToggled: checked => root.page.set("showItemId", checked)
            onResetRequested: root.page.reset("showItemId")
        }

        PreferenceSlider {
            label: I18n.tr("Icon scale")
            value: Number(root.page.value("iconSizeScale") ?? 1.0)
            valueLabel: Math.round(Number(root.page.value("iconSizeScale") ?? 1.0) * 100) + "%"
            from: 0.6
            to: 1.4
            stepSize: 0.05
            modified: root.page.isModified("iconSizeScale")
            onMoved: value => root.page.set("iconSizeScale", Math.round(value * 20) / 20)
            onResetRequested: root.page.reset("iconSizeScale")
        }

        PreferenceInput {
            label: I18n.tr("Drawer icon override")
            placeholderText: I18n.tr("Automatic")
            value: String(root.page.value("iconName") ?? "")
            emptyIsValid: true
            modified: root.page.isModified("iconName")
            onEditingFinished: value => root.page.set("iconName", String(value || "").trim())
            onResetRequested: root.page.reset("iconName")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Pinning")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Pin new items by default")
            checked: PersonalizationConfig.barTrayInvertPinnedItems
            onToggled: checked => PersonalizationConfig.setValue("barTrayInvertPinnedItems", checked)
        }

        PreferenceAction {
            icon: "restart_alt"
            text: I18n.tr("Reset pin list")
            subtext: I18n.tr("Every item returns to the bar")
            onClicked: PersonalizationConfig.setBarTrayPinnedItems([])
        }
    }
}
