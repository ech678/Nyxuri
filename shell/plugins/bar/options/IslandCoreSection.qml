import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.preferences
import qs.services.bar

// Shared Island configuration surface consumed by both IslandOptions (widget
// chip / live right-click editor) and IslandPage (bar.island routed subpage).
// Primary card keeps only calm everyday choices; detailed media/lyrics tuning
// and the player filter tuck cleanly into collapsed PreferenceCollapsibleGroups.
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
        return root.optValue(key) !== BarWidgetDefaults.defaults.island[key];
    }

    function optReset(key): void {
        root.optSet(key, undefined);
    }

    readonly property bool lyricsEnabled: PersonalizationConfig.islandShowLyrics

    readonly property string lyricsFaceMode: {
        if (!root.lyricsEnabled)
            return "off";
        return root.optValue("lyricsAutoSwitch") === true ? "auto" : "badge";
    }

    readonly property var lyricsFaceModeOptions: [
        {
            "value": "badge",
            "label": I18n.tr("On demand (stay on clock)")
        },
        {
            "value": "auto",
            "label": I18n.tr("Auto-switch when ready")
        },
        {
            "value": "off",
            "label": I18n.tr("Off")
        }
    ]

    readonly property var lyricsWidthModeOptions: [
        {
            "value": "adaptive",
            "label": I18n.tr("Adaptive to lyric")
        },
        {
            "value": "fixed",
            "label": I18n.tr("Fixed maximum width")
        }
    ]

    readonly property var lyricsLayoutOptions: [
        {
            "value": "inline",
            "label": I18n.tr("Inline (single row)")
        },
        {
            "value": "stacked",
            "label": I18n.tr("Stacked (two rows)")
        }
    ]

    function applyLyricsFaceMode(mode): void {
        if (mode === "off") {
            PersonalizationConfig.setIslandShowLyrics(false);
        } else if (mode === "auto") {
            PersonalizationConfig.setIslandShowLyrics(true);
            root.optSet("lyricsAutoSwitch", true);
        } else {
            PersonalizationConfig.setIslandShowLyrics(true);
            root.optSet("lyricsAutoSwitch", false);
        }
    }

    spacing: M3Tokens.dp(2)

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
            text: I18n.tr("Show avatar")
            checked: root.optValue("showAvatar") === true
            modified: root.optModified("showAvatar")
            onToggled: checked => root.optSet("showAvatar", checked)
            onResetRequested: root.optReset("showAvatar")
        }

        PreferenceToggle {
            text: I18n.tr("Hide date")
            checked: root.optValue("hideDate") !== false
            modified: root.optModified("hideDate")
            onToggled: checked => root.optSet("hideDate", checked)
            onResetRequested: root.optReset("hideDate")
        }

        PreferenceSelect {
            label: I18n.tr("Activity indicator")
            subtext: I18n.tr("How background media, lyrics, or timers appear when idle")
            model: PersonalizationConfig.islandBadgeModeOptions
            currentValue: String(root.optValue("badgeMode") || "inline")
            inputRegionService: PopupInputRegionService
            modified: root.optModified("badgeMode")
            onSelected: value => root.optSet("badgeMode", String(value))
            onResetRequested: root.optReset("badgeMode")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Lyrics")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Lyrics face mode")
            subtext: I18n.tr("Stay on clock by default, auto-switch when lyrics are ready, or disable")
            model: root.lyricsFaceModeOptions
            currentValue: root.lyricsFaceMode
            inputRegionService: PopupInputRegionService
            modified: root.lyricsFaceMode !== "badge"
            onSelected: value => root.applyLyricsFaceMode(String(value))
            onResetRequested: root.applyLyricsFaceMode("badge")
        }

        PreferenceToggle {
            visible: root.lyricsEnabled
            text: I18n.tr("Show media icon")
            subtext: I18n.tr("Rounded media icon on the left side of lyrics")
            checked: root.optValue("showMediaArt") !== false
            modified: root.optModified("showMediaArt")
            onToggled: checked => root.optSet("showMediaArt", checked)
            onResetRequested: root.optReset("showMediaArt")
        }
    }

    PreferenceCollapsibleGroup {
        visible: root.lyricsEnabled
        title: I18n.tr("Lyrics tuning")
        subtitle: I18n.tr("Lyrics source, translation, album tint, offset, and font size")
        icon: "tune"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceToggle {
                    text: I18n.tr("Keep clock in lyrics face")
                    subtext: I18n.tr("Show a clickable time chip to return to the clock face")
                    checked: root.optValue("lyricsKeepClock") === true
                    modified: root.optModified("lyricsKeepClock")
                    onToggled: checked => root.optSet("lyricsKeepClock", checked)
                    onResetRequested: root.optReset("lyricsKeepClock")
                }

                PreferenceSelect {
                    visible: root.lyricsEnabled
                    label: I18n.tr("Lyrics source")
                    model: PersonalizationConfig.lyricSources
                    currentValue: PersonalizationConfig.lyricSource
                    inputRegionService: PopupInputRegionService
                    modified: PersonalizationConfig.lyricSource !== "kugou"
                    onSelected: value => PersonalizationConfig.setLyricSource(String(value))
                    onResetRequested: PersonalizationConfig.setLyricSource("kugou")
                }

                PreferenceToggle {
                    visible: root.lyricsEnabled
                    text: I18n.tr("Show translation")
                    checked: PersonalizationConfig.lyricShowTranslation
                    modified: !PersonalizationConfig.lyricShowTranslation
                    onToggled: checked => PersonalizationConfig.setLyricShowTranslation(checked)
                    onResetRequested: PersonalizationConfig.setLyricShowTranslation(true)
                }

                PreferenceSelect {
                    visible: root.lyricsEnabled
                    label: I18n.tr("Lyrics layout")
                    model: root.lyricsLayoutOptions
                    currentValue: String(root.optValue("lyricsLayout") || "inline")
                    inputRegionService: PopupInputRegionService
                    modified: root.optModified("lyricsLayout")
                    onSelected: value => root.optSet("lyricsLayout", String(value))
                    onResetRequested: root.optReset("lyricsLayout")
                }

                PreferenceSelect {
                    visible: root.lyricsEnabled && PersonalizationConfig.lyricShowTranslation
                    label: I18n.tr("Secondary line")
                    model: PersonalizationConfig.lyricSecondaryModes
                    currentValue: PersonalizationConfig.lyricSecondaryMode
                    inputRegionService: PopupInputRegionService
                    modified: PersonalizationConfig.lyricSecondaryMode !== "auto"
                    onSelected: value => PersonalizationConfig.setLyricSecondaryMode(String(value))
                    onResetRequested: PersonalizationConfig.setLyricSecondaryMode("auto")
                }

                PreferenceSlider {
                    visible: root.lyricsEnabled
                    label: I18n.tr("Maximum width")
                    value: Number(root.optValue("lyricsMaxWidth")) || 380
                    valueLabel: Math.round(Number(root.optValue("lyricsMaxWidth")) || 380) + " px"
                    from: 220
                    to: 600
                    stepSize: 20
                    modified: root.optModified("lyricsMaxWidth")
                    onMoved: value => root.optSet("lyricsMaxWidth", Math.round(value))
                    onResetRequested: root.optReset("lyricsMaxWidth")
                }

                PreferenceSelect {
                    visible: root.lyricsEnabled
                    label: I18n.tr("Width behavior")
                    model: root.lyricsWidthModeOptions
                    currentValue: String(root.optValue("lyricsWidthMode") || "adaptive")
                    inputRegionService: PopupInputRegionService
                    modified: root.optModified("lyricsWidthMode")
                    onSelected: value => root.optSet("lyricsWidthMode", String(value))
                    onResetRequested: root.optReset("lyricsWidthMode")
                }

                PreferenceToggle {
                    visible: root.lyricsEnabled
                    text: I18n.tr("Karaoke word highlight")
                    checked: root.optValue("lyricsKaraoke") !== false
                    modified: root.optModified("lyricsKaraoke")
                    onToggled: checked => root.optSet("lyricsKaraoke", checked)
                    onResetRequested: root.optReset("lyricsKaraoke")
                }

                PreferenceToggle {
                    visible: root.lyricsEnabled
                    text: I18n.tr("Mini audio spectrum")
                    checked: root.optValue("lyricsVisualizer") !== false
                    modified: root.optModified("lyricsVisualizer")
                    onToggled: checked => root.optSet("lyricsVisualizer", checked)
                    onResetRequested: root.optReset("lyricsVisualizer")
                }

                PreferenceToggle {
                    visible: root.lyricsEnabled
                    text: I18n.tr("Tint lyrics with album art")
                    checked: PersonalizationConfig.lyricAlbumArtTint
                    modified: PersonalizationConfig.lyricAlbumArtTint
                    onToggled: checked => PersonalizationConfig.setLyricAlbumArtTint(checked)
                    onResetRequested: PersonalizationConfig.setLyricAlbumArtTint(false)
                }

                PreferenceSlider {
                    visible: root.lyricsEnabled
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
                    visible: root.lyricsEnabled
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
    }

    PreferenceCollapsibleGroup {
        visible: root.lyricsEnabled
        title: I18n.tr("Player filter")
        subtitle: I18n.tr("Hide browsers or specific MPRIS players from bar and island")
        icon: "filter_alt"
        expanded: false

        bodyComponent: Component {
            BarMediaFilterSection {
                embeddedInCollapsible: true
            }
        }
    }
}
