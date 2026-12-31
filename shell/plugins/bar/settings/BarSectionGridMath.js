.pragma library

function resolveGroupColorToken(raw, palette) {
    const token = String(raw || "");
    if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(token))
        return token;
    const map = {
        primaryContainer: palette.m3primaryContainer,
        secondaryContainer: palette.m3secondaryContainer,
        tertiaryContainer: palette.m3tertiaryContainer,
        surfaceContainerLowest: palette.m3surfaceContainerLowest,
        surfaceContainerLow: palette.m3surfaceContainerLow,
        surfaceContainer: palette.m3surfaceContainer,
        surfaceContainerHigh: palette.m3surfaceContainerHigh,
        surfaceContainerHighest: palette.m3surfaceContainerHighest,
        layer0: palette.m3surface,
        layer1: palette.m3surfaceContainer,
        outline: palette.m3outline,
        outlineVariant: palette.m3outlineVariant,
        transparent: "transparent"
    };
    return map[token] !== undefined ? map[token] : palette.m3primary;
}

function hasDistinctGroupColor(raw) {
    const token = String(raw || "");
    return token !== "" && token !== "surfaceContainer" && token !== "layer1";
}
