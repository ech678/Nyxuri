.pragma library

.import "../../../../services/bar/BarDefaults.js" as BarDefaults
.import "BarCornerShape.js" as BarCornerShape

// Pure orthogonal bar style projection (Noctalia v5 aligned).
// Every flag derives directly from independent physical axes — zero mode locks.

function resolve(axes, env) {
    const a = axes || BarDefaults.DEFAULTS;
    const e = env || {};
    const marginEndsPx = e.marginEndsPx !== undefined ? e.marginEndsPx : BarDefaults.resolveLengthSpec(a.marginEnds, e.axisLength || 0);
    const rawOpacity = typeof a.backgroundOpacity === "number" ? a.backgroundOpacity : BarDefaults.DEFAULTS.backgroundOpacity;
    const bgOpacity = (typeof e.resolvedOpacity === "number" && isFinite(e.resolvedOpacity))
        ? Math.max(0, Math.min(1, e.resolvedOpacity))
        : (rawOpacity < 0 ? 1.0 : Math.max(0, Math.min(1, rawOpacity)));
    const hasSurface = bgOpacity > 0 && String(a.surfaceColor || "") !== "transparent";
    const splitSections = a.splitSections === true;
    const isFramed = a.screenFrame === true;
    const marginEdge = Math.max(0, Number(a.marginEdge) || 0);
    const isEdgeFlush = marginEdge === 0;
    const isFloating = marginEdge > 0 && !isFramed;
    const capsuleEnabled = a.capsule !== false;
    const capsuleJoin = a.capsuleJoin === "separate" ? "separate" : "fused";
    const capsuleTint = a.capsuleTint !== false;
    const concave = BarCornerShape.compute(a, marginEndsPx, bgOpacity);
    const isContinuous = hasSurface && !splitSections && !isFramed;
    const isSectionPills = hasSurface && splitSections && !isFramed;
    const isSectionHug = isSectionPills && isEdgeFlush && concave.mode === "sectionHug";
    const rawBorderW = Math.max(0, Number(a.borderWidth) || 0);

    return {
        hasSurface: hasSurface,
        backgroundOpacity: bgOpacity,
        splitSections: splitSections,
        isFramed: isFramed,
        isContinuous: isContinuous,
        isSectionPills: isSectionPills,
        islandTransparent: isSectionPills,
        isSectionHug: isSectionHug,
        isFloating: isFloating,
        isEdgeFlush: isEdgeFlush,
        shadowEnabled: a.shadow === true,
        shadowOpacity: typeof a.shadowOpacity === "number" ? Math.max(0, Math.min(1, a.shadowOpacity)) : BarDefaults.DEFAULTS.shadowOpacity,
        borderWidth: rawBorderW,
        borderColor: String(a.border || "outlineVariant"),
        capsuleEnabled: capsuleEnabled,
        capsuleJoin: capsuleJoin,
        capsuleFused: capsuleEnabled && capsuleJoin === "fused",
        capsuleSeparated: capsuleEnabled && capsuleJoin === "separate",
        capsuleTint: capsuleTint,
        capsuleFlat: !capsuleEnabled,
        capsuleFill: String(a.capsuleFill || "layer1"),
        capsuleOpacity: typeof a.capsuleOpacity === "number" ? Math.max(0, Math.min(1, a.capsuleOpacity)) : 1.0,
        capsuleBorder: String(a.capsuleBorder || ""),
        capsuleBorderWidth: Math.max(0, Number(a.capsuleBorderWidth ?? 1.0)),
        capsulePadding: Math.max(0, Number(a.capsulePadding ?? BarDefaults.DEFAULTS.capsulePadding)),
        capsuleThickness: Math.max(0.1, Math.min(1.0, Number(a.capsuleThickness ?? BarDefaults.DEFAULTS.capsuleThickness))),
        capsuleRadius: (typeof a.capsuleRadius === "number" && isFinite(a.capsuleRadius) && a.capsuleRadius >= 0) ? a.capsuleRadius : null,
        concave: concave,
        convexRadii: concave.convexRadii,
        concaveRadii: concave.concaveRadii,
        radii: concave.convexRadii,
        marginEndsPx: marginEndsPx,
        showBackplateFill: isContinuous,
        showSectionPills: isSectionPills,
        showScreenDecorators: concave.mode === "inner" || concave.mode === "screenFlare"
    };
}

function isTinted(axes) {
    return !!(axes && axes.capsuleTint !== false);
}
