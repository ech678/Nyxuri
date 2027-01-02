pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.services.bar
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import "../common/lib/BarWidgetFiles.js" as BarWidgetFiles
import "../common/lib/BarStyle.js" as BarStyle
import "BarPalette.js" as BarPalette

// Unified capsule container & 9-gesture pointer host (Noctalia v5 aligned):
// - Single atomic widget (including 1:1 circular icon buttons)
// - Reversible capsuleGroup (multi-member shared capsule + accordion delay/duration
//   + per-member optical-roundness hover slices with zero dead pixels)
// - Inline host children (LaneOverflowHost expander icon)
// - Common widget options: capsule (inherit/on/off), capsuleFill/Foreground/Border/
//   BorderWidth/Padding/Radius/Opacity/Thickness, color/iconColor, scale/fontScale,
//   fontFamily/fontWeight, customLabel, showGlyph, customImage, interactive,
//   showTooltip, scrollRepeat, actions (4-layer 9-gesture merge)
Item {
    id: root
    readonly property int widgetRevision: BarWidgetRegistry.revision

    function widgetSource(id) {
        const pluginUrl = BarWidgetRegistry.sourceUrl(id);
        if (pluginUrl !== "")
            return pluginUrl;
        const file = BarWidgetFiles.fileFor(id);
        return file !== "" ? Qt.resolvedUrl("../" + file) : "";
    }

    function syncLoaderFailure(loader, widgetId, source) {
        if (!loader)
            return;
        if (loader.status === Loader.Error)
            BarWidgetRegistry.reportLoadFailure(widgetId, "Unable to load bar widget: " + String(source || ""));
        else if (loader.status === Loader.Ready || loader.status === Loader.Null)
            BarWidgetRegistry.clearLoadFailure(widgetId);
    }

    property var barAxes: PersonalizationConfig.barAxes
    property var widgetBar: null
    property string widgetName: ""
    property var widgetEntry: null
    property string segmentRole: "solo"
    property bool vertical: false
    property bool paintBackground: true
    property bool paintMaterialPill: false
    property color bgColor: Appearance.colors.colLayer1
    property string pillPalette: ""
    property bool inOverflow: false
    property bool overflowHidden: false

    default property alias content: manualSlot.data

    signal editRequested(Item anchorItem, string uid, bool isGroup)

    readonly property var styleContext: BarStyle.resolve(root.barAxes)
    readonly property var overrides: root.widgetEntry && root.widgetEntry.overrides ? root.widgetEntry.overrides : ({})
    readonly property bool isGroup: root.widgetName === "capsuleGroup"
    readonly property bool hasManualContent: manualSlot.children.length > 0
    readonly property bool isExpandingSpacer: !root.isGroup && root.widgetName === "spacer" && root.overrides.expand === true
    readonly property var rawGroupMembers: root.isGroup ? PersonalizationConfig.capsuleMembers(root.widgetEntry) : []
    property int _groupLayoutRevision: 0
    readonly property var enabledGroupMembers: {
        if (!root.isGroup)
            return [];
        const list = [];
        for (let i = 0; i < root.rawGroupMembers.length; i += 1) {
            const m = root.rawGroupMembers[i];
            if (m && m.enabled !== false)
                list.push(m);
        }
        return list;
    }

    // Group accordion state with configurable delay & duration (Noctalia parity).
    readonly property bool accordionEnabled: root.isGroup && root.overrides.accordion === true && root.enabledGroupMembers.length > 1
    readonly property string accordionDirection: String(root.overrides.accordionDirection || "end")
    readonly property int anchorMemberIndex: root.accordionDirection === "start" ? 0 : Math.max(0, root.enabledGroupMembers.length - 1)
    readonly property int accordionDurationMs: {
        const v = Number(root.overrides.accordionDurationMs);
        return isFinite(v) && v >= 0 ? Math.min(2000, Math.round(v)) : 220;
    }
    readonly property int accordionDelayMs: {
        const v = Number(root.overrides.accordionDelayMs);
        return isFinite(v) && v >= 0 ? Math.min(2000, Math.round(v)) : 0;
    }
    property bool _accordionDelayedOpen: false
    readonly property bool accordionExpanded: !root.accordionEnabled || (root.accordionDelayMs <= 0 ? groupHover.hovered : root._accordionDelayedOpen)

    Timer {
        id: accordionDelayTimer
        interval: Math.max(1, root.accordionDelayMs)
        repeat: false
        onTriggered: {
            if (groupHover.hovered)
                root._accordionDelayedOpen = true;
        }
    }

    Connections {
        target: groupHover
        function onHoveredChanged(): void {
            if (!root.accordionEnabled || root.accordionDelayMs <= 0) {
                accordionDelayTimer.stop();
                root._accordionDelayedOpen = groupHover.hovered;
                return;
            }
            if (groupHover.hovered)
                accordionDelayTimer.restart();
            else {
                accordionDelayTimer.stop();
                root._accordionDelayedOpen = false;
            }
        }
    }

    function resolveColorOverridden(raw) {
        const key = String(raw || "");
        return key !== "" && key !== "default";
    }

    function resolveInkOverridden(raw) {
        const key = String(raw || "");
        return key !== "" && key !== "default" && key !== "transparent";
    }

    function resolveTokenColor(raw, fallback) {
        return PersonalizationConfig.resolvedColorSpec(String(raw || ""), fallback);
    }

    function resolveOnTokenColor(raw) {
        switch (String(raw || "")) {
        case "primary":
            return Appearance.colors.colOnPrimary;
        case "primaryContainer":
            return Appearance.colors.colOnPrimaryContainer;
        case "secondary":
            return Appearance.colors.colOnSecondary;
        case "secondaryContainer":
            return Appearance.colors.colOnSecondaryContainer;
        case "tertiary":
            return Appearance.colors.colOnTertiary;
        case "tertiaryContainer":
            return Appearance.colors.colOnTertiaryContainer;
        case "error":
            return Appearance.m3colors.m3onError;
        default:
            return null;
        }
    }

    // Geometry: capsuleThickness fraction (Noctalia v5) instead of verticalInset.
    readonly property real baseBarCross: PersonalizationConfig.resolvedBarThickness(root.barAxes)
    readonly property real resolvedCapsuleThickness: {
        const ov = Number(root.overrides.capsuleThickness);
        if (isFinite(ov) && ov >= 0.1 && ov <= 1.0)
            return ov;
        return root.styleContext.capsuleThickness;
    }
    readonly property real capsuleCross: Math.max(16, Math.round(root.baseBarCross * root.resolvedCapsuleThickness))
    readonly property real memberInset: Math.max(2, Math.round((root.capsuleCross - Math.max(16, root.capsuleCross - 4)) * 0.5))

    readonly property bool hasExplicitBarPadding: !!(root.barAxes && typeof root.barAxes.capsulePadding === "number" && root.barAxes.capsulePadding >= 0 && root.barAxes.capsulePadding !== BarDefaults.defaults.capsulePadding)
    readonly property bool hasExplicitEntryPadding: typeof root.overrides.capsulePadding === "number" && root.overrides.capsulePadding >= 0
    readonly property real basePadding: {
        if (root.hasExplicitEntryPadding)
            return root.overrides.capsulePadding;
        if (!root.showsBackground)
            return 0;
        if (root.styleContext.showSectionPills && !root.paintMaterialPill)
            return 0;
        const resolved = PersonalizationConfig.resolvedCapsulePadding(root.barAxes);
        if (root.isGroup && root.paintMaterialPill && !root.hasExplicitBarPadding)
            return Math.max(resolved, 8);
        return resolved;
    }
    readonly property real padding: root.basePadding
    readonly property alias bgItem: capsuleBg
    readonly property real memberSpacing: {
        if (typeof root.overrides.widgetSpacing === "number" && root.overrides.widgetSpacing >= 0)
            return root.overrides.widgetSpacing;
        return Math.max(4, PersonalizationConfig.resolvedBarSpacing(root.barAxes));
    }

    // Per-widget capsule toggle: entry.overrides.capsule (true|false|null) -> barAxes.capsule.
    readonly property bool entryCapsuleOn: typeof root.overrides.capsule === "boolean" ? root.overrides.capsule : root.styleContext.capsuleEnabled
    readonly property string entryCapsuleFillRaw: String(root.overrides.capsuleFill || "")
    readonly property bool explicitFillOverride: root.resolveColorOverridden(root.entryCapsuleFillRaw)
    readonly property bool explicitTransparentOverride: root.entryCapsuleFillRaw === "transparent"
    readonly property bool showsBackground: root.paintBackground && root.entryCapsuleOn && !root.explicitTransparentOverride
    readonly property bool useTintFill: root.showsBackground && root.styleContext.capsuleTint && root.paintMaterialPill && !root.explicitFillOverride
    readonly property color resolvedDefaultFill: root.useTintFill ? root.bgColor : root.resolveTokenColor(root.styleContext.capsuleFill, Appearance.colors.colLayer1)
    readonly property color resolvedFillColor: !root.showsBackground ? "transparent" : (root.explicitFillOverride ? root.resolveTokenColor(root.entryCapsuleFillRaw, root.resolvedDefaultFill) : root.resolvedDefaultFill)
    readonly property real resolvedBgOpacity: (typeof root.overrides.capsuleOpacity === "number" && root.overrides.capsuleOpacity >= 0) ? Math.max(0, Math.min(1, root.overrides.capsuleOpacity)) : root.styleContext.capsuleOpacity
    readonly property color effectiveFillColor: root.showsBackground ? ColorUtils.transparentize(root.resolvedFillColor, 1 - Math.max(0, Math.min(1, root.resolvedBgOpacity))) : "transparent"

    // Capsule border
    readonly property string resolvedBorderRaw: root.resolveColorOverridden(root.overrides.capsuleBorder) ? String(root.overrides.capsuleBorder) : root.styleContext.capsuleBorder
    readonly property real resolvedBorderWidth: {
        if (!root.showsBackground || root.resolvedBorderRaw === "" || root.resolvedBorderRaw === "transparent")
            return 0;
        const ov = Number(root.overrides.capsuleBorderWidth);
        if (isFinite(ov) && ov >= 0)
            return ov;
        return root.styleContext.capsuleBorderWidth;
    }
    readonly property color resolvedBorderColor: root.resolvedBorderWidth > 0 ? root.resolveTokenColor(root.resolvedBorderRaw, Appearance.m3colors.m3outlineVariant) : "transparent"

    // Foreground & icon color chain:
    // widget color -> capsuleForeground (entry -> bar) -> bar widgetColor -> auto tint / contrast.
    readonly property var autoFillOnColor: root.explicitFillOverride ? root.resolveOnTokenColor(root.entryCapsuleFillRaw) : null
    readonly property string entryCapsuleFgRaw: String(root.overrides.capsuleForeground || "")
    readonly property string barCapsuleFgRaw: root.barAxes ? String(root.barAxes.capsuleForeground || "") : ""
    readonly property string barWidgetColorRaw: root.barAxes ? String(root.barAxes.widgetColor || "") : ""
    readonly property string barIconColorRaw: root.barAxes ? String(root.barAxes.widgetIconColor || "") : ""
    readonly property bool hasContentOverride: root.resolveInkOverridden(root.overrides.color)
        || (root.showsBackground && (root.resolveInkOverridden(root.entryCapsuleFgRaw) || root.resolveInkOverridden(root.barCapsuleFgRaw)))
        || root.resolveInkOverridden(root.barWidgetColorRaw)
        || root.autoFillOnColor !== null
    readonly property bool contentColorOverridden: root.hasContentOverride
    readonly property color tintDefaultInk: root.pillPalette !== "" ? BarPalette.pillInk(root.pillPalette, M3Tokens.color, ColorUtils) : BarPalette.pillInk(root.widgetName, M3Tokens.color, ColorUtils)
    readonly property color defaultInk: root.useTintFill ? root.tintDefaultInk : ColorUtils.ensureReadable(Appearance.colors.colOnLayer1, root.showsBackground ? root.resolvedFillColor : Appearance.colors.colLayer0, 4.5)
    readonly property color contentColor: {
        if (root.resolveInkOverridden(root.overrides.color))
            return root.resolveTokenColor(root.overrides.color, root.defaultInk);
        if (root.showsBackground && root.resolveInkOverridden(root.entryCapsuleFgRaw))
            return root.resolveTokenColor(root.entryCapsuleFgRaw, root.defaultInk);
        if (root.showsBackground && root.resolveInkOverridden(root.barCapsuleFgRaw))
            return root.resolveTokenColor(root.barCapsuleFgRaw, root.defaultInk);
        if (root.resolveInkOverridden(root.barWidgetColorRaw))
            return root.resolveTokenColor(root.barWidgetColorRaw, root.defaultInk);
        if (root.autoFillOnColor !== null)
            return root.autoFillOnColor;
        return root.defaultInk;
    }
    readonly property bool iconColorOverridden: root.resolveInkOverridden(root.overrides.iconColor) || root.resolveInkOverridden(root.barIconColorRaw) || root.contentColorOverridden
    readonly property color iconColor: {
        if (root.resolveInkOverridden(root.overrides.iconColor))
            return root.resolveTokenColor(root.overrides.iconColor, root.contentColor);
        if (root.resolveInkOverridden(root.barIconColorRaw))
            return root.resolveTokenColor(root.barIconColorRaw, root.contentColor);
        return root.contentColor;
    }

    // Content & loader plumbing
    readonly property Item singleItem: !root.isGroup ? singleLoader.item : null
    readonly property Item loadedWidget: root.singleItem
    readonly property Item widgetLoader: root.isGroup ? groupHost : singleLoader
    readonly property var overflowWidget: root.isGroup ? groupHost : root.singleItem
    readonly property bool isInteractive: root.overrides.interactive !== false
    readonly property bool effectiveShowTooltip: typeof root.overrides.showTooltip === "boolean" ? root.overrides.showTooltip : (root.barAxes ? root.barAxes.showTooltip !== false : true)
    readonly property string effectiveScrollRepeat: String(root.overrides.scrollRepeat || "auto")

    readonly property bool rawHasContent: {
        if (root.widgetEntry && root.widgetEntry.enabled === false)
            return false;
        if (root.hasManualContent)
            return true;
        if (root.isGroup) {
            void root._groupLayoutRevision;
            for (let i = 0; i < groupRepeater.count; i += 1) {
                const slot = groupRepeater.itemAt(i);
                if (slot && slot.memberHasContent)
                    return true;
            }
            return false;
        }
        if (root.singleItem && root.singleItem.hasContent !== undefined)
            return root.singleItem.hasContent === true;
        if (root.singleItem && root.singleItem.barWidgetVisible !== undefined)
            return root.singleItem.barWidgetVisible === true;
        return root.widgetName !== "" && singleLoader.status === Loader.Ready;
    }
    readonly property bool hasContent: !root.inOverflow && !root.overflowHidden && root.rawHasContent

    readonly property bool isCircular: !root.isGroup && !root.hasManualContent && root.singleItem !== null && root.singleItem.circularWhenCompact === true && !root.hasExplicitEntryPadding
    readonly property real activeContentMainSize: {
        if (root.hasManualContent)
            return root.vertical ? manualSlot.implicitHeight : manualSlot.implicitWidth;
        if (root.isGroup)
            return root.vertical ? groupFlow.implicitHeight : groupFlow.implicitWidth;
        if (!root.singleItem)
            return 0;
        return root.vertical ? root.singleItem.implicitHeight : root.singleItem.implicitWidth;
    }
    readonly property real capsuleMainSize: {
        if (!root.rawHasContent)
            return 0;
        if (root.isCircular)
            return Math.max(root.capsuleCross, root.activeContentMainSize + 4);
        return Math.max(root.hasManualContent ? root.capsuleCross : 0, root.activeContentMainSize + root.basePadding * 2);
    }
    readonly property real overflowEntrySize: {
        if (!root.rawHasContent)
            return 0;
        if (!root.isGroup && root.singleItem && "naturalPrimarySize" in root.singleItem)
            return (root.singleItem.naturalPrimarySize || 0) + root.basePadding * 2;
        return root.capsuleMainSize;
    }
    readonly property real overflowEntryMin: {
        if (!root.isGroup && root.singleItem && "minimumPrimarySize" in root.singleItem)
            return Math.min(root.singleItem.minimumPrimarySize + root.basePadding * 2, root.overflowEntrySize);
        return root.overflowEntrySize;
    }
    function setOverflowAllotment(size: real): void {
        if (!root.isGroup && root.singleItem && "allottedPrimarySize" in root.singleItem)
            root.singleItem.allottedPrimarySize = size;
    }

    // Corner radii resolution (capsuleRadius: null = full pill cross/2; >= 0 = px).
    readonly property real fullRadius: {
        const ovR = Number(root.overrides.capsuleRadius);
        if (root.overrides.capsuleRadius !== undefined && root.overrides.capsuleRadius !== null && isFinite(ovR) && ovR >= 0)
            return Math.min(root.capsuleCross * 0.5, ovR);
        if (root.styleContext.capsuleRadius !== null && root.styleContext.capsuleRadius >= 0)
            return Math.min(root.capsuleCross * 0.5, root.styleContext.capsuleRadius);
        return root.capsuleCross * 0.5;
    }
    readonly property real midRadius: Math.min(root.fullRadius, M3Tokens.shape.extraSmall)
    readonly property real startRadius: (root.segmentRole === "first" || root.segmentRole === "solo") ? root.fullRadius : root.midRadius
    readonly property real endRadius: (root.segmentRole === "last" || root.segmentRole === "solo") ? root.fullRadius : root.midRadius
    readonly property bool separateCorners: root.isGroup || root.styleContext.capsuleSeparated || root.useTintFill

    readonly property real computedTL: root.separateCorners ? root.fullRadius : root.startRadius
    readonly property real computedBL: root.separateCorners ? root.fullRadius : (root.vertical ? root.endRadius : root.startRadius)
    readonly property real computedTR: root.separateCorners ? root.fullRadius : (root.vertical ? root.startRadius : root.endRadius)
    readonly property real computedBR: root.separateCorners ? root.fullRadius : root.endRadius

    // 4-layer 9-gesture bindings for the single widget (groups resolve per member).
    readonly property var reservedGestures: (root.singleItem && Array.isArray(root.singleItem.reservedGestures)) ? root.singleItem.reservedGestures : []
    readonly property var singleGestureBindings: root.isGroup ? ({}) : BarClickActions.resolveBindings(
        root.widgetName,
        root.barAxes ? root.barAxes.actions : null,
        root.overrides.actions,
        root.reservedGestures
    )

    function dispatchWidgetGesture(entry, item, gesture, anchorItem): bool {
        if (!entry || gesture === "")
            return false;
        const reserved = (item && Array.isArray(item.reservedGestures)) ? item.reservedGestures : [];
        const bindings = BarClickActions.resolveBindings(
            entry.widgetId,
            root.barAxes ? root.barAxes.actions : null,
            entry.overrides ? entry.overrides.actions : null,
            reserved
        );
        const spec = bindings[gesture];
        if (!spec)
            return false;
        return BarClickActions.dispatch(spec, "bar-widget:" + entry.widgetId, {
            screen: root.QsWindow.window?.screen ?? null,
            openWidgetSettings: () => root.editRequested(anchorItem || capsuleBg, entry.uid, false)
        });
    }

    function setWidgetHost(host) {
        if (!root.widgetLoader || !host)
            return;
        root.widgetLoader.parent = host;
    }

    function restoreWidget() {
        if (!root.widgetLoader)
            return;
        root.widgetLoader.parent = contentSlot;
        root.widgetLoader.x = 0;
        root.widgetLoader.y = 0;
    }

    function applyContext(item, entry) {
        if (!item)
            return;
        if (item.widgetEntry !== undefined)
            item.widgetEntry = entry;
        if (item.widgetBar !== undefined)
            item.widgetBar = Qt.binding(() => root.widgetBar);
        if (item.vertical !== undefined)
            item.vertical = Qt.binding(() => root.vertical);
        if (item.forceVerticalColumn !== undefined)
            item.forceVerticalColumn = Qt.binding(() => root.vertical);
        if (item.contentColor !== undefined)
            item.contentColor = Qt.binding(() => root.contentColor);
        if (item.contentColorOverridden !== undefined)
            item.contentColorOverridden = Qt.binding(() => root.contentColorOverridden);
        if (item.iconColor !== undefined)
            item.iconColor = Qt.binding(() => root.iconColor);
        if (item.iconColorOverridden !== undefined)
            item.iconColorOverridden = Qt.binding(() => root.iconColorOverridden);
        if (item.showTooltip !== undefined)
            item.showTooltip = Qt.binding(() => {
                const ov = entry && entry.overrides ? entry.overrides.showTooltip : undefined;
                return typeof ov === "boolean" ? ov : root.effectiveShowTooltip;
            });
        if (item.interactive !== undefined)
            item.interactive = Qt.binding(() => !(entry && entry.overrides && entry.overrides.interactive === false));
    }

    function pointHitsMember(point) {
        if (!root.isGroup || !groupHost.visible)
            return false;
        for (let i = 0; i < groupRepeater.count; i += 1) {
            const slot = groupRepeater.itemAt(i);
            if (!slot || !slot.visible)
                continue;
            const origin = slot.mapToItem(root, 0, 0);
            if (point.position.x >= origin.x && point.position.y >= origin.y && point.position.x <= origin.x + slot.width && point.position.y <= origin.y + slot.height)
                return true;
        }
        return false;
    }

    visible: root.hasContent && !root.overflowHidden
    opacity: visible ? 1 : 0
    Layout.fillWidth: !root.vertical && root.isExpandingSpacer
    Layout.fillHeight: root.vertical && root.isExpandingSpacer
    implicitWidth: !root.hasContent ? 0 : (root.vertical ? root.baseBarCross : root.capsuleMainSize)
    implicitHeight: !root.hasContent ? 0 : (root.vertical ? root.capsuleMainSize : root.baseBarCross)

    HoverHandler {
        id: groupHover
        enabled: root.isInteractive || root.accordionEnabled
    }

    // Unified 9-gesture pointer host for single widgets (and right-click edit for groups).
    TapHandler {
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
        enabled: root.widgetEntry !== null && (root.isGroup || root.isInteractive)
        onTapped: (point, button) => {
            if (root.isGroup) {
                if (button === Qt.RightButton && !root.pointHitsMember(point))
                    root.editRequested(capsuleBg, root.widgetEntry.uid, true);
                return;
            }
            if (button === Qt.RightButton && (point.modifiers & Qt.ControlModifier)) {
                root.editRequested(capsuleBg, root.widgetEntry.uid, false);
                return;
            }
            const g = BarClickActions.gestureForButton(button);
            if (g === "")
                return;
            const handled = root.dispatchWidgetGesture(root.widgetEntry, root.singleItem, g, capsuleBg);
            if (!handled && button === Qt.RightButton)
                root.editRequested(capsuleBg, root.widgetEntry.uid, false);
        }
    }

    WheelHandler {
        property real _accumY: 0
        property real _accumX: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: !root.isGroup && root.widgetEntry !== null && root.isInteractive && (
            root.singleGestureBindings.scroll_up !== undefined
            || root.singleGestureBindings.scroll_down !== undefined
            || root.singleGestureBindings.scroll_left !== undefined
            || root.singleGestureBindings.scroll_right !== undefined
        )
        onWheel: event => {
            const dy = event.angleDelta.y;
            const dx = event.angleDelta.x;
            if (Math.abs(dy) >= Math.abs(dx) && dy !== 0) {
                _accumY += dy;
                if (Math.abs(_accumY) >= 120) {
                    const g = _accumY > 0 ? "scroll_up" : "scroll_down";
                    const spec = root.singleGestureBindings[g];
                    const steps = BarClickActions.scrollRepeatsEveryStep(root.effectiveScrollRepeat, spec)
                        ? Math.max(1, Math.floor(Math.abs(_accumY) / 120))
                        : 1;
                    _accumY = _accumY % 120;
                    for (let i = 0; i < steps; i += 1)
                        root.dispatchWidgetGesture(root.widgetEntry, root.singleItem, g, capsuleBg);
                    event.accepted = true;
                }
            } else if (dx !== 0) {
                _accumX += dx;
                if (Math.abs(_accumX) >= 120) {
                    const g = _accumX > 0 ? "scroll_left" : "scroll_right";
                    const spec = root.singleGestureBindings[g];
                    const steps = BarClickActions.scrollRepeatsEveryStep(root.effectiveScrollRepeat, spec)
                        ? Math.max(1, Math.floor(Math.abs(_accumX) / 120))
                        : 1;
                    _accumX = _accumX % 120;
                    for (let i = 0; i < steps; i += 1)
                        root.dispatchWidgetGesture(root.widgetEntry, root.singleItem, g, capsuleBg);
                    event.accepted = true;
                }
            }
        }
    }

    Rectangle {
        id: capsuleBg

        x: root.vertical ? Math.round((root.width - width) / 2) : 0
        y: root.vertical ? 0 : Math.round((root.height - height) / 2)
        width: root.vertical ? root.capsuleCross : Math.max(0, root.width)
        height: root.vertical ? Math.max(0, root.height) : root.capsuleCross
        color: root.effectiveFillColor
        border.width: root.resolvedBorderWidth
        border.color: root.resolvedBorderColor
        radius: root.separateCorners ? root.computedTL : 0
        topLeftRadius: root.computedTL
        bottomLeftRadius: root.computedBL
        topRightRadius: root.computedTR
        bottomRightRadius: root.computedBR
        clip: root.showsBackground

        // Unified M3 StateLayer (inherits all 4 per-corner radii from capsuleBg).
        M3.StateLayer {
            anchors.fill: parent
            enabled: root.showsBackground && root.isInteractive && root.widgetName !== "workspaces" && !root.isGroup && (root.barAxes ? root.barAxes.hoverHighlight !== false : true)
            hovered: groupHover.hovered
            color: root.contentColor
        }

        Item {
            id: contentSlot

            x: root.vertical ? 0 : Math.round((parent.width - width) / 2)
            y: root.vertical ? Math.round((parent.height - height) / 2) : 0
            width: root.vertical ? parent.width : Math.min(parent.width, Math.max(0, root.activeContentMainSize))
            height: root.vertical ? Math.min(parent.height, Math.max(0, root.activeContentMainSize)) : parent.height

            Item {
                id: manualSlot
                anchors.centerIn: parent
                visible: root.hasManualContent
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }

            Loader {
                id: singleLoader
                anchors.centerIn: parent
                active: root.widgetRevision >= 0 && !root.hasManualContent && !root.isGroup && root.widgetName !== "" && root.widgetSource(root.widgetName) !== ""
                source: active ? root.widgetSource(root.widgetName) : ""
                onLoaded: root.applyContext(item, root.widgetEntry)
                onStatusChanged: root.syncLoaderFailure(singleLoader, root.widgetName, singleLoader.source)
            }

            Item {
                id: groupHost
                visible: root.isGroup
                width: groupFlow.implicitWidth
                height: groupFlow.implicitHeight
                implicitWidth: groupFlow.implicitWidth
                implicitHeight: groupFlow.implicitHeight
                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - height) / 2)

                GridLayout {
                    id: groupFlow
                    columns: root.vertical ? 1 : root.enabledGroupMembers.length
                    rows: root.vertical ? root.enabledGroupMembers.length : 1
                    flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                    columnSpacing: root.memberSpacing
                    rowSpacing: root.memberSpacing

                    Repeater {
                        id: groupRepeater
                        model: root.enabledGroupMembers
                        onItemAdded: root._groupLayoutRevision += 1
                        onItemRemoved: root._groupLayoutRevision += 1

                        delegate: Item {
                            id: memberSlot
                            required property var modelData
                            required property int index

                            readonly property bool accordionShown: !root.accordionEnabled || root.accordionExpanded || index === root.anchorMemberIndex
                            readonly property var memberItem: memberLoader.item
                            readonly property bool memberInteractive: !(memberSlot.modelData && memberSlot.modelData.overrides && memberSlot.modelData.overrides.interactive === false)
                            readonly property bool memberHasContent: {
                                if (!memberItem)
                                    return false;
                                if (memberItem.hasContent !== undefined)
                                    return memberItem.hasContent === true;
                                if (memberItem.barWidgetVisible !== undefined)
                                    return memberItem.barWidgetVisible === true;
                                return true;
                            }
                            readonly property bool slotShown: accordionShown && memberHasContent
                            // Optical slice radius (Noctalia bar.cpp:432 + M3Tokens.innerRadius)
                            readonly property real sliceRadius: Math.max(0, M3Tokens.innerRadius(root.fullRadius, root.memberInset))
                            readonly property real memberHoverPad: root.memberSpacing >= 6 ? 0 : Math.max(0, 6 - root.memberSpacing)
                            readonly property real targetW: slotShown ? (root.vertical ? Math.max(16, root.capsuleCross - root.memberInset * 2) : Math.max(0, (memberItem ? memberItem.implicitWidth : 0) + memberSlot.memberHoverPad)) : 0
                            readonly property real targetH: slotShown ? (root.vertical ? Math.max(0, (memberItem ? memberItem.implicitHeight : 0) + memberSlot.memberHoverPad) : Math.max(16, root.capsuleCross - root.memberInset * 2)) : 0

                            visible: slotShown || (root.accordionEnabled && width > 0.5 && height > 0.5)
                            Layout.alignment: Qt.AlignCenter
                            Layout.preferredWidth: targetW
                            Layout.preferredHeight: targetH
                            implicitWidth: targetW
                            implicitHeight: targetH
                            clip: true

                            Behavior on Layout.preferredWidth {
                                enabled: root.accordionEnabled && !root.vertical
                                NumberAnimation {
                                    duration: root.accordionDurationMs
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on Layout.preferredHeight {
                                enabled: root.accordionEnabled && root.vertical
                                NumberAnimation {
                                    duration: root.accordionDurationMs
                                    easing.type: Easing.OutCubic
                                }
                            }

                            HoverHandler {
                                id: memberHover
                                enabled: memberSlot.memberInteractive && memberSlot.slotShown
                            }

                            TapHandler {
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
                                enabled: memberSlot.memberInteractive && memberSlot.slotShown
                                onTapped: (point, button) => {
                                    if (button === Qt.RightButton && (point.modifiers & Qt.ControlModifier)) {
                                        root.editRequested(capsuleBg, memberSlot.modelData.uid, false);
                                        return;
                                    }
                                    const g = BarClickActions.gestureForButton(button);
                                    if (g === "")
                                        return;
                                    const handled = root.dispatchWidgetGesture(memberSlot.modelData, memberSlot.memberItem, g, capsuleBg);
                                    if (!handled && button === Qt.RightButton)
                                        root.editRequested(capsuleBg, memberSlot.modelData.uid, false);
                                }
                            }

                            WheelHandler {
                                property real _accumY: 0
                                property real _accumX: 0
                                readonly property string memberScrollRepeat: String((memberSlot.modelData && memberSlot.modelData.overrides && memberSlot.modelData.overrides.scrollRepeat) || "auto")
                                readonly property var memberReservedGestures: (memberSlot.memberItem && Array.isArray(memberSlot.memberItem.reservedGestures)) ? memberSlot.memberItem.reservedGestures : []
                                readonly property var memberGestureBindings: memberSlot.modelData ? BarClickActions.resolveBindings(
                                    memberSlot.modelData.widgetId,
                                    root.barAxes ? root.barAxes.actions : null,
                                    memberSlot.modelData.overrides ? memberSlot.modelData.overrides.actions : null,
                                    memberReservedGestures
                                ) : ({})
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                enabled: memberSlot.memberInteractive && memberSlot.slotShown && (
                                    memberGestureBindings.scroll_up !== undefined
                                    || memberGestureBindings.scroll_down !== undefined
                                    || memberGestureBindings.scroll_left !== undefined
                                    || memberGestureBindings.scroll_right !== undefined
                                )
                                onWheel: event => {
                                    const dy = event.angleDelta.y;
                                    const dx = event.angleDelta.x;
                                    if (Math.abs(dy) >= Math.abs(dx) && dy !== 0) {
                                        _accumY += dy;
                                        if (Math.abs(_accumY) >= 120) {
                                            const g = _accumY > 0 ? "scroll_up" : "scroll_down";
                                            const spec = memberGestureBindings[g];
                                            const steps = BarClickActions.scrollRepeatsEveryStep(memberScrollRepeat, spec)
                                                ? Math.max(1, Math.floor(Math.abs(_accumY) / 120))
                                                : 1;
                                            _accumY = _accumY % 120;
                                            let handled = false;
                                            for (let i = 0; i < steps; i += 1) {
                                                if (root.dispatchWidgetGesture(memberSlot.modelData, memberSlot.memberItem, g, capsuleBg))
                                                    handled = true;
                                            }
                                            if (handled)
                                                event.accepted = true;
                                        }
                                    } else if (dx !== 0) {
                                        _accumX += dx;
                                        if (Math.abs(_accumX) >= 120) {
                                            const g = _accumX > 0 ? "scroll_left" : "scroll_right";
                                            const spec = memberGestureBindings[g];
                                            const steps = BarClickActions.scrollRepeatsEveryStep(memberScrollRepeat, spec)
                                                ? Math.max(1, Math.floor(Math.abs(_accumX) / 120))
                                                : 1;
                                            _accumX = _accumX % 120;
                                            let handled = false;
                                            for (let i = 0; i < steps; i += 1) {
                                                if (root.dispatchWidgetGesture(memberSlot.modelData, memberSlot.memberItem, g, capsuleBg))
                                                    handled = true;
                                            }
                                            if (handled)
                                                event.accepted = true;
                                        }
                                    }
                                }
                            }

                            // Per-member optical-roundness hover slice (zero dead pixels).
                            M3.StateLayer {
                                anchors.fill: parent
                                enabled: memberSlot.memberInteractive && (root.barAxes ? root.barAxes.hoverHighlight !== false : true)
                                hovered: memberHover.hovered
                                color: root.contentColor
                                radius: memberSlot.sliceRadius
                            }

                            Loader {
                                id: memberLoader
                                anchors.centerIn: parent
                                active: root.widgetRevision >= 0 && memberSlot.modelData && root.widgetSource(memberSlot.modelData.widgetId) !== ""
                                source: active ? root.widgetSource(memberSlot.modelData.widgetId) : ""
                                onLoaded: root.applyContext(item, memberSlot.modelData)
                                onStatusChanged: root.syncLoaderFailure(memberLoader, memberSlot.modelData ? memberSlot.modelData.widgetId : "", memberLoader.source)
                            }
                        }
                    }
                }
            }
        }
    }
}
