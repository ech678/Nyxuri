.pragma library

.import "ProtocolSpec.js" as ProtocolSpec

// PluginManifest — table-driven interpreter over ProtocolSpec.js (generated from
// nyxuri/deploy/protocol_spec.json). Pure functions mirroring
// nyxuri/deploy/manifest.py.

var _SPEC = ProtocolSpec.SPEC;
var _M = _SPEC.manifest;
var _PATTERNS = _M.patterns;
var _SETTINGS_SPEC = _M.settings;
var _BW_SPEC = _M.barWidget;
var _SB_SPEC = _M.sidebar;
var _SVC_SPEC = _M.service;
var _CMP_SPEC = _M.compositor;
var _TOOL_SPEC = _M.tools;

var SCHEMA_VERSION = _M.schemaVersion;
var KIND_CONFIG = _M.kindConfig;
var KIND_BAR_WIDGET = _M.kindBarWidget;
var KIND_SIDEBAR = _M.kindSidebar;
var KINDS = _M.kinds;
var UI_KINDS = KINDS.filter(function (kind) {
    return kind !== KIND_CONFIG;
});

var TOP_KEYS = _M.topKeys;
var RETIRED_KEYS = _M.retiredKeys;
var SETTINGS_KEYS = _SETTINGS_SPEC.entryKeys;
var ACTION_KEYS = _SETTINGS_SPEC.actionKeys;
var ACTION_SEARCH_KEYS = _SETTINGS_SPEC.actionSearchKeys;
var CONTROL_TYPES = _SETTINGS_SPEC.controlTypes;
var CONTROL_KEYS = _SETTINGS_SPEC.controlKeys;
var CONTROL_OPTION_KEYS = _SETTINGS_SPEC.controlOptionKeys;
var CONFIRMATIONS = _SETTINGS_SPEC.confirmations;
var AVAILABILITY = _SETTINGS_SPEC.availability;

var BAR_WIDGET_KEYS = _BW_SPEC.keys;
var BAR_WIDGET_ITEM_KEYS = _BW_SPEC.itemKeys;
var BAR_WIDGET_ORIENTATIONS = _BW_SPEC.orientations;
var BAR_WIDGET_VERTICAL_MODES = _BW_SPEC.verticalModes;
var BAR_WIDGET_PALETTES = _BW_SPEC.palettes;
var BAR_WIDGET_DEFAULTS = _BW_SPEC.defaults;

var SIDEBAR_KEYS = _SB_SPEC.keys;
var SIDEBAR_ITEM_KEYS = _SB_SPEC.itemKeys;
var SIDEBAR_SIDES = _SB_SPEC.sides;
var SIDEBAR_WIDTH_MIN = _SB_SPEC.widthMin;
var SIDEBAR_WIDTH_MAX = _SB_SPEC.widthMax;
var SIDEBAR_DEFAULT_WIDTH = _SB_SPEC.defaultWidth;
var SIDEBAR_BUILTIN_VOCABULARY = _SPEC.shared.sidebarBuiltinVocabulary;

var SERVICE_KEYS = _SVC_SPEC.keys;
var SERVICE_RESTARTS = _SVC_SPEC.restarts;
var SERVICE_HEALTH_TIMEOUT_MIN = _SVC_SPEC.bounds.healthTimeoutMs[0];
var SERVICE_HEALTH_TIMEOUT_MAX = _SVC_SPEC.bounds.healthTimeoutMs[1];
var SERVICE_DEFAULT_HEALTH_TIMEOUT = _SVC_SPEC.defaults.healthTimeoutMs;
var SERVICE_MAX_RESTARTS_MIN = _SVC_SPEC.bounds.maxRestarts[0];
var SERVICE_MAX_RESTARTS_MAX = _SVC_SPEC.bounds.maxRestarts[1];
var SERVICE_DEFAULT_MAX_RESTARTS = _SVC_SPEC.defaults.maxRestarts;
var SERVICE_BACKOFF_MIN = _SVC_SPEC.bounds.backoffMs[0];
var SERVICE_BACKOFF_MAX = _SVC_SPEC.bounds.backoffMs[1];
var SERVICE_DEFAULT_BACKOFF_MS = _SVC_SPEC.defaults.backoffMs;
var SERVICE_DEFAULT_READY_PROPERTY = _SVC_SPEC.defaults.readyProperty;
var SERVICE_DEFAULT_ERROR_PROPERTY = _SVC_SPEC.defaults.errorProperty;
var SERVICE_DEFAULT_RESTART = _SVC_SPEC.defaults.restart;

var COMPOSITOR_CATEGORY = _CMP_SPEC.category;
var COMPOSITOR_KEYS = _CMP_SPEC.keys;
var COMPOSITOR_CAPABILITIES = _CMP_SPEC.capabilities;
var COMPOSITOR_RULE_KEYS = _CMP_SPEC.ruleKeys;

var TOOL_ACTIONS = _TOOL_SPEC.actions;
var TOOL_KEYS = _TOOL_SPEC.keys;

var _ID_RE = new RegExp("^(?:" + _PATTERNS.id + ")$");
var _BAR_WIDGET_DEFAULT_KEY_RE = new RegExp(_PATTERNS.barWidgetDefaultKey);
var SIDEBAR_ALIAS_RE = new RegExp(_PATTERNS.sidebarAlias);
var QML_PROPERTY_RE = new RegExp(_PATTERNS.qmlProperty);
var COMPOSITOR_ENV_RE = new RegExp(_PATTERNS.compositorEnv);

// --- Generic table-driven helpers ---

function isString(value) {
    return typeof value === "string" && value.length > 0;
}

function _isNonEmptyText(value) {
    return typeof value === "string" && value.trim().length > 0;
}

function isNumber(value) {
    return typeof value === "number" && isFinite(value);
}

function _isInt(value) {
    return typeof value === "number" && isFinite(value) && Math.floor(value) === value;
}

function _isPlainObject(value) {
    return !!value && typeof value === "object" && !Array.isArray(value);
}

function _checkKeys(obj, allowed, label, warn) {
    var keys = Object.keys(obj);
    for (var i = 0; i < keys.length; i++) {
        if (allowed.indexOf(keys[i]) === -1) {
            warn(label + " '" + keys[i] + "'");
            return false;
        }
    }
    return true;
}

function _checkIntRange(value, fieldName, low, high, warn) {
    if (!_isInt(value)) {
        warn(fieldName + " must be an integer");
        return false;
    }
    if (value < low || value > high) {
        warn(fieldName + " must be between " + low + " and " + high);
        return false;
    }
    return true;
}

function _checkSectionMode(raw, kinds, kind, singleKey, multiKey, warn) {
    var hasKind = kinds.indexOf(kind) !== -1;
    var hasSingle = raw[singleKey] !== undefined;
    var hasMulti = raw[multiKey] !== undefined;
    if (hasSingle && hasMulti) {
        warn("[" + singleKey + "] and [[" + multiKey + "]] are mutually exclusive");
        return null;
    }
    if (hasSingle && !hasKind) {
        warn("[" + singleKey + "] requires the " + kind + " kind");
        return null;
    }
    if (hasMulti && !hasKind) {
        warn("[[" + multiKey + "]] requires the " + kind + " kind");
        return null;
    }
    if (hasKind && !hasSingle && !hasMulti) {
        warn(kind + " kind requires a [" + singleKey + "] table or [[" + multiKey + "]] array");
        return null;
    }
    return hasMulti ? "multi" : (hasSingle ? "single" : "");
}

function _validateNonEmptyStrList(raw, label, itemCheck, warn) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn(label + " must be a non-empty array");
        return null;
    }
    var out = [];
    for (var i = 0; i < raw.length; i++) {
        var item = raw[i];
        if (!_isNonEmptyText(item)) {
            warn(label + " entries must be non-empty strings");
            return null;
        }
        if (itemCheck && !itemCheck(item))
            return null;
        out.push(item);
    }
    return out;
}

function isReservedThirdPartyDomain(id, firstPartyDomains) {
    var key = String(id || "");
    if (!key || !firstPartyDomains || !firstPartyDomains.length)
        return false;
    return firstPartyDomains.indexOf(key) !== -1;
}

function isSafeRelPath(value) {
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

// Absolute file:// URL — Loader sources are never relative (loader-form.md).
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

// --- Section validators ---

function _validateKinds(raw, warn) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("kinds must be a non-empty array");
        return null;
    }
    var seen = Object.create(null);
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
        var dep = raw[i];
        if (!isString(dep)) {
            warn("manifest key 'dependencies' entries must be non-empty strings");
            return null;
        }
        if (dep === expectedId) {
            warn("dependency '" + dep + "' must not be the plugin itself");
            return null;
        }
        if (!_ID_RE.test(dep)) {
            warn("invalid dependency plugin id '" + dep + "'");
            return null;
        }
        if (seen[dep]) {
            warn("duplicate dependency '" + dep + "'");
            return null;
        }
        seen[dep] = true;
        out.push(dep);
    }
    return out;
}

function _validateEntryPoints(raw, uiKinds, files, warn, forbiddenKinds) {
    var rawMap = raw === undefined || raw === null ? {} : raw;
    if (!_isPlainObject(rawMap)) {
        warn("entryPoints must be a table of kind = \"path\" entries");
        return null;
    }
    if (forbiddenKinds) {
        for (var f = 0; f < forbiddenKinds.length; f++) {
            if (rawMap[forbiddenKinds[f]] !== undefined) {
                warn("entryPoints must not declare '" + forbiddenKinds[f]
                     + "' when its per-entry array is used; each entry declares its own entry");
                return null;
            }
        }
    }
    var keys = Object.keys(rawMap);
    if (keys.length !== uiKinds.length) {
        warn("entryPoints must declare exactly the ui kinds [" + uiKinds.join(", ") + "]");
        return null;
    }
    var out = {};
    for (var i = 0; i < uiKinds.length; i++) {
        var kind = uiKinds[i];
        var value = rawMap[kind];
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

function _validateControls(settingsId, raw, warn, seenControlKeys) {
    if (!Array.isArray(raw) || raw.length === 0) {
        warn("settings '" + settingsId + "' controls must be a non-empty array");
        return null;
    }
    var out = [];
    var seen = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var control = raw[i];
        if (!_isPlainObject(control)) {
            warn("settings '" + settingsId + "' controls entries must be tables");
            return null;
        }
        if (!_checkKeys(control, CONTROL_KEYS, "settings '" + settingsId + "' control key", warn))
            return null;
        var key = control.key;
        if (!isString(key) || !_ID_RE.test(key) || key.indexOf(".") !== -1 || key.indexOf(":") !== -1) {
            warn("settings '" + settingsId + "' control key '" + key + "' must be a leaf stable id");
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
            warn("settings '" + settingsId + "' control '" + key + "' type must be one of " + CONTROL_TYPES.join("/"));
            return null;
        }
        if (!_isNonEmptyText(control.title)) {
            warn("control '" + key + "' needs a title");
            return null;
        }
        var normalized = {key: key, type: type, title: control.title};
        var optFields = ["description", "icon"];
        for (var ofi = 0; ofi < optFields.length; ofi++) {
            var optKey = optFields[ofi];
            if (control[optKey] !== undefined && control[optKey] !== null) {
                if (!_isNonEmptyText(control[optKey])) {
                    warn("control '" + key + "' " + optKey + " must be a non-empty string");
                    return null;
                }
                normalized[optKey] = control[optKey];
            }
        }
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
                if (!_isPlainObject(option)) {
                    warn("control '" + key + "' options entries must be tables");
                    return null;
                }
                if (!_checkKeys(option, CONTROL_OPTION_KEYS, "control '" + key + "' option key", warn))
                    return null;
                if (!_isNonEmptyText(option.value) || !_isNonEmptyText(option.label)) {
                    warn("control '" + key + "' options need value and label");
                    return null;
                }
                if (values.indexOf(option.value) !== -1) {
                    warn("control '" + key + "' duplicate option value '" + option.value + "'");
                    return null;
                }
                values.push(option.value);
                normalizedOptions.push(option.icon !== undefined && option.icon !== null
                                       ? option : {value: option.value, label: option.label});
            }
            normalized.options = normalizedOptions;
            if (hasDefault) {
                if (!_isNonEmptyText(control.default) || values.indexOf(control.default) === -1) {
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
            if (type === "switch") {
                if (typeof control.default !== "boolean") {
                    warn("control '" + key + "' default has the wrong type");
                    return null;
                }
            } else if (!_isNonEmptyText(control.default)) {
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
    var seen = Object.create(null);
    var routes = Object.create(null);
    var seenControlKeys = {};
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!_isPlainObject(entry)) {
            warn("each [[settings]] entry must be a table");
            return null;
        }
        if (!_checkKeys(entry, SETTINGS_KEYS, "unknown [[settings]] key", warn))
            return null;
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
        if (!_isNonEmptyText(entry.title) || !_isNonEmptyText(entry.context) || !_isNonEmptyText(entry.icon)) {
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
        if (forms[0] === "source" || forms[0] === "controls") {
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
            if (!_isNonEmptyText(entry.description) || !_isNonEmptyText(entry.group)) {
                warn("settings route '" + id + "' needs description and group");
                return null;
            }
            var order = entry.order === undefined ? 0 : entry.order;
            if (!_isInt(order)) {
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
    for (var j = 0; j < raw.length; j++) {
        var rawEntry = raw[j];
        if (rawEntry.route !== undefined) {
            if (!_isNonEmptyText(rawEntry.route) || !routes[rawEntry.route]) {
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
    var seen = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!_isPlainObject(entry)) {
            warn("each [[actions]] entry must be a table");
            return null;
        }
        if (!_checkKeys(entry, ACTION_KEYS, "unknown [[actions]] key", warn))
            return null;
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
        if (!_isNonEmptyText(entry.target) || !_isNonEmptyText(entry.method)) {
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
        if (!_isPlainObject(search)) {
            warn("action '" + id + "' must declare a search table");
            return null;
        }
        if (!_checkKeys(search, ACTION_SEARCH_KEYS, "unknown action search key", warn))
            return null;
        if (!_isNonEmptyText(search.title) || !_isNonEmptyText(search.description)
                || !_isNonEmptyText(search.context) || !_isNonEmptyText(search.icon)) {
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
    if (!_isNonEmptyText(raw.icon)) {
        warn(prefix + ".icon must be a non-empty string");
        return null;
    }
    var out = {icon: raw.icon, orientations: BAR_WIDGET_DEFAULTS.orientations.slice(), defaults: {}};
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
    if (out.orientations.indexOf("vertical") !== -1) {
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
        if (!_isPlainObject(raw.defaults)) {
            warn(prefix + ".defaults must be a table");
            return null;
        }
        var defaults = {};
        var defaultKeys = Object.keys(raw.defaults);
        for (var d = 0; d < defaultKeys.length; d++) {
            var key = defaultKeys[d];
            if (!_BAR_WIDGET_DEFAULT_KEY_RE.test(key)) {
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
            } else if (typeof value === "boolean" || isNumber(value) || typeof value === "string") {
                defaults[key] = value;
            } else {
                warn(prefix + ".defaults '" + key + "' must be a scalar or string array");
                return null;
            }
        }
        out.defaults = defaults;
    }
    var materialPill = raw.materialPill === undefined ? BAR_WIDGET_DEFAULTS.materialPill : raw.materialPill;
    if (typeof materialPill !== "boolean") {
        warn(prefix + ".materialPill must be a boolean");
        return null;
    }
    var palette = raw.palette === undefined ? BAR_WIDGET_DEFAULTS.palette : raw.palette;
    if (!isString(palette) || BAR_WIDGET_PALETTES.indexOf(palette) === -1) {
        warn(prefix + ".palette '" + palette + "' is invalid: must be one of " + BAR_WIDGET_PALETTES.join("/"));
        return null;
    }
    out.materialPill = materialPill;
    out.palette = palette;
    return out;
}

function _validateBarWidget(raw, expectedId, files, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!_isPlainObject(raw)) {
        warn("barWidget must be a table");
        return null;
    }
    if (!_checkKeys(raw, BAR_WIDGET_KEYS, "unknown barWidget key", warn))
        return null;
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
        if (!_isPlainObject(entry)) {
            warn("each [[barWidgets]] entry must be a table");
            return null;
        }
        if (!_checkKeys(entry, BAR_WIDGET_ITEM_KEYS, "unknown [[barWidgets]] key", warn))
            return null;
        var widgetId = entry.id;
        if (!_isNonEmptyText(widgetId) || !_ID_RE.test(widgetId)) {
            warn("invalid bar widget id '" + widgetId + "'");
            return null;
        }
        if (widgetId.indexOf(".") === -1) {
            warn("bar widget id must be namespaced (contain '.')");
            return null;
        }
        if (widgetId !== expectedId) {
            var ext = expectedId + ".";
            var suffix = widgetId.indexOf(ext) === 0 ? widgetId.slice(ext.length) : "";
            if (!suffix || !_ID_RE.test(suffix)) {
                warn("bar widget id '" + widgetId + "' must be '" + expectedId + "' or '" + expectedId + ".<suffix>'");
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
        var singleton = entry.singleton === undefined ? BAR_WIDGET_DEFAULTS.singleton : entry.singleton;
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
    var rawId = raw.id === undefined && !requireId ? expectedId : raw.id;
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
        warn(prefix + ".id '" + rawId + "' must be '" + expectedId + "' or '" + expectedId + ".<suffix>'");
        return null;
    }
    if (!_isNonEmptyText(raw.icon)) {
        warn(prefix + ".icon must be a non-empty string");
        return null;
    }
    if (SIDEBAR_SIDES.indexOf(raw.side) === -1) {
        warn(prefix + ".side must be 'left' or 'right'");
        return null;
    }
    var aliases = [];
    if (raw.aliases !== undefined) {
        var seen = Object.create(null);
        aliases = _validateNonEmptyStrList(raw.aliases, prefix + ".aliases", function (alias) {
            if (alias !== alias.toLowerCase()) {
                warn("sidebar alias '" + alias + "' must be lowercase");
                return false;
            }
            if (!SIDEBAR_ALIAS_RE.test(alias)) {
                warn("invalid sidebar alias '" + alias + "'");
                return false;
            }
            if (SIDEBAR_BUILTIN_VOCABULARY.indexOf(alias) !== -1) {
                warn("sidebar alias '" + alias + "' collides with a built-in sidebar role");
                return false;
            }
            if (seen[alias]) {
                warn("duplicate sidebar alias '" + alias + "'");
                return false;
            }
            seen[alias] = true;
            return true;
        }, warn);
        if (!aliases)
            return null;
    }
    var width = raw.width === undefined ? SIDEBAR_DEFAULT_WIDTH : raw.width;
    if (!_checkIntRange(width, prefix + ".width", SIDEBAR_WIDTH_MIN, SIDEBAR_WIDTH_MAX, warn))
        return null;
    return {id: rawId, icon: raw.icon, side: raw.side, aliases: aliases, width: width};
}

function _validateSidebar(raw, expectedId, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!_isPlainObject(raw)) {
        warn("sidebar must be a table");
        return null;
    }
    if (!_checkKeys(raw, SIDEBAR_KEYS, "unknown sidebar key", warn))
        return null;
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
        if (!_isPlainObject(entry)) {
            warn("each [[sidebars]] entry must be a table");
            return null;
        }
        if (!_checkKeys(entry, SIDEBAR_ITEM_KEYS, "unknown [[sidebars]] key", warn))
            return null;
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
        if (!isString(entry.entry) || !isSafeRelPath(entry.entry)) {
            warn("sidebar '" + rawId + "' entry must be a safe relative path");
            return null;
        }
        if (!_checkFile(files, entry.entry, "sidebar '" + rawId + "' entry", ".qml", warn))
            return null;
        var fields = _normalizeSidebarFields(entry, expectedId, "sidebar '" + rawId + "'", true, true, warn);
        if (!fields)
            return null;
        out.push(Object.assign({}, fields, {entry: entry.entry}));
    }
    return out;
}

function _validateService(raw, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (!_isPlainObject(raw)) {
        warn("service must be a table");
        return null;
    }
    if (!_checkKeys(raw, SERVICE_KEYS, "unknown service key", warn))
        return null;
    function prop(fieldName, fallback) {
        var value = raw[fieldName] === undefined ? fallback : raw[fieldName];
        if (!isString(value) || !QML_PROPERTY_RE.test(value)) {
            warn("service." + fieldName + " must be a safe QML property name");
            return null;
        }
        return value;
    }
    var readyProperty = prop("readyProperty", SERVICE_DEFAULT_READY_PROPERTY);
    if (readyProperty === null)
        return null;
    var errorProperty = prop("errorProperty", SERVICE_DEFAULT_ERROR_PROPERTY);
    if (errorProperty === null)
        return null;
    if (readyProperty === errorProperty) {
        warn("service.readyProperty and service.errorProperty must differ");
        return null;
    }
    var timeout = raw.healthTimeoutMs === undefined ? SERVICE_DEFAULT_HEALTH_TIMEOUT : raw.healthTimeoutMs;
    if (!_checkIntRange(timeout, "service.healthTimeoutMs", SERVICE_HEALTH_TIMEOUT_MIN, SERVICE_HEALTH_TIMEOUT_MAX, warn))
        return null;
    var restart = raw.restart === undefined ? SERVICE_DEFAULT_RESTART : raw.restart;
    if (SERVICE_RESTARTS.indexOf(restart) === -1) {
        warn("service.restart must be one of " + SERVICE_RESTARTS.join("/"));
        return null;
    }
    var maxRestarts = raw.maxRestarts === undefined ? SERVICE_DEFAULT_MAX_RESTARTS : raw.maxRestarts;
    if (!_checkIntRange(maxRestarts, "service.maxRestarts", SERVICE_MAX_RESTARTS_MIN, SERVICE_MAX_RESTARTS_MAX, warn))
        return null;
    var backoffMs = raw.backoffMs === undefined ? SERVICE_DEFAULT_BACKOFF_MS : raw.backoffMs;
    if (!_checkIntRange(backoffMs, "service.backoffMs", SERVICE_BACKOFF_MIN, SERVICE_BACKOFF_MAX, warn))
        return null;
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
    var seenIds = Object.create(null);
    var seenActions = Object.create(null);
    for (var i = 0; i < raw.length; i++) {
        var entry = raw[i];
        if (!_isPlainObject(entry)) {
            warn("each [[tools]] entry must be a table");
            return null;
        }
        if (!_checkKeys(entry, TOOL_KEYS, "unknown [[tools]] key", warn))
            return null;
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
        var normalized = {id: id, action: action, entry: entryPath, args: args};
        var optFields = ["label", "description"];
        for (var fi = 0; fi < optFields.length; fi++) {
            var fn = optFields[fi];
            if (entry[fn] !== undefined && entry[fn] !== null) {
                if (!_isNonEmptyText(entry[fn])) {
                    warn("tool '" + id + "' " + fn + " must be a non-empty string");
                    return null;
                }
                normalized[fn] = entry[fn];
            }
        }
        out.push(normalized);
    }
    return out;
}

function _validateCompositorSession(rawSession, warn) {
    if (!Array.isArray(rawSession) || rawSession.length === 0) {
        warn("compositor.session must be a non-empty array");
        return null;
    }
    var out = [];
    for (var i = 0; i < rawSession.length; i++) {
        var rule = rawSession[i];
        if (!_isPlainObject(rule)) {
            warn("compositor.session rules must be tables");
            return null;
        }
        if (!_checkKeys(rule, COMPOSITOR_RULE_KEYS, "unknown compositor.session rule key", warn))
            return null;
        var normalized = {};
        if (rule.desktop !== undefined) {
            if (!_isNonEmptyText(rule.desktop)) {
                warn("compositor.session desktop must be a non-empty string");
                return null;
            }
            normalized.desktop = rule.desktop;
        }
        if (rule.env !== undefined) {
            var env = _validateNonEmptyStrList(rule.env, "compositor.session env", function (name) {
                if (!COMPOSITOR_ENV_RE.test(name)) {
                    warn("compositor.session env name '" + name + "' is invalid");
                    return false;
                }
                return true;
            }, warn);
            if (!env)
                return null;
            normalized.env = env;
        }
        if (rule.desktop === undefined && rule.env === undefined) {
            warn("compositor.session rule needs desktop or env");
            return null;
        }
        if (rule.priority !== undefined) {
            if (!_isInt(rule.priority)) {
                warn("compositor.session priority must be an integer");
                return null;
            }
            normalized.priority = rule.priority;
        }
        out.push(normalized);
    }
    return out;
}

function _validateCompositor(raw, category, warn) {
    if (raw === undefined || raw === null)
        return null;
    if (category !== COMPOSITOR_CATEGORY) {
        warn("compositor table requires category = \"compositor\"");
        return null;
    }
    if (!_isPlainObject(raw)) {
        warn("compositor must be a table");
        return null;
    }
    if (!_checkKeys(raw, COMPOSITOR_KEYS, "unknown compositor key", warn))
        return null;
    var result = {};
    if (raw.session !== undefined) {
        var session = _validateCompositorSession(raw.session, warn);
        if (!session)
            return null;
        result.session = session;
    }
    if (raw.capabilities !== undefined) {
        var seenCaps = Object.create(null);
        var capabilities = _validateNonEmptyStrList(raw.capabilities, "compositor.capabilities", function (cap) {
            if (COMPOSITOR_CAPABILITIES.indexOf(cap) === -1) {
                warn("unknown compositor capability '" + cap + "'");
                return false;
            }
            if (seenCaps[cap]) {
                warn("duplicate compositor capability '" + cap + "'");
                return false;
            }
            seenCaps[cap] = true;
            return true;
        }, warn);
        if (!capabilities)
            return null;
        result.capabilities = capabilities;
    }
    if (raw.outputs_cmd !== undefined) {
        var cmds = _validateNonEmptyStrList(raw.outputs_cmd, "compositor.outputs_cmd", null, warn);
        if (!cmds)
            return null;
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
        if (!_isNonEmptyText(raw.start_cmd)) {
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

function validate(raw, expectedId, sourceDir, context) {
    function warn(message) {
        console.warn("PluginManifest: " + message + " at " + sourceDir);
    }
    var files = context && context.files ? context.files : null;
    if (!_isPlainObject(raw)) {
        warn("not a table");
        return null;
    }
    var topKeys = Object.keys(raw);
    for (var tk = 0; tk < topKeys.length; tk++) {
        var key = topKeys[tk];
        if (Object.prototype.hasOwnProperty.call(RETIRED_KEYS, key)) {
            warn("manifest key '" + key + "' is " + RETIRED_KEYS[key]);
            return null;
        }
        if (TOP_KEYS.indexOf(key) === -1) {
            warn("unknown manifest key '" + key + "' (the schema is a closed vocabulary)");
            return null;
        }
    }
    if (raw.schemaVersion !== SCHEMA_VERSION) {
        warn("must declare schemaVersion = " + SCHEMA_VERSION);
        return null;
    }
    if (raw.id !== expectedId) {
        warn("id '" + raw.id + "' does not match the registry id '" + expectedId + "'");
        return null;
    }
    var kinds = _validateKinds(raw.kinds, warn);
    if (!kinds)
        return null;
    var barWidgetMode = _checkSectionMode(raw, kinds, KIND_BAR_WIDGET, "barWidget", "barWidgets", warn);
    if (barWidgetMode === null)
        return null;
    if (kinds.indexOf(KIND_BAR_WIDGET) !== -1 && String(expectedId).indexOf(".") === -1) {
        warn("bar-widget plugin id must be namespaced (contain '.')");
        return null;
    }
    var sidebarMode = _checkSectionMode(raw, kinds, KIND_SIDEBAR, "sidebar", "sidebars", warn);
    if (sidebarMode === null)
        return null;
    var uiKinds = kinds.filter(function (k) { return k !== KIND_CONFIG; });
    var forbiddenKinds = [];
    if (barWidgetMode === "multi")
        forbiddenKinds.push(KIND_BAR_WIDGET);
    if (sidebarMode === "multi")
        forbiddenKinds.push(KIND_SIDEBAR);
    var entryKinds = uiKinds.filter(function (k) { return forbiddenKinds.indexOf(k) === -1; });
    var entryPoints = _validateEntryPoints(raw.entryPoints, entryKinds, files, warn, forbiddenKinds.length ? forbiddenKinds : null);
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
        var bw = _validateBarWidget(raw.barWidget, expectedId, files, warn);
        if (!bw)
            return null;
        barWidgets = [Object.assign({id: expectedId, entry: entryPoints[KIND_BAR_WIDGET], singleton: false}, bw)];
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
        if (!sidebar)
            return null;
        sidebars = [Object.assign({}, sidebar, {entry: entryPoints[KIND_SIDEBAR]})];
    } else if (sidebarMode === "multi") {
        sidebars = _validateSidebars(raw.sidebars, expectedId, files, warn);
        if (!sidebars)
            return null;
        var fs = sidebars[0];
        sidebar = {id: fs.id, icon: fs.icon, side: fs.side, aliases: fs.aliases, width: fs.width};
    }
    var hasService = kinds.indexOf("service") !== -1;
    if (raw.service !== undefined && !hasService) {
        warn("[service] requires the service kind");
        return null;
    }
    var service = _validateService(raw.service, warn);
    if (raw.service !== undefined && !service)
        return null;
    var category = raw.category || "";
    var compositor = _validateCompositor(raw.compositor, category, warn);
    if (raw.compositor !== undefined && !compositor)
        return null;
    if (category === COMPOSITOR_CATEGORY && (!compositor || !compositor.session)) {
        warn(compositor ? "compositor.session must be a non-empty array" : "compositor plugins must declare [compositor].session");
        return null;
    }
    var order = raw.order === undefined ? 0 : raw.order;
    if (!_isInt(order)) {
        warn("order must be an integer");
        return null;
    }
    var label = raw.label === undefined ? expectedId : raw.label;
    if (!_isNonEmptyText(label)) {
        warn("label must be a non-empty string");
        return null;
    }
    var dir = String(sourceDir).replace(/\/$/, "");
    var entryUrls = {};
    for (var i = 0; i < uiKinds.length; i++) {
        if (entryPoints[uiKinds[i]] !== undefined)
            entryUrls[uiKinds[i]] = fileUrl(dir + "/" + entryPoints[uiKinds[i]]);
    }
    for (var bwi = 0; bwi < barWidgets.length; bwi++) {
        barWidgets[bwi].entryUrl = fileUrl(dir + "/" + barWidgets[bwi].entry);
        if (barWidgets[bwi].options !== undefined)
            barWidgets[bwi].optionsUrl = fileUrl(dir + "/" + barWidgets[bwi].options);
    }
    for (var sbi = 0; sbi < sidebars.length; sbi++)
        sidebars[sbi].entryUrl = fileUrl(dir + "/" + sidebars[sbi].entry);
    var settingsRoutes = [];
    var settingsAnchors = [];
    for (var j = 0; j < settings.length; j++) {
        var se = settings[j];
        if (se.source !== undefined) {
            se.sourceUrl = fileUrl(dir + "/" + se.source);
            settingsRoutes.push(se);
        } else if (se.controls !== undefined) {
            settingsRoutes.push(se);
        } else {
            settingsAnchors.push(se);
        }
    }
    var toolEntries = tools.map(function (tool) {
        return Object.assign({}, tool, {entryUrl: fileUrl(dir + "/" + tool.entry)});
    });
    return {
        id: expectedId,
        domain: dir.split("/").pop(),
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
    if (!_isPlainObject(raw) || raw.schemaVersion !== SCHEMA_VERSION || raw.id !== expectedId)
        return null;
    var dir = String(sourceDir).replace(/\/$/, "");
    var settingsRoutes = [];
    var settingsAnchors = [];
    var rawSettings = Array.isArray(raw.settings) ? raw.settings : [];
    for (var i = 0; i < rawSettings.length; i += 1) {
        var entry = rawSettings[i];
        if (!_isPlainObject(entry))
            continue;
        var norm = {id: isString(entry.id) ? entry.id : "", aliases: _strList(entry.aliases)};
        if (entry.route !== undefined)
            settingsAnchors.push(norm);
        else
            settingsRoutes.push(norm);
    }
    var actions = (Array.isArray(raw.actions) ? raw.actions : []).filter(_isPlainObject).map(function (a) {
        return {id: isString(a.id) ? a.id : "", target: isString(a.target) ? a.target : ""};
    }).filter(function (a) { return a.id || a.target; });
    var tools = (Array.isArray(raw.tools) ? raw.tools : []).filter(_isPlainObject).map(function (t) {
        return {id: isString(t.id) ? t.id : "", action: isString(t.action) ? t.action : ""};
    }).filter(function (t) { return t.id || t.action; });
    var bwRaw = Array.isArray(raw.barWidgets) ? raw.barWidgets : (_isPlainObject(raw.barWidget) ? [raw.barWidget] : []);
    var barWidgets = bwRaw.filter(_isPlainObject).map(function (w) {
        return {id: isString(w.id) ? w.id : expectedId};
    });
    var sbRaw = Array.isArray(raw.sidebars) ? raw.sidebars : (_isPlainObject(raw.sidebar) ? [raw.sidebar] : []);
    var sidebars = sbRaw.filter(_isPlainObject).map(function (p) {
        return {id: isString(p.id) ? p.id : expectedId, aliases: _strList(p.aliases)};
    });
    return {
        id: expectedId,
        domain: dir.split("/").pop(),
        dir: dir,
        label: isString(raw.label) ? raw.label : expectedId,
        kinds: Array.isArray(raw.kinds) ? raw.kinds.slice() : [],
        category: typeof raw.category === "string" ? raw.category : "",
        order: isNumber(raw.order) ? raw.order : 0,
        settingsRoutes: settingsRoutes,
        settingsAnchors: settingsAnchors,
        actions: actions,
        tools: tools,
        dependencies: _strList(raw.dependencies),
        barWidget: barWidgets.length > 0 ? barWidgets[0] : null,
        barWidgets: barWidgets,
        sidebar: sidebars.length > 0 ? sidebars[0] : null,
        sidebars: sidebars
    };
}
