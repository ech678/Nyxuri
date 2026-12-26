.pragma library

// PluginManifest — the manifest.toml vocabulary, validated in one place.
//
// Pure functions mirroring nyxuri/deploy/manifest.py (manifest-schema.md is
// the field authority): schemaVersion 1, root-derived id, closed kinds enum,
// entryPoints containment, settings routes/anchors and fixed actions. The
// registry feeds parsed TOML in and gets a normalised record or null back;
// every rejection is logged by the caller, never silently dropped.

var SCHEMA_VERSION = 1;

var KINDS = ["config", "edge", "overlay", "drawer",
             "surface:desktop", "popup:notification", "service", "bar-widget",
             "sidebar"];
var UI_KINDS = KINDS.filter(function (kind) {
    return kind !== "config";
});

var TOP_KEYS = ["schemaVersion", "id", "kinds", "label", "order", "morphology",
                "support", "description", "target", "payload", "packages",
                "packages_aur", "packages_flatpak", "preserve", "preserve_values",
                "chmod", "category", "optional", "post_install", "post_remove",
                "dependencies", "privilege", "forms", "entryPoints", "settings",
                "actions", "barWidget", "barWidgets", "sidebar", "sidebars", "service",
                "compositor", "tools"];

var SETTINGS_KEYS = ["id", "title", "context", "icon", "source", "controls", "description",
                     "group", "order", "route", "aliases"];
var ACTION_KEYS = ["id", "target", "method", "args", "confirmation",
                   "availability", "search"];
var ACTION_SEARCH_KEYS = ["title", "description", "context", "icon", "aliases"];

// Settings schema value controls (S0-3b) — mirrors the engine validator.
var CONTROL_TYPES = ["switch", "select", "slider", "spin", "text"];
var CONTROL_KEYS = ["key", "type", "title", "description", "icon", "default",
                    "options", "min", "max", "step"];
var CONTROL_OPTION_KEYS = ["value", "label", "icon"];
var CONFIRMATIONS = ["none", "power-menu"];
var AVAILABILITY = ["always", "awww", "nyxuri-wallpaper", "wallpaper-idle",
                    "island", "keyboard-lock"];
var BAR_WIDGET_KEYS = ["icon", "options", "orientations", "verticalMode", "defaults",
                       "materialPill", "palette"];
var BAR_WIDGET_ITEM_KEYS = ["id", "icon", "entry", "options", "orientations",
                            "verticalMode", "defaults", "singleton",
                            "materialPill", "palette"];
var BAR_WIDGET_ORIENTATIONS = ["horizontal", "vertical"];
var BAR_WIDGET_VERTICAL_MODES = ["stack", "rotate", "iconPopup"];
var BAR_WIDGET_PALETTES = ["default", "primary", "secondary", "tertiary"];
var SIDEBAR_KEYS = ["id", "icon", "side", "aliases", "width"];
var SIDEBAR_ITEM_KEYS = ["id", "icon", "side", "aliases", "width", "entry"];
var SIDEBAR_SIDES = ["left", "right"];
var SIDEBAR_WIDTH_MIN = 280;
var SIDEBAR_WIDTH_MAX = 720;
var SIDEBAR_DEFAULT_WIDTH = 420;
var SIDEBAR_BUILTIN_VOCABULARY = [
    "audio",
    "bluetooth",
    "controlcenter",
    "dashboard",
    "drawer",
    "idle",
    "info",
    "left",
    "microphone",
    "network",
    "night",
    "quicksettings",
    "right",
    "settings",
    "weather"
];
var SIDEBAR_ALIAS_RE = /^[a-z0-9][a-z0-9._-]*$/;
var SERVICE_KEYS = ["readyProperty", "errorProperty", "healthTimeoutMs", "restart",
                    "maxRestarts", "backoffMs"];
var SERVICE_RESTARTS = ["none", "on-error"];
var SERVICE_HEALTH_TIMEOUT_MIN = 500;
var SERVICE_HEALTH_TIMEOUT_MAX = 60000;
var SERVICE_DEFAULT_HEALTH_TIMEOUT = 5000;
var SERVICE_MAX_RESTARTS_MIN = 1;
var SERVICE_MAX_RESTARTS_MAX = 10;
var SERVICE_DEFAULT_MAX_RESTARTS = 3;
var SERVICE_BACKOFF_MIN = 0;
var SERVICE_BACKOFF_MAX = 60000;
var SERVICE_DEFAULT_BACKOFF_MS = 0;
var SERVICE_DEFAULT_READY_PROPERTY = "serviceReady";
var SERVICE_DEFAULT_ERROR_PROPERTY = "serviceError";
var SERVICE_DEFAULT_RESTART = "on-error";
var QML_PROPERTY_RE = /^[a-z_][A-Za-z0-9_]*$/;
var COMPOSITOR_KEYS = ["session", "outputs_cmd", "main", "start_cmd", "capabilities"];
var COMPOSITOR_CAPABILITIES = ["super-key-a11y"];
var COMPOSITOR_RULE_KEYS = ["desktop", "env", "priority"];
var COMPOSITOR_ENV_RE = /^[A-Za-z_][A-Za-z0-9_]*$/;
var TOOL_ACTIONS = ["launcher", "translate", "wallpaper-picker"];
var TOOL_KEYS = ["id", "action", "entry", "args", "label", "description"];

var _ID_RE = /^[a-zA-Z0-9][a-zA-Z0-9.:-]*$/;

function isString(value) {
    return typeof value === "string" && value.length > 0;
}

function isReservedThirdPartyDomain(id, firstPartyDomains) {
    var key = String(id || "");
    if (!key || !firstPartyDomains || !firstPartyDomains.length)
        return false;
    return firstPartyDomains.indexOf(key) !== -1;
}

function isSafeRelPath(value) {
    // Mirrors the engine's is_safe_leaf_name per segment: inside the plugin
    // directory, no traversal, no absolute path, no control characters.
    if (typeof value !== "string" || !value || value.charAt(0) === "/")
        return false;
    var parts = value.replace(/\\/g, "/").split("/");
    for (var i = 0; i < parts.length; i++) {
        var part = parts[i];
        if (!part || part === "." || part === ".." || part !== part.trim())
            return false;
        for (var j = 0; j < part.length; j++) {
            var code = part.charCodeAt(j);
            if (code < 32 || code === 127)
                return false;
        }
    }
    return true;
}

function _checkFile(files, rel, field, suffix, warn) {
    if (suffix && (rel.length < suffix.length || rel.slice(rel.length - suffix.length) !== suffix)) {
        warn(field + " must end with '" + suffix + "': '" + rel + "'");
        return false;
    }
    if (!files)
        return true;
    var parts = rel.split("/");
    var prefix = "";
    for (var i = 0; i < parts.length - 1; i += 1) {
        prefix = prefix === "" ? parts[i] : prefix + "/" + parts[i];
        if (files[prefix] === "l") {
            warn(field + " traverses a symlink: '" + rel + "'");
            return false;
        }
    }
    var type = files[rel];
    if (type === "f")
        return true;
    if (type === "l") {
        warn(field + " must not be a symlink: '" + rel + "'");
        return false;
    }
    warn(field + " does not exist: '" + rel + "'");
    return false;
}

// Absolute file:// URL — Loader sources are never relative (loader-form.md):
// a relative source becomes a qs: URL and lands in the Quickshell 0.3.2
// dynamic-loading defect.
function fileUrl(path) {
    if (!path)
        return "";
    return "file://" + String(path).replace(/\\/g, "/").split("/").map(encodeURIComponent).join("/");
}

function _strList(value) {
    if (value === undefined || value === null)
        return [];
    if (typeof value === "string")
        return [value];
    if (Array.isArray(value))
        return value.filter(function (item) {
            return typeof item === "string";
        });
    return [];
}

function _validateKinds(raw, warn) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("kinds must be a non-empty array");
        return null;
    }
    var seen = {};
    for (var i = 0; i < raw.length; i++) {
        if (KINDS.indexOf(raw[i]) === -1) {
            warn("unknown kind '" + raw[i] + "'");
            return null;
        }
        if (seen[raw[i]]) {
            warn("duplicate kind '" + raw[i] + "'");
            return null;
        }
        seen[raw[i]] = true;
    }
    return raw;
}

function _validateDependencies(raw, expectedId, warn) {
    if (raw === undefined || raw === null)
        return [];
    if (!Array.isArray(raw)) {
        warn("manifest key 'dependencies' must be an array of plugin ids");
        return null;
    }
    var out = [];
    var seen = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var dependency = raw[i];
        if (!isString(dependency)) {
            warn("manifest key 'dependencies' entries must be non-empty strings");
            return null;
        }
        if (dependency === expectedId) {
            warn("dependency '" + dependency + "' must not be the plugin itself");
            return null;
        }
        if (!_ID_RE.test(dependency)) {
            warn("invalid dependency plugin id '" + dependency + "'");
            return null;
        }
        if (seen[dependency]) {
            warn("duplicate dependency '" + dependency + "'");
            return null;
        }
        seen[dependency] = true;
        out.push(dependency);
    }
    return out;
}

function _validateEntryPoints(raw, uiKinds, files, warn, forbiddenKinds) {
    if (raw === undefined || raw === null)
        raw = {};
    if (typeof raw !== "object" || Array.isArray(raw)) {
        warn("entryPoints must be a table of kind = \"path\" entries");
        return null;
    }
    if (forbiddenKinds) {
        for (var f = 0; f < forbiddenKinds.length; f++) {
            if (raw[forbiddenKinds[f]] !== undefined) {
                warn("entryPoints must not declare '" + forbiddenKinds[f]
                     + "' when its per-entry array is used; each entry declares its own entry");
                return null;
            }
        }
    }
    var keys = Object.keys(raw);
    if (keys.length !== uiKinds.length) {
        warn("entryPoints must declare exactly the ui kinds [" + uiKinds.join(", ") + "]");
        return null;
    }
    var out = {};
    for (var i = 0; i < uiKinds.length; i++) {
        var kind = uiKinds[i];
        var value = raw[kind];
        if (!isSafeRelPath(value)) {
            warn("unsafe entryPoint '" + kind + "'='" + value + "'");
            return null;
        }
        if (!_checkFile(files, value, "entryPoint '" + kind + "'", ".qml", warn))
            return null;
        out[kind] = value;
    }
    return out;
}

function isNumber(value) {
    return typeof value === "number" && isFinite(value);
}

function _validateControls(settingsId, raw, warn, seenControlKeys) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("settings '" + settingsId + "' controls must be a non-empty array");
        return null;
    }
    var out = [];
    var seen = {};
    for (var i = 0; i < raw.length; i++) {
        var control = raw[i];
        if (!control || typeof control !== "object" || Array.isArray(control)) {
            warn("settings '" + settingsId + "' controls entries must be tables");
            return null;
        }
        var keys = Object.keys(control);
        for (var k = 0; k < keys.length; k++) {
            if (CONTROL_KEYS.indexOf(keys[k]) === -1) {
                warn("settings '" + settingsId + "' control key '" + keys[k]
                     + "' is not in the vocabulary");
                return null;
            }
        }
        var key = control.key;
        if (!isString(key) || !_ID_RE.test(key) || key.indexOf(".") !== -1
                || key.indexOf(":") !== -1) {
            warn("settings '" + settingsId + "' control key '" + key
                 + "' must be a leaf stable id");
            return null;
        }
        if (seen[key]) {
            warn("settings '" + settingsId + "' duplicate control key '" + key + "'");
            return null;
        }
        seen[key] = true;
        if (seenControlKeys) {
            if (Object.prototype.hasOwnProperty.call(seenControlKeys, key)) {
                warn("settings '" + settingsId + "' control key '" + key
                     + "' is already declared by settings '" + seenControlKeys[key] + "'");
                return null;
            }
            seenControlKeys[key] = settingsId;
        }
        var type = control.type;
        if (CONTROL_TYPES.indexOf(type) === -1) {
            warn("settings '" + settingsId + "' control '" + key + "' type must be one of "
                 + CONTROL_TYPES.join("/"));
            return null;
        }
        if (!isString(control.title)) {
            warn("control '" + key + "' needs a title");
            return null;
        }
        var normalized = {
            key: key,
            type: type,
            title: control.title
        };
        if (control.description !== undefined && control.description !== null)
            normalized.description = control.description;
        if (control.icon !== undefined && control.icon !== null)
            normalized.icon = control.icon;
        var hasDefault = control.default !== undefined && control.default !== null;
        if (type === "select") {
            var options = control.options;
            if (!Array.isArray(options) || options.length === 0) {
                warn("control '" + key + "' (select) needs a non-empty options array");
                return null;
            }
            var values = [];
            var normalizedOptions = [];
            for (var o = 0; o < options.length; o++) {
                var option = options[o];
                if (!option || typeof option !== "object" || Array.isArray(option)) {
                    warn("control '" + key + "' options entries must be tables");
                    return null;
                }
                var optionKeys = Object.keys(option);
                for (var ok = 0; ok < optionKeys.length; ok++) {
                    if (CONTROL_OPTION_KEYS.indexOf(optionKeys[ok]) === -1) {
                        warn("control '" + key + "' option key '" + optionKeys[ok]
                             + "' is not in the vocabulary");
                        return null;
                    }
                }
                if (!isString(option.value) || !isString(option.label)) {
                    warn("control '" + key + "' options need value and label");
                    return null;
                }
                if (values.indexOf(option.value) !== -1) {
                    warn("control '" + key + "' duplicate option value '" + option.value + "'");
                    return null;
                }
                values.push(option.value);
                normalizedOptions.push(option.icon !== undefined && option.icon !== null
                                       ? option : {
                                           value: option.value,
                                           label: option.label
                                       });
            }
            normalized.options = normalizedOptions;
            if (hasDefault) {
                if (typeof control.default !== "string" || values.indexOf(control.default) === -1) {
                    warn("control '" + key + "' default must be one of the option values");
                    return null;
                }
                normalized.default = control.default;
            }
        } else if (type === "slider" || type === "spin") {
            var min = control.min;
            var max = control.max;
            if (!isNumber(min) || !isNumber(max) || !(min < max)) {
                warn("control '" + key + "' needs numeric min below max");
                return null;
            }
            var step = type === "slider" ? 0 : 1;
            if (control.step !== undefined && control.step !== null) {
                step = control.step;
                if (!isNumber(step) || step < 0) {
                    warn("control '" + key + "' step must be a non-negative number");
                    return null;
                }
            }
            normalized.min = min;
            normalized.max = max;
            normalized.step = step;
            if (hasDefault) {
                if (!isNumber(control.default) || control.default < min || control.default > max) {
                    warn("control '" + key + "' default must be a number inside [min, max]");
                    return null;
                }
                normalized.default = control.default;
            }
        } else if (hasDefault) {
            if (typeof control.default !== (type === "switch" ? "boolean" : "string")) {
                warn("control '" + key + "' default has the wrong type");
                return null;
            }
            normalized.default = control.default;
        }
        out.push(normalized);
    }
    return out;
}

function _validateSettings(raw, files, warn) {
    if (raw === undefined || raw === null)
        return [];
    if (!Array.isArray(raw)) {
        warn("settings must be an array of tables");
        return null;
    }
    var out = [];
    var seen = {};
    var routes = {};
    var seenControlKeys = {};
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
            warn("each [[settings]] entry must be a table");
            return null;
        }
        var keys = Object.keys(entry);
        for (var k = 0; k < keys.length; k++) {
            if (SETTINGS_KEYS.indexOf(keys[k]) === -1) {
                warn("unknown [[settings]] key '" + keys[k] + "'");
                return null;
            }
        }
        var id = entry.id;
        if (!isString(id) || !_ID_RE.test(id)) {
            warn("invalid settings id '" + id + "'");
            return null;
        }
        if (seen[id]) {
            warn("duplicate settings id '" + id + "'");
            return null;
        }
        seen[id] = true;
        if (!isString(entry.title) || !isString(entry.context) || !isString(entry.icon)) {
            warn("settings '" + id + "' needs title, context and icon");
            return null;
        }
        var forms = [];
        if (entry.source !== undefined)
            forms.push("source");
        if (entry.controls !== undefined)
            forms.push("controls");
        if (entry.route !== undefined)
            forms.push("route");
        if (forms.length !== 1) {
            warn("settings '" + id + "' must declare exactly one of source (panel page), "
                 + "controls (schema page) or route (anchor)");
            return null;
        }
        var normalized = {
            id: id,
            title: entry.title,
            context: entry.context,
            icon: entry.icon,
            aliases: _strList(entry.aliases)
        };
        var isRoute = forms[0] === "source" || forms[0] === "controls";
        if (isRoute) {
            if (forms[0] === "source") {
                if (!isSafeRelPath(entry.source) || !/\.qml$/.test(entry.source)) {
                    warn("settings '" + id + "' source must be a local QML filename");
                    return null;
                }
                if (!_checkFile(files, entry.source, "settings '" + id + "' source", ".qml", warn))
                    return null;
                normalized.source = entry.source;
            } else {
                var controls = _validateControls(id, entry.controls, warn, seenControlKeys);
                if (!controls)
                    return null;
                normalized.controls = controls;
            }
            if (!isString(entry.description) || !isString(entry.group)) {
                warn("settings route '" + id + "' needs description and group");
                return null;
            }
            var order = entry.order === undefined ? 0 : entry.order;
            if (typeof order !== "number" || !isFinite(order)) {
                warn("settings '" + id + "' order must be an integer");
                return null;
            }
            normalized.description = entry.description;
            normalized.group = entry.group;
            normalized.order = order;
            routes[id] = true;
        }
        out.push(normalized);
    }
    // Anchors weld to routes of the same manifest; nesting stays one deep.
    for (var j = 0; j < raw.length; j++) {
        var rawEntry = raw[j];
        if (rawEntry.route !== undefined) {
            if (!isString(rawEntry.route) || !routes[rawEntry.route]) {
                warn("settings '" + rawEntry.id + "' points at unknown route '" + rawEntry.route + "'");
                return null;
            }
            out[j].route = rawEntry.route;
        } else {
            var path = String(rawEntry.id).split(".");
            if (path.length > 2) {
                warn("settings '" + rawEntry.id + "' nests deeper than one level");
                return null;
            }
            if (path.length === 2 && !routes[path[0]]) {
                warn("settings '" + rawEntry.id + "' has no parent route '" + path[0] + "'");
                return null;
            }
            out[j].path = path;
        }
    }
    return out;
}

function _validateActions(raw, warn) {
    if (raw === undefined || raw === null)
        return [];
    if (!Array.isArray(raw)) {
        warn("actions must be an array of tables");
        return null;
    }
    var out = [];
    var seen = {};
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
            warn("each [[actions]] entry must be a table");
            return null;
        }
        var keys = Object.keys(entry);
        for (var k = 0; k < keys.length; k++) {
            if (ACTION_KEYS.indexOf(keys[k]) === -1) {
                warn("unknown [[actions]] key '" + keys[k] + "'");
                return null;
            }
        }
        var id = entry.id;
        if (!isString(id) || !_ID_RE.test(id)) {
            warn("invalid action id '" + id + "'");
            return null;
        }
        if (seen[id]) {
            warn("duplicate action id '" + id + "'");
            return null;
        }
        seen[id] = true;
        if (!isString(entry.target) || !isString(entry.method)) {
            warn("action '" + id + "' needs target and method");
            return null;
        }
        var confirmation = entry.confirmation === undefined ? "none" : entry.confirmation;
        if (CONFIRMATIONS.indexOf(confirmation) === -1) {
            warn("invalid confirmation for action '" + id + "'");
            return null;
        }
        if (entry.target === "power-menu" && confirmation !== "power-menu") {
            warn("power actions must open the existing confirmation UI: '" + id + "'");
            return null;
        }
        if (confirmation === "power-menu" && entry.target !== "power-menu") {
            warn("confirmation 'power-menu' is only valid for target 'power-menu': '" + id + "'");
            return null;
        }
        var availability = entry.availability === undefined ? "always" : entry.availability;
        if (AVAILABILITY.indexOf(availability) === -1) {
            warn("unknown availability for action '" + id + "'");
            return null;
        }
        var search = entry.search;
        if (!search || typeof search !== "object" || Array.isArray(search)) {
            warn("action '" + id + "' must declare a search table");
            return null;
        }
        var searchKeys = Object.keys(search);
        for (var s = 0; s < searchKeys.length; s++) {
            if (ACTION_SEARCH_KEYS.indexOf(searchKeys[s]) === -1) {
                warn("unknown action search key '" + searchKeys[s] + "': '" + id + "'");
                return null;
            }
        }
        if (!isString(search.title) || !isString(search.description)
                || !isString(search.context) || !isString(search.icon)) {
            warn("action '" + id + "' search needs title, description, context and icon");
            return null;
        }
        out.push({
            id: id,
            target: entry.target,
            method: entry.method,
            args: _strList(entry.args),
            confirmation: confirmation,
            availability: availability,
            search: {
                title: search.title,
                description: search.description,
                context: search.context,
                icon: search.icon,
                aliases: _strList(search.aliases)
            }
        });
    }
    return out;
}

function _normalizeBarWidgetFields(raw, prefix, files, warn) {
    if (!isString(raw.icon) || !raw.icon.trim()) {
        warn(prefix + ".icon must be a non-empty string");
        return null;
    }
    var out = {
        icon: raw.icon,
        orientations: ["horizontal"],
        defaults: {}
    };
    if (raw.options !== undefined) {
        if (!isSafeRelPath(raw.options)) {
            warn(prefix + ".options must be a safe relative path");
            return null;
        }
        if (!_checkFile(files, raw.options, prefix + ".options", "", warn))
            return null;
        out.options = raw.options;
    }
    if (raw.orientations !== undefined) {
        if (!Array.isArray(raw.orientations) || raw.orientations.length === 0) {
            warn(prefix + ".orientations must be a non-empty array");
            return null;
        }
        var seen = Object.create(null);
        var orientations = [];
        for (var o = 0; o < raw.orientations.length; o++) {
            var orientation = raw.orientations[o];
            if (BAR_WIDGET_ORIENTATIONS.indexOf(orientation) === -1 || seen[orientation]) {
                warn(prefix + ".orientations has invalid or duplicate value '" + orientation + "'");
                return null;
            }
            seen[orientation] = true;
            orientations.push(orientation);
        }
        out.orientations = orientations;
    }
    var hasVertical = out.orientations.indexOf("vertical") !== -1;
    if (hasVertical) {
        if (!isString(raw.verticalMode) || BAR_WIDGET_VERTICAL_MODES.indexOf(raw.verticalMode) === -1) {
            warn(prefix + ".verticalMode is required for vertical orientation");
            return null;
        }
        out.verticalMode = raw.verticalMode;
    } else if (raw.verticalMode !== undefined) {
        warn(prefix + ".verticalMode requires vertical orientation");
        return null;
    }
    if (raw.defaults !== undefined) {
        if (!raw.defaults || typeof raw.defaults !== "object" || Array.isArray(raw.defaults)) {
            warn(prefix + ".defaults must be a table");
            return null;
        }
        var defaults = {};
        var defaultKeys = Object.keys(raw.defaults);
        for (var d = 0; d < defaultKeys.length; d++) {
            var key = defaultKeys[d];
            if (!/^[A-Za-z][A-Za-z0-9]*$/.test(key)) {
                warn(prefix + ".defaults key '" + key + "' must be a leaf name");
                return null;
            }
            var value = raw.defaults[key];
            if (Array.isArray(value)) {
                for (var a = 0; a < value.length; a++) {
                    if (typeof value[a] !== "string") {
                        warn(prefix + ".defaults '" + key + "' array values must be strings");
                        return null;
                    }
                }
                defaults[key] = value.slice();
            } else if (typeof value === "boolean" || typeof value === "number"
                       || typeof value === "string") {
                defaults[key] = value;
            } else {
                warn(prefix + ".defaults '" + key + "' must be a scalar or string array");
                return null;
            }
        }
        out.defaults = defaults;
    }
    var materialPill = raw.materialPill === undefined ? true : raw.materialPill;
    if (typeof materialPill !== "boolean") {
        warn(prefix + ".materialPill must be a boolean");
        return null;
    }
    var palette = raw.palette === undefined ? "default" : raw.palette;
    if (!isString(palette) || BAR_WIDGET_PALETTES.indexOf(palette) === -1) {
        warn(prefix + ".palette '" + palette + "' is invalid: must be one of "
             + BAR_WIDGET_PALETTES.join("/"));
        return null;
    }
    out.materialPill = materialPill;
    out.palette = palette;
    return out;
}

function _validateBarWidget(raw, expectedId, files, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
        warn("barWidget must be a table");
        return null;
    }
    var keys = Object.keys(raw);
    for (var k = 0; k < keys.length; k++) {
        if (BAR_WIDGET_KEYS.indexOf(keys[k]) === -1) {
            warn("unknown barWidget key '" + keys[k] + "'");
            return null;
        }
    }
    if (!isString(raw.icon) || !raw.icon.trim()) {
        warn("barWidget.icon must be a non-empty string");
        return null;
    }
    if (String(expectedId).indexOf(".") === -1) {
        warn("bar-widget plugin id must be namespaced (contain '.')");
        return null;
    }
    return _normalizeBarWidgetFields(raw, "barWidget", files, warn);
}

function _validateBarWidgets(raw, expectedId, files, warn) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("barWidgets must be a non-empty array of tables");
        return null;
    }
    var out = [];
    var seenIds = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
            warn("each [[barWidgets]] entry must be a table");
            return null;
        }
        var keys = Object.keys(entry);
        for (var k = 0; k < keys.length; k++) {
            if (BAR_WIDGET_ITEM_KEYS.indexOf(keys[k]) === -1) {
                warn("unknown [[barWidgets]] key '" + keys[k] + "'");
                return null;
            }
        }
        if (!isString(entry.id)) {
            warn("barWidgets.id must be a non-empty string");
            return null;
        }
        var widgetId = entry.id;
        if (!_ID_RE.test(widgetId)) {
            warn("invalid bar widget id '" + widgetId + "'");
            return null;
        }
        if (widgetId.indexOf(".") === -1) {
            warn("bar widget id must be namespaced (contain '.')");
            return null;
        }
        if (widgetId !== expectedId) {
            var prefix = expectedId + ".";
            var suffix = widgetId.indexOf(prefix) === 0 ? widgetId.slice(prefix.length) : "";
            if (!suffix || !_ID_RE.test(suffix)) {
                warn("bar widget id '" + widgetId + "' must be '" + expectedId
                     + "' or '" + expectedId + ".<suffix>'");
                return null;
            }
        }
        if (seenIds[widgetId]) {
            warn("duplicate bar widget id '" + widgetId + "'");
            return null;
        }
        seenIds[widgetId] = true;
        if (!isString(entry.entry) || !isSafeRelPath(entry.entry)) {
            warn("barWidgets '" + widgetId + "' entry must be a safe relative path");
            return null;
        }
        if (!_checkFile(files, entry.entry, "barWidgets '" + widgetId + "' entry", ".qml", warn))
            return null;
        var fields = _normalizeBarWidgetFields(entry, "barWidgets '" + widgetId + "'", files, warn);
        if (!fields)
            return null;
        var singleton = entry.singleton === undefined ? false : entry.singleton;
        if (typeof singleton !== "boolean") {
            warn("barWidgets '" + widgetId + "' singleton must be a boolean");
            return null;
        }
        var widget = {
            id: widgetId,
            icon: fields.icon,
            entry: entry.entry,
            orientations: fields.orientations,
            defaults: fields.defaults,
            materialPill: fields.materialPill,
            palette: fields.palette,
            singleton: singleton
        };
        if (fields.options !== undefined)
            widget.options = fields.options;
        if (fields.verticalMode !== undefined)
            widget.verticalMode = fields.verticalMode;
        out.push(widget);
    }
    return out;
}

function _normalizeSidebarFields(raw, expectedId, prefix, requireId, requirePrefix, warn) {
    var rawId = raw.id;
    if (rawId === undefined && !requireId)
        rawId = expectedId;
    if (!isString(rawId)) {
        warn("sidebar.id must be a non-empty string");
        return null;
    }
    if (SIDEBAR_BUILTIN_VOCABULARY.indexOf(rawId) !== -1) {
        warn("sidebar id '" + rawId + "' collides with a built-in sidebar role");
        return null;
    }
    if (!_ID_RE.test(rawId) || rawId.indexOf(".") === -1) {
        warn("sidebar id '" + rawId + "' must be a namespaced id (contain '.')");
        return null;
    }
    if (requirePrefix && rawId !== expectedId && rawId.indexOf(expectedId + ".") !== 0) {
        warn(prefix + ".id '" + rawId + "' must be '" + expectedId
             + "' or '" + expectedId + ".<suffix>'");
        return null;
    }
    if (!isString(raw.icon) || !raw.icon.trim()) {
        warn(prefix + ".icon must be a non-empty string");
        return null;
    }
    if (SIDEBAR_SIDES.indexOf(raw.side) === -1) {
        warn(prefix + ".side must be 'left' or 'right'");
        return null;
    }
    var aliases = [];
    if (raw.aliases !== undefined) {
        if (!Array.isArray(raw.aliases) || raw.aliases.length === 0) {
            warn(prefix + ".aliases must be a non-empty array");
            return null;
        }
        var seen = Object.create(null);
        for (var a = 0; a < raw.aliases.length; a++) {
            var alias = raw.aliases[a];
            if (!isString(alias)) {
                warn(prefix + ".aliases entries must be non-empty strings");
                return null;
            }
            if (alias !== alias.toLowerCase()) {
                warn("sidebar alias '" + alias + "' must be lowercase");
                return null;
            }
            if (!SIDEBAR_ALIAS_RE.test(alias)) {
                warn("invalid sidebar alias '" + alias + "'");
                return null;
            }
            if (SIDEBAR_BUILTIN_VOCABULARY.indexOf(alias) !== -1) {
                warn("sidebar alias '" + alias + "' collides with a built-in sidebar role");
                return null;
            }
            if (seen[alias]) {
                warn("duplicate sidebar alias '" + alias + "'");
                return null;
            }
            seen[alias] = true;
            aliases.push(alias);
        }
    }
    var width = raw.width === undefined ? SIDEBAR_DEFAULT_WIDTH : raw.width;
    if (typeof width !== "number" || !isFinite(width) || Math.floor(width) !== width) {
        warn(prefix + ".width must be an integer");
        return null;
    }
    if (width < SIDEBAR_WIDTH_MIN || width > SIDEBAR_WIDTH_MAX) {
        warn(prefix + ".width must be between " + SIDEBAR_WIDTH_MIN + " and " + SIDEBAR_WIDTH_MAX);
        return null;
    }
    return {
        id: rawId,
        icon: raw.icon,
        side: raw.side,
        aliases: aliases,
        width: width
    };
}

function _validateSidebar(raw, expectedId, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
        warn("sidebar must be a table");
        return null;
    }
    var keys = Object.keys(raw);
    for (var k = 0; k < keys.length; k++) {
        if (SIDEBAR_KEYS.indexOf(keys[k]) === -1) {
            warn("unknown sidebar key '" + keys[k] + "'");
            return null;
        }
    }
    return _normalizeSidebarFields(raw, expectedId, "sidebar", false, false, warn);
}

function _validateSidebars(raw, expectedId, files, warn) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("sidebars must be a non-empty array of tables");
        return null;
    }
    var out = [];
    var seenIds = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
            warn("each [[sidebars]] entry must be a table");
            return null;
        }
        var keys = Object.keys(entry);
        for (var k = 0; k < keys.length; k++) {
            if (SIDEBAR_ITEM_KEYS.indexOf(keys[k]) === -1) {
                warn("unknown [[sidebars]] key '" + keys[k] + "'");
                return null;
            }
        }
        var rawId = entry.id;
        if (!isString(rawId)) {
            warn("sidebar.id must be a non-empty string");
            return null;
        }
        if (seenIds[rawId]) {
            warn("duplicate sidebar id '" + rawId + "'");
            return null;
        }
        seenIds[rawId] = true;
        if (!isString(entry.entry) || entry.entry === "") {
            warn("sidebar '" + rawId + "' entry must be a safe relative path");
            return null;
        }
        if (!_checkFile(files, entry.entry, "sidebar '" + rawId + "' entry", ".qml", warn))
            return null;
        var fields = _normalizeSidebarFields(entry, expectedId, "sidebar '" + rawId + "'", true, true, warn);
        if (!fields)
            return null;
        out.push({
            id: fields.id,
            icon: fields.icon,
            side: fields.side,
            aliases: fields.aliases,
            width: fields.width,
            entry: entry.entry
        });
    }
    return out;
}

function _validateService(raw, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
        warn("service must be a table");
        return null;
    }
    var keys = Object.keys(raw);
    for (var k = 0; k < keys.length; k++) {
        if (SERVICE_KEYS.indexOf(keys[k]) === -1) {
            warn("unknown service key '" + keys[k] + "'");
            return null;
        }
    }
    function propertyName(field, fallback) {
        var value = raw[field] === undefined ? fallback : raw[field];
        if (!isString(value) || !QML_PROPERTY_RE.test(value)) {
            warn("service." + field + " must be a safe QML property name");
            return null;
        }
        return value;
    }
    var readyProperty = propertyName("readyProperty", SERVICE_DEFAULT_READY_PROPERTY);
    if (readyProperty === null)
        return null;
    var errorProperty = propertyName("errorProperty", SERVICE_DEFAULT_ERROR_PROPERTY);
    if (errorProperty === null)
        return null;
    if (readyProperty === errorProperty) {
        warn("service.readyProperty and service.errorProperty must differ");
        return null;
    }
    var timeout = raw.healthTimeoutMs === undefined
        ? SERVICE_DEFAULT_HEALTH_TIMEOUT : raw.healthTimeoutMs;
    if (typeof timeout !== "number" || !isFinite(timeout) || Math.floor(timeout) !== timeout) {
        warn("service.healthTimeoutMs must be an integer");
        return null;
    }
    if (timeout < SERVICE_HEALTH_TIMEOUT_MIN || timeout > SERVICE_HEALTH_TIMEOUT_MAX) {
        warn("service.healthTimeoutMs must be between "
             + SERVICE_HEALTH_TIMEOUT_MIN + " and " + SERVICE_HEALTH_TIMEOUT_MAX);
        return null;
    }
    var restart = raw.restart === undefined ? SERVICE_DEFAULT_RESTART : raw.restart;
    if (SERVICE_RESTARTS.indexOf(restart) === -1) {
        warn("service.restart must be one of " + SERVICE_RESTARTS.join("/"));
        return null;
    }
    var maxRestarts = raw.maxRestarts === undefined
        ? SERVICE_DEFAULT_MAX_RESTARTS : raw.maxRestarts;
    if (typeof maxRestarts !== "number" || !isFinite(maxRestarts) || Math.floor(maxRestarts) !== maxRestarts) {
        warn("service.maxRestarts must be an integer");
        return null;
    }
    if (maxRestarts < SERVICE_MAX_RESTARTS_MIN || maxRestarts > SERVICE_MAX_RESTARTS_MAX) {
        warn("service.maxRestarts must be between "
             + SERVICE_MAX_RESTARTS_MIN + " and " + SERVICE_MAX_RESTARTS_MAX);
        return null;
    }
    var backoffMs = raw.backoffMs === undefined
        ? SERVICE_DEFAULT_BACKOFF_MS : raw.backoffMs;
    if (typeof backoffMs !== "number" || !isFinite(backoffMs) || Math.floor(backoffMs) !== backoffMs) {
        warn("service.backoffMs must be an integer");
        return null;
    }
    if (backoffMs < SERVICE_BACKOFF_MIN || backoffMs > SERVICE_BACKOFF_MAX) {
        warn("service.backoffMs must be between "
             + SERVICE_BACKOFF_MIN + " and " + SERVICE_BACKOFF_MAX);
        return null;
    }
    return {
        readyProperty: readyProperty,
        errorProperty: errorProperty,
        healthTimeoutMs: timeout,
        restart: restart,
        maxRestarts: maxRestarts,
        backoffMs: backoffMs
    };
}

function _validateTools(raw, files, warn) {
    if (raw === undefined || raw === null)
        return [];
    if (!Array.isArray(raw)) {
        warn("tools must be an array of tables");
        return null;
    }
    var out = [];
    var seenIds = {};
    var seenActions = {};
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
            warn("each [[tools]] entry must be a table");
            return null;
        }
        var keys = Object.keys(entry);
        for (var k = 0; k < keys.length; k++) {
            if (TOOL_KEYS.indexOf(keys[k]) === -1) {
                warn("unknown [[tools]] key '" + keys[k] + "'");
                return null;
            }
        }
        var id = entry.id;
        if (!isString(id) || !_ID_RE.test(id)) {
            warn("invalid tool id '" + id + "'");
            return null;
        }
        if (seenIds[id]) {
            warn("duplicate tool id: '" + id + "'");
            return null;
        }
        seenIds[id] = true;
        var action = entry.action;
        if (!isString(action) || TOOL_ACTIONS.indexOf(action) === -1) {
            warn("tool '" + id + "' action '" + action + "' is not in the vocabulary");
            return null;
        }
        if (seenActions[action]) {
            warn("duplicate tool action: '" + action + "'");
            return null;
        }
        seenActions[action] = true;
        var entryPath = entry.entry;
        if (!isString(entryPath) || !isSafeRelPath(entryPath)) {
            warn("tool '" + id + "' entry must be a safe relative path");
            return null;
        }
        if (!_checkFile(files, entryPath, "tool '" + id + "' entry", "", warn))
            return null;
        var args = [];
        if (entry.args !== undefined) {
            if (!Array.isArray(entry.args)) {
                warn("tool '" + id + "' args must be an array of strings");
                return null;
            }
            for (var a = 0; a < entry.args.length; a++) {
                if (typeof entry.args[a] !== "string") {
                    warn("tool '" + id + "' args must be an array of strings");
                    return null;
                }
                args.push(entry.args[a]);
            }
        }
        var normalized = {
            id: id,
            action: action,
            entry: entryPath,
            args: args
        };
        if (entry.label !== undefined && entry.label !== null) {
            if (!isString(entry.label) || !entry.label.trim()) {
                warn("tool '" + id + "' label must be a non-empty string");
                return null;
            }
            normalized.label = entry.label;
        }
        if (entry.description !== undefined && entry.description !== null) {
            if (!isString(entry.description) || !entry.description.trim()) {
                warn("tool '" + id + "' description must be a non-empty string");
                return null;
            }
            normalized.description = entry.description;
        }
        out.push(normalized);
    }
    return out;
}

function _validateCompositor(raw, category, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (category !== "compositor") {
        warn("compositor table requires category = \"compositor\"");
        return null;
    }
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
        warn("compositor must be a table");
        return null;
    }
    var keys = Object.keys(raw);
    for (var k = 0; k < keys.length; k++) {
        if (COMPOSITOR_KEYS.indexOf(keys[k]) === -1) {
            warn("unknown compositor key '" + keys[k] + "'");
            return null;
        }
    }
    var result = {};
    if (raw.session !== undefined) {
        if (!Array.isArray(raw.session) || raw.session.length === 0) {
            warn("compositor.session must be a non-empty array");
            return null;
        }
        var out = [];
        for (var i = 0; i < raw.session.length; i++) {
            var rule = raw.session[i];
            if (!rule || typeof rule !== "object" || Array.isArray(rule)) {
                warn("compositor.session rules must be tables");
                return null;
            }
            var ruleKeys = Object.keys(rule);
            for (var rk = 0; rk < ruleKeys.length; rk++) {
                if (COMPOSITOR_RULE_KEYS.indexOf(ruleKeys[rk]) === -1) {
                    warn("unknown compositor.session rule key '" + ruleKeys[rk] + "'");
                    return null;
                }
            }
            var normalized = {};
            if (rule.desktop !== undefined) {
                if (!isString(rule.desktop)) {
                    warn("compositor.session desktop must be a non-empty string");
                    return null;
                }
                normalized.desktop = rule.desktop;
            }
            if (rule.env !== undefined) {
                if (!Array.isArray(rule.env) || rule.env.length === 0) {
                    warn("compositor.session env must be a non-empty array");
                    return null;
                }
                var env = [];
                for (var e = 0; e < rule.env.length; e++) {
                    if (!isString(rule.env[e]) || !COMPOSITOR_ENV_RE.test(rule.env[e])) {
                        warn("compositor.session env name '" + rule.env[e] + "' is invalid");
                        return null;
                    }
                    env.push(rule.env[e]);
                }
                normalized.env = env;
            }
            if (rule.desktop === undefined && rule.env === undefined) {
                warn("compositor.session rule needs desktop or env");
                return null;
            }
            if (rule.priority !== undefined) {
                if (typeof rule.priority !== "number" || !isFinite(rule.priority)
                        || Math.floor(rule.priority) !== rule.priority) {
                    warn("compositor.session priority must be an integer");
                    return null;
                }
                normalized.priority = rule.priority;
            }
            out.push(normalized);
        }
        result.session = out;
    }
    if (raw.capabilities !== undefined) {
        if (!Array.isArray(raw.capabilities) || raw.capabilities.length === 0) {
            warn("compositor.capabilities must be a non-empty array");
            return null;
        }
        var capabilities = [];
        for (var cp = 0; cp < raw.capabilities.length; cp++) {
            var capability = raw.capabilities[cp];
            if (!isString(capability) || COMPOSITOR_CAPABILITIES.indexOf(capability) === -1) {
                warn("unknown compositor capability '" + capability + "'");
                return null;
            }
            if (capabilities.indexOf(capability) !== -1) {
                warn("duplicate compositor capability '" + capability + "'");
                return null;
            }
            capabilities.push(capability);
        }
        result.capabilities = capabilities;
    }
    if (raw.outputs_cmd !== undefined) {
        if (!Array.isArray(raw.outputs_cmd) || raw.outputs_cmd.length === 0) {
            warn("compositor.outputs_cmd must be a non-empty array");
            return null;
        }
        var cmds = [];
        for (var c = 0; c < raw.outputs_cmd.length; c++) {
            if (!isString(raw.outputs_cmd[c]) || !raw.outputs_cmd[c].trim()) {
                warn("compositor.outputs_cmd entries must be non-empty strings");
                return null;
            }
            cmds.push(raw.outputs_cmd[c]);
        }
        result.outputs_cmd = cmds;
    }
    if (raw.main !== undefined) {
        if (typeof raw.main !== "boolean") {
            warn("compositor.main must be a boolean");
            return null;
        }
        result.main = raw.main;
    }
    if (raw.start_cmd !== undefined) {
        if (!isString(raw.start_cmd) || !raw.start_cmd.trim()) {
            warn("compositor.start_cmd must be a non-empty string");
            return null;
        }
        result.start_cmd = raw.start_cmd;
    }
    if (Object.keys(result).length === 0) {
        warn("compositor.session must be a non-empty array");
        return null;
    }
    return result;
}

// Normalise one parsed manifest into a record, or null when it fails any
// check. `expectedId` is the root-derived id; `sourceDir` resolves entry
// points; `context.files` is the scan inventory for existence/suffix/symlink.
function validate(raw, expectedId, sourceDir, context) {
    function warn(message) {
        console.warn("PluginManifest: " + message + " at " + sourceDir);
    }
    var files = context && context.files ? context.files : null;

    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
        console.warn("PluginManifest: not a table at " + sourceDir);
        return null;
    }
    if (raw.schemaVersion !== SCHEMA_VERSION) {
        console.warn("PluginManifest: must declare schemaVersion = " + SCHEMA_VERSION
                     + " at " + sourceDir);
        return null;
    }
    var topKeys = Object.keys(raw);
    for (var tk = 0; tk < topKeys.length; tk++) {
        if (TOP_KEYS.indexOf(topKeys[tk]) === -1) {
            console.warn("PluginManifest: unknown manifest key '" + topKeys[tk]
                         + "' (the schema is a closed vocabulary) at " + sourceDir);
            return null;
        }
    }
    if (raw.id !== expectedId) {
        console.warn("PluginManifest: id '" + raw.id + "' does not match the registry id '"
                     + expectedId + "' at " + sourceDir);
        return null;
    }
    var kinds = _validateKinds(raw.kinds, warn);
    if (!kinds)
        return null;
    var hasBarWidget = kinds.indexOf("bar-widget") !== -1;
    if (raw.barWidget !== undefined && raw.barWidgets !== undefined) {
        warn("[barWidget] and [[barWidgets]] are mutually exclusive");
        return null;
    }
    if (raw.barWidget !== undefined && !hasBarWidget) {
        warn("[barWidget] requires the bar-widget kind");
        return null;
    }
    if (raw.barWidgets !== undefined && !hasBarWidget) {
        warn("[[barWidgets]] requires the bar-widget kind");
        return null;
    }
    if (hasBarWidget && raw.barWidget === undefined && raw.barWidgets === undefined) {
        warn("bar-widget kind requires a [barWidget] table or [[barWidgets]] array");
        return null;
    }
    if (hasBarWidget && String(expectedId).indexOf(".") === -1) {
        warn("bar-widget plugin id must be namespaced (contain '.')");
        return null;
    }
    var barWidgetMode = raw.barWidgets !== undefined ? "multi"
        : (raw.barWidget !== undefined ? "single" : "");
    var uiKinds = kinds.filter(function (kind) {
        return kind !== "config";
    });
    var hasSidebar = kinds.indexOf("sidebar") !== -1;
    if (raw.sidebar !== undefined && raw.sidebars !== undefined) {
        warn("[sidebar] and [[sidebars]] are mutually exclusive");
        return null;
    }
    if (raw.sidebar !== undefined && !hasSidebar) {
        warn("[sidebar] requires the sidebar kind");
        return null;
    }
    if (raw.sidebars !== undefined && !hasSidebar) {
        warn("[[sidebars]] requires the sidebar kind");
        return null;
    }
    if (hasSidebar && raw.sidebar === undefined && raw.sidebars === undefined) {
        warn("sidebar kind requires a [sidebar] table or [[sidebars]] array");
        return null;
    }
    var sidebarMode = raw.sidebars !== undefined ? "multi"
        : (raw.sidebar !== undefined ? "single" : "");
    var entryKinds = uiKinds.filter(function (kind) {
        if (kind === "bar-widget" && barWidgetMode === "multi")
            return false;
        if (kind === "sidebar" && sidebarMode === "multi")
            return false;
        return true;
    });
    var forbiddenKinds = [];
    if (barWidgetMode === "multi")
        forbiddenKinds.push("bar-widget");
    if (sidebarMode === "multi")
        forbiddenKinds.push("sidebar");
    var entryPoints = _validateEntryPoints(
        raw.entryPoints, entryKinds, files, warn,
        forbiddenKinds.length > 0 ? forbiddenKinds : null);
    if (!entryPoints)
        return null;
    var dependencies = _validateDependencies(raw.dependencies, expectedId, warn);
    if (!dependencies)
        return null;
    var settings = _validateSettings(raw.settings, files, warn);
    if (!settings)
        return null;
    var actions = _validateActions(raw.actions, warn);
    if (!actions)
        return null;
    var tools = _validateTools(raw.tools, files, warn);
    if (!tools)
        return null;
    var barWidgets = [];
    var barWidget = null;
    if (barWidgetMode === "single") {
        barWidget = _validateBarWidget(raw.barWidget, expectedId, files, warn);
        if (!barWidget)
            return null;
        var singleWidget = {
            id: expectedId,
            icon: barWidget.icon,
            entry: entryPoints["bar-widget"],
            orientations: barWidget.orientations,
            defaults: barWidget.defaults,
            materialPill: barWidget.materialPill,
            palette: barWidget.palette,
            singleton: false
        };
        if (barWidget.options !== undefined)
            singleWidget.options = barWidget.options;
        if (barWidget.verticalMode !== undefined)
            singleWidget.verticalMode = barWidget.verticalMode;
        barWidgets = [singleWidget];
    } else if (barWidgetMode === "multi") {
        barWidgets = _validateBarWidgets(raw.barWidgets, expectedId, files, warn);
        if (!barWidgets)
            return null;
    }
    barWidget = barWidgets.length > 0 ? barWidgets[0] : null;
    var sidebar = null;
    var sidebars = [];
    if (sidebarMode === "single") {
        sidebar = _validateSidebar(raw.sidebar, expectedId, warn);
        if (hasSidebar && !sidebar)
            return null;
        if (sidebar !== null)
            sidebars = [Object.assign({}, sidebar, {entry: entryPoints["sidebar"]})];
    } else if (sidebarMode === "multi") {
        sidebars = _validateSidebars(raw.sidebars, expectedId, files, warn);
        if (!sidebars)
            return null;
        var firstSidebar = sidebars[0];
        sidebar = {
            id: firstSidebar.id,
            icon: firstSidebar.icon,
            side: firstSidebar.side,
            aliases: firstSidebar.aliases,
            width: firstSidebar.width
        };
    }
    var hasService = kinds.indexOf("service") !== -1;
    if (raw.service !== undefined && !hasService) {
        warn("[service] requires the service kind");
        return null;
    }
    var service = _validateService(raw.service, warn);
    if (hasService && raw.service !== undefined && !service)
        return null;
    var category = raw.category || "";
    var compositor = _validateCompositor(raw.compositor, category, warn);
    if (category === "compositor" && !compositor) {
        warn("compositor plugins must declare [compositor].session");
        return null;
    }
    if (category === "compositor" && compositor && !compositor.session) {
        warn("compositor.session must be a non-empty array");
        return null;
    }

    var order = raw.order === undefined ? 0 : raw.order;
    if (typeof order !== "number" || !isFinite(order)) {
        console.warn("PluginManifest: order must be an integer at " + sourceDir);
        return null;
    }
    var label = raw.label === undefined ? expectedId : raw.label;
    if (!isString(label)) {
        console.warn("PluginManifest: label must be a non-empty string at " + sourceDir);
        return null;
    }

    var dir = String(sourceDir).replace(/\/$/, "");
    var entryUrls = {};
    for (var i = 0; i < uiKinds.length; i++) {
        if (entryPoints[uiKinds[i]] !== undefined)
            entryUrls[uiKinds[i]] = fileUrl(dir + "/" + entryPoints[uiKinds[i]]);
    }
    for (var bw = 0; bw < barWidgets.length; bw++) {
        var widget = barWidgets[bw];
        widget.entryUrl = fileUrl(dir + "/" + widget.entry);
        if (widget.options !== undefined)
            widget.optionsUrl = fileUrl(dir + "/" + widget.options);
    }
    for (var sb = 0; sb < sidebars.length; sb++)
        sidebars[sb].entryUrl = fileUrl(dir + "/" + sidebars[sb].entry);

    var settingsRoutes = [];
    var settingsAnchors = [];
    for (var j = 0; j < settings.length; j++) {
        var entry = settings[j];
        if (entry.source !== undefined) {
            entry.sourceUrl = fileUrl(dir + "/" + entry.source);
            settingsRoutes.push(entry);
        } else if (entry.controls !== undefined) {
            // Schema routes (S0-3b) render from the controls; the host owns
            // the generic page, so no per-plugin source URL is needed.
            settingsRoutes.push(entry);
        } else {
            settingsAnchors.push(entry);
        }
    }
    var toolEntries = [];
    for (var ti = 0; ti < tools.length; ti++) {
        var tool = tools[ti];
        toolEntries.push(Object.assign({}, tool, {
            entryUrl: fileUrl(dir + "/" + tool.entry)
        }));
    }

    return {
        id: expectedId,
        domain: String(sourceDir).replace(/\/$/, "").split("/").pop(),
        dir: dir,
        label: label,
        kinds: kinds,
        category: category,
        order: order,
        entryPoints: entryPoints,
        entryUrls: entryUrls,
        settingsRoutes: settingsRoutes,
        settingsAnchors: settingsAnchors,
        actions: actions,
        tools: toolEntries,
        dependencies: dependencies,
        barWidget: barWidget,
        barWidgets: barWidgets,
        sidebar: sidebar,
        sidebars: sidebars,
        service: service,
        compositor: compositor
    };
}

function baselineRecord(raw, expectedId, sourceDir) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return null;
    if (raw.schemaVersion !== SCHEMA_VERSION || raw.id !== expectedId)
        return null;
    var dir = String(sourceDir).replace(/\/$/, "");
    var category = typeof raw.category === "string" ? raw.category : "";
    var label = isString(raw.label) ? raw.label : expectedId;
    var order = typeof raw.order === "number" && isFinite(raw.order) ? raw.order : 0;
    var settingsRoutes = [];
    var settingsAnchors = [];
    var rawSettings = Array.isArray(raw.settings) ? raw.settings : [];
    for (var i = 0; i < rawSettings.length; i += 1) {
        var entry = rawSettings[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry))
            continue;
        var normalized = {
            id: isString(entry.id) ? entry.id : "",
            aliases: _strList(entry.aliases)
        };
        if (entry.route !== undefined)
            settingsAnchors.push(normalized);
        else
            settingsRoutes.push(normalized);
    }
    var actions = [];
    var rawActions = Array.isArray(raw.actions) ? raw.actions : [];
    for (var j = 0; j < rawActions.length; j += 1) {
        var action = rawActions[j];
        if (!action || typeof action !== "object" || Array.isArray(action))
            continue;
        var actionId = isString(action.id) ? action.id : "";
        var target = isString(action.target) ? action.target : "";
        if (!actionId && !target)
            continue;
        actions.push({id: actionId, target: target});
    }
    var tools = [];
    var rawTools = Array.isArray(raw.tools) ? raw.tools : [];
    for (var t = 0; t < rawTools.length; t += 1) {
        var tool = rawTools[t];
        if (!tool || typeof tool !== "object" || Array.isArray(tool))
            continue;
        var toolId = isString(tool.id) ? tool.id : "";
        var toolAction = isString(tool.action) ? tool.action : "";
        if (!toolId && !toolAction)
            continue;
        tools.push({id: toolId, action: toolAction});
    }
    var dependencies = _strList(raw.dependencies);
    var barWidgets = [];
    if (Array.isArray(raw.barWidgets)) {
        for (var bw = 0; bw < raw.barWidgets.length; bw += 1) {
            var widget = raw.barWidgets[bw];
            if (!widget || typeof widget !== "object" || Array.isArray(widget))
                continue;
            barWidgets.push({id: isString(widget.id) ? widget.id : expectedId});
        }
    } else if (raw.barWidget && typeof raw.barWidget === "object" && !Array.isArray(raw.barWidget)) {
        barWidgets.push({id: isString(raw.barWidget.id) ? raw.barWidget.id : expectedId});
    }
    var sidebars = [];
    if (Array.isArray(raw.sidebars)) {
        for (var sbi = 0; sbi < raw.sidebars.length; sbi += 1) {
            var panel = raw.sidebars[sbi];
            if (!panel || typeof panel !== "object" || Array.isArray(panel))
                continue;
            sidebars.push({
                id: isString(panel.id) ? panel.id : expectedId,
                aliases: _strList(panel.aliases)
            });
        }
    } else if (raw.sidebar && typeof raw.sidebar === "object" && !Array.isArray(raw.sidebar)) {
        sidebars.push({
            id: isString(raw.sidebar.id) ? raw.sidebar.id : expectedId,
            aliases: _strList(raw.sidebar.aliases)
        });
    }
    var sidebar = sidebars.length > 0 ? sidebars[0] : null;
    return {
        id: expectedId,
        domain: dir.split("/").pop(),
        dir: dir,
        label: label,
        kinds: Array.isArray(raw.kinds) ? raw.kinds.slice() : [],
        category: category,
        order: order,
        settingsRoutes: settingsRoutes,
        settingsAnchors: settingsAnchors,
        actions: actions,
        tools: tools,
        dependencies: dependencies,
        barWidget: barWidgets.length > 0 ? barWidgets[0] : null,
        barWidgets: barWidgets,
        sidebar: sidebar,
        sidebars: sidebars
    };
}
