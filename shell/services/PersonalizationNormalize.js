.pragma library

function optionExists(options, value) {
    for (let i = 0; i < options.length; i += 1) {
        const entry = options[i];
        const candidate = (entry !== null && typeof entry === "object") ? entry.value : entry;
        if (candidate === value)
            return true;
    }
    return false;
}

function normalizedOption(options, value, fallback) {
    return optionExists(options, value) ? value : fallback;
}

function normalizedTransition(options, value) {
    return normalizedOption(options, value, "fade");
}

function normalizedEasingMode(options, value) {
    return normalizedOption(options, value, "customBezier");
}

function normalizedEdgePosition(options, value) {
    return normalizedOption(options, value, "top");
}

function normalizedIncluded(baseTransitions, raw) {
    if (!Array.isArray(raw))
        return baseTransitions.slice();
    const result = [];
    for (let i = 0; i < raw.length; i += 1) {
        const value = raw[i];
        if (baseTransitions.indexOf(value) !== -1 && result.indexOf(value) === -1)
            result.push(value);
    }
    return result.length > 0 ? result : baseTransitions.slice();
}

function normalizedBezier(raw) {
    const fallback = [0.43, 1.19, 1, 0.4, 1, 1];
    if (!Array.isArray(raw) || raw.length < 4)
        return fallback.slice();
    const source = raw.length === 4 ? [raw[0], raw[1], raw[2], raw[3], 1, 1] : raw;
    const result = [];
    for (let i = 0; i < 6; i += 1) {
        const value = Number(source[i]);
        result.push(isFinite(value) ? value : fallback[i]);
    }
    return result;
}

function cloneMap(map) {
    const result = {};
    if (!map)
        return result;
    for (let key in map)
        result[key] = map[key];
    return result;
}

function normalizedStringMap(raw) {
    const result = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return result;
    for (let key in raw) {
        const value = raw[key];
        if (typeof value === "string")
            result[String(key)] = value;
    }
    return result;
}

function normalizedCursorTheme(value) {
    if (typeof value !== "string")
        return "";
    const result = value.trim();
    if (result.length > 256 || /[\u0000-\u001f\u007f]/.test(result))
        return "";
    return result;
}

function normalizedMatugenTemplates(raw) {
    const source = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const result = Object.create(null);
    for (const id of Object.keys(source)) {
        if (/^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*$/.test(id) && id !== "quickshell" && typeof source[id] === "boolean")
            result[id] = source[id];
    }
    return result;
}

function normalizedFillModeMap(raw, options) {
    const result = {};
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return result;
    for (let key in raw)
        result[String(key)] = normalizedOption(options, raw[key], "Fill");
    return result;
}

function normalizedDurationMs(value, fallback) {
    if (value === null || value === undefined || value === "")
        return fallback;
    const numberValue = Number(value);
    return !isFinite(numberValue) ? fallback : Math.max(0, Math.min(5000, Math.round(numberValue)));
}

function normalizedBoundedInt(value, fallback, minValue, maxValue) {
    if (value === null || value === undefined || value === "")
        return fallback;
    const numberValue = Number(value);
    if (!isFinite(numberValue))
        return fallback;
    return Math.max(minValue, Math.min(maxValue, Math.round(numberValue)));
}

function normalizedBoundedReal(value, fallback, minValue, maxValue) {
    if (value === null || value === undefined || value === "")
        return fallback;
    const numberValue = Number(value);
    if (!isFinite(numberValue))
        return fallback;
    return Math.max(minValue, Math.min(maxValue, numberValue));
}

function normalizedHorizontalClockAxes(raw, defaults, minimums, maximums) {
    const source = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const result = {};
    const names = ["wght", "wdth", "opsz", "GRAD", "ROND", "slnt"];
    for (let i = 0; i < names.length; i += 1) {
        const name = names[i];
        result[name] = normalizedBoundedReal(source[name], defaults[name], minimums[name], maximums[name]);
    }
    return result;
}

function normalizedHorizontalClockDigits(raw, defaults) {
    const source = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
    const result = {};
    const ids = ["h0", "h1", "separator", "m0", "m1", "ap", "periodM"];
    const colorRoles = ["primary", "inversePrimary", "custom"];
    for (let i = 0; i < ids.length; i += 1) {
        const id = ids[i];
        const fallback = defaults[id];
        const candidate = source[id] && typeof source[id] === "object" && !Array.isArray(source[id]) ? source[id] : {};
        const candidateColor = String(candidate.customColor || "").trim().toLowerCase();
        const hasCustomColor = /^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(candidateColor);
        let colorRole = colorRoles.indexOf(candidate.colorRole) !== -1 ? candidate.colorRole : fallback.colorRole;
        if (colorRole === "custom" && !hasCustomColor)
            colorRole = fallback.colorRole;
        result[id] = {
            "x": normalizedBoundedInt(candidate.x, fallback.x, -8, 8),
            "y": normalizedBoundedInt(candidate.y, fallback.y, -6, 6),
            "rotation": normalizedBoundedInt(candidate.rotation, fallback.rotation, -12, 12),
            "colorRole": colorRole,
            "customColor": hasCustomColor ? candidateColor : ""
        };
    }
    return result;
}

function normalizedHotCornerActions(value, cornerIds, actionIds) {
    const source = value && typeof value === "object" ? value : {};
    const result = {};
    for (const corner of cornerIds) {
        const action = source[corner];
        result[corner] = actionIds.indexOf(action) >= 0 ? action : corner === "top-left" ? "overview" : "disabled";
    }
    return result;
}

function normalizedBarCommandList(raw) {
    if (!Array.isArray(raw))
        return [];
    return raw.map(part => String(part || "").trim()).filter(part => part.length > 0);
}

function uniqueStrings(raw, caseInsensitive) {
    if (!Array.isArray(raw))
        return [];
    const seen = {};
    const out = [];
    raw.forEach(item => {
        const candidate = String(item || "").trim();
        const key = caseInsensitive ? candidate.toLowerCase() : candidate;
        if (candidate.length === 0 || seen[key])
            return;
        seen[key] = true;
        out.push(candidate);
    });
    return out;
}

function clampedInt(value, minValue, maxValue, fallback) {
    const numeric = Number(value);
    return isFinite(numeric) ? Math.max(minValue, Math.min(maxValue, Math.round(numeric))) : fallback;
}

function arraysEqual(first, second) {
    if (!Array.isArray(first) || !Array.isArray(second) || first.length !== second.length)
        return false;
    for (let i = 0; i < first.length; i += 1) {
        if (first[i] !== second[i])
            return false;
    }
    return true;
}
