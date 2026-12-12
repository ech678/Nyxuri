import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Island entry options (D4e e5): the island's per-entry appearance
// axes (folded from [island] in v6) plus navigation shortcuts to the shared
// horizontal clock style subpage and keyboard indicators page.
// Toggle write patterns follow the sparse protocol: a value equal to the
// entry's default is never stored (setBarEntryOverride deletes it), so
// default-true keys write `checked === true ? undefined : checked` and
// default-false keys write `checked || undefined` — flipped patterns
// dead-lock the toggle on its default.
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Island")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show avatar")
            checked: root.page.value("showAvatar")
            modified: root.page.value("showAvatar") !== BarWidgetDefaults.DEFAULTS.island.showAvatar
            onToggled: checked => root.page.set("showAvatar", checked)
            onResetRequested: root.page.set("showAvatar", undefined)
        }

        PreferenceSelect {
            label: I18n.tr("Satellite")
            model: PersonalizationConfig.islandSatelliteOptions
            currentValue: root.page.value("satellite")
            inputRegionService: PopupInputRegionService
            modified: root.page.value("satellite") !== BarWidgetDefaults.DEFAULTS.island.satellite
            onSelected: value => root.page.set("satellite", String(value))
            onResetRequested: root.page.set("satellite", undefined)
        }

        PreferenceToggle {
            text: I18n.tr("Show media face")
            checked: root.page.value("showMediaFace")
            modified: root.page.value("showMediaFace") !== BarWidgetDefaults.DEFAULTS.island.showMediaFace
            onToggled: checked => root.page.set("showMediaFace", checked)
            onResetRequested: root.page.set("showMediaFace", undefined)
        }

        PreferenceToggle {
            visible: root.page.value("showMediaFace") !== false
            text: I18n.tr("Show media controls")
            checked: root.page.value("showMediaControls")
            modified: root.page.value("showMediaControls") !== BarWidgetDefaults.DEFAULTS.island.showMediaControls
            onToggled: checked => root.page.set("showMediaControls", checked)
            onResetRequested: root.page.set("showMediaControls", undefined)
        }

        PreferenceSelect {
            visible: root.page.value("showMediaFace") !== false
            label: I18n.tr("Visualizer")
            model: PersonalizationConfig.islandVisualizerStyleOptions
            currentValue: root.page.value("visualizerStyle")
            inputRegionService: PopupInputRegionService
            modified: root.page.value("visualizerStyle") !== BarWidgetDefaults.DEFAULTS.island.visualizerStyle
            onSelected: value => root.page.set("visualizerStyle", String(value))
            onResetRequested: root.page.set("visualizerStyle", undefined)
        }

        PreferenceToggle {
            text: I18n.tr("Hide date")
            checked: root.page.value("hideDate")
            modified: root.page.value("hideDate") !== BarWidgetDefaults.DEFAULTS.island.hideDate
            onToggled: checked => root.page.set("hideDate", checked)
            onResetRequested: root.page.set("hideDate", undefined)
        }
    }

    BarMediaFilterSection {
        Layout.fillWidth: true
        visible: root.page.value("showMediaFace") !== false
    }

    PreferenceHeader {
        text: I18n.tr("Lyrics")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show lyrics in island")
            checked: PersonalizationConfig.islandShowLyrics
            modified: PersonalizationConfig.islandShowLyrics
            onToggled: checked => PersonalizationConfig.setIslandShowLyrics(checked)
            onResetRequested: PersonalizationConfig.setIslandShowLyrics(false)
        }

        PreferenceToggle {
            visible: root.page.value("showMediaFace") !== false
            text: I18n.tr("Show lyric line in media face")
            checked: PersonalizationConfig.lyricMediaFaceEnabled
            modified: PersonalizationConfig.lyricMediaFaceEnabled
            onToggled: checked => PersonalizationConfig.setLyricMediaFaceEnabled(checked)
            onResetRequested: PersonalizationConfig.setLyricMediaFaceEnabled(false)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Related")
    }

    PreferenceGroup {
        PreferenceAction {
            icon: "schedule"
            text: I18n.tr("Horizontal clock style")
            subtext: I18n.tr("Font, digit positions, and colors")
            onClicked: root.page.openRoute("island-clock")
        }

        PreferenceAction {
            icon: "keyboard"
            text: I18n.tr("Keyboard indicators")
            subtext: I18n.tr("Panel and popup notifications")
            onClicked: root.page.openRoute("island")
        }
    }
}
