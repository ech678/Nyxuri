pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Theme page (M3 rebuild): NexusPageBase scaffold + theme-mode preview cards,
// then panel style / color scheme / transparency / super key / lock screen /
// cursor / icon theme / fonts / matugen templates groups. Every standard row
// is an M1 atom; the preview pair, panel-style card, scheme button groups,
// keycap picker, cursor theme selector and the template list stay custom —
// they are semantic pickers the atom suite deliberately has no shape for.
NexusPageBase {
    id: root

    title: I18n.tr("Theme")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property var pendingDeleteTemplate: null

    function requestTemplateDeletion(template) {
        root.pendingDeleteTemplate = template;
        templateDialog.open();
    }

    function closeChildWindows() {
        templateAddWindow.dismiss();
        templateDialog.close();
    }

    Component.onCompleted: {
        CompositorDriver.refreshConfig();
        // Theme enumeration is only useful on this page. Defer past the entry
        // frame so filesystem scans never compete with page incubation/fade-in.
        Qt.callLater(ThemeService.ensureAvailableThemes);
    }

    component PreviewSegmentGroup: Item {
        id: previewGroup

        property bool selected: false
        property bool darkPreview: false
        property color normalFill: darkPreview ? "#5f5961" : "#e1dee2"
        property color selectedFill: Appearance.colors.colPrimary
        property color checkColor: Appearance.colors.colOnPrimary

        implicitWidth: 260
        implicitHeight: 34

        readonly property real gap: 3
        readonly property real segmentHeight: height
        readonly property real firstWidth: Math.round(width * 0.315)
        readonly property real middleWidth: Math.round(width * 0.34)
        readonly property real lastWidth: width - firstWidth - middleWidth - gap * 2

        Rectangle {
            x: 0
            y: 0
            width: previewGroup.firstWidth
            height: previewGroup.segmentHeight
            radius: height / 2
            color: previewGroup.selected ? previewGroup.selectedFill : previewGroup.normalFill
            opacity: previewGroup.selected ? 1 : 0.82
            antialiasing: true

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: 16
                fill: 1
                color: previewGroup.checkColor
                visible: previewGroup.selected
            }
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.gap
            y: 0
            width: previewGroup.middleWidth
            height: previewGroup.segmentHeight
            radius: 5
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.middleWidth + previewGroup.gap * 2
            y: 0
            width: previewGroup.lastWidth
            height: previewGroup.segmentHeight
            topLeftRadius: 0
            bottomLeftRadius: 0
            topRightRadius: height / 2
            bottomRightRadius: height / 2
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }
    }

    component ThemePreviewCard: Item {
        id: themeCard

        required property string mode
        required property string title
        property bool darkPreview: false
        readonly property bool active: PersonalizationConfig.themeMode === mode
        readonly property color selectedAccent: Appearance.colors.colPrimary
        readonly property color selectedOnAccent: Appearance.colors.colOnPrimary
        readonly property color outerFill: active ? selectedAccent : Appearance.colors.colLayer1
        readonly property color previewSurface: darkPreview ? "#302d32" : "#fbf7f8"
        readonly property color avatarFill: darkPreview ? "#8a838c" : "#dedde1"
        readonly property color placeholderFill: darkPreview ? "#948b92" : "#dedbdf"
        readonly property color placeholderAltFill: darkPreview ? "#776f75" : "#d3d0d5"
        readonly property color waveFill: active ? selectedAccent : (darkPreview ? "#8a858e" : "#ccc8cd")
        readonly property color trackFill: darkPreview ? "#6d6870" : "#d7d3d8"
        readonly property color labelText: active ? selectedOnAccent : Appearance.colors.colOnLayer1

        signal clicked

        Layout.preferredWidth: 288
        Layout.preferredHeight: 180
        Layout.fillWidth: true
        scale: cardMouse.pressed ? 0.985 : 1

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutSine
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 13
            color: themeCard.outerFill
            border.width: 0
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 33
            bottomLeftRadius: 13
            bottomRightRadius: 13
            color: "transparent"

            StyledText {
                anchors.centerIn: parent
                text: themeCard.title
                color: themeCard.labelText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: Font.Medium
            }
        }

        Rectangle {
            id: previewPane

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 10
            anchors.bottomMargin: 37
            radius: 8
            color: themeCard.previewSurface
            border.width: 0

            Rectangle {
                x: 15
                y: 12
                width: 46
                height: 46
                radius: width / 2
                color: themeCard.avatarFill
                opacity: themeCard.darkPreview ? 0.9 : 0.92
            }

            Column {
                x: 72
                y: 16
                spacing: 8

                Rectangle {
                    width: Math.min(154, previewPane.width - 92)
                    height: 18
                    radius: 5
                    color: themeCard.placeholderFill
                    opacity: themeCard.darkPreview ? 0.85 : 1
                }

                Rectangle {
                    width: Math.min(124, previewPane.width - 118)
                    height: 16
                    radius: 5
                    color: themeCard.placeholderAltFill
                    opacity: themeCard.darkPreview ? 0.95 : 1
                }
            }

            MiniMaterialWaveLine {
                x: 18
                y: 66
                width: previewPane.width - 36
                height: 18
                waveColor: themeCard.waveFill
                trackColor: themeCard.trackFill
                trackOpacity: themeCard.darkPreview ? 0.42 : 0.54
                wavePortion: 0.72
                phaseDuration: 1600
                flowing: themeCard.active && root.presentationActive
                endDotColor: themeCard.waveFill
            }

            PreviewSegmentGroup {
                x: 13
                y: previewPane.height - height - 8
                width: previewPane.width - 26
                height: 33
                selected: themeCard.active
                darkPreview: themeCard.darkPreview
                selectedFill: themeCard.selectedAccent
                checkColor: themeCard.selectedOnAccent
            }
        }

        MouseArea {
            id: cardMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: themeCard.clicked()
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: NexusStyle.padding.extraSmall / 2

        // Cursor integration gate (compositors that support managed cursor config).
        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)
            title: I18n.tr("Cursor integration")
            description: I18n.tr("Create or connect the Nyxuri cursor configuration.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("cursor")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "cursor"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("cursor")
        }

        // Theme mode preview pair — the page's visual anchor.
        RowLayout {
            Layout.topMargin: NexusStyle.padding.small
            Layout.fillWidth: true
            spacing: NexusStyle.padding.medium

            ThemePreviewCard {
                title: I18n.tr("Light")
                mode: "light"
                darkPreview: false
                onClicked: ThemeService.setThemeMode("light")
            }

            ThemePreviewCard {
                title: I18n.tr("Dark")
                mode: "dark"
                darkPreview: true
                onClicked: ThemeService.setThemeMode("dark")
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: UiPreferences.systemThemeLastError !== ""
            tone: "error"
            message: I18n.tr("Unable to sync the system color scheme")
            PopupToolTip {
                extraVisibleCondition: systemThemeErrorHover.hovered
                text: UiPreferences.systemThemeLastError
            }
            HoverHandler {
                id: systemThemeErrorHover
            }
        }

        // matugen color scheme
        PreferenceHeader {
            text: I18n.tr("Color scheme")
        }

        ConnectedRect {
            id: wallpaperExtractCard

            first: true
            last: false
            Layout.fillWidth: true
            implicitHeight: extractRow.implicitHeight + NexusStyle.padding.medium * 2

            SettingsSearchAnchor {
                target: wallpaperExtractCard
                anchorId: "theme.section.matugen-extract"
            }

            RowLayout {
                id: extractRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.medium

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: "palette"
                    iconSize: 24
                    fill: 1
                    color: Appearance.colors.colPrimary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    StyledText {
                        text: I18n.tr("Extract M3 colors from wallpaper")
                        font.pixelSize: NexusStyle.font.bodyMedium
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }

                    StyledText {
                        text: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                        font.pixelSize: NexusStyle.font.bodySmall
                        color: Appearance.colors.colOnLayer1
                    }
                }

                ActionButton {
                    Layout.alignment: Qt.AlignVCenter
                    filled: true
                    iconName: ThemeService.generating ? "sync" : "colorize"
                    text: ThemeService.generating ? I18n.tr("Extracting...") : I18n.tr("Extract now")
                    enabled: !ThemeService.generating
                    onClicked: {
                        ThemeService.regenerateFromCurrentWallpaper();
                    }
                }
            }
        }

        ConnectedRect {
            id: schemeRow

            first: false
            last: true
            Layout.fillWidth: true
            implicitHeight: schemeColumn.implicitHeight + NexusStyle.padding.medium * 2

            SettingsSearchAnchor {
                target: schemeRow
                anchorId: "theme.section.matugen-color-scheme"
            }

            ColumnLayout {
                id: schemeColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.extraSmall

                StyledButtonGroup {
                    Layout.alignment: Qt.AlignLeft
                    model: PersonalizationConfig.matugenSchemes.slice(0, 5)
                    currentValue: PersonalizationConfig.matugenScheme
                    horizontalPadding: 24
                    onValueSelected: value => ThemeService.setMatugenScheme(value)
                }

                StyledButtonGroup {
                    Layout.alignment: Qt.AlignLeft
                    model: PersonalizationConfig.matugenSchemes.slice(5, 9)
                    currentValue: PersonalizationConfig.matugenScheme
                    horizontalPadding: 24
                    onValueSelected: value => ThemeService.setMatugenScheme(value)
                }
            }
        }

        // Transparency and blur
        PreferenceHeader {
            text: I18n.tr("Transparency and blur")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: CompositorDriver.hasConfigFeature("effects") && CompositorDriver.configState("effects") !== "ready" && (CompositorDriver.configState("effects") !== "loading" || CompositorDriver.configFeatureError.length > 0)
            title: I18n.tr("Background effects")
            description: I18n.tr("Create or connect the Nyxuri X-Ray rules.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("effects")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "effects"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("effects")
        }

        PreferenceSlider {
            id: opacitySlider

            first: true
            last: !CompositorDriver.supportsBlurRegions
            label: I18n.tr("Background opacity")
            valueLabel: Math.round(PersonalizationConfig.shellBackgroundOpacity * 100) + " %"
            value: PersonalizationConfig.shellBackgroundOpacity * 100
            from: 0
            to: 100
            stepSize: 1
            onMoved: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, false)
            onCommitted: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, true)

            SettingsSearchAnchor {
                target: opacitySlider
                anchorId: "theme.section.transparency-and-blur"
            }
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions
            text: I18n.tr("Background blur")
            enabled: BlurService.available
            checked: PersonalizationConfig.shellBlurEnabled
            onToggled: PersonalizationConfig.setShellBlurEnabled(checked)
        }

        PreferenceToggle {
            last: true
            visible: CompositorDriver.supportsBlurRegions
            text: I18n.tr("Blur wallpaper only")
            subtext: BlurService.effectsIntegrationReady ? I18n.tr("Turning this off also blurs windows and uses more resources") : I18n.tr("Configure %1 blur integration first").arg(CompositorDriver.compositorLabel)
            enabled: BlurService.available && BlurService.effectsIntegrationReady
            checked: PersonalizationConfig.shellBlurXray
            onToggled: PersonalizationConfig.setShellBlurXray(checked)
        }

        // Shape & surface contrast (Phase 3 global scales)
        PreferenceHeader {
            text: I18n.tr("Shape and surfaces")
        }

        PreferenceSlider {
            first: true
            label: I18n.tr("Foreground layer contrast")
            valueLabel: Math.round((1 - PersonalizationConfig.shellContentTransparency) * 100) + " %"
            value: Math.round((1 - PersonalizationConfig.shellContentTransparency) * 100)
            from: 5
            to: 100
            stepSize: 5
            modified: Math.abs(PersonalizationConfig.shellContentTransparency - 0.9) > 0.005
            onMoved: value => PersonalizationConfig.setShellContentTransparency(1 - Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellContentTransparency(1 - Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellContentTransparency(0.9)
        }

        PreferenceSlider {
            label: I18n.tr("Corner roundness")
            valueLabel: PersonalizationConfig.shellCornerRadiusScale === 0 ? I18n.tr("Square") : Math.round(PersonalizationConfig.shellCornerRadiusScale * 100) + " %"
            value: Math.round(PersonalizationConfig.shellCornerRadiusScale * 100)
            from: 0
            to: 200
            stepSize: 10
            modified: Math.abs(PersonalizationConfig.shellCornerRadiusScale - 1.0) > 0.01
            onMoved: value => PersonalizationConfig.setShellCornerRadiusScale(Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellCornerRadiusScale(Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellCornerRadiusScale(1.0)
        }

        PreferenceToggle {
            last: !PersonalizationConfig.shellGlobalBorderEnabled
            text: I18n.tr("Surface borders")
            checked: PersonalizationConfig.shellGlobalBorderEnabled
            modified: PersonalizationConfig.shellGlobalBorderEnabled
            onToggled: PersonalizationConfig.setShellGlobalBorderEnabled(checked)
            onResetRequested: PersonalizationConfig.setShellGlobalBorderEnabled(false)
        }

        PreferenceSlider {
            visible: PersonalizationConfig.shellGlobalBorderEnabled
            last: true
            label: I18n.tr("Border opacity")
            valueLabel: Math.round(PersonalizationConfig.shellGlobalBorderOpacity * 100) + " %"
            value: Math.round(PersonalizationConfig.shellGlobalBorderOpacity * 100)
            from: 0
            to: 100
            stepSize: 5
            modified: Math.abs(PersonalizationConfig.shellGlobalBorderOpacity - 0.35) > 0.01
            onMoved: value => PersonalizationConfig.setShellGlobalBorderOpacity(Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellGlobalBorderOpacity(Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellGlobalBorderOpacity(0.35)
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: BlurService.lastError !== ""
            tone: "error"
            message: BlurService.lastError
        }

        // Super key appearance
        PreferenceHeader {
            text: I18n.tr("Super key appearance")
        }

        ConnectedRect {
            id: superKeyRow

            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: superKeyFlow.implicitHeight + NexusStyle.padding.medium * 2

            SettingsSearchAnchor {
                target: superKeyRow
                anchorId: "theme.section.super-key-appearance"
            }

            Flow {
                id: superKeyFlow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.small

                Repeater {
                    model: PersonalizationConfig.superKeyStyles

                    delegate: RippleButton {
                        id: superChoice

                        required property var modelData

                        implicitWidth: 84
                        implicitHeight: 56
                        buttonRadius: NexusStyle.rounding.small
                        containerColor: PersonalizationConfig.superKeyStyle === modelData.value ? Appearance.m3colors.m3secondaryContainer : Appearance.m3colors.m3surfaceContainerHigh
                        hoverStateLayerOpacity: 0.08
                        pressedStateLayerOpacity: 0.12
                        focusStateLayerOpacity: 0.12
                        Accessible.name: modelData.label
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: PersonalizationConfig.superKeyStyle === modelData.value
                        onClicked: PersonalizationConfig.setValue("superKeyStyle", modelData.value)
                        contentItem: Item {
                            ShortcutKeycap {
                                anchors.centerIn: parent
                                keyText: "Super"
                                superStyle: superChoice.modelData.value
                            }
                        }
                        PopupToolTip {
                            text: parent.modelData.label
                            visible: parent.hovered
                        }
                    }
                }
            }
        }

        // Lock screen
        PreferenceHeader {
            text: I18n.tr("Lock screen")
        }

        PreferenceSelect {
            id: lockStyleSelect

            first: true
            last: true
            label: I18n.tr("Lock screen style")
            model: PersonalizationConfig.lockScreenStyles
            currentValue: PersonalizationConfig.lockScreenStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setLockScreenStyle(value)

            SettingsSearchAnchor {
                target: lockStyleSelect
                anchorId: "theme.section.lock-screen"
            }
        }

        // Cursor
        PreferenceHeader {
            text: I18n.tr("Cursor theme")
        }

        ConnectedRect {
            id: cursorThemeRow

            first: true
            enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
            Layout.fillWidth: true
            implicitHeight: cursorSelect.height + NexusStyle.padding.medium * 2

            SettingsSearchAnchor {
                target: cursorThemeRow
                anchorId: "theme.section.cursor-theme"
            }

            CursorThemeSelect {
                id: cursorSelect

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                height: 58
                cursorThemes: ThemeService.availableCursorThemes
                currentCursorTheme: PersonalizationConfig.cursorTheme
                onAccepted: value => ThemeService.setCursorTheme(value)
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ThemeService.cursorLastError !== ""
            tone: "error"
            message: ThemeService.cursorLastError
        }

        PreferenceSlider {
            enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
            label: I18n.tr("Cursor size")
            valueLabel: Math.round(PersonalizationConfig.cursorSize) + " " + I18n.tr("pixels")
            value: PersonalizationConfig.cursorSize
            from: 12
            to: 128
            stepSize: 1
            onMoved: value => ThemeService.setCursorSize(Math.round(value), false)
            onCommitted: value => ThemeService.setCursorSize(Math.round(value), true)
        }

        PreferenceToggle {
            enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
            text: I18n.tr("Hide while typing")
            checked: PersonalizationConfig.cursorHideWhenTyping
            onToggled: ThemeService.setCursorHideWhenTyping(checked)
        }

        PreferenceSlider {
            last: true
            enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
            label: I18n.tr("Hide after timeout")
            valueLabel: PersonalizationConfig.cursorHideAfterInactiveMs === 0 ? I18n.tr("Off") : Math.round(PersonalizationConfig.cursorHideAfterInactiveMs) + " " + I18n.tr("milliseconds")
            value: PersonalizationConfig.cursorHideAfterInactiveMs
            from: 0
            to: 5000
            stepSize: 100
            onMoved: value => ThemeService.setCursorHideAfterInactiveMs(Math.round(value), false)
            onCommitted: value => ThemeService.setCursorHideAfterInactiveMs(Math.round(value), true)
        }

        // Icon theme
        PreferenceHeader {
            text: I18n.tr("Icon theme")
        }

        PreferenceSelect {
            id: iconThemeSelect

            first: true
            last: true
            label: I18n.tr("Icon theme")
            model: ThemeService.availableIconThemes
            currentValue: PersonalizationConfig.iconTheme
            inputRegionService: PopupInputRegionService
            onSelected: value => ThemeService.setIconTheme(value)

            SettingsSearchAnchor {
                target: iconThemeSelect
                anchorId: "theme.section.icon-theme"
            }
        }

        // Fonts
        PreferenceHeader {
            text: I18n.tr("Fonts")
        }

        PreferenceSelect {
            id: uiFontSelect

            first: true
            label: I18n.tr("UI font")
            subtext: I18n.tr("Regular headings, body text, and controls")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.uiFontFamily
            searchable: true
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("ui", value)

            SettingsSearchAnchor {
                target: uiFontSelect
                anchorId: "theme.section.fonts"
            }
        }

        PreferenceSelect {
            label: I18n.tr("Monospace font")
            subtext: I18n.tr("Commands, paths, and technical information")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.monoFontFamily
            searchable: true
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("mono", value)
        }

        PreferenceSelect {
            label: I18n.tr("Numeric font")
            subtext: I18n.tr("Time, percentages, and system values")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.numericFontFamily
            searchable: true
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("numeric", value)
        }

        PreferenceSelect {
            label: I18n.tr("Expressive font")
            subtext: I18n.tr("Expressive visual components such as weather")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.expressiveFontFamily
            searchable: true
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("expressive", value)
        }

        PreferenceSelect {
            label: I18n.tr("Text renderer")
            subtext: I18n.tr("Rasterizer for UI text (changes apply immediately)")
            model: [
                {
                    "value": "native",
                    "label": I18n.tr("Native (FreeType)")
                },
                {
                    "value": "curve",
                    "label": I18n.tr("Curve (GPU Vector)")
                },
                {
                    "value": "qt",
                    "label": I18n.tr("Qt (Distance Field)")
                }
            ]
            currentValue: PersonalizationConfig.fontRenderType
            searchable: false
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontRenderType(value)
        }

        PreferenceSelect {
            label: I18n.tr("Font hinting")
            subtext: I18n.tr("Grid fitting for native text rendering")
            model: [
                {
                    "value": "default",
                    "label": I18n.tr("Default (Fontconfig)")
                },
                {
                    "value": "vertical",
                    "label": I18n.tr("Slight (Vertical)")
                },
                {
                    "value": "none",
                    "label": I18n.tr("None (Smooth)")
                }
            ]
            currentValue: PersonalizationConfig.fontHinting
            searchable: false
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontHinting(value)
        }

        PreferenceSelect {
            last: true
            label: I18n.tr("UI font weight")
            subtext: I18n.tr("Adjust stroke thickness for regular interface text")
            model: [
                {
                    "value": "regular",
                    "label": I18n.tr("Regular (Default)")
                },
                {
                    "value": "medium",
                    "label": I18n.tr("Medium (Thicker)")
                }
            ]
            currentValue: PersonalizationConfig.fontUiWeight
            searchable: false
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontUiWeight(value)
        }

        // Browser theme sync (Chrome M3 & Firefox)
        PreferenceHeader {
            text: "浏览器主题同步"
        }

        ConnectedRect {
            id: browserSyncCard
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: browserSyncCol.implicitHeight + NexusStyle.padding.medium * 2

            property string syncStatusText: ""
            property bool policyAuthorized: false

            function checkPolicyStatus() {
                chromePolicyCheck.running = true;
            }

            Component.onCompleted: checkPolicyStatus()

            Process {
                id: chromePolicyCheck
                command: ["bash", "-c", "test -w /etc/opt/chrome/policies/managed/nyxuri-theme.json || test -w /etc/opt/edge/policies/managed/nyxuri-theme.json || test -w /etc/brave/policies/managed/nyxuri-theme.json || test -w /etc/chromium/policies/managed/nyxuri-theme.json"]
                onExited: (exitCode) => {
                    browserSyncCard.policyAuthorized = (exitCode === 0);
                }
            }

            Process {
                id: chromeSyncProcess
                command: ["python3", Quickshell.env("HOME") + "/.config/nyxuri/templates/sync-chrome-m3.py"]
                onExited: (exitCode) => {
                    browserSyncCard.checkPolicyStatus();
                    browserSyncCard.syncStatusText = exitCode === 0
                        ? "已同步 Chrome M3 扩展配色（在 chrome://extensions 或重启 Chrome 后生效）"
                        : "同步 Chrome M3 扩展失败";
                }
            }

            Process {
                id: chromePolicyProcess
                onExited: (exitCode) => {
                    browserSyncCard.checkPolicyStatus();
                    if (exitCode === 0) {
                        chromeSyncProcess.running = true;
                        browserSyncCard.syncStatusText = "已开启全量动态策略，请将浏览器主题设为「默认」并重启一次";
                    } else {
                        browserSyncCard.syncStatusText = "授权已取消或失败";
                    }
                }
            }

            ColumnLayout {
                id: browserSyncCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.small

                SettingsRow {
                    Layout.fillWidth: true
                    iconName: "public"
                    title: "Chromium 系浏览器同步 (Chrome / Edge / Brave)"
                    supportingText: (browserSyncCard.policyAuthorized ? "全量取色状态：已授权" : "全量取色状态：未授权") + " · 扩展目录 ~/.local/share/nyxuri/chrome-m3-theme"
                    trailing: RowLayout {
                        spacing: 8
                        ActionButton {
                            text: "立即同步"
                            filled: true
                            onClicked: chromeSyncProcess.running = true
                        }
                        ActionButton {
                            text: browserSyncCard.policyAuthorized ? "已授权" : "授权全量取色"
                            onClicked: {
                                const user = Quickshell.env("USER") || "starwhite";
                                const dirs = "/etc/opt/chrome/policies/managed /etc/opt/edge/policies/managed /etc/brave/policies/managed /etc/chromium/policies/managed";
                                const cmd = "for d in " + dirs + "; do mkdir -p \"$d\" && echo '{\"BrowserThemeColor\": \"#ffb778\"}' > \"$d/nyxuri-theme.json\" && chown " + user + ":" + user + " \"$d/nyxuri-theme.json\"; done";
                                chromePolicyProcess.command = ["pkexec", "bash", "-c", cmd];
                                chromePolicyProcess.running = true;
                            }
                        }
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    iconName: "local_fire_department"
                    title: "Firefox Material You 同步 (browser_m3)"
                    supportingText: "同步 userChrome.css / userContent.css 到 Firefox 配置"
                    trailing: StyledSwitch {
                        checked: PersonalizationConfig.isMatugenTemplateEnabled("browser_m3")
                        onToggled: ThemeService.setMatugenTemplateEnabled("browser_m3", checked)
                    }
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: browserSyncCard.syncStatusText.length > 0
                    tone: "info"
                    message: browserSyncCard.syncStatusText
                }
            }

        }

        // Matugen template generation
        PreferenceHeader {
            text: I18n.tr("Matugen template generation")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: TemplateService.error !== ""
            tone: "error"
            message: TemplateService.error
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: !templateAddWindow.windowVisible && TemplateService.operationError !== ""
            tone: "error"
            message: TemplateService.operationError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ThemeService.generationError !== "" || TemplateService.mirrorError !== ""
            tone: "error"
            message: ThemeService.generationError !== "" ? I18n.tr("Failed to generate Matugen colors") : I18n.tr("Failed to write the Noctalia palette mirror")
            PopupToolTip {
                extraVisibleCondition: errorHover.hovered
                text: ThemeService.generationError || TemplateService.mirrorError
            }
            HoverHandler {
                id: errorHover
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: TemplateService.paletteError !== ""
            tone: "error"
            message: I18n.tr("Unable to read the generated palette")
            PopupToolTip {
                extraVisibleCondition: paletteErrorHover.hovered
                text: TemplateService.paletteError
            }
            HoverHandler {
                id: paletteErrorHover
            }
        }

        ConnectedRect {
            id: templateCard

            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: templateColumn.implicitHeight + NexusStyle.padding.medium * 2

            SettingsSearchAnchor {
                target: templateCard
                anchorId: "theme.section.matugen-template-generation"
            }

            ColumnLayout {
                id: templateColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.small

                Item {
                    Layout.fillWidth: true
                    implicitHeight: templateActions.implicitHeight

                    InlineBusyIndicator {
                        anchors.right: templateActions.left
                        anchors.rightMargin: NexusStyle.padding.extraSmall
                        anchors.verticalCenter: parent.verticalCenter
                        width: implicitWidth
                        height: implicitHeight
                        busy: ThemeService.generating && ThemeService.generationTemplateId === ""
                    }

                    RowLayout {
                        id: templateActions

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        IconButton {
                            iconName: "refresh"
                            tooltipText: I18n.tr("Refresh templates")
                            onClicked: TemplateService.refresh()
                        }

                        ActionButton {
                            text: I18n.tr("Add")
                            iconName: "add"
                            enabled: !TemplateService.busy && PersonalizationConfig.ready
                            onClicked: templateAddWindow.showWindow()
                        }
                    }
                }

                Repeater {
                    model: TemplateService.templates

                    SettingsRow {
                        id: templateRow

                        required property var modelData

                        readonly property string renderError: String(TemplateService.renderErrors[modelData.id] || "")

                        Layout.fillWidth: true
                        iconName: (modelData.valid && renderError === "") ? modelData.icon : "error"
                        title: modelData.title
                        supportingText: renderError !== "" ? renderError : !modelData.valid ? modelData.error : modelData.origin === "user" ? I18n.tr("User templates") : ""

                        trailing: Item {
                            implicitWidth: templateRowActions.implicitWidth
                            implicitHeight: templateRowActions.implicitHeight

                            InlineBusyIndicator {
                                anchors.right: templateRowActions.left
                                anchors.rightMargin: NexusStyle.padding.extraSmall
                                anchors.verticalCenter: parent.verticalCenter
                                width: implicitWidth
                                height: implicitHeight
                                busy: templateRow.modelData.valid && ThemeService.generating && ThemeService.generationTemplateId === templateRow.modelData.id
                            }

                            RowLayout {
                                id: templateRowActions

                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter

                                Loader {
                                    visible: templateRow.modelData.hasPostHook
                                    active: visible
                                    Layout.preferredWidth: visible ? NexusStyle.icon.large : 0
                                    Layout.preferredHeight: visible ? NexusStyle.icon.large : 0

                                    sourceComponent: Item {
                                        implicitWidth: NexusStyle.icon.large
                                        implicitHeight: NexusStyle.icon.large
                                        Accessible.role: Accessible.StaticText
                                        Accessible.name: I18n.tr("Run after each generation: %1").arg(templateRow.modelData.postHook)

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: "terminal"
                                            iconSize: NexusStyle.icon.medium
                                            color: Appearance.m3colors.m3onSurfaceVariant
                                        }
                                        HoverHandler {
                                            id: hookHover
                                        }
                                        PopupToolTip {
                                            extraVisibleCondition: hookHover.hovered
                                            text: I18n.tr("Run after each generation:\n%1").arg(templateRow.modelData.postHook)
                                        }
                                    }
                                }

                                Loader {
                                    visible: templateRow.modelData.origin === "user"
                                    active: visible

                                    sourceComponent: IconButton {
                                        iconName: "folder_open"
                                        tooltipText: I18n.tr("Open template location") + "\n" + templateRow.modelData.inputPath + "\n" + I18n.tr("Output: %1").arg(templateRow.modelData.outputPath)
                                        onClicked: TemplateService.openLocation(templateRow.modelData)
                                    }
                                }

                                Loader {
                                    visible: templateRow.modelData.origin === "user"
                                    active: visible

                                    sourceComponent: IconButton {
                                        iconName: "delete"
                                        tooltipText: I18n.tr("Delete template")
                                        enabled: !TemplateService.busy && !ThemeService.generating && PersonalizationConfig.ready
                                        onClicked: root.requestTemplateDeletion(templateRow.modelData)
                                    }
                                }

                                StyledSwitch {
                                    enabled: templateRow.modelData.valid && !ThemeService.generating && !TemplateService.busy && PersonalizationConfig.ready
                                    checked: templateRow.modelData.valid && PersonalizationConfig.isMatugenTemplateEnabled(templateRow.modelData.id)
                                    Accessible.name: I18n.tr("Enable the %1 Matugen template").arg(templateRow.modelData.title)
                                    onToggled: ThemeService.setMatugenTemplateEnabled(templateRow.modelData.id, checked)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Non-visual children live inside the content column (NexusPageBase
        // takes a single Item; children on the page root are a type error
        // that kills the whole page — 2026-10-25 lesson).
        Item {
            id: templateAddWindow

            property bool requested: false
            readonly property bool windowVisible: templateAddLoader.item ? templateAddLoader.item.visible : false

            function showWindow() {
                requested = true;
                if (templateAddLoader.item)
                    templateAddLoader.item.showWindow();
            }

            function dismiss() {
                if (templateAddLoader.item)
                    templateAddLoader.item.dismiss();
                requested = false;
            }

            LazyLoader {
                id: templateAddLoader

                active: templateAddWindow.requested
                onItemChanged: {
                    if (item && templateAddWindow.requested)
                        item.showWindow();
                }

                MatugenTemplateAddWindow {
                    parentModal: root.parentModal
                    onVisibleChanged: {
                        if (!visible)
                            Qt.callLater(() => {
                                templateAddWindow.requested = false;
                            });
                    }
                }
            }
        }

        MaterialDialog {
            id: templateDialog

            anchors.centerIn: Overlay.overlay
            width: Math.min(480, root.width - 32)
            dialogTitle: root.pendingDeleteTemplate ? I18n.tr("Delete “%1”?").arg(root.pendingDeleteTemplate.title) : ""
            messageText: I18n.tr("Delete the template and its registration. Keep generated output files.")
            onClosed: root.pendingDeleteTemplate = null
            actionsComponent: Component {
                RowLayout {
                    Item {
                        Layout.fillWidth: true
                    }

                    ActionButton {
                        text: I18n.tr("Cancel")
                        onClicked: templateDialog.close()
                    }

                    ActionButton {
                        text: I18n.tr("Delete")
                        enabled: !TemplateService.busy && !ThemeService.generating && PersonalizationConfig.ready
                        onClicked: {
                            if (root.pendingDeleteTemplate)
                                TemplateService.remove(root.pendingDeleteTemplate.id);
                            templateDialog.close();
                        }
                    }
                }
            }
        }
    }
}
