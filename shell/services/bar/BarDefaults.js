.pragma library

// Orthogonal bar axis schema aligned with Noctalia v5.8.0 (bar-config.md).
// Truth lives on each [[bar.configs]] entry (plus sparse monitorOverrides).
// Factory defaults preserve Nyxuri's current floating 3-section tinted-pill visual
// verbatim, with zero legacy mode locks or -1 geometry sentinels.

var LAYERS = ["top", "overlay", "auto"];
var CAPSULE_JOINS = ["separate", "fused"];
var DEAD_ZONE_SCROLL_MODES = ["split", "unified"];
var SCROLL_ACTIONS = ["brightness", "volume", "workspace", "content", "none"];
var LANE_OVERFLOW_MODES = ["auto", "bar"];

var DEFAULT_DEAD_ZONE = {
    clickThrough: false,
    scrollMode: "split",
    leftScrollAction: "brightness",
    rightScrollAction: "volume",
    showScrollHints: true,
    reverseScroll: false,
    scrollWrap: true,
    actions: {}
};

// Defaults table. Geometry uses real logical pixel values (no -1 sentinels).
// marginEnds supports LengthSpec: integer px (0..600) or percentage string ("0%".."49%").
// capsuleRadius: null = automatic full pill (capsuleCross / 2); 0..80 = explicit px.
// fontWeight: -1 = inherit global Fonts.uiWeight.
var DEFAULTS = {
    // Routing, layer & space reservation
    position: "top",
    layer: "top",
    reserveSpace: true,
    autoHide: false,
    autoHideSmart: false,
    autoHideDelay: 0,
    autoShowDelay: 0,
    autoHideStrict: false,
    autoHideReserveSpace: false,
    superReveal: false,
    peekOnWorkspaceSwitch: false,
    hideOnFullscreen: false,
    hideOnOverview: false,
    screenList: [],

    // Geometry & margins
    thickness: 36,
    marginEdge: 12,
    marginEnds: 16,
    marginOppositeEdge: 0,
    fitContent: false,
    padding: 5,
    widgetSpacing: 4,

    // Scale & typography (Noctalia 2-scale model: effective font = scale * fontScale)
    scale: 1.0,
    fontScale: 1.0,
    fontFamily: "",
    fontWeight: -1,

    // Bar canvas, corners & effects
    splitSections: true,
    backgroundOpacity: 0.97,
    surfaceColor: "default",
    blurEnabled: false,
    shadow: false,
    shadowOpacity: 0.45,
    radius: 16,
    radiusTopLeft: 16,
    radiusTopRight: 16,
    radiusBottomLeft: 16,
    radiusBottomRight: 16,
    concaveEdgeCorners: true,
    border: "outlineVariant",
    borderWidth: 0,
    screenFrame: false,
    frameThickness: 8,
    frameRadius: 12,
    bleedInset: false,

    // Widget capsules (Noctalia v5 + additive Nyxuri fusion & M3 tint)
    capsule: true,
    capsuleJoin: "fused",
    capsuleTint: true,
    capsuleThickness: 0.78,
    capsuleRadius: null,
    capsuleFill: "layer1",
    capsuleForeground: "",
    capsuleBorder: "",
    capsuleBorderWidth: 1.0,
    capsulePadding: 6,
    capsuleOpacity: 1.0,
    widgetColor: "",
    widgetIconColor: "",
    hoverHighlight: true,
    showTooltip: true,
    hoverPopouts: true,
    hoverPopoutDelay: 150,

    // Dead zone & bar-wide widget gesture overrides
    deadZone: {
        clickThrough: false,
        scrollMode: "split",
        leftScrollAction: "brightness",
        rightScrollAction: "volume",
        showScrollHints: true,
        reverseScroll: false,
        scrollWrap: true,
        actions: {}
    },
    actions: {},

    // Per-lane overflow default ("auto" or "bar")
    leftOverflowMode: "auto",
    middleOverflowMode: "auto",
    rightOverflowMode: "auto"
};

// Non-destructive one-click style recipes.
var STYLE_PRESETS = {
    nyxuriDefault: {
        id: "nyxuriDefault",
        axes: {
            splitSections: true,
            backgroundOpacity: 0.97,
            surfaceColor: "default",
            blurEnabled: false,
            shadow: false,
            shadowOpacity: 0.45,
            radius: 16,
            radiusTopLeft: 16,
            radiusTopRight: 16,
            radiusBottomLeft: 16,
            radiusBottomRight: 16,
            concaveEdgeCorners: true,
            border: "outlineVariant",
            borderWidth: 0,
            screenFrame: false,
            marginEdge: 12,
            marginEnds: 16,
            marginOppositeEdge: 0,
            fitContent: false,
            thickness: 36,
            padding: 5,
            widgetSpacing: 4,
            capsule: true,
            capsuleJoin: "fused",
            capsuleTint: true,
            capsuleThickness: 0.78,
            capsuleRadius: null,
            capsuleFill: "layer1",
            capsuleForeground: "",
            capsuleBorder: "",
            capsuleBorderWidth: 1.0,
            capsulePadding: 6,
            capsuleOpacity: 1.0
        }
    },
    noctaliaMinimal: {
        id: "noctaliaMinimal",
        axes: {
            splitSections: false,
            backgroundOpacity: 1.0,
            surfaceColor: "default",
            blurEnabled: true,
            shadow: true,
            shadowOpacity: 0.35,
            radius: 12,
            radiusTopLeft: 12,
            radiusTopRight: 12,
            radiusBottomLeft: 12,
            radiusBottomRight: 12,
            concaveEdgeCorners: false,
            border: "outlineVariant",
            borderWidth: 0,
            screenFrame: false,
            marginEdge: 10,
            marginEnds: 180,
            marginOppositeEdge: 0,
            fitContent: false,
            thickness: 34,
            padding: 14,
            widgetSpacing: 6,
            capsule: false,
            capsuleJoin: "separate",
            capsuleTint: false,
            capsuleThickness: 0.76,
            capsuleRadius: null,
            capsuleFill: "surfaceContainer",
            capsuleForeground: "",
            capsuleBorder: "",
            capsuleBorderWidth: 1.0,
            capsulePadding: 6,
            capsuleOpacity: 1.0
        }
    },
    noctaliaFlushConcave: {
        id: "noctaliaFlushConcave",
        axes: {
            splitSections: false,
            backgroundOpacity: 1.0,
            surfaceColor: "default",
            blurEnabled: false,
            shadow: false,
            shadowOpacity: 0.35,
            radius: 16,
            radiusTopLeft: 16,
            radiusTopRight: 16,
            radiusBottomLeft: 16,
            radiusBottomRight: 16,
            concaveEdgeCorners: true,
            border: "outlineVariant",
            borderWidth: 0,
            screenFrame: false,
            marginEdge: 0,
            marginEnds: 0,
            marginOppositeEdge: 0,
            fitContent: false,
            thickness: 34,
            padding: 10,
            widgetSpacing: 6,
            capsule: true,
            capsuleJoin: "separate",
            capsuleTint: false,
            capsuleThickness: 0.76,
            capsuleRadius: null,
            capsuleFill: "surfaceContainer",
            capsuleForeground: "",
            capsuleBorder: "",
            capsuleBorderWidth: 1.0,
            capsulePadding: 6,
            capsuleOpacity: 1.0
        }
    }
};

var BEHAVIOR_KEYS = [
    "position",
    "layer",
    "reserveSpace",
    "autoHide",
    "autoHideSmart",
    "autoHideDelay",
    "autoShowDelay",
    "autoHideStrict",
    "autoHideReserveSpace",
    "superReveal",
    "peekOnWorkspaceSwitch",
    "hideOnFullscreen",
    "hideOnOverview",
    "bleedInset",
    "hoverPopouts",
    "hoverPopoutDelay",
    "deadZone",
    "actions",
    "leftOverflowMode",
    "middleOverflowMode",
    "rightOverflowMode",
    "screenList"
];

var SUPER_REVEAL_DELAY_MS = 100;
var PEEK_DEBOUNCE_MS = 80;
var PEEK_STAY_MS = 450;

function isCustomColor(value) {
    return typeof value === "string" && /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(value);
}

// LengthSpec helpers (Noctalia v5 LengthSpec parity): integer px or "N%".
function parseLengthSpec(raw, fallback) {
    const fb = fallback !== undefined ? fallback : 0;
    if (typeof raw === "number" && isFinite(raw))
        return Math.max(0, Math.min(600, Math.round(raw)));
    if (typeof raw === "string") {
        const trimmed = raw.trim();
        const pct = /^([0-9]+(?:\.[0-9]+)?)%$/.exec(trimmed);
        if (pct) {
            const val = Math.max(0, Math.min(49, Math.round(Number(pct[1]))));
            return val + "%";
        }
        const pxMatch = /^([0-9]+(?:\.[0-9]+)?)px$/i.exec(trimmed);
        if (pxMatch)
            return Math.max(0, Math.min(600, Math.round(Number(pxMatch[1]))));
        const num = Number(trimmed);
        if (trimmed !== "" && isFinite(num))
            return Math.max(0, Math.min(600, Math.round(num)));
    }
    return fb;
}

function isPercentLength(spec) {
    return typeof spec === "string" && /^[0-9]+%$/.test(spec.trim());
}

function resolveLengthSpec(spec, axisLength) {
    const parsed = parseLengthSpec(spec, 0);
    if (typeof parsed === "string") {
        const pct = Number(parsed.slice(0, -1));
        const span = Number(axisLength);
        if (!isFinite(pct) || !isFinite(span) || span <= 0)
            return 0;
        return Math.max(0, Math.round(span * pct / 100));
    }
    return parsed;
}

function formatLengthSpec(spec) {
    const parsed = parseLengthSpec(spec, 0);
    return typeof parsed === "string" ? parsed : (parsed + " px");
}

function cloneDeadZone(raw) {
    const src = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const actions = {};
    if (src.actions && typeof src.actions === "object" && !Array.isArray(src.actions)) {
        Object.keys(src.actions).forEach(k => {
            actions[k] = src.actions[k];
        });
    }
    return {
        clickThrough: src.clickThrough === true,
        scrollMode: DEAD_ZONE_SCROLL_MODES.indexOf(src.scrollMode) !== -1 ? src.scrollMode : DEFAULT_DEAD_ZONE.scrollMode,
        leftScrollAction: SCROLL_ACTIONS.indexOf(src.leftScrollAction) !== -1 ? src.leftScrollAction : DEFAULT_DEAD_ZONE.leftScrollAction,
        rightScrollAction: SCROLL_ACTIONS.indexOf(src.rightScrollAction) !== -1 ? src.rightScrollAction : DEFAULT_DEAD_ZONE.rightScrollAction,
        showScrollHints: src.showScrollHints !== false,
        reverseScroll: src.reverseScroll === true,
        scrollWrap: src.scrollWrap !== false,
        actions: actions
    };
}

function cornerRadii(axes) {
    const a = axes || DEFAULTS;
    const master = typeof a.radius === "number" && isFinite(a.radius) ? Math.max(0, Math.min(80, Math.round(a.radius))) : DEFAULTS.radius;
    const pick = v => (typeof v === "number" && isFinite(v)) ? Math.max(0, Math.min(80, Math.round(v))) : master;
    return {
        tl: pick(a.radiusTopLeft),
        tr: pick(a.radiusTopRight),
        bl: pick(a.radiusBottomLeft),
        br: pick(a.radiusBottomRight)
    };
}

function presetById(id) {
    return STYLE_PRESETS[id] || null;
}

function listStylePresets() {
    return [
        STYLE_PRESETS.nyxuriDefault,
        STYLE_PRESETS.noctaliaMinimal,
        STYLE_PRESETS.noctaliaFlushConcave
    ];
}
