pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.commons
import qs.ui
import "../../commons/BarGeometry.js" as BarGeometry
import "../../services/BarDefaults.js" as BarDefaults
import "BarStyle.js" as BarStyle

// Separate Material 3 bar selected by `bar.appearanceStyle === "m3"`.
// It replaces modules/ii/bar/Bar.qml entirely while active (see ShellIiPanelsImpl),
// so it deliberately registers no IPC target and no GlobalShortcut: "bar" is
// owned by shell.qml and the shortcuts by modules/ii/bar/Bar.qml. Toggling
// GlobalStates.barOpen through either still drives this bar.
Scope {
    id: bar
    // Probe seam (scripts/dev/probe-bar.sh window phase): the last screen's
    // PanelWindow registers itself here so the runtime probe can read the
    // evaluated window/content geometry (D4e: multi-bar registers per window;
    // the probe takes the newest).
    property var windowProbe: null

    BluetoothPairingPrompt {}

    function islandState(): string {
        return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("state") : "UNAVAILABLE";
    }

    function islandLyricsState(): string {
        return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("lyrics") : "UNAVAILABLE";
    }

    function primaryOutputName(): string {
        return Quickshell.screens && Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
    }
    IpcHandler {
        target: "bar"

        function toggle(): string {
            GlobalStates.barOpen = !GlobalStates.barOpen;
            return GlobalStates.barOpen ? "OPEN" : "CLOSED";
        }

        function close(): string {
            GlobalStates.barOpen = false;
            return "CLOSED";
        }

        function open(): string {
            GlobalStates.barOpen = true;
            return "OPEN";
        }

        function status(): string {
            return JSON.stringify({
                barOpen: GlobalStates.barOpen,
                screenLocked: GlobalStates.screenLocked,
                horizontalWanted: bar.horizontalWanted,
                horizontalReady: bar.horizontalReady,
                screens: bar.screenSnapshots(),
                hosts: bar.hostStatusReport()
            });
        }
    }

    IpcHandler {
        target: "island"

        function state(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("state") : "UNAVAILABLE";
        }

        function timer(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("timer") : "UNAVAILABLE";
        }

        function recording(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("recording") : "UNAVAILABLE";
        }

        function lyrics(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("lyrics") : "UNAVAILABLE";
        }
    }

    IpcHandler {
        target: "timer"

        function status(): string {
            return JSON.stringify({
                kind: TimerState.activeKind,
                pomodoroRunning: TimerState.pomodoroRunning,
                pomodoroSecondsLeft: TimerState.pomodoroSecondsLeft,
                stopwatchRunning: TimerState.stopwatchRunning,
                stopwatchTime: TimerState.stopwatchTime,
                active: TimerState.hasActiveTimer,
                running: TimerState.activeTimerRunning,
                value: TimerState.activeTimerText,
                icon: TimerState.activeTimerIcon,
                content: bar.islandState()
            });
        }

        function start(): string {
            if (!TimerState.activeTimerRunning)
                TimerState.toggleActiveTimer();
            return status();
        }

        function pause(): string {
            if (TimerState.pomodoroRunning)
                TimerState.togglePomodoro();
            else if (TimerState.stopwatchRunning)
                TimerState.toggleStopwatch();
            return status();
        }

        function reset(): string {
            TimerState.resetActiveTimer();
            return status();
        }

        function pomodoro(): string {
            TimerState.togglePomodoro();
            return status();
        }

        function stopwatch(): string {
            TimerState.toggleStopwatch();
            return status();
        }
    }

    IpcHandler {
        target: "lyrics"

        function status(): string {
            return bar.islandLyricsState();
        }

        function refresh(): string {
            LyricsService.refresh();
            return status();
        }

        function setEnabled(value: string): string {
            PersonalizationConfig.setIslandShowLyrics(String(value) !== "false");
            return status();
        }

        function mediaLine(value: string): string {
            PersonalizationConfig.setLyricMediaFaceEnabled(String(value) === "true");
            return status();
        }

        function setSource(value: string): string {
            PersonalizationConfig.setLyricSource(String(value));
            LyricsService.refresh();
            return status();
        }

        function setTranslation(value: string): string {
            PersonalizationConfig.setLyricShowTranslation(String(value) !== "false");
            return status();
        }

        function offset(value: string): string {
            PersonalizationConfig.setLyricOffsetMs(Number(value));
            return status();
        }
    }

    IpcHandler {
        target: "recording"

        function status(): string {
            return JSON.stringify({
                video: {
                    state: RecordingService.state,
                    backend: RecordingService.backendState,
                    available: RecordingService.backendAvailable,
                    type: RecordingService.recordingType,
                    elapsed: RecordingService.elapsedText(),
                    path: RecordingService.outputPath,
                    error: RecordingService.errorMessage
                },
                audio: {
                    state: AudioRecordingService.state,
                    backend: AudioRecordingService.backendState,
                    available: AudioRecordingService.backendAvailable,
                    target: AudioRecordingService.targetKind,
                    elapsed: AudioRecordingService.elapsedText(),
                    path: AudioRecordingService.outputPath,
                    error: AudioRecordingService.errorMessage
                },
                island: bar.islandState()
            });
        }

        function start(): string {
            RecordingService.startOutput(bar.primaryOutputName());
            return status();
        }

        function startRegion(): string {
            RecordingService.startRegion(bar.primaryOutputName());
            return status();
        }

        function startGif(): string {
            RecordingService.startGif({
                "outputName": bar.primaryOutputName()
            });
            return status();
        }

        function stop(): string {
            RecordingService.stop();
            return status();
        }

        function audioStart(target: string): string {
            AudioRecordingService.start(String(target || "microphone"));
            return status();
        }

        function audioStop(): string {
            AudioRecordingService.stop();
            return status();
        }

        function clear(): string {
            RecordingService.clear();
            AudioRecordingService.clear();
            return status();
        }
    }

    IpcHandler {
        target: "bluetoothPairing"

        function status(): string {
            return JSON.stringify({
                available: BluetoothPairingAgent.available,
                running: BluetoothPairingAgent.running,
                state: BluetoothPairingAgent.state,
                kind: BluetoothPairingAgent.requestKind,
                deviceName: BluetoothPairingAgent.deviceName,
                deviceAddress: BluetoothPairingAgent.deviceAddress,
                passkey: BluetoothPairingAgent.passkey,
                prompt: BluetoothPairingAgent.promptActive,
                result: BluetoothPairingAgent.lastResult,
                answer: BluetoothPairingAgent.lastAnswer,
                error: BluetoothPairingAgent.errorMessage
            });
        }

        function start(): string {
            BluetoothPairingAgent.start();
            return status();
        }

        function stop(): string {
            BluetoothPairingAgent.stop();
            return status();
        }

        function accept(): string {
            BluetoothPairingAgent.accept();
            return status();
        }

        function reject(): string {
            BluetoothPairingAgent.reject();
            return status();
        }

        function passkey(value: string): string {
            BluetoothPairingAgent.submitPasskey(String(value || ""));
            return status();
        }

        function pin(value: string): string {
            BluetoothPairingAgent.submitPin(String(value || ""));
            return status();
        }
    }

    IpcHandler {
        target: "dockToPanel"

        function status(): string {
            return JSON.stringify({
                ready: DockPinned.ready,
                pinned: DockPinned.pinned,
                resolved: DockPinned.pinned.map(id => {
                    const entry = ApplicationService.findById(id);
                    return {
                        id: id,
                        name: entry ? String(entry.name || "") : "",
                        icon: entry ? String(entry.icon || "") : ""
                    };
                })
            });
        }

        function setPinned(value: string): string {
            const raw = String(value || "").trim();
            let list = [];
            if (raw.startsWith("[")) {
                try {
                    list = JSON.parse(raw);
                } catch (error) {
                    return JSON.stringify({
                        error: String(error)
                    });
                }
            } else if (raw.length > 0) {
                list = raw.split(/[|,]/).map(item => item.trim()).filter(item => item.length > 0);
            }
            if (Array.isArray(list))
                DockPinned.setPinnedIds(list);
            return status();
        }

        function toggle(appId: string): string {
            DockPinned.toggle(String(appId || ""));
            return status();
        }
    }

    IpcHandler {
        target: "updates"

        function status(): string {
            return JSON.stringify({
                state: UpdatesService.state,
                count: UpdatesService.count,
                official: UpdatesService.officialCount,
                aur: UpdatesService.aurCount,
                advised: UpdatesService.updateAdvised,
                stronglyAdvised: UpdatesService.updateStronglyAdvised,
                officialPackages: UpdatesService.officialPackages,
                aurPackages: UpdatesService.aurPackages,
                error: UpdatesService.errorMessage
            });
        }

        function refresh(): string {
            UpdatesService.refresh();
            return status();
        }
    }

    // D4e multi-bar (dux ShellCore pattern): the rebuild signature decides
    // WHICH entries own windows; only identity/routing changes rebuild
    // (style edits flow through the live barConfig bindings below).
    readonly property string layoutState: PersonalizationConfig.barLayoutStateJson()

    // Horizontal windows must claim their exclusive zones before vertical
    // ones layout against them (dux ShellCore order): vertical hosts wait
    // until every horizontal host has windows.
    readonly property int horizontalWanted: JSON.parse(bar.layoutState).filter(entry => entry.enabled && entry.position !== "left" && entry.position !== "right").length
    property int horizontalReady: 0
    onHorizontalWantedChanged: bar.syncHorizontalReady()

    function syncHorizontalReady(): void {
        let ready = 0;
        for (let index = 0; index < hostRepeater.count; index += 1) {
            const delegate = hostRepeater.itemAt(index);
            if (delegate && delegate.hostReady && !delegate.entryVertical)
                ready += 1;
        }
        bar.horizontalReady = ready;
    }

    function screenSnapshots(): var {
        return (Quickshell.screens || []).map(screen => ({
                    name: String(screen?.name ?? ""),
                    width: Math.round(Number(screen?.width ?? 0)),
                    height: Math.round(Number(screen?.height ?? 0))
                }));
    }

    function screenSummary(): string {
        return bar.screenSnapshots().map(screen => (screen.name || "<empty>") + ":" + screen.width + "x" + screen.height).join(", ");
    }

    function hostStatusReport(): var {
        const out = [];
        for (let index = 0; index < hostRepeater.count; index += 1) {
            const delegate = hostRepeater.itemAt(index);
            if (!delegate)
                continue;
            out.push(delegate.statusSnapshot());
        }
        return out;
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            LogService.info("bar", "Screens changed: " + bar.screenSummary());
        }
    }

    // Probe seam (scripts/dev/probe-bar.sh d4e): the instantiated host
    // topology — entry ids, routing and window counts.
    function probeHostReport(): string {
        const out = [];
        for (let index = 0; index < hostRepeater.count; index += 1) {
            const delegate = hostRepeater.itemAt(index);
            if (!delegate)
                continue;
            out.push({
                "id": delegate.modelData ? delegate.modelData.id : "",
                "enabled": delegate.modelData ? delegate.modelData.enabled === true : false,
                "position": delegate.modelData ? delegate.modelData.position : "",
                "windows": delegate.windowCount
            });
        }
        return JSON.stringify(out);
    }

    // Probe seam: a specific entry's first window (per-bar content checks).
    function probeHostWindow(id): var {
        for (let index = 0; index < hostRepeater.count; index += 1) {
            const delegate = hostRepeater.itemAt(index);
            if (delegate && delegate.modelData && delegate.modelData.id === id)
                return delegate.probeWindow ?? null;
        }
        return null;
    }

    // The Repeater needs an Item parent to materialize delegates (Scope is
    // non-visual); the hosts multiply layer-shell windows, never visual
    // children, so a bare container is enough.
    Item {
        id: hostContainer

        Repeater {
            id: hostRepeater

            model: JSON.parse(bar.layoutState)

            delegate: Item {
                id: barHost

                required property var modelData
                // Live entry binding: re-resolves whenever the store reassigns
                // (every mutation clone), so the window tree tracks its own
                // entry's axes without touching the settings-facing views.
                readonly property var barConfig: PersonalizationConfig.barConfigById(barHost.modelData.id)
                readonly property bool entryVertical: barHost.modelData.position === "left" || barHost.modelData.position === "right"
                // Windows exist only while the entry is enabled and the unit
                // gates pass (barOpen stays unit-global; per-entry visibility
                // is the `enabled` flag; vertical hosts wait for every
                // horizontal host — dux exclusive-zone claim order). Under
                // ext-session-lock-v1 the compositor covers layer surfaces,
                // so keeping the surface alive avoids DPMS/suspend remap loss.
                readonly property bool windowsActive: barHost.modelData.enabled === true && GlobalStates.barOpen && (!barHost.entryVertical || bar.horizontalReady >= bar.horizontalWanted)
                // A host counts as ready once its window tree instantiated (the
                // same item-level readiness dux ShellCore counts).
                readonly property bool hostReady: hostWindows.status === Loader.Ready
                readonly property int windowCount: hostWindows.item ? hostWindows.item.windowCount : 0
                // Probe seam: this host's first window (content inspection
                // per entry; the Scope-level windowProbe takes the newest
                // registration, which follows the signature sort, not us).
                property var probeWindow: null

                function statusSnapshot(): var {
                    return {
                        id: barHost.modelData ? barHost.modelData.id : "",
                        enabled: barHost.modelData ? barHost.modelData.enabled === true : false,
                        position: barHost.modelData ? barHost.modelData.position : "",
                        windowsActive: barHost.windowsActive,
                        loaderStatus: hostWindows.status,
                        windowCount: barHost.windowCount,
                        windows: hostWindows.item ? hostWindows.item.windowSnapshots() : []
                    };
                }

                onHostReadyChanged: bar.syncHorizontalReady()
                Component.onDestruction: bar.syncHorizontalReady()

                // Declared INSIDE the delegate: the body reads the
                // delegate-local barHost id — ids resolve lexically at the
                // declaration scope, never the instantiation site.
                Component {
                    id: hostWindowsComponent

                    Item {
                        id: barWindows

                        readonly property int windowCount: screenVariants.instances.length

                        function windowSnapshots(): var {
                            const out = [];
                            const instances = screenVariants.instances || [];
                            for (let index = 0; index < instances.length; index += 1) {
                                const loader = instances[index];
                                const win = loader ? loader.item : null;
                                out.push({
                                    screen: String(win?.screen?.name ?? loader?.modelData?.name ?? ""),
                                    width: Math.round(Number(win?.width ?? 0)),
                                    height: Math.round(Number(win?.height ?? 0)),
                                    visible: win ? win.visible === true : false,
                                    active: loader ? loader.active === true : false
                                });
                            }
                            return out;
                        }

                        Variants {
                            id: screenVariants

                            // For each monitor of THIS entry (the per-bar
                            // screenList; empty = every screen, no match falls
                            // back to every screen). Drop QtWayland's empty-name
                            // placeholder screens created during DPMS/suspend.
                            model: {
                                const screens = (Quickshell.screens || []).filter(screen => String(screen?.name ?? "").length > 0);
                                const list = barHost.barConfig?.axes?.screenList ?? [];
                                if (!list || list.length === 0)
                                    return screens;
                                const matched = screens.filter(screen => list.includes(String(screen.name)));
                                return matched.length > 0 ? matched : screens;
                            }
                            LazyLoader {
                                id: barLoader

                                active: barLoader.modelData !== null && String(barLoader.modelData.name || "").length > 0
                                required property ShellScreen modelData
                                component: PanelWindow { // Bar window
                                    id: barRoot
                                    screen: barLoader.modelData

                                    // D4e: this window's entry (live binding; the defaults table
                                    // keeps geometry sane through a signature reshuffle).
                                    readonly property var barConfig: barHost.barConfig
                                    readonly property var axes: barRoot.barConfig?.axes ?? BarDefaults.DEFAULTS
                                    readonly property var styleContext: BarStyle.resolve(barRoot.axes, {
                                        gapsOut: Config.options.bar.m3.gapsOut,
                                        shellRadius: barRoot.shellRadius,
                                        centerOnly: barRoot.centerOnly
                                    })
                                    readonly property bool showBarBackground: barRoot.styleContext.backplate
                                    readonly property color resolvedSurfaceColor: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, barRoot.axes)
                                    readonly property real barVisualOpacity: Math.max(0, Math.min(1, Number(barRoot.axes.barOpacity ?? 1)))

                                    // D4c bar shell radius axis (see BarContent.shellRadius);
                                    // every screen-corner decorator below reads this alias.
                                    readonly property real shellRadius: PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.screenRounding, barRoot.axes)
                                    // D4c/D4f percent length + sideMargin (-1 Auto -> gapsOut on floating backplate).
                                    readonly property real sideMarginPx: {
                                        const percent = barRoot.axes.sideMarginPercent;
                                        if (percent > 0) {
                                            const span = barRoot.vertical ? (barRoot.screen?.height ?? 0) : (barRoot.screen?.width ?? 0);
                                            if (span > 0)
                                                return Math.round(span * percent / 100);
                                        }
                                        return PersonalizationConfig.resolvedBarSideMargin(barRoot.axes);
                                    }

                                    Component.onDestruction: {
                                        if (bar.windowProbe === barRoot)
                                            bar.windowProbe = null;
                                        LogService.info("bar", "Bar window destroyed: " + (barRoot.barConfig?.id ?? "") + " on " + (barRoot.outputName || "<empty>"));
                                    }

                                    Connections {
                                        id: realFrameConnection
                                        target: barRoot.contentItem ? barRoot.contentItem.Window.window : null
                                        function onFrameSwapped(): void {
                                            realFrameConnection.enabled = false;
                                            ShellStartupService.recordRealFirstFrame("bar");
                                        }
                                    }

                                    Timer {
                                        id: showBarTimer
                                        interval: BarDefaults.SUPER_REVEAL_DELAY_MS
                                        repeat: false
                                        onTriggered: {
                                            barRoot.superShow = true;
                                        }
                                    }
                                    Connections {
                                        target: GlobalStates
                                        function onSuperDownChanged() {
                                            // D4h: the reveal toggle moved to the entry axis
                                            // (superReveal) — per-bar truth, was the bridge
                                            // global showWhenPressingSuper.enable.
                                            if (barRoot.axes.superReveal !== true)
                                                return;
                                            if (GlobalStates.superDown)
                                                showBarTimer.restart();
                                            else {
                                                showBarTimer.stop();
                                                barRoot.superShow = false;
                                            }
                                        }
                                    }
                                    property bool superShow: false
                                    // D4d behavior axes (bar-config.md D4d). autoHideDelay is the
                                    // hide grace after the pointer leaves (0 = the pre-D4d
                                    // immediate slide); autoHideStrict (D4d-2) unpins the
                                    // popup-class holds (context menu, media popup) — the sidebar
                                    // holds stay pinned, those surfaces grow from the bar edge
                                    // geometrically; hideOnFullscreen raises the bar to Overlay
                                    // and forces the autoHide channel while a fullscreen toplevel
                                    // covers the output (default off = the pre-D4d Top layer).
                                    readonly property bool strictHide: barRoot.axes.autoHideStrict === true
                                    readonly property real hideDelay: barRoot.axes.autoHideDelay ?? 0
                                    readonly property bool hideOnFullscreenAxis: barRoot.axes.hideOnFullscreen === true
                                    // D4d click-through: the input mask shrinks to the three lane
                                    // rects (clicks on bar gaps fall through to the windows
                                    // below). Edge-scroll areas and scroll hints go dead in this
                                    // mode — registered boundary, they live in the gaps.
                                    readonly property bool clickThroughEnabled: barRoot.axes.clickThrough === true
                                    // D4d lane mask surfaces (the single BarContent host).
                                    readonly property var laneMaskLeft: barRoot.barContent ? barRoot.barContent.laneMaskLeft : null
                                    readonly property var laneMaskMiddle: barRoot.barContent ? barRoot.barContent.laneMaskMiddle : null
                                    readonly property var laneMaskRight: barRoot.barContent ? barRoot.barContent.laneMaskRight : null
                                    readonly property bool fullscreenAutoHide: barRoot.hideOnFullscreenAxis && CompositorDriver.available && CompositorDriver.fullscreenToplevelOnScreen(barRoot.outputName) && !(CompositorDriver.gameOutputs && CompositorDriver.gameOutputs[barRoot.outputName] === true)
                                    // D4h smart hide (bar-config.md D4h, noctalia smart_auto_hide
                                    // semantics): while the active workspace of this output has
                                    // windows the autoHide channel engages; while it is empty the
                                    // bar parks shown with its reservation. Empty workspace in a
                                    // driver-less environment (probes) reads as parked.
                                    readonly property bool smartHideAxis: barRoot.axes.autoHideSmart === true
                                    readonly property var activeWorkspace: CompositorDriver.available ? CompositorDriver.activeWorkspaceForOutput(barRoot.outputName) : null
                                    readonly property bool workspaceHasWindows: barRoot.smartHideAxis && CompositorDriver.available && (CompositorDriver.windowsForWorkspace(barRoot.activeWorkspace?.id ?? -1).length > 0)
                                    readonly property bool autoHideEnabled: (barRoot.axes.autoHide === true) || barRoot.fullscreenAutoHide || (barRoot.smartHideAxis && barRoot.workspaceHasWindows)
                                    // D4h: the reservation toggle moved to the entry axis
                                    // (pushWindows) — was the bridge global of the same name.
                                    readonly property bool pushWindowsWhenShown: barRoot.axes.pushWindows === true
                                    // D4h workspace-switch peek (bar-config.md D4h, noctalia
                                    // show_on_workspace_switch cadence): a workspace change on
                                    // this output briefly reveals a hidden bar — debounced, then
                                    // parked for PEEK_STAY_MS. The probe drives
                                    // noteWorkspaceSwitch() directly (no compositor workspace
                                    // events in the harness).
                                    readonly property bool peekEnabled: (barRoot.axes.autoHide === true || barRoot.smartHideAxis) && barRoot.axes.peekOnWorkspaceSwitch === true
                                    property bool peekShow: false
                                    // Last-seen active workspace id; -2 = untracked (peek off).
                                    readonly property int peekWorkspaceId: barRoot.peekEnabled && barRoot.activeWorkspace ? (barRoot.activeWorkspace.id ?? -1) : -2
                                    property int lastPeekWorkspaceId: -2
                                    onPeekWorkspaceIdChanged: {
                                        // A valid -> valid transition is a real switch; the first
                                        // assignment (driver connecting, peek toggled on) is not.
                                        if (barRoot.peekWorkspaceId >= 0 && barRoot.lastPeekWorkspaceId >= 0 && barRoot.peekWorkspaceId !== barRoot.lastPeekWorkspaceId)
                                            barRoot.noteWorkspaceSwitch();
                                        barRoot.lastPeekWorkspaceId = barRoot.peekWorkspaceId;
                                    }
                                    function noteWorkspaceSwitch(): void {
                                        if (!barRoot.peekEnabled)
                                            return;
                                        peekDebounce.restart();
                                    }
                                    Timer {
                                        id: peekDebounce
                                        interval: BarDefaults.PEEK_DEBOUNCE_MS
                                        repeat: false
                                        onTriggered: {
                                            if (barRoot.peekEnabled) {
                                                barRoot.peekShow = true;
                                                peekStay.restart();
                                            }
                                        }
                                    }
                                    Timer {
                                        id: peekStay
                                        interval: BarDefaults.PEEK_STAY_MS
                                        repeat: false
                                        onTriggered: barRoot.peekShow = false
                                    }
                                    onPeekEnabledChanged: {
                                        if (!barRoot.peekEnabled) {
                                            peekDebounce.stop();
                                            peekStay.stop();
                                            barRoot.peekShow = false;
                                        }
                                    }
                                    // dux gapEnterSuppressed lineage (DBarBody): with
                                    // click-through the hidden bar's mask is the full band but
                                    // the revealed bar's mask is lanes-only, so a pointer over a
                                    // gap is unknowable. An enter only reveals once it reaches
                                    // the edge strip; anything else (including the spurious
                                    // enter generated by the mask expanding under a resting
                                    // pointer) keeps the bar hidden.
                                    property bool gapEnterSuppressed: false
                                    // Reveal grace: while held, the slide-out stays parked even
                                    // though mustShow dropped (the pointer may come right back).
                                    // Initial false: changed handlers do not fire for initial
                                    // binding values, so a boot-time autoHide config must find
                                    // the bar already in the hidden half of the state.
                                    property bool hideHold: false
                                    readonly property bool overviewOwnsEdge: GlobalStates.overviewOpen || CompositorDriver.inOverview
                                    readonly property string outputName: barRoot.screen?.name ?? ""
                                    readonly property bool materialHug: barRoot.styleContext.isLaneHug
                                    readonly property bool panelStyle: barRoot.styleContext.isSquare
                                    // B9.4: `edge` is the window-anchor truth; `vertical` is the
                                    // same fact in the form every ported widget already reads.
                                    readonly property string edge: barRoot.axes.position
                                    readonly property bool vertical: barRoot.edge === "left" || barRoot.edge === "right"
                                    readonly property bool deadPixel: Config.options.interactions.deadPixelWorkaround.enable
                                    readonly property bool anchoredTop: barRoot.edge === "top" || barRoot.vertical
                                    readonly property bool anchoredBottom: barRoot.edge === "bottom" || barRoot.vertical
                                    readonly property bool anchoredLeft: barRoot.edge === "left" || !barRoot.vertical
                                    readonly property bool anchoredRight: barRoot.edge === "right" || !barRoot.vertical
                                    readonly property real thickness: barRoot.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(barRoot.axes) : PersonalizationConfig.resolvedBarHeight(barRoot.axes)
                                    // B9.5/D4f outer margins: edgeMargin 0 = flush, >0 = floating.
                                    readonly property real edgeMargin: barRoot.axes.edgeMargin
                                    readonly property real innerMargin: barRoot.axes.innerMargin ?? 0
                                    readonly property real sideMargin: barRoot.sideMarginPx
                                    // D4g 批四b corner junction: this entry's tuck insets from the
                                    // shared topology projection (ScreenBarLayout) — a later bar
                                    // insets the corner ends an earlier perpendicular bar owns.
                                    // Zero everywhere for a solo bar (or one owning its corners).
                                    readonly property var tuckMargins: ScreenBarLayout.tuckMargins(barRoot.screen, barRoot.barConfig.id)
                                    // The margins and the reserved exclusive zone share one pure
                                    // implementation (commons/BarGeometry.js) with the probe.
                                    readonly property var windowMargins: {
                                        const em = barRoot.styleContext.isFramed ? 0 : barRoot.edgeMargin;
                                        const sm = barRoot.styleContext.isFramed ? 0 : barRoot.sideMarginPx;
                                        const own = BarGeometry.margins(barRoot.edge, barRoot.vertical, em, sm, barRoot.autoHideEnabled, barRoot.deadPixel);
                                        return {
                                            top: own.top + barRoot.tuckMargins.top,
                                            bottom: own.bottom + barRoot.tuckMargins.bottom,
                                            left: own.left + barRoot.tuckMargins.left,
                                            right: own.right + barRoot.tuckMargins.right
                                        };
                                    }
                                    readonly property real bleedPx: (barRoot.axes.bleedInset === true && !barRoot.autoHideEnabled && barRoot.axes.nonExclusive !== true) ? (1.0 / Math.max(1, barRoot.screen?.devicePixelRatio ?? 1)) : 0
                                    readonly property real shownExclusiveZone: Math.max(0, BarGeometry.exclusiveZone(barRoot.vertical, barRoot.axes.barThickness, barRoot.axes.verticalThickness, barRoot.styleContext.boostExtra, barRoot.innerMargin) - barRoot.bleedPx)
                                    // The content is instantiated exactly once, by the active
                                    // orientation branch (B8.6: a second copy stole islandHost and
                                    // doubled every service consumer).
                                    readonly property Item barContent: contentLoader.item
                                    readonly property bool centerOnly: barRoot.barContent?.centerOnly ?? false
                                    readonly property real centerPillX: barRoot.barContent?.centerPillX ?? 0
                                    readonly property real centerPillWidth: barRoot.barContent?.centerPillWidth ?? 0
                                    readonly property real centerPillY: barRoot.barContent?.centerPillY ?? 0
                                    // Probe surface: where the orientation loader actually sits in
                                    // the window (the item's own x/y is always 0).
                                    readonly property real contentOffsetX: contentLoader.x
                                    readonly property real contentOffsetY: contentLoader.y
                                    readonly property int leftLaneCount: (barRoot.barContent?.effectiveLeftLayout ?? []).length
                                    readonly property int rightLaneCount: (barRoot.barContent?.effectiveRightLayout ?? []).length
                                    property bool contextMenuHold: false
                                    property bool leftSidebarHold: false
                                    property bool rightSidebarHold: false
                                    property bool mediaControlsHold: false
                                    property bool controlPanelHold: false
                                    property bool styleEditorHold: false
                                    readonly property bool interactionHold: contextMenuHold || leftSidebarHold || rightSidebarHold || mediaControlsHold || controlPanelHold || styleEditorHold
                                    readonly property int showDelayMs: Math.max(0, barRoot.axes.autoShowDelay ?? 0)
                                    property bool pointerRevealReady: false
                                    readonly property bool rawPointerHover: !overviewOwnsEdge && hoverRegion.containsMouse && !barRoot.gapEnterSuppressed
                                    onRawPointerHoverChanged: {
                                        if (!barRoot.rawPointerHover) {
                                            showDelayTimer.stop();
                                            barRoot.pointerRevealReady = false;
                                        } else if (!barRoot.autoHideEnabled || barRoot.showDelayMs <= 0 || barRoot.hideHold) {
                                            showDelayTimer.stop();
                                            barRoot.pointerRevealReady = true;
                                        } else {
                                            showDelayTimer.restart();
                                        }
                                    }
                                    Timer {
                                        id: showDelayTimer
                                        interval: Math.max(1, barRoot.showDelayMs)
                                        repeat: false
                                        onTriggered: {
                                            if (barRoot.rawPointerHover)
                                                barRoot.pointerRevealReady = true;
                                        }
                                    }
                                    readonly property bool pointerShow: barRoot.pointerRevealReady && barRoot.rawPointerHover
                                    readonly property bool hideForOverview: barRoot.axes.hideOnOverview === true && barRoot.overviewOwnsEdge
                                    property bool mustShow: pointerShow || superShow || interactionHold || peekShow
                                    property bool reservationActive: false
                                    onMustShowChanged: {
                                        if (barRoot.mustShow) {
                                            hideHoldTimer.stop();
                                            barRoot.hideHold = true;
                                            // dux revealSettle lineage: input-mask updates lag the
                                            // slide transition, generating spurious enter/leave
                                            // pairs; hides wait until the mask settles.
                                            if (barRoot.clickThroughEnabled && barRoot.autoHideEnabled)
                                                revealSettle.restart();
                                        } else if (revealSettle.running) {
                                            // Deferred: re-evaluated when the settle fires.
                                        } else if (barRoot.autoHideEnabled && barRoot.hideDelay > 0) {
                                            hideHoldTimer.restart();
                                        } else {
                                            barRoot.hideHold = false;
                                        }
                                    }
                                    onAutoHideEnabledChanged: {
                                        if (barRoot.autoHideEnabled && !barRoot.mustShow && barRoot.hideDelay > 0)
                                            hideHoldTimer.restart();
                                        else
                                            barRoot.hideHold = barRoot.mustShow || !barRoot.autoHideEnabled;
                                        syncReservation();
                                    }

                                    // dux inEdgeStrip lineage: the reveal strip is a generous
                                    // slice of the band at the screen edge (never just the 2px
                                    // hover region), so a click-through reveal needs a real
                                    // edge approach, not a stray enter over a gap.
                                    function inEdgeStrip(): bool {
                                        const strip = Math.max(8, barRoot.thickness * 0.15);
                                        const x = hoverRegion.mouseX;
                                        const y = hoverRegion.mouseY;
                                        // The reveal strip hugs the output edge; in
                                        // framed mode this window spans the whole
                                        // output, so the far edges read window size.
                                        switch (barRoot.edge) {
                                        case "bottom":
                                            return y >= barRoot.height - strip;
                                        case "left":
                                            return x <= strip;
                                        case "right":
                                            return x >= barRoot.width - strip;
                                        default:
                                            return y <= strip;
                                        }
                                    }

                                    Timer {
                                        id: hideHoldTimer
                                        interval: Math.max(0, barRoot.hideDelay)
                                        repeat: false
                                        onTriggered: barRoot.hideHold = false
                                    }

                                    Timer {
                                        id: revealSettle
                                        interval: 600
                                        repeat: false
                                        onTriggered: {
                                            if (!barRoot.mustShow) {
                                                if (barRoot.autoHideEnabled && barRoot.hideDelay > 0)
                                                    hideHoldTimer.restart();
                                                else
                                                    barRoot.hideHold = false;
                                            }
                                        }
                                    }

                                    exclusionMode: ExclusionMode.Ignore
                                    exclusiveZone: barRoot.axes.nonExclusive === true ? 0 : (!autoHideEnabled ? shownExclusiveZone : (pushWindowsWhenShown && reservationActive ? shownExclusiveZone : 0))
                                    readonly property real shadowPad: (barRoot.styleContext.shadowEnabled && !barRoot.styleContext.isFramed) ? 14 : 0
                                    WlrLayershell.namespace: "nyxuri-shell-bar"
                                    // Upstream raised the bar to Overlay only while a Hyprland
                                    // special workspace sat over a fullscreen window. Niri has no
                                    // special workspace, so the bar stays on Top and fullscreen
                                    // windows cover it, which is what iNiR's own bar does too.
                                    // D4d exception: hideOnFullscreen deliberately raises the
                                    // bar to Overlay so the reveal channel stays alive above a
                                    // fullscreen toplevel (default off keeps the Top layer).
                                    WlrLayershell.layer: barRoot.fullscreenAutoHide ? WlrLayer.Overlay : WlrLayer.Top
                                    implicitHeight: barRoot.vertical ? 0 : (barRoot.styleContext.isFramed ? Math.max(0, Math.round(barRoot.screen?.height ?? 0)) : (barRoot.thickness + Math.max(barRoot.shellRadius, barRoot.shadowPad)))
                                    implicitWidth: barRoot.vertical ? (barRoot.styleContext.isFramed ? Math.max(0, Math.round(barRoot.screen?.width ?? 0)) : (barRoot.thickness + Math.max(barRoot.shellRadius, barRoot.shadowPad))) : 0
                                    // When Overlay-layer, bar shares a layer with the screen-corner click zones (ScreenCorners.qml)
                                    // and same-layer overlap is resolved by stacking, not layer priority - bar was winning and
                                    // swallowing the tiny corner-open hit rects. Carve them out of the bar's own mask so clicks
                                    // reach the corners underneath. Only relevant on the edge the bar and corners share.
                                    // The corner-open cutout only mattered while the bar was raised
                                    // to Overlay and shared a layer with the screen-corner click
                                    // zones. On Top layer the corners are already above it.
                                    property int cornerOpenCutHeight: (autoHideEnabled && !barRoot.vertical) ? Math.max(1, Config.options?.bar?.autoHide?.hoverRegionWidth ?? 2) : 0
                                    mask: Region {
                                        // D4d click-through: the full-bar hit region is replaced
                                        // by the three lane rects (empty lanes collapse away), so
                                        // clicks on the bar's gaps fall through to the windows
                                        // below — dux section masking lineage. The edge strip
                                        // stays so a hidden bar can still be revealed.
                                        Region {
                                            item: barRoot.hideForOverview ? null : (barRoot.clickThroughEnabled ? null : hoverMaskRegion)
                                        }
                                        Region {
                                            item: barRoot.hideForOverview ? null : (barRoot.clickThroughEnabled ? barRoot.laneMaskLeft : null)
                                        }
                                        Region {
                                            item: barRoot.hideForOverview ? null : (barRoot.clickThroughEnabled ? barRoot.laneMaskMiddle : null)
                                        }
                                        Region {
                                            item: barRoot.hideForOverview ? null : (barRoot.clickThroughEnabled ? barRoot.laneMaskRight : null)
                                        }
                                        // Keep a fixed screen-edge hit strip while barContent is
                                        // translated off-screen. Anchoring the only hit region to
                                        // the moving bar made M3 hide correctly but unable to reveal
                                        // reliably on some layer-shell/compositor combinations.
                                        Region {
                                            item: barRoot.hideForOverview ? null : autoHideEdgeRegion
                                        }
                                        Region {
                                            intersection: Intersection.Subtract
                                            x: 0
                                            y: barRoot.edge === "bottom" ? (barRoot.height - barRoot.cornerOpenCutHeight) : 0
                                            width: barRoot.edgeCornerReserve(true)
                                            height: barRoot.cornerOpenCutHeight
                                        }
                                        Region {
                                            intersection: Intersection.Subtract
                                            x: barRoot.width - barRoot.edgeCornerReserve(false)
                                            y: barRoot.edge === "bottom" ? (barRoot.height - barRoot.cornerOpenCutHeight) : 0
                                            width: barRoot.edgeCornerReserve(false)
                                            height: barRoot.cornerOpenCutHeight
                                        }
                                    }
                                    color: "transparent"

                                    function edgeCornerName(left: bool): string {
                                        const bottom = barRoot.edge === "bottom";
                                        return bottom ? (left ? "bottomLeft" : "bottomRight") : (left ? "topLeft" : "topRight");
                                    }

                                    function edgeCornerReserve(left: bool): real {
                                        if (!autoHideEnabled)
                                            return 0;
                                        const corner = edgeCornerName(left);
                                        let reserve = 0;
                                        const orbitEnabled = CompositorDriver.available && (Config.options?.panelFamily ?? "ii") === "ii" && (Config.options?.orbit?.enable ?? true) && (Config.options?.orbit?.hotCornerEnable ?? true);
                                        if (orbitEnabled && String(Config.options?.orbit?.hotCorner ?? "topRight") === corner)
                                            reserve = Math.max(reserve, Config.options?.orbit?.hotCornerSize ?? 12);
                                        const sidebarCornerEnabled = Config.options?.sidebar?.cornerOpen?.enable ?? false;
                                        const sidebarCornerBottom = Config.options?.sidebar?.cornerOpen?.bottom ?? false;
                                        if (sidebarCornerEnabled && sidebarCornerBottom === (barRoot.edge === "bottom"))
                                            reserve = Math.max(reserve, Config.options?.sidebar?.cornerOpen?.cornerRegionWidth ?? 20);
                                        return reserve;
                                    }

                                    function syncReservation(): void {
                                        reservationShowTimer.stop();
                                        reservationHideTimer.stop();
                                        if (!autoHideEnabled || !pushWindowsWhenShown) {
                                            reservationActive = false;
                                            return;
                                        }
                                        if (interactionHold) {
                                            reservationActive = true;
                                            return;
                                        }
                                        if (pointerShow)
                                            reservationShowTimer.restart();
                                        else if (reservationActive && !barRoot.hideHold)
                                            reservationHideTimer.restart();
                                    }

                                    onPointerShowChanged: syncReservation()
                                    onInteractionHoldChanged: syncReservation()
                                    onPushWindowsWhenShownChanged: syncReservation()
                                    Component.onCompleted: {
                                        barHost.probeWindow = barRoot;
                                        bar.windowProbe = barRoot;
                                        syncReservation();
                                        LogService.info("bar", "Bar window created: " + (barRoot.barConfig?.id ?? "") + " on " + (barRoot.outputName || "<empty>"));
                                    }

                                    Timer {
                                        id: reservationShowTimer
                                        interval: Appearance.animationsEnabled ? Appearance.animation.elementMoveEnter.duration : 1
                                        onTriggered: {
                                            if (barRoot.autoHideEnabled && barRoot.pushWindowsWhenShown && (barRoot.pointerShow || barRoot.interactionHold))
                                                barRoot.reservationActive = true;
                                        }
                                    }

                                    Timer {
                                        id: reservationHideTimer
                                        interval: Appearance.animationsEnabled ? Appearance.animation.elementMoveEnter.duration : 1
                                        onTriggered: {
                                            if (!barRoot.pointerShow && !barRoot.interactionHold && !barRoot.hideHold)
                                                barRoot.reservationActive = false;
                                        }
                                    }

                                    Connections {
                                        target: GlobalStates
                                        function onActiveContextMenuCountChanged(): void {
                                            if (GlobalStates.activeContextMenuCount <= 0)
                                                barRoot.contextMenuHold = false;
                                            else if (barRoot.pointerShow && !barRoot.strictHide)
                                                barRoot.contextMenuHold = true;
                                        }
                                        function onSidebarLeftOpenChanged(): void {
                                            if (!GlobalStates.sidebarLeftOpen)
                                                barRoot.leftSidebarHold = false;
                                            else if (barRoot.pointerShow && GlobalStates.sidebarLeftPresentationOutput === barRoot.outputName)
                                                barRoot.leftSidebarHold = true;
                                        }
                                        function onSidebarRightOpenChanged(): void {
                                            if (!GlobalStates.sidebarRightOpen)
                                                barRoot.rightSidebarHold = false;
                                            else if (barRoot.pointerShow && GlobalStates.sidebarRightPresentationOutput === barRoot.outputName)
                                                barRoot.rightSidebarHold = true;
                                        }
                                        function onMediaControlsOpenChanged(): void {
                                            if (!GlobalStates.mediaControlsOpen)
                                                barRoot.mediaControlsHold = false;
                                            else if (barRoot.pointerShow && !barRoot.strictHide)
                                                barRoot.mediaControlsHold = true;
                                        }
                                        function onControlPanelOpenChanged(): void {
                                            if (!GlobalStates.controlPanelOpen)
                                                barRoot.controlPanelHold = false;
                                            else if (barRoot.pointerShow)
                                                barRoot.controlPanelHold = true;
                                        }
                                        function onBarStyleEditorOpenChanged(): void {
                                            barRoot.styleEditorHold = GlobalStates.barStyleEditorOpen;
                                        }
                                    }

                                    Item {
                                        id: autoHideEdgeRegion
                                        // A fixed screen-edge strip so a translated-away bar can
                                        // still be revealed. Horizontal bars reserve a horizontal
                                        // strip, vertical bars a vertical one.
                                        readonly property real strip: Math.max(1, Config.options?.bar?.autoHide?.hoverRegionWidth ?? 2)
                                        x: barRoot.vertical ? (barRoot.edge === "right" ? parent.width - width : 0) : 0
                                        y: barRoot.vertical ? 0 : (barRoot.edge === "bottom" ? parent.height - height : 0)
                                        width: barRoot.vertical ? (barRoot.autoHideEnabled ? strip : 0) : parent.width
                                        height: barRoot.vertical ? parent.height : (barRoot.autoHideEnabled ? strip : 0)
                                    }

                                    // Positioning
                                    anchors {
                                        top: barRoot.anchoredTop
                                        bottom: barRoot.anchoredBottom
                                        left: barRoot.anchoredLeft
                                        right: barRoot.anchoredRight
                                    }

                                    // B9.5: outer margins split into the normal axis (edgeMargin)
                                    // and the along-bar axis (sideMargin). The layer gap and the
                                    // dead-pixel workaround still ride on top of those.
                                    margins {
                                        top: barRoot.windowMargins.top
                                        bottom: barRoot.windowMargins.bottom
                                        left: barRoot.windowMargins.left
                                        right: barRoot.windowMargins.right
                                    }

                                    // Framed mode: the ring/band is drawn by this window
                                    // itself (single surface with the widgets); Bar.qml
                                    // grows the window to the whole output. Declared
                                    // BEFORE the hoverRegion content so it paints under
                                    // the bar widgets.
                                    Loader {
                                        id: frameOverlayLoader

                                        anchors.fill: parent
                                        active: barRoot.styleContext.isFramed
                                        sourceComponent: BarFrameOverlay {
                                            screen: barRoot.screen
                                            axes: barRoot.axes
                                            barThickness: barRoot.thickness
                                            frameColor: barRoot.resolvedSurfaceColor
                                            frameOpacity: barRoot.barVisualOpacity
                                            reserveEdges: !barRoot.autoHideEnabled && barRoot.axes.nonExclusive !== true
                                            bleedInset: barRoot.axes.bleedInset === true
                                            hiddenForOverview: barRoot.hideForOverview
                                        }
                                    }

                                    MouseArea {
                                        id: hoverRegion
                                        visible: !barRoot.hideForOverview
                                        hoverEnabled: true
                                        anchors {
                                            fill: parent
                                            rightMargin: (barRoot.deadPixel && barRoot.anchoredRight) * 1
                                            bottomMargin: (barRoot.deadPixel && barRoot.anchoredBottom) * 1
                                        }

                                        onContainsMouseChanged: {
                                            // dux gapEnterSuppressed lineage: see barRoot.gapEnterSuppressed.
                                            if (!containsMouse)
                                                barRoot.gapEnterSuppressed = false;
                                            else if (barRoot.clickThroughEnabled && barRoot.autoHideEnabled && !barRoot.mustShow)
                                                barRoot.gapEnterSuppressed = !barRoot.inEdgeStrip();
                                        }

                                        Item {
                                            id: hoverMaskRegion
                                            readonly property Item backgroundItem: barRoot.barContent?.barBackgroundItem ?? null
                                            readonly property real hoverExtent: Math.max(1, Config.options?.bar?.autoHide?.hoverRegionWidth ?? 2)
                                            readonly property real spanWidth: backgroundItem ? backgroundItem.width : contentLoader.width
                                            readonly property real spanHeight: backgroundItem ? backgroundItem.height : contentLoader.height
                                            x: contentLoader.x + (backgroundItem ? backgroundItem.x : 0) + (barRoot.vertical ? -hoverExtent : 0)
                                            y: contentLoader.y + (backgroundItem ? backgroundItem.y : 0) + (barRoot.vertical ? 0 : -hoverExtent)
                                            width: barRoot.vertical ? spanWidth + hoverExtent * 2 : spanWidth
                                            height: barRoot.vertical ? spanHeight : spanHeight + hoverExtent * 2
                                        }

                                        RoundCorner {
                                            id: leftPillCorner
                                            visible: !barRoot.vertical && barRoot.styleContext.showCenterPillCorners
                                            opacity: barRoot.barVisualOpacity
                                            x: barRoot.centerPillX - implicitSize
                                            implicitSize: barRoot.shellRadius
                                            color: barRoot.resolvedSurfaceColor
                                            corner: RoundCorner.CornerEnum.TopRight

                                            states: State {
                                                name: "bottom"
                                                when: barRoot.edge === "bottom"
                                                AnchorChanges {
                                                    target: leftPillCorner
                                                    anchors.top: undefined
                                                    anchors.bottom: contentLoader.bottom
                                                }
                                                PropertyChanges {
                                                    target: leftPillCorner
                                                    corner: RoundCorner.CornerEnum.BottomRight
                                                }
                                            }
                                            AnchorChanges {
                                                target: leftPillCorner
                                                anchors.top: contentLoader.top
                                                anchors.bottom: undefined
                                            }
                                        }

                                        Loader {
                                            id: contentLoader
                                            // One content instance only: geometry is explicit so
                                            // switching edges cannot leave a stale anchor behind.
                                            // D4g: a single host serves both orientations — the
                                            // content survives a flip and every axis read re-binds
                                            // (widgets receive the orientation through the binding
                                            // injected in BarContent.injectWidgetEntry).
                                            // D4d: hideHold parks the slide-out through the
                                            // autoHideDelay grace.
                                            readonly property real slideOffset: barRoot.autoHideEnabled && !barRoot.mustShow && !barRoot.hideHold ? -barRoot.thickness : 0
                                            // Explicit geometry, never conditional anchors: QML does
                                            // not clear an anchor when the binding yields
                                            // `undefined`, so a top->left->top switch used to leave
                                            // the content 2519 wide / 1440 tall inside the window.
                                            x: barRoot.vertical ? ((barRoot.edge === "right" ? parent.width - width + slideOffset : slideOffset) + (barRoot.edge === "right" && barRoot.deadPixel ? -1 : 0)) : 0
                                            y: barRoot.vertical ? 0 : ((barRoot.edge === "bottom" ? parent.height - height + slideOffset : slideOffset) + (barRoot.edge === "bottom" && barRoot.deadPixel ? -1 : 0))
                                            width: barRoot.vertical ? barRoot.thickness : parent.width
                                            height: barRoot.vertical ? parent.height : barRoot.thickness
                                            opacity: barRoot.barVisualOpacity
                                            Behavior on x {
                                                M3SpatialAnim {
                                                    speed: M3Motion.fast
                                                }
                                            }
                                            Behavior on y {
                                                M3SpatialAnim {
                                                    speed: M3Motion.fast
                                                }
                                            }
                                            sourceComponent: barContent

                                            Component {
                                                id: barContent
                                                BarContent {
                                                    barConfig: barRoot.barConfig
                                                }
                                            }
                                        }

                                        RoundCorner {
                                            id: rightPillCorner
                                            visible: !barRoot.vertical && barRoot.styleContext.showCenterPillCorners
                                            opacity: barRoot.barVisualOpacity
                                            x: barRoot.centerPillX + barRoot.centerPillWidth
                                            implicitSize: barRoot.shellRadius
                                            color: barRoot.resolvedSurfaceColor
                                            corner: RoundCorner.CornerEnum.TopLeft

                                            states: State {
                                                name: "bottom"
                                                when: barRoot.edge === "bottom"
                                                AnchorChanges {
                                                    target: rightPillCorner
                                                    anchors.top: undefined
                                                    anchors.bottom: contentLoader.bottom
                                                }
                                                PropertyChanges {
                                                    target: rightPillCorner
                                                    corner: RoundCorner.CornerEnum.BottomLeft
                                                }
                                            }
                                            AnchorChanges {
                                                target: rightPillCorner
                                                anchors.top: contentLoader.top
                                                anchors.bottom: undefined
                                            }
                                        }

                                        // B9.4 vertical pill bridge: the Hug centre pill meets the
                                        // screen edge at the top and bottom instead of left/right.
                                        RoundCorner {
                                            id: topPillCorner
                                            visible: barRoot.vertical && barRoot.styleContext.showCenterPillCorners
                                            opacity: barRoot.barVisualOpacity
                                            y: barRoot.centerPillY - implicitSize
                                            x: contentLoader.x + (barRoot.edge === "right" ? -implicitSize : contentLoader.width)
                                            implicitSize: barRoot.shellRadius
                                            color: barRoot.resolvedSurfaceColor
                                            corner: barRoot.edge === "right" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft
                                        }

                                        RoundCorner {
                                            id: bottomPillCorner
                                            visible: barRoot.vertical && barRoot.styleContext.showCenterPillCorners
                                            opacity: barRoot.barVisualOpacity
                                            y: barRoot.centerPillY + (barRoot.barContent?.centerPillHeight ?? 0)
                                            x: contentLoader.x + (barRoot.edge === "right" ? -implicitSize : contentLoader.width)
                                            implicitSize: barRoot.shellRadius
                                            color: barRoot.resolvedSurfaceColor
                                            corner: barRoot.edge === "right" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft
                                        }

                                        // Round decorators: the strip that fuses the bar into the
                                        // screen corner. Horizontal bars keep it below/above the
                                        // bar; vertical bars place it on the interior side.
                                        Loader {
                                            id: roundDecorators
                                            x: barRoot.vertical ? (barRoot.edge === "right" ? contentLoader.x - width : contentLoader.x + contentLoader.width) : 0
                                            y: barRoot.vertical ? contentLoader.y : (barRoot.edge === "bottom" ? contentLoader.y - height : contentLoader.y + contentLoader.height)
                                            width: barRoot.vertical ? barRoot.shellRadius : contentLoader.width
                                            height: barRoot.vertical ? contentLoader.height : barRoot.shellRadius
                                            opacity: barRoot.barVisualOpacity
                                            active: barRoot.styleContext.showScreenDecorators

                                            sourceComponent: Item {
                                                implicitWidth: barRoot.shellRadius
                                                implicitHeight: barRoot.shellRadius
                                                readonly property color decoratorColor: barRoot.styleContext.decoratorUsesBackplate ? barRoot.resolvedSurfaceColor : "transparent"

                                                RoundCorner {
                                                    id: startCorner
                                                    visible: barRoot.styleContext.showStartDecorator || barRoot.leftLaneCount > 0
                                                    x: 0
                                                    y: barRoot.vertical ? 0 : (barRoot.edge === "bottom" ? parent.height - height : 0)
                                                    width: implicitSize
                                                    height: implicitSize
                                                    implicitSize: barRoot.shellRadius
                                                    color: parent.decoratorColor

                                                    corner: barRoot.vertical ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft) : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft)
                                                }
                                                RoundCorner {
                                                    id: endCorner
                                                    visible: barRoot.styleContext.showEndDecorator || barRoot.rightLaneCount > 0
                                                    // Mirror of startCorner: horizontal strips hug the
                                                    // screen-right edge (parent.width - width); vertical
                                                    // strips are shellRadius wide, so the same expression
                                                    // lands on the screen-edge side.
                                                    x: parent.width - width
                                                    y: barRoot.vertical ? parent.height - height : (barRoot.edge === "bottom" ? 0 : parent.height - height)
                                                    width: implicitSize
                                                    height: implicitSize
                                                    implicitSize: barRoot.shellRadius
                                                    color: parent.decoratorColor

                                                    corner: barRoot.vertical ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight)
                                                }
                                            }
                                        }
                                    }
                                    CompositorBlurRegion {
                                        targetWindow: barRoot
                                        backgroundItem: barRoot.barContent?.blurPrimaryItem ?? null
                                        additionalBackgroundItems: barRoot.barContent?.blurAdditionalItems ?? []
                                        blurEnabled: !barRoot.hideForOverview && (barRoot.axes.blurEnabled !== false) && (barRoot.barVisualOpacity > 0) && (barRoot.styleContext.showBackplateFill || barRoot.styleContext.showCenterPill || barRoot.styleContext.lanePill || !barRoot.styleContext.isFlat)
                                        radius: barRoot.styleContext.isFloating ? PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.windowRounding, barRoot.axes) : 0
                                    }
                                }
                            }
                        }
                    }
                }

                Loader {
                    id: hostWindows

                    active: barHost.windowsActive
                    onStatusChanged: bar.syncHorizontalReady()
                    sourceComponent: hostWindowsComponent
                }
            }
        }
    }
}
