import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Unified toggleable outer card frame (M3 Side Sheet) shared by Control Center
// and Dashboard sidebars.
//   - framed == true  : borderless 32dp rounded tonal side sheet with 16dp
//                       padding (optical concentric inner radius = 16dp) and a
//                       single compositor blur anchor.
//   - framed == false : transparent borderless shell so child blocks float
//                       independently over the wallpaper.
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

    readonly property real resolvedOpacity: M3Tokens.material.surfaceAlpha(PersonalizationConfig.sidebarOpacity, root.blurEnabled)
    readonly property bool shouldBlur: M3Tokens.material.shouldBlur(PersonalizationConfig.sidebarOpacity, root.blurEnabled)
    readonly property color resolvedSurfaceColor: Qt.alpha(M3Tokens.color.m3surfaceContainerLow, root.resolvedOpacity)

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
        opacity: (root.framed && root.shouldBlur && root.active && root.width > 0 && root.height > 0 && root.localEffects >= 0.98) ? 1 : 0
    }

    Item {
        id: animHost

        anchors.fill: parent
        opacity: root.localEffects
        scale: root.animScale
        transformOrigin: root.originEdge === "left" ? Item.TopLeft : (root.originEdge === "right" ? Item.TopRight : Item.Top)
        transform: Translate {
            x: root.animTranslateX
            y: root.animTranslateY
        }

        M3.Elevation {
            anchors.fill: sheetSurface
            visible: root.framed && root.shadowEnabled
            level: (root.framed && root.shadowEnabled) ? root.elevationLevel : 0
            radius: sheetSurface.radius
        }

        M3.Surface {
            id: sheetSurface

            anchors.fill: parent
            radius: root.framed ? root.sheetRadius : 0
            antialiasing: true
            tonalElevation: root.framed ? 1 : 0
            surfaceColor: root.framed ? root.resolvedSurfaceColor : "transparent"
            animateRadius: false
            animateColor: M3Motion.activeFor(root)
            colorAnimSpeed: M3Motion.fast
            border.width: 0
            border.color: "transparent"
            clip: root.clipContent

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
}
