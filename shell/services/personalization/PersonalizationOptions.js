.pragma library

.import "../../commons/lib/SidebarPolicy.js" as SidebarPolicy

var fillModes = [
    { value: "Stretch", label: "Stretch" },
    { value: "Fit", label: "Fit" },
    { value: "Fill", label: "Fill" },
    { value: "Tile", label: "Tile" },
    { value: "TileVertically", label: "Tile vertically" },
    { value: "TileHorizontally", label: "Tile horizontally" },
    { value: "Pad", label: "Cover" }
];

var desktopFillModes = fillModes.concat([
    { value: "panorama", label: "Panorama" }
]);

var transitionTypes = [
    { value: "random", label: "Random" },
    { value: "none", label: "None" },
    { value: "fade", label: "Crossfade" },
    { value: "wipe", label: "Wipe" },
    { value: "disc", label: "Disc" },
    { value: "stripes", label: "Stripes" },
    { value: "iris bloom", label: "Iris bloom" },
    { value: "pixelate", label: "Pixelate" },
    { value: "portal", label: "Portal" }
];

var transitionEasingModes = [
    { value: "linear", label: "Linear" },
    { value: "quad", label: "Quadratic" },
    { value: "cubic", label: "Cubic" },
    { value: "quart", label: "Quartic" },
    { value: "quint", label: "Quintic" },
    { value: "sine", label: "Sine" },
    { value: "expo", label: "Exponential" },
    { value: "circ", label: "Circular" },
    { value: "customBezier", label: "Custom Bézier" }
];

var baseTransitions = ["fade", "wipe", "disc", "stripes", "iris bloom", "pixelate", "portal"];

var matugenSchemes = [
    { value: "scheme-tonal-spot", label: "Tonal spot" },
    { value: "scheme-vibrant", label: "Vibrant" },
    { value: "scheme-content", label: "Content" },
    { value: "scheme-expressive", label: "Expressive" },
    { value: "scheme-fidelity", label: "Fidelity" },
    { value: "scheme-fruit-salad", label: "Fruit salad" },
    { value: "scheme-monochrome", label: "Monochrome" },
    { value: "scheme-neutral", label: "Neutral" },
    { value: "scheme-rainbow", label: "Rainbow" }
];

var edgePositions = [
    { value: "top", label: "Top", icon: "arrow_upward" },
    { value: "left", label: "Left", icon: "arrow_back" },
    { value: "bottom", label: "Bottom", icon: "arrow_downward" },
    { value: "right", label: "Right", icon: "arrow_forward" }
];

var lockScreenStyles = [
    { value: "default", label: "default" },
    { value: "caelestia", label: "caelestia" }
];

var lyricSources = [
    { value: "kugou", label: "Kugou (word timing)" },
    { value: "lrclib", label: "LRCLIB only" }
];

var lyricSecondaryModes = [
    { value: "auto", label: "Auto (prefer translation)" },
    { value: "translation", label: "Translation only" },
    { value: "romaji", label: "Romaji only" }
];

// D4e e5: the island's five appearance axes live on the singleton "island"
// lane entry overrides (BarWidgetDefaults.DEFAULTS.island); these readonly
// views project from there so IslandPage/HorizontalClockPage/probes keep
// reading one source of truth.
var islandSatelliteOptions = [
    { value: "clock", label: "Clock", icon: "schedule" },
    { value: "weather", label: "Weather", icon: "partly_cloudy_day" },
    { value: "none", label: "None", icon: "block" }
];

// B-10: the island media face unfreezes the end4 control set — playback
// buttons plus a visualizer style. end4 defaults: controls off, dots;
// cava runs only while the media face is visible and playing.
var islandBadgeModeOptions = [
    { value: "inline", label: "Inline icon" },
    { value: "detached", label: "Detached badge" },
    { value: "none", label: "Hidden" }
];

var barWidgetStyleOptions = [
    { value: "capsule", label: "Capsule" },
    { value: "fused", label: "Fused" },
    { value: "flat", label: "Flat" }
];

var barCapsuleRadiusOptions = [
    { value: "pill", label: "Pill" },
    { value: "rounded", label: "Rounded" },
    { value: "px", label: "Custom" }
];

var barGroupColorOptions = [
    { value: "primaryContainer", label: "Primary container" },
    { value: "secondaryContainer", label: "Secondary container" },
    { value: "tertiaryContainer", label: "Tertiary container" },
    { value: "surfaceContainerLow", label: "Surface container low" },
    { value: "surfaceContainer", label: "Surface container" },
    { value: "surfaceContainerHigh", label: "Surface container high" },
    { value: "surfaceContainerHighest", label: "Surface container highest" },
    { value: "layer1", label: "Surface layer" },
    { value: "layer0", label: "Background" },
    { value: "transparent", label: "Transparent" }
];

var defaultBarLayoutLeft = ["workspaces", "media"];
// B3-1: the island is a first-class middle widget, not a reserved gap.
var defaultBarLayoutMiddle = ["island"];
var defaultBarLayoutRight = ["tray",
    {
        id: "capsuleGroup",
        members: [
            { id: "volume", displayMode: "onhover" },
            { id: "microphone", displayMode: "onhover" },
            "keyboardLayout",
            { id: "network", displayMode: "onhover" },
            { id: "bluetooth", displayMode: "onhover" },
            { id: "notificationHistory", displayMode: "onhover" }
        ]
    },
    "powerButton"];

// D4g 批四 (D-9): a rail is not a rotated bar, so it carries its own
// default lane set. Zone names stay storage-named (left = track start,
// middle = centered, right = track end).
var defaultRailLayoutLeft = ["launcherButton", "workspaces"];
var defaultRailLayoutMiddle = ["island"];
var defaultRailLayoutRight = ["tray",
    {
        id: "capsuleGroup",
        members: [
            { id: "volume", displayMode: "onhover" },
            { id: "microphone", displayMode: "onhover" },
            "keyboardLayout",
            { id: "network", displayMode: "onhover" },
            { id: "bluetooth", displayMode: "onhover" },
            { id: "notificationHistory", displayMode: "onhover" }
        ]
    },
    "powerButton"];

var horizontalClockAxisDefaults = {
    wght: 900,
    wdth: 85,
    opsz: 18,
    GRAD: 0,
    ROND: 25,
    slnt: 0
};

var horizontalClockAxisMinimums = {
    wght: 1,
    wdth: 25,
    opsz: 6,
    GRAD: 0,
    ROND: 0,
    slnt: -10
};

var horizontalClockAxisMaximums = {
    wght: 1000,
    wdth: 151,
    opsz: 144,
    GRAD: 100,
    ROND: 100,
    slnt: 0
};

var horizontalClockDigitDefaults = {
    separator: { x: 0, y: 0, rotation: 0, colorRole: "primary", customColor: "" },
    h0: { x: 0, y: -2, rotation: -3, colorRole: "inversePrimary", customColor: "" },
    h1: { x: 0, y: 1, rotation: 3, colorRole: "primary", customColor: "" },
    m0: { x: 0, y: -1, rotation: -2, colorRole: "inversePrimary", customColor: "" },
    m1: { x: 0, y: 1, rotation: 2, colorRole: "primary", customColor: "" },
    ap: { x: 1, y: -2, rotation: -2, colorRole: "inversePrimary", customColor: "" },
    periodM: { x: 1, y: 1, rotation: 2, colorRole: "primary", customColor: "" }
};

var defaultSidebarPositions = SidebarPolicy.restoredPositions({});

var hotCornerIds = ["top-left", "top-right", "bottom-left", "bottom-right"];

var defaultHotCornerActions = {
    "top-left": "overview",
    "top-right": "disabled",
    "bottom-left": "disabled",
    "bottom-right": "disabled"
};
