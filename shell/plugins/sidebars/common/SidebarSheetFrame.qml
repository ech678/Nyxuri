import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Unified toggleable outer card frame (M3 Side Sheet) shared by Control Center
// and Dashboard sidebars.
//   - framed == true  : single 32dp rounded side sheet with 16dp padding
//                       (optical concentric inner radius = 16dp) and a single
//                       compositor blur anchor. Dark mode uses
//                       m3surfaceContainerLowest so bright pills pop cleanly.
//   - framed == false : transparent borderless shell so child blocks float
//                       independently over the wallpaper with their own blur.
Item {
    id: root

    property bool active: true
    property bool framed: PersonalizationConfig.sidebarFramed
    property string originEdge: "right" // "left" | "right" | "top" | "bottom"
    property real revealProgress: 1
    property real spatialProgress: root.revealProgress
    property real effectsProgress: root.revealProgress
    property real uiScale: 1
    property bool blurEnabled: true
    property bool shadowEnabled: true
    property int elevationLevel: 1
    property real sheetRadius: M3Tokens.shape.extraLargeIncreased
    property real contentPadding: root.framed ? M3Tokens.padding.large : 0
    property bool clipContent: root.framed

    default property alias content: contentSlot.data
    readonly property alias surfaceItem: sheetSurface
    readonly property alias blurItem: blurGeometryAnchor

    readonly property real resolvedOpacity: {
        const cfg = PersonalizationConfig.sidebarOpacity >= 0
            ? PersonalizationConfig.sidebarOpacity
            : PersonalizationConfig.shellBackgroundOpacity;
        return Math.max(0, Math.min(1, cfg));
    }

    readonly property real localEffects: Math.max(0, Math.min(1, root.effectsProgress))
    readonly property real localSpatial: M3Motion.reducedMotion ? 1 : root.spatialProgress
    readonly property real animScale: M3Motion.reducedMotion ? 1 : (0.96 + 0.04 * root.localSpatial)
    readonly property real animTranslateX: {
        if (M3Motion.reducedMotion)
            return 0;
        const dist = M3Tokens.dp(8);
        if (root.originEdge === "right")
            return (1 - root.localSpatial) * dist;
        if (root.originEdge === "left")
            return -(1 - root.localSpatial) * dist;
        return 0;
    }
    readonly property real animTranslateY: {
        if (M3Motion.reducedMotion)
            return 0;
        const dist = M3Tokens.dp(8);
        if (root.originEdge === "bottom")
            return (1 - root.localSpatial) * dist;
        if (root.originEdge === "top")
            return -(1 - root.localSpatial) * dist;
        return 0;
    }

    function containsPoint(hostItem, hostX, hostY) {
        if (!root.visible || width <= 0 || height <= 0)
            return false;
        const pt = root.mapFromItem(hostItem, hostX, hostY);
        return pt.x >= 0 && pt.x < width && pt.y >= 0 && pt.y < height;
    }

    visible: root.active && root.height > 0

    Item {
        id: blurGeometryAnchor

        readonly property real radius: root.sheetRadius

        anchors.fill: parent
        opacity: (root.framed && root.blurEnabled && root.active && root.width > 0 && root.height > 0 && root.localEffects >= 0.98) ? 1 : 0
    }

    M3.Elevation {
        anchors.fill: sheetSurface
        visible: root.framed && root.shadowEnabled
        level: (root.framed && root.shadowEnabled) ? root.elevationLevel : 0
        radius: sheetSurface.radius
        opacity: sheetSurface.opacity
    }

    M3.Surface {
        id: sheetSurface

        anchors.fill: parent
        radius: root.framed ? root.sheetRadius : 0
        antialiasing: true
        tonalElevation: root.framed ? 1 : 0
        surfaceColor: root.framed ? Qt.alpha(Appearance.m3colors.darkmode ? M3Tokens.color.m3surfaceContainerLowest : M3Tokens.color.m3surfaceContainerLow, root.resolvedOpacity) : "transparent"
        animateRadius: false
        animateColor: M3Motion.activeFor(root)
        colorAnimSpeed: M3Motion.fast
        border.width: root.framed ? 1 : 0
        border.color: root.framed ? Qt.alpha(M3Tokens.color.m3outlineVariant, 0.25) : "transparent"
        clip: root.clipContent
        opacity: root.localEffects
        scale: root.animScale
        transformOrigin: root.originEdge === "left" ? Item.TopLeft : (root.originEdge === "right" ? Item.TopRight : Item.Top)
        transform: Translate {
            x: root.animTranslateX
            y: root.animTranslateY
        }

        Item {
            id: contentSlot

            readonly property real pad: root.contentPadding
            x: pad
            y: pad
            width: Math.max(0, (parent.width - pad * 2) / (root.uiScale > 0 ? root.uiScale : 1))
            height: Math.max(0, (parent.height - pad * 2) / (root.uiScale > 0 ? root.uiScale : 1))
            scale: root.uiScale
            transformOrigin: Item.TopLeft
        }
    }
}
