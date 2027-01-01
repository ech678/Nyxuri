import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Text {
    id: root

    property real iconSize: 22
    property real fill: 0
    property real grade: 0
    property int glyphWeight: Font.Normal
    property bool animateFill: false
    property string symbolFamily: "Material Symbols Rounded"
    readonly property real roundedFill: root.animateFill ? (Math.round(Math.max(0, Math.min(1, Number(fill) || 0)) * 2) / 2) : (Number(fill) >= 0.5 ? 1 : 0)
    readonly property int roundedGrade: Number(grade) <= -12 ? -25 : (Number(grade) >= 100 ? 200 : 0)
    readonly property int renderedIconSize: Math.max(1, Math.round(root.iconSize))
    readonly property int opticalSize: {
        if (root.renderedIconSize <= 28)
            return 24;
        if (root.renderedIconSize <= 44)
            return 40;
        return 48;
    }

    width: root.renderedIconSize
    height: root.renderedIconSize
    clip: true

    // Snap glyphs onto integer pixels so centered Bar/QuickSettings icons stay crisp.
    transform: Translate {
        x: Math.round(root.x) - root.x
        y: Math.round(root.y) - root.y
    }

    renderType: Text.NativeRendering
    font {
        hintingPreference: Font.PreferNoHinting
        family: root.symbolFamily
        pixelSize: root.renderedIconSize
        weight: root.glyphWeight
        variableAxes: {
            "FILL": root.roundedFill,
            "GRAD": root.roundedGrade,
            "opsz": root.opticalSize
        }
    }
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    Behavior on fill {
        enabled: root.animateFill
        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }
}
