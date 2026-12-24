pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.ui
import "../../../services/BarDefaults.js" as BarDefaults
import "../common/BarWidgetFiles.js" as BarWidgetFiles
import "../common/BarStyle.js" as BarStyle

// Unified capsule container host for every bar lane item:
// - Single atomic widget (including 1:1 circular icon buttons)
// - First-class reversible capsuleGroup (multi-member shared capsule + accordion)
// - Inline host children (e.g. LaneOverflowHost expander icon)
// Owns outer capsuleCross geometry, background fill, outline, radius fusion
// (SegmentRoles), M3 StateLayer hover highlight, overflow host relocation, and
// right-click live editing. Never nests inside another widget capsule.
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

    property var barAxes: PersonalizationConfig.barAxes
    property var widgetBar: null
    property string widgetName: ""
    property var widgetEntry: null
    property string segmentRole: "solo"
    property bool vertical: false
    property real barThickness: root.barAxes ? PersonalizationConfig.resolvedBarHeight(root.barAxes) : 36
    property real verticalBarWidth: root.barAxes ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : 36
    property bool paintBackground: true
    property bool paintMaterialPill: false
    property color bgColor: Appearance.colors.colLayer1
    property bool inOverflow: false
    property bool overflowHidden: false

    default property alias content: manualSlot.data

    signal editRequested(Item anchorItem, string uid, bool isGroup)

    readonly property var styleContext: BarStyle.resolve(root.barAxes)
    readonly property var overrides: root.widgetEntry && root.widgetEntry.overrides ? root.widgetEntry.overrides : ({})
    readonly property bool isGroup: root.widgetName === "capsuleGroup"
    readonly property bool hasManualContent: manualSlot.children.length > 0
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

    // Group accordion state (Noctalia accordion parity).
    readonly property bool accordionEnabled: root.isGroup && root.overrides.accordion === true && root.enabledGroupMembers.length > 1
    readonly property string accordionDirection: String(root.overrides.accordionDirection || "end")
    readonly property int anchorMemberIndex: root.accordionDirection === "start" ? 0 : Math.max(0, root.enabledGroupMembers.length - 1)
    readonly property bool accordionExpanded: !root.accordionEnabled || groupHover.hovered

    function resolveTokenColor(raw, fallback) {
        const key = String(raw || "");
        if (!key || key === "default")
            return fallback;
        if (key === "transparent")
            return "transparent";
        if (BarDefaults.isCustomColor(key))
            return key;
        switch (key) {
        case "surface":
            return Appearance.m3colors.m3surface;
        case "onSurface":
            return Appearance.m3colors.m3onSurface;
        case "onSurfaceVariant":
            return Appearance.m3colors.m3onSurfaceVariant;
        case "primary":
            return Appearance.m3colors.m3primary;
        case "onPrimary":
            return Appearance.m3colors.m3onPrimary;
        case "primaryContainer":
            return Appearance.m3colors.m3primaryContainer;
        case "onPrimaryContainer":
            return Appearance.m3colors.m3onPrimaryContainer;
        case "secondary":
            return Appearance.m3colors.m3secondary;
        case "onSecondary":
            return Appearance.m3colors.m3onSecondary;
        case "secondaryContainer":
            return Appearance.m3colors.m3secondaryContainer;
        case "onSecondaryContainer":
            return Appearance.m3colors.m3onSecondaryContainer;
        case "tertiary":
            return Appearance.m3colors.m3tertiary;
        case "onTertiary":
            return Appearance.m3colors.m3onTertiary;
        case "tertiaryContainer":
            return Appearance.m3colors.m3tertiaryContainer;
        case "onTertiaryContainer":
            return Appearance.m3colors.m3onTertiaryContainer;
        case "surfaceContainerLowest":
            return Appearance.m3colors.m3surfaceContainerLowest;
        case "surfaceContainerLow":
            return Appearance.m3colors.m3surfaceContainerLow;
        case "surfaceContainer":
            return Appearance.m3colors.m3surfaceContainer;
        case "surfaceContainerHigh":
            return Appearance.m3colors.m3surfaceContainerHigh;
        case "surfaceContainerHighest":
            return Appearance.m3colors.m3surfaceContainerHighest;
        case "layer0":
            return Appearance.colors.colLayer0;
        case "layer1":
            return Appearance.colors.colLayer1;
        case "layer2":
            return Appearance.colors.colLayer2;
        case "error":
            return Appearance.m3colors.m3error;
        case "errorContainer":
            return Appearance.m3colors.m3errorContainer;
        case "outline":
            return Appearance.m3colors.m3outline;
        case "outlineVariant":
            return Appearance.m3colors.m3outlineVariant;
        default:
            return fallback;
        }
    }

    function resolveColorOverridden(raw) {
        const key = String(raw || "");
        return key !== "" && key !== "default";
    }

    // Geometry: single source of truth for capsule thickness & padding.
    readonly property real verticalInset: (typeof root.overrides.verticalInset === "number" && root.overrides.verticalInset >= 0) ? root.overrides.verticalInset : (root.barAxes ? root.barAxes.capsuleVerticalInset : 4)
    readonly property real baseBarCross: root.vertical ? root.verticalBarWidth : root.barThickness
    readonly property real capsuleCross: Math.max(18, root.baseBarCross - root.verticalInset * 2)
    readonly property real basePadding: {
        if (typeof root.overrides.padding === "number" && root.overrides.padding >= 0)
            return root.overrides.padding;
        const resolved = PersonalizationConfig.resolvedBarWidgetPadding(root.paintMaterialPill, root.barAxes);
        if (root.isGroup && root.paintMaterialPill && !root.hasExplicitBarPadding)
            return Math.max(resolved, 8);
        return resolved;
    }
    readonly property real padding: root.basePadding
    readonly property alias bgItem: capsuleBg
    readonly property real memberSpacing: {
        if (typeof root.overrides.widgetSpacing === "number" && root.overrides.widgetSpacing >= 0)
            return root.overrides.widgetSpacing;
        return Math.max(4, PersonalizationConfig.resolvedBarSpacing(root.vertical, root.barAxes));
    }

    // Fill, outline, radius, opacity, foreground ink.
    readonly property bool explicitColorOverride: root.resolveColorOverridden(root.overrides.color)
    readonly property bool explicitTransparentOverride: String(root.overrides.color || "") === "transparent"
    readonly property bool wantsDefaultBackground: root.paintBackground && !root.styleContext.capsuleFlat && !root.styleContext.capsuleTransparent
    readonly property bool showsBackground: root.paintBackground && !root.explicitTransparentOverride && (root.explicitColorOverride || root.wantsDefaultBackground)
    readonly property color resolvedDefaultFill: root.paintMaterialPill ? root.bgColor : root.resolveTokenColor(root.styleContext.groupColor, Appearance.colors.colLayer1)
    readonly property color resolvedFillColor: !root.showsBackground ? "transparent" : (root.explicitColorOverride ? root.resolveTokenColor(root.overrides.color, root.resolvedDefaultFill) : root.resolvedDefaultFill)
    readonly property real resolvedBgOpacity: (typeof root.overrides.opacity === "number" && root.overrides.opacity >= 0) ? root.overrides.opacity : (root.barAxes ? root.barAxes.widgetTransparency : 1.0)
    readonly property color effectiveFillColor: root.showsBackground ? ColorUtils.transparentize(root.resolvedFillColor, 1 - Math.max(0, Math.min(1, root.resolvedBgOpacity))) : "transparent"

    readonly property int resolvedBorderWidth: (typeof root.overrides.borderWidth === "number" && root.overrides.borderWidth >= 0) ? Math.round(root.overrides.borderWidth) : (root.showsBackground ? PersonalizationConfig.barWidgetOutlineWidth(root.styleContext.capsuleOutlineBaseline, root.barAxes) : 0)
    readonly property color resolvedBorderColor: root.resolveColorOverridden(root.overrides.borderColor) ? root.resolveTokenColor(root.overrides.borderColor, Appearance.m3colors.m3outlineVariant) : PersonalizationConfig.barWidgetOutlineColor(Appearance.colors.colLayer0Border, root.barAxes)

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

    readonly property var autoFillOnColor: root.explicitColorOverride ? root.resolveOnTokenColor(root.overrides.color) : null
    readonly property bool hasContentOverride: root.resolveColorOverridden(root.overrides.textColor) || root.resolveColorOverridden(root.barAxes ? root.barAxes.widgetTextColor : "") || root.autoFillOnColor !== null
    readonly property bool contentColorOverridden: root.hasContentOverride
    readonly property string pluginPalette: BarWidgetRegistry.isPluginWidget(root.widgetName) ? String(BarWidgetRegistry.palette(root.widgetName) || "default") : ""
    readonly property color tintDefaultInk: root.isGroup ? M3Palette.pillInk(root.groupTintBucket()) : (root.pluginPalette !== "" ? M3Palette.containerInk(root.pluginPalette) : M3Palette.pillInk(root.widgetName))
    readonly property color defaultInk: root.paintMaterialPill ? root.tintDefaultInk : ColorUtils.ensureReadable(Appearance.colors.colOnLayer1, root.showsBackground ? root.resolvedFillColor : Appearance.colors.colLayer0, 4.5)
    readonly property color contentColor: {
        if (root.resolveColorOverridden(root.overrides.textColor))
            return root.resolveTokenColor(root.overrides.textColor, root.defaultInk);
        const barInk = root.barAxes ? String(root.barAxes.widgetTextColor || "") : "";
        if (root.resolveColorOverridden(barInk))
            return root.resolveTokenColor(barInk, root.defaultInk);
        if (root.autoFillOnColor !== null)
            return root.autoFillOnColor;
        return root.defaultInk;
    }
    readonly property bool iconColorOverridden: root.resolveColorOverridden(root.overrides.iconColor) || root.contentColorOverridden
    readonly property color iconColor: root.resolveColorOverridden(root.overrides.iconColor) ? root.resolveTokenColor(root.overrides.iconColor, root.contentColor) : root.contentColor

    function groupTintBucket() {
        for (let i = 0; i < root.enabledGroupMembers.length; i += 1) {
            const id = root.enabledGroupMembers[i].widgetId;
            if (id === "cpuUsage" || id === "memoryUsage" || id === "cpuTemp" || id === "diskUsage" || id === "swapUsage")
                return "monitor";
            if (id === "volume" || id === "microphone" || id === "network" || id === "bluetooth" || id === "keyboardLayout" || id === "notificationHistory")
                return "indicators";
        }
        return "default";
    }

    // Content & loader plumbing (consumed by LaneOverflowHost, OverflowLayout & probe-bar).
    readonly property Item singleItem: !root.isGroup ? singleLoader.item : null
    readonly property Item loadedWidget: root.singleItem
    readonly property Item widgetLoader: root.isGroup ? groupHost : singleLoader
    readonly property var overflowWidget: root.isGroup ? groupHost : root.singleItem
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

    readonly property bool hasExplicitBarPadding: !!(root.barAxes && typeof root.barAxes.widgetPadding === "number" && root.barAxes.widgetPadding >= 0)
    readonly property bool hasExplicitEntryPadding: typeof root.overrides.padding === "number" && root.overrides.padding >= 0
    readonly property bool isCircular: !root.isGroup && !root.hasManualContent && root.singleItem !== null && root.singleItem.circularWhenCompact === true && !root.hasExplicitEntryPadding && !root.hasExplicitBarPadding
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

    // Corner radii resolution.
    readonly property real panelRadius: Appearance.rounding.unsharpenmore + 4
    readonly property real fullRadius: BarDefaults.capsuleFullRadius(root.styleContext, root.capsuleCross, root.panelRadius, root.barAxes ? root.barAxes.widgetRadius : -1)
    readonly property real midRadius: BarDefaults.capsuleMidRadius(root.styleContext, Appearance.rounding.unsharpenmore, root.panelRadius, root.barAxes ? root.barAxes.widgetRadius : -1)
    readonly property real overrideRadius: (typeof root.overrides.radius === "number" && root.overrides.radius >= 0) ? root.overrides.radius : -1
    readonly property real startRadius: (root.segmentRole === "first" || root.segmentRole === "solo") ? root.fullRadius : root.midRadius
    readonly property real endRadius: (root.segmentRole === "last" || root.segmentRole === "solo") ? root.fullRadius : root.midRadius
    readonly property bool separateCorners: root.isGroup || root.styleContext.capsuleSeparated || (root.styleContext.tint && root.paintMaterialPill)

    readonly property real computedTL: root.overrideRadius >= 0 ? root.overrideRadius : (root.separateCorners ? root.fullRadius : root.startRadius)
    readonly property real computedBL: root.overrideRadius >= 0 ? root.overrideRadius : (root.separateCorners ? root.fullRadius : (root.vertical ? root.endRadius : root.startRadius))
    readonly property real computedTR: root.overrideRadius >= 0 ? root.overrideRadius : (root.separateCorners ? root.fullRadius : (root.vertical ? root.startRadius : root.endRadius))
    readonly property real computedBR: root.overrideRadius >= 0 ? root.overrideRadius : (root.separateCorners ? root.fullRadius : root.endRadius)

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
    }

    function widgetConsumesRightClick(entry, item) {
        const action = BarClickActions.option(entry ? entry.widgetId : "", entry, "rightClickAction");
        if (action && action !== "none")
            return true;
        if (item && item.consumesRightClick === true)
            return true;
        return false;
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
    implicitWidth: !root.hasContent ? 0 : (root.vertical ? root.baseBarCross : root.capsuleMainSize)
    implicitHeight: !root.hasContent ? 0 : (root.vertical ? root.capsuleMainSize : root.baseBarCross)

    HoverHandler {
        id: groupHover
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        enabled: root.widgetEntry !== null
        onTapped: (point, _button) => {
            if (root.isGroup) {
                if (!root.pointHitsMember(point))
                    root.editRequested(capsuleBg, root.widgetEntry.uid, true);
                return;
            }
            if (!root.widgetConsumesRightClick(root.widgetEntry, root.singleItem) || (point.modifiers & Qt.ControlModifier))
                root.editRequested(capsuleBg, root.widgetEntry.uid, false);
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
        clip: root.paintBackground

        // Unified single-capsule StateLayer hover/press highlight (never double-nested).
        StateLayer {
            anchors.fill: parent
            enabled: root.paintBackground && !root.explicitTransparentOverride && root.widgetName !== "workspaces" && !root.isGroup && (root.barAxes ? root.barAxes.hoverHighlight !== false : true)
            hovered: groupHover.hovered
            color: root.contentColor
            layerRadius: root.computedTL
            topLeftRadius: root.computedTL
            topRightRadius: root.computedTR
            bottomLeftRadius: root.computedBL
            bottomRightRadius: root.computedBR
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
                            readonly property real itemMain: memberHasContent && memberItem ? (root.vertical ? memberItem.implicitHeight : memberItem.implicitWidth) : 0
                            readonly property real memberHoverPad: root.memberSpacing >= 6 ? 0 : Math.max(0, 6 - root.memberSpacing)
                            readonly property real slotPrefWidth: slotShown ? (root.vertical ? Math.max(16, root.capsuleCross - 4) : Math.max(0, (memberItem ? memberItem.implicitWidth : 0) + memberSlot.memberHoverPad)) : 0
                            readonly property real slotPrefHeight: slotShown ? (root.vertical ? Math.max(0, (memberItem ? memberItem.implicitHeight : 0) + memberSlot.memberHoverPad) : Math.max(16, root.capsuleCross - 4)) : 0

                            visible: slotShown
                            Layout.alignment: Qt.AlignCenter
                            Layout.preferredWidth: slotPrefWidth
                            Layout.preferredHeight: slotPrefHeight
                            implicitWidth: slotPrefWidth
                            implicitHeight: slotPrefHeight
                            clip: true

                            HoverHandler {
                                id: memberHover
                            }

                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: (point, _button) => {
                                    if (!root.widgetConsumesRightClick(memberSlot.modelData, memberSlot.memberItem) || (point.modifiers & Qt.ControlModifier))
                                        root.editRequested(capsuleBg, memberSlot.modelData.uid, false);
                                }
                            }

                            StateLayer {
                                anchors.centerIn: parent
                                width: root.vertical ? Math.min(parent.width, parent.height) : parent.width
                                height: root.vertical ? parent.height : Math.min(parent.width, parent.height)
                                enabled: root.barAxes ? root.barAxes.hoverHighlight !== false : true
                                hovered: memberHover.hovered
                                color: root.contentColor
                                layerRadius: Math.min(width, height) / 2
                            }

                            Loader {
                                id: memberLoader
                                anchors.centerIn: parent
                                active: root.widgetRevision >= 0 && memberSlot.modelData && root.widgetSource(memberSlot.modelData.widgetId) !== ""
                                source: active ? root.widgetSource(memberSlot.modelData.widgetId) : ""
                                onLoaded: root.applyContext(item, memberSlot.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
