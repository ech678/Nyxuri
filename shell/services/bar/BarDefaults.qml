pragma Singleton

import QtQuick
import Quickshell
import "BarDefaults.js" as Impl

// Thin singleton facade over BarDefaults.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var widgetStyles: Impl.WIDGET_STYLES
    readonly property var capsuleRadii: Impl.CAPSULE_RADII
    readonly property var groupColors: Impl.GROUP_COLORS
    readonly property var lengthModes: Impl.LENGTH_MODES
    readonly property var shellModes: Impl.SHELL_MODES
    readonly property var scrollActions: Impl.SCROLL_ACTIONS
    readonly property var clickActions: Impl.CLICK_ACTIONS
    readonly property var defaults: Impl.DEFAULTS
    readonly property var behaviorKeys: Impl.BEHAVIOR_KEYS
    readonly property var superRevealDelayMs: Impl.SUPER_REVEAL_DELAY_MS
    readonly property var peekDebounceMs: Impl.PEEK_DEBOUNCE_MS
    readonly property var peekStayMs: Impl.PEEK_STAY_MS
    readonly property var laneOverflowModes: Impl.LANE_OVERFLOW_MODES
    function isAuto(value) { return Impl.isAuto(value); }
    function deriveStyle(axes, gapsOut) { return Impl.deriveStyle(axes, gapsOut); }
    function styleBoost(style) { return Impl.styleBoost(style); }
    function resolvedSideMargin(axes, style, gapsOut) { return Impl.resolvedSideMargin(axes, style, gapsOut); }
    function spacingBaseline(style) { return Impl.spacingBaseline(style); }
    function innerPaddingBaseline(style) { return Impl.innerPaddingBaseline(style); }
    function widgetPaddingBaseline(style, paintMaterialPill) { return Impl.widgetPaddingBaseline(style, paintMaterialPill); }
    function resolvedSpacing(axes, style) { return Impl.resolvedSpacing(axes, style); }
    function resolvedInnerPadding(axes, style) { return Impl.resolvedInnerPadding(axes, style); }
    function resolvedWidgetPadding(axes, style, paintMaterialPill) { return Impl.resolvedWidgetPadding(axes, style, paintMaterialPill); }
    function resolvedRadius(axes, styleRadius) { return Impl.resolvedRadius(axes, styleRadius); }
    function capsuleFullRadius(style, height, panelRadius, customRadius) { return Impl.capsuleFullRadius(style, height, panelRadius, customRadius); }
    function capsuleMidRadius(style, unsharpenmore, panelRadius, customRadius) { return Impl.capsuleMidRadius(style, unsharpenmore, panelRadius, customRadius); }
    function isCustomColor(value) { return Impl.isCustomColor(value); }
}
