pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.commons

// Material 3 Expressive motion physics & dual-scheme token source.
// Exact spring (stiffness, dampingRatio) and web cubic-bezier fallback values
// trace verbatim to .agents/skills/m3-expressive/references/tokens.md
// (ExpressiveMotionTokens / StandardMotionTokens v0_14_0).
// Callers never name the scheme — swap Appearance.motionScheme globally.
// Pure QtObject so plain Qt6 qml probes load it identically to Quickshell.
QtObject {
    id: root

    // Speed tokens (note: `default` is a QML keyword, so use `normal` / `defaultSpeed`).
    readonly property int fast: 0
    readonly property int normal: 1
    readonly property int defaultSpeed: 1
    readonly property int slow: 2
    readonly property int loadingMorphInterval: 650
    readonly property int loadingRotationDuration: 4666

    readonly property string scheme: Appearance.motionScheme === "standard" ? "standard" : "expressive"
    readonly property bool isExpressive: root.scheme === "expressive"
    readonly property bool enabled: Appearance.animationsEnabled
    readonly property bool reducedMotion: Appearance.reducedMotion === true
    // Set briefly during global theme/palette swaps so hundreds of surface
    // color Behaviors snap atomically instead of launching concurrent fades.
    property bool colorAnimationsSuppressed: false
    readonly property real speedScale: Math.max(0.25, Math.min(3.0, Appearance.motionSpeedScale))
    // Nyxuri Variant: step duration for slider/input boundary rejection shake.
    readonly property int shakeStepDuration: 45
    // Material 3 two-phase ripple timings (adapted from QmlMaterial ripple_motion.cpp).
    readonly property int rippleHoldDuration: 450
    readonly property int rippleReleaseDuration: 350
    readonly property int rippleFadeDelay: 120
    readonly property int rippleFadeDuration: 180

    // Expressive scheme (M3 recommended default: spatial bounces, effects never overshoot).
    readonly property QtObject expressive: QtObject {
        readonly property QtObject fastSpatial: QtObject {
            readonly property real dampingRatio: 0.6
            readonly property real stiffness: 800
            readonly property int duration: 350
            readonly property var bezierCurve: [0.42, 1.67, 0.21, 0.90, 1, 1]
        }
        readonly property QtObject defaultSpatial: QtObject {
            readonly property real dampingRatio: 0.8
            readonly property real stiffness: 380
            readonly property int duration: 500
            readonly property var bezierCurve: [0.38, 1.21, 0.22, 1.00, 1, 1]
        }
        readonly property QtObject slowSpatial: QtObject {
            readonly property real dampingRatio: 0.8
            readonly property real stiffness: 200
            readonly property int duration: 650
            readonly property var bezierCurve: [0.39, 1.29, 0.35, 0.98, 1, 1]
        }
        readonly property QtObject fastEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 3800
            readonly property int duration: 150
            readonly property var bezierCurve: [0.31, 0.94, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject defaultEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 1600
            readonly property int duration: 200
            readonly property var bezierCurve: [0.34, 0.80, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject slowEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 800
            readonly property int duration: 300
            readonly property var bezierCurve: [0.34, 0.88, 0.34, 1.00, 1, 1]
        }
    }

    // Standard scheme (utilitarian: minimal spatial bounce, identical effects).
    readonly property QtObject standard: QtObject {
        readonly property QtObject fastSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 1400
            readonly property int duration: 350
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject defaultSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 700
            readonly property int duration: 500
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject slowSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 300
            readonly property int duration: 750
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject fastEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 3800
            readonly property int duration: 150
            readonly property var bezierCurve: [0.31, 0.94, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject defaultEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 1600
            readonly property int duration: 200
            readonly property var bezierCurve: [0.34, 0.80, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject slowEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 800
            readonly property int duration: 300
            readonly property var bezierCurve: [0.34, 0.88, 0.34, 1.00, 1, 1]
        }
    }

    function spatialSpec(speed, schemeOverride) {
        const useStandard = (schemeOverride === "standard")
            || (schemeOverride !== "expressive" && (root.reducedMotion || !root.isExpressive));
        const active = useStandard ? root.standard : root.expressive;
        if (speed === root.fast)
            return active.fastSpatial;
        if (speed === root.slow)
            return active.slowSpatial;
        return active.defaultSpatial;
    }

    function effectsSpec(speed, schemeOverride) {
        const active = (schemeOverride === "standard" || schemeOverride === "expressive")
            ? (schemeOverride === "standard" ? root.standard : root.expressive)
            : (root.isExpressive ? root.expressive : root.standard);
        if (speed === root.fast)
            return active.fastEffects;
        if (speed === root.slow)
            return active.slowEffects;
        return active.defaultEffects;
    }

    function scaledDuration(ms) {
        if (!root.enabled)
            return 0;
        return Math.max(1, Math.round(ms / root.speedScale));
    }

    // Window-visibility motion gate (inspired by QmlMaterial).
    // Prevents timers, rotations, and springs from running in hidden or minimized windows.
    function activeFor(item) {
        if (!root.enabled || !item || !item.visible)
            return false;
        const win = item.Window ? item.Window.window : null;
        return !win || (win.visible && win.visibility !== Window.Minimized);
    }

    // Coalesce hundreds of per-primitive first-frame Qt.callLater closures into
    // a single turn-level flush when heavy panels (Settings/Spotlight) mount.
    property var _readyQueue: []
    property bool _readyFlushScheduled: false

    function deferReady(item): void {
        if (!item)
            return;
        root._readyQueue.push(item);
        if (root._readyFlushScheduled)
            return;
        root._readyFlushScheduled = true;
        Qt.callLater(() => {
            const batch = root._readyQueue;
            root._readyQueue = [];
            root._readyFlushScheduled = false;
            for (let i = 0; i < batch.length; ++i) {
                const target = batch[i];
                if (target)
                    target._ready = true;
            }
        });
    }

    // From M3 transitions.md §3 ("Exit the screen"): Emphasized accelerate, short4 (200ms).
    // Zero overshoot so dismissing popups/drawers retract crisply back to origin.
    readonly property QtObject exitSpatial: QtObject {
        readonly property real dampingRatio: 1.0
        readonly property real stiffness: 0
        readonly property int duration: 200
        readonly property var bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1]
    }

    // Note: Qt6 SpringAnimation diverged (>1e25..1e80) under raw Compose
    // stiffness/damping units in the offscreen Qt6 probe, while the official
    // M3E cubic-bezier fallbacks hit exact analytical overshoots (1.090 /
    // 1.014 / 1.019 vs 1.095 / 1.015 / 1.015) and stay 100% compatible with
    // qs-rs. M3SpatialAnim therefore defaults to Easing.BezierSpline while
    // retaining exact (stiffness, dampingRatio) tokens here for future
    // analytical spring samplers.
}
