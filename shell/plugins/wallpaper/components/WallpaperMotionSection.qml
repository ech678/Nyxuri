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
import qs.ui.containers

// Motion & Parallax tab: symmetric 3x3 transition-type grid (eliminates the
// fragile resting-width coupling), scaled Bézier easing controls, and parallax
// switches/sliders with reset affordances and panorama coupling notes.
ColumnLayout {
    id: root

    property real cappedWidth: M3Tokens.dp(800)
    property bool panoramaSelected: false
    readonly property bool transitionEnabled: PersonalizationConfig.wallpaperTransitionType !== "none"
    readonly property real effectiveScale: root.panoramaSelected ? 1 : PersonalizationConfig.parallaxPreferredScale

    signal bezierEditorRequested(var curve)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    component EasingActionGroup: M3.ButtonGroup {
        id: group

        property bool playing: false
        property bool flipEnabled: true

        signal playClicked
        signal replayClicked
        signal flipClicked

        variant: "connected"
        size: "s"
        selectionMode: "none"

        M3.IconButton {
            id: playBtn
            size: "s"
            variant: "tonal"
            toggleable: true
            autoToggle: false
            checked: group.playing
            icon: group.playing ? "pause" : "play_arrow"
            accessibleName: group.playing ? I18n.tr("Pause") : I18n.tr("Play")
            onClicked: group.playClicked()

            PopupToolTip {
                extraVisibleCondition: playBtn.hovered
                text: playBtn.accessibleName
            }
        }

        M3.IconButton {
            id: replayBtn
            size: "s"
            variant: "tonal"
            icon: "keyboard_double_arrow_left"
            accessibleName: I18n.tr("Reverse")
            onClicked: group.replayClicked()

            PopupToolTip {
                extraVisibleCondition: replayBtn.hovered
                text: replayBtn.accessibleName
            }
        }

        M3.IconButton {
            id: flipBtn
            size: "s"
            variant: "tonal"
            icon: "swap_vert"
            enabled: group.flipEnabled
            accessibleName: I18n.tr("Flip")
            onClicked: group.flipClicked()

            PopupToolTip {
                extraVisibleCondition: flipBtn.hovered
                text: flipBtn.accessibleName
            }
        }
    }

    PreferenceHeader {
        first: true
        text: I18n.tr("Transition")
        showReset: PersonalizationConfig.wallpaperTransitionType !== "fade" || PersonalizationConfig.transitionDurationMs !== 1000
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            WallpaperService.setWallpaperTransitionType("fade");
            WallpaperService.setTransitionDurationMs(1000);
        }
    }

    PreferenceGroup {
        ConnectedRect {
            id: transitionTypeCard

            Layout.fillWidth: true
            implicitHeight: transitionTypeColumn.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: transitionTypeCard
                anchorId: "wallpaper.section.transition"
            }

            ColumnLayout {
                id: transitionTypeColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Transition type")
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                }

                // Balanced 3x3 grid for all 9 transition types.
                GridLayout {
                    Layout.fillWidth: true
                    columns: width < M3Tokens.dp(420) ? 2 : 3
                    columnSpacing: M3Tokens.spacing.small
                    rowSpacing: M3Tokens.spacing.small

                    Repeater {
                        model: PersonalizationConfig.transitionTypes

                        delegate: M3.Button {
                            required property var modelData
                            readonly property bool active: PersonalizationConfig.wallpaperTransitionType === modelData.value

                            Layout.fillWidth: true
                            size: "s"
                            variant: active ? "filled" : "tonal"
                            toggleable: true
                            autoToggle: false
                            checked: active
                            text: modelData.label
                            onClicked: WallpaperService.setWallpaperTransitionType(modelData.value)
                        }
                    }
                }
            }
        }

        PreferenceSlider {
            icon: "timer"
            label: I18n.tr("Transition duration")
            valueLabel: Math.round(PersonalizationConfig.transitionDurationMs) + " ms"
            value: PersonalizationConfig.transitionDurationMs
            from: 0
            to: 5000
            stepSize: 50
            enabled: root.transitionEnabled
            modified: PersonalizationConfig.transitionDurationMs !== 1000
            onMoved: value => WallpaperService.setTransitionDurationMs(Math.round(value))
            onResetRequested: WallpaperService.setTransitionDurationMs(1000)
        }

        ConnectedRect {
            id: easingCard

            Layout.fillWidth: true
            implicitHeight: easingColumn.implicitHeight + M3Tokens.padding.medium * 2
            opacity: root.transitionEnabled ? 1 : M3Tokens.stateOpacity.disabledContent

            ColumnLayout {
                id: easingColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.medium

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Easing curve")
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                }

                RowLayout {
                    id: bezierControls

                    Layout.fillWidth: true
                    spacing: M3Tokens.padding.large
                    enabled: root.transitionEnabled

                    readonly property real controlsWidth: M3Tokens.dp(176)
                    readonly property real chartSide: Math.min(M3Tokens.dp(400), Math.max(M3Tokens.dp(220), root.cappedWidth - M3Tokens.padding.largeIncreased * 2 - controlsWidth - spacing))

                    BezierCurveEditor {
                        id: easingCurveEditor

                        Layout.preferredWidth: parent.chartSide
                        Layout.preferredHeight: implicitHeight
                        chartSize: parent.chartSide
                        curve: PersonalizationConfig.transitionBezierCurve
                        easingMode: PersonalizationConfig.transitionEasingMode
                        playDurationMs: Math.max(200, PersonalizationConfig.transitionDurationMs)
                        onControlsEdited: nextCurve => WallpaperService.setTransitionBezierCurve(nextCurve)
                        onEditRequested: root.bezierEditorRequested(PersonalizationConfig.transitionBezierCurve)
                    }

                    ColumnLayout {
                        Layout.preferredWidth: bezierControls.controlsWidth
                        Layout.alignment: Qt.AlignTop | Qt.AlignLeft
                        spacing: M3Tokens.padding.medium

                        EasingActionGroup {
                            Layout.alignment: Qt.AlignLeft
                            playing: easingCurveEditor.playing
                            flipEnabled: easingCurveEditor.editable
                            onPlayClicked: easingCurveEditor.togglePlayback()
                            onReplayClicked: easingCurveEditor.reversePlayback()
                            onFlipClicked: easingCurveEditor.flipCurve()
                        }

                        M3.Button {
                            Layout.alignment: Qt.AlignLeft
                            size: "s"
                            variant: "tonal"
                            icon: "edit"
                            text: I18n.tr("Edit Bézier curve")
                            enabled: easingCurveEditor.editable
                            onClicked: easingCurveEditor.openCoordinateEditor()
                        }

                        SplitMenuButton {
                            Layout.alignment: Qt.AlignLeft
                            minimumWidth: M3Tokens.dp(140)
                            maximumWidth: M3Tokens.dp(176)
                            inputRegionService: PopupInputRegionService
                            model: PersonalizationConfig.transitionEasingModes
                            currentValue: PersonalizationConfig.transitionEasingMode
                            onValueSelected: value => WallpaperService.setTransitionEasingMode(value)
                        }
                    }
                }
            }
        }
    }

    PreferenceHeader {
        text: I18n.tr("Parallax effects")
        showReset: PersonalizationConfig.parallaxVerticalEnabled
            || !PersonalizationConfig.parallaxFollowWorkspaces
            || PersonalizationConfig.parallaxFollowSidebars
            || PersonalizationConfig.parallaxFollowTiledColumns
            || Math.abs(PersonalizationConfig.parallaxPreferredScale - 1.1) > 0.005
            || PersonalizationConfig.parallaxTiledColumnSpan !== 6
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setParallaxVerticalEnabled(false);
            PersonalizationConfig.setParallaxFollowWorkspaces(true);
            PersonalizationConfig.setParallaxFollowSidebars(false);
            PersonalizationConfig.setParallaxFollowTiledColumns(false);
            PersonalizationConfig.setParallaxPreferredScale(1.1);
            PersonalizationConfig.setParallaxTiledColumnSpan(6);
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            id: verticalParallaxToggle

            icon: "swap_vert"
            text: I18n.tr("Vertical parallax")
            checked: PersonalizationConfig.parallaxVerticalEnabled
            modified: PersonalizationConfig.parallaxVerticalEnabled
            onToggled: PersonalizationConfig.setParallaxVerticalEnabled(checked)
            onResetRequested: PersonalizationConfig.setParallaxVerticalEnabled(false)

            SettingsSearchAnchor {
                target: verticalParallaxToggle
                anchorId: "wallpaper.section.parallax-effects"
            }
        }

        PreferenceToggle {
            icon: "workspaces"
            text: I18n.tr("Follow workspaces")
            subtext: PersonalizationConfig.parallaxVerticalEnabled ? "" : I18n.tr("Requires vertical parallax")
            enabled: PersonalizationConfig.parallaxVerticalEnabled
            checked: PersonalizationConfig.parallaxFollowWorkspaces
            modified: !PersonalizationConfig.parallaxFollowWorkspaces
            onToggled: PersonalizationConfig.setParallaxFollowWorkspaces(checked)
            onResetRequested: PersonalizationConfig.setParallaxFollowWorkspaces(true)
        }

        PreferenceToggle {
            icon: "side_navigation"
            text: I18n.tr("Follow sidebars")
            checked: PersonalizationConfig.parallaxFollowSidebars
            modified: PersonalizationConfig.parallaxFollowSidebars
            onToggled: PersonalizationConfig.setParallaxFollowSidebars(checked)
            onResetRequested: PersonalizationConfig.setParallaxFollowSidebars(false)
        }

        PreferenceToggle {
            icon: "view_column"
            text: I18n.tr("Follow tiled-window focus")
            checked: PersonalizationConfig.parallaxFollowTiledColumns
            modified: PersonalizationConfig.parallaxFollowTiledColumns
            onToggled: PersonalizationConfig.setParallaxFollowTiledColumns(checked)
            onResetRequested: PersonalizationConfig.setParallaxFollowTiledColumns(false)
        }

        PreferenceSlider {
            icon: "zoom_in"
            enabled: !root.panoramaSelected
            label: I18n.tr("Wallpaper scale")
            valueLabel: root.panoramaSelected ? I18n.tr("Auto") : Number(root.effectiveScale).toFixed(2)
            value: root.effectiveScale
            from: 1
            to: 1.35
            stepSize: 0.01
            modified: !root.panoramaSelected && Math.abs(PersonalizationConfig.parallaxPreferredScale - 1.1) > 0.005
            onMoved: value => PersonalizationConfig.setParallaxPreferredScale(value)
            onResetRequested: PersonalizationConfig.setParallaxPreferredScale(1.1)
        }

        PreferenceSlider {
            icon: "width"
            label: I18n.tr("Horizontal travel columns")
            valueLabel: Math.round(PersonalizationConfig.parallaxTiledColumnSpan).toString()
            value: PersonalizationConfig.parallaxTiledColumnSpan
            from: 2
            to: 12
            stepSize: 1
            modified: PersonalizationConfig.parallaxTiledColumnSpan !== 6
            onMoved: value => PersonalizationConfig.setParallaxTiledColumnSpan(Math.round(value))
            onResetRequested: PersonalizationConfig.setParallaxTiledColumnSpan(6)
        }
    }
}
