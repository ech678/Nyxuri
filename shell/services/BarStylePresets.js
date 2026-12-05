.pragma library

// D4f bar appearance starter presets ("外形起点"): replaces the retired
// cornerStyle 0..5 enum as write-only axis recipes (D-7). Applying a preset
// writes only its style/edge axes onto the bar entry and never persists a
// preset name; the UI highlights whichever recipe matches the live axes.
// D4i extends the starter set with Nyxuri Default + Noctalia-inspired shapes
// while keeping the original 6 recipes verbatim so every prior look stays
// 1-click reproducible.

var ORDER = ["hug", "floating", "islands", "material", "materialHug", "panel"];
var EXTENDED_ORDER = ["nyxuri", "noctaliaSimple", "noctaliaFloating", "noctaliaFramed", "noctaliaMinimal"];
var ALL_ORDER = ORDER.concat(EXTENDED_ORDER);

var PRESETS = {
    nyxuri: {
        shellMode: "auto",
        backplate: false,
        lanePill: true,
        tint: true,
        widgetStyle: "fused",
        edgeMargin: 12,
        sideMargin: 16,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer1"
    },
    hug: {
        shellMode: "auto",
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 0,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer1"
    },
    floating: {
        shellMode: "auto",
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 5,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer1"
    },
    islands: {
        shellMode: "auto",
        backplate: false,
        lanePill: false,
        tint: false,
        edgeMargin: 0,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer0"
    },
    material: {
        shellMode: "auto",
        backplate: false,
        lanePill: true,
        tint: true,
        edgeMargin: 5,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer1"
    },
    materialHug: {
        shellMode: "auto",
        backplate: false,
        lanePill: true,
        tint: true,
        edgeMargin: 0,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "layer1"
    },
    panel: {
        shellMode: "auto",
        backplate: true,
        lanePill: false,
        tint: false,
        edgeMargin: 0,
        squareCorners: true,
        capsuleRadius: "rounded",
        groupColor: "layer1"
    },
    noctaliaSimple: {
        shellMode: "auto",
        backplate: true,
        lanePill: false,
        tint: false,
        widgetStyle: "separate",
        edgeMargin: 0,
        sideMargin: 0,
        outerCorners: true,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "surfaceContainerHigh"
    },
    noctaliaFloating: {
        shellMode: "auto",
        backplate: true,
        lanePill: false,
        tint: false,
        widgetStyle: "separate",
        edgeMargin: 6,
        sideMargin: 6,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "surfaceContainerHigh"
    },
    noctaliaFramed: {
        shellMode: "framed",
        backplate: true,
        lanePill: false,
        tint: false,
        widgetStyle: "separate",
        edgeMargin: 0,
        sideMargin: 0,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "surfaceContainerHigh"
    },
    noctaliaMinimal: {
        shellMode: "auto",
        backplate: false,
        lanePill: false,
        tint: false,
        widgetStyle: "flat",
        edgeMargin: 4,
        sideMargin: 8,
        squareCorners: false,
        capsuleRadius: "pill",
        groupColor: "transparent"
    }
};

function values(key) {
    const preset = PRESETS[key];
    return preset ? Object.assign({}, preset) : null;
}

function currentPreset(axes) {
    if (!axes)
        return "";
    for (let i = 0; i < ALL_ORDER.length; i += 1) {
        const key = ALL_ORDER[i];
        const preset = PRESETS[key];
        let matched = true;
        for (const prop in preset) {
            if (axes[prop] !== preset[prop]) {
                matched = false;
                break;
            }
        }
        if (matched)
            return key;
    }
    return "";
}
