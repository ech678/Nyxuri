pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "BarDefaults.js" as Impl

// Thin singleton facade over BarDefaults.js (orthogonal Noctalia v5 schema).
Singleton {
    id: root
    readonly property var layers: Impl.LAYERS
    readonly property var capsuleJoins: Impl.CAPSULE_JOINS
    readonly property var deadZoneScrollModes: Impl.DEAD_ZONE_SCROLL_MODES
    readonly property var scrollActions: Impl.SCROLL_ACTIONS
    readonly property var laneOverflowModes: Impl.LANE_OVERFLOW_MODES
    readonly property var defaultDeadZone: Impl.DEFAULT_DEAD_ZONE
    readonly property var defaults: Impl.DEFAULTS
    readonly property var stylePresets: Impl.STYLE_PRESETS
    readonly property var behaviorKeys: Impl.BEHAVIOR_KEYS
    readonly property var superRevealDelayMs: Impl.SUPER_REVEAL_DELAY_MS
    readonly property var peekDebounceMs: Impl.PEEK_DEBOUNCE_MS
    readonly property var peekStayMs: Impl.PEEK_STAY_MS
    function isCustomColor(value) { return Impl.isCustomColor(value); }
    function parseLengthSpec(raw, fallback) { return Impl.parseLengthSpec(raw, fallback); }
    function isPercentLength(spec) { return Impl.isPercentLength(spec); }
    function resolveLengthSpec(spec, axisLength) { return Impl.resolveLengthSpec(spec, axisLength); }
    function formatLengthSpec(spec) { return Impl.formatLengthSpec(spec); }
    function cloneDeadZone(raw) { return Impl.cloneDeadZone(raw); }
    function cornerRadii(axes) { return Impl.cornerRadii(axes); }
    function presetById(id) { return Impl.presetById(id); }
    function listStylePresets() { return Impl.listStylePresets(); }
}
