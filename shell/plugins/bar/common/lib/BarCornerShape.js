// Fork & Trim: references/noctalia/src/shell/bar/bar_corner_shape.h
// SPDX-License-Identifier: MIT
//
// Computes bar corner radii and concave edge transitions from orthogonal axes:
// - mode "none": floating bar, screenFrame, opaque surface off, or concave off
// - mode "sectionHug": splitSections + marginEdge === 0 (outer section pills hug screen edge)
// - mode "inner": continuous + marginEdge === 0 + marginEndsPx === 0 (inner-edge concave notches)
// - mode "screenFlare": continuous + marginEdge === 0 + marginEndsPx > 0 (screen-edge concave ears)

.pragma library

.import "../../../../services/bar/BarDefaults.js" as BarDefaults

function innerEdgeCorners(position) {
    if (position === "bottom")
        return { topLeft: true, topRight: true, bottomLeft: false, bottomRight: false };
    if (position === "left")
        return { topLeft: false, topRight: true, bottomLeft: false, bottomRight: true };
    if (position === "right")
        return { topLeft: true, topRight: false, bottomLeft: true, bottomRight: false };
    return { topLeft: false, topRight: false, bottomLeft: true, bottomRight: true };
}

function compute(axes, marginEndsPx, resolvedOpacity) {
    const a = axes || BarDefaults.DEFAULTS;
    const position = a.position || "top";
    const thickness = Math.max(10, Number(a.thickness) || BarDefaults.DEFAULTS.thickness);
    const marginEdge = Math.max(0, Number(a.marginEdge) || 0);
    const rawBgOpacity = typeof a.backgroundOpacity === "number" ? a.backgroundOpacity : BarDefaults.DEFAULTS.backgroundOpacity;
    const bgOpacity = (typeof resolvedOpacity === "number" && isFinite(resolvedOpacity))
        ? resolvedOpacity
        : (rawBgOpacity < 0 ? 1.0 : rawBgOpacity);
    const splitSections = a.splitSections === true;
    const screenFrame = a.screenFrame === true;
    const concaveEnabled = a.concaveEdgeCorners !== false;
    const rawRadii = BarDefaults.cornerRadii(a);
    const endRoom = Math.max(0, Math.round(Number(marginEndsPx) || 0));

    const capHalf = v => Math.min(thickness * 0.5, Math.max(0, v));
    const isFitContent = a.fitContent === true;
    const flareRoom = (isFitContent && endRoom === 0) ? thickness * 0.5 : endRoom;
    const capFlare = v => Math.min(capHalf(v), flareRoom);

    const rawCopy = { tl: rawRadii.tl, tr: rawRadii.tr, br: rawRadii.br, bl: rawRadii.bl };
    const zeroRadii = { tl: 0, tr: 0, br: 0, bl: 0 };
    const base = {
        mode: "none",
        corners: { tl: "convex", tr: "convex", br: "convex", bl: "convex" },
        convexRadii: rawCopy,
        concaveRadii: zeroRadii,
        radii: rawCopy,
        innerBulge: 0,
        flareStart: 0,
        flareEnd: 0,
        hugRadius: 0
    };

    if (!concaveEnabled || marginEdge > 0 || bgOpacity <= 0 || screenFrame)
        return base;

    const inner = innerEdgeCorners(position);

    if (splitSections) {
        if (endRoom > 0)
            return base;
        const hugR = Math.round(capHalf(Math.max(rawRadii.tl, rawRadii.tr, rawRadii.bl, rawRadii.br)));
        return {
            mode: hugR > 0 ? "sectionHug" : "none",
            corners: {
                tl: inner.topLeft ? "concave" : "convex",
                tr: inner.topRight ? "concave" : "convex",
                br: inner.bottomRight ? "concave" : "convex",
                bl: inner.bottomLeft ? "concave" : "convex"
            },
            convexRadii: zeroRadii,
            concaveRadii: zeroRadii,
            radii: zeroRadii,
            innerBulge: 0,
            flareStart: 0,
            flareEnd: 0,
            hugRadius: hugR
        };
    }

    if (endRoom === 0 && !isFitContent) {
        let bulge = 0;
        if (inner.topLeft)
            bulge = Math.max(bulge, capHalf(rawRadii.tl));
        if (inner.topRight)
            bulge = Math.max(bulge, capHalf(rawRadii.tr));
        if (inner.bottomLeft)
            bulge = Math.max(bulge, capHalf(rawRadii.bl));
        if (inner.bottomRight)
            bulge = Math.max(bulge, capHalf(rawRadii.br));
        const earR = {
            tl: inner.topLeft ? capHalf(rawRadii.tl) : 0,
            tr: inner.topRight ? capHalf(rawRadii.tr) : 0,
            br: inner.bottomRight ? capHalf(rawRadii.br) : 0,
            bl: inner.bottomLeft ? capHalf(rawRadii.bl) : 0
        };
        return {
            mode: bulge > 0 ? "inner" : "none",
            corners: {
                tl: inner.topLeft ? "concave" : "convex",
                tr: inner.topRight ? "concave" : "convex",
                br: inner.bottomRight ? "concave" : "convex",
                bl: inner.bottomLeft ? "concave" : "convex"
            },
            convexRadii: zeroRadii,
            concaveRadii: earR,
            radii: zeroRadii,
            innerBulge: bulge,
            flareStart: 0,
            flareEnd: 0,
            hugRadius: 0
        };
    }

    // Screen-edge concave flare into marginEndsPx (or fitContent end room).
    if (position === "bottom") {
        const fl = capFlare(rawRadii.bl);
        const fr = capFlare(rawRadii.br);
        const cvx = { tl: rawRadii.tl, tr: rawRadii.tr, br: 0, bl: 0 };
        const ccv = { tl: 0, tr: 0, br: fr, bl: fl };
        return {
            mode: (fl > 0 || fr > 0) ? "screenFlare" : "none",
            corners: { tl: "convex", tr: "convex", br: fr > 0 ? "concave" : "convex", bl: fl > 0 ? "concave" : "convex" },
            convexRadii: cvx,
            concaveRadii: ccv,
            radii: cvx,
            innerBulge: 0,
            flareStart: fl,
            flareEnd: fr,
            hugRadius: 0
        };
    }
    if (position === "left") {
        const ft = capFlare(rawRadii.tl);
        const fb = capFlare(rawRadii.bl);
        const cvx = { tl: 0, tr: rawRadii.tr, br: rawRadii.br, bl: 0 };
        const ccv = { tl: ft, tr: 0, br: 0, bl: fb };
        return {
            mode: (ft > 0 || fb > 0) ? "screenFlare" : "none",
            corners: { tl: ft > 0 ? "concave" : "convex", tr: "convex", br: "convex", bl: fb > 0 ? "concave" : "convex" },
            convexRadii: cvx,
            concaveRadii: ccv,
            radii: cvx,
            innerBulge: 0,
            flareStart: ft,
            flareEnd: fb,
            hugRadius: 0
        };
    }
    if (position === "right") {
        const ft = capFlare(rawRadii.tr);
        const fb = capFlare(rawRadii.br);
        const cvx = { tl: rawRadii.tl, tr: 0, br: 0, bl: rawRadii.bl };
        const ccv = { tl: 0, tr: ft, br: fb, bl: 0 };
        return {
            mode: (ft > 0 || fb > 0) ? "screenFlare" : "none",
            corners: { tl: "convex", tr: ft > 0 ? "concave" : "convex", br: fb > 0 ? "concave" : "convex", bl: "convex" },
            convexRadii: cvx,
            concaveRadii: ccv,
            radii: cvx,
            innerBulge: 0,
            flareStart: ft,
            flareEnd: fb,
            hugRadius: 0
        };
    }
    // top
    const fl = capFlare(rawRadii.tl);
    const fr = capFlare(rawRadii.tr);
    const cvx = { tl: 0, tr: 0, br: rawRadii.br, bl: rawRadii.bl };
    const ccv = { tl: fl, tr: fr, br: 0, bl: 0 };
    return {
        mode: (fl > 0 || fr > 0) ? "screenFlare" : "none",
        corners: { tl: fl > 0 ? "concave" : "convex", tr: fr > 0 ? "concave" : "convex", br: "convex", bl: "convex" },
        convexRadii: cvx,
        concaveRadii: ccv,
        radii: cvx,
        innerBulge: 0,
        flareStart: fl,
        flareEnd: fr,
        hugRadius: 0
    };
}
