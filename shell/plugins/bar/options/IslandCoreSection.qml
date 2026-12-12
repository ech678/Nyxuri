import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Shared Island configuration surface consumed by both IslandOptions (widget
// chip / live right-click editor) and IslandPage (bar.island routed subpage).
// Reads/writes the singleton island entry through page.* when hosted in
// BarWidgetPage, or PersonalizationConfig.setIslandEntryOverride in standalone
// mode — one source of truth with zero duplicated controls.
ColumnLayout {
    id: root

    property var page: null
    property bool standaloneMode: false

    function optValue(key) {
        if (root.page)
            return root.page.value(key);
        return BarWidgetDefaults.option("island", PersonalizationConfig.islandEntry(), key);
    }

    function optSet(key, value) {
        if (root.page)
            root.page.set(key, value);
        else
            PersonalizationConfig.setIslandEntryOverride(key, value);
    }

    function optModified(key): bool {
        return root.optValue(key) !== BarWidgetDefaults.DEFAULTS.island[key];
    }

    function optReset(key): void {
        root.optSet(key, undefined);
    }

    readonly property bool mediaEnabled: root.optValue("showMediaFace") !== false
    readonly property bool mediaAutoSwitch: root.mediaEnabled && root.optValue("mediaAutoSwitch") !== false
    readonly property bool lyricsStandalone: PersonalizationConfig.islandShowLyrics
    readonly property bool lyricsMediaLine: PersonalizationConfig.lyricMediaFaceEnabled
    readonly property bool lyricsAutoSwitch: root.lyricsStandalone && root.optValue("lyricsAutoSwitch") !== false
    readonly property bool lyricsAnyEnabled: root.lyricsStandalone || (root.mediaEnabled && root.lyricsMediaLine)

    readonly property string mediaFaceMode: {
        if (!root.mediaEnabled)
            return "off";
        return root.optValue("mediaAutoSwitch") !== false ? "auto" : "badge";
    }

    readonly property string lyricsDisplayMode: {
        if (root.lyricsStandalone && root.lyricsMediaLine)
            return "both";
        if (root.lyricsStandalone)
            return "island";
        if (root.lyricsMediaLine)
            return "media";
        return "off";
    }

    readonly property var mediaFaceModeOptions: [
        {
            "value": "auto",
            "label": I18n.tr("Auto-switch when active")
        },
        {
            "value": "badge",
            "label": I18n.tr("Badge only (stay on idle)")
        },
        {
            "value": "off",
            "label": I18n.tr("Off")
        }
    ]

    readonly property var lyricsDisplayModeOptions: [
        {
            "value": "off",
            "label": I18n.tr("Off")
        },
        {
            "value": "island",
            "label": I18n.tr("Standalone island face")
        },
        {
            "value": "media",
            "label": I18n.tr("Inline in media face")
        },
        {
            "value": "both",
            "label": I18n.tr("Both (standalone + inline)")
        }
    ]

    function applyMediaFaceMode(mode): void {
        if (mode === "off") {
            root.optSet("showMediaFace", false);
        } else if (mode === "badge") {
            root.optSet("showMediaFace", true);
            root.optSet("mediaAutoSwitch", false);
        } else {
            root.optSet("showMediaFace", true);
            root.optSet("mediaAutoSwitch", true);
        }
    }

    function applyLyricsDisplayMode(mode): void {
        PersonalizationConfig.setIslandShowLyrics(mode === "island" || mode === "both");
        PersonalizationConfig.setLyricMediaFaceEnabled(mode === "media" || mode === "both");
    }

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Island")
    }

    PreferenceGroup {
        PreferenceToggle {
            id: enabledToggle

            visible: root.standaloneMode
            text: I18n.tr("Show Island")
            checked: PersonalizationConfig.islandInLayout
            onToggled: checked => PersonalizationConfig.setIslandInLayout(checked)

            SettingsSearchAnchor {
                id: searchAnchor0
                target: enabledToggle
                anchorId: "bar.island.section.island-style"
            }
        }

        PreferenceToggle {
            text: I18n.tr("Show avatar")
            checked: root.optValue("showAvatar") === true
            modified: root.optModified("showAvatar")
            onToggled: checked => root.optSet("showAvatar", checked)
            onResetRequested: root.optReset("showAvatar")
        }

        PreferenceSelect {
            label: I18n.tr("Satellite")
            model: PersonalizationConfig.islandSatelliteOptions
            currentValue: String(root.optValue("satellite") || "clock")
            inputRegionService: PopupInputRegionService
            modified: root.optModified("satellite")
            onSelected: value => root.optSet("satellite", String(value))
            onResetRequested: root.optReset("satellite")
        }

        PreferenceToggle {
            text: I18n.tr("Hide date")
            checked: root.optValue("hideDate") !== false
            modified: root.optModified("hideDate")
            onToggled: checked => root.optSet("hideDate", checked)
            onResetRequested: root.optReset("hideDate")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Media")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Media face mode")
            subtext: I18n.tr("Choose whether playback auto-switches the island or stays as a clickable badge")
            model: root.mediaFaceModeOptions
            currentValue: root.mediaFaceMode
            inputRegionService: PopupInputRegionService
            modified: root.mediaFaceMode !== "auto"
            onSelected: value => root.applyMediaFaceMode(String(value))
            onResetRequested: root.applyMediaFaceMode("auto")
        }

        PreferenceToggle {
            visible: root.mediaEnabled
            text: I18n.tr("Keep visible when paused")
            subtext: I18n.tr("Return to idle automatically on pause when turned off")
            checked: root.optValue("mediaShowWhenPaused") !== false
            modified: root.optModified("mediaShowWhenPaused")
            onToggled: checked => root.optSet("mediaShowWhenPaused", checked)
            onResetRequested: root.optReset("mediaShowWhenPaused")
        }

        PreferenceToggle {
            visible: root.mediaEnabled
            text: I18n.tr("Show media controls")
            checked: root.optValue("showMediaControls") === true
            modified: root.optModified("showMediaControls")
            onToggled: checked => root.optSet("showMediaControls", checked)
            onResetRequested: root.optReset("showMediaControls")
        }

        PreferenceSelect {
            visible: root.mediaEnabled
            label: I18n.tr("Visualizer")
            model: PersonalizationConfig.islandVisualizerStyleOptions
            currentValue: String(root.optValue("visualizerStyle") || "dots")
            inputRegionService: PopupInputRegionService
            modified: root.optModified("visualizerStyle")
            onSelected: value => root.optSet("visualizerStyle", String(value))
            onResetRequested: root.optReset("visualizerStyle")
        }
    }

    BarMediaFilterSection {
        Layout.fillWidth: true
        visible: root.mediaEnabled
    }

    PreferenceHeader {
        text: I18n.tr("Lyrics")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Lyrics display")
            subtext: I18n.tr("Standalone face, inline line inside media face, or both")
            model: root.lyricsDisplayModeOptions
            currentValue: root.lyricsDisplayMode
            inputRegionService: PopupInputRegionService
            modified: root.lyricsDisplayMode !== "off"
            onSelected: value => root.applyLyricsDisplayMode(String(value))
            onResetRequested: root.applyLyricsDisplayMode("off")
        }

        PreferenceToggle {
            visible: root.lyricsStandalone
            text: I18n.tr("Auto-switch to lyrics face")
            subtext: I18n.tr("Turn off to show lyrics only as a clickable badge")
            checked: root.optValue("lyricsAutoSwitch") !== false
            modified: root.optModified("lyricsAutoSwitch")
            onToggled: checked => root.optSet("lyricsAutoSwitch", checked)
            onResetRequested: root.optReset("lyricsAutoSwitch")
        }

        PreferenceSelect {
            visible: root.mediaAutoSwitch && root.lyricsAutoSwitch
            label: I18n.tr("Preferred active face")
            subtext: I18n.tr("Which face takes priority when both media and lyrics auto-switch")
            model: PersonalizationConfig.islandPreferredMediaFaceOptions
            currentValue: String(root.optValue("preferredMediaFace") || "media")
            inputRegionService: PopupInputRegionService
            modified: root.optModified("preferredMediaFace")
            onSelected: value => root.optSet("preferredMediaFace", String(value))
            onResetRequested: root.optReset("preferredMediaFace")
        }

        PreferenceSelect {
            visible: root.lyricsAnyEnabled
            label: I18n.tr("Lyrics source")
            model: PersonalizationConfig.lyricSources
            currentValue: PersonalizationConfig.lyricSource
            inputRegionService: PopupInputRegionService
            modified: PersonalizationConfig.lyricSource !== "kugou"
            onSelected: value => PersonalizationConfig.setLyricSource(String(value))
            onResetRequested: PersonalizationConfig.setLyricSource("kugou")
        }

        PreferenceToggle {
            visible: root.lyricsAnyEnabled
            text: I18n.tr("Show translation")
            checked: PersonalizationConfig.lyricShowTranslation
            modified: !PersonalizationConfig.lyricShowTranslation
            onToggled: checked => PersonalizationConfig.setLyricShowTranslation(checked)
            onResetRequested: PersonalizationConfig.setLyricShowTranslation(true)
        }

        PreferenceToggle {
            visible: root.lyricsAnyEnabled
            text: I18n.tr("Tint lyrics with album art")
            checked: PersonalizationConfig.lyricAlbumArtTint
            modified: PersonalizationConfig.lyricAlbumArtTint
            onToggled: checked => PersonalizationConfig.setLyricAlbumArtTint(checked)
            onResetRequested: PersonalizationConfig.setLyricAlbumArtTint(false)
        }

        PreferenceSlider {
            visible: root.lyricsAnyEnabled
            label: I18n.tr("Lyrics offset")
            value: PersonalizationConfig.lyricOffsetMs
            valueLabel: Math.round(PersonalizationConfig.lyricOffsetMs) + " ms"
            from: PersonalizationConfig.lyricOffsetMinMs
            to: PersonalizationConfig.lyricOffsetMaxMs
            stepSize: 100
            modified: PersonalizationConfig.lyricOffsetMs !== 0
            onMoved: value => PersonalizationConfig.setLyricOffsetMs(Math.round(value))
            onResetRequested: PersonalizationConfig.setLyricOffsetMs(0)
        }

        PreferenceSlider {
            visible: root.lyricsAnyEnabled
            label: I18n.tr("Lyrics font size")
            value: PersonalizationConfig.lyricFontSize
            valueLabel: Math.round(PersonalizationConfig.lyricFontSize) + " px"
            from: PersonalizationConfig.lyricFontSizeMin
            to: PersonalizationConfig.lyricFontSizeMax
            stepSize: 1
            modified: PersonalizationConfig.lyricFontSize !== 26
            onMoved: value => PersonalizationConfig.setLyricFontSize(Math.round(value))
            onResetRequested: PersonalizationConfig.setLyricFontSize(26)
        }
    }
}
