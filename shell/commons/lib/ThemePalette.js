/*
 * Nyxuri theme palette derivation — the single place that knows how the
 * internal 50-token M3 palette maps onto terminal tokens and the Noctalia
 * 16-role palette JSON. Pure computation: no I/O, no environment access.
 *
 * Derivation rules were reverse-engineered against Noctalia 5.2.1 golden
 * outputs (tests/shell/fixtures/theme/golden) and hold for tonal-spot,
 * fruit-salad, rainbow and monochrome schemes; m3-content diverges on the
 * three on_*_container keys (engine-internal post-processing, measured in
 * the color-diff harness). The two computed light-mode terminal variants
 * land within ΔE00 ≤ 1.0 of the reference (their HCT solver quantizes
 * slightly differently); every other token is byte-identical.
 */
.pragma library

.import "ThemeColor.js" as ThemeColor

// Terminal ANSI roles, expressed as internal palette token names.
// magenta/cyan bind to surface_tint/secondary_fixed_dim (they part ways
// from primary/secondary under the content scheme); green/blue carry
// Noctalia's role choice (primary/tertiary), not RGB hues.
var TERMINAL_ROLES = {
    "terminal_background": "surface",
    "terminal_foreground": "on_surface",
    "terminal_cursor": "on_surface",
    "terminal_cursor_text": "surface",
    "terminal_selection_bg": "surface_variant",
    "terminal_selection_fg": "on_surface_variant",
    "terminal_normal_black": "surface_variant",
    "terminal_normal_red": "error",
    "terminal_normal_green": "primary",
    "terminal_normal_yellow": "secondary",
    "terminal_normal_blue": "tertiary",
    "terminal_normal_magenta": "surface_tint",
    "terminal_normal_cyan": "secondary_fixed_dim",
    "terminal_normal_white": "on_surface",
    "terminal_bright_black": "outline",
    "terminal_bright_red": "error",
    "terminal_bright_green": "primary",
    "terminal_bright_yellow": "secondary",
    "terminal_bright_blue": "tertiary",
    "terminal_bright_magenta": "surface_tint",
    "terminal_bright_cyan": "secondary_fixed_dim",
    "terminal_bright_white": "on_surface"
};

// Light mode re-anchors magenta/cyan to the dark palette's surface tint /
// secondary fixed-dim at a fixed tone, so ANSI pink/teal stay readable on
// light backgrounds.
var LIGHT_TERMINAL_TONE = 48.4;
var LIGHT_TERMINAL_VARIANTS = {
    "terminal_normal_magenta": "surface_tint",
    "terminal_normal_cyan": "secondary_fixed_dim",
    "terminal_bright_magenta": "surface_tint",
    "terminal_bright_cyan": "secondary_fixed_dim"
};

// Canonical ANSI hues (in HCT degrees) for terminal_colors = "standard".
// Harmonized gently with palette.primary and contrast-clamped to >= 4.5:1.
var STANDARD_ANSI_SPEC = {
    "terminal_normal_black": { hue: 250, chroma: 6, darkTone: 55, lightTone: 32 },
    "terminal_normal_red": { hue: 25, chroma: 62, darkTone: 72, lightTone: 40 },
    "terminal_normal_green": { hue: 145, chroma: 48, darkTone: 76, lightTone: 38 },
    "terminal_normal_yellow": { hue: 85, chroma: 52, darkTone: 80, lightTone: 42 },
    "terminal_normal_blue": { hue: 262, chroma: 55, darkTone: 74, lightTone: 40 },
    "terminal_normal_magenta": { hue: 320, chroma: 50, darkTone: 76, lightTone: 42 },
    "terminal_normal_cyan": { hue: 205, chroma: 46, darkTone: 78, lightTone: 40 },
    "terminal_normal_white": { hue: 250, chroma: 6, darkTone: 88, lightTone: 30 },
    "terminal_bright_black": { hue: 250, chroma: 8, darkTone: 65, lightTone: 40 },
    "terminal_bright_red": { hue: 25, chroma: 68, darkTone: 80, lightTone: 34 },
    "terminal_bright_green": { hue: 145, chroma: 54, darkTone: 84, lightTone: 32 },
    "terminal_bright_yellow": { hue: 85, chroma: 56, darkTone: 88, lightTone: 36 },
    "terminal_bright_blue": { hue: 262, chroma: 60, darkTone: 82, lightTone: 34 },
    "terminal_bright_magenta": { hue: 320, chroma: 56, darkTone: 84, lightTone: 34 },
    "terminal_bright_cyan": { hue: 205, chroma: 52, darkTone: 86, lightTone: 32 },
    "terminal_bright_white": { hue: 250, chroma: 4, darkTone: 95, lightTone: 20 }
};

function _standardTerminalTokens(palette, mode, bgHex) {
    const result = {};
    const primaryHct = isValidHex(palette.primary) ? ThemeColor.hueChromaOf(palette.primary) : null;
    const isDark = mode !== "light";
    result["terminal_background"] = bgHex;
    result["terminal_foreground"] = ThemeColor.ensureContrast(
        isValidHex(palette.on_surface) ? palette.on_surface : (isDark ? "#e6e6e6" : "#1a1a1a"),
        bgHex,
        4.5
    );
    result["terminal_cursor"] = result["terminal_foreground"];
    result["terminal_cursor_text"] = bgHex;
    result["terminal_selection_bg"] = isValidHex(palette.surface_variant) ? palette.surface_variant : (isDark ? "#333333" : "#dddddd");
    result["terminal_selection_fg"] = ThemeColor.ensureContrast(
        isValidHex(palette.on_surface_variant) ? palette.on_surface_variant : result["terminal_foreground"],
        result["terminal_selection_bg"],
        4.5
    );
    for (const token in STANDARD_ANSI_SPEC) {
        const spec = STANDARD_ANSI_SPEC[token];
        let hue = spec.hue;
        if (primaryHct && spec.chroma >= 20) {
            let delta = primaryHct.hue - hue;
            while (delta > 180) delta -= 360;
            while (delta < -180) delta += 360;
            hue = (hue + Math.max(-12, Math.min(12, delta * 0.15)) + 360) % 360;
        }
        const tone = isDark ? spec.darkTone : spec.lightTone;
        const base = ThemeColor.hexFromHueChromaTone(hue, spec.chroma, tone);
        result[token] = ThemeColor.ensureContrast(base, bgHex, 4.5);
    }
    return result;
}

// Noctalia custom-palette 16 roles in terms of internal token names.
var NOCTALIA_ROLES = {
    "mPrimary": "primary",
    "mOnPrimary": "on_primary",
    "mSecondary": "secondary",
    "mOnSecondary": "on_secondary",
    "mTertiary": "tertiary",
    "mOnTertiary": "on_tertiary",
    "mError": "error",
    "mOnError": "on_error",
    "mSurface": "surface",
    "mOnSurface": "on_surface",
    "mSurfaceVariant": "surface_variant",
    "mOnSurfaceVariant": "on_surface_variant",
    "mOutline": "outline",
    "mShadow": "shadow",
    "mHover": "tertiary",
    "mOnHover": "on_tertiary"
};

function isValidHex(value) {
    return typeof value === "string" && ThemeColor.argbFromHex(value) !== 0;
}

/**
 * Derives the 22 terminal tokens for one mode from the internal palette
 * (snake_case token → #rrggbb). Returns {} with no throw so callers can
 * decide how to surface an incomplete palette; missing tokens are skipped.
 */
function terminalTokens(palette, mode, options) {
    const opts = options && typeof options === "object" ? options : {};
    if (opts.terminalColors === "standard") {
        const bgHex = (mode !== "light" && opts.pureBlackDark === true)
            ? "#000000"
            : (isValidHex(palette.surface) ? palette.surface : (mode !== "light" ? "#121212" : "#fafafa"));
        return _standardTerminalTokens(palette, mode, bgHex);
    }
    const result = {};
    for (const token in TERMINAL_ROLES) {
        const source = LIGHT_TERMINAL_VARIANTS[token];
        if (mode === "light" && source) {
            const darkValue = palette[source];
            if (!isValidHex(darkValue)) {
                continue;
            }
            const hct = ThemeColor.hueChromaOf(darkValue);
            result[token] = ThemeColor.hexFromHueChromaTone(hct.hue, hct.chroma,
                                                            LIGHT_TERMINAL_TONE);
            continue;
        }
        if (token === "terminal_background" && mode !== "light" && opts.pureBlackDark === true) {
            result[token] = "#000000";
            continue;
        }
        const value = palette[TERMINAL_ROLES[token]];
        if (isValidHex(value)) {
            result[token] = value;
        }
    }
    return result;
}

/**
 * Extends one mode palette with its 22 derived terminal tokens.
 */
function paletteWithTerminals(palette, mode, options) {
    const opts = options && typeof options === "object" ? options : {};
    const merged = {};
    for (const token in palette) {
        merged[token] = palette[token];
    }
    if (mode !== "light" && opts.pureBlackDark === true) {
        merged["surface"] = "#000000";
        merged["background"] = "#000000";
        merged["surface_container_lowest"] = "#000000";
    }
    const terminals = terminalTokens(merged, mode, opts);
    for (const token in terminals) {
        merged[token] = terminals[token];
    }
    return merged;
}

/**
 * Builds the Noctalia custom-palette JSON body from both mode palettes
 * (snake_case → #rrggbb). Emits the 16 roles plus the terminal section per
 * mode; missing tokens are skipped so a partial palette never renders as a
 * wrong color.
 */
function noctaliaPaletteJson(darkPalette, lightPalette) {
    const body = {};
    const modes = [{ "key": "dark", "palette": darkPalette },
                   { "key": "light", "palette": lightPalette }];
    for (let i = 0; i < modes.length; i++) {
        const mode = modes[i].key;
        const palette = modes[i].palette || {};
        const section = {};
        for (const role in NOCTALIA_ROLES) {
            const value = palette[NOCTALIA_ROLES[role]];
            if (isValidHex(value)) {
                section[role] = value;
            }
        }
        const terminals = terminalTokens(palette, mode);
        const terminalSection = {};
        for (const token in terminals) {
            const shortName = token.substring("terminal_".length);
            terminalSection[shortName] = terminals[token];
        }
        section["terminal"] = terminalSection;
        body[mode] = section;
    }
    return body;
}
