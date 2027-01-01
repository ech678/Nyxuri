.pragma library

// Fork & Trim: dux-shell quickshell/Common/settings/DensityPresets.js (MIT).
// Adapted to the orthogonal Noctalia v5 bar axes; "comfortable" matches
// BarDefaults.DEFAULTS 1:1.

var LEVELS = ["spacious", "comfortable", "compact", "dense", "mini"];

var PRESETS = {
    bar: {
        thickness: [42, 36, 32, 28, 24],
        padding: [10, 5, 4, 2, 2],
        capsulePadding: [8, 6, 4, 2, 2],
        widgetSpacing: [6, 4, 2, 0, 0],
        scale: [1.15, 1.0, 0.9, 0.85, 0.78]
    }
};

function value(surface, key, density) {
    var row = PRESETS[surface] && PRESETS[surface][key];
    var index = LEVELS.indexOf(density);
    return row && index >= 0 ? row[index] : undefined;
}

function values(surface, density) {
    var out = {};
    for (var key in PRESETS[surface] || {}) {
        var preset = value(surface, key, density);
        if (preset !== undefined)
            out[key] = preset;
    }
    return out;
}

function currentLevel(surface, axes) {
    if (!axes)
        return "";
    for (var i = 0; i < LEVELS.length; i++) {
        var level = LEVELS[i];
        var matched = true;
        for (var key in PRESETS[surface] || {}) {
            var expected = value(surface, key, level);
            var actual = axes[key];
            if (typeof expected === "number" && typeof actual === "number") {
                if (Math.abs(actual - expected) > 0.005) {
                    matched = false;
                    break;
                }
            } else if (actual !== expected) {
                matched = false;
                break;
            }
        }
        if (matched)
            return level;
    }
    return "";
}

function transition(config, surface, from, to) {
    if (from === to || LEVELS.indexOf(from) < 0 || LEVELS.indexOf(to) < 0 || !config)
        return null;
    var out = null;
    for (var key in PRESETS[surface] || {}) {
        var current = config[key];
        if (current !== undefined && current !== value(surface, key, from))
            continue;
        out = out || Object.assign({}, config);
        out[key] = value(surface, key, to);
    }
    return out;
}
