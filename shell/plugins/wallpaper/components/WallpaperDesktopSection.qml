pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import ".."

// Desktop wallpaper tab: symmetric hero preview card + cycle & fill mode +
// per-monitor output allocation (output dropdown disables cleanly when off).
ColumnLayout {
    id: root

    property string selectedOutput: ""
    property var outputOptions: []
    readonly property string currentPath: WallpaperService.wallpaperForScreen(root.selectedOutput)
    readonly property string currentFillMode: root.selectedOutput !== "" ? PersonalizationConfig.monitorFillMode(root.selectedOutput) : PersonalizationConfig.wallpaperFillMode
    readonly property var fillModeOptions: PersonalizationConfig.desktopFillModes.map(option => ({
                "value": option.value,
                "label": option.label,
                "enabled": true
            }))

    signal outputSelected(string output)
    signal chooseFileRequested
    signal chooseColorRequested

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: WallpaperService.lastDesktopError !== ""
        tone: "error"
        message: WallpaperService.lastDesktopError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: WallpaperService.scanError !== ""
        tone: "error"
        message: WallpaperService.scanError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: WallpaperService.wallpaperError !== ""
        tone: "error"
        message: WallpaperService.wallpaperError
    }

    PreferenceHeader {
        first: true
        text: I18n.tr("Current wallpaper")
    }

    PreferenceGroup {
        ConnectedRect {
            id: currentWallpaperCard

            Layout.fillWidth: true
            implicitHeight: cardColumn.implicitHeight + M3Tokens.padding.large * 2

            SettingsSearchAnchor {
                target: currentWallpaperCard
                anchorId: "wallpaper.section.current-wallpaper"
            }

            ColumnLayout {
                id: cardColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.padding.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.padding.large

                    WallpaperPreviewCard {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: Math.min(M3Tokens.dp(320), Math.round(cardColumn.width * 0.48))
                        Layout.preferredHeight: Math.round(Layout.preferredWidth * 0.59)
                        sourcePath: root.currentPath
                        paletteEnabled: true
                        previewSource: WallpaperPaletteSession.previewForScreen("desktop", root.selectedOutput)
                        onChooseFile: root.chooseFileRequested()
                        onChooseColor: root.chooseColorRequested()
                        onClearWallpaper: WallpaperService.clearWallpaper(root.selectedOutput)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: M3Tokens.spacing.medium

                        StyledText {
                            Layout.fillWidth: true
                            text: root.currentPath !== "" ? WallpaperService.basename(root.currentPath) : I18n.tr("No wallpaper selected")
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                            font.weight: M3Tokens.type.emphasized.titleLarge.weight
                            elide: Text.ElideMiddle
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: WallpaperService.sourceKind(root.currentPath) === "palette" ? WallpaperService.primaryColor(root.currentPath) : root.currentPath
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.family: M3Tokens.font.mono
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            elide: Text.ElideMiddle
                            visible: root.currentPath !== ""
                        }

                        M3.ButtonGroup {
                            Layout.alignment: Qt.AlignLeft
                            variant: "connected"
                            size: "s"
                            selectionMode: "none"
                            model: [
                                {
                                    "value": "previous",
                                    "label": I18n.tr("Previous")
                                },
                                {
                                    "value": "random",
                                    "label": I18n.tr("Random")
                                },
                                {
                                    "value": "next",
                                    "label": I18n.tr("Next")
                                }
                            ]
                            onItemClicked: idx => {
                                if (idx === 0)
                                    WallpaperService.cyclePrevious(root.selectedOutput);
                                else if (idx === 1)
                                    WallpaperService.cycleRandom(root.selectedOutput);
                                else if (idx === 2)
                                    WallpaperService.cycleNext(root.selectedOutput);
                            }
                        }

                        M3.Button {
                            Layout.alignment: Qt.AlignLeft
                            size: "xs"
                            variant: "tonal"
                            icon: "folder_open"
                            text: I18n.tr("Choose file")
                            onClicked: root.chooseFileRequested()
                        }
                    }
                }

                M3.ButtonGroup {
                    Layout.alignment: Qt.AlignHCenter
                    variant: "connected"
                    size: "s"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: true
                    model: root.fillModeOptions
                    selectedIndex: root.fillModeOptions.findIndex(o => o.value === root.currentFillMode)
                    onItemClicked: idx => {
                        const opt = root.fillModeOptions[idx];
                        if (opt)
                            WallpaperService.setWallpaperFillModeForScreen(root.selectedOutput, opt.value);
                    }
                }
            }
        }
    }

    PreferenceHeader {
        text: I18n.tr("Displays")
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "monitor"
            text: I18n.tr("Per-monitor wallpapers")
            subtext: I18n.tr("Assign independent wallpapers and fill modes per display")
            checked: PersonalizationConfig.perMonitorWallpaper
            modified: PersonalizationConfig.perMonitorWallpaper
            onToggled: PersonalizationConfig.setPerMonitorWallpaper(checked)
            onResetRequested: PersonalizationConfig.setPerMonitorWallpaper(false)
        }

        PreferenceSelect {
            icon: "display_settings"
            label: I18n.tr("Output")
            subtext: PersonalizationConfig.perMonitorWallpaper ? "" : I18n.tr("Enable per-monitor wallpapers to target a specific display")
            enabled: PersonalizationConfig.perMonitorWallpaper
            model: root.outputOptions
            currentValue: root.selectedOutput
            inputRegionService: PopupInputRegionService
            onSelected: value => root.outputSelected(value)
        }
    }
}
