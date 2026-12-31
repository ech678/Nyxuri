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

// Overview wallpaper tab: layer-rules integration prompt scoped here, master
// toggle consistently gating preview/source/transition/effects, symmetric
// preview card with path readout, 3x3 transition grid, and reset affordances.
ColumnLayout {
    id: root

    property string selectedOutput: ""
    property var outputOptions: []
    readonly property string currentPath: WallpaperService.overviewWallpaperForScreen(root.selectedOutput)
    readonly property string activeMode: root.selectedOutput !== "" ? PersonalizationConfig.overviewMonitorFillMode(root.selectedOutput) : PersonalizationConfig.overviewWallpaperFillMode
    readonly property bool overviewOn: PersonalizationConfig.overviewEnabled

    signal outputSelected(string output)
    signal chooseFileRequested
    signal chooseColorRequested

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    CompositorSetupPrompt {
        Layout.fillWidth: true
        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
        visible: CompositorDriver.hasConfigFeature("layer-rules") && CompositorDriver.configState("layer-rules") !== "ready" && (CompositorDriver.configState("layer-rules") !== "loading" || CompositorDriver.configFeatureError.length > 0)
        title: I18n.tr("Overview integration")
        description: I18n.tr("Create or connect backdrop rules and make the global workspace background transparent.")
        compositorLabel: CompositorDriver.compositorLabel
        integrationState: CompositorDriver.configState("layer-rules")
        busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "layer-rules"
        blocked: CompositorDriver.configBusy
        error: CompositorDriver.configFeatureError
        onSetupRequested: CompositorDriver.setupConfig("layer-rules")
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
        visible: CompositorDriver.hasConfigFeature("layer-rules") && CompositorDriver.overviewBackdropDetected === true && !CompositorDriver.configReady("layer-rules")
        message: I18n.tr("Overview is already configured outside Nyxuri")
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
        visible: WallpaperService.lastOverviewError !== ""
        tone: "error"
        message: WallpaperService.lastOverviewError
    }

    PreferenceHeader {
        first: true
        text: I18n.tr("Overview background")
    }

    PreferenceGroup {
        PreferenceToggle {
            id: overviewEnabledToggle

            icon: "dashboard"
            text: I18n.tr("Enable background")
            subtext: I18n.tr("Display a custom backdrop inside the compositor overview")
            checked: PersonalizationConfig.overviewEnabled
            modified: PersonalizationConfig.overviewEnabled
            onToggled: PersonalizationConfig.setOverviewEnabled(checked)
            onResetRequested: PersonalizationConfig.setOverviewEnabled(false)

            SettingsSearchAnchor {
                target: overviewEnabledToggle
                anchorId: "wallpaper.section.overview-background"
            }
        }

        PreferenceToggle {
            icon: "sync"
            enabled: root.overviewOn
            text: I18n.tr("Use desktop wallpaper")
            checked: PersonalizationConfig.overviewUseDesktopWallpaper
            modified: !PersonalizationConfig.overviewUseDesktopWallpaper
            onToggled: PersonalizationConfig.setOverviewUseDesktopWallpaper(checked)
            onResetRequested: PersonalizationConfig.setOverviewUseDesktopWallpaper(true)
        }

        PreferenceToggle {
            icon: "monitor"
            enabled: root.overviewOn
            text: I18n.tr("Per-monitor wallpapers")
            checked: PersonalizationConfig.overviewPerMonitorWallpaper
            modified: PersonalizationConfig.overviewPerMonitorWallpaper
            onToggled: PersonalizationConfig.setOverviewPerMonitorWallpaper(checked)
            onResetRequested: PersonalizationConfig.setOverviewPerMonitorWallpaper(false)
        }

        PreferenceSelect {
            icon: "display_settings"
            enabled: root.overviewOn && PersonalizationConfig.overviewPerMonitorWallpaper
            label: I18n.tr("Output")
            subtext: PersonalizationConfig.overviewPerMonitorWallpaper ? "" : I18n.tr("Enable per-monitor wallpapers to target a specific display")
            model: root.outputOptions
            currentValue: root.selectedOutput
            inputRegionService: PopupInputRegionService
            onSelected: value => root.outputSelected(value)
        }
    }

    PreferenceHeader {
        visible: root.overviewOn
        text: I18n.tr("Source & fill mode")
    }

    PreferenceGroup {
        visible: root.overviewOn

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: previewColumn.implicitHeight + M3Tokens.padding.large * 2

            ColumnLayout {
                id: previewColumn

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
                        Layout.preferredWidth: Math.min(M3Tokens.dp(320), Math.round(previewColumn.width * 0.48))
                        Layout.preferredHeight: Math.round(Layout.preferredWidth * 0.59)
                        sourcePath: root.currentPath
                        previewSource: WallpaperPaletteSession.previewForScreen("overview", root.selectedOutput)
                        actionsEnabled: !PersonalizationConfig.overviewUseDesktopWallpaper
                        onChooseFile: root.chooseFileRequested()
                        onChooseColor: root.chooseColorRequested()
                        onClearWallpaper: WallpaperService.clearOverviewWallpaper(root.selectedOutput)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: M3Tokens.spacing.small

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
                            text: PersonalizationConfig.overviewUseDesktopWallpaper ? I18n.tr("Following desktop wallpaper") : root.currentPath
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.family: PersonalizationConfig.overviewUseDesktopWallpaper ? Fonts.ui : M3Tokens.font.mono
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            elide: Text.ElideMiddle
                        }

                        M3.Button {
                            Layout.alignment: Qt.AlignLeft
                            size: "xs"
                            variant: "tonal"
                            icon: "folder_open"
                            text: I18n.tr("Choose file")
                            enabled: !PersonalizationConfig.overviewUseDesktopWallpaper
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
                    model: PersonalizationConfig.fillModes
                    selectedIndex: PersonalizationConfig.fillModes.findIndex(o => o.value === root.activeMode)
                    onItemClicked: idx => {
                        const opt = PersonalizationConfig.fillModes[idx];
                        if (opt)
                            WallpaperService.setOverviewFillModeForScreen(root.selectedOutput, opt.value);
                    }
                }
            }
        }
    }

    PreferenceHeader {
        visible: root.overviewOn
        text: I18n.tr("Overview transition")
    }

    PreferenceGroup {
        visible: root.overviewOn

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: overviewTransitionGrid.implicitHeight + M3Tokens.padding.medium * 2

            GridLayout {
                id: overviewTransitionGrid

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                columns: width < M3Tokens.dp(420) ? 2 : 3
                columnSpacing: M3Tokens.spacing.small
                rowSpacing: M3Tokens.spacing.small

                Repeater {
                    model: PersonalizationConfig.transitionTypes

                    delegate: M3.Button {
                        required property var modelData
                        readonly property bool active: PersonalizationConfig.overviewTransitionType === modelData.value

                        Layout.fillWidth: true
                        size: "s"
                        variant: active ? "filled" : "tonal"
                        toggleable: true
                        autoToggle: false
                        checked: active
                        text: modelData.label
                        onClicked: PersonalizationConfig.setOverviewTransitionType(modelData.value)
                    }
                }
            }
        }
    }

    PreferenceHeader {
        visible: root.overviewOn
        text: I18n.tr("Image effects")
        showReset: PersonalizationConfig.overviewBlurRadius > 0
            || PersonalizationConfig.overviewDim > 0
            || Math.abs(PersonalizationConfig.overviewSaturation - 1) > 0.01
            || Math.abs(PersonalizationConfig.overviewContrast - 1) > 0.01
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setOverviewBlurRadius(0);
            PersonalizationConfig.setOverviewDim(0);
            PersonalizationConfig.setOverviewSaturation(1);
            PersonalizationConfig.setOverviewContrast(1);
        }
    }

    PreferenceGroup {
        visible: root.overviewOn

        PreferenceSlider {
            icon: "blur_on"
            label: I18n.tr("Blur")
            valueLabel: Math.round(PersonalizationConfig.overviewBlurRadius) + "%"
            value: PersonalizationConfig.overviewBlurRadius
            from: 0
            to: 100
            stepSize: 1
            modified: PersonalizationConfig.overviewBlurRadius > 0
            onMoved: value => PersonalizationConfig.setOverviewBlurRadius(value)
            onResetRequested: PersonalizationConfig.setOverviewBlurRadius(0)
        }

        PreferenceSlider {
            icon: "brightness_low"
            label: I18n.tr("Dim")
            valueLabel: Math.round(PersonalizationConfig.overviewDim * 100) + "%"
            value: PersonalizationConfig.overviewDim
            from: 0
            to: 1
            stepSize: 0.01
            modified: PersonalizationConfig.overviewDim > 0
            onMoved: value => PersonalizationConfig.setOverviewDim(value)
            onResetRequested: PersonalizationConfig.setOverviewDim(0)
        }

        PreferenceSlider {
            icon: "palette"
            label: I18n.tr("Saturation")
            valueLabel: Number(PersonalizationConfig.overviewSaturation).toFixed(2)
            value: PersonalizationConfig.overviewSaturation
            from: 0
            to: 2
            stepSize: 0.05
            modified: Math.abs(PersonalizationConfig.overviewSaturation - 1) > 0.01
            onMoved: value => PersonalizationConfig.setOverviewSaturation(value)
            onResetRequested: PersonalizationConfig.setOverviewSaturation(1)
        }

        PreferenceSlider {
            icon: "contrast"
            label: I18n.tr("Contrast")
            valueLabel: Number(PersonalizationConfig.overviewContrast).toFixed(2)
            value: PersonalizationConfig.overviewContrast
            from: 0.5
            to: 2
            stepSize: 0.05
            modified: Math.abs(PersonalizationConfig.overviewContrast - 1) > 0.01
            onMoved: value => PersonalizationConfig.setOverviewContrast(value)
            onResetRequested: PersonalizationConfig.setOverviewContrast(1)
        }
    }
}
