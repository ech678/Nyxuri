import QtQuick
import qs.commons
import qs.services
import qs.ui

// Shared independent floating surface card used by detached multi-card sidebars.
// Visual language is the pre-shade-refresh detached card look: colLayer0Base fill,
// colLayer0Border hairline, extraLarge radius and a short vertical rise on reveal.
Item {
    id: root

    property bool active: true
    property bool onLeft: true
    property bool slideFromBelow: false
    property real revealProgress: 1
    property real spatialProgress: root.revealProgress
    property real effectsProgress: root.revealProgress
    property real uiScale: 1
    property real cardRadius: NexusStyle.rounding.extraLarge
    property real borderWidth: 1
    property bool blurEnabled: true
    property color surfaceColor: Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)

    default property alias content: contentSlot.data
    readonly property alias surfaceItem: surface
    readonly property alias blurItem: blurGeometryAnchor

    readonly property real animOpacity: Math.max(0, Math.min(1, root.effectsProgress))
    readonly property real animScale: M3Motion.reducedMotion ? 1 : (0.975 + 0.025 * root.spatialProgress)
    readonly property real animTranslateY: M3Motion.reducedMotion ? 0 : ((1 - root.spatialProgress) * (root.slideFromBelow ? 10 : -10))

    function containsPoint(hostItem, hostX, hostY) {
        if (!surface.visible || surface.width <= 0 || surface.height <= 0)
            return false;
        const pt = surface.mapFromItem(hostItem, hostX, hostY);
        return pt.x >= 0 && pt.x < surface.width && pt.y >= 0 && pt.y < surface.height;
    }

    visible: root.active && root.height > 0

    Item {
        id: blurGeometryAnchor

        readonly property real radius: root.cardRadius

        anchors.fill: parent
        opacity: (root.blurEnabled && root.revealProgress >= 0.99) ? 1 : 0
    }

    StyledRectangularShadow {
        target: surface
        opacity: surface.opacity
    }

    Rectangle {
        id: surface

        anchors.fill: parent
        radius: root.cardRadius
        antialiasing: true
        color: root.surfaceColor
        border.width: root.borderWidth
        border.color: Appearance.colors.colLayer0Border
        clip: true
        opacity: root.animOpacity
        scale: root.animScale
        transformOrigin: root.onLeft ? Item.TopLeft : Item.TopRight
        transform: Translate {
            y: root.animTranslateY
        }

        Item {
            id: contentSlot

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
        }
    }
}
