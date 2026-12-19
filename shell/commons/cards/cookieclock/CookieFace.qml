import QtQuick
import "../../../ui/shapes"
import "../../../ui/shapes/MaterialShapes.js" as MaterialShapes
import "../../../ui/shapes/shapes/RoundedPolygon.js" as RoundedPolygon
import "../../../ui/shapes/shapes/CornerRounding.js" as CornerRounding

// Geometry adapted from end-4/dots-hyprland's ii Cookie Clock (GPL-3.0).
// Renders through Nyxuri's bundled pure-QML ShapeCanvas + RoundedPolygon so
// Cookie Clock works with zero external C++ modules.
ShapeCanvas {
    id: root

    property int sides: 14
    property color fillColor: "transparent"

    anchors.fill: parent
    color: root.fillColor
    polygonIsNormalized: true
    roundedPolygon: {
        const s = Math.max(0, Math.round(root.sides));
        switch (s) {
        case 0:
        case 1:
            return MaterialShapes.getCircle();
        case 4:
            return MaterialShapes.getCookie4Sided();
        case 6:
            return MaterialShapes.getCookie6Sided();
        case 7:
            return MaterialShapes.getCookie7Sided();
        case 9:
            return MaterialShapes.getCookie9Sided();
        case 12:
            return MaterialShapes.getCookie12Sided();
        default: {
            const pts = Math.max(3, s);
            const inner = pts <= 7 ? 0.75 : 0.8;
            return RoundedPolygon.RoundedPolygon.star(pts, 1, inner, new CornerRounding.CornerRounding(0.5)).normalized();
        }
        }
    }
}
