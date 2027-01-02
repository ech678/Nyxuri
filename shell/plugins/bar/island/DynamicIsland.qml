// Fork & Trim: end4-pC modules/ii/bar/DynamicIsland.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import QtQuick.Controls
import qs.services
import qs.services.input
import qs.services.media
import qs.services.shell
import qs.services.system
import qs.commons
import qs.commons.i18n
import qs.ui
import M3Shapes

import "../common"
import "../common/lib/BarStyle.js" as BarStyle
import "IslandModel.js" as IslandModel
import qs.ui.m3 as M3
import "../components"
import qs.services.bar

Item {
    id: root
    property var widgetEntry: null
    property var widgetBar: null
    property bool mirrored: false

    function option(key) {
        return BarWidgetDefaults.option("island", root.widgetEntry, key);
    }

    readonly property real pillHeight: {
        if (!root.barAxes)
            return 28;
        const barH = PersonalizationConfig.resolvedBarHeight(root.barAxes);
        const inset = Math.max(2, Math.round(barH * (1 - Number(root.barAxes.capsuleThickness ?? BarDefaults.defaults.capsuleThickness)) / 2));
        return Math.max(24, Math.min(44, barH - inset * 2));
    }
    readonly property real idleCollapsedWidth: 144
    property real idleTextContentWidth: 0
    readonly property bool compactClockIdle: root.option("showAvatar") !== true && PersonalizationConfig.islandHideDate && root.badgeMode === "none"
    readonly property real idleWidth: Math.max(root.compactClockIdle ? root.pillHeight * 2 : root.idleCollapsedWidth, root.idleTextContentWidth)
    readonly property real lyricsMinWidth: 180
    readonly property real lyricsMaxWidth: Math.max(220, Math.min(600, Number(root.option("lyricsMaxWidth")) || 380))
    readonly property string lyricsWidthMode: String(root.option("lyricsWidthMode") || "adaptive")
    property real lyricsTextContentWidth: 0
    property real lyricsRailContentLength: 0
    readonly property real lyricsWidth: root.lyricsWidthMode === "fixed" ? Math.round(root.lyricsMaxWidth) : Math.round(Math.max(root.lyricsMinWidth, Math.min(root.lyricsMaxWidth, root.lyricsTextContentWidth)))
    readonly property string badgeMode: String(root.option("badgeMode") || "inline")
    // end4 runs every island channel at 132; the keyboard face follows suit
    // (B9.6). Gamma OSD is an intentional gap: Niri has no gamma service.
    readonly property real osdWidth: 132
    readonly property real notificationWidth: 220
    readonly property real batteryWidth: 170
    readonly property real timerWidth: 132
    readonly property real badgeSize: 32
    readonly property real badgeSpacing: 6
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property var styleContext: BarStyle.resolve(root.barAxes, {
        centerOnly: GlobalStates.barCenterOnly
    })
    readonly property bool isMaterial: root.styleContext.capsuleTint
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    // D4g batch three: the rail face is a compact pill growing ALONG the
    // rail (D-9) — cross size is the bar thickness direction, the along
    // length comes from the active face. dux `pillTarget(along, cross)`
    // lineage; the island lives inside the middle lane, so a full capsule
    // (min dimension / 2) replaces dux's edge-hugging corner split.
    readonly property real railCrossSize: PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes)

    property string manualFocusId: ""

    property bool forceIdle: false

    // B8.4 OSD producer. end4 drove GlobalStates.osd* from its OnScreenDisplay
    // module; Nyxuri has no such module, so the island observes the services it
    // already consumes. Only the primary island publishes, otherwise every
    // monitor's island would flash the same pill.
    property bool _osdReady: false
    property real _lastVolume: -1
    property real _lastBrightness: -1

    readonly property string osdKind: GlobalStates.osdKind

    readonly property bool isAlwaysWinActive: IslandModel.isAlwaysWin(root.activeProvider, root.alwaysWinIds)
    readonly property var displayedProvider: IslandModel.displayedProvider(root.activeProvider, root.forceIdle, root.isAlwaysWinActive)

    readonly property bool isPrimaryScreen: {
        const winScreen = root.QsWindow.window?.screen;
        const primary = Quickshell.screens[0];
        return !winScreen || winScreen === primary;
    }

    ServiceRef {
        service: KeyboardIndicators
        active: root.isPrimaryScreen
    }

    Component.onCompleted: {
        root._lyricsHoldActive = root.lyricsFaceWanted;
        if (root.isPrimaryScreen) {
            ActionGateway.registerHost("islandHost", root, "shell.bar");
            Qt.callLater(function () {
                // Deferred: the host may be torn down between queue and run
                // (lane rebuilds recreate the island); a dead instance must
                // not touch services (probe caught the null conversion).
                if (ActionGateway.islandHost !== root)
                    return;
                root._lastVolume = VolumeService.sinkVolume;
                root._lastBrightness = BrightnessService.brightnessValue;
                root._osdReady = true;
            });
        }
    }

    Component.onDestruction: {
        if (ActionGateway.unregisterHost("islandHost", root, "shell.bar")) {
            if (GlobalStates.osdKind !== "")
                GlobalStates.osdKind = "";
        }
    }

    function invoke(method) {
        if (!method)
            return "ISLAND_UNAVAILABLE";
        if (method === "toggle") {
            root.forceIdle = !root.forceIdle;
            return true;
        } else if (method === "open") {
            root.forceIdle = false;
            return true;
        } else if (method === "close") {
            root.forceIdle = true;
            return true;
        } else if (method === "state") {
            return root.activeContentId;
        } else if (method === "timer") {
            return JSON.stringify({
                active: root.hasActiveTimer,
                running: root.timerRunning(),
                value: root.timerValueText(),
                kind: TimerState.activeKind,
                content: root.activeContentId
            });
        } else if (method === "lyrics") {
            return root.lyricsState();
        } else if (method === "recording") {
            return JSON.stringify({
                active: root.hasRecording,
                value: root.recordingElapsedText(),
                icon: root.recordingControlIcon(),
                video: {
                    state: RecordingService.state,
                    backend: RecordingService.backendState,
                    type: RecordingService.recordingType,
                    path: RecordingService.outputPath,
                    error: RecordingService.errorMessage
                },
                audio: {
                    state: AudioRecordingService.state,
                    backend: AudioRecordingService.backendState,
                    target: AudioRecordingService.targetKind,
                    path: AudioRecordingService.outputPath,
                    error: AudioRecordingService.errorMessage
                },
                content: root.activeContentId
            });
        }
        return "UNKNOWN_METHOD";
    }

    readonly property bool hasActiveTimer: TimerState.hasActiveTimer
    readonly property bool hasRecording: RecordingService.isActive || AudioRecordingService.isActive || CompositorDriver.screencastActive

    function lyricsState(): string {
        return JSON.stringify({
            ready: LyricsService.ready,
            loading: LyricsService.loading,
            source: LyricsService.source,
            text: LyricsService.activeText,
            translation: LyricsService.activeTranslation,
            index: LyricsService.activeIndex,
            count: LyricsService.lines.length,
            enabled: PersonalizationConfig.islandShowLyrics,
            content: root.activeContentId
        });
    }

    function screencastText(): string {
        if (!CompositorDriver.screencastActive)
            return "";
        return IslandModel.screencastText({
            target: CompositorDriver.screencastTarget,
            kind: CompositorDriver.screencastKind,
            translate: text => I18n.tr(text)
        });
    }

    function recordingElapsedText(): string {
        return IslandModel.recordingElapsedText({
            videoActive: RecordingService.isActive,
            videoElapsed: () => RecordingService.elapsedText(),
            audioActive: AudioRecordingService.isActive,
            audioElapsed: () => AudioRecordingService.elapsedText(),
            screencast: () => root.screencastText()
        });
    }

    function recordingControlIcon(): string {
        return IslandModel.recordingControlIcon({
            videoActive: RecordingService.isActive,
            videoType: () => RecordingService.recordingType,
            audioActive: AudioRecordingService.isActive,
            audioTarget: () => AudioRecordingService.targetKind,
            screencastActive: () => CompositorDriver.screencastActive
        });
    }

    function recordingAccentColor(): color {
        return RecordingService.isError || AudioRecordingService.isError ? Appearance.colors.colError : Appearance.colors.colPrimary;
    }

    function recordingStop(): void {
        if (RecordingService.isActive || AudioRecordingService.isActive) {
            if (RecordingService.isActive)
                RecordingService.stop();
            if (AudioRecordingService.isActive)
                AudioRecordingService.stop();
            return;
        }
        if (CompositorDriver.screencastActive)
            CompositorDriver.stopScreencast();
    }

    function timerRunning(): bool {
        return TimerState.activeTimerRunning;
    }

    function timerValueText(): string {
        return TimerState.activeTimerText;
    }

    function timerIcon(): string {
        return TimerState.activeTimerIcon;
    }

    function toggleActiveTimer(): void {
        TimerState.toggleActiveTimer();
    }

    function resetActiveTimer(): void {
        TimerState.resetActiveTimer();
    }

    readonly property var activePlayer: MediaService.barActive ?? null
    readonly property bool lyricsAutoSwitch: root.option("lyricsAutoSwitch") === true
    readonly property bool hasLyricsFace: root.activePlayer !== null && LyricsService.ready && PersonalizationConfig.islandShowLyrics
    readonly property bool lyricsLoadingHold: root.activePlayer !== null && PersonalizationConfig.islandShowLyrics && LyricsService.loading && (root.lyricsAutoSwitch || root.manualFocusId === "lyrics")
    readonly property bool lyricsFaceWanted: root.hasLyricsFace || root.lyricsLoadingHold
    readonly property bool lyricsFaceAllowed: PersonalizationConfig.islandShowLyrics && (root.lyricsAutoSwitch || root.manualFocusId === "lyrics")
    readonly property bool lyricsFaceCandidate: root.activePlayer !== null && root.lyricsFaceAllowed
    property bool _lyricsHoldActive: false

    Timer {
        id: lyricsHoldTimer
        interval: 300
        repeat: false
        onTriggered: root._lyricsHoldActive = false
    }

    onLyricsFaceWantedChanged: {
        if (root.lyricsFaceWanted) {
            root._lyricsHoldActive = true;
            lyricsHoldTimer.stop();
        } else if (root.lyricsFaceCandidate || (root.lyricsFaceAllowed && root._lyricsHoldActive)) {
            lyricsHoldTimer.restart();
        } else {
            lyricsHoldTimer.stop();
            root._lyricsHoldActive = false;
        }
    }

    onLyricsFaceCandidateChanged: {
        if (!root.lyricsFaceCandidate) {
            if (root.lyricsFaceAllowed) {
                if (root._lyricsHoldActive)
                    lyricsHoldTimer.restart();
            } else {
                lyricsHoldTimer.stop();
                root._lyricsHoldActive = false;
            }
        }
    }

    // popupList is sorted newest-first (rebuildDerivedIndexes); end4's island
    // assumed an ascending mother list, so [length - 1] surfaced the oldest
    // popup and froze the notification face on it.
    readonly property var latestNotification: NotificationService.popupList.length > 0 ? NotificationService.popupList[0] : null

    property bool batteryAlertActive: false
    property string batteryAlertKind: ""
    readonly property int batteryAlertDuration: 4000

    Timer {
        id: batteryAlertTimer
        interval: root.batteryAlertDuration
        repeat: false
        onTriggered: root.batteryAlertActive = false
    }

    function triggerBatteryAlert(kind) {
        root.batteryAlertKind = kind;
        root.batteryAlertActive = true;
        batteryAlertTimer.restart();
    }

    Connections {
        target: Battery
        function onIsCriticalAndNotChargingChanged() {
            if (Battery.isCriticalAndNotCharging)
                root.triggerBatteryAlert("critical");
        }
        function onIsLowAndNotChargingChanged() {
            if (Battery.isLowAndNotCharging && !Battery.isCriticalAndNotCharging)
                root.triggerBatteryAlert("low");
        }
        function onIsPluggedInChanged() {
            if (Battery.isPluggedIn)
                root.triggerBatteryAlert("charging");
        }
    }

    function batteryStatusText() {
        return IslandModel.batteryStatusText(root.batteryAlertKind, text => I18n.tr(text));
    }

    function batteryIcon() {
        return IslandModel.batteryIcon(root.batteryAlertKind, Battery.isCharging, Battery.percentage);
    }

    function batteryAlertColor() {
        return IslandModel.batteryAlertColor(root.batteryAlertKind, {
            success: Appearance.m3colors.m3success,
            error: Appearance.colors.colError
        });
    }

    function showOsd(kind) {
        if (!root._osdReady || !root.isPrimaryScreen)
            return;
        GlobalStates.osdKind = kind;
        osdHideTimer.restart();
    }

    function osdBrightnessValue() {
        const monitor = BrightnessService.getMonitorForScreen(root.QsWindow.window?.screen);
        return monitor ? monitor.brightness : BrightnessService.brightnessValue;
    }

    function osdValueText() {
        return IslandModel.osdValueText(root.osdKind, {
            brightness: () => root.osdBrightnessValue(),
            keyboard: () => KeyboardIndicators.popupText,
            volume: () => VolumeService.sinkVolume
        });
    }

    function osdIcon() {
        return IslandModel.osdIcon(root.osdKind, {
            keyboard: () => KeyboardIndicators.popupMaterialIcon,
            muted: () => VolumeService.sinkMuted
        });
    }

    Timer {
        id: osdHideTimer
        interval: 1400
        repeat: false
        onTriggered: GlobalStates.osdKind = ""
    }

    Connections {
        target: VolumeService

        function onSinkVolumeChanged() {
            if (!root._osdReady)
                return;
            if (root._lastVolume >= 0 && Math.abs(VolumeService.sinkVolume - root._lastVolume) < 0.0001)
                return;
            root._lastVolume = VolumeService.sinkVolume;
            root.showOsd("volume");
        }

        function onSinkMutedChanged() {
            if (!root._osdReady)
                return;
            root.showOsd("volume");
        }
    }

    Connections {
        target: BrightnessService

        function onBrightnessChanged() {
            if (!root._osdReady)
                return;
            const value = BrightnessService.brightnessValue;
            if (root._lastBrightness >= 0 && Math.abs(value - root._lastBrightness) < 0.005)
                return;
            root._lastBrightness = value;
            root.showOsd("brightness");
        }
    }

    Connections {
        target: KeyboardIndicators

        function onPopupSequenceChanged() {
            if (!root.isPrimaryScreen || !KeyboardIndicators.popupActive)
                return;
            GlobalStates.osdKind = "keyboard";
            osdHideTimer.restart();
        }
    }

    readonly property var lyricsProviderEntry: ({
            id: "lyrics",
            active: root.hasLyricsFace || root.lyricsLoadingHold || root._lyricsHoldActive,
            autoSwitch: root.lyricsAutoSwitch,
            component: lyricsComponent,
            railLength: 88
        })

    function providerWidth(provider) {
        if (provider && provider.id === "lyrics")
            return root.lyricsWidth;
        return provider?.width ?? root.idleWidth;
    }

    readonly property var contentProviders: [
        {
            id: "notification",
            active: root.latestNotification !== null,
            autoSwitch: true,
            component: notificationComponent,
            width: root.notificationWidth,
            // Text face on the row; the rail gets the icon compact face
            // (the text face waits for the window-growth infra, D-9).
            railLength: 56
        },
        {
            id: "battery",
            active: root.batteryAlertActive,
            autoSwitch: true,
            component: batteryComponent,
            width: root.batteryWidth,
            railLength: 76
        },
        {
            id: "osd",
            active: GlobalStates.osdKind !== "",
            autoSwitch: true,
            component: osdComponent,
            width: root.osdWidth,
            railLength: 76
        },
        root.lyricsProviderEntry,
        {
            id: "timer",
            active: root.hasActiveTimer,
            autoSwitch: true,
            component: timerComponent,
            width: root.timerWidth,
            railLength: 92
        },
        {
            id: "recording",
            active: root.hasRecording,
            autoSwitch: true,
            component: recordingComponent,
            width: 176,
            railLength: 92
        }
    ]

    // Rail along-length per face (idle is not a provider — it is the
    // fallback — so its stacked length rides a callback from DiIdle, the
    // same pattern as idleTextContentWidth; 2× cross is the pre-report
    // floor).
    property real idleRailContentLength: 0
    readonly property real railPillLength: IslandModel.railPillLength(root.displayedProvider, root.railCrossSize, root.idleRailContentLength, root.lyricsRailContentLength)

    readonly property var alwaysWinIds: IslandModel.ALWAYS_WIN_IDS

    readonly property var activeOthers: IslandModel.activeOthers(root.contentProviders, root.alwaysWinIds)
    readonly property var autoOthers: IslandModel.autoOthers(root.activeOthers)

    readonly property var activeProvider: IslandModel.activeProvider(root.contentProviders, root.alwaysWinIds, root.manualFocusId)

    function focusProvider(id): void {
        root.forceIdle = false;
        root.manualFocusId = String(id || "");
    }

    function returnToIdle(): void {
        root.manualFocusId = "";
        root.forceIdle = true;
    }

    readonly property var _rawBadgeProviders: {
        if (root.isAlwaysWinActive)
            return [];
        const currentId = root.displayedProvider?.id ?? "";
        return root.activeOthers.filter(p => p.id !== currentId);
    }

    readonly property var inlineBadgeProviders: IslandModel.badgeProviders(root.badgeMode, root._rawBadgeProviders, "inline")
    readonly property var badgeProviders: IslandModel.badgeProviders(root.badgeMode, root._rawBadgeProviders, "detached")
    readonly property real detachedBadgeExtent: IslandModel.detachedBadgeExtent(root.vertical, root.badgeProviders.length, root.badgeSpacing, root.badgeSize)

    function iconForProviderId(id) {
        return IslandModel.providerIcon(id, {
            battery: () => root.batteryIcon(),
            osd: () => root.osdIcon(),
            timer: () => root.timerIcon(),
            recording: () => root.recordingControlIcon()
        });
    }

    readonly property string activeContentId: root.displayedProvider?.id ?? "idle"

    implicitHeight: root.vertical ? root.railPillLength : root.pillHeight
    implicitWidth: root.vertical ? root.railCrossSize : root.providerWidth(root.displayedProvider) + root.detachedBadgeExtent * 2

    Behavior on implicitWidth {
        enabled: !root.vertical
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on implicitHeight {
        enabled: root.vertical
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    // B9.6 probe surface: capsule transparency on material/center-only.
    readonly property alias probeCapsuleColor: pill.color

    Rectangle {
        id: pill
        x: root.vertical ? 0 : (root.width - width) / 2
        y: 0
        width: root.vertical ? root.railCrossSize : root.providerWidth(root.displayedProvider)
        height: root.vertical ? root.railPillLength : root.pillHeight
        // B-3: the island paints its own capsule (BarGroup runs it with
        // paintBackground: false and the blacklist keeps the group tint off).
        // end4: material and center-only bars leave the island transparent so
        // the frame color shows through.
        color: root.styleContext.islandTransparent ? "transparent" : PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.barAxes)
        radius: Math.min(root.width, root.height) / 2
        clip: true

        Behavior on width {
            enabled: !root.vertical
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Behavior on height {
            enabled: root.vertical
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        function cycleFace(step) {
            if (root.isAlwaysWinActive || root.activeOthers.length === 0) {
                root.forceIdle = !root.forceIdle;
                return;
            }
            const slots = [""].concat(root.activeOthers.map(p => p.id));
            const currentId = root.displayedProvider ? root.displayedProvider.id : "";
            const idx = Math.max(0, slots.indexOf(currentId));
            const nextIdx = (idx + (step >= 0 ? 1 : -1) + slots.length) % slots.length;
            const nextId = slots[nextIdx];
            if (nextId === "") {
                root.manualFocusId = "";
                root.forceIdle = true;
            } else {
                root.forceIdle = false;
                root.manualFocusId = nextId;
            }
        }

        WheelHandler {
            id: idleToggleWheelHandler
            target: pill
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property bool coolingDown: false
            onWheel: event => {
                if (coolingDown)
                    return;
                coolingDown = true;
                idleToggleDebounceTimer.restart();
                pill.cycleFace(event.angleDelta.y >= 0 ? 1 : -1);
            }
        }

        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: {
                if (!root.isAlwaysWinActive) {
                    root.manualFocusId = "";
                    root.forceIdle = true;
                }
            }
        }

        Timer {
            id: idleToggleDebounceTimer
            interval: 200
            onTriggered: idleToggleWheelHandler.coolingDown = false
        }

        Loader {
            id: contentLoader
            anchors.fill: parent
            sourceComponent: root.displayedProvider?.component ?? idleComponent
        }

        Component {
            id: idleComponent
            DiIdle {
                di: root
            }
        }

        Component {
            id: lyricsComponent
            DiLyrics {
                di: root
            }
        }

        Component {
            id: osdComponent
            DiOsd {
                di: root
            }
        }

        Component {
            id: notificationComponent
            DiNotifs {
                di: root
            }
        }

        Component {
            id: timerComponent

            DiTimers {
                di: root
            }
        }

        Component {
            id: recordingComponent

            DiRecording {
                di: root
            }
        }

        Component {
            id: batteryComponent
            Item {
                anchors.fill: parent

                // D4g batch three: status + percentage stack along the rail.
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2
                    visible: root.vertical

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.batteryIcon()
                        fill: 1
                        iconSize: Appearance.sizes.barUtilIconSize * BarScale.iconFor(root.widgetBar)
                        color: root.batteryAlertColor()
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: `${Math.round(Battery.percentage * 100)}`
                        font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar)
                        font.features: {
                            "tnum": 1
                        }
                        color: root.batteryAlertColor()
                    }
                }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: 6
                    visible: !root.vertical

                    StyledText {
                        Layout.alignment: Qt.AlignVCenter
                        text: root.batteryStatusText()
                        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontFor(root.widgetBar)
                        font.weight: Font.DemiBold
                        color: root.batteryAlertColor()
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        text: root.batteryIcon()
                        fill: 1
                        iconSize: Appearance.sizes.barUtilIconSize * BarScale.iconFor(root.widgetBar)
                        color: root.batteryAlertColor()
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignVCenter
                        text: `${Math.round(Battery.percentage * 100)}`
                        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontFor(root.widgetBar)
                        font.features: {
                            "tnum": 1
                        }
                        color: root.batteryAlertColor()
                    }
                }
            }
        }
    }

    Row {
        id: badgesRow
        visible: root.badgeProviders.length > 0 && !root.vertical
        anchors {
            left: pill.right
            leftMargin: root.badgeSpacing
            verticalCenter: pill.verticalCenter
        }
        spacing: root.badgeSpacing

        Repeater {
            model: root.badgeProviders
            delegate: Item {
                id: badgeItem
                required property var modelData
                width: root.badgeSize
                height: root.badgeSize

                MaterialShapeWrappedMaterialSymbol {
                    anchors.fill: parent
                    wrappedShape: MaterialShape.Shape.Cookie7Sided
                    color: root.isMaterial ? Appearance.colors.colPrimary : Appearance.colors.colLayer0
                    colSymbol: root.isMaterial ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                    text: root.iconForProviderId(badgeItem.modelData.id)
                    iconSize: Appearance.sizes.barUtilIconSize * BarScale.iconFor(root.widgetBar)
                    fill: 1
                    padding: 4
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.focusProvider(badgeItem.modelData.id)
                }
            }
        }
    }
}
