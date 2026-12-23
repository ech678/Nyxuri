.pragma library

var HEX_REGEX = /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/;

function isCustomColor(raw) {
    return typeof raw === "string" && HEX_REGEX.test(raw);
}

function selectValue(raw, fallback) {
    const s = String(raw || "");
    if (s === "")
        return fallback !== undefined ? fallback : "";
    return isCustomColor(s) ? "custom" : s;
}

function resolvePick(picked, currentRaw, defaultHex) {
    const v = String(picked || "");
    if (v === "custom")
        return isCustomColor(String(currentRaw || "")) ? String(currentRaw) : defaultHex;
    return v;
}
