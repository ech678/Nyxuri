import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Frameless M3 Expressive floating island primitive shared by both the Control
// Center and Dashboard constellations. Each island owns its own tonal surface,
// subtle hairline outline, elevation shadow, staggered spring entrance, and
// compositor blur region anchor so open desktop wallpaper breathes between items.
//
// Future expansion seams (no overhead when unused):
//   - materialMode: "tonal" (default); reserved for future glass / fluid modes
//   - backdropLayer: optional Component mounted behind content inside the island
Item {
    id: root

    property bool active: true
    property string originEdge: "right" // "left" | "right" | "top" | "bottom"
    property int staggerIndex: 0
    property real revealProgress: 1
    property real spatialProgress: root.revealProgress
    property real effectsProgress: root.revealProgress
    property real uiScale: 1
    property real islandRadius: M3Tokens.shape.extraLarge
    property real borderWidth: 1
    property bool blurEnabled: true
    property bool shadowEnabled: true
    property int elevationLevel: 1
    property string materialMode: M3Tokens.material.mode
    property Component backdropLayer: null

    readonly property real resolvedOpacity: M3Tokens.material.surfaceAlpha(PersonalizationConfig.sidebarOpacity, root.blurEnabled)
    readonly property bool shouldBlur: M3Tokens.material.shouldBlur(PersonalizationConfig.sidebarOpacity, root.blurEnabled)

    property color surfaceColor: Qt.alpha(M3Tokens.color.m3surfaceContainerLow, root.resolvedOpacity)
    property color borderColor: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.55)
    property bool clipContent: true

    default property alias content: contentSlot.data
    readonly property alias surfaceItem: surface
    readonly property alias blurItem: blurGeometryAnchor

    // Staggered spring choreography: each successive row/island lags slightly
    // on reveal so the constellation blooms organically rather than sliding as one brick.
    function _staggered(progress) {
        if (M3Motion.reducedMotion || root.staggerIndex <= 0)
            return progress;
        const lag = Math.min(0.28, root.staggerIndex * 0.055);
        const span = Math.max(0.45, 1.0 - lag);
        return Math.max(0, Math.min(1, (progress - lag) / span));
    }

    readonly property real localEffects: Math.max(0, Math.min(1, root._staggered(root.effectsProgress)))
    readonly property real localSpatial: M3Motion.reducedMotion ? 1 : root._staggered(root.spatialProgress)
    readonly property real animScale: M3Motion.reducedMotion ? 1 : (0.94 + 0.06 * root.localSpatial)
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
        const dist = M3Tokens.dp(10);
        if (root.originEdge === "bottom")
            return (1 - root.localSpatial) * dist;
        return -(1 - root.localSpatial) * dist;
    }

    function containsPoint(hostItem, hostX, hostY) {
        if (!surface.visible || surface.width <= 0 || surface.height <= 0)
            return false;
        const pt = surface.mapFromItem(hostItem, hostX, hostY);
        return pt.x >= 0 && pt.x < surface.width && pt.y >= 0 && pt.y < surface.height;
    }

    visible: root.active && root.height > 0

    Item {
        id: blurGeometryAnchor

        readonly property real radius: root.islandRadius

        anchors.fill: parent
        opacity: (root.shouldBlur && root.active && root.width > 0 && root.height > 0 && root.localEffects >= 0.98) ? 1 : 0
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
            anchors.fill: surface
            level: root.shadowEnabled ? root.elevationLevel : 0
            radius: surface.radius
        }

        M3.Surface {
            id: surface

            anchors.fill: parent
            radius: root.islandRadius
            antialiasing: true
            tonalElevation: 1
            surfaceColor: root.surfaceColor
            animateRadius: false
            animateColor: M3Motion.activeFor(root)
            colorAnimSpeed: M3Motion.fast
            border.width: root.borderWidth
            border.color: root.borderWidth > 0 ? root.borderColor : "transparent"
            clip: root.clipContent

            Loader {
                id: backdropLoader
                anchors.fill: parent
                active: root.backdropLayer !== null
                sourceComponent: root.backdropLayer
            }

            Item {
                id: contentSlot

                width: root.uiScale > 0 ? parent.width / root.uiScale : parent.width
                height: root.uiScale > 0 ? parent.height / root.uiScale : parent.height
                scale: root.uiScale
                transformOrigin: Item.TopLeft
            }
        }
    }
}
