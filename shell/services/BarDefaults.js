.pragma library

// D4c/D4f bar-level axes (bar-config.md). The truth lives on the
// [[bar.configs]] entry (flat keys next to id/name/lanes); this table is
// the defaults source and the single sentinel-resolution point.
//
// Iron rule (ROADMAP D4c/D4f): every default preserves the pre-D4c visual
// (Floating bar: 5px edgeMargin, Auto -1 sideMargin -> 5px, backplate on).
// Geometry axes default to the sentinel -1 ("auto"), which resolves to the
// derived baseline this file carries. A fresh config writes zero axes; an
// explicit value overrides exactly one thing. Key renames ride the
// configVersion chain (ConfigMigrations).

var WIDGET_STYLES = ["capsule", "fused", "flat"];
var CAPSULE_RADII = ["pill", "rounded", "px"];
var GROUP_COLORS = ["primaryContainer", "secondaryContainer", "tertiaryContainer", "surfaceContainerLowest", "surfaceContainerLow", "surfaceContainer", "surfaceContainerHigh", "surfaceContainerHighest", "layer1", "layer0", "transparent"];
var LENGTH_MODES = ["full", "fit"];
var SHELL_MODES = ["standard", "floating", "framed"];
var SCROLL_ACTIONS = ["brightness", "volume", "workspace", "content", "none"];
var CLICK_ACTIONS = ["none", "controlCenter", "dashboard", "launcher", "settings", "overview", "command"];

// Defaults table. Types are the storage truth: -1/"default" sentinels mean
// "follow the derived baseline", 1.0 scales are multipliers, colors are role
// names or #rrggbb hexes.
var DEFAULTS = {
    // Routing & layout
    position: "top",
    autoHide: false,
    screenList: [],
    // D4f atomic style & composition axes (replaces cornerStyle/borderless/showBackground)
    backplate: false,
    lanePill: true,
    tint: true,
    widgetStyle: "fused",
    capsuleRadius: "pill",
    widgetRadius: -1,
    groupColor: "layer1",
    // Bar morphology & frame/corner/shadow axes
    shellMode: "floating",
    frameThickness: 8,
    frameRadius: 12,
    outerCorners: true,
    shadowEnabled: false,
    shadowOpacity: 0.45,
    // Geometry & margins (edgeMargin 0 = edge-flush, > 0 = floating;
    // sideMargin -1 = Auto -> gapsOut on floating backplate, 0 otherwise).
    barThickness: 36,
    verticalThickness: 36,
    edgeMargin: 12,
    innerMargin: 0,
    sideMargin: 16,
    // D4c geometry axes (sentinel -1 = derived baseline).
    spacing: -1,
    innerPadding: -1,
    widgetPadding: -1,
    // Percent length: 0 keeps the full-width/sideMargin bar; a nonzero value
    // is the EACH-SIDE margin in percent of the screen (centered bar).
    sideMarginPercent: 0,
    lengthMode: "full",
    // Shape axes.
    squareCorners: false,
    radius: -1,
    // Content scaling & typography (multiplier over NexusStyle type scale / icon baseline;
    // empty fontFamily and -1 fontWeight inherit global Fonts.ui / Fonts.uiWeight).
    fontScale: 1.0,
    iconScale: 1.0,
    fontFamily: "",
    fontWeight: -1,
    // Bar overall opacity, blur, and surface (the bar's own background shell).
    barOpacity: 0.97,
    blurEnabled: false,
    surfaceColor: "default",
    surfaceTransparency: -1,
    // Bar surface border.
    borderEnabled: false,
    borderColor: "outlineVariant",
    borderOpacity: 1.0,
    borderThickness: 1,
    // Widget layer (the group capsule chrome & foreground text).
    widgetTransparency: 1.0,
    capsuleVerticalInset: 4,
    widgetTextColor: "default",
    widgetOutlineEnabled: false,
    widgetOutlineColor: "outline",
    widgetOutlineOpacity: 1.0,
    widgetOutlineThickness: 1,
    hoverHighlight: true,
    // Edge scroll actions & hints.
    leftScrollAction: "brightness",
    rightScrollAction: "volume",
    showScrollHints: true,
    reverseScroll: false,
    scrollWrap: true,
    // Empty-bar mouse button actions (D4i).
    middleClickAction: "none",
    middleClickCommand: [],
    rightClickAction: "none",
    rightClickCommand: [],
    // D4d behavior axes (bar-config.md D4d).
    nonExclusive: false,
    autoHideDelay: 0,
    autoShowDelay: 0,
    autoHideStrict: false,
    hideOnFullscreen: false,
    hideOnOverview: false,
    bleedInset: false,
    clickThrough: false,
    hoverPopouts: true,
    hoverPopoutDelay: 150,
    // D4h behavior additions (bar-config.md D4h). Every default is the
    // pre-D4h behavior: smart off, no reservation reveal, no super reveal,
    // no workspace-switch peek.
    autoHideSmart: false,
    pushWindows: false,
    superReveal: false,
    peekOnWorkspaceSwitch: false,
    // Per-lane overflow default ("auto" or "bar").
    leftOverflowMode: "auto",
    middleOverflowMode: "auto",
    rightOverflowMode: "auto"
};

// Axis keys that are NOT style/geometry (behavior or screen routing).
var BEHAVIOR_KEYS = [
    "position",
    "autoHide",
    "nonExclusive",
    "autoHideDelay",
    "autoShowDelay",
    "autoHideStrict",
    "autoHideSmart",
    "pushWindows",
    "superReveal",
    "peekOnWorkspaceSwitch",
    "hideOnFullscreen",
    "hideOnOverview",
    "bleedInset",
    "clickThrough",
    "hoverPopouts",
    "hoverPopoutDelay",
    "reverseScroll",
    "scrollWrap",
    "middleClickAction",
    "middleClickCommand",
    "rightClickAction",
    "rightClickCommand",
    "leftOverflowMode",
    "middleOverflowMode",
    "rightOverflowMode",
    "screenList"
];

// D4h internal behavior timings (bar-config.md D4h). Deliberately not axes:
// one cadence for every bar, no settings rows. The super delay carries over
// the bridge's historical 100ms; the peek cadence follows the noctalia
// show_on_workspace_switch reference (80ms debounce / 450ms stay).
var SUPER_REVEAL_DELAY_MS = 100;
var PEEK_DEBOUNCE_MS = 80;
var PEEK_STAY_MS = 450;

var LANE_OVERFLOW_MODES = ["auto", "bar"];

// Sentinel: the axis follows the derived baseline.
function isAuto(value) {
    return value === -1 || value === "default" || value === undefined || value === null;
}

// Pure geometric derivation of bar style flags from the atomic axes.
// Used by PersonalizationConfig (services/) and BarStyle.js (plugins/bar/).
function deriveStyle(axes, gapsOut) {
    const a = axes || DEFAULTS;
    const gap = gapsOut !== undefined ? gapsOut : 5;
    const rawMargin = typeof a.edgeMargin === "number" ? a.edgeMargin : DEFAULTS.edgeMargin;
    const backplate = typeof a.backplate === "boolean" ? a.backplate : DEFAULTS.backplate;
    const lanePill = typeof a.lanePill === "boolean" ? a.lanePill : DEFAULTS.lanePill;
    const tint = typeof a.tint === "boolean" ? a.tint : DEFAULTS.tint;
    const rawWidgetStyle = a.widgetStyle === "separate" ? "capsule" : a.widgetStyle;
    const widgetStyle = WIDGET_STYLES.indexOf(rawWidgetStyle) !== -1 ? rawWidgetStyle : DEFAULTS.widgetStyle;
    const capsuleRadius = CAPSULE_RADII.indexOf(a.capsuleRadius) !== -1 ? a.capsuleRadius : DEFAULTS.capsuleRadius;
    const groupColor = typeof a.groupColor === "string" && a.groupColor !== "" ? a.groupColor : DEFAULTS.groupColor;
    const squareCorners = a.squareCorners === true;
    let shellMode;
    if (a.shellMode === "framed")
        shellMode = "framed";
    else if (a.shellMode === "standard")
        shellMode = "standard";
    else if (a.shellMode === "floating")
        shellMode = "floating";
    else
        shellMode = rawMargin > 0 ? "floating" : "standard";
    const isFramed = shellMode === "framed";
    const isStandard = shellMode === "standard";
    const outerCorners = a.outerCorners !== false;
    const shadowEnabled = a.shadowEnabled === true;
    const isFloating = shellMode === "floating" && (a.shellMode === "floating" || rawMargin > 0);
    const edgeMargin = (isFramed || isStandard) ? 0 : (rawMargin > 0 ? rawMargin : 8);
    const isEdgeFlush = !isFloating;
    const isLaneHug = !isFramed && lanePill && !backplate && isEdgeFlush;
    const isCapsule = widgetStyle === "capsule";
    const isFused = widgetStyle === "fused";
    const isSeparated = isCapsule;
    const isFlat = widgetStyle === "flat";
    const isTransparent = groupColor === "transparent";
    const isSegmented = isFused && a.widgetOutlineEnabled === true && !isTransparent && !tint;
    const hoverHighlight = a.hoverHighlight !== false;
    return {
        shellMode: shellMode,
        isFramed: isFramed,
        isStandard: isStandard,
        outerCorners: outerCorners,
        shadowEnabled: shadowEnabled,
        backplate: isFramed ? true : backplate,
        lanePill: isFramed ? false : lanePill,
        tint: tint,
        widgetStyle: widgetStyle,
        capsuleRadius: capsuleRadius,
        groupColor: groupColor,
        squareCorners: squareCorners,
        hoverHighlight: hoverHighlight,
        edgeMargin: edgeMargin,
        gapsOut: gap,
        isFloating: isFloating,
        isEdgeFlush: isEdgeFlush,
        isLaneHug: isLaneHug,
        isCapsule: isCapsule,
        isFused: isFused,
        isSeparated: isSeparated,
        isFlat: isFlat,
        isTransparent: isTransparent,
        isSegmented: isSegmented
    };
}

// D-8: Only edge-hugging lane pills keep the +4 boost for their internal
// outward RoundCorner decorators. Islands (-6) and Panel (+4) retired;
// Float's edge gap lives directly in edgeMargin/sideMargin (no double boost).
function styleBoost(style) {
    return style && style.isLaneHug ? 4 : 0;
}

function resolvedSideMargin(axes, style, gapsOut) {
    const value = axes ? axes.sideMargin : undefined;
    if (!isAuto(value))
        return value;
    const s = style || deriveStyle(axes, gapsOut);
    return (s.backplate && s.isFloating) ? s.gapsOut : 0;
}

// Widget-to-widget spacing inside a lane.
function spacingBaseline(style) {
    if (style.isFlat && style.isTransparent)
        return style.vertical ? -4 : -7;
    if (style.isCapsule)
        return 6;
    if (style.isSegmented)
        return style.squareCorners ? 3 : (style.vertical ? -2 : -1);
    if (style.lanePill)
        return 4;
    if (style.squareCorners)
        return 4;
    return 2;
}

// Lane inset from the bar ends.
function innerPaddingBaseline(style) {
    if (style.isLaneHug)
        return 0;
    if (style.lanePill)
        return style.gapsOut;
    if (style.isFloating || style.squareCorners)
        return 4;
    return 8;
}

// Capsule internal horizontal padding.
function widgetPaddingBaseline(style, paintMaterialPill) {
    if (style && style.lanePill && paintMaterialPill === false)
        return 0;
    if (style && style.isFlat)
        return 4;
    return 6;
}

function resolvedSpacing(axes, style) {
    const value = axes ? axes.spacing : undefined;
    return isAuto(value) ? spacingBaseline(style) : value;
}

function resolvedInnerPadding(axes, style) {
    const value = axes ? axes.innerPadding : undefined;
    return isAuto(value) ? innerPaddingBaseline(style) : value;
}

function resolvedWidgetPadding(axes, style, paintMaterialPill) {
    const value = axes ? axes.widgetPadding : undefined;
    return isAuto(value) ? widgetPaddingBaseline(style, paintMaterialPill) : value;
}

// Corner resolution: explicit radius wins, squareCorners flattens, -1 keeps styleRadius.
function resolvedRadius(axes, styleRadius) {
    if (axes && !isAuto(axes.radius))
        return axes.radius;
    if (axes && axes.squareCorners === true)
        return 0;
    return styleRadius;
}

function capsuleFullRadius(style, height, panelRadius, customRadius) {
    const mode = style ? style.capsuleRadius : "pill";
    if (mode === "rounded")
        return panelRadius;
    if (mode === "px")
        return customRadius >= 0 ? customRadius : 8;
    return height / 2;
}

function capsuleMidRadius(style, unsharpenmore, panelRadius, customRadius) {
    if (!style)
        return unsharpenmore;
    if (style.isSegmented)
        return 0;
    if (style.capsuleRadius === "rounded")
        return style.squareCorners ? panelRadius : unsharpenmore;
    if (style.capsuleRadius === "px")
        return customRadius >= 0 ? customRadius : 8;
    return customRadius >= 0 ? customRadius : unsharpenmore;
}

function isCustomColor(value) {
    return typeof value === "string" && /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(value);
}
