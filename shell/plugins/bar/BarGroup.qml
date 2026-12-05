// Fork & Trim: end4-pC modules/ii/bar/BarGroup.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri:
//   - widgetStyles persistence lives in PersonalizationConfig (the bridge's
//     options object is read-only), so setStyle/resetStyle call its setters.
//   - followFrameColor / frameColor paths dropped (no UI, constant false).
//   - spectrumClip* / backgroundVisible / empty helpers dropped with the bar
//     background spectrum.
//
// D4c: the style overrides ride the lane entry (uid addressed — duplicate
// widgets style independently), and the fusion radii come from the lane's
// SegmentRoles run (hidden end widgets no longer strand the "last" radius
// on an invisible group). The capsule padding resolves through
// BarDefaults (sentinel -1 = per-style baseline).

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import "../../services/BarDefaults.js" as BarDefaults
import "BarStyle.js" as BarStyle

Item {
    id: root
    property bool vertical: false
    // D4e per-bar axes: the lane hosts inject their entry's axes (multi-bar);
    // the default keeps direct mounts on the settings-facing entry.
    property var barAxes: PersonalizationConfig.activeBarConfig().axes
    // SegmentRoles run role for this group: solo | first | middle | last.
    // The lane host (BarContent) resolves the run over
    // the whole lane, so a hidden neighbour re-shapes this group's corners
    // instead of leaving the fusion wrong.
    property string segmentRole: "solo"
    // D4d overflow: the entry moved into the lane's overflow popout. The
    // group collapses exactly like a self-hidden widget (run participation
    // drops out, so neighbours re-fuse) while its widget Loader stays
    // alive — the instance is relocated (lane group <-> overflow popup),
    // never destroyed.
    property bool inOverflow: false
    readonly property var styleContext: BarStyle.resolve(root.barAxes)
    readonly property bool isMaterial: root.styleContext.tint
    property bool paintMaterialPill: false
    property bool paintBackground: true
    property color bgColor: Appearance.colors.colPrimaryContainer
    property string widgetName: ""
    // D4a injection protocol: the lane entry flows through the group into
    // the loaded widget (the Loader's onLoaded pushes it). The group keys
    // its own style overrides off the entry too (D4c — uid addressed).
    property var widgetEntry: null

    readonly property string widgetStyleMode: root.styleContext.widgetStyle
    readonly property bool isFlat: root.styleContext.capsuleFlat
    // Per-instance style overrides are always editable even when Material tint
    // is active; tint only supplies the default palette when unoverridden.
    readonly property bool styleEditable: root.widgetName !== ""
    property var stylePreview: ({})
    readonly property var style: {
        const entry = root.widgetEntry && root.widgetEntry.overrides ? root.widgetEntry.overrides : {};
        return Object.assign({}, entry, root.stylePreview);
    }

    function previewStyle(key, value) {
        root.stylePreview = Object.assign({}, root.stylePreview, {
            [key]: value
        });
    }

    function commitPreview() {
        const preview = root.stylePreview;
        root.stylePreview = ({});
        for (const key in preview)
            root.setStyle(key, preview[key]);
    }

    readonly property bool rightClickFree: !["updatesCount", "weatherBar", "bluetooth", "workspaces", "sysTray", "media", "docktoPanel"].includes(root.widgetName)

    readonly property Item loadedWidget: gridLayout.children[0]?.item ?? null
    // Qt Quick Layouts can leave GridLayout.implicitWidth stale (child Loader
    // activates after a startup cornerStyle flip, or a widget's implicit size
    // changes while the group was hidden); the single widget host is
    // authoritative, so never collapse below its implicit width.
    readonly property real contentWidth: Math.max(gridLayout.implicitWidth, root.loadedWidget ? root.loadedWidget.implicitWidth : 0)
    readonly property var barTextColorOverride: PersonalizationConfig.resolvedBarWidgetTextColor(root.barAxes)
    readonly property var explicitTextColor: root.resolveColorName(root.style.textColor)
    readonly property var explicitIconColor: root.resolveColorName(root.style.iconColor)
    readonly property bool hasContentOverride: (root.explicitTextColor !== undefined && root.explicitTextColor !== "transparent") || (root.style.color !== undefined && root.style.color !== "transparent" && root.style.color !== "") || root.barTextColorOverride !== undefined
    readonly property bool hasIconOverride: root.explicitIconColor !== undefined && root.explicitIconColor !== "transparent"
    readonly property color contentColor: {
        if (root.explicitTextColor !== undefined && root.explicitTextColor !== "transparent")
            return root.explicitTextColor;
        const name = root.style.color ?? "";
        if (name !== "" && name !== "transparent") {
            const special = {
                surfaceContainer: "onSurface",
                onError: "error",
                onLayer0: "layer0"
            };
            const onName = special[name] ?? `on${name.charAt(0).toUpperCase()}${name.slice(1)}`;
            return root.resolveColorName(onName) ?? Appearance.colors.colOnLayer1;
        }
        return root.barTextColorOverride ?? Appearance.colors.colOnLayer1;
    }

    onWidgetEntryChanged: {
        if (root.loadedWidget && "widgetEntry" in root.loadedWidget)
            root.loadedWidget.widgetEntry = root.widgetEntry;
    }

    Binding {
        target: root.loadedWidget && "contentColor" in root.loadedWidget ? root.loadedWidget : null
        property: "contentColor"
        value: root.contentColor
        when: root.hasContentOverride
    }

    Binding {
        target: root.loadedWidget && "contentColorOverridden" in root.loadedWidget ? root.loadedWidget : null
        property: "contentColorOverridden"
        value: true
        when: root.hasContentOverride
    }

    Binding {
        target: root.loadedWidget && "iconColorOverridden" in root.loadedWidget && "iconColor" in root.loadedWidget ? root.loadedWidget : null
        property: "iconColor"
        value: root.explicitIconColor ?? root.contentColor
        when: root.hasIconOverride
    }

    Binding {
        target: root.loadedWidget && "iconColorOverridden" in root.loadedWidget ? root.loadedWidget : null
        property: "iconColorOverridden"
        value: true
        when: root.hasIconOverride
    }

    Connections {
        target: root.loadedWidget
        ignoreUnknownSignals: true
        function onStyleEditorRequested() {
            root.toggleStyleEditor();
        }
    }

    function toggleStyleEditor() {
        if (!root.styleEditable)
            return;
        if (stylePopupLoader.item)
            stylePopupLoader.item.close();
        else
            stylePopupLoader.active = true;
    }

    function resolveColorName(name) {
        if (name === undefined)
            return undefined;
        if (name === "transparent")
            return "transparent";
        if (BarDefaults.isCustomColor(String(name)))
            return String(name);
        return Appearance.colors[`col${name.charAt(0).toUpperCase()}${name.slice(1)}`] ?? undefined;
    }

    function setStyle(key, value) {
        PersonalizationConfig.setBarEntryStyle(root.widgetEntry ? root.widgetEntry.uid : "", key, value);
    }

    function resetStyle() {
        PersonalizationConfig.resetBarEntryStyle(root.widgetEntry ? root.widgetEntry.uid : "");
    }

    readonly property color resolvedGroupColor: {
        const name = root.barAxes.groupColor;
        if (name === "transparent")
            return "transparent";
        if (BarDefaults.isCustomColor(String(name)))
            return String(name);
        const key = `col${name.charAt(0).toUpperCase()}${name.slice(1)}`;
        return Appearance.colors[key] ?? Appearance.colors.colLayer1;
    }

    readonly property real currentRadius: background.topLeftRadius
    readonly property real currentBorderWidth: background.border.width

    // Per-instance padding override (style popup) beats the bar-level
    // widgetPadding axis; -1 on the axis falls back to the per-style
    // baseline (5, or 0 for unpilled material groups).
    property real padding: root.style.padding ?? PersonalizationConfig.resolvedBarWidgetPadding(root.paintMaterialPill, root.barAxes)

    readonly property bool isSegmented: root.styleContext.capsuleSegmented
    readonly property bool isPanel: root.styleContext.isSquare
    // D4c/D4f widget-layer axes: capsuleRadius (pill/rounded/px) +
    // widgetTransparency + widgetOutline*.
    readonly property real panelRadius: Appearance.rounding.unsharpenmore + 4

    readonly property real fullRadius: BarDefaults.capsuleFullRadius(root.styleContext, height, root.panelRadius, root.barAxes.widgetRadius)
    readonly property real midRadius: BarDefaults.capsuleMidRadius(root.styleContext, Appearance.rounding.unsharpenmore, root.panelRadius, root.barAxes.widgetRadius)

    // SegmentRoles run radii: solo keeps the full pill, first/last round
    // only their outer corners, middle groups take the mid radius. The
    // per-instance style.radius override (right-click popup) still wins
    // over all four corners.
    property real startRadius: root.segmentRole === "first" || root.segmentRole === "solo" ? root.fullRadius : root.midRadius
    property real endRadius: root.segmentRole === "last" || root.segmentRole === "solo" ? root.fullRadius : root.midRadius

    // A widget may hide itself at runtime (Media with no track). The grouping
    // chrome (padding + capsule) is BarGroup's own, so the group has to
    // collapse with the widget instead of leaving a 10px empty capsule.
    // Item.visible reports *effective* visibility, so reading it would deadlock:
    // a group that hid once masks its child and could never observe the widget
    // asking to come back. Widgets that hide themselves expose
    // `barWidgetVisible`; anything else counts as shown. A widget that is not
    // loaded yet also counts as content so the bar does not flicker while the
    // Loader instantiates. D4d: an overflowed group reports no content even
    // though its Loader may sit emptied in the lane (the widget is parked in
    // the overflow popup) — "not loaded" must not resurrect it.
    // qmllint disable missing-property
    readonly property bool hasContent: root.inOverflow ? false : (root.loadedWidget === null || !("barWidgetVisible" in root.loadedWidget) || root.loadedWidget.barWidgetVisible)
    // qmllint enable missing-property
    visible: root.hasContent

    // D4d measurement protocol (dux SectionEntry lineage): what the resolver
    // needs is the size the LANE would consume, read off the widget itself —
    // the group's own implicitWidth collapses to 0 while overflowed, so it
    // cannot feed the resolver (hysteresis still measures parked widgets).
    // Flexible widgets expose naturalPrimarySize/minimumPrimarySize (Media);
    // everything else measures at its current implicit size.
    readonly property var overflowWidget: root.widgetLoader ? root.widgetLoader.item : null
    readonly property real overflowEntrySize: {
        const widget = root.overflowWidget;
        if (!widget)
            return 0;
        if ("barWidgetVisible" in widget && !widget.barWidgetVisible)
            return 0;
        const natural = "naturalPrimarySize" in widget ? widget.naturalPrimarySize : (root.vertical ? widget.implicitHeight : widget.implicitWidth);
        return (natural || 0) + root.padding * 2;
    }
    readonly property real overflowEntryMin: {
        const widget = root.overflowWidget;
        if (!widget || !("minimumPrimarySize" in widget))
            return root.overflowEntrySize;
        return Math.min(widget.minimumPrimarySize + root.padding * 2, root.overflowEntrySize);
    }

    // The widget Loader (gridLayout.children[0]) relocates between its lane
    // group and the overflow popup while the entry is overflowed. A bound
    // lookup over `children` dies mid-relocation (the binding re-evaluates
    // to null the moment the loader leaves the layout, so restoreWidget
    // would find nothing and the loader would ride the popup window into
    // destruction) — capture the reference once at completion instead.
    property Item widgetLoader: null
    Component.onCompleted: {
        if (gridLayout.children.length > 0)
            root.widgetLoader = gridLayout.children[0];
    }

    function setWidgetHost(host: Item): void {
        const loader = root.widgetLoader;
        if (!loader || loader.parent === host)
            return;
        loader.parent = host;
    }

    function restoreWidget(): void {
        root.setWidgetHost(gridLayout);
    }

    // Flexible allotment (resolver shrink phase): forwarded to widgets that
    // accept one; everything else ignores it.
    function setOverflowAllotment(size: real): void {
        const widget = root.overflowWidget;
        if (widget !== null && "allottedPrimarySize" in widget)
            widget.allottedPrimarySize = size;
    }

    implicitWidth: !root.hasContent ? 0 : vertical && root.isMaterial ? (root.barAxes.verticalThickness - 6) : (root.contentWidth + padding * 2)
    implicitHeight: vertical ? (gridLayout.implicitHeight + padding * 2) : PersonalizationConfig.resolvedBarHeight(root.barAxes)

    default property alias items: gridLayout.children

    // The capsule color chain (explicit entry override > mode semantics >
    // group color), before widget-layer transparency applies.
    readonly property color baseBackgroundColor: {
        const override = root.resolveColorName(root.style.color);
        if (override !== undefined)
            return override;
        if (!root.paintBackground)
            return "transparent";
        if (root.isFlat)
            return "transparent";
        if (root.isMaterial && !root.paintMaterialPill)
            return "transparent";
        if (root.isMaterial && root.paintMaterialPill)
            return root.bgColor;
        if (root.styleContext.capsuleTransparent)
            return "transparent";
        if (root.styleContext.capsuleLayer0Fallback)
            return Appearance.colors.colLayer0;
        return root.resolvedGroupColor;
    }

    readonly property real verticalInset: root.style.verticalInset !== undefined ? Number(root.style.verticalInset) : (root.barAxes.capsuleVerticalInset ?? 4)

    Rectangle {
        id: background
        anchors {
            fill: parent
            topMargin: root.vertical ? 0 : root.verticalInset
            bottomMargin: root.vertical ? 0 : root.verticalInset
            leftMargin: root.vertical ? root.verticalInset : 0
            rightMargin: root.vertical ? root.verticalInset : 0
        }
        color: PersonalizationConfig.resolvedBarWidgetColor(root.baseBackgroundColor, root.barAxes, root.style.opacity)

        // Priority: per-instance style override (popup) > bar-level
        // widgetOutline axes > segmented baseline.
        border.width: root.style.borderWidth !== undefined ? root.style.borderWidth : PersonalizationConfig.barWidgetOutlineWidth(root.paintBackground ? root.styleContext.capsuleOutlineBaseline : 0, root.barAxes)
        border.color: root.style.borderColor !== undefined ? (root.resolveColorName(root.style.borderColor) ?? Appearance.colors.colLayer0Border) : PersonalizationConfig.barWidgetOutlineColor(Appearance.colors.colLayer0Border, root.barAxes)

        topLeftRadius: root.style.radius ?? ((root.isMaterial && root.paintMaterialPill) ? root.fullRadius : (root.styleContext.capsuleSeparated ? root.fullRadius : root.vertical ? root.endRadius : root.startRadius))
        bottomLeftRadius: root.style.radius ?? ((root.isMaterial && root.paintMaterialPill) ? root.fullRadius : (root.styleContext.capsuleSeparated ? root.fullRadius : root.vertical ? root.startRadius : root.endRadius))
        topRightRadius: root.style.radius ?? ((root.isMaterial && root.paintMaterialPill) ? root.fullRadius : (root.styleContext.capsuleSeparated ? root.fullRadius : root.vertical ? root.startRadius : root.endRadius))
        bottomRightRadius: root.style.radius ?? ((root.isMaterial && root.paintMaterialPill) ? root.fullRadius : (root.styleContext.capsuleSeparated ? root.fullRadius : root.endRadius))

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    GridLayout {
        id: gridLayout
        columns: root.vertical ? 1 : -1
        anchors.centerIn: parent
        columnSpacing: 0
        rowSpacing: 0
    }

    Item {
        anchors.fill: parent
        z: 1
        TapHandler {
            enabled: root.styleEditable && root.rightClickFree
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.toggleStyleEditor()
            onLongPressed: root.toggleStyleEditor()
        }
    }

    Loader {
        id: stylePopupLoader
        active: false
        sourceComponent: BarGroupStylePopup {
            group: root
            onDismissed: stylePopupLoader.active = false
        }
    }
}
