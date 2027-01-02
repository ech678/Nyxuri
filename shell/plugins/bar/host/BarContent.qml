// Fork & Trim: end4-pC modules/ii/bar/BarContent.qml + Noctalia v5 orthogonal bar layout
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Single-host lane tree for both horizontal rows and vertical rails:
// - Continuous bar surface (splitSections = false) OR 3 section wrappers (splitSections = true)
// - Independent 4-corner radii & continuous backgroundOpacity (no mode locks)
// - Center anchor pinning (Noctalia bar.cpp:1202)
// - Unified deadZone (clickThrough + split/unified scroll + 9-gesture bindings)
// - Dynamic overflow engine (1ms debounce Timer)

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs.services
import qs.services.bar
import qs.services.media
import qs.services.system
import qs.commons
import qs.commons.i18n
import qs.ui
import "../common"
import "../settings"
import "../common/lib/SegmentRoles.js" as SegmentRoles
import "../common/lib/OverflowLayout.js" as OverflowLayout
import "../common/lib/BarStyle.js" as BarStyle
import "../common/lib/BarLayoutEngine.js" as BarLayoutEngine
import "../common/lib/BarOverflow.js" as BarOverflow
import "../components"
import "BarPalette.js" as BarPalette

Item {
    id: root

    property var barConfig: PersonalizationConfig.activeBarConfig()
    readonly property string popupEdge: root.axes.position || "top"
    readonly property var axes: root.barConfig ? root.barConfig.axes : BarDefaults.defaults
    readonly property var deadZone: root.axes && root.axes.deadZone ? root.axes.deadZone : BarDefaults.defaultDeadZone
    readonly property AxisContext axis: AxisContext {
        edge: root.axes.position || "top"
    }
    readonly property bool vertical: root.axis.isVertical
    readonly property bool onRight: root.axes.position === "right"
    readonly property var screen: root.QsWindow.window?.screen
    readonly property real axisSpan: root.vertical ? (root.screen?.height ?? root.height) : (root.screen?.width ?? root.width)
    readonly property real marginEndsPx: BarDefaults.resolveLengthSpec(root.axes.marginEnds, root.axisSpan)

    readonly property real thickness: PersonalizationConfig.resolvedBarThickness(root.axes)
    implicitHeight: root.thickness
    implicitWidth: root.thickness
    width: root.vertical ? implicitWidth : parent.width
    height: root.vertical ? (parent ? parent.height : 0) : implicitHeight

    function primaryImplicit(layout) {
        return BarLayoutEngine.primaryImplicit(layout, root.vertical);
    }

    readonly property real rawBarOpacity: typeof root.axes.backgroundOpacity === "number" ? root.axes.backgroundOpacity : BarDefaults.DEFAULTS.backgroundOpacity
    readonly property var styleContext: BarStyle.resolve(root.axes, {
        marginEndsPx: root.marginEndsPx,
        axisLength: root.axisSpan,
        resolvedOpacity: root.rawBarOpacity < 0 ? Appearance.clamp01(Appearance.backgroundOpacity) : Math.max(0, Math.min(1, root.rawBarOpacity))
    })
    readonly property bool showSectionPills: root.styleContext.showSectionPills
    readonly property bool isSectionHug: root.styleContext.isSectionHug
    readonly property real hugRadius: root.styleContext.concave.hugRadius || 0
    readonly property real laneMargin: PersonalizationConfig.resolvedBarPadding(root.axes)
    readonly property real sectionPillPad: Math.max(2, Math.round((root.thickness - Math.max(16, Math.round(root.thickness * root.styleContext.capsuleThickness))) * 0.5))
    readonly property color surfaceColor: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes)
    readonly property real surfaceBorderWidth: PersonalizationConfig.barSurfaceBorderWidth(root.axes)
    readonly property color surfaceBorderColor: PersonalizationConfig.barSurfaceBorderColor(Appearance.colors.colLayer0Border, root.axes)

    readonly property Item barBackgroundItem: barBackground
    property int _capsuleBlurRevision: 0
    readonly property var capsuleBlurItems: {
        void root._capsuleBlurRevision;
        if (root.styleContext.showBackplateFill || root.showSectionPills || !root.styleContext.capsuleEnabled)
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
    readonly property Item blurPrimaryItem: root.styleContext.showBackplateFill ? barBackground : null
    readonly property var blurAdditionalItems: root.showSectionPills ? [leftSectionPill, centerSectionPill, rightSectionPill] : root.capsuleBlurItems

    // Probe surface geometry
    readonly property real laneCenterX: absoluteCenter.x + contentContainer.x
    readonly property real laneCenterWidth: absoluteCenter.width
    readonly property real laneCenterY: absoluteCenter.y + contentContainer.y
    readonly property real laneCenterHeight: absoluteCenter.height
    readonly property real laneLeftWidth: leftLane.width
    readonly property real laneRightWidth: rightLane.width
    readonly property real laneTopHeight: leftLane.height
    readonly property real laneBottomHeight: rightLane.height
    readonly property real centerPillWidth: centerSectionPill.width
    readonly property Item laneMaskLeft: leftLane
    readonly property Item laneMaskMiddle: absoluteCenter
    readonly property Item laneMaskRight: rightLane
    readonly property real middleRowImplicitWidth: middleRow.implicitWidth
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

    // Spacing
    readonly property real laneLayoutSpacing: PersonalizationConfig.resolvedBarSpacing(root.axes)
    readonly property real rowSpacing: root.laneLayoutSpacing
    readonly property real laneSpacing: root.laneLayoutSpacing

    // Segment roles for fused capsules
    function laneSegmentRoles(entries, repeater) {
        return BarOverflow.segmentRoles(entries, repeater, SegmentRoles);
    }

    readonly property var leftSegmentRoles: root.laneSegmentRoles(root.effectiveLeftLayout, leftGroups)
    readonly property var middleSegmentRoles: root.laneSegmentRoles(root.effectiveMiddleLayout, middleGroups)
    readonly property var rightSegmentRoles: root.laneSegmentRoles(root.effectiveRightLayout, rightGroups)

    // Overflow engine (1ms debounce Timer — never Qt.callLater during incubation).
    readonly property real overflowLength: root.vertical ? contentContainer.height : contentContainer.width
    readonly property real overflowTriggerSize: root.axis.primarySize(leftOverflowHost)
    readonly property var overflowPlan: ({
            left: root.overflowMeasure(root.effectiveLeftLayout, leftGroups, "left"),
            center: root.overflowMeasure(root.effectiveMiddleLayout, middleGroups, "middle"),
            right: root.overflowMeasure(root.effectiveRightLayout, rightGroups, "right")
        })
    onOverflowPlanChanged: overflowTimer.restart()
    onOverflowLengthChanged: overflowTimer.restart()
    onLaneLayoutSpacingChanged: overflowTimer.restart()
    onShowSectionPillsChanged: overflowTimer.restart()
    property var overflowPrevious: ({
            left: [],
            center: [],
            right: []
        })
    property var overflowHiddenGroupsLeft: []
    property var overflowHiddenGroupsMiddle: []
    property var overflowHiddenGroupsRight: []
    readonly property var overflowHiddenIds: BarOverflow.hiddenIds(root.overflowHiddenGroupsLeft, root.overflowHiddenGroupsMiddle, root.overflowHiddenGroupsRight)

    function overflowMeasure(entries, repeater, zone) {
        return BarOverflow.measure(entries, repeater, zone, root, BarLayoutEngine, OverflowLayout);
    }

    function resolveOverflow() {
        const length = root.overflowLength;
        if (!(length > 0))
            return;
        const result = BarOverflow.solve(root.overflowPlan, {
            length: length,
            margin: root.laneMargin,
            spacing: root.laneLayoutSpacing,
            triggerSize: root.overflowTriggerSize,
            positions: {
                left: root.effectiveLeftLayout.length,
                center: root.effectiveMiddleLayout.length,
                right: 0
            }
        }, root.overflowPrevious, OverflowLayout);
        root.overflowPrevious = result.hidden;
        root.applyOverflow(root.effectiveLeftLayout, leftGroups, result.hidden.left, result.sizes.left, "left");
        root.applyOverflow(root.effectiveMiddleLayout, middleGroups, result.hidden.center, result.sizes.center, "middle");
        root.applyOverflow(root.effectiveRightLayout, rightGroups, result.hidden.right, result.sizes.right, "right");
    }

    function sameGroups(a, b) {
        return BarOverflow.sameGroups(a, b);
    }

    function applyOverflow(entries, repeater, hidden, sizes, zone) {
        const result = BarOverflow.apply(entries, repeater, hidden, sizes);
        const hiddenGroups = result.hiddenGroups;
        for (let i = 0; i < result.assignments.length; i += 1) {
            const assignment = result.assignments[i];
            if (assignment.group.inOverflow !== assignment.hidden)
                assignment.group.inOverflow = assignment.hidden;
            assignment.group.setOverflowAllotment(assignment.allotment);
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

    function filterLayout(entries) {
        return BarLayoutEngine.filterLayout(entries, root);
    }

    readonly property var effectiveLeftLayout: {
        const revision = BarWidgetRegistry.revision;
        return filterLayout(root.barConfig ? root.barConfig.lanes.left : []);
    }
    readonly property var effectiveMiddleLayout: {
        const revision = BarWidgetRegistry.revision;
        return filterLayout(root.barConfig ? root.barConfig.lanes.middle : []);
    }
    readonly property var effectiveRightLayout: {
        const revision = BarWidgetRegistry.revision;
        return filterLayout(root.barConfig ? root.barConfig.lanes.right : []);
    }
    readonly property bool leftLaneFilled: root.effectiveLeftLayout.length > 0
    readonly property bool centerLaneFilled: root.effectiveMiddleLayout.length > 0
    readonly property bool rightLaneFilled: root.effectiveRightLayout.length > 0
    readonly property bool centerOnly: !root.leftLaneFilled && !root.rightLaneFilled

    Binding {
        target: GlobalStates
        property: "barCenterOnly"
        value: root.centerOnly
        restoreMode: Binding.RestoreBinding
    }

    function widgetAvailable(id) {
        return BarWidgetRegistry.isAvailable(id);
    }

    function injectWidgetEntry(loader, entry) {
        if (loader.item && loader.item.widgetEntry !== undefined)
            loader.item.widgetEntry = entry;
        if (loader.item && loader.item.widgetBar !== undefined)
            loader.item.widgetBar = Qt.binding(() => root.barConfig);
        if (loader.item && loader.item.vertical !== undefined)
            loader.item.vertical = Qt.binding(() => root.axis.isVertical);
    }

    function capsuleMembersFor(entry) {
        if (!entry || entry.widgetId !== "capsuleGroup")
            return [];
        return PersonalizationConfig.capsuleMembers(entry).filter(member => member && member.enabled !== false);
    }

    function paletteFor(name) {
        return BarWidgetRegistry.palette(name);
    }

    function materialPillOverride(name) {
        return BarWidgetRegistry.materialPill(name);
    }

    function capsulePaint(entryOrName) {
        return BarLayoutEngine.capsulePaint(entryOrName, root);
    }

    function shouldPaintMaterialPill(entryOrName) {
        return root.capsulePaint(entryOrName).paint;
    }

    function getMaterialPillColor(entryOrName) {
        return BarPalette.pillContainer(root.capsulePaint(entryOrName).palette, M3Tokens.color);
    }

    // Center anchor pinning (Noctalia bar.cpp:1202): if a middle-lane entry
    // declares overrides.anchor === true, pin THAT widget's center to the bar
    // midline instead of the whole lane's geometric midpoint.
    readonly property real centerAnchorPos: {
        const containerSpan = root.vertical ? contentContainer.height : contentContainer.width;
        const laneSpan = root.vertical ? absoluteCenter.height : absoluteCenter.width;
        const midline = containerSpan * 0.5;
        let anchorItem = null;
        for (let i = 0; i < middleGroups.count; i += 1) {
            const cap = middleGroups.itemAt(i);
            if (cap && cap.visible && cap.widgetEntry && cap.widgetEntry.overrides && cap.widgetEntry.overrides.anchor === true) {
                anchorItem = cap;
                break;
            }
        }
        if (!anchorItem)
            return Math.round(midline - laneSpan * 0.5);
        const mapped = anchorItem.mapToItem(absoluteCenter, anchorItem.width * 0.5, anchorItem.height * 0.5);
        const anchorCenter = root.vertical ? mapped.y : mapped.x;
        const startBound = leftLane.hasContent ? ((root.vertical ? leftLane.y + leftLane.height : leftLane.x + leftLane.width) + root.laneLayoutSpacing) : root.laneMargin;
        const endBound = (rightLane.hasContent ? ((root.vertical ? rightLane.y : rightLane.x) - root.laneLayoutSpacing) : (containerSpan - root.laneMargin)) - laneSpan;
        const desired = Math.round(midline - anchorCenter);
        return Math.max(startBound, Math.min(Math.max(startBound, endBound), desired));
    }

    // Live editor anchor & host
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
        } catch (error) {
            console.warn("BarContent: failed to map live editor anchor:", error);
        }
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

    // Dead-zone gesture & scroll handling (Noctalia v5 dead_zone + Nyxuri split scroll mode).
    readonly property string deadZoneScrollMode: String(root.deadZone.scrollMode || "split")
    readonly property string leftAction: String(root.deadZone.leftScrollAction || "brightness")
    readonly property string rightAction: String(root.deadZone.rightScrollAction || "volume")
    readonly property bool scrollHintsEnabled: root.deadZone.showScrollHints !== false
    readonly property bool reverseScroll: root.deadZone.reverseScroll === true
    readonly property var deadZoneBindings: BarClickActions.resolveDeadZoneBindings(root.deadZone.actions)

    function dispatchDeadZoneGesture(gesture: string): void {
        const spec = root.deadZoneBindings[gesture];
        if (!spec)
            return;
        BarClickActions.dispatch(spec, "bar:dead-zone", { screen: root.screen });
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
            if (root.deadZone.scrollWrap === false) {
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

    function handleDeadZoneScroll(zoneAction: string, isUp: bool): void {
        const effUp = root.reverseScroll ? !isUp : isUp;
        if (root.deadZoneScrollMode === "unified") {
            root.dispatchDeadZoneGesture(effUp ? "scroll_up" : "scroll_down");
            return;
        }
        root.performScrollAction(zoneAction, effUp);
    }

    function closeOSD(): void {
        if (GlobalStates.osdKind !== "")
            GlobalStates.osdKind = "";
    }

    function getScrollIcon(action: string): string {
        return BarLayoutEngine.getScrollIcon(action);
    }

    function getScrollTooltip(action: string): string {
        const key = BarLayoutEngine.scrollTooltipKey(action);
        return key === "" ? "" : I18n.tr(key);
    }

    // Fit content length mode
    readonly property bool isFitLength: root.axes.fitContent === true && !root.centerOnly
    readonly property real fitContentSpan: BarOverflow.fitSpan(leftLane, absoluteCenter, rightLane, root.vertical, root.laneMargin, root.laneLayoutSpacing, root.vertical ? root.height : root.width)

    // Continuous bar surface shadow & background (splitSections === false && hasSurface)
    RectangularShadow {
        visible: root.styleContext.shadowEnabled && root.styleContext.showBackplateFill
        anchors.fill: barBackground
        topLeftRadius: barBackground.topLeftRadius
        topRightRadius: barBackground.topRightRadius
        bottomLeftRadius: barBackground.bottomLeftRadius
        bottomRightRadius: barBackground.bottomRightRadius
        blur: 12
        offset: Qt.vector2d(0, 2)
        spread: 1
        color: Qt.alpha(Appearance.colors.colShadow, root.styleContext.shadowOpacity)
        cached: true
    }

    Rectangle {
        id: barBackground
        objectName: "barBackground"
        anchors.centerIn: parent
        width: root.isFitLength && !root.vertical ? root.fitContentSpan : parent.width
        height: root.isFitLength && root.vertical ? root.fitContentSpan : parent.height
        color: root.styleContext.showBackplateFill ? root.surfaceColor : "transparent"
        topLeftRadius: root.styleContext.showBackplateFill ? root.styleContext.convexRadii.tl : 0
        topRightRadius: root.styleContext.showBackplateFill ? root.styleContext.convexRadii.tr : 0
        bottomLeftRadius: root.styleContext.showBackplateFill ? root.styleContext.convexRadii.bl : 0
        bottomRightRadius: root.styleContext.showBackplateFill ? root.styleContext.convexRadii.br : 0
        border.width: root.styleContext.showBackplateFill ? root.surfaceBorderWidth : 0
        border.color: root.surfaceBorderColor
    }

    Item {
        id: contentContainer
        anchors.fill: barBackground

        // Dead-zone pointer surfaces (below lanes so widgets win).
        FocusedScrollMouseArea {
            id: barLeftScrollArea
            x: 0
            y: 0
            width: root.vertical ? parent.width : Math.max(0, absoluteCenter.x)
            height: root.vertical ? Math.max(0, absoluteCenter.y) : parent.height

            onScrollDown: root.handleDeadZoneScroll(root.leftAction, false)
            onScrollUp: root.handleDeadZoneScroll(root.leftAction, true)
            onMovedAway: root.closeOSD()
            onLeftClicked: root.dispatchDeadZoneGesture("left")
            onMiddleClicked: root.dispatchDeadZoneGesture("middle")
            onRightClicked: root.dispatchDeadZoneGesture("right")

            ScrollHint {
                reveal: barLeftScrollArea.hovered && root.scrollHintsEnabled && root.deadZoneScrollMode === "split" && root.leftAction !== "none"
                icon: root.getScrollIcon(root.leftAction)
                tooltipText: root.getScrollTooltip(root.leftAction)
                side: root.vertical ? "top" : "left"
                x: root.vertical ? Math.round((parent.width - width) * 0.5) : Math.max(0, parent.width - width - Appearance.sizes.spacingLarge)
                y: root.vertical ? Math.max(0, parent.height - height - Appearance.sizes.spacingLarge) : Math.round((parent.height - height) * 0.5)
                z: 1
            }
        }

        FocusedScrollMouseArea {
            id: barRightScrollArea
            x: root.vertical ? 0 : (absoluteCenter.x + absoluteCenter.width)
            y: root.vertical ? (absoluteCenter.y + absoluteCenter.height) : 0
            width: root.vertical ? parent.width : Math.max(0, parent.width - (absoluteCenter.x + absoluteCenter.width))
            height: root.vertical ? Math.max(0, parent.height - (absoluteCenter.y + absoluteCenter.height)) : parent.height

            onScrollDown: root.handleDeadZoneScroll(root.rightAction, false)
            onScrollUp: root.handleDeadZoneScroll(root.rightAction, true)
            onMovedAway: root.closeOSD()
            onLeftClicked: root.dispatchDeadZoneGesture("left")
            onMiddleClicked: root.dispatchDeadZoneGesture("middle")
            onRightClicked: root.dispatchDeadZoneGesture("right")

            ScrollHint {
                reveal: barRightScrollArea.hovered && root.scrollHintsEnabled && root.deadZoneScrollMode === "split" && root.rightAction !== "none"
                icon: root.getScrollIcon(root.rightAction)
                tooltipText: root.getScrollTooltip(root.rightAction)
                side: root.vertical ? "bottom" : "right"
                x: root.vertical ? Math.round((parent.width - width) * 0.5) : Appearance.sizes.spacingLarge
                y: root.vertical ? Appearance.sizes.spacingLarge : Math.round((parent.height - height) * 0.5)
                z: 1
            }
        }

        // Back/forward & horizontal wheel on dead zone.
        TapHandler {
            acceptedButtons: Qt.BackButton | Qt.ForwardButton
            onTapped: (_pt, button) => {
                const g = BarClickActions.gestureForButton(button);
                if (g !== "")
                    root.dispatchDeadZoneGesture(g);
            }
        }

        // Left lane (rail start)
        Item {
            id: leftLane

            readonly property bool hasContent: root.leftLaneFilled && root.primaryImplicit(leftRow) > 0
            x: root.vertical ? 0 : (root.isSectionHug ? 0 : Math.round(root.laneMargin))
            y: root.vertical ? (root.isSectionHug ? 0 : Math.round(root.laneMargin)) : 0
            width: root.vertical ? parent.width : (!leftLane.hasContent ? 0 : (leftSectionPill.width + (root.isSectionHug ? leftRightOutwardCorner.implicitSize : 0)))
            height: root.vertical ? (!leftLane.hasContent ? 0 : (leftSectionPill.height + (root.isSectionHug ? leftRightOutwardCorner.implicitSize : 0))) : parent.height

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.showSectionPills && leftLane.hasContent
                anchors.fill: leftSectionPill
                radius: leftSectionPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.styleContext.shadowOpacity)
                cached: true
            }

            Rectangle {
                id: leftSectionPill
                visible: root.leftLaneFilled
                x: 0
                y: root.vertical ? 0 : (root.showSectionPills && !root.isSectionHug ? Math.round((parent.height - height) / 2) : 0)
                width: root.vertical ? parent.width : (leftLane.hasContent ? leftRow.implicitWidth + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0)
                height: root.vertical ? (leftLane.hasContent ? leftRow.implicitHeight + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0) : (root.showSectionPills && !root.isSectionHug ? leftRow.implicitHeight : parent.height)
                radius: root.showSectionPills ? (root.isSectionHug ? 0 : Math.min(height, width) * 0.5) : 0
                color: root.showSectionPills ? root.surfaceColor : "transparent"
                border.width: root.showSectionPills ? root.surfaceBorderWidth : 0
                border.color: root.surfaceBorderColor

                readonly property bool shellTL: false
                readonly property bool shellTR: root.axis.isHorizontal && root.axes.position === "bottom"
                readonly property bool shellBL: root.axis.isVertical && root.onRight
                readonly property bool shellBR: root.axis.isHorizontal ? root.axes.position !== "bottom" : !root.onRight

                topLeftRadius: root.showSectionPills && root.isSectionHug ? (leftSectionPill.shellTL ? root.hugRadius : 0) : radius
                topRightRadius: root.showSectionPills && root.isSectionHug ? (leftSectionPill.shellTR ? root.hugRadius : 0) : radius
                bottomLeftRadius: root.showSectionPills && root.isSectionHug ? (leftSectionPill.shellBL ? root.hugRadius : 0) : radius
                bottomRightRadius: root.showSectionPills && root.isSectionHug ? (leftSectionPill.shellBR ? root.hugRadius : 0) : radius

                GridLayout {
                    id: leftRow
                    anchors.centerIn: parent
                    width: root.showSectionPills ? implicitWidth : parent.width
                    height: (root.showSectionPills && !root.isSectionHug) ? implicitHeight : parent.height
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
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData)
                            bgColor: root.getMaterialPillColor(modelData)
                            pillPalette: root.capsulePaint(modelData).palette
                            onEditRequested: (anchor, uid, isGrp) => root.openLiveEditor(anchor, uid, isGrp)
                        }
                    }
                }
            }

            RoundCorner {
                id: leftRightOutwardCorner
                visible: root.isSectionHug && leftLane.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : leftSectionPill.x + leftSectionPill.width
                y: root.vertical ? leftSectionPill.y + leftSectionPill.height : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.hugRadius
                color: root.surfaceColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft)
            }
        }

        // Center lane (supports Noctalia anchor midline pinning)
        Item {
            id: absoluteCenter
            readonly property bool hasContent: root.centerLaneFilled && root.primaryImplicit(middleRow) > 0
            x: root.vertical ? 0 : root.centerAnchorPos
            y: root.vertical ? root.centerAnchorPos : 0
            width: root.vertical ? parent.width : (!absoluteCenter.hasContent ? 0 : (centerSectionPill.width + (root.isSectionHug ? (centerLeftOutwardCorner.implicitSize + centerRightOutwardCorner.implicitSize) : 0)))
            height: root.vertical ? (!absoluteCenter.hasContent ? 0 : (centerSectionPill.height + (root.isSectionHug ? (centerLeftOutwardCorner.implicitSize + centerRightOutwardCorner.implicitSize) : 0))) : parent.height

            RoundCorner {
                id: centerLeftOutwardCorner
                visible: root.isSectionHug && absoluteCenter.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : centerSectionPill.x - implicitSize
                y: root.vertical ? centerSectionPill.y - implicitSize : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.hugRadius
                color: root.surfaceColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight)
            }

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.showSectionPills && absoluteCenter.hasContent
                anchors.fill: centerSectionPill
                radius: centerSectionPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.styleContext.shadowOpacity)
                cached: true
            }

            Rectangle {
                id: centerSectionPill
                visible: root.centerLaneFilled
                anchors.centerIn: parent
                width: root.vertical ? parent.width : (absoluteCenter.hasContent ? middleRow.implicitWidth + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0)
                height: root.vertical ? (absoluteCenter.hasContent ? middleRow.implicitHeight + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0) : (root.showSectionPills && !root.isSectionHug ? middleRow.implicitHeight : parent.height)
                radius: root.showSectionPills ? (root.isSectionHug ? 0 : Math.min(height, width) * 0.5) : 0
                color: root.showSectionPills ? root.surfaceColor : "transparent"
                border.width: root.showSectionPills ? root.surfaceBorderWidth : 0
                border.color: root.surfaceBorderColor

                readonly property bool mirror: root.axis.isHorizontal ? root.axes.position === "bottom" : root.onRight
                readonly property bool shellTL: centerSectionPill.mirror
                readonly property bool shellTR: centerSectionPill.mirror !== root.vertical
                readonly property bool shellBL: root.axis.isHorizontal ? !centerSectionPill.mirror : centerSectionPill.mirror
                readonly property bool shellBR: !centerSectionPill.mirror

                topLeftRadius: root.showSectionPills && root.isSectionHug ? (centerSectionPill.shellTL ? root.hugRadius : 0) : radius
                topRightRadius: root.showSectionPills && root.isSectionHug ? (centerSectionPill.shellTR ? root.hugRadius : 0) : radius
                bottomLeftRadius: root.showSectionPills && root.isSectionHug ? (centerSectionPill.shellBL ? root.hugRadius : 0) : radius
                bottomRightRadius: root.showSectionPills && root.isSectionHug ? (centerSectionPill.shellBR ? root.hugRadius : 0) : radius

                GridLayout {
                    id: middleRow
                    anchors.centerIn: parent
                    width: root.showSectionPills ? implicitWidth : parent.width
                    height: (root.showSectionPills && !root.isSectionHug) ? implicitHeight : parent.height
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
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData)
                            bgColor: root.getMaterialPillColor(modelData)
                            pillPalette: root.capsulePaint(modelData).palette
                            onEditRequested: (anchor, uid, isGrp) => root.openLiveEditor(anchor, uid, isGrp)
                        }
                    }
                }
            }

            RoundCorner {
                id: centerRightOutwardCorner
                visible: root.isSectionHug && absoluteCenter.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : centerSectionPill.x + centerSectionPill.width
                y: root.vertical ? centerSectionPill.y + centerSectionPill.height : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.hugRadius
                color: root.surfaceColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft)
            }
        }

        // Right lane (rail end)
        Item {
            id: rightLane
            readonly property bool hasContent: root.rightLaneFilled && root.primaryImplicit(rightRow) > 0
            x: root.vertical ? 0 : Math.round(parent.width - width - (root.isSectionHug ? 0 : root.laneMargin))
            y: root.vertical ? Math.round(parent.height - height - (root.isSectionHug ? 0 : root.laneMargin)) : 0
            width: root.vertical ? parent.width : (!rightLane.hasContent ? 0 : (rightSectionPill.width + (root.isSectionHug ? rightLeftOutwardCorner.implicitSize : 0)))
            height: root.vertical ? (!rightLane.hasContent ? 0 : (rightSectionPill.height + (root.isSectionHug ? rightLeftOutwardCorner.implicitSize : 0))) : parent.height

            RoundCorner {
                id: rightLeftOutwardCorner
                visible: root.isSectionHug && rightLane.hasContent
                x: root.vertical ? (root.onRight ? parent.width - implicitSize : 0) : rightSectionPill.x - implicitSize
                y: root.vertical ? rightSectionPill.y - implicitSize : (root.axes.position === "bottom" ? parent.height - implicitSize : 0)
                implicitSize: root.hugRadius
                color: root.surfaceColor
                corner: root.vertical ? (root.onRight ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft) : (root.axes.position !== "bottom" ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight)
            }

            RectangularShadow {
                visible: root.styleContext.shadowEnabled && root.showSectionPills && rightLane.hasContent
                anchors.fill: rightSectionPill
                radius: rightSectionPill.radius
                blur: 8
                offset: Qt.vector2d(0, 2)
                spread: 1
                color: Qt.alpha(Appearance.colors.colShadow, root.styleContext.shadowOpacity)
                cached: true
            }

            Rectangle {
                id: rightSectionPill
                visible: root.rightLaneFilled
                x: root.vertical ? 0 : Math.round(parent.width - width)
                y: root.vertical ? Math.round(parent.height - height) : (root.showSectionPills && !root.isSectionHug ? Math.round((parent.height - height) / 2) : 0)
                width: root.vertical ? parent.width : (rightLane.hasContent ? rightRow.implicitWidth + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0)
                height: root.vertical ? (rightLane.hasContent ? rightRow.implicitHeight + (root.showSectionPills ? (root.isSectionHug ? 16 : root.sectionPillPad * 2) : 0) : 0) : (root.showSectionPills && !root.isSectionHug ? rightRow.implicitHeight : parent.height)
                radius: root.showSectionPills ? (root.isSectionHug ? 0 : Math.min(height, width) * 0.5) : 0
                color: root.showSectionPills ? root.surfaceColor : "transparent"
                border.width: root.showSectionPills ? root.surfaceBorderWidth : 0
                border.color: root.surfaceBorderColor

                readonly property bool shellTL: root.axis.isHorizontal ? root.axes.position === "bottom" : root.onRight
                readonly property bool shellTR: root.axis.isVertical && !root.onRight
                readonly property bool shellBL: root.axis.isHorizontal && root.axes.position !== "bottom"
                readonly property bool shellBR: false

                topLeftRadius: root.showSectionPills && root.isSectionHug ? (rightSectionPill.shellTL ? root.hugRadius : 0) : radius
                topRightRadius: root.showSectionPills && root.isSectionHug ? (rightSectionPill.shellTR ? root.hugRadius : 0) : radius
                bottomLeftRadius: root.showSectionPills && root.isSectionHug ? (rightSectionPill.shellBL ? root.hugRadius : 0) : radius
                bottomRightRadius: root.showSectionPills && root.isSectionHug ? (rightSectionPill.shellBR ? root.hugRadius : 0) : radius

                GridLayout {
                    id: rightRow
                    anchors.centerIn: parent
                    width: root.showSectionPills ? implicitWidth : parent.width
                    height: (root.showSectionPills && !root.isSectionHug) ? implicitHeight : parent.height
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
                            paintMaterialPill: root.shouldPaintMaterialPill(modelData)
                            bgColor: root.getMaterialPillColor(modelData)
                            pillPalette: root.capsulePaint(modelData).palette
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
}
