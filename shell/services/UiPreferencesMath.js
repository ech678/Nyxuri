.pragma library

function normalizedSystemMonitorGpuId(value) {
    if (typeof value !== "string")
        return "auto";
    return value.trim() || "auto";
}

function normalizedDiskDevice(value, fallback) {
    const normalized = String(value || "").trim();
    return normalized === "" ? String(fallback || "") : normalized;
}

function normalizedSystemMonitorIntervalMs(value) {
    if (value === undefined || value === null || String(value).trim() === "")
        return -1;
    const numberValue = Number(value);
    if (!isFinite(numberValue))
        return -1;
    return Math.max(100, Math.min(60000, Math.round(numberValue)));
}

function allowedValue(value, allowed, fallback) {
    const normalized = String(value || "");
    return allowed.indexOf(normalized) >= 0 ? normalized : fallback;
}
