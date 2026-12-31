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

    readonly property var layoutStyles: [
        {
            value: "stacked",
            label: I18n.tr("Stacked (two lines)")
        },
        {
            value: "inline",
            label: I18n.tr("Single line")
        }
    ]

    readonly property var popupModes: [
        {
            value: "dock",
            label: I18n.tr("Sidebar media controls")
        },
        {
            value: "bar",
            label: I18n.tr("Anchored bar popup")
        }
    ]

    readonly property var scrollActions: [
        {
            value: "none",
            label: I18n.tr("Scroll the bar lane")
        },
        {
            value: "volume",
            label: I18n.tr("Step output volume")
        }
    ]

    readonly property var idleModes: [
        {
            value: "hide",
            label: I18n.tr("Hide when idle")
        },
        {
            value: "placeholder",
            label: I18n.tr("Show No media")
        },
        {
            value: "avatar",
            label: I18n.tr("Show user avatar")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Layout & popup")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Layout style")
            model: root.layoutStyles
            currentValue: String(root.page.value("layoutStyle") || "stacked")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("layoutStyle")
            onSelected: value => root.page.set("layoutStyle", String(value))
            onResetRequested: root.page.reset("layoutStyle")
        }

        PreferenceSelect {
            label: I18n.tr("Click popup")
            model: root.popupModes
            currentValue: String(root.page.value("popupMode") || "dock")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("popupMode")
            onSelected: value => root.page.set("popupMode", String(value))
            onResetRequested: root.page.reset("popupMode")
        }

        PreferenceSelect {
            label: I18n.tr("When idle")
            model: root.idleModes
            currentValue: String(root.page.value("idleMode") || "hide")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("idleMode")
            onSelected: value => root.page.set("idleMode", String(value))
            onResetRequested: root.page.reset("idleMode")
        }

        PreferenceToggle {
            text: I18n.tr("Always visible")
            checked: root.page.value("alwaysVisible") === true
            modified: root.page.isModified("alwaysVisible")
            onToggled: checked => root.page.set("alwaysVisible", checked)
            onResetRequested: root.page.reset("alwaysVisible")
        }

        PreferenceToggle {
            text: I18n.tr("Compact mode")
            checked: root.page.value("compactMode") === true
            modified: root.page.isModified("compactMode")
            onToggled: checked => root.page.set("compactMode", checked)
            onResetRequested: root.page.reset("compactMode")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Track info & artwork")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show album art")
            checked: root.page.value("showAlbumArt") !== false
            modified: root.page.isModified("showAlbumArt")
            onToggled: checked => root.page.set("showAlbumArt", checked)
            onResetRequested: root.page.reset("showAlbumArt")
        }

        PreferenceSlider {
            label: I18n.tr("Album art size")
            visible: root.page.value("showAlbumArt") !== false
            from: 16
            to: 32
            stepSize: 1
            value: Number(root.page.value("artSize") || 22)
            valueLabel: Math.round(Number(root.page.value("artSize") || 22)) + " px"
            modified: root.page.isModified("artSize")
            onMoved: value => root.page.set("artSize", Math.round(value))
            onResetRequested: root.page.reset("artSize")
        }

        PreferenceToggle {
            text: I18n.tr("Show progress ring")
            checked: root.page.value("showProgressRing") === true
            modified: root.page.isModified("showProgressRing")
            onToggled: checked => root.page.set("showProgressRing", checked)
            onResetRequested: root.page.reset("showProgressRing")
        }

        PreferenceToggle {
            text: I18n.tr("Show title")
            checked: root.page.value("showTitle") !== false
            modified: root.page.isModified("showTitle")
            onToggled: checked => root.page.set("showTitle", checked)
            onResetRequested: root.page.reset("showTitle")
        }

        PreferenceToggle {
            text: I18n.tr("Show artist")
            checked: root.page.value("showArtist") !== false
            modified: root.page.isModified("showArtist")
            onToggled: checked => root.page.set("showArtist", checked)
            onResetRequested: root.page.reset("showArtist")
        }

        PreferenceToggle {
            text: I18n.tr("Artist before title")
            visible: root.page.value("showArtist") !== false && root.page.value("showTitle") !== false
            checked: root.page.value("artistFirst") === true
            modified: root.page.isModified("artistFirst")
            onToggled: checked => root.page.set("artistFirst", checked)
            onResetRequested: root.page.reset("artistFirst")
        }

        PreferenceToggle {
            text: I18n.tr("Show playback controls")
            checked: root.page.value("showControls") !== false
            modified: root.page.isModified("showControls")
            onToggled: checked => root.page.set("showControls", checked)
            onResetRequested: root.page.reset("showControls")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Sizing & scroll")
    }

    PreferenceGroup {
        PreferenceSlider {
            label: I18n.tr("Minimum width")
            from: 60
            to: 260
            stepSize: 10
            value: Number(root.page.value("minWidth"))
            valueLabel: Math.round(Number(root.page.value("minWidth"))) + " px"
            modified: root.page.isModified("minWidth")
            onMoved: value => root.page.set("minWidth", Math.round(value))
            onResetRequested: root.page.reset("minWidth")
        }

        PreferenceSlider {
            label: I18n.tr("Maximum width")
            from: 140
            to: 480
            stepSize: 10
            value: Number(root.page.value("maxWidth"))
            valueLabel: Math.round(Number(root.page.value("maxWidth"))) + " px"
            modified: root.page.isModified("maxWidth")
            onMoved: value => root.page.set("maxWidth", Math.round(value))
            onResetRequested: root.page.reset("maxWidth")
        }

        PreferenceSelect {
            label: I18n.tr("Scroll wheel")
            model: root.scrollActions
            currentValue: root.page.value("scrollAction")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("scrollAction")
            onSelected: value => root.page.set("scrollAction", String(value))
            onResetRequested: root.page.reset("scrollAction")
        }
    }

    BarMediaFilterSection {
        Layout.fillWidth: true
    }
}
