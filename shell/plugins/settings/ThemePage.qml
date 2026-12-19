pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Theme page (M3 Expressive rebuild): Light/Dark preview cards with zero
// hardcoded hex values, dynamic color scheme extraction & M3ButtonGroup
// selector, Phase 5 Interface & Motion variant knobs (density, corner radius,
// motion scheme, reduced motion), transparency/blur, super key, lock screen,
// cursor/icon themes, fonts, and matugen templates.
NexusPageBase {
    id: root

    title: I18n.tr("Theme")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property var pendingDeleteTemplate: null
    property string activeTab: "appearance"

    readonly property var densityOptions: [
        { "value": 0.85, "label": I18n.tr("Compact") },
        { "value": 1.0, "label": I18n.tr("Standard") },
        { "value": 1.1, "label": I18n.tr("Comfortable") }
    ]
    readonly property int selectedDensityIndex: {
        const current = PersonalizationConfig.shellDensityScale;
        let best = 1;
        let minDiff = 99;
        for (let i = 0; i < root.densityOptions.length; ++i) {
            const diff = Math.abs(current - root.densityOptions[i].value);
            if (diff < minDiff) {
                minDiff = diff;
                best = i;
            }
        }
        return best;
    }

    readonly property var motionSchemeOptions: [
        { "value": "expressive", "label": I18n.tr("Expressive") },
        { "value": "standard", "label": I18n.tr("Standard") }
    ]
    readonly property int selectedMotionIndex: PersonalizationConfig.shellMotionScheme === "standard" ? 1 : 0

    readonly property var tabOptions: [
        { "label": I18n.tr("Appearance"), "icon": "palette", "value": "appearance" },
        { "label": I18n.tr("Templates"), "icon": "dashboard_customize", "value": "templates" }
    ]

    readonly property var schemeRow1: PersonalizationConfig.matugenSchemes.slice(0, 5)
    readonly property var schemeRow2: PersonalizationConfig.matugenSchemes.slice(5, 9)

    function indexInList(list, value) {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id === "theme.section.matugen-template-generation")
            root.activeTab = "templates";
        else if (id.indexOf("theme.section.") === 0)
            root.activeTab = "appearance";
    }

    function requestTemplateDeletion(template) {
        root.pendingDeleteTemplate = template;
        templateDialog.open();
    }

    readonly property bool cursorSetupNeeded: CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)
    readonly property bool effectsSetupNeeded: CompositorDriver.hasConfigFeature("effects") && CompositorDriver.configState("effects") !== "ready" && (CompositorDriver.configState("effects") !== "loading" || CompositorDriver.configFeatureError.length > 0)

    function closeChildWindows() {
        if (templatesTabLoader.item)
            templatesTabLoader.item.closeChildWindows();
        templateDialog.close();
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        CompositorDriver.refreshConfig();
        deferredThemeScanTimer.start();
    }

    Component.onDestruction: deferredThemeScanTimer.stop()

    component PreviewSegmentGroup: Item {
        id: previewGroup

        property bool selected: false
        property bool darkPreview: false
        property color normalFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.36, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        property color selectedFill: M3Tokens.color.m3primary
        property color checkColor: M3Tokens.color.m3onPrimary

        implicitWidth: M3Tokens.dp(260)
        implicitHeight: M3Tokens.dp(34)

        readonly property real gap: M3Tokens.dp(3)
        readonly property real segmentHeight: height
        readonly property real firstWidth: Math.round(width * 0.315)
        readonly property real middleWidth: Math.round(width * 0.34)
        readonly property real lastWidth: width - firstWidth - middleWidth - gap * 2

        Rectangle {
            x: 0
            y: 0
            width: previewGroup.firstWidth
            height: previewGroup.segmentHeight
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.selected ? previewGroup.selectedFill : previewGroup.normalFill
            opacity: previewGroup.selected ? 1 : 0.82
            antialiasing: true

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: M3Tokens.dp(16)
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
            radius: M3Tokens.shape.extraSmall
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.middleWidth + previewGroup.gap * 2
            y: 0
            width: previewGroup.lastWidth
            height: previewGroup.segmentHeight
            topLeftRadius: M3Tokens.shape.extraSmall
            bottomLeftRadius: M3Tokens.shape.extraSmall
            topRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }
    }

    component ThemePreviewCard: M3Surface {
        id: themeCard

        required property string mode
        required property string title
        property bool darkPreview: false
        readonly property bool active: PersonalizationConfig.themeMode === mode
        readonly property color selectedAccent: M3Tokens.color.m3primary
        readonly property color selectedOnAccent: M3Tokens.color.m3onPrimary
        readonly property color previewSurface: darkPreview ? Qt.hsla(0.75, 0.04, 0.17, 1) : Qt.hsla(0.95, 0.12, 0.98, 1)
        readonly property color avatarFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.52, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        readonly property color placeholderFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.55, 1) : Qt.hsla(0.75, 0.04, 0.86, 1)
        readonly property color placeholderAltFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.45, 1) : Qt.hsla(0.75, 0.04, 0.82, 1)
        readonly property color waveFill: active ? selectedAccent : (darkPreview ? Qt.hsla(0.75, 0.04, 0.54, 1) : Qt.hsla(0.75, 0.04, 0.80, 1))
        readonly property color trackFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.42, 1) : Qt.hsla(0.75, 0.04, 0.83, 1)
        readonly property color labelText: active ? selectedOnAccent : M3Tokens.color.m3onSurface

        signal clicked

        Layout.preferredWidth: M3Tokens.dp(288)
        Layout.preferredHeight: M3Tokens.dp(184)
        Layout.fillWidth: true
        surfaceColor: active ? selectedAccent : M3Tokens.color.m3surfaceContainer
        radius: cardMouse.pressed ? M3Tokens.shape.medium : M3Tokens.shape.largeIncreased
        scale: cardMouse.pressed ? 0.985 : 1

        Behavior on scale {
            M3SpatialAnim {
                speed: M3Motion.fast
            }
        }

        M3StateLayer {
            id: cardState
            anchors.fill: parent
            color: themeCard.active ? themeCard.selectedOnAccent : M3Tokens.color.m3onSurface
            hovered: cardMouse.containsMouse
            pressed: cardMouse.pressed
        }

        StyledText {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: M3Tokens.dp(36)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: themeCard.title
            color: themeCard.labelText
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(themeCard.active ? M3Tokens.type.emphasized.labelLarge.size : M3Tokens.type.baseline.labelLarge.size)
            font.weight: themeCard.active ? M3Tokens.type.emphasized.labelLarge.weight : M3Tokens.type.baseline.labelLarge.weight
        }

        Rectangle {
            id: previewPane

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            anchors.topMargin: M3Tokens.padding.medium
            anchors.bottomMargin: M3Tokens.dp(38)
            radius: M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.medium)
            color: themeCard.previewSurface

            Rectangle {
                x: M3Tokens.dp(14)
                y: M3Tokens.dp(12)
                width: M3Tokens.dp(44)
                height: M3Tokens.dp(44)
                radius: width / 2
                color: themeCard.avatarFill
            }

            Column {
                x: M3Tokens.dp(68)
                y: M3Tokens.dp(16)
                spacing: M3Tokens.spacing.small

                Rectangle {
                    width: Math.min(M3Tokens.dp(154), previewPane.width - M3Tokens.dp(88))
                    height: M3Tokens.dp(16)
                    radius: M3Tokens.shape.extraSmall
                    color: themeCard.placeholderFill
                }

                Rectangle {
                    width: Math.min(M3Tokens.dp(120), previewPane.width - M3Tokens.dp(112))
                    height: M3Tokens.dp(14)
                    radius: M3Tokens.shape.extraSmall
                    color: themeCard.placeholderAltFill
                }
            }

            MiniMaterialWaveLine {
                x: M3Tokens.dp(16)
                y: M3Tokens.dp(64)
                width: previewPane.width - M3Tokens.dp(32)
                height: M3Tokens.dp(18)
                waveColor: themeCard.waveFill
                trackColor: themeCard.trackFill
                trackOpacity: themeCard.darkPreview ? 0.42 : 0.54
                wavePortion: 0.72
                phaseDuration: 1600
                flowing: themeCard.active && root.presentationActive && !root.flickable.moving && !M3Motion.reducedMotion
                endDotColor: themeCard.waveFill
            }

            PreviewSegmentGroup {
                x: M3Tokens.dp(12)
                y: previewPane.height - height - M3Tokens.dp(8)
                width: previewPane.width - M3Tokens.dp(24)
                height: M3Tokens.dp(32)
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
            onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)
            onReleased: cardState.finishRipple()
            onCanceled: cardState.clearRipple()
            onClicked: themeCard.clicked()
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.spacing.medium

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        Timer {
            id: deferredThemeScanTimer
            interval: 250
            repeat: false
            onTriggered: IconThemeService.ensureAvailableThemes()
        }

        // Sub-tab switcher (M3E Connected ButtonGroup): Appearance | Templates
        M3ButtonGroup {
            id: themeTabBar

            Layout.topMargin: M3Tokens.padding.extraSmall
            Layout.alignment: Qt.AlignLeft
            variant: "connected"
            size: "s"
            buttonVariant: "tonal"
            selectionMode: "single"
            selectionRequired: true
            selectedIndex: root.activeTab === "templates" ? 1 : 0
            model: root.tabOptions
            onItemClicked: idx => {
                const next = root.tabOptions[idx].value;
                if (next !== "templates" && templatesTabLoader.item)
                    templatesTabLoader.item.dismissAddForm();
                root.activeTab = next;
            }
        }

        ColumnLayout {
            id: appearanceTab

            visible: root.activeTab === "appearance"
            Layout.fillWidth: true
            spacing: M3Tokens.dp(2)

            // Cursor integration gate (compositors that support managed cursor config).
            Loader {
                Layout.fillWidth: true
                active: root.cursorSetupNeeded
                visible: active
                sourceComponent: CompositorSetupPrompt {
                    title: I18n.tr("Cursor integration")
                    description: I18n.tr("Create or connect the Nyxuri cursor configuration.")
                    compositorLabel: CompositorDriver.compositorLabel
                    integrationState: CompositorDriver.configState("cursor")
                    busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "cursor"
                    blocked: CompositorDriver.configBusy
                    error: CompositorDriver.configFeatureError
                    onSetupRequested: CompositorDriver.setupConfig("cursor")
                }
            }

            // Theme mode preview pair — the page's visual anchor.
            RowLayout {
                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.bottomMargin: M3Tokens.padding.small
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.medium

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
                implicitHeight: Math.max(M3Tokens.dp(72), extractRow.implicitHeight + M3Tokens.padding.medium * 2)

                SettingsSearchAnchor {
                    target: wallpaperExtractCard
                    anchorId: "theme.section.matugen-extract"
                }

                RowLayout {
                    id: extractRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.large

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        text: "palette"
                        iconSize: M3Tokens.size.iconM
                        fill: 1
                        color: M3Tokens.color.m3primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: M3Tokens.dp(2)

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Extract M3 colors from wallpaper")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                            font.weight: M3Tokens.type.baseline.bodyLarge.weight
                            color: M3Tokens.color.m3onSurface
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            color: M3Tokens.color.m3onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }

                    M3Button {
                        Layout.alignment: Qt.AlignVCenter
                        size: "s"
                        variant: "filled"
                        icon: ColorExtractionService.generating ? "sync" : "colorize"
                        text: ColorExtractionService.generating ? I18n.tr("Extracting...") : I18n.tr("Extract now")
                        enabled: !ColorExtractionService.generating
                        onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
                    }
                }
            }

            ConnectedRect {
                id: schemeRow

                first: false
                last: true
                Layout.fillWidth: true
                implicitHeight: schemeColumn.implicitHeight + M3Tokens.padding.medium * 2

                SettingsSearchAnchor {
                    target: schemeRow
                    anchorId: "theme.section.matugen-color-scheme"
                }

                ColumnLayout {
                    id: schemeColumn

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    M3ButtonGroup {
                        Layout.alignment: Qt.AlignLeft
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.schemeRow1
                        selectedIndex: root.indexInList(root.schemeRow1, PersonalizationConfig.matugenScheme)
                        onItemClicked: idx => ThemeService.setMatugenScheme(root.schemeRow1[idx].value)
                    }

                    M3ButtonGroup {
                        Layout.alignment: Qt.AlignLeft
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.schemeRow2
                        selectedIndex: root.indexInList(root.schemeRow2, PersonalizationConfig.matugenScheme)
                        onItemClicked: idx => ThemeService.setMatugenScheme(root.schemeRow2[idx].value)
                    }
                }
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                visible: ColorExtractionService.generationError !== ""
                tone: "error"
                message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
            }

            // Phase 5: M3 Expressive orthogonal variant knobs
            PreferenceHeader {
                text: I18n.tr("Interface & motion")
            }

            ConnectedRect {
                id: m3eDensityRow

                first: true
                last: false
                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(64), densityRowLayout.implicitHeight + M3Tokens.padding.medium * 2)

                SettingsSearchAnchor {
                    target: m3eDensityRow
                    anchorId: "theme.section.m3-expressive"
                }

                RowLayout {
                    id: densityRowLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.large

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.dp(2)

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Interface density")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                            color: M3Tokens.color.m3onSurface
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Adjust spacing and control scale across M3 surfaces")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            color: M3Tokens.color.m3onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }

                    M3ButtonGroup {
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.densityOptions
                        selectedIndex: root.selectedDensityIndex
                        onItemClicked: idx => PersonalizationConfig.setShellDensityScale(root.densityOptions[idx].value, true)
                    }
                }
            }

            ConnectedRect {
                first: false
                last: false
                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(64), motionRowLayout.implicitHeight + M3Tokens.padding.medium * 2)

                RowLayout {
                    id: motionRowLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.large

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.dp(2)

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Motion style")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                            color: M3Tokens.color.m3onSurface
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: I18n.tr("Expressive uses bouncy springs; Standard stays subtle")
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            color: M3Tokens.color.m3onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }

                    M3ButtonGroup {
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.motionSchemeOptions
                        selectedIndex: root.selectedMotionIndex
                        onItemClicked: idx => PersonalizationConfig.setShellMotionScheme(root.motionSchemeOptions[idx].value)
                    }
                }
            }

            PreferenceToggle {
                last: true
                icon: "motion_photos_off"
                text: I18n.tr("Reduce motion")
                subtext: I18n.tr("Use subtle fades instead of spring motion")
                checked: PersonalizationConfig.shellReducedMotion
                onToggled: PersonalizationConfig.setShellReducedMotion(checked)
            }

            // Transparency and blur
            PreferenceHeader {
                text: I18n.tr("Transparency and blur")
            }

            Loader {
                Layout.fillWidth: true
                active: root.effectsSetupNeeded
                visible: active
                sourceComponent: CompositorSetupPrompt {
                    title: I18n.tr("Background effects")
                    description: I18n.tr("Create or connect the Nyxuri X-Ray rules.")
                    compositorLabel: CompositorDriver.compositorLabel
                    integrationState: CompositorDriver.configState("effects")
                    busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "effects"
                    blocked: CompositorDriver.configBusy
                    error: CompositorDriver.configFeatureError
                    onSetupRequested: CompositorDriver.setupConfig("effects")
                }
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

            // Shape & surface contrast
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
                implicitHeight: cursorSelect.height + M3Tokens.padding.medium * 2

                SettingsSearchAnchor {
                    target: cursorThemeRow
                    anchorId: "theme.section.cursor-theme"
                }

                CursorThemeSelect {
                    id: cursorSelect

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    height: M3Tokens.dp(58)
                    cursorThemes: IconThemeService.availableCursorThemes
                    currentCursorTheme: PersonalizationConfig.cursorTheme
                    onAccepted: value => IconThemeService.setCursorTheme(value)
                }
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                visible: IconThemeService.cursorLastError !== ""
                tone: "error"
                message: IconThemeService.cursorLastError
            }

            PreferenceSlider {
                enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
                label: I18n.tr("Cursor size")
                valueLabel: Math.round(PersonalizationConfig.cursorSize) + " " + I18n.tr("pixels")
                value: PersonalizationConfig.cursorSize
                from: 12
                to: 128
                stepSize: 1
                onMoved: value => IconThemeService.setCursorSize(Math.round(value), false)
                onCommitted: value => IconThemeService.setCursorSize(Math.round(value), true)
            }

            PreferenceToggle {
                enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
                text: I18n.tr("Hide while typing")
                checked: PersonalizationConfig.cursorHideWhenTyping
                onToggled: IconThemeService.setCursorHideWhenTyping(checked)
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
                onMoved: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), false)
                onCommitted: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), true)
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
                model: IconThemeService.availableIconThemes
                currentValue: PersonalizationConfig.iconTheme
                inputRegionService: PopupInputRegionService
                onSelected: value => IconThemeService.setIconTheme(value)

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
                    { "value": "native", "label": I18n.tr("Native (FreeType)") },
                    { "value": "curve", "label": I18n.tr("Curve (GPU Vector)") },
                    { "value": "qt", "label": I18n.tr("Qt (Distance Field)") }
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
                    { "value": "default", "label": I18n.tr("Default (Fontconfig)") },
                    { "value": "vertical", "label": I18n.tr("Slight (Vertical)") },
                    { "value": "none", "label": I18n.tr("None (Smooth)") }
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
                    { "value": "regular", "label": I18n.tr("Regular (Default)") },
                    { "value": "medium", "label": I18n.tr("Medium (Thicker)") }
                ]
                currentValue: PersonalizationConfig.fontUiWeight
                searchable: false
                inputRegionService: PopupInputRegionService
                onSelected: value => PersonalizationConfig.setFontUiWeight(value)
            }
        }

        // Templates sub-tab (lazy-loaded so opening Appearance skips TemplateGridSection).
        SettingsSearchAnchor {
            target: templatesTabLoader
            anchorId: "theme.section.matugen-template-generation"
        }

        Loader {
            id: templatesTabLoader

            active: root.activeTab === "templates"
            visible: active
            Layout.fillWidth: true
            sourceComponent: ColumnLayout {
                id: templatesTab

                spacing: M3Tokens.spacing.medium

                function dismissAddForm() {
                    templateGridSection.dismissAddForm();
                }

                function closeChildWindows() {
                    templateGridSection.closeChildWindows();
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: TemplateService.error !== ""
                    tone: "error"
                    message: TemplateService.error
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: TemplateService.paletteError !== ""
                    tone: "error"
                    message: I18n.tr("Unable to read the generated palette") + ": " + TemplateService.paletteError
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: TemplateService.mirrorError !== ""
                    tone: "error"
                    message: I18n.tr("Failed to write the Noctalia palette mirror") + ": " + TemplateService.mirrorError
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: ColorExtractionService.generationError !== ""
                    tone: "error"
                    message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    visible: !templateGridSection.addExpanded && TemplateService.operationError !== ""
                    tone: "error"
                    message: TemplateService.operationError
                }

                TemplateGridSection {
                    id: templateGridSection

                    parentModal: root.parentModal
                    onDeleteRequested: template => root.requestTemplateDeletion(template)
                }
            }
        }

        MaterialDialog {
            id: templateDialog

            anchors.centerIn: Overlay.overlay
            width: Math.min(M3Tokens.dp(480), root.width - M3Tokens.padding.extraLargeIncreased)
            dialogTitle: root.pendingDeleteTemplate ? I18n.tr("Delete “%1”?").arg(root.pendingDeleteTemplate.title) : ""
            messageText: I18n.tr("Delete the template and its registration. Keep generated output files.")
            onClosed: root.pendingDeleteTemplate = null
            actionsComponent: Component {
                RowLayout {
                    spacing: M3Tokens.spacing.small

                    Item {
                        Layout.fillWidth: true
                    }

                    M3Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: templateDialog.close()
                    }

                    M3Button {
                        size: "s"
                        variant: "filled"
                        text: I18n.tr("Delete")
                        enabled: !TemplateService.busy && PersonalizationConfig.ready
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
