.pragma library

var root = null;
var BarDefaults = null;
var Appearance = null;
var M3Tokens = null;

function bind(host, barDefaults, appearance, m3Tokens) {
    root = host;
    BarDefaults = barDefaults;
    Appearance = appearance;
    M3Tokens = m3Tokens || null;
}

function resolvedBarThickness(axes) {
    const a = axes || root.barAxes;
    const t = Number(a && a.thickness);
    return isFinite(t) && t >= 10 ? Math.min(120, Math.round(t)) : BarDefaults.DEFAULTS.thickness;
}

function resolvedBarSpacing(axes) {
    const a = axes || root.barAxes;
    const s = Number(a && a.widgetSpacing);
    return isFinite(s) && s >= 0 ? s : BarDefaults.DEFAULTS.widgetSpacing;
}

function resolvedBarPadding(axes) {
    const a = axes || root.barAxes;
    const p = Number(a && a.padding);
    return isFinite(p) && p >= 0 ? p : BarDefaults.DEFAULTS.padding;
}

function resolvedCapsulePadding(axes) {
    const a = axes || root.barAxes;
    const p = Number(a && a.capsulePadding);
    return isFinite(p) && p >= 0 ? p : BarDefaults.DEFAULTS.capsulePadding;
}

function resolvedBarMarginEnds(axes, axisLength) {
    const a = axes || root.barAxes;
    return BarDefaults.resolveLengthSpec(a ? a.marginEnds : 0, axisLength);
}

// Resolves a ColorSpec ("default", "transparent", M3 role name, #rrggbb, #rrggbbaa).
function resolvedColorSpec(name, fallbackColor) {
    if (typeof name !== "string" || name === "" || name === "default")
        return fallbackColor;
    if (name === "transparent")
        return "transparent";
    if (BarDefaults.isCustomColor(name))
        return name;
    const roleKey = `col${name.charAt(0).toUpperCase()}${name.slice(1)}`;
    if (Appearance && Appearance.colors && Appearance.colors[roleKey] !== undefined)
        return Appearance.colors[roleKey];
    const m3Key = `m3${name}`;
    if (Appearance && Appearance.m3colors && Appearance.m3colors[m3Key] !== undefined)
        return Appearance.m3colors[m3Key];
    return fallbackColor;
}

function resolvedBarOpacity(axes) {
    const a = axes || root.barAxes;
    const raw = typeof a.backgroundOpacity === "number" ? a.backgroundOpacity : BarDefaults.DEFAULTS.backgroundOpacity;
    if (M3Tokens && M3Tokens.material)
        return M3Tokens.material.surfaceAlpha(raw, a.blurEnabled === true);
    if (raw < 0)
        return 1.0;
    return Math.max(0, Math.min(1, raw));
}

function resolvedBarSurfaceColor(baseColor, axes) {
    const a = axes || root.barAxes;
    const opacity = resolvedBarOpacity(a);
    if (opacity <= 0 || String(a.surfaceColor || "") === "transparent")
        return "transparent";
    const resolved = resolvedColorSpec(a.surfaceColor, Appearance.colors.colLayer0Base || baseColor);
    if (resolved === "transparent")
        return "transparent";
    return Appearance.applyAlpha(resolved, opacity);
}

function barSurfaceBorderWidth(axes) {
    const a = axes || root.barAxes;
    if (!a || String(a.border || "") === "" || String(a.border || "") === "transparent")
        return 0;
    const w = Number(a.borderWidth);
    return isFinite(w) && w > 0 ? w : 0;
}

function barSurfaceBorderColor(fallbackColor, axes) {
    const a = axes || root.barAxes;
    if (!a || String(a.border || "") === "")
        return "transparent";
    return resolvedColorSpec(a.border, fallbackColor);
}
