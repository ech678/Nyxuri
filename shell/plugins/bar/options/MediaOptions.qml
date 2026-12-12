import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    readonly property var layoutStyles: [
        { value: "stacked", label: I18n.tr("Stacked (two lines)") },
        { value: "inline", label: I18n.tr("Single line") }
    ]

    readonly property var scrollActions: [
        { value: "none", label: I18n.tr("Scroll the bar lane") },
        { value: "volume", label: I18n.tr("Step output volume") }
    ]

    readonly property var idleModes: [
        { value: "hide", label: I18n.tr("Hide when idle") },
        { value: "placeholder", label: I18n.tr("Show No media") },
        { value: "avatar", label: I18n.tr("Show user avatar") }
    ]

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Media")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Layout style")
            model: root.layoutStyles
            currentValue: String(root.page.value("layoutStyle") || "stacked")
            onSelected: value => root.page.set("layoutStyle", String(value))
        }

        PreferenceSelect {
            label: I18n.tr("When idle")
            model: root.idleModes
            currentValue: String(root.page.value("idleMode") || "hide")
            onSelected: value => root.page.set("idleMode", String(value))
        }

        PreferenceToggle {
            text: I18n.tr("Always visible")
            checked: root.page.value("alwaysVisible") === true
            onToggled: checked => root.page.set("alwaysVisible", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show album art")
            checked: root.page.value("showAlbumArt") !== false
            onToggled: checked => root.page.set("showAlbumArt", checked)
        }

        PreferenceSlider {
            label: I18n.tr("Album art size")
            visible: root.page.value("showAlbumArt") !== false
            from: 16
            to: 32
            stepSize: 1
            value: Number(root.page.value("artSize") || 22)
            valueLabel: Math.round(Number(root.page.value("artSize") || 22)) + " px"
            onCommitted: value => root.page.set("artSize", Math.round(value))
        }

        PreferenceToggle {
            text: I18n.tr("Show progress ring")
            checked: root.page.value("showProgressRing") === true
            onToggled: checked => root.page.set("showProgressRing", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show title")
            checked: root.page.value("showTitle") !== false
            onToggled: checked => root.page.set("showTitle", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show artist")
            checked: root.page.value("showArtist") !== false
            onToggled: checked => root.page.set("showArtist", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Artist before title")
            visible: root.page.value("showArtist") !== false && root.page.value("showTitle") !== false
            checked: root.page.value("artistFirst") === true
            onToggled: checked => root.page.set("artistFirst", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show playback controls")
            checked: root.page.value("showControls") !== false
            onToggled: checked => root.page.set("showControls", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Compact mode")
            checked: root.page.value("compactMode") === true
            onToggled: checked => root.page.set("compactMode", checked)
        }

        PreferenceSlider {
            label: I18n.tr("Minimum width")
            from: 60
            to: 260
            stepSize: 10
            value: Number(root.page.value("minWidth"))
            valueLabel: Math.round(Number(root.page.value("minWidth"))) + " px"
            onCommitted: value => root.page.set("minWidth", Math.round(value))
        }

        PreferenceSlider {
            label: I18n.tr("Maximum width")
            from: 140
            to: 480
            stepSize: 10
            value: Number(root.page.value("maxWidth"))
            valueLabel: Math.round(Number(root.page.value("maxWidth"))) + " px"
            onCommitted: value => root.page.set("maxWidth", Math.round(value))
        }

        PreferenceSelect {
            label: I18n.tr("Scroll wheel")
            model: root.scrollActions
            currentValue: root.page.value("scrollAction")
            onSelected: value => root.page.set("scrollAction", String(value))
        }
    }

    BarMediaFilterSection {
        Layout.fillWidth: true
    }
}
