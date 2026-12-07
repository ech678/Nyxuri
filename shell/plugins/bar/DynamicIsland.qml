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

    readonly property real pillHeight: 32
    readonly property real idleCollapsedWidth: 144
    readonly property real sessionWidth: 164
    property real idleTextContentWidth: 0
    readonly property real idleWidth: Math.max(root.idleCollapsedWidth, root.idleTextContentWidth)
    readonly property real mediaCollapsedWidth: 140
    readonly property real mediaExpandedWidthCap: 220
    property real mediaTextContentWidth: 0
    property bool mediaTrackInfoVisible: mediaHoverHandler.hovered || mediaTrackChangeTimer.running || (PersonalizationConfig.lyricMediaFaceEnabled && LyricsService.ready)
    property bool mediaGrowthRequested: false
    property bool notificationGrowthRequested: false
    readonly property real mediaExpandedWidth: Math.min(root.mediaExpandedWidthCap, root.mediaTextContentWidth)
    readonly property real mediaWidth: root.mediaTrackInfoVisible ? root.mediaExpandedWidth : root.mediaCollapsedWidth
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

    readonly property var displayedProvider: root.forceIdle ? null : root.activeProvider

    onActiveProviderChanged: {
        if (root.activeProvider && root.alwaysWinIds.includes(root.activeProvider.id)) {
            root.forceIdle = false;
        }
    }

    readonly property bool isPrimaryScreen: {
        const winScreen = root.QsWindow.window?.screen;
        const primary = Quickshell.screens[0];
        return !winScreen || winScreen === primary;
    }

    Component.onCompleted: {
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
        } else if (method === "notificationGrowth") {
            root.notificationGrowthRequested = !root.notificationGrowthRequested;
            return JSON.stringify({
                requested: root.notificationGrowthRequested,
                content: root.activeContentId,
                summary: root.latestNotification ? String(root.latestNotification.summary || "") : ""
            });
        } else if (method === "mediaGrowth") {
            root.mediaGrowthRequested = !root.mediaGrowthRequested;
            return JSON.stringify({
                requested: root.mediaGrowthRequested,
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
    readonly property bool hasRecording: RecordingService.isActive || AudioRecordingService.isActive
    readonly property bool hasLyricsFace: LyricsService.ready && PersonalizationConfig.islandShowLyrics && !(root.hasMedia && root.option("showMediaFace"))

    function lyricsState(): string {
        return JSON.stringify({
            ready: LyricsService.ready,
            loading: LyricsService.loading,
            source: LyricsService.source,
            text: LyricsService.activeText,
            translation: LyricsService.activeTranslation,
            index: LyricsService.activeIndex,
            count: LyricsService.lines.length,
            islandEnabled: PersonalizationConfig.islandShowLyrics,
            mediaFaceLine: PersonalizationConfig.lyricMediaFaceEnabled,
            content: root.activeContentId
        });
    }

    function recordingElapsedText(): string {
        if (RecordingService.isActive)
            return RecordingService.elapsedText();
        if (AudioRecordingService.isActive)
            return AudioRecordingService.elapsedText();
        return "00:00";
    }

    function recordingControlIcon(): string {
        if (RecordingService.isActive)
            return RecordingService.recordingType === "gif" ? "gif_box" : "videocam";
        if (AudioRecordingService.isActive)
            return AudioRecordingService.targetKind === "system" ? "speaker" : "mic";
        return "fiber_manual_record";
    }

    function recordingAccentColor(): color {
        return RecordingService.isError || AudioRecordingService.isError ? Appearance.colors.colError : Appearance.colors.colPrimary;
    }

    function recordingStop(): void {
        if (RecordingService.isActive)
            RecordingService.stop();
        if (AudioRecordingService.isActive)
            AudioRecordingService.stop();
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

    readonly property var activePlayer: MediaService.active ?? null
    readonly property bool hasMedia: root.activePlayer !== null && ((root.activePlayer.trackTitle ?? "") !== "" || root.activePlayer.isPlaying)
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

    Timer {
        id: mediaTrackChangeTimer
        interval: 3000
        repeat: false
    }

    Connections {
        target: root.activePlayer
        function onTrackTitleChanged() {
            mediaTrackChangeTimer.restart();
        }
        function onTrackArtistChanged() {
            mediaTrackChangeTimer.restart();
        }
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

    readonly property var contentProviders: [
        {
            id: "notification",
            active: root.latestNotification !== null,
            component: notificationComponent,
            width: root.notificationWidth,
            // Text face on the row; the rail grows the text face through
            // RailGrowthPopup (window-growth infra, D-9).
            railLength: 56
        },
        {
            id: "battery",
            active: root.batteryAlertActive,
            component: batteryComponent,
            width: root.batteryWidth,
            railLength: 76
        },
        {
            id: "osd",
            active: GlobalStates.osdKind !== "",
            component: osdComponent,
            width: root.osdWidth,
            railLength: 76
        },
        {
            id: "media",
            // showMediaFace (2026-11-29): user gate on the face itself —
            // end4 parity default true; false keeps the island idle even
            // with an MPRIS player registered. showMediaControls only
            // drives the buttons inside the face, never the face.
            active: root.hasMedia && root.option("showMediaFace"),
            component: mediaComponent,
            width: root.mediaWidth,
            railLength: 76
        },
        {
            id: "session",
            active: GlobalStates.diSessionOpen,
            component: sessionComponent,
            width: root.sessionWidth,
            railLength: 168
        },
        {
            id: "timer",
            active: root.hasActiveTimer,
            component: timerComponent,
            width: root.timerWidth,
            railLength: 92
        },
        {
            id: "recording",
            active: root.hasRecording,
            component: recordingComponent,
            width: 176,
            railLength: 92
        },
        {
            id: "lyrics",
            active: root.hasLyricsFace,
            component: lyricsComponent,
            width: 240,
            railLength: 76
        }
    ]

    // Rail along-length per face (idle is not a provider — it is the
    // fallback — so its stacked length rides a callback from DiIdle, the
    // same pattern as idleTextContentWidth; 2× cross is the pre-report
    // floor).
    property real idleRailContentLength: 0
    readonly property real railPillLength: root.displayedProvider ? (root.displayedProvider.railLength ?? root.railCrossSize * 2) : Math.max(root.railCrossSize * 2, root.idleRailContentLength)

    readonly property var alwaysWinIds: ["session", "notification", "battery", "osd"]

    readonly property var activeOthers: root.contentProviders.filter(p => !root.alwaysWinIds.includes(p.id) && p.active)

    readonly property var activeProvider: {
        const forcedTop = root.contentProviders.find(p => root.alwaysWinIds.includes(p.id) && p.active);
        if (forcedTop)
            return forcedTop;
        if (root.manualFocusId !== "") {
            const forced = root.activeOthers.find(p => p.id === root.manualFocusId);
            if (forced)
                return forced;
        }
        return root.activeOthers[0] ?? null;
    }

    readonly property var badgeProviders: {
        if (root.alwaysWinIds.some(id => root.contentProviders.find(p => p.id === id)?.active))
            return [];
        return root.activeOthers.filter(p => p.id !== root.activeProvider?.id);
    }

    function iconForProviderId(id) {
        switch (id) {
        case "media":
            return "music_note";
        case "battery":
            return root.batteryIcon();
        case "osd":
            return root.osdIcon();
        case "timer":
            return root.timerIcon();
        case "recording":
            return root.recordingControlIcon();
        case "lyrics":
            return "lyrics";
        default:
            return "circle";
        }
    }

    readonly property string activeContentId: root.displayedProvider?.id ?? "idle"

    implicitHeight: root.vertical ? root.railPillLength + (root.badgeProviders.length > 0 ? root.badgeProviders.length
                                                                                           * (root.badgeSpacing
                                                                                              + root.badgeSize) : 0) : root.pillHeight
    implicitWidth: root.vertical ? root.railCrossSize : (root.displayedProvider?.width ?? root.idleWidth) + (root.badgeProviders.length > 0 ? root.badgeProviders.length * (root.badgeSpacing + root.badgeSize) : 0)

    Behavior on implicitWidth {
        enabled: !root.vertical
        NumberAnimation {
            duration: 350
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
        }
    }

    Behavior on implicitHeight {
        enabled: root.vertical
        NumberAnimation {
            duration: 350
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
        }
    }

    // B9.6 probe surface: capsule transparency on material/center-only.
    readonly property alias probeCapsuleColor: pill.color

    Rectangle {
        id: pill
        x: 0
        y: 0
        width: root.vertical ? root.railCrossSize : (root.displayedProvider?.width ?? root.idleWidth)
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
            NumberAnimation {
                duration: 350
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
            }
        }

        Behavior on height {
            enabled: root.vertical
            NumberAnimation {
                duration: 350
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
            }
        }

        HoverHandler {
            id: mediaHoverHandler
            enabled: root.activeContentId === "media"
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
                root.forceIdle = !root.forceIdle;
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
            id: mediaComponent
            DiMedia {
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
            id: lyricsComponent

            DiLyrics {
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
                    visible: di.vertical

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
                    visible: !di.vertical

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

    Column {
        id: badgesColumn
        visible: root.badgeProviders.length > 0 && root.vertical
        anchors {
            top: pill.bottom
            topMargin: root.badgeSpacing
            horizontalCenter: pill.horizontalCenter
        }
        spacing: root.badgeSpacing

        Repeater {
            model: root.badgeProviders
            delegate: Item {
                id: railBadgeItem
                required property var modelData
                width: root.badgeSize
                height: root.badgeSize

                MaterialShapeWrappedMaterialSymbol {
                    anchors.fill: parent
                    wrappedShape: MaterialShape.Shape.Cookie7Sided
                    color: root.isMaterial ? Appearance.colors.colPrimary : Appearance.colors.colLayer0
                    colSymbol: root.isMaterial ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                    text: root.iconForProviderId(railBadgeItem.modelData.id)
                    iconSize: Appearance.sizes.barUtilIconSize * BarScale.iconFor(root.widgetBar)
                    fill: 1
                    padding: 4
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.manualFocusId = railBadgeItem.modelData.id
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
                    onClicked: root.manualFocusId = badgeItem.modelData.id
                }
            }
        }
    }
}
