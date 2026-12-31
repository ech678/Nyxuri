.pragma library

function normalizedMode(value) {
    const requested = String(value || "").toLowerCase();
    return requested === "search" || requested === "apps" || requested === "wallpapers" || requested === "files" || requested === "commands" ? requested : "";
}

function modeIndex(value) {
    if (value === "files")
        return 2;
    if (value === "wallpapers")
        return 1;
    return value === "apps" ? 0 : -1;
}

function modeForIndex(index, modeButtonCount) {
    return ["apps", "wallpapers", "files"][Math.max(0, Math.min(modeButtonCount - 1, index))];
}
