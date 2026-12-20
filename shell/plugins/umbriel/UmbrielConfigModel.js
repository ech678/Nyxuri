.pragma library

// Pure projection & dotted-key patch builders for Umbriel's native
// config-dump / config-overrides / output-preview IPC (post-1.1.0).
// Zero TOML parsing or file writing lives here.

function _isTable(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

function _transparentColor(value) {
    const text = String(value ?? "").trim().replace(/^#/, "");
    if (text.length === 8)
        return text.slice(6, 8).toLowerCase() === "00";
    if (text.length === 4)
        return text.slice(3, 4).toLowerCase() === "0";
    return false;
}

function formatConfigKey(parts) {
    const list = Array.isArray(parts) ? parts : [];
    return list.map(raw => {
        const seg = String(raw ?? "");
        return /^[A-Za-z0-9_-]+$/.test(seg) ? seg : JSON.stringify(seg);
    }).join(".");
}

function hotCornersState(config) {
    const corners = _isTable(config) && _isTable(config.hot_corners) ? config.hot_corners : {};
    for (const name of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
        if (_isTable(corners[name]) && corners[name].enabled === true)
            return "conflict";
    }
    return "ready";
}

function overviewState(config) {
    const overview = _isTable(config) && _isTable(config.overview) ? config.overview : {};
    const colors = _isTable(config) && _isTable(config.colors) && _isTable(config.colors.overview) ? config.colors.overview : {};
    return overview.workspace_wallpaper === false && _transparentColor(colors.workspace_background) ? "ready" : "needs-setup";
}

function cursorState(config) {
    const cursor = _isTable(config) && _isTable(config.input) && _isTable(config.input.cursor) ? config.input.cursor : null;
    return cursor && cursor.hardware_cursor !== false ? "ready" : "needs-setup";
}

function featureState(config, feature) {
    if (feature === "hot-corners")
        return hotCornersState(config);
    if (feature === "overview")
        return overviewState(config);
    if (feature === "cursor")
        return cursorState(config);
    return "unsupported";
}

function integrationPatch(feature, options) {
    const opts = _isTable(options) ? options : {};
    if (feature === "hot-corners") {
        const set = {};
        for (const name of ["top_left", "top_right", "bottom_left", "bottom_right"])
            set[formatConfigKey(["hot_corners", name, "enabled"])] = false;
        return { set: set, unset: [] };
    }
    if (feature === "overview") {
        return {
            set: {
                "overview.workspace_wallpaper": false,
                "colors.overview.workspace_background": "#00000000"
            },
            unset: []
        };
    }
    if (feature === "cursor") {
        const theme = String(opts.theme || "Adwaita");
        const rawSize = Number(opts.size);
        const size = Number.isFinite(rawSize) ? Math.max(12, Math.min(128, Math.round(rawSize))) : 24;
        const rawHideAfter = Number(opts.hideAfter);
        const hideAfter = Number.isFinite(rawHideAfter) ? Math.max(0, Math.min(5000, Math.round(rawHideAfter))) : 0;
        return {
            set: {
                "input.cursor.theme": theme,
                "input.cursor.size": size,
                "input.cursor.hardware_cursor": true,
                "input.cursor.follows_focus": false,
                "input.cursor.hide_when_typing": opts.hideTyping === true,
                "input.cursor.hide_timeout_ms": hideAfter
            },
            unset: []
        };
    }
    return null;
}

function _outputKey(table, output) {
    const keys = Object.keys(table);
    const configName = typeof output.config_name === "string" ? output.config_name.trim() : "";
    const identity = [output.make, output.model, output.serial]
        .filter(value => value !== null && value !== undefined && String(value).length > 0)
        .join(" ")
        .trim();
    const candidates = [configName, identity, String(output.name || "")].filter(value => value.length > 0);
    for (const candidate of candidates) {
        const found = keys.find(key => key.toLowerCase() === candidate.toLowerCase());
        if (found)
            return found;
    }
    return String(output.name || "");
}

function _rateText(raw) {
    const value = Number(raw) || 0;
    const hz = value > 1000 ? value / 1000 : value;
    return Number(hz.toFixed(3));
}

function _runtimeMode(modes, index) {
    if (!Number.isInteger(index) || index < 0 || index >= modes.length)
        return "";
    const mode = modes[index];
    if (!_isTable(mode))
        return "";
    return `${mode.width}x${mode.height}@${_rateText(mode.refresh_rate)}`;
}

function _normalizeTransform(value) {
    const raw = String(value || "").toLowerCase();
    const map = {
        "normal": "normal",
        "_90": "90",
        "90": "90",
        "_180": "180",
        "180": "180",
        "_270": "270",
        "270": "270",
        "flipped": "flipped",
        "flipped90": "flipped-90",
        "flipped-90": "flipped-90",
        "flipped180": "flipped-180",
        "flipped-180": "flipped-180",
        "flipped270": "flipped-270",
        "flipped-270": "flipped-270"
    };
    return map[raw] || "normal";
}

function outputSettings(config, outputs) {
    const table = _isTable(config) && _isTable(config.output) ? config.output : {};
    const list = Array.isArray(outputs) ? outputs : Object.values(outputs && typeof outputs === "object" ? outputs : {});
    return list
        .filter(output => _isTable(output) && typeof output.name === "string" && output.name.length > 0)
        .map(output => {
            const key = _outputKey(table, output);
            const entry = _isTable(table[key]) ? table[key] : {};
            const logical = _isTable(output.logical) ? output.logical : {};
            const modes = Array.isArray(output.modes) ? output.modes : [];
            const index = Number(output.current_mode);
            const runtimeMode = _runtimeMode(modes, index);
            const modeOptions = [];
            for (let i = 0; i < modes.length; i++) {
                const mode = modes[i];
                if (!_isTable(mode))
                    continue;
                const value = `${mode.width}x${mode.height}@${_rateText(mode.refresh_rate)}`;
                if (!modeOptions.some(option => option.value === value))
                    modeOptions.push({ value: value, label: `${mode.width} × ${mode.height} @ ${_rateText(mode.refresh_rate)} Hz` });
            }
            const configuredMode = typeof entry.mode === "string" && entry.mode.length > 0 ? entry.mode : runtimeMode;
            if (configuredMode.length > 0 && !modeOptions.some(option => option.value === configuredMode))
                modeOptions.unshift({ value: configuredMode, label: configuredMode });
            const rawScale = Number(entry.scale);
            const runtimeScale = Number(logical.scale);
            return {
                name: output.name,
                configKey: key,
                label: [output.make, output.model].filter(value => value !== null && value !== undefined && String(value).length > 0).join(" "),
                mode: configuredMode,
                modes: modeOptions,
                scale: Number.isFinite(rawScale) ? rawScale : Number.isFinite(runtimeScale) ? runtimeScale : 1,
                transform: _normalizeTransform(typeof entry.transform === "string" ? entry.transform : logical.transform),
                vrr: typeof entry.vrr === "string" ? entry.vrr : "disabled",
                tearing: entry.tearing === true,
                hdr: typeof entry.hdr === "string" ? entry.hdr : "off",
                direct_scanout: entry.direct_scanout !== false,
                enabled: entry.enabled !== false,
                hdr_active: output.hdr_active === true,
                vrr_enabled: output.vrr_enabled === true,
                vrr_supported: output.vrr_supported === true
            };
        });
}

function displayPatch(outputKey, key, value) {
    const name = String(outputKey || "").trim();
    if (!name.length)
        return null;
    const kinds = {
        enabled: "bool",
        vrr: ["disabled", "always", "fullscreen", "fullscreen_any"],
        tearing: "bool",
        hdr: ["off", "on", "auto", "fullscreen"],
        direct_scanout: "bool",
        transform: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"],
        mode: "mode",
        scale: "scale"
    };
    const kind = kinds[key];
    let valid = false;
    if (kind === "bool")
        valid = typeof value === "boolean";
    else if (Array.isArray(kind))
        valid = typeof value === "string" && kind.indexOf(value) >= 0;
    else if (kind === "mode")
        valid = typeof value === "string" && value.trim().length > 0;
    else if (kind === "scale")
        valid = typeof value === "number" && Number.isFinite(value) && value >= 0.25 && value <= 4;
    if (!valid)
        return null;
    const set = {};
    set[formatConfigKey(["output", name, key])] = kind === "mode" ? value.trim() : value;
    return { set: set, unset: [] };
}
