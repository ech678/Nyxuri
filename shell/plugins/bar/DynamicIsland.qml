// Fork & Trim: end4-pC modules/ii/bar/DynamicIsland.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Qt5Compat.GraphicalEffects
import QtQuick.Controls
import qs.services
import qs.commons
import qs.commons.i18n
import qs.ui
import M3Shapes

import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "BarStyle.js" as BarStyle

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
        const inset = Number(root.barAxes.capsuleVerticalInset ?? 4);
        return Math.max(24, Math.min(44, barH - inset * 2));
    }
    readonly property real idleCollapsedWidth: 144
    readonly property real sessionWidth: 164
    property real idleTextContentWidth: 0
    readonly property real idleWidth: Math.max(root.idleCollapsedWidth, root.idleTextContentWidth)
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
    readonly property bool isMaterial: root.styleContext.tint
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

    readonly property bool isAlwaysWinActive: !!(root.activeProvider && root.alwaysWinIds.includes(root.activeProvider.id))
    readonly property var displayedProvider: (root.forceIdle && !root.isAlwaysWinActive) ? null : root.activeProvider

    readonly property bool isPrimaryScreen: {
        const winScreen = root.QsWindow.window?.screen;
        const primary = Quickshell.screens[0];
        return !winScreen || winScreen === primary;
    }

    Component.onCompleted: {
        root._lyricsHoldActive = root.lyricsFaceWanted;
        if (root.isPrimaryScreen) {
            ActionGateway.islandHost = root;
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
        if (ActionGateway.islandHost === root) {
            ActionGateway.islandHost = null;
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
        if (CompositorDriver.screencastTarget.length > 0)
            return CompositorDriver.screencastTarget;
        if (CompositorDriver.screencastKind === "follow_window")
            return I18n.tr("Focused window");
        if (CompositorDriver.screencastKind === "follow_output")
            return I18n.tr("Focused output");
        return I18n.tr("Screen sharing");
    }

    function recordingElapsedText(): string {
        if (RecordingService.isActive)
            return RecordingService.elapsedText();
        if (AudioRecordingService.isActive)
            return AudioRecordingService.elapsedText();
        const screencast = root.screencastText();
        if (screencast.length > 0)
            return screencast;
        return "00:00";
    }

    function recordingControlIcon(): string {
        if (RecordingService.isActive)
            return RecordingService.recordingType === "gif" ? "gif_box" : "videocam";
        if (AudioRecordingService.isActive)
            return AudioRecordingService.targetKind === "system" ? "speaker" : "mic";
        if (CompositorDriver.screencastActive)
            return "screen_share";
        return "fiber_manual_record";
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
    readonly property bool lyricsFaceCandidate: root.activePlayer !== null && PersonalizationConfig.islandShowLyrics && (root.lyricsAutoSwitch || root.manualFocusId === "lyrics")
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
        } else if (root.lyricsFaceCandidate) {
            lyricsHoldTimer.restart();
        } else {
            lyricsHoldTimer.stop();
            root._lyricsHoldActive = false;
        }
    }

    onLyricsFaceCandidateChanged: {
        if (!root.lyricsFaceCandidate) {
            lyricsHoldTimer.stop();
            root._lyricsHoldActive = false;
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
        switch (root.batteryAlertKind) {
        case "critical":
            return Translation.tr("Critical Battery");
        case "charging":
            return Translation.tr("Charging");
        default:
            return Translation.tr("Low Battery");
        }
    }

    function batteryIcon() {
        if (root.batteryAlertKind === "charging" || Battery.isCharging)
            return "battery_android_frame_bolt";
        const pct = Battery.percentage;
        if (pct <= 0.1)
            return "battery_android_frame_alert";
        if (pct <= 0.2)
            return "battery_android_frame_1";
        if (pct <= 0.4)
            return "battery_android_frame_2";
        if (pct <= 0.6)
            return "battery_android_frame_3";
        if (pct <= 0.8)
            return "battery_android_frame_4";
        if (pct < 1)
            return "battery_android_frame_5";
        return "battery_android_full";
    }

    function batteryAlertColor() {
        return root.batteryAlertKind === "charging" ? Appearance.m3colors.m3success : Appearance.colors.colError;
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
        switch (root.osdKind) {
        case "brightness":
            return `${Math.round(root.osdBrightnessValue() * 100)}`;
        case "keyboard":
            return KeyboardIndicators.popupText;
        default:
            return `${Math.round(VolumeService.sinkVolume * 100)}`;
        }
    }

    function osdIcon() {
        switch (root.osdKind) {
        case "brightness":
            return "light_mode";
        case "keyboard":
            return KeyboardIndicators.popupMaterialIcon;
        default:
            return VolumeService.sinkMuted ? "volume_off" : "volume_up";
        }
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
        {
            id: "session",
            active: GlobalStates.diSessionOpen,
            autoSwitch: true,
            component: sessionComponent,
            width: root.sessionWidth,
            railLength: 168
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
    readonly property real railPillLength: {
        if (!root.displayedProvider)
            return Math.max(root.railCrossSize * 2, root.idleRailContentLength);
        if (root.displayedProvider.id === "lyrics")
            return Math.max(root.displayedProvider.railLength, root.lyricsRailContentLength);
        return root.displayedProvider.railLength ?? root.railCrossSize * 2;
    }

    readonly property var alwaysWinIds: ["session", "notification", "battery", "osd"]

    readonly property var activeOthers: root.contentProviders.filter(p => !root.alwaysWinIds.includes(p.id) && p.active)
    readonly property var autoOthers: root.activeOthers.filter(p => p.autoSwitch !== false)

    readonly property var activeProvider: {
        const forcedTop = root.contentProviders.find(p => root.alwaysWinIds.includes(p.id) && p.active);
        if (forcedTop)
            return forcedTop;
        if (root.manualFocusId !== "") {
            const forced = root.activeOthers.find(p => p.id === root.manualFocusId);
            if (forced)
                return forced;
        }
        return root.autoOthers[0] ?? null;
    }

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

    readonly property var inlineBadgeProviders: root.badgeMode === "inline" ? root._rawBadgeProviders : []
    readonly property var badgeProviders: root.badgeMode === "detached" ? root._rawBadgeProviders : []
    readonly property real detachedBadgeExtent: (!root.vertical && root.badgeProviders.length > 0) ? root.badgeProviders.length * (root.badgeSpacing + root.badgeSize) : 0

    function iconForProviderId(id) {
        switch (id) {
        case "lyrics":
            return "lyrics";
        case "battery":
            return root.batteryIcon();
        case "osd":
            return root.osdIcon();
        case "timer":
            return root.timerIcon();
        case "recording":
            return root.recordingControlIcon();
        default:
            return "circle";
        }
    }

    readonly property string activeContentId: root.displayedProvider?.id ?? "idle"

    implicitHeight: root.vertical ? root.railPillLength : root.pillHeight
    implicitWidth: root.vertical ? root.railCrossSize : root.providerWidth(root.displayedProvider) + root.detachedBadgeExtent * 2

    Behavior on implicitWidth {
        enabled: !root.vertical
        M3SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on implicitHeight {
        enabled: root.vertical
        M3SpatialAnim {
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
            M3SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Behavior on height {
            enabled: root.vertical
            M3SpatialAnim {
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
            onLoaded: {
                if (root.displayedProvider?.id === "session" && item) {
                    item.forceActiveFocus();
                }
            }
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
            id: sessionComponent
            DiSession {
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
                        font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar)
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
                        font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar)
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
                        font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar)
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
