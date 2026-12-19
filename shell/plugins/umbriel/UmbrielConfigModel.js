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
