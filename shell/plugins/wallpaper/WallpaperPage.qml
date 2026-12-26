pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Wallpaper page (M3 rebuild): NexusPageBase scaffold. The preview heroes,
// cycle/fill/transition button groups and the Bézier easing editor stay
// custom (visual assets); every standard row — per-monitor toggles, output
// selectors, parallax switches and sliders, overview image-effect sliders —
// is an M1 atom. Wallpaper truth stays with WallpaperService +
// PersonalizationConfig; nothing here writes config directly.
NexusPageBase {
    id: root

    title: I18n.tr("Wallpaper")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property string selectedDesktopOutput: ""
    property string selectedOverviewOutput: ""
    property real fillModeGroupRestingWidth: 0

    readonly property bool sharedTransitionParametersEnabled: PersonalizationConfig.wallpaperTransitionType !== "none"
    readonly property var outputOptions: {
        const result = [({
                    "value": "",
                    "label": I18n.tr("Global")
                })];
        for (let index = 0; index < Quickshell.screens.length; index += 1) {
            const name = String(Quickshell.screens[index].name);
            result.push({
                "value": name,
                "label": name
            });
        }
        return result;
    }
    readonly property string currentWallpaperPath: WallpaperService.wallpaperForScreen(selectedDesktopOutput)
    readonly property string currentOverviewPath: WallpaperService.overviewWallpaperForScreen(selectedOverviewOutput)
    readonly property bool currentWallpaperIsColor: WallpaperService.isColorSource(currentWallpaperPath)
    readonly property bool currentWallpaperIsImage: WallpaperService.isImagePath(currentWallpaperPath)
    readonly property string currentDesktopFillMode: selectedDesktopOutput !== "" ? PersonalizationConfig.monitorFillMode(selectedDesktopOutput) : PersonalizationConfig.wallpaperFillMode
    readonly property bool panoramaSelected: currentDesktopFillMode === "panorama"
    readonly property real effectivePreferredScale: panoramaSelected ? 1 : PersonalizationConfig.parallaxPreferredScale
    readonly property bool preferredScaleControlEnabled: !panoramaSelected
    readonly property var desktopFillModeOptions: PersonalizationConfig.desktopFillModes.map(option => ({
                "value": option.value,
                "label": option.label,
                "enabled": true
            }))

    Component.onCompleted: WallpaperService.refreshOverviewBackdropRule()

    function chooseWallpaperFile() {
        const base = root.currentWallpaperIsImage ? WallpaperService.parentFolder(root.currentWallpaperPath) : PersonalizationConfig.wallpaperFolder;
        wallpaperFileBrowser.openAt(base || PersonalizationConfig.wallpaperFolder);
    }

    function chooseWallpaperColor() {
        wallpaperColorPicker.showFor("desktop", root.selectedDesktopOutput);
    }

    function closeChildWindows() {
        wallpaperFileBrowser.dismiss();
        wallpaperColorPicker.close();
        overviewFileBrowser.dismiss();
        overviewColorPicker.close();
        bezierCurveLayerEditor.dismiss();
    }

    function chooseOverviewFile() {
        const source = root.currentOverviewPath;
        const base = WallpaperService.isImagePath(source) ? WallpaperService.parentFolder(source) : PersonalizationConfig.wallpaperFolder;
        overviewFileBrowser.openAt(base || PersonalizationConfig.wallpaperFolder);
    }

    function chooseOverviewColor() {
        overviewColorPicker.showFor("overview", root.selectedOverviewOutput);
    }

    component LazyFileBrowser: Item {
        id: browserProxy

        property var parentModal: null
        property string startPath: ""
        property bool _requested: false
        property string _pendingPath: ""

        signal fileSelected(string path)
        signal folderSelected(string path)

        function openAt(path) {
            _pendingPath = String(path || "");
            _requested = true;
            if (browserLoader.item) {
                const target = _pendingPath;
                _pendingPath = "";
                browserLoader.item.openAt(target);
            }
        }

        function dismiss() {
            _pendingPath = "";
            if (browserLoader.item)
                browserLoader.item.dismiss();
            _requested = false;
        }

        LazyLoader {
            id: browserLoader

            active: browserProxy._requested
            onItemChanged: {
                if (item && browserProxy._requested) {
                    const target = browserProxy._pendingPath;
                    browserProxy._pendingPath = "";
                    item.openAt(target);
                }
            }

            WallpaperFileBrowser {
                parentModal: browserProxy.parentModal
                startPath: browserProxy.startPath
                onFolderSelected: path => {
                    browserProxy.folderSelected(path);
                    Qt.callLater(() => {
                        browserProxy._requested = false;
                    });
                }
                onFileSelected: path => {
                    browserProxy.fileSelected(path);
                    Qt.callLater(() => {
                        browserProxy._requested = false;
                    });
                }
                onRejected: Qt.callLater(() => {
                    browserProxy._requested = false;
                })
                onVisibleChanged: {
                    if (!visible)
                        Qt.callLater(() => {
                            browserProxy._requested = false;
                        });
                }
            }
        }
    }

    component LazyColorPicker: Item {
        id: colorProxy

        property var parentModal: null
        property bool _requested: false
        property string _pendingTarget: ""
        property string _pendingOutput: ""

        function showFor(target, output) {
            _pendingTarget = String(target || "");
            _pendingOutput = String(output || "");
            _requested = true;
            if (colorLoader.item) {
                const targetArg = _pendingTarget;
                const outputArg = _pendingOutput;
                _pendingTarget = "";
                _pendingOutput = "";
                colorLoader.item.showFor(targetArg, outputArg);
                if (!colorLoader.item.shouldBeVisible)
                    Qt.callLater(() => {
                        colorProxy._requested = false;
                    });
            }
        }

        function close() {
            _pendingTarget = "";
            _pendingOutput = "";
            if (colorLoader.item)
                colorLoader.item.close();
            _requested = false;
        }

        LazyLoader {
            id: colorLoader

            active: colorProxy._requested
            onItemChanged: {
                if (item && colorProxy._requested) {
                    const targetArg = colorProxy._pendingTarget;
                    const outputArg = colorProxy._pendingOutput;
                    colorProxy._pendingTarget = "";
                    colorProxy._pendingOutput = "";
                    item.showFor(targetArg, outputArg);
                    if (!item.shouldBeVisible)
                        Qt.callLater(() => {
                            colorProxy._requested = false;
                        });
                }
            }

            WallpaperColorPicker {
                parentModal: colorProxy.parentModal
                onShouldBeVisibleChanged: {
                    if (!shouldBeVisible)
                        Qt.callLater(() => {
                            colorProxy._requested = false;
                        });
                }
            }
        }
    }

    component WallpaperPreview: Item {
        id: preview

        property string sourcePath: ""
        property bool actionsEnabled: true
        property bool paletteEnabled: true
        property string previewSource: ""
        readonly property bool sourceIsColor: WallpaperService.isColorSource(sourcePath)
        readonly property bool sourceIsImage: WallpaperService.isImagePath(sourcePath)

        signal chooseFile
        signal chooseColor
        signal clearWallpaper

        implicitWidth: 340
        implicitHeight: 200

        Rectangle {
            anchors.fill: parent
            radius: M3Tokens.shape.medium
            color: preview.sourceIsColor ? preview.sourcePath : M3Tokens.color.m3surfaceContainerHigh
        }

        WallpaperImageViewport {
            anchors.fill: parent
            anchors.margins: 1
            sourcePath: preview.previewSource || preview.sourcePath
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: previewMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }

        Rectangle {
            id: previewMask

            anchors.fill: parent
            anchors.margins: 1
            radius: M3Tokens.innerRadius(M3Tokens.shape.medium, 1)
            color: Appearance.m3colors.m3scrim
            visible: false
            layer.enabled: true
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "image"
            iconSize: 34
            color: Appearance.colors.colOnSurfaceVariant
            visible: preview.sourcePath === ""
        }

        WallpaperActions {
            anchors.fill: parent
            actionsEnabled: preview.actionsEnabled
            paletteEnabled: preview.paletteEnabled
            onChooseFile: preview.chooseFile()
            onChooseColor: preview.chooseColor()
            onClearWallpaper: preview.clearWallpaper()
        }
    }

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

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        CompositorSetupPrompt {
            Layout.fillWidth: true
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
            visible: CompositorDriver.hasConfigFeature("layer-rules") && CompositorDriver.overviewBackdropDetected === true && !CompositorDriver.configReady("layer-rules")
            message: I18n.tr("Overview is already configured outside Nyxuri")
        }

        // Current wallpaper
        PreferenceHeader {
            text: I18n.tr("Current wallpaper")
        }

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

        ConnectedRect {
            id: currentWallpaperCard

            first: true
            Layout.fillWidth: true
            implicitHeight: currentWallpaperColumn.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: currentWallpaperCard
                anchorId: "wallpaper.section.current-wallpaper"
            }

            ColumnLayout {
                id: currentWallpaperColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.padding.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.padding.large

                    WallpaperPreview {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 340
                        Layout.preferredHeight: 200
                        sourcePath: root.currentWallpaperPath
                        paletteEnabled: true
                        previewSource: WallpaperPaletteSession.previewForScreen("desktop", root.selectedDesktopOutput)
                        onChooseFile: root.chooseWallpaperFile()
                        onChooseColor: root.chooseWallpaperColor()
                        onClearWallpaper: WallpaperService.clearWallpaper(root.selectedDesktopOutput)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: M3Tokens.padding.medium

                        StyledText {
                            Layout.fillWidth: true
                            text: root.currentWallpaperPath !== "" ? WallpaperService.basename(root.currentWallpaperPath) : I18n.tr("No wallpaper selected")
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                            font.weight: M3Tokens.type.emphasized.titleLarge.weight
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideMiddle
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: WallpaperService.sourceKind(root.currentWallpaperPath) === "palette" ? WallpaperService.primaryColor(root.currentWallpaperPath) : root.currentWallpaperPath
                            color: M3Tokens.color.m3outline
                            font.family: M3Tokens.font.mono
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideMiddle
                            visible: root.currentWallpaperPath !== ""
                        }

                        M3.ButtonGroup {
                            Layout.alignment: Qt.AlignLeft
                            variant: "connected"
                            size: "s"
                            selectionMode: "none"
                            model: [({
                                        "value": "previous",
                                        "label": I18n.tr("Previous")
                                    }), ({
                                        "value": "random",
                                        "label": I18n.tr("Random")
                                    }), ({
                                        "value": "next",
                                        "label": I18n.tr("Next")
                                    })]
                            onItemClicked: idx => {
                                if (idx === 0)
                                    WallpaperService.cyclePrevious(root.selectedDesktopOutput);
                                else if (idx === 1)
                                    WallpaperService.cycleRandom(root.selectedDesktopOutput);
                                else if (idx === 2)
                                    WallpaperService.cycleNext(root.selectedDesktopOutput);
                            }
                        }
                    }
                }

                M3.ButtonGroup {
                    id: fillModeButtonGroup

                    Layout.alignment: Qt.AlignHCenter
                    variant: "connected"
                    size: "s"
                    selectionMode: "single"
                    selectionRequired: true
                    model: root.desktopFillModeOptions
                    selectedIndex: root.desktopFillModeOptions.findIndex(o => o.value === root.currentDesktopFillMode)
                    Component.onCompleted: root.fillModeGroupRestingWidth = implicitWidth
                    onItemClicked: idx => {
                        const opt = root.desktopFillModeOptions[idx];
                        if (opt)
                            WallpaperService.setWallpaperFillModeForScreen(root.selectedDesktopOutput, opt.value);
                    }
                }
            }
        }

        PreferenceToggle {
            text: I18n.tr("Per-monitor wallpapers")
            checked: PersonalizationConfig.perMonitorWallpaper
            onToggled: PersonalizationConfig.setPerMonitorWallpaper(checked)
        }

        PreferenceSelect {
            last: true
            label: I18n.tr("Output")
            model: root.outputOptions
            currentValue: root.selectedDesktopOutput
            inputRegionService: PopupInputRegionService
            onSelected: value => root.selectedDesktopOutput = value
        }

        // Transition
        PreferenceHeader {
            text: I18n.tr("Transition")
        }

        ConnectedRect {
            id: transitionTypeCard

            first: true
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
                spacing: M3Tokens.padding.small

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Transition type")
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                }

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: root.fillModeGroupRestingWidth > 0 ? root.fillModeGroupRestingWidth : implicitWidth
                    Layout.preferredHeight: transitionButtonColumn.implicitHeight

                    ColumnLayout {
                        id: transitionButtonColumn

                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: M3Tokens.padding.extraSmall

                        M3.ButtonGroup {
                            readonly property var items: PersonalizationConfig.transitionTypes.slice(0, 5)
                            Layout.alignment: Qt.AlignHCenter
                            variant: "connected"
                            size: "s"
                            selectionMode: "single"
                            selectionRequired: false
                            model: items
                            selectedIndex: items.findIndex(o => o.value === PersonalizationConfig.wallpaperTransitionType)
                            onItemClicked: idx => {
                                if (items[idx])
                                    WallpaperService.setWallpaperTransitionType(items[idx].value);
                            }
                        }

                        M3.ButtonGroup {
                            readonly property var items: PersonalizationConfig.transitionTypes.slice(5)
                            Layout.alignment: Qt.AlignHCenter
                            variant: "connected"
                            size: "s"
                            selectionMode: "single"
                            selectionRequired: false
                            model: items
                            selectedIndex: items.findIndex(o => o.value === PersonalizationConfig.wallpaperTransitionType)
                            onItemClicked: idx => {
                                if (items[idx])
                                    WallpaperService.setWallpaperTransitionType(items[idx].value);
                            }
                        }
                    }
                }
            }
        }

        PreferenceSlider {
            label: I18n.tr("Transition duration")
            valueLabel: Math.round(PersonalizationConfig.transitionDurationMs) + " ms"
            value: PersonalizationConfig.transitionDurationMs
            from: 0
            to: 5000
            stepSize: 50
            enabled: root.sharedTransitionParametersEnabled
            onMoved: value => WallpaperService.setTransitionDurationMs(Math.round(value))
        }

        ConnectedRect {
            id: easingCard

            last: true
            Layout.fillWidth: true
            implicitHeight: easingColumn.implicitHeight + M3Tokens.padding.medium * 2

            ColumnLayout {
                id: easingColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.padding.medium

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Easing curve")
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                }

                RowLayout {
                    id: bezierControls

                    Layout.fillWidth: true
                    spacing: M3Tokens.padding.large
                    enabled: root.sharedTransitionParametersEnabled

                    readonly property real controlsWidth: 172
                    readonly property real chartSide: Math.min(420, Math.max(240, root.cappedWidth - M3Tokens.padding.largeIncreased * 2 - controlsWidth - spacing))

                    BezierCurveEditor {
                        id: easingCurveEditor

                        Layout.preferredWidth: parent.chartSide
                        Layout.preferredHeight: implicitHeight
                        chartSize: parent.chartSide
                        curve: PersonalizationConfig.transitionBezierCurve
                        easingMode: PersonalizationConfig.transitionEasingMode
                        playDurationMs: Math.max(200, PersonalizationConfig.transitionDurationMs)
                        onControlsEdited: nextCurve => WallpaperService.setTransitionBezierCurve(nextCurve)
                        onEditRequested: bezierCurveLayerEditor.openWithCurve(PersonalizationConfig.transitionBezierCurve)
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
                            id: editBezierButton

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
                            minimumWidth: 136
                            maximumWidth: 172
                            inputRegionService: PopupInputRegionService
                            model: PersonalizationConfig.transitionEasingModes
                            currentValue: PersonalizationConfig.transitionEasingMode
                            onValueSelected: value => WallpaperService.setTransitionEasingMode(value)
                        }
                    }
                }
            }
        }

        // Parallax effects
        PreferenceHeader {
            text: I18n.tr("Parallax effects")
        }

        PreferenceToggle {
            id: verticalParallaxToggle

            first: true
            text: I18n.tr("Vertical parallax")
            checked: PersonalizationConfig.parallaxVerticalEnabled
            onToggled: PersonalizationConfig.setParallaxVerticalEnabled(checked)

            SettingsSearchAnchor {
                target: verticalParallaxToggle
                anchorId: "wallpaper.section.parallax-effects"
            }
        }

        PreferenceToggle {
            text: I18n.tr("Follow workspaces")
            enabled: PersonalizationConfig.parallaxVerticalEnabled
            checked: PersonalizationConfig.parallaxFollowWorkspaces
            onToggled: PersonalizationConfig.setParallaxFollowWorkspaces(checked)
        }

        PreferenceToggle {
            text: I18n.tr("Follow sidebars")
            checked: PersonalizationConfig.parallaxFollowSidebars
            onToggled: PersonalizationConfig.setParallaxFollowSidebars(checked)
        }

        PreferenceToggle {
            text: I18n.tr("Follow tiled-window focus")
            checked: PersonalizationConfig.parallaxFollowTiledColumns
            onToggled: PersonalizationConfig.setParallaxFollowTiledColumns(checked)
        }

        PreferenceSlider {
            enabled: root.preferredScaleControlEnabled
            label: I18n.tr("Wallpaper scale")
            valueLabel: Number(root.effectivePreferredScale).toFixed(2)
            value: root.effectivePreferredScale
            from: 1
            to: 1.35
            stepSize: 0.01
            onMoved: value => PersonalizationConfig.setParallaxPreferredScale(value)
        }

        PreferenceSlider {
            last: true
            label: I18n.tr("Horizontal travel columns")
            valueLabel: Math.round(PersonalizationConfig.parallaxTiledColumnSpan).toString()
            value: PersonalizationConfig.parallaxTiledColumnSpan
            from: 2
            to: 12
            stepSize: 1
            onMoved: value => PersonalizationConfig.setParallaxTiledColumnSpan(Math.round(value))
        }

        // Overview background
        PreferenceHeader {
            text: I18n.tr("Overview background")
        }

        ConnectedRect {
            id: overviewPreviewCard

            first: true
            Layout.fillWidth: true
            implicitHeight: overviewPreviewColumn.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: overviewPreviewCard
                anchorId: "wallpaper.section.overview-background"
            }

            ColumnLayout {
                id: overviewPreviewColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.padding.medium

                WallpaperPreview {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 300
                    Layout.preferredHeight: 176
                    sourcePath: root.currentOverviewPath
                    previewSource: WallpaperPaletteSession.previewForScreen("overview", root.selectedOverviewOutput)
                    actionsEnabled: !PersonalizationConfig.overviewUseDesktopWallpaper
                    onChooseFile: root.chooseOverviewFile()
                    onChooseColor: root.chooseOverviewColor()
                    onClearWallpaper: WallpaperService.clearOverviewWallpaper(root.selectedOverviewOutput)
                }

                M3.ButtonGroup {
                    readonly property string activeMode: root.selectedOverviewOutput !== "" ? PersonalizationConfig.overviewMonitorFillMode(root.selectedOverviewOutput) : PersonalizationConfig.overviewWallpaperFillMode
                    Layout.alignment: Qt.AlignHCenter
                    variant: "connected"
                    size: "s"
                    selectionMode: "single"
                    selectionRequired: true
                    model: PersonalizationConfig.fillModes
                    selectedIndex: PersonalizationConfig.fillModes.findIndex(o => o.value === activeMode)
                    onItemClicked: idx => {
                        const opt = PersonalizationConfig.fillModes[idx];
                        if (opt)
                            WallpaperService.setOverviewFillModeForScreen(root.selectedOverviewOutput, opt.value);
                    }
                }
            }
        }

        PreferenceToggle {
            text: I18n.tr("Enable background")
            checked: PersonalizationConfig.overviewEnabled
            onToggled: PersonalizationConfig.setOverviewEnabled(checked)
        }

        PreferenceToggle {
            text: I18n.tr("Use desktop wallpaper")
            checked: PersonalizationConfig.overviewUseDesktopWallpaper
            onToggled: PersonalizationConfig.setOverviewUseDesktopWallpaper(checked)
        }

        PreferenceToggle {
            text: I18n.tr("Per-monitor wallpapers")
            checked: PersonalizationConfig.overviewPerMonitorWallpaper
            onToggled: PersonalizationConfig.setOverviewPerMonitorWallpaper(checked)
        }

        PreferenceSelect {
            last: true
            label: I18n.tr("Output")
            model: root.outputOptions
            currentValue: root.selectedOverviewOutput
            inputRegionService: PopupInputRegionService
            onSelected: value => root.selectedOverviewOutput = value
        }

        PreferenceHeader {
            text: I18n.tr("Transition type")
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: overviewTransitionColumn.implicitHeight + M3Tokens.padding.medium * 2

            ColumnLayout {
                id: overviewTransitionColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.padding.extraSmall

                M3.ButtonGroup {
                    readonly property var items: PersonalizationConfig.transitionTypes.slice(0, 5)
                    Layout.alignment: Qt.AlignHCenter
                    variant: "connected"
                    size: "s"
                    selectionMode: "single"
                    selectionRequired: false
                    model: items
                    selectedIndex: items.findIndex(o => o.value === PersonalizationConfig.overviewTransitionType)
                    onItemClicked: idx => {
                        if (items[idx])
                            PersonalizationConfig.setOverviewTransitionType(items[idx].value);
                    }
                }

                M3.ButtonGroup {
                    readonly property var items: PersonalizationConfig.transitionTypes.slice(5, 9)
                    Layout.alignment: Qt.AlignHCenter
                    variant: "connected"
                    size: "s"
                    selectionMode: "single"
                    selectionRequired: false
                    model: items
                    selectedIndex: items.findIndex(o => o.value === PersonalizationConfig.overviewTransitionType)
                    onItemClicked: idx => {
                        if (items[idx])
                            PersonalizationConfig.setOverviewTransitionType(items[idx].value);
                    }
                }
            }
        }

        PreferenceHeader {
            text: I18n.tr("Image effects")
        }

        PreferenceSlider {
            first: true
            enabled: PersonalizationConfig.overviewEnabled
            label: I18n.tr("Blur")
            valueLabel: Math.round(PersonalizationConfig.overviewBlurRadius) + "%"
            value: PersonalizationConfig.overviewBlurRadius
            from: 0
            to: 100
            stepSize: 1
            onMoved: value => PersonalizationConfig.setOverviewBlurRadius(value)
        }

        PreferenceSlider {
            enabled: PersonalizationConfig.overviewEnabled
            label: I18n.tr("Dim")
            valueLabel: Math.round(PersonalizationConfig.overviewDim * 100) + "%"
            value: PersonalizationConfig.overviewDim
            from: 0
            to: 1
            stepSize: 0.01
            onMoved: value => PersonalizationConfig.setOverviewDim(value)
        }

        PreferenceSlider {
            enabled: PersonalizationConfig.overviewEnabled
            label: I18n.tr("Saturation")
            valueLabel: Number(PersonalizationConfig.overviewSaturation).toFixed(2)
            value: PersonalizationConfig.overviewSaturation
            from: 0
            to: 2
            stepSize: 0.05
            onMoved: value => PersonalizationConfig.setOverviewSaturation(value)
        }

        PreferenceSlider {
            last: true
            enabled: PersonalizationConfig.overviewEnabled
            label: I18n.tr("Contrast")
            valueLabel: Number(PersonalizationConfig.overviewContrast).toFixed(2)
            value: PersonalizationConfig.overviewContrast
            from: 0.5
            to: 2
            stepSize: 0.05
            onMoved: value => PersonalizationConfig.setOverviewContrast(value)
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: WallpaperService.lastOverviewError !== ""
            tone: "error"
            message: WallpaperService.lastOverviewError
        }

        // Non-visual children live inside the content column (NexusPageBase
        // takes a single Item; children on the page root are a type error
        // that kills the whole page — 2026-10-25 lesson).
        LazyFileBrowser {
            id: wallpaperFileBrowser

            parentModal: root.parentModal
            startPath: PersonalizationConfig.wallpaperFolder
            onFolderSelected: path => {
                WallpaperService.setWallpaperFolder(path);
            }
            onFileSelected: path => {
                WallpaperService.setWallpaperFromFile(path, root.selectedDesktopOutput);
            }
        }

        LazyColorPicker {
            id: wallpaperColorPicker

            parentModal: root.parentModal
        }

        LazyFileBrowser {
            id: overviewFileBrowser

            parentModal: root.parentModal
            startPath: PersonalizationConfig.wallpaperFolder
            onFileSelected: path => WallpaperService.setOverviewWallpaper(path, root.selectedOverviewOutput)
        }

        LazyColorPicker {
            id: overviewColorPicker

            parentModal: root.parentModal
        }

        Item {
            id: bezierCurveLayerEditor

            property bool _requested: false
            property var _pendingCurve: null

            function openWithCurve(curve) {
                _pendingCurve = curve;
                _requested = true;
                if (bezierLoader.item) {
                    const targetCurve = _pendingCurve;
                    _pendingCurve = null;
                    bezierLoader.item.openWithCurve(targetCurve);
                }
            }

            function dismiss() {
                _pendingCurve = null;
                if (bezierLoader.item)
                    bezierLoader.item.dismiss();
                _requested = false;
            }

            LazyLoader {
                id: bezierLoader

                active: bezierCurveLayerEditor._requested
                onItemChanged: {
                    if (item && bezierCurveLayerEditor._requested) {
                        const targetCurve = bezierCurveLayerEditor._pendingCurve;
                        bezierCurveLayerEditor._pendingCurve = null;
                        item.openWithCurve(targetCurve);
                    }
                }

                BezierCurveLayerEditor {
                    parentModal: root.parentModal
                    onCurveEdited: nextCurve => WallpaperService.setTransitionBezierCurve(nextCurve)
                    onVisibleChanged: {
                        if (!visible)
                            Qt.callLater(() => {
                                bezierCurveLayerEditor._requested = false;
                            });
                    }
                }
            }
        }
    }
}
