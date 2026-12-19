function _isTable(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

function _clone(value) {
    return JSON.parse(JSON.stringify(value ?? {}));
}

function _transparentColor(value) {
    const text = String(value ?? "").trim().replace(/^#/, "");
    if (text.length === 8)
        return text.slice(6, 8).toLowerCase() === "00";
    if (text.length === 4)
        return text.slice(3, 4).toLowerCase() === "0";
    return false;
}

function hotCornersState(config) {
    const corners = _isTable(config) && _isTable(config.hot_corners) ? config.hot_corners : {}
    for (const name of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
        if (_isTable(corners[name]) && corners[name].enabled === true)
            return "conflict";
    }
    return "ready";
}

function overviewState(config) {
    const overview = _isTable(config) && _isTable(config.overview) ? config.overview : {}
    const colors = _isTable(config) && _isTable(config.colors) && _isTable(config.colors.overview) ? config.colors.overview : {}
    return overview.workspace_wallpaper === false && _transparentColor(colors.workspace_background) ? "ready" : "needs-setup";
}

function cursorState(config) {
    const cursor = _isTable(config) && _isTable(config.input) && _isTable(config.input.cursor) ? config.input.cursor : null
    return cursor && cursor.hardware_cursor !== false ? "ready" : "needs-setup";
}

function state(config, feature) {
    if (feature === "hot-corners")
        return hotCornersState(config);
    if (feature === "overview")
        return overviewState(config);
    if (feature === "cursor")
        return cursorState(config);
    return "unsupported";
}

function _outputKey(table, output) {
    const keys = Object.keys(table);
    const identity = [output.make, output.model, output.serial]
        .filter(value => value !== null && value !== undefined && String(value).length > 0)
        .join(" ")
        .trim();
    const candidates = [identity, String(output.name || "")].filter(value => value.length > 0);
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
                transform: typeof entry.transform === "string" ? entry.transform : (typeof logical.transform === "string" ? logical.transform : "normal"),
                vrr: typeof entry.vrr === "string" ? entry.vrr : "disabled",
                tearing: entry.tearing === true,
                hdr: typeof entry.hdr === "string" ? entry.hdr : "off",
                direct_scanout: entry.direct_scanout !== false,
                enabled: entry.enabled !== false,
                hdr_active: output.hdr_active === true,
                vrr_enabled: output.vrr_enabled === true
            };
        });
}

function setOutputOption(existing, outputKey, key, value) {
    const name = String(outputKey || "");
    if (!name.length)
        return _clone(existing);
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
        return _clone(existing);
    const next = _clone(existing);
    if (!_isTable(next.output))
        next.output = {};
    const output = _isTable(next.output[name]) ? next.output[name] : {};
    next.output[name] = Object.assign({}, output, { [key]: value });
    return next;
}

function overviewSettings(config) {
    const overview = _isTable(config) && _isTable(config.overview) ? config.overview : {}
    const spread = _isTable(overview.spread) ? overview.spread : {}
    const flag = (value, fallback) => typeof value === "boolean" ? value : fallback
    return {
        background_blur: flag(overview.background_blur, true),
        workspace_wallpaper: flag(overview.workspace_wallpaper, true),
        workspace_shadow: flag(overview.workspace_shadow, true),
        shortcuts: flag(overview.shortcuts, true),
        shortcut_keys: typeof overview.shortcut_keys === "string" ? overview.shortcut_keys : "1234567890",
        titles: flag(overview.titles, true),
        close_buttons: flag(overview.close_buttons, true),
        right_button_pan: flag(overview.right_button_pan, false),
        spread: {
            all_workspaces: flag(spread.all_workspaces, true),
            all_outputs: flag(spread.all_outputs, true),
            workspace_strip: flag(spread.workspace_strip, true)
        }
    };
}

function setOverviewOption(existing, path, value) {
    const kinds = {
        "overview.background_blur": "bool",
        "overview.workspace_wallpaper": "bool",
        "overview.workspace_shadow": "bool",
        "overview.shortcuts": "bool",
        "overview.shortcut_keys": "string",
        "overview.titles": "bool",
        "overview.close_buttons": "bool",
        "overview.right_button_pan": "bool",
        "overview.spread.all_workspaces": "bool",
        "overview.spread.all_outputs": "bool",
        "overview.spread.workspace_strip": "bool"
    };
    const kind = kinds[path];
    if (!kind)
        return _clone(existing);
    if (kind === "bool" && typeof value !== "boolean")
        return _clone(existing);
    if (kind === "string" && typeof value !== "string")
        return _clone(existing);
    const next = _clone(existing);
    const parts = path.split(".");
    let holder = next;
    for (let i = 0; i < parts.length - 1; i++) {
        if (!_isTable(holder[parts[i]]))
            holder[parts[i]] = {};
        holder = holder[parts[i]];
    }
    holder[parts[parts.length - 1]] = value;
    return next;
}

function integrationSetup(existing, feature, options) {
    const next = _clone(existing)
    const opts = _isTable(options) ? options : {}
    if (feature === "hot-corners") {
        if (!_isTable(next.hot_corners))
            next.hot_corners = {};
        for (const name of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
            const corner = _isTable(next.hot_corners[name]) ? next.hot_corners[name] : {};
            next.hot_corners[name] = Object.assign({}, corner, { enabled: false });
        }
        return next;
    }
    if (feature === "overview") {
        next.overview = Object.assign({}, _isTable(next.overview) ? next.overview : {}, { workspace_wallpaper: false });
        if (!_isTable(next.colors))
            next.colors = {};
        next.colors.overview = Object.assign({}, _isTable(next.colors.overview) ? next.colors.overview : {}, { workspace_background: "#00000000" });
        return next;
    }
    if (feature === "cursor") {
        const theme = String(opts.theme || "Adwaita");
        const rawSize = Number(opts.size);
        const size = Number.isFinite(rawSize) ? Math.max(12, Math.min(128, Math.round(rawSize))) : 24;
        const rawHideAfter = Number(opts.hideAfter);
        const hideAfter = Number.isFinite(rawHideAfter) ? Math.max(0, Math.min(5000, Math.round(rawHideAfter))) : 0;
        if (!_isTable(next.input))
            next.input = {};
        next.input.cursor = {
            theme: theme,
            size: size,
            hardware_cursor: true,
            follows_focus: false,
            hide_when_typing: opts.hideTyping === true,
            hide_timeout_ms: hideAfter
        };
        return next;
    }
    return next;
}
