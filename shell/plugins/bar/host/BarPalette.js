.pragma library

// Bar-local capsule palette helper (migrated from retired commons/M3Palette.qml).
// Consumes pure M3Tokens.color roles passed from QML callers — zero pre-mixed
// hover/active colors.

function pillContainer(name, colors) {
    switch (String(name || "default")) {
    case "media":
    case "tray":
    case "secondary":
        return colors.m3secondaryContainer;
    case "monitor":
    case "cpuUsage":
    case "memoryUsage":
    case "cpuTemp":
    case "diskUsage":
    case "swapUsage":
    case "tertiary":
        return colors.m3tertiaryContainer;
    case "primary":
    case "indicators":
    case "volume":
    case "microphone":
    case "network":
    case "bluetooth":
    case "keyboardLayout":
    case "notificationHistory":
        return colors.m3primary;
    default:
        return colors.m3primaryContainer;
    }
}

function pillInk(name, colors, colorUtils) {
    const key = String(name || "default");
    const bg = pillContainer(key, colors);
    switch (key) {
    case "media":
    case "tray":
    case "secondary":
        return colorUtils.ensureReadable(colors.m3onSecondaryContainer, bg, 4.5);
    case "monitor":
    case "cpuUsage":
    case "memoryUsage":
    case "cpuTemp":
    case "diskUsage":
    case "swapUsage":
    case "tertiary":
        return colorUtils.ensureReadable(colors.m3onTertiaryContainer, bg, 4.5);
    case "primary":
    case "indicators":
    case "volume":
    case "microphone":
    case "network":
    case "bluetooth":
    case "keyboardLayout":
    case "notificationHistory":
        return colorUtils.ensureReadable(colors.m3onPrimary, bg, 4.5);
    default:
        return colorUtils.ensureReadable(colors.m3onPrimaryContainer, bg, 4.5);
    }
}

function pillAccent(name, accent, colors, colorUtils) {
    return colorUtils.readableAccentInk(accent, pillContainer(name, colors), 3.0);
}
