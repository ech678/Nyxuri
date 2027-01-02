pragma ComponentBehavior: Bound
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
    property real _animatedFill: 0
    property var _fillAnimCtrl: null
    readonly property real _effectiveFill: root.animateFill && root._fillAnimCtrl ? root._animatedFill : root.fill
    readonly property real roundedFill: root.animateFill ? (Math.round(Math.max(0, Math.min(1, Number(fill) || 0)) * 2) / 2) : (Number(fill) >= 0.5 ? 1 : 0)
    readonly property real _renderedFill: root.animateFill ? (Math.round(Math.max(0, Math.min(1, Number(root._effectiveFill) || 0)) * 2) / 2) : root.roundedFill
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

    renderType: Text.NativeRendering
    font {
        hintingPreference: Font.PreferNoHinting
        family: root.symbolFamily
        pixelSize: root.renderedIconSize
        weight: root.glyphWeight
        variableAxes: {
            "FILL": root._renderedFill,
            "GRAD": root.roundedGrade,
            "opsz": root.opticalSize
        }
    }
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    // Instantiate fill animator lazily via createObject so static icons carry
    // zero child QQuickItem / Loader nodes.
    function _syncFillAnim(): void {
        if (root.animateFill) {
            if (!root._fillAnimCtrl)
                root._fillAnimCtrl = fillAnimComp.createObject(root);
        } else if (root._fillAnimCtrl) {
            const old = root._fillAnimCtrl;
            root._fillAnimCtrl = null;
            old.destroy();
        }
    }

    onAnimateFillChanged: root._syncFillAnim()
    Component.onCompleted: {
        if (root.animateFill)
            root._syncFillAnim();
    }
    Component.onDestruction: {
        if (root._fillAnimCtrl) {
            const old = root._fillAnimCtrl;
            root._fillAnimCtrl = null;
            old.destroy();
        }
    }

    Component {
        id: fillAnimComp

        QtObject {
            id: animCtrl

            property M3.EffectsAnim fillAnim: M3.EffectsAnim {
                target: root
                property: "_animatedFill"
                speed: M3Motion.fast
            }

            property Connections watcher: Connections {
                target: root
                function onFillChanged() {
                    if (!M3Motion.activeFor(root)) {
                        animCtrl.fillAnim.stop();
                        root._animatedFill = root.fill;
                        return;
                    }
                    animCtrl.fillAnim.stop();
                    animCtrl.fillAnim.from = root._animatedFill;
                    animCtrl.fillAnim.to = root.fill;
                    animCtrl.fillAnim.restart();
                }
            }

            Component.onCompleted: root._animatedFill = root.fill
            Component.onDestruction: animCtrl.fillAnim.stop()
        }
    }
}
