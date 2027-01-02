pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Material 3 Expressive unified birth-law container.
// Implements the four birth-law rules (origin, growth, material continuity,
// cheapest sufficient mechanism) with strict Spatial/Effects separation:
// - spatialProgress: SpatialAnim (expressive/standard on enter, 200ms
//   emphasized-accelerate exit with zero overshoot on close).
// - effectsProgress: EffectsAnim (critically damped zeta=1.0, never overshoots).
// Pure QML, zero Quickshell / qs.services / QtQuick.Controls dependencies.
Item {
    id: root

    // Intent toggle. Supports both mount-open (open: true on creation) and
    // resident windows (open: false initially).
    property bool open: false
    // Origin edge/corner/center:
    // "top" | "bottom" | "left" | "right" | "topLeft" | "topRight" |
    // "bottomLeft" | "bottomRight" | "center"
    property string originEdge: "top"
    // Mechanism:
    // - "grow"   : edge-offset + subtle anchor scale + decoupled Effects fade
    // - "slide"  : edge-docked drawer slide without fading by default
    // - "expand" : primary-axis clipped expansion from originEdge
    property string revealMode: "grow"
    property int speed: M3Motion.normal
    property string schemeOverride: ""

    property real slideDistance: M3Tokens.spacing.medium
    property real collapsedScale: 0.94
    property bool fadeOnSlide: false
    property bool fadeEnabled: true
    // Material continuity hook: interpolate corner radius from trigger capsule
    // to target surface when both >= 0.
    property real sourceRadius: -1
    property real targetRadius: -1
    // When true, skip transforming contentHost and expose spatialProgress /
    // effectsProgress for custom multi-card or skirted surfaces.
    property bool controllerOnly: false

    default property alias contentData: contentHost.data

    readonly property string phase: (!root._completed && root.open) ? "opening" : root._phase
    readonly property bool presented: root.phase !== "closed"
    readonly property bool settled: root.phase === "open"
    readonly property real spatialProgress: root._spatial
    readonly property real effectsProgress: root._effects
    readonly property real animatedRadius: (root.sourceRadius >= 0 && root.targetRadius >= 0)
        ? Math.max(0, root.sourceRadius + (root.targetRadius - root.sourceRadius) * Math.max(0, root._spatial))
        : root.targetRadius

    readonly property int resolvedTransformOrigin: {
        switch (root.originEdge) {
        case "bottom":
            return Item.Bottom;
        case "left":
            return Item.Left;
        case "right":
            return Item.Right;
        case "topLeft":
            return Item.TopLeft;
        case "topRight":
            return Item.TopRight;
        case "bottomLeft":
            return Item.BottomLeft;
        case "bottomRight":
            return Item.BottomRight;
        case "center":
            return Item.Center;
        default:
            return Item.Top;
        }
    }

    signal opened()
    signal closed()

    property real _spatial: 0
    property real _effects: 0
    property string _phase: "closed"
    property bool _targetOpen: false
    property bool _completed: false
    property bool _waitingSpatial: false
    property bool _waitingEffects: false

    readonly property bool _isHorizontalEdge: root.originEdge === "left" || root.originEdge === "right"
    readonly property bool _isTopEdge: root.originEdge === "top" || root.originEdge === "topLeft" || root.originEdge === "topRight"
    readonly property bool _isBottomEdge: root.originEdge === "bottom" || root.originEdge === "bottomLeft" || root.originEdge === "bottomRight"
    readonly property bool _isLeftEdge: root.originEdge === "left" || root.originEdge === "topLeft" || root.originEdge === "bottomLeft"
    readonly property bool _isRightEdge: root.originEdge === "right" || root.originEdge === "topRight" || root.originEdge === "bottomRight"
    readonly property bool _shouldFade: root.revealMode === "slide"
        ? (root.fadeOnSlide || M3Motion.reducedMotion)
        : root.fadeEnabled

    implicitWidth: contentHost.childrenRect.width
    implicitHeight: contentHost.childrenRect.height
    clip: !root.controllerOnly && root.revealMode === "expand"

    function _tryFinalize() {
        if (root._waitingSpatial || root._waitingEffects)
            return;
        if (root._targetOpen) {
            if (root._phase !== "open") {
                root._phase = "open";
                root.opened();
            }
        } else {
            if (root._phase !== "closed") {
                root._phase = "closed";
                root.closed();
            }
        }
    }

    function _applyTarget(nextOpen) {
        spatialAnim.stop();
        effectsAnim.stop();
        root._waitingSpatial = false;
        root._waitingEffects = false;
        root._targetOpen = nextOpen;

        const targetVal = nextOpen ? 1 : 0;

        if (!M3Motion.enabled) {
            root._spatial = targetVal;
            root._effects = targetVal;
            root._phase = nextOpen ? "open" : "closed";
            if (nextOpen)
                root.opened();
            else
                root.closed();
            return;
        }

        const alreadyAtTarget = (M3Motion.reducedMotion
            ? Math.abs(root._effects - targetVal) < 0.0001
            : (Math.abs(root._spatial - targetVal) < 0.0001 && Math.abs(root._effects - targetVal) < 0.0001));
        if (alreadyAtTarget) {
            root._spatial = targetVal;
            root._effects = targetVal;
            root._phase = nextOpen ? "open" : "closed";
            if (nextOpen)
                root.opened();
            else
                root.closed();
            return;
        }

        root._phase = nextOpen ? "opening" : "closing";

        if (M3Motion.reducedMotion) {
            // Informed by M3 transitions.md §10: replace spatial slide/scale with subtle fade.
            root._spatial = targetVal;
            root._waitingEffects = true;
            effectsAnim.from = root._effects;
            effectsAnim.to = targetVal;
            effectsAnim.restart();
            return;
        }

        const needSpatial = Math.abs(root._spatial - targetVal) >= 0.0001;
        const needEffects = root._shouldFade && Math.abs(root._effects - targetVal) >= 0.0001;

        if (!root._shouldFade)
            root._effects = targetVal;

        if (needSpatial) {
            root._waitingSpatial = true;
            spatialAnim.from = root._spatial;
            spatialAnim.to = targetVal;
            spatialAnim.restart();
        } else {
            root._spatial = targetVal;
        }

        if (needEffects) {
            root._waitingEffects = true;
            effectsAnim.from = root._effects;
            effectsAnim.to = targetVal;
            effectsAnim.restart();
        } else if (root._shouldFade) {
            root._effects = targetVal;
        }

        root._tryFinalize();
    }

    onOpenChanged: {
        if (!root._completed)
            return;
        root._applyTarget(root.open);
    }

    Component.onCompleted: {
        root._completed = true;
        if (root.open) {
            if (!M3Motion.enabled) {
                root._applyTarget(true);
            } else {
                root._targetOpen = true;
                root._phase = "opening";
                Qt.callLater(() => {
                    if (root.open && root._phase === "opening" && !root._waitingSpatial && !root._waitingEffects)
                        root._applyTarget(true);
                });
            }
        }
    }

    SpatialAnim {
        id: spatialAnim
        target: root
        property: "_spatial"
        speed: root.speed
        schemeOverride: root.schemeOverride
        exiting: !root._targetOpen
        onFinished: {
            if (!root._waitingSpatial)
                return;
            root._spatial = root._targetOpen ? 1 : 0;
            root._waitingSpatial = false;
            root._tryFinalize();
        }
    }

    EffectsAnim {
        id: effectsAnim
        target: root
        property: "_effects"
        speed: root._targetOpen
            ? (root.speed === M3Motion.slow ? M3Motion.normal : M3Motion.fast)
            : M3Motion.fast
        onFinished: {
            if (!root._waitingEffects)
                return;
            root._effects = root._targetOpen ? 1 : 0;
            root._waitingEffects = false;
            root._tryFinalize();
        }
    }

    Item {
        id: contentHost
        anchors.fill: parent

        opacity: (root.controllerOnly || !root._shouldFade)
            ? 1
            : Math.max(0, Math.min(1, root._effects))

        scale: (root.controllerOnly || M3Motion.reducedMotion || root.revealMode !== "grow")
            ? 1
            : (root.collapsedScale + (1 - root.collapsedScale) * root._spatial)

        transformOrigin: root.resolvedTransformOrigin

        transform: [
            Scale {
                origin.x: root._isRightEdge ? contentHost.width : (root._isLeftEdge ? 0 : contentHost.width / 2)
                origin.y: root._isBottomEdge ? contentHost.height : (root._isTopEdge ? 0 : contentHost.height / 2)
                xScale: (!root.controllerOnly && !M3Motion.reducedMotion && root.revealMode === "expand" && root._isHorizontalEdge)
                    ? Math.max(0, root._spatial)
                    : 1
                yScale: (!root.controllerOnly && !M3Motion.reducedMotion && root.revealMode === "expand" && !root._isHorizontalEdge)
                    ? Math.max(0, root._spatial)
                    : 1
            },
            Translate {
                x: {
                    if (root.controllerOnly || M3Motion.reducedMotion || root.originEdge === "center")
                        return 0;
                    const inv = 1 - root._spatial;
                    if (root.revealMode === "grow") {
                        if (root.originEdge === "left")
                            return -root.slideDistance * inv;
                        if (root.originEdge === "right")
                            return root.slideDistance * inv;
                        return 0;
                    }
                    if (root.revealMode === "slide") {
                        const dist = root.width + M3Tokens.spacing.small;
                        if (root.originEdge === "left")
                            return -dist * inv;
                        if (root.originEdge === "right")
                            return dist * inv;
                        return 0;
                    }
                    return 0;
                }
                y: {
                    if (root.controllerOnly || M3Motion.reducedMotion || root.originEdge === "center")
                        return 0;
                    const inv = 1 - root._spatial;
                    if (root.revealMode === "grow") {
                        if (root._isTopEdge)
                            return -root.slideDistance * inv;
                        if (root._isBottomEdge)
                            return root.slideDistance * inv;
                        return 0;
                    }
                    if (root.revealMode === "slide") {
                        const dist = root.height + M3Tokens.spacing.small;
                        if (root._isTopEdge)
                            return -dist * inv;
                        if (root._isBottomEdge)
                            return dist * inv;
                        return 0;
                    }
                    return 0;
                }
            }
        ]
    }
}
