// Fork & Trim: end4-pC modules/ii/bar/BarContent.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri:
//   - Dynamic-island satellite loaders removed: the island is a middle-lane
//     widget (componentId "island"), not a reserved gap (ROADMAP B-3).
//   - hyprland.general.gapsOut -> bar.m3.gapsOut; followFrameColor dropped.
//   - left/right pill corner decorators stay in Bar.qml (window layer), so the
//     copies inside the upstream file are trimmed here.
//   - lane widths collapse to 0 when the lane has no widgets (no phantom host).
//   - background spectrum (CavaProcess/SurfaceSpectrum) retired with B8.1.
//
// D4g single host: the former VerticalBarContent (end4's vertical twin) is
// merged back — one host lays the same lane tree out as a row or a rail,
// through the AxisContext built off the bar's own axes.position. 批一 kept
// end4's rail-specific behaviour verbatim (vertical spacing ladder, no edge
// scroll strips yet — D4h); 批三 replaces the last of it: the island now
// mounts on the rail as the compact face growing along the track (D-9),
// so the rail-only island filter is gone. Every geometry binding below is
// axis-branch explicit, because a binding that yields `undefined` never
// clears a QML anchor (see Bar.qml's flip regression note).

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs.services
import qs.commons
import qs.commons.i18n
import qs.ui
import "BarWidgetFiles.js" as BarWidgetFiles
import "SegmentRoles.js" as SegmentRoles
import "OverflowLayout.js" as OverflowLayout
import "BarStyle.js" as BarStyle

Item {
    id: root

    // D4e per-bar host: the window injects its entry's config; standalone
    // mounts (the probe harness, direct file:// loads) fall back to the
    // settings-facing entry. Every bar-level read below resolves through
    // this, never the global views.
    property var barConfig: PersonalizationConfig.activeBarConfig()
    readonly property var axes: root.barConfig ? root.barConfig.axes : BarDefaults.DEFAULTS
    // Orientation truth is the bar's own position (D-9: the rail is the
    // same axes, not a second config); `vertical` is the marker the probe
    // and Bar.qml read instead of guessing from the screen edge.
    readonly property AxisContext axis: AxisContext {
        edge: root.axes.position
    }
    readonly property bool vertical: root.axis.isVertical
    readonly property bool onRight: root.axes.position === "right"

    // Implicit thickness on both axes (a row's height, a rail's width);
    // the cross axis fills the window.
    implicitHeight: PersonalizationConfig.resolvedBarHeight(root.axes)
    implicitWidth: PersonalizationConfig.resolvedVerticalBarWidth(root.axes)
    width: root.vertical ? implicitWidth : parent.width
    height: root.vertical ? (parent ? parent.height : 0) : implicitHeight

    // Implicit extent of a lane layout along the flow axis.
    function primaryImplicit(layout) {
        return root.vertical ? layout.implicitHeight : layout.implicitWidth;
    }

    readonly property real barPadding: 0
    readonly property var styleContext: BarStyle.resolve(root.axes, {
        gapsOut: Config.options.bar.m3.gapsOut,
        shellRadius: root.shellRadius,
        centerOnly: root.centerOnly
    })
    readonly property bool isMaterial: root.styleContext.lanePill
    readonly property bool isMaterialHug: root.styleContext.isLaneHug
    readonly property bool isPanel: root.styleContext.isSquare
    // end4 lane inset (references/end4-pC/modules/ii/bar/BarContent.qml:193):
    // Material hug sits flush, the Material pill keeps its 5px outer gutter,
    // Float and Panel inset 4, every other style 8. D4c: the per-style values
    // are the baseline under the innerPadding axis (sentinel -1 = these).
    readonly property real laneMargin: PersonalizationConfig.resolvedBarInnerPadding(root.axes)
    readonly property real materialPillPadX: Math.max(0, Number(root.axes ? root.axes.capsuleVerticalInset : 4))

    readonly property color materialPillBgColor: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes)
    readonly property Item barBackgroundItem: barBackground
    property int _capsuleBlurRevision: 0
    readonly property var capsuleBlurItems: {
        void root._capsuleBlurRevision;
        if (root.styleContext.showBackplateFill || root.styleContext.showCenterPill || root.styleContext.lanePill || root.styleContext.isFlat)
            return [];
        const items = [];
        const collect = repeater => {
            if (!repeater)
                return;
            for (let i = 0; i < repeater.count; i += 1) {
                const cap = repeater.itemAt(i);
                if (cap && cap.showsBackground && cap.bgItem)
                    items.push(cap.bgItem);
            }
        };
        collect(leftGroups);
        collect(middleGroups);
        collect(rightGroups);
        return items;
    }
    readonly property Item blurPrimaryItem: root.styleContext.showCenterPill ? centerPill : (root.styleContext.showBackplateFill ? barBackground : null)
    readonly property var blurAdditionalItems: root.styleContext.lanePill ? [leftMaterialPill, centerMaterialPill, rightMaterialPill] : root.capsuleBlurItems
    // D4c bar shell radius axis: -1 keeps the theme's screen rounding,
    // squareCorners flattens, an explicit value overrides — one alias per
    // host keeps every corner expression on a single source.
    readonly property real shellRadius: PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.screenRounding, root.axes)
    readonly property real centerPillX: centerPill.x
    readonly property real centerPillWidth: centerPill.width
    readonly property real centerPillY: centerPill.y
    readonly property real centerPillHeight: centerPill.height
    // Probe surface (scripts/dev/probe-bar.sh): the optical centre lane and its
    // evaluated geometry, so a runtime probe can catch NaN / left-edge collapse
    // without duplicating the layout math. The horizontal and rail surfaces
    // are both exported; each probe branch reads its own axis.
    readonly property real laneCenterX: absoluteCenter.x + contentContainer.x
    readonly property real laneCenterWidth: absoluteCenter.width
    readonly property real laneCenterY: absoluteCenter.y + contentContainer.y
    readonly property real laneCenterHeight: absoluteCenter.height
    // A lane whose only widgets hide themselves (Media with no track) must
    // evaluate to 0, not to its capsule padding. The probe asserts this.
    readonly property real laneLeftWidth: leftLane.width
    readonly property real laneRightWidth: rightLane.width
    readonly property real laneTopHeight: leftLane.height
    readonly property real laneBottomHeight: rightLane.height
    // D4d click-through mask surfaces: the three lane items (an empty lane
    // collapses to zero width, so its region vanishes) — Bar.qml's input
    // mask unions exactly these when the clickThrough axis is on.
    readonly property Item laneMaskLeft: leftLane
    readonly property Item laneMaskMiddle: absoluteCenter
    readonly property Item laneMaskRight: rightLane
    // B9.6 probe surface: the raw middle-row width, so the island-hug branch
    // (frame width = row - 4, not row + 10) is assertable at runtime.
    readonly property real middleRowImplicitWidth: middleRow.implicitWidth
    // D4h probe surface: the orientation-aware scroll strips — row: either
    // side of the middle lane; rail: the start/end halves along the track.
    readonly property var scrollZones: ({
            "start": {
                "x": Math.round(barLeftScrollArea.x),
                "y": Math.round(barLeftScrollArea.y),
                "w": Math.round(barLeftScrollArea.width),
                "h": Math.round(barLeftScrollArea.height)
            },
            "end": {
                "x": Math.round(barRightScrollArea.x),
                "y": Math.round(barRightScrollArea.y),
                "w": Math.round(barRightScrollArea.width),
                "h": Math.round(barRightScrollArea.height)
            }
        })
    readonly property bool trayHasItems: SystemTray.items.values.length > 0
    readonly property bool batteryAvailable: Battery.available

    // D4c SegmentRoles runs (fusion corners): participation comes from the
    // live groups of the ACTIVE branch (material vs plain — the inactive
    // branch's loaders are off and would report hasContent forever). A
    // hidden widget (Media with no track) re-shapes its neighbours' roles
    // instead of stranding the "last" radius on an invisible group; a
    // not-yet-loaded group counts as participating so the bar does not
    // flicker while loaders instantiate. spacer/separator break the run
    // (SegmentRoles.breaksRun).
    function laneSegmentRoles(entries, repeater) {
        const participating = [];
        for (let i = 0; i < entries.length; i += 1) {
            const item = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
            participating.push(item === null ? true : item.hasContent);
        }
        return SegmentRoles.resolve(entries, participating);
    }

    readonly property var leftSegmentRoles: root.laneSegmentRoles(root.effectiveLeftLayout, leftGroups)
    readonly property var middleSegmentRoles: root.laneSegmentRoles(root.effectiveMiddleLayout, middleGroups)
    readonly property var rightSegmentRoles: root.laneSegmentRoles(root.effectiveRightLayout, rightGroups)

    // D4d overflow engine (bar-config.md D4d): measures the lane's groups,
    // resolves through the forked dux OverflowLayout (hidden sets + flexible
    // allotments + hysteresis) and pushes the results back onto the groups.
    readonly property real overflowLength: root.vertical ? contentContainer.height : contentContainer.width
    readonly property real overflowTriggerSize: root.axis.primarySize(leftOverflowHost)
    readonly property var overflowPlan: ({
            left: root.overflowMeasure(root.effectiveLeftLayout, leftGroups, "left"),
            center: root.overflowMeasure(root.effectiveMiddleLayout, middleGroups, "middle"),
            right: root.overflowMeasure(root.effectiveRightLayout, rightGroups, "right")
        })
    // Debounce on a 1ms timer (LIFE007's allowed non-zero interval; NOT
    // Qt.callLater — a callLater scheduled by the initial binding evaluation
    // fires mid-incubation, before the engine methods are installed on the
    // object, which crashed the probe window).
    onOverflowPlanChanged: overflowTimer.restart()
    onOverflowLengthChanged: overflowTimer.restart()
    onRowSpacingChanged: overflowTimer.restart()
    onLaneSpacingChanged: overflowTimer.restart()
    onIsMaterialChanged: overflowTimer.restart()
    property var overflowPrevious: ({
            left: [],
            center: [],
            right: []
        })
    // Resolver outputs for the lane hosts (active-branch hidden groups, lane
    // order) and the probe.
    property var overflowHiddenGroupsLeft: []
    property var overflowHiddenGroupsMiddle: []
    property var overflowHiddenGroupsRight: []
    readonly property var overflowHiddenIds: {
        const ids = [];
        const collect = groups => {
            for (let i = 0; i < groups.length; i += 1)
                ids.push(groups[i].widgetName);
        };
        collect(root.overflowHiddenGroupsLeft);
        collect(root.overflowHiddenGroupsMiddle);
        collect(root.overflowHiddenGroupsRight);
        return ids;
    }

    function overflowMeasure(entries, repeater, zone) {
        const fallback = root.axes[zone + "OverflowMode"] === "bar" ? "bar" : "auto";
        const list = [];
        for (let i = 0; i < entries.length; i += 1) {
            const group = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
            // dux placement/priority read the axes as TOP-LEVEL entry keys;
            // our storage nests them in overrides, so flatten per call.
            const flat = Object.assign({
                widgetId: entries[i].widgetId
            }, entries[i].overrides || {});
            list.push({
                size: group ? group.overflowEntrySize : 0,
                min: group ? group.overflowEntryMin : 0,
                mode: OverflowLayout.placement(flat, fallback),
                priority: OverflowLayout.priority(flat)
            });
        }
        return list;
    }

    function resolveOverflow() {
        const length = root.overflowLength;
        if (!(length > 0))
            return;
        const result = OverflowLayout.resolve(root.overflowPlan, {
            length: length,
            start: root.laneMargin,
            end: root.laneMargin,
            spacing: root.laneLayoutSpacing,
            triggerSize: root.overflowTriggerSize,
            positions: {
                left: root.effectiveLeftLayout.length,
                center: root.effectiveMiddleLayout.length,
                right: 0
            },
            restoreMargin: 4
        }, root.overflowPrevious);
        root.overflowPrevious = result.hidden;
        root.applyOverflow(root.effectiveLeftLayout, leftGroups, result.hidden.left, result.sizes.left, "left");
        root.applyOverflow(root.effectiveMiddleLayout, middleGroups, result.hidden.center, result.sizes.center, "middle");
        root.applyOverflow(root.effectiveRightLayout, rightGroups, result.hidden.right, result.sizes.right, "right");
    }

    // Assign only on real membership changes: a fresh array identity on
    // every resolve would fire the hosts' onOverflowGroupsChanged and close
    // an open popup whenever any widget resizes (clock text, media title).
    function sameGroups(a, b) {
        if (!Array.isArray(a) || a.length !== (b ? b.length : -1))
            return false;
        for (let i = 0; i < a.length; i += 1) {
            if (a[i] !== b[i])
                return false;
        }
        return true;
    }

    function applyOverflow(entries, repeater, hidden, sizes, zone) {
        const hiddenGroups = [];
        for (let i = 0; i < entries.length; i += 1) {
            const isHidden = hidden.indexOf(i) !== -1;
            const group = repeater && repeater.count === entries.length ? repeater.itemAt(i) : null;
            if (!group)
                continue;
            if (group.inOverflow !== isHidden)
                group.inOverflow = isHidden;
            if (isHidden && group.overflowWidget)
                hiddenGroups.push(group);
            // Flexible allotment (resolver shrink phase): inflexible widgets
            // ignore it; sizes[i] is the lane consumption, the widget takes
            // it minus the capsule padding.
            group.setOverflowAllotment(sizes && sizes[i] !== undefined ? sizes[i] - group.padding * 2 : -1);
        }
        if (zone === "left" && !root.sameGroups(hiddenGroups, root.overflowHiddenGroupsLeft))
            root.overflowHiddenGroupsLeft = hiddenGroups;
        else if (zone === "middle" && !root.sameGroups(hiddenGroups, root.overflowHiddenGroupsMiddle))
            root.overflowHiddenGroupsMiddle = hiddenGroups;
        else if (zone === "right" && !root.sameGroups(hiddenGroups, root.overflowHiddenGroupsRight))
            root.overflowHiddenGroupsRight = hiddenGroups;
    }

    Timer {
        id: overflowTimer
        interval: 1
        repeat: false
        onTriggered: root.resolveOverflow()
    }

    // D4a: the lane model is normalized entry objects off the barConfigs
    // truth. filterLayout keeps the system gates (no tray host without
    // items, no battery widget without a battery) and now also drops
    // entries the user disabled — a disabled widget is not instantiated,
    // so its lane collapses like any other hidden widget. 批三: the island
    // mounts on the rail as the compact face, so the old rail-only island
    // drop is gone (end4's behaviour retired with the batch).
    function filterLayout(entries) {
        let filtered = Array.from(entries ?? []).filter(entry => entry && entry.enabled !== false);
        // B9.3: the island is a layout member, not a second config gate.
        if (!root.trayHasItems)
            filtered = filtered.filter(entry => entry.widgetId !== "tray");
        if (!root.batteryAvailable)
            filtered = filtered.filter(entry => entry.widgetId !== "battery");
        return filtered;
    }

    readonly property var effectiveLeftLayout: filterLayout(root.barConfig ? root.barConfig.lanes.left : [])
    readonly property var effectiveMiddleLayout: filterLayout(root.barConfig ? root.barConfig.lanes.middle : [])
    readonly property var effectiveRightLayout: filterLayout(root.barConfig ? root.barConfig.lanes.right : [])
    readonly property bool leftLaneFilled: root.effectiveLeftLayout.length > 0
    readonly property bool centerLaneFilled: root.effectiveMiddleLayout.length > 0
    readonly property bool rightLaneFilled: root.effectiveRightLayout.length > 0

    function getWidgetUrl(id) {
        const file = BarWidgetFiles.fileFor(id);
        if (!file) {
            // Normalization rejects unknown ids at load, so this is a
            // registration regression, not a user-config problem.
            console.warn("[BarContent] no component registered for widget id:", id);
            return "";
        }
        return Qt.resolvedUrl("./" + file);
    }

    // D4a property-injection protocol: hosts push the lane entry into
    // widgets that declare `widgetEntry`; the widget resolves its own axes
    // through BarWidgetDefaults.option() and never touches storage. The
    // orientation rides a binding so an edge flip re-lays the widgets live
    // (the single host is no longer recreated on a flip).
    function injectWidgetEntry(loader, entry) {
        if (loader.item && loader.item.widgetEntry !== undefined)
            loader.item.widgetEntry = entry;
        if (loader.item && loader.item.widgetBar !== undefined)
            loader.item.widgetBar = Qt.binding(() => root.barConfig);
        if (loader.item && loader.item.vertical !== undefined)
            loader.item.vertical = Qt.binding(() => root.axis.isVertical);
    }

    function shouldPaintMaterialPill(name) {
        if (!root.styleContext.tint)
            return false;
        // end4 baseline + "island": the island paints its own capsule
        // (paintBackground: false) and must not eat a group tint. D4a:
        // "divisor" renamed to "separator" (canonical id).
        const blacklist = ["workspaces", "separator", "powerButton", "docktoPanel", "leftSidebarButton", "rightSidebarButton", "activeWindow", "dynamicIsland", "island", "avatar"];
        return !blacklist.includes(name);
    }

    function getMaterialPillColor(entryOrName) {
        if (entryOrName && typeof entryOrName === "object" && entryOrName.widgetId === "capsuleGroup") {
            const members = PersonalizationConfig.capsuleMembers(entryOrName);
            for (let i = 0; i < members.length; i += 1) {
                const mid = members[i].widgetId;
                if (mid === "cpuUsage" || mid === "memoryUsage" || mid === "cpuTemp" || mid === "diskUsage" || mid === "swapUsage")
                    return M3Palette.pillContainer("systemMonitor");
                if (mid === "volume" || mid === "microphone" || mid === "network" || mid === "bluetooth" || mid === "keyboardLayout" || mid === "notificationHistory")
                    return M3Palette.pillContainer("systemIcons");
            }
            return M3Palette.pillContainer("default");
        }
        const name = (entryOrName && typeof entryOrName === "object") ? entryOrName.widgetId : String(entryOrName || "");
        return M3Palette.pillContainer(name);
    }

    property Item liveEditorAnchor: null
    property Item liveEditorSourceAnchor: null
    property string liveEditorUid: ""
    property bool liveEditorIsGroup: false

    function syncLiveAnchor() {
        if (!root.liveEditorSourceAnchor)
            return;
        try {
            const anchorPoint = root.liveEditorSourceAnchor.mapToItem(root, 0, 0);
            liveAnchorProxy.x = Math.round(anchorPoint.x);
            liveAnchorProxy.y = Math.round(anchorPoint.y);
            liveAnchorProxy.width = Math.max(1, Math.round(root.liveEditorSourceAnchor.width));
            liveAnchorProxy.height = Math.max(1, Math.round(root.liveEditorSourceAnchor.height));
        } catch (error) {}
    }

    function openLiveEditor(anchorItem, uid, isGroup) {
        if (!anchorItem || !uid)
            return;
        if (liveEditorLoader.active && root.liveEditorUid === uid) {
            root.closeLiveEditor();
            return;
        }
        root.liveEditorSourceAnchor = anchorItem;
        root.syncLiveAnchor();
        root.liveEditorAnchor = liveAnchorProxy;
        root.liveEditorUid = uid;
        root.liveEditorIsGroup = isGroup === true;
        liveEditorLoader.active = true;
    }

    function closeLiveEditor() {
        liveEditorLoader.active = false;
        root.liveEditorAnchor = null;
        root.liveEditorSourceAnchor = null;
        root.liveEditorUid = "";
        root.liveEditorIsGroup = false;
    }

    // Edge scroll (iNiR behaviour kept through the B8.1 re-fork): the bare bar
    // on either side of the middle lane steps brightness / volume. Widgets sit
    // above these areas, so a scroll over a widget still belongs to the widget.
    // D4h rail counterpart: the strips become the rail's start/end halves
    // along the track (zone 即真相 — the start half keeps the start action,
    // the end half the end action; D-9, the same axis pair serves both
    // orientations). Dead under click-through, as registered in D4d.
    readonly property string leftAction: root.axes.leftScrollAction ?? "brightness"
    readonly property string rightAction: root.axes.rightScrollAction ?? "volume"
    readonly property bool scrollHintsEnabled: root.axes.showScrollHints !== false
    readonly property bool reverseScroll: root.axes.reverseScroll === true

    function performEmptyClick(action: string, command): void {
        if (!action || action === "none")
            return;
        BarWidgetActions.dispatch(action, command, "bar:empty-click");
    }

    function performScrollAction(action: string, isUp: bool): void {
        if (action === "brightness") {
            const monitor = BrightnessService.getMonitorForScreen(root.screen);
            const current = monitor ? monitor.brightness : BrightnessService.brightnessValue;
            BrightnessService.setBrightnessForScreen(root.screen, current + (isUp ? 0.05 : -0.05), false);
        } else if (action === "volume") {
            VolumeService.setSinkVolume(VolumeService.sinkVolume + (isUp ? 0.05 : -0.05));
        } else if (action === "workspace") {
            let up = isUp;
            if (Config.options?.bar?.workspaces?.invertScroll ?? false)
                up = !up;

            if (root.axes.scrollWrap === false) {
                const list = CompositorDriver.workspacesForOutput(root.screen ? root.screen.name : "");
                if (Array.isArray(list) && list.length > 0) {
                    const idxs = list.map(w => Number(w ? w.idx : NaN)).filter(n => isFinite(n)).sort((a, b) => a - b);
                    const active = list.find(w => w && (w.isFocused || w.isActive));
                    if (active && idxs.length > 0) {
                        const cur = Number(active.idx);
                        if (up && cur <= idxs[0])
                            return;
                        if (!up && cur >= idxs[idxs.length - 1])
                            return;
                    }
                }
            }

            if (up)
                CompositorDriver.focusWorkspaceUp();
            else
                CompositorDriver.focusWorkspaceDown();
        } else if (action === "content") {
            CompositorDriver.scrollWorkspaceContent(isUp ? -1 : 1);
        }
    }

    function closeOSD(action: string): void {
        if (GlobalStates.osdKind !== "")
            GlobalStates.osdKind = "";
    }

    function getScrollIcon(action: string): string {
        if (action === "brightness")
            return "light_mode";
        if (action === "volume")
            return "volume_up";
        if (action === "workspace")
            return "workspaces";
        if (action === "content")
            return "swap_horiz";
        return "";
    }

    function getScrollTooltip(action: string): string {
        if (action === "brightness")
            return I18n.tr("Scroll to change brightness");
        if (action === "volume")
            return I18n.tr("Scroll to change volume");
        if (action === "workspace")
            return I18n.tr("Scroll to switch workspaces");
        if (action === "content")
            return I18n.tr("Scroll to pan columns");
        return "";
    }

    property var screen: root.QsWindow.window?.screen

    readonly property bool isFitLength: root.axes.lengthMode === "fit" && !root.centerOnly
    readonly property real fitContentSpan: {
        const startSize = root.vertical ? leftLane.height : leftLane.width;
        const midSize = root.vertical ? absoluteCenter.height : absoluteCenter.width;
        const endSize = root.vertical ? rightLane.height : rightLane.width;
        const gapCount = (leftLane.hasContent && absoluteCenter.hasContent ? 1 : 0) + (rightLane.hasContent && absoluteCenter.hasContent ? 1 : 0) + (leftLane.hasContent && rightLane.hasContent && !absoluteCenter.hasContent ? 1 : 0);
        const raw = startSize + midSize + endSize + root.laneMargin * 2 + gapCount * Math.max(4, root.laneLayoutSpacing);
        const maxSpan = root.vertical ? root.height : root.width;
        return Math.min(maxSpan, Math.max(midSize + root.laneMargin * 2, raw));
    }

    RectangularShadow {
        visible: root.styleContext.shadowEnabled && root.styleContext.showBackplateFill
        anchors.fill: barBackground
        radius: barBackground.radius
        blur: 10
        offset: Qt.vector2d(0, 2)
        spread: 1
        color: Qt.alpha(Appearance.colors.colShadow, root.axes.shadowOpacity ?? 0.45)
    }

    Rectangle {
        id: barBackground
        objectName: "barBackground"
        anchors.centerIn: parent
        width: root.isFitLength && !root.vertical ? root.fitContentSpan : parent.width
        height: root.isFitLength && root.vertical ? root.fitContentSpan : parent.height
        color: root.styleContext.showBackplateFill ? PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes) : "transparent"
        radius: root.styleContext.isFloating ? PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.windowRounding, root.axes) : 0
        border.width: (!root.styleContext.backplate && root.styleContext.lanePill) ? 0 : PersonalizationConfig.barSurfaceBorderWidth(root.styleContext.defaultSurfaceBorderWidth, root.axes)
        border.color: PersonalizationConfig.barSurfaceBorderColor(root.styleContext.surfaceBorderTransparent ? "transparent" : ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8), root.axes)
    }

    // center-only
    readonly property bool centerOnly: !root.leftLaneFilled && !root.rightLaneFilled

    Binding {
        target: GlobalStates
        property: "barCenterOnly"
        value: root.centerOnly
        restoreMode: Binding.RestoreBinding
    }

    RectangularShadow {
        visible: root.styleContext.shadowEnabled && root.styleContext.showCenterPill
        anchors.fill: centerPill
        radius: centerPill.radius
        blur: 10
        offset: Qt.vector2d(0, 2)
        spread: 1
        color: Qt.alpha(Appearance.colors.colShadow, root.axes.shadowOpacity ?? 0.45)
    }

    Rectangle {
        id: centerPill
        visible: root.styleContext.showCenterPill
        // Fully centred on both axes (unconditional anchors — the pill is
        // centred in the row and in the rail alike).
        anchors.centerIn: parent
        // end4: when the island occupies the middle lane the frame hugs it
        // (-4/+8) at full height instead of the +10 padding. The rail has
        // no island (filtered), so it keeps the plain +10 depth.
        readonly property bool islandInMiddle: PersonalizationConfig.islandInLayout && root.effectiveMiddleLayout.some(entry => entry.widgetId === "island")
        width: root.vertical ? parent.width : (absoluteCenter.hasContent ? (centerPill.islandInMiddle ? (root.styleContext.isFloating ? middleRow.implicitWidth + 8 : middleRow.implicitWidth - 4) : middleRow.implicitWidth + 10) : 0)
        height: root.vertical ? (absoluteCenter.hasContent ? middleRow.implicitHeight + 10 : 0) : parent.height
        color: root.styleContext.lanePill ? "transparent" : PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes)
        radius: root.styleContext.isFloating || root.styleContext.lanePill ? PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.windowRounding, root.axes) : 0
        border.width: PersonalizationConfig.barSurfaceBorderWidth(root.styleContext.isFloating ? 1 : 0, root.axes)
        border.color: PersonalizationConfig.barSurfaceBorderColor(Appearance.colors.colLayer0Border, root.axes)

        // Fusion corners face the screen edge the bar attaches to (end4
        // verbatim per orientation): a row mirrors on top/bottom, a rail
        // mirrors on left/right.
        readonly property bool mirrorCorners: root.vertical ? root.onRight : root.axes.position === "bottom"
        topLeftRadius: root.styleContext.showCenterPillCorners && centerPill.mirrorCorners ? root.shellRadius : radius
        topRightRadius: root.styleContext.showCenterPillCorners && (centerPill.mirrorCorners !== root.vertical) ? root.shellRadius : radius
        bottomLeftRadius: root.vertical ? (root.styleContext.showCenterPillCorners && root.onRight ? root.shellRadius : 0) : (root.styleContext.showCenterPillCorners && root.axes.position !== "bottom" ? root.shellRadius : radius)
        bottomRightRadius: root.vertical ? (root.styleContext.showCenterPillCorners && !root.onRight ? root.shellRadius : 0) : (root.styleContext.showCenterPillCorners && root.axes.position !== "bottom" ? root.shellRadius : radius)
    }

    Item {
        id: contentContainer
        anchors.fill: barBackground
        anchors.margins: root.barPadding

        // Declared before the lanes so a widget always wins the click; only the
        // bare bar around them feeds these. Row: the strips either side of the
        // middle lane. Rail: the start/end halves along the track (D4h) —
        // the same split relative to the middle lane, rotated.
        FocusedScrollMouseArea {
            id: barLeftScrollArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: root.vertical ? parent.right : undefined
            anchors.bottom: root.vertical ? undefined : parent.bottom
            width: root.vertical ? parent.width : Math.max(0, absoluteCenter.x)
            height: root.vertical ? Math.max(0, absoluteCenter.y) : parent.height

            onScrollDown: root.performScrollAction(root.leftAction, root.reverseScroll)
            onScrollUp: root.performScrollAction(root.leftAction, !root.reverseScroll)
            onMovedAway: root.closeOSD(root.leftAction)
            onMiddleClicked: root.performEmptyClick(root.axes.middleClickAction ?? "none", root.axes.middleClickCommand)
            onRightClicked: root.performEmptyClick(root.axes.rightClickAction ?? "none", root.axes.rightClickCommand)

            ScrollHint {
                reveal: barLeftScrollArea.hovered && root.scrollHintsEnabled && root.leftAction !== "none"
                icon: root.getScrollIcon(root.leftAction)
                tooltipText: root.getScrollTooltip(root.leftAction)
                side: root.vertical ? "top" : "left"
                anchors.right: root.vertical ? undefined : parent.right
                anchors.rightMargin: Appearance.sizes.spacingLarge
                anchors.bottom: root.vertical ? parent.bottom : undefined
                anchors.bottomMargin: Appearance.sizes.spacingLarge
                anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
                anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
                z: 1
            }
        }

        FocusedScrollMouseArea {
            id: barRightScrollArea
            anchors.top: root.vertical ? undefined : parent.top
            anchors.left: root.vertical ? parent.left : undefined
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: root.vertical ? parent.width : Math.max(0, parent.width - (absoluteCenter.x + absoluteCenter.width))
            height: root.vertical ? Math.max(0, parent.height - (absoluteCenter.y + absoluteCenter.height)) : parent.height

            onScrollDown: root.performScrollAction(root.rightAction, root.reverseScroll)
            onScrollUp: root.performScrollAction(root.rightAction, !root.reverseScroll)
            onMovedAway: root.closeOSD(root.rightAction)
            onMiddleClicked: root.performEmptyClick(root.axes.middleClickAction ?? "none", root.axes.middleClickCommand)
            onRightClicked: root.performEmptyClick(root.axes.rightClickAction ?? "none", root.axes.rightClickCommand)

            ScrollHint {
                reveal: barRightScrollArea.hovered && root.scrollHintsEnabled && root.rightAction !== "none"
                icon: root.getScrollIcon(root.rightAction)
                tooltipText: root.getScrollTooltip(root.rightAction)
                side: root.vertical ? "bottom" : "right"
                anchors.left: root.vertical ? undefined : parent.left
                anchors.leftMargin: Appearance.sizes.spacingLarge
                anchors.top: root.vertical ? parent.top : undefined
                anchors.topMargin: Appearance.sizes.spacingLarge
                anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
                anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
                z: 1
            }
        }

        // Single-tree unified lanes: left / middle / right each keep ONE
        // Repeater + ONE LaneOverflowHost; `lanePill` wraps the same layout
        // visually instead of duplicating 6 Repeaters (Bar 去冗余).

        // Left zone (the rail's start)
        Item {
            id: leftLane

            readonly property bool hasContent: root.leftLaneFilled && root.primaryImplicit(leftRow) > 0
            x: root.vertical ? 0 : Math.round(root.laneMargin)
            y: root.vertical ? Math.round(root.isMaterialHug ? 0 : root.laneMargin) : 0
            width: root.vertical ? parent.width : (!leftLane.hasContent ? 0 : (leftMaterialPill.width + (root.isMaterialHug ? leftRightOutwardCorner.implicitSize : 0)))
            height: root.vertical ? (!leftLane.hasContent ? 0 : (leftMaterialPill.height + (root.isMaterialHug ? leftRightOutwardCorner.implicitSize : 0))) : parent.height

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.isMaterial && leftLane.hasContent
                anchors.fill: leftMaterialPill
                radius: leftMaterialPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.axes.shadowOpacity ?? 0.45)
            }

            Rectangle {
                id: leftMaterialPill
                visible: root.leftLaneFilled
                x: root.vertical ? 0 : (root.isMaterial && !root.isMaterialHug ? Math.round((parent.width - width) / 2) : 0)
                y: root.vertical ? 0 : (root.isMaterial && !root.isMaterialHug ? Math.round((parent.height - height) / 2) : 0)
                width: root.vertical ? parent.width : (leftLane.hasContent ? leftRow.implicitWidth + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0)
                height: root.vertical ? (leftLane.hasContent ? leftRow.implicitHeight + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0) : (root.isMaterial && !root.isMaterialHug ? leftRow.implicitHeight : parent.height)
                radius: root.isMaterial ? (root.isMaterialHug ? 0 : Appearance.rounding.full) : 0
                color: root.isMaterial ? root.materialPillBgColor : "transparent"
                border.width: (root.isMaterial && !root.styleContext.backplate) ? PersonalizationConfig.barSurfaceBorderWidth(0, root.axes) : 0
                border.color: PersonalizationConfig.barSurfaceBorderColor(ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8), root.axes)

                readonly property bool shellTL: false
                readonly property bool shellTR: root.axis.isHorizontal && root.axes.position === "bottom"
                readonly property bool shellBL: root.axis.isVertical && root.onRight
                readonly property bool shellBR: root.axis.isHorizontal ? root.axes.position !== "bottom" : !root.onRight

                topLeftRadius: root.isMaterial && root.isMaterialHug ? (leftMaterialPill.shellTL ? root.shellRadius : 0) : radius
                topRightRadius: root.isMaterial && root.isMaterialHug ? (leftMaterialPill.shellTR ? root.shellRadius : 0) : radius
                bottomLeftRadius: root.isMaterial && root.isMaterialHug ? (leftMaterialPill.shellBL ? root.shellRadius : 0) : radius
                bottomRightRadius: root.isMaterial && root.isMaterialHug ? (leftMaterialPill.shellBR ? root.shellRadius : 0) : radius

                GridLayout {
                    id: leftRow
                    anchors.centerIn: parent
                    width: root.isMaterial ? implicitWidth : parent.width
                    height: (root.isMaterial && !root.isMaterialHug) ? implicitHeight : parent.height
                    columns: root.vertical ? 1 : root.effectiveLeftLayout.length + 1
                    columnSpacing: root.laneLayoutSpacing
                    rowSpacing: root.laneLayoutSpacing

                    Repeater {
                        id: leftGroups
                        model: root.effectiveLeftLayout
                        onItemAdded: root._capsuleBlurRevision += 1
                        onItemRemoved: root._capsuleBlurRevision += 1
                        delegate: leftBarGroupDelegate
                    }

                    LaneOverflowHost {
                        id: leftOverflowHost
                        widgetBar: root.barConfig
                        vertical: root.vertical
                        Layout.fillWidth: root.vertical
                        Layout.fillHeight: !root.vertical
                        visible: root.overflowHiddenGroupsLeft.length > 0
                        overflowGroups: root.overflowHiddenGroupsLeft
                    }

                    Component {
                        id: leftBarGroupDelegate
                        BarCapsule {
                            barAxes: root.axes
                            widgetBar: root.barConfig
                            vertical: root.vertical
                            Layout.fillWidth: root.vertical
                            Layout.fillHeight: !root.vertical
                            segmentRole: root.leftSegmentRoles[index] ?? "solo"
                            widgetName: modelData.widgetId
                            widgetEntry: modelData
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData.widgetId)
                            bgColor: root.getMaterialPillColor(modelData)
                            onEditRequested: (anchor, uid, isGrp) => root.openLiveEditor(anchor, uid, isGrp)
                        }
                    }
                }
            }

            RoundCorner {
                id: leftRightOutwardCorner
                visible: root.isMaterialHug && leftLane.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : leftMaterialPill.x + leftMaterialPill.width
                y: root.vertical ? leftMaterialPill.y + leftMaterialPill.height : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.shellRadius
                color: root.materialPillBgColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft)
            }
        }

        // Center zone
        Item {
            id: absoluteCenter
            readonly property bool hasContent: root.centerLaneFilled && root.primaryImplicit(middleRow) > 0
            x: Math.round((parent.width - width) / 2)
            y: root.vertical ? Math.round((parent.height - height) / 2) : 0
            width: root.vertical ? parent.width : (!absoluteCenter.hasContent ? 0 : (centerMaterialPill.width + (root.isMaterialHug ? (centerLeftOutwardCorner.implicitSize + centerRightOutwardCorner.implicitSize) : 0)))
            height: root.vertical ? (!absoluteCenter.hasContent ? 0 : (centerMaterialPill.height + (root.isMaterialHug ? (centerLeftOutwardCorner.implicitSize + centerRightOutwardCorner.implicitSize) : 0))) : parent.height

            RoundCorner {
                id: centerLeftOutwardCorner
                visible: root.isMaterialHug && absoluteCenter.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : centerMaterialPill.x - implicitSize
                y: root.vertical ? centerMaterialPill.y - implicitSize : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.shellRadius
                color: root.materialPillBgColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight)
            }

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.isMaterial && absoluteCenter.hasContent
                anchors.fill: centerMaterialPill
                radius: centerMaterialPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.axes.shadowOpacity ?? 0.45)
            }

            Rectangle {
                id: centerMaterialPill
                visible: root.centerLaneFilled
                anchors.centerIn: parent
                width: root.vertical ? parent.width : (absoluteCenter.hasContent ? middleRow.implicitWidth + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0)
                height: root.vertical ? (absoluteCenter.hasContent ? middleRow.implicitHeight + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0) : (root.isMaterial && !root.isMaterialHug ? middleRow.implicitHeight : parent.height)
                radius: root.isMaterial ? (root.isMaterialHug ? 0 : Appearance.rounding.full) : 0
                color: root.isMaterial ? root.materialPillBgColor : "transparent"
                border.width: (root.isMaterial && !root.styleContext.backplate) ? PersonalizationConfig.barSurfaceBorderWidth(0, root.axes) : 0
                border.color: PersonalizationConfig.barSurfaceBorderColor(ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8), root.axes)

                readonly property bool mirror: root.axis.isHorizontal ? root.axes.position === "bottom" : root.onRight
                readonly property bool shellTL: centerMaterialPill.mirror
                readonly property bool shellTR: centerMaterialPill.mirror !== root.vertical
                readonly property bool shellBL: root.axis.isHorizontal ? !centerMaterialPill.mirror : centerMaterialPill.mirror
                readonly property bool shellBR: !centerMaterialPill.mirror

                topLeftRadius: root.isMaterial && root.isMaterialHug ? (centerMaterialPill.shellTL ? root.shellRadius : 0) : radius
                topRightRadius: root.isMaterial && root.isMaterialHug ? (centerMaterialPill.shellTR ? root.shellRadius : 0) : radius
                bottomLeftRadius: root.isMaterial && root.isMaterialHug ? (centerMaterialPill.shellBL ? root.shellRadius : 0) : radius
                bottomRightRadius: root.isMaterial && root.isMaterialHug ? (centerMaterialPill.shellBR ? root.shellRadius : 0) : radius

                GridLayout {
                    id: middleRow
                    anchors.centerIn: parent
                    width: root.isMaterial ? implicitWidth : parent.width
                    height: (root.isMaterial && !root.isMaterialHug) ? implicitHeight : parent.height
                    columns: root.vertical ? 1 : root.effectiveMiddleLayout.length + 1
                    columnSpacing: root.laneLayoutSpacing
                    rowSpacing: root.laneLayoutSpacing

                    Repeater {
                        id: middleGroups
                        model: root.effectiveMiddleLayout
                        onItemAdded: root._capsuleBlurRevision += 1
                        onItemRemoved: root._capsuleBlurRevision += 1
                        delegate: middleBarGroupDelegate
                    }

                    LaneOverflowHost {
                        id: middleOverflowHost
                        widgetBar: root.barConfig
                        vertical: root.vertical
                        Layout.fillWidth: root.vertical
                        Layout.fillHeight: !root.vertical
                        visible: root.overflowHiddenGroupsMiddle.length > 0
                        overflowGroups: root.overflowHiddenGroupsMiddle
                    }

                    Component {
                        id: middleBarGroupDelegate
                        BarCapsule {
                            barAxes: root.axes
                            widgetBar: root.barConfig
                            vertical: root.vertical
                            Layout.fillWidth: root.vertical
                            Layout.fillHeight: !root.vertical
                            segmentRole: root.middleSegmentRoles[index] ?? "solo"
                            widgetName: modelData.widgetId
                            widgetEntry: modelData
                            paintBackground: modelData.widgetId !== "island"
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData.widgetId)
                            bgColor: root.getMaterialPillColor(modelData)
                            onEditRequested: (anchor, uid, isGrp) => root.openLiveEditor(anchor, uid, isGrp)
                        }
                    }
                }
            }

            RoundCorner {
                id: centerRightOutwardCorner
                visible: root.isMaterialHug && absoluteCenter.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : centerMaterialPill.x + centerMaterialPill.width
                y: root.vertical ? centerMaterialPill.y + centerMaterialPill.height : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.shellRadius
                color: root.materialPillBgColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft)
            }
        }

        // Right zone (the rail's end)
        Item {
            id: rightLane
            readonly property bool hasContent: root.rightLaneFilled && root.primaryImplicit(rightRow) > 0
            x: root.vertical ? 0 : Math.round(parent.width - width - root.laneMargin)
            y: root.vertical ? Math.round(parent.height - height - (root.isMaterialHug ? 0 : root.laneMargin)) : 0
            width: root.vertical ? parent.width : (!rightLane.hasContent ? 0 : (rightMaterialPill.width + (root.isMaterialHug ? rightLeftOutwardCorner.implicitSize : 0)))
            height: root.vertical ? (!rightLane.hasContent ? 0 : (rightMaterialPill.height + (root.isMaterialHug ? rightLeftOutwardCorner.implicitSize : 0))) : parent.height

            RoundCorner {
                id: rightLeftOutwardCorner
                visible: root.isMaterialHug && rightLane.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : rightMaterialPill.x - implicitSize
                y: root.vertical ? rightMaterialPill.y - implicitSize : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.shellRadius
                color: root.materialPillBgColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight)
            }

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.isMaterial && rightLane.hasContent
                anchors.fill: rightMaterialPill
                radius: rightMaterialPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.axes.shadowOpacity ?? 0.45)
            }

            Rectangle {
                id: rightMaterialPill
                visible: root.rightLaneFilled
                x: root.vertical ? 0 : (root.isMaterial ? (root.isMaterialHug ? Math.round(parent.width - width) : Math.round((parent.width - width) / 2)) : 0)
                y: root.vertical ? Math.round(parent.height - height) : (root.isMaterial && !root.isMaterialHug ? Math.round((parent.height - height) / 2) : 0)
                width: root.vertical ? parent.width : (rightLane.hasContent ? rightRow.implicitWidth + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0)
                height: root.vertical ? (rightLane.hasContent ? rightRow.implicitHeight + (root.isMaterial ? (root.isMaterialHug ? 16 : root.materialPillPadX * 2) : 0) : 0) : (root.isMaterial && !root.isMaterialHug ? rightRow.implicitHeight : parent.height)
                radius: root.isMaterial ? (root.isMaterialHug ? 0 : Appearance.rounding.full) : 0
                color: root.isMaterial ? root.materialPillBgColor : "transparent"
                border.width: (root.isMaterial && !root.styleContext.backplate) ? PersonalizationConfig.barSurfaceBorderWidth(0, root.axes) : 0
                border.color: PersonalizationConfig.barSurfaceBorderColor(ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8), root.axes)

                readonly property bool shellTL: root.axis.isHorizontal ? root.axes.position === "bottom" : root.onRight
                readonly property bool shellTR: false
                readonly property bool shellBL: root.axis.isHorizontal && root.axes.position !== "bottom"
                readonly property bool shellBR: false

                topLeftRadius: root.isMaterial && root.isMaterialHug ? (rightMaterialPill.shellTL ? root.shellRadius : 0) : radius
                topRightRadius: root.isMaterial && root.isMaterialHug ? (rightMaterialPill.shellTR ? root.shellRadius : 0) : radius
                bottomLeftRadius: root.isMaterial && root.isMaterialHug ? (rightMaterialPill.shellBL ? root.shellRadius : 0) : radius
                bottomRightRadius: root.isMaterial && root.isMaterialHug ? (rightMaterialPill.shellBR ? root.shellRadius : 0) : radius

                GridLayout {
                    id: rightRow
                    anchors.centerIn: parent
                    width: root.isMaterial ? implicitWidth : parent.width
                    height: (root.isMaterial && !root.isMaterialHug) ? implicitHeight : parent.height
                    columns: root.vertical ? 1 : root.effectiveRightLayout.length + 1
                    columnSpacing: root.laneLayoutSpacing
                    rowSpacing: root.laneLayoutSpacing

                    LaneOverflowHost {
                        id: rightOverflowHost
                        widgetBar: root.barConfig
                        vertical: root.vertical
                        Layout.fillWidth: root.vertical
                        Layout.fillHeight: !root.vertical
                        visible: root.overflowHiddenGroupsRight.length > 0
                        overflowGroups: root.overflowHiddenGroupsRight
                    }

                    Repeater {
                        id: rightGroups
                        model: root.effectiveRightLayout
                        onItemAdded: root._capsuleBlurRevision += 1
                        onItemRemoved: root._capsuleBlurRevision += 1
                        delegate: rightBarGroupDelegate
                    }

                    Component {
                        id: rightBarGroupDelegate
                        BarCapsule {
                            barAxes: root.axes
                            widgetBar: root.barConfig
                            vertical: root.vertical
                            Layout.fillWidth: root.vertical
                            Layout.fillHeight: !root.vertical
                            segmentRole: root.rightSegmentRoles[index] ?? "solo"
                            widgetName: modelData.widgetId
                            widgetEntry: modelData
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData.widgetId)
                            bgColor: root.getMaterialPillColor(modelData)
                            onEditRequested: (anchor, uid, isGrp) => root.openLiveEditor(anchor, uid, isGrp)
                        }
                    }
                }
            }
        }
    }

    Loader {
        id: liveEditorLoader
        active: false
        sourceComponent: BarLiveEditorWindow {
            anchorItem: root.liveEditorAnchor
            barAxes: root.axes
            targetUid: root.liveEditorUid
            editGroup: root.liveEditorIsGroup
            onDismissed: root.closeLiveEditor()
        }
    }

    Item {
        id: liveAnchorProxy
        width: 1
        height: 1
        opacity: 0
        enabled: false
        z: -1
    }

    Timer {
        interval: 120
        repeat: true
        running: liveEditorLoader.active
        onTriggered: root.syncLiveAnchor()
    }

    // end4's per-widget spacing baseline (transparent pulls the groups
    // together, segmented separates them, panel keeps a wider gap); the
    // D4c spacing axis overrides it (sentinel -1 = these values).
    readonly property real rowSpacing: PersonalizationConfig.resolvedBarSpacing(false, root.axes)
    // end4's vertical spacing ladder — stacked groups need more air on the
    // transparent mode and less on the segmented one; the D4c spacing axis
    // overrides it (sentinel -1 = the per-mode values below).
    readonly property real laneSpacing: PersonalizationConfig.resolvedBarSpacing(true, root.axes)
    // The spacing a lane layout consumes, per orientation.
    readonly property real laneLayoutSpacing: root.vertical ? root.laneSpacing : root.rowSpacing
}
