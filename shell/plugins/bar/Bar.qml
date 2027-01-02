pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.services.bar
import qs.commons
import qs.ui
import "common"
import "host"
import "../../commons/lib/BarGeometry.js" as BarGeometry
import "../../services/bar/BarDefaults.js" as BarDefaults
import "common/lib/BarStyle.js" as BarStyle
import "common/lib/BarModel.js" as BarModel
import "common/lib/BarCornerShape.js" as BarCornerShape
import qs.ui.m3 as M3
import qs.ui.effects

Scope {
    id: bar
    property var windowProbe: null
    readonly property int edgeHoverWidth: 2

    BluetoothPairingPrompt {}

    BarIpc {
        bar: bar
    }

    readonly property string layoutState: PersonalizationConfig.barLayoutStateJson()
    property string _lastLayoutState: ""
    property string _lastLayoutCanonical: ""
    property var _parsedLayoutState: []
    onLayoutStateChanged: bar.syncLayoutState()
    Component.onCompleted: bar.syncLayoutState()

    function syncLayoutState(): void {
        const raw = bar.layoutState;
        if (raw === bar._lastLayoutState)
            return;
        bar._lastLayoutState = raw;
        try {
            const parsed = JSON.parse(raw);
            const next = Array.isArray(parsed) ? parsed : [];
            const canonical = JSON.stringify(next);
            if (canonical !== bar._lastLayoutCanonical) {
                bar._lastLayoutCanonical = canonical;
                bar._parsedLayoutState = next;
            }
        } catch (err) {
            if (bar._lastLayoutCanonical !== "[]") {
                bar._lastLayoutCanonical = "[]";
                bar._parsedLayoutState = [];
            }
        }
    }
    readonly property int horizontalWanted: BarModel.horizontalWanted(bar.layoutState)
    property int horizontalReady: 0
    onHorizontalWantedChanged: bar.syncHorizontalReady()

    function syncHorizontalReady(): void {
        bar.horizontalReady = BarModel.countReadyHorizontalHosts(hostRepeater);
    }

    function screenSnapshots(): var {
        return BarModel.screenSnapshots(Quickshell.screens);
    }

    function screenSummary(): string {
        return BarModel.screenSummary(bar.screenSnapshots());
    }

    function hostStatusReport(): var {
        return BarModel.hostStatusReport(hostRepeater);
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            LogService.info("bar", "Screens changed: " + bar.screenSummary());
        }
    }

    function probeHostReport(): string {
        return BarModel.probeHostReport(hostRepeater);
    }

    function probeHostWindow(id): var {
        return BarModel.probeHostWindow(hostRepeater, id);
    }

    Item {
        id: hostContainer

        Repeater {
            id: hostRepeater

            model: bar._parsedLayoutState

            delegate: Item {
                id: barHost

                required property var modelData
                readonly property var barConfig: PersonalizationConfig.barConfigById(barHost.modelData.id)
                readonly property bool entryVertical: barHost.modelData.position === "left" || barHost.modelData.position === "right"
                readonly property bool windowsActive: barHost.modelData.enabled === true && GlobalStates.barOpen && (!barHost.entryVertical || bar.horizontalReady >= bar.horizontalWanted)
                readonly property bool hostReady: hostWindows.status === Loader.Ready
                readonly property int windowCount: hostWindows.item ? hostWindows.item.windowCount : 0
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

                                required property ShellScreen modelData
                                readonly property var effectiveConfig: PersonalizationConfig.resolvedBarConfigForScreen(barHost.barConfig, barLoader.modelData)
                                active: barLoader.modelData !== null
                                    && String(barLoader.modelData.name || "").length > 0
                                    && (!barLoader.effectiveConfig || barLoader.effectiveConfig.enabled !== false)

                                component: PanelWindow {
                                    id: barRoot
                                    screen: barLoader.modelData

                                    // Per-screen resolved bar config (base bar overlaid with matching monitorOverride).
                                    readonly property var barConfig: barLoader.effectiveConfig || barHost.barConfig
                                    readonly property var axes: barRoot.barConfig?.axes ?? BarDefaults.DEFAULTS
                                    readonly property string edge: barRoot.axes.position || "top"
                                    readonly property bool vertical: barRoot.edge === "left" || barRoot.edge === "right"
                                    readonly property real axisSpan: barRoot.vertical ? (barRoot.screen?.height ?? 0) : (barRoot.screen?.width ?? 0)
                                    readonly property real marginEndsPx: BarDefaults.resolveLengthSpec(barRoot.axes.marginEnds, barRoot.axisSpan)
                                    readonly property real thickness: PersonalizationConfig.resolvedBarThickness(barRoot.axes)
                                    readonly property real marginEdge: Math.max(0, Number(barRoot.axes.marginEdge) || 0)
                                    readonly property real marginOppositeEdge: Math.max(0, Number(barRoot.axes.marginOppositeEdge) || 0)

                                    readonly property real rawBarOpacity: typeof barRoot.axes.backgroundOpacity === "number" ? barRoot.axes.backgroundOpacity : BarDefaults.DEFAULTS.backgroundOpacity
                                    readonly property real barBgOpacity: barRoot.rawBarOpacity < 0 ? Appearance.clamp01(Appearance.backgroundOpacity) : Math.max(0, Math.min(1, barRoot.rawBarOpacity))
                                    readonly property var styleContext: BarStyle.resolve(barRoot.axes, {
                                        marginEndsPx: barRoot.marginEndsPx,
                                        axisLength: barRoot.axisSpan,
                                        resolvedOpacity: barRoot.barBgOpacity
                                    })
                                    readonly property var concave: barRoot.styleContext.concave
                                    readonly property color resolvedSurfaceColor: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, barRoot.axes)
                                    readonly property color opaqueSurfaceColor: PersonalizationConfig.resolvedColorSpec(barRoot.axes.surfaceColor, Appearance.colors.colLayer0Base)
                                    readonly property bool barRegionActive: !barRoot.hideForOverview && (barRoot.barBgOpacity > 0 || barRoot.styleContext.capsuleEnabled)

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
                                    readonly property bool strictHide: barRoot.axes.autoHideStrict === true
                                    readonly property real hideDelay: barRoot.axes.autoHideDelay ?? 0
                                    readonly property bool hideOnFullscreenAxis: barRoot.axes.hideOnFullscreen === true
                                    readonly property bool clickThroughEnabled: !!(barRoot.axes.deadZone && barRoot.axes.deadZone.clickThrough === true)
                                    readonly property var laneMaskLeft: barRoot.barContent ? barRoot.barContent.laneMaskLeft : null
                                    readonly property var laneMaskMiddle: barRoot.barContent ? barRoot.barContent.laneMaskMiddle : null
                                    readonly property var laneMaskRight: barRoot.barContent ? barRoot.barContent.laneMaskRight : null
                                    readonly property bool fullscreenAutoHide: barRoot.hideOnFullscreenAxis && CompositorDriver.available && CompositorDriver.fullscreenToplevelOnScreen(barRoot.outputName) && !(CompositorDriver.gameOutputs && CompositorDriver.gameOutputs[barRoot.outputName] === true)
                                    readonly property bool smartHideAxis: barRoot.axes.autoHideSmart === true
                                    readonly property var activeWorkspace: CompositorDriver.available ? CompositorDriver.activeWorkspaceForOutput(barRoot.outputName) : null
                                    readonly property bool workspaceHasWindows: barRoot.smartHideAxis && CompositorDriver.available && (CompositorDriver.windowsForWorkspace(barRoot.activeWorkspace?.id ?? -1).length > 0)
                                    readonly property bool autoHideEnabled: barRoot.fullscreenAutoHide || (barRoot.smartHideAxis ? barRoot.workspaceHasWindows : (barRoot.axes.autoHide === true))
                                    readonly property bool reserveSpaceAxis: barRoot.axes.reserveSpace !== false
                                    readonly property bool autoHideReserveSpaceAxis: barRoot.axes.autoHideReserveSpace === true
                                    readonly property bool peekEnabled: (barRoot.axes.autoHide === true || barRoot.smartHideAxis) && barRoot.axes.peekOnWorkspaceSwitch === true
                                    property bool peekShow: false
                                    readonly property int peekWorkspaceId: barRoot.peekEnabled && barRoot.activeWorkspace ? (barRoot.activeWorkspace.id ?? -1) : -2
                                    property int lastPeekWorkspaceId: -2
                                    onPeekWorkspaceIdChanged: {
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
                                    property bool gapEnterSuppressed: false
                                    property bool hideHold: false
                                    readonly property bool overviewOwnsEdge: CompositorDriver.inOverview
                                    readonly property string outputName: barRoot.screen?.name ?? ""
                                    readonly property bool anchoredTop: barRoot.edge === "top" || barRoot.vertical
                                    readonly property bool anchoredBottom: barRoot.edge === "bottom" || barRoot.vertical
                                    readonly property bool anchoredLeft: barRoot.edge === "left" || !barRoot.vertical
                                    readonly property bool anchoredRight: barRoot.edge === "right" || !barRoot.vertical
                                    readonly property var tuckMargins: ScreenBarLayout.tuckMargins(barRoot.screen, barRoot.barConfig.id)
                                    readonly property real flareStart: barRoot.styleContext.isFramed ? 0 : (barRoot.concave.flareStart || 0)
                                    readonly property real flareEnd: barRoot.styleContext.isFramed ? 0 : (barRoot.concave.flareEnd || 0)
                                    readonly property real innerBulge: barRoot.styleContext.isFramed ? 0 : (barRoot.concave.innerBulge || 0)
                                    readonly property var windowMargins: {
                                        const em = barRoot.styleContext.isFramed ? 0 : barRoot.marginEdge;
                                        const sm = barRoot.styleContext.isFramed ? 0 : barRoot.marginEndsPx;
                                        const own = BarGeometry.margins(barRoot.edge, barRoot.vertical, em, sm, barRoot.flareStart, barRoot.flareEnd);
                                        return {
                                            top: own.top + barRoot.tuckMargins.top,
                                            bottom: own.bottom + barRoot.tuckMargins.bottom,
                                            left: own.left + barRoot.tuckMargins.left,
                                            right: own.right + barRoot.tuckMargins.right
                                        };
                                    }
                                    readonly property real bleedPx: (barRoot.axes.bleedInset === true && !barRoot.autoHideEnabled && barRoot.reserveSpaceAxis) ? (1.0 / Math.max(1, barRoot.screen?.devicePixelRatio ?? 1)) : 0
                                    readonly property real shownExclusiveZone: Math.max(0, BarGeometry.exclusiveZone(barRoot.thickness, barRoot.marginOppositeEdge) - barRoot.bleedPx)
                                    readonly property Item barContent: contentLoader.item
                                    readonly property bool centerOnly: barRoot.barContent?.centerOnly ?? false
                                    readonly property real contentOffsetX: contentLoader.x
                                    readonly property real contentOffsetY: contentLoader.y
                                    readonly property int leftLaneCount: (barRoot.barContent?.effectiveLeftLayout ?? []).length
                                    readonly property int rightLaneCount: (barRoot.barContent?.effectiveRightLayout ?? []).length
                                    property bool contextMenuHold: false
                                    property bool mediaControlsHold: false
                                    readonly property bool interactionHold: contextMenuHold || mediaControlsHold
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
                                            if (barRoot.clickThroughEnabled && barRoot.autoHideEnabled)
                                                revealSettle.restart();
                                        } else if (revealSettle.running) {
                                            // Deferred until mask settles.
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

                                    function inEdgeStrip(): bool {
                                        const strip = Math.max(8, barRoot.thickness * 0.15);
                                        const x = hoverRegion.mouseX;
                                        const y = hoverRegion.mouseY;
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
                                    exclusiveZone: !barRoot.reserveSpaceAxis ? 0 : (!autoHideEnabled ? shownExclusiveZone : (autoHideReserveSpaceAxis && reservationActive ? shownExclusiveZone : 0))
                                    readonly property real shadowPad: (barRoot.styleContext.shadowEnabled && !barRoot.styleContext.isFramed) ? 14 : 0
                                    readonly property bool autoOverlayActive: barRoot.axes.layer === "overlay"
                                        || barRoot.fullscreenAutoHide
                                        || (barRoot.axes.layer === "auto" && (GlobalStates.sidebarLeftOpen || GlobalStates.sidebarRightOpen || GlobalStates.activeContextMenuCount > 0))
                                    WlrLayershell.namespace: "nyxuri-shell-bar"
                                    WlrLayershell.layer: barRoot.autoOverlayActive ? WlrLayer.Overlay : WlrLayer.Top
                                    implicitHeight: barRoot.vertical ? 0 : (barRoot.styleContext.isFramed ? Math.max(0, Math.round(barRoot.screen?.height ?? 0)) : (barRoot.thickness + Math.max(barRoot.innerBulge, barRoot.shadowPad)))
                                    implicitWidth: barRoot.vertical ? (barRoot.styleContext.isFramed ? Math.max(0, Math.round(barRoot.screen?.width ?? 0)) : (barRoot.thickness + Math.max(barRoot.innerBulge, barRoot.shadowPad))) : 0

                                    property int cornerOpenCutHeight: (autoHideEnabled && !barRoot.vertical) ? Math.max(1, bar.edgeHoverWidth) : 0
                                    mask: Region {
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
                                        return CompositorDriver.available && corner === "topRight" ? 12 : 0;
                                    }

                                    function syncReservation(): void {
                                        reservationShowTimer.stop();
                                        reservationHideTimer.stop();
                                        if (!autoHideEnabled || !autoHideReserveSpaceAxis || !barRoot.reserveSpaceAxis) {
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
                                    onAutoHideReserveSpaceAxisChanged: syncReservation()
                                    onReserveSpaceAxisChanged: syncReservation()
                                    Component.onCompleted: {
                                        barHost.probeWindow = barRoot;
                                        bar.windowProbe = barRoot;
                                        syncReservation();
                                        LogService.info("bar", "Bar window created: " + (barRoot.barConfig?.id ?? "") + " on " + (barRoot.outputName || "<empty>"));
                                    }

                                    Timer {
                                        id: reservationShowTimer
                                        interval: M3Motion.enabled ? M3Motion.exitSpatial.duration : 1
                                        onTriggered: {
                                            if (barRoot.autoHideEnabled && barRoot.autoHideReserveSpaceAxis && barRoot.reserveSpaceAxis && (barRoot.pointerShow || barRoot.interactionHold))
                                                barRoot.reservationActive = true;
                                        }
                                    }

                                    Timer {
                                        id: reservationHideTimer
                                        interval: M3Motion.enabled ? M3Motion.exitSpatial.duration : 1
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
                                        function onMediaControlsOpenChanged(): void {
                                            if (!GlobalStates.mediaControlsOpen)
                                                barRoot.mediaControlsHold = false;
                                            else if (barRoot.pointerShow && !barRoot.strictHide)
                                                barRoot.mediaControlsHold = true;
                                        }
                                    }

                                    Item {
                                        id: autoHideEdgeRegion
                                        readonly property real strip: Math.max(1, bar.edgeHoverWidth)
                                        x: barRoot.vertical ? (barRoot.edge === "right" ? parent.width - width : 0) : 0
                                        y: barRoot.vertical ? 0 : (barRoot.edge === "bottom" ? parent.height - height : 0)
                                        width: barRoot.vertical ? (barRoot.autoHideEnabled ? strip : 0) : parent.width
                                        height: barRoot.vertical ? parent.height : (barRoot.autoHideEnabled ? strip : 0)
                                    }

                                    anchors {
                                        top: barRoot.anchoredTop
                                        bottom: barRoot.anchoredBottom
                                        left: barRoot.anchoredLeft
                                        right: barRoot.anchoredRight
                                    }

                                    margins {
                                        top: barRoot.windowMargins.top
                                        bottom: barRoot.windowMargins.bottom
                                        left: barRoot.windowMargins.left
                                        right: barRoot.windowMargins.right
                                    }

                                    // Optional screen frame (orthogonal screenFrame axis).
                                    Loader {
                                        id: frameOverlayLoader

                                        anchors.fill: parent
                                        active: barRoot.styleContext.isFramed
                                        sourceComponent: BarFrameOverlay {
                                            screen: barRoot.screen
                                            axes: barRoot.axes
                                            barThickness: barRoot.thickness
                                            frameColor: barRoot.opaqueSurfaceColor
                                            frameOpacity: barRoot.barBgOpacity > 0 ? barRoot.barBgOpacity : 1.0
                                            reserveEdges: !barRoot.autoHideEnabled && barRoot.reserveSpaceAxis
                                            bleedInset: barRoot.axes.bleedInset === true
                                            hiddenForOverview: barRoot.hideForOverview
                                        }
                                    }

                                    MouseArea {
                                        id: hoverRegion
                                        visible: !barRoot.hideForOverview
                                        hoverEnabled: true
                                        anchors.fill: parent

                                        onContainsMouseChanged: {
                                            if (!containsMouse)
                                                barRoot.gapEnterSuppressed = false;
                                            else if (barRoot.clickThroughEnabled && barRoot.autoHideEnabled && !barRoot.mustShow)
                                                barRoot.gapEnterSuppressed = !barRoot.inEdgeStrip();
                                        }

                                        Item {
                                            id: hoverMaskRegion
                                            readonly property Item backgroundItem: barRoot.barContent?.barBackgroundItem ?? null
                                            readonly property real hoverExtent: Math.max(1, bar.edgeHoverWidth)
                                            readonly property real spanWidth: backgroundItem ? backgroundItem.width : contentLoader.width
                                            readonly property real spanHeight: backgroundItem ? backgroundItem.height : contentLoader.height
                                            x: contentLoader.x + (backgroundItem ? backgroundItem.x : 0) + (barRoot.vertical ? -hoverExtent : 0)
                                            y: contentLoader.y + (backgroundItem ? backgroundItem.y : 0) + (barRoot.vertical ? 0 : -hoverExtent)
                                            width: barRoot.vertical ? spanWidth + hoverExtent * 2 : spanWidth
                                            height: barRoot.vertical ? spanHeight : spanHeight + hoverExtent * 2
                                        }

                                        Loader {
                                            id: contentLoader
                                            readonly property real slideOffset: barRoot.autoHideEnabled && !barRoot.mustShow && !barRoot.hideHold
                                                ? ((barRoot.edge === "bottom" || barRoot.edge === "right") ? (barRoot.thickness + barRoot.innerBulge) : -(barRoot.thickness + barRoot.innerBulge))
                                                : 0
                                            x: barRoot.vertical
                                                ? (barRoot.edge === "right" ? parent.width - width + slideOffset : slideOffset)
                                                : barRoot.flareStart
                                            y: barRoot.vertical
                                                ? barRoot.flareStart
                                                : (barRoot.edge === "bottom" ? parent.height - height + slideOffset : slideOffset)
                                            width: barRoot.vertical
                                                ? barRoot.thickness
                                                : Math.max(0, parent.width - barRoot.flareStart - barRoot.flareEnd)
                                            height: barRoot.vertical
                                                ? Math.max(0, parent.height - barRoot.flareStart - barRoot.flareEnd)
                                                : barRoot.thickness

                                            Behavior on x {
                                                M3.SpatialAnim {
                                                    speed: M3Motion.fast
                                                }
                                            }
                                            Behavior on y {
                                                M3.SpatialAnim {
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

                                        // Mode "inner": full-length flush continuous bar carves inner-edge concave corners.
                                        Loader {
                                            id: innerConcaveDecorators
                                            active: barRoot.concave.mode === "inner"
                                            x: barRoot.vertical
                                                ? (barRoot.edge === "right" ? contentLoader.x - barRoot.innerBulge : contentLoader.x + contentLoader.width)
                                                : contentLoader.x
                                            y: barRoot.vertical
                                                ? contentLoader.y
                                                : (barRoot.edge === "bottom" ? contentLoader.y - barRoot.innerBulge : contentLoader.y + contentLoader.height)
                                            width: barRoot.vertical ? barRoot.innerBulge : contentLoader.width
                                            height: barRoot.vertical ? contentLoader.height : barRoot.innerBulge

                                            sourceComponent: Item {
                                                readonly property real startR: barRoot.vertical
                                                    ? (barRoot.edge === "right" ? barRoot.concave.concaveRadii.tl : barRoot.concave.concaveRadii.tr)
                                                    : (barRoot.edge === "bottom" ? barRoot.concave.concaveRadii.tl : barRoot.concave.concaveRadii.bl)
                                                readonly property real endR: barRoot.vertical
                                                    ? (barRoot.edge === "right" ? barRoot.concave.concaveRadii.bl : barRoot.concave.concaveRadii.br)
                                                    : (barRoot.edge === "bottom" ? barRoot.concave.concaveRadii.tr : barRoot.concave.concaveRadii.br)

                                                RoundCorner {
                                                    visible: parent.startR > 0
                                                    x: barRoot.vertical && barRoot.edge === "right" ? parent.width - width : 0
                                                    y: barRoot.vertical ? 0 : (barRoot.edge === "bottom" ? parent.height - height : 0)
                                                    width: implicitSize
                                                    height: implicitSize
                                                    implicitSize: Math.round(parent.startR)
                                                    color: barRoot.resolvedSurfaceColor
                                                    corner: barRoot.vertical
                                                        ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft)
                                                        : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft)
                                                }

                                                RoundCorner {
                                                    visible: parent.endR > 0
                                                    x: barRoot.vertical ? (barRoot.edge === "right" ? parent.width - width : 0) : (parent.width - width)
                                                    y: barRoot.vertical ? (parent.height - height) : (barRoot.edge === "bottom" ? parent.height - height : 0)
                                                    width: implicitSize
                                                    height: implicitSize
                                                    implicitSize: Math.round(parent.endR)
                                                    color: barRoot.resolvedSurfaceColor
                                                    corner: barRoot.vertical
                                                        ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft)
                                                        : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight)
                                                }
                                            }
                                        }

                                        // Mode "screenFlare": inset or fitContent flush continuous bar flares outward.
                                        readonly property Item flareBg: barRoot.barContent?.barBackgroundItem ?? null
                                        readonly property real bgX: contentLoader.x + (hoverRegion.flareBg ? hoverRegion.flareBg.x : 0)
                                        readonly property real bgY: contentLoader.y + (hoverRegion.flareBg ? hoverRegion.flareBg.y : 0)
                                        readonly property real bgW: hoverRegion.flareBg ? hoverRegion.flareBg.width : contentLoader.width
                                        readonly property real bgH: hoverRegion.flareBg ? hoverRegion.flareBg.height : contentLoader.height

                                        RoundCorner {
                                            id: startFlareCorner
                                            visible: barRoot.concave.mode === "screenFlare" && barRoot.flareStart > 0
                                            x: barRoot.vertical
                                                ? (barRoot.edge === "right" ? hoverRegion.bgX + hoverRegion.bgW - width : hoverRegion.bgX)
                                                : hoverRegion.bgX - width
                                            y: barRoot.vertical
                                                ? hoverRegion.bgY - height
                                                : (barRoot.edge === "bottom" ? hoverRegion.bgY + hoverRegion.bgH - height : hoverRegion.bgY)
                                            width: implicitSize
                                            height: implicitSize
                                            implicitSize: Math.round(barRoot.flareStart)
                                            color: barRoot.resolvedSurfaceColor
                                            corner: barRoot.vertical
                                                ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft)
                                                : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight)
                                        }

                                        RoundCorner {
                                            id: endFlareCorner
                                            visible: barRoot.concave.mode === "screenFlare" && barRoot.flareEnd > 0
                                            x: barRoot.vertical
                                                ? (barRoot.edge === "right" ? hoverRegion.bgX + hoverRegion.bgW - width : hoverRegion.bgX)
                                                : hoverRegion.bgX + hoverRegion.bgW
                                            y: barRoot.vertical
                                                ? hoverRegion.bgY + hoverRegion.bgH
                                                : (barRoot.edge === "bottom" ? hoverRegion.bgY + hoverRegion.bgH - height : hoverRegion.bgY)
                                            width: implicitSize
                                            height: implicitSize
                                            implicitSize: Math.round(barRoot.flareEnd)
                                            color: barRoot.resolvedSurfaceColor
                                            corner: barRoot.vertical
                                                ? (barRoot.edge === "right" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft)
                                                : (barRoot.edge === "bottom" ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft)
                                        }
                                    }

                                    CompositorBlurRegion {
                                        targetWindow: barRoot
                                        backgroundItem: barRoot.barContent?.blurPrimaryItem ?? null
                                        additionalBackgroundItems: barRoot.barContent?.blurAdditionalItems ?? []
                                        blurEnabled: barRoot.axes.blurEnabled === true
                                        regionActive: barRoot.barRegionActive
                                        radius: Math.max(barRoot.concave.convexRadii.tl, barRoot.concave.convexRadii.tr, barRoot.concave.convexRadii.bl, barRoot.concave.convexRadii.br)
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
