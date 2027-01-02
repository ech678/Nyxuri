pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Default text primitive for the dashboard tree. Ported from end4-pC's
// StyledText, including the number-font switch and the slide/fade text-change
// animation.
//
// Token mapping (D-1 single M3 scale; the local 0.85 dense-panel era is
// over — type comes from M3Tokens.type.baseline at 1.0 everywhere):
//   small/smallie 15/13 -> bodyMedium   14
//   normal        16    -> bodyLarge    16
//   larger        19    -> titleLarge   22
//   huge          22    -> titleLarge   22
//   smaller       12    -> bodySmall    12
//
// Deviation from the end4 baseline (bar media bug, 2026-11-15): the slide
// rides on a Translate transform instead of the item's x/y. Upstream captures
// originalX/originalY once at Component.onCompleted — before the parent
// layout's first polish — so every later text change ends the animation on a
// stale coordinate that overrides the layout: after a track change the bar
// media artist/title lines settled ~6px high (or on each other's rows) until
// an unrelated re-layout happened to fix them. x/y belong to the layout; the
// transform always ends at 0, so residue is structurally impossible. Slide
// distance, curve and duration are unchanged.
Text {
    id: root

    property bool animateChange: false
    property real animationDistanceX: 0
    property real animationDistanceY: 6
    property bool useNumericFont: true

    renderType: Fonts.renderType !== undefined ? Fonts.renderType : Text.NativeRendering
    verticalAlignment: Text.AlignVCenter

    function _isPureDigits(value) {
        const s = String(value || "");
        if (s.length === 0)
            return false;
        for (let i = 0; i < s.length; ++i) {
            const c = s.charCodeAt(i);
            if (c < 48 || c > 57)
                return false;
        }
        return true;
    }

    // Numeric strings get the numeric family so digits stay tabular; everything
    // else uses the UI family. Same rule as upstream.
    readonly property bool shouldUseNumberFont: root.useNumericFont && root._isPureDigits(root.text)
    readonly property string defaultFont: root.shouldUseNumberFont ? Fonts.numeric : Fonts.ui

    font {
        hintingPreference: Fonts.hintingPreference !== undefined ? Fonts.hintingPreference : Font.PreferDefaultHinting
        family: root.defaultFont
        pixelSize: M3Tokens.type.baseline.bodyLarge.size
        weight: Fonts.uiWeight !== undefined ? Fonts.uiWeight : Font.Normal
    }
    color: Appearance.m3colors.m3onBackground
    linkColor: Appearance.m3colors.m3primary

    // Only instantiate the Translate + slide/fade animator on the handful of
    // sites that opt into animateChange (static text stays zero child nodes).
    property var _textAnimCtrl: null

    function _syncTextAnim(): void {
        if (root.animateChange) {
            if (!root._textAnimCtrl)
                root._textAnimCtrl = textAnimComp.createObject(root);
        } else if (root._textAnimCtrl) {
            const old = root._textAnimCtrl;
            root._textAnimCtrl = null;
            old.destroy();
        }
    }

    onAnimateChangeChanged: root._syncTextAnim()
    Component.onCompleted: {
        if (root.animateChange)
            root._syncTextAnim();
    }
    Component.onDestruction: {
        if (root._textAnimCtrl) {
            const old = root._textAnimCtrl;
            root._textAnimCtrl = null;
            old.destroy();
        }
    }

    Component {
        id: textAnimComp

        QtObject {
            id: animCtrl

            property Translate tx: Translate {
                x: 0
                y: 0
            }

            property ParallelAnimation slideIn: ParallelAnimation {
                M3.SpatialAnim {
                    target: animCtrl.tx
                    property: "x"
                    speed: M3Motion.fast
                    to: 0
                }
                M3.SpatialAnim {
                    target: animCtrl.tx
                    property: "y"
                    speed: M3Motion.fast
                    to: 0
                }
                M3.EffectsAnim {
                    target: root
                    property: "opacity"
                    speed: M3Motion.fast
                    to: 1
                }
            }

            property Connections watcher: Connections {
                target: root
                function onTextChanged() {
                    if (!M3Motion.activeFor(root)) {
                        animCtrl.slideIn.stop();
                        animCtrl.tx.x = 0;
                        animCtrl.tx.y = 0;
                        root.opacity = 1;
                        return;
                    }
                    animCtrl.slideIn.stop();
                    animCtrl.tx.x = root.animationDistanceX;
                    animCtrl.tx.y = root.animationDistanceY;
                    root.opacity = 0;
                    animCtrl.slideIn.restart();
                }
            }

            Component.onCompleted: {
                root.transform = [animCtrl.tx];
            }

            Component.onDestruction: {
                animCtrl.slideIn.stop();
                root.transform = [];
                root.opacity = 1;
            }
        }
    }
}
