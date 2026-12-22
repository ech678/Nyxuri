.pragma library

var root = null;
var BarDefaults = null;
var Appearance = null;

function bind(host, barDefaults, appearance) {
    root = host;
    BarDefaults = barDefaults;
    Appearance = appearance;
}

    function barStyleBoostFor(axes) {
        const a = axes || root.barAxes;
        return BarDefaults.styleBoost(BarDefaults.deriveStyle(a, Appearance.sizes.hyprlandGapsOut));
    }

    function resolvedBarHeight(axes) {
        const a = axes || root.barAxes;
        const base = a.barThickness > 0 ? a.barThickness : root.defaultBarThickness;
        return base + root.barStyleBoostFor(a);
    }

    function resolvedVerticalBarWidth(axes) {
        const a = axes || root.barAxes;
        const base = a.verticalThickness > 0 ? a.verticalThickness : root.defaultBarVerticalThickness;
        return base + root.barStyleBoostFor(a);
    }

    function barStyleContextOf(axes) {
        return BarDefaults.deriveStyle(axes || root.barAxes, Appearance.sizes.hyprlandGapsOut);
    }

    function resolvedBarSideMargin(axes) {
        const a = axes || root.barAxes;
        return BarDefaults.resolvedSideMargin(a, root.barStyleContextOf(a), Appearance.sizes.hyprlandGapsOut);
    }

    // The optional trailing `axes` is the D4e multi-bar path: window hosts
    // pass their own entry's axes; without it every function resolves the
    // settings-facing entry (probe, settings previews, single-bar callers).

    function resolvedBarSpacing(isVertical, axes) {
        const a = axes || root.barAxes;
        const context = Object.assign({}, root.barStyleContextOf(a), {
            vertical: isVertical === true
        });
        return BarDefaults.resolvedSpacing(a, context);
    }

    function resolvedBarInnerPadding(axes) {
        const a = axes || root.barAxes;
        return BarDefaults.resolvedInnerPadding(a, root.barStyleContextOf(a));
    }

    function resolvedBarWidgetPadding(paintMaterialPill, axes) {
        const a = axes || root.barAxes;
        return BarDefaults.resolvedWidgetPadding(a, root.barStyleContextOf(a), paintMaterialPill === true);
    }

    // Bar shell corner radius: -1 keeps the style-derived value, an
    // explicit value wins, squareCorners flattens to 0 (dux semantics).
    function resolvedBarShellRadius(styleRadius, axes) {
        return BarDefaults.resolvedRadius(axes || root.barAxes, styleRadius);
    }

    // D4c color-axis resolution shared by the surface and widget layers:
    // "default" keeps the passed base, a #hex wins directly, anything else
    // resolves as an Appearance role name (col-prefixed). Explicit opacity
    // (0..1) bakes over the result; -1/-absent keeps the color untouched.
    function resolvedBarAxisColor(name, baseColor, opacity) {
        let color = baseColor;
        if (typeof name === "string" && BarDefaults.isCustomColor(name))
            color = name;
        else if (typeof name === "string" && name !== "" && name !== "default")
            color = Appearance.colors[`col${name.charAt(0).toUpperCase()}${name.slice(1)}`] ?? baseColor;
        if (typeof opacity === "number" && opacity >= 0 && opacity < 1)
            color = Appearance.transparentize(color, 1 - opacity);
        return color;
    }

    // The bar surface background (BarContent barBackground, material pills,
    // screen corner decorators, island): when surfaceTransparency < 0 (-1),
    // follows the global theme opacity (Appearance.backgroundOpacity); when
    // >= 0, uses an explicit independent alpha over the opaque base color.
    function resolvedBarSurfaceColor(baseColor, axes) {
        const a = axes || root.barAxes;
        const opacity = Number(a.surfaceTransparency);
        if (isFinite(opacity) && opacity >= 0) {
            const opaqueBase = Appearance.colors.colLayer0Base;
            let color = opaqueBase;
            if (typeof a.surfaceColor === "string" && BarDefaults.isCustomColor(a.surfaceColor))
                color = a.surfaceColor;
            else if (typeof a.surfaceColor === "string" && a.surfaceColor !== "" && a.surfaceColor !== "default")
                color = Appearance.colors[`col${a.surfaceColor.charAt(0).toUpperCase()}${a.surfaceColor.slice(1)}`] ?? opaqueBase;
            return Appearance.applyAlpha(color, opacity);
        }
        if (typeof a.surfaceColor === "string" && a.surfaceColor !== "" && a.surfaceColor !== "default")
            return root.resolvedBarAxisColor(a.surfaceColor, baseColor, Appearance.backgroundOpacity);
        return baseColor;
    }

    // Group-capsule outline (D4c widgetOutline*): the segmented mode's
    // built-in 1px stays the baseline; enabled axes override it.
    function barWidgetOutlineWidth(baselineWidth, axes) {
        const a = axes || root.barAxes;
        return a.widgetOutlineEnabled ? a.widgetOutlineThickness : baselineWidth;
    }

    function barWidgetOutlineColor(baselineColor, axes) {
        const a = axes || root.barAxes;
        if (!a.widgetOutlineEnabled)
            return baselineColor;
        return root.resolvedBarAxisColor(a.widgetOutlineColor, baselineColor, a.widgetOutlineOpacity);
    }

    // Bar surface border: borderEnabled=false keeps the style baseline
    // (Float's built-in 1px); enabled axes draw an explicit border
    // (thickness 0 turns every border off).
    function barSurfaceBorderWidth(baselineWidth, axes) {
        const a = axes || root.barAxes;
        return a.borderEnabled ? a.borderThickness : baselineWidth;
    }

    function barSurfaceBorderColor(baselineColor, axes) {
        const a = axes || root.barAxes;
        if (!a.borderEnabled)
            return baselineColor;
        return root.resolvedBarAxisColor(a.borderColor, baselineColor, a.borderOpacity);
    }
