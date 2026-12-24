.pragma library

var PLUGIN_ID_RE = /^[A-Za-z0-9][A-Za-z0-9.:-]*$/;
var LEAF_KEY_RE = /^[A-Za-z0-9][A-Za-z0-9-]*$/;

function _has(object, key) {
    return !!object && Object.prototype.hasOwnProperty.call(object, key);
}

function _setOwn(object, key, value) {
    Object.defineProperty(object, key, {
        value: value,
        enumerable: true,
        writable: true,
        configurable: true
    });
}

function isPluginId(value) {
    return typeof value === "string" && PLUGIN_ID_RE.test(value);
}

function isLeafKey(value) {
    return typeof value === "string" && LEAF_KEY_RE.test(value);
}

function fullKey(pluginId, key) {
    if (!isPluginId(pluginId) || !isLeafKey(key))
        return "";
    return pluginId + "/" + key;
}

function ownsKey(routes, pluginId, key) {
    if (!isPluginId(pluginId) || !isLeafKey(key) || !Array.isArray(routes))
        return false;
    for (var i = 0; i < routes.length; i += 1) {
        var route = routes[i];
        if (!route || route.pluginId !== pluginId || !Array.isArray(route.controls))
            continue;
        for (var j = 0; j < route.controls.length; j += 1) {
            var control = route.controls[j];
            if (control && control.key === key)
                return true;
        }
    }
    return false;
}

function _cloneTable(table) {
    var out = {};
    if (!table || typeof table !== "object" || Array.isArray(table))
        return out;
    var keys = Object.keys(table);
    for (var i = 0; i < keys.length; i += 1)
        _setOwn(out, keys[i], table[keys[i]]);
    return out;
}

function _cloneValues(values) {
    var out = {};
    if (!values || typeof values !== "object" || Array.isArray(values))
        return out;
    var ids = Object.keys(values);
    for (var i = 0; i < ids.length; i += 1)
        _setOwn(out, ids[i], _cloneTable(values[ids[i]]));
    return out;
}

function read(values, pluginId, key) {
    if (!isPluginId(pluginId) || !isLeafKey(key))
        return {found: false};
    if (!_has(values, pluginId))
        return {found: false};
    var table = values[pluginId];
    if (!table || typeof table !== "object" || Array.isArray(table) || !_has(table, key))
        return {found: false};
    var value = table[key];
    if (value === undefined || value === null)
        return {found: false};
    return {found: true, value: value};
}

function write(values, pluginId, key, value) {
    if (!isPluginId(pluginId) || !isLeafKey(key))
        return null;
    var next = _cloneValues(values);
    var table = _has(next, pluginId) ? _cloneTable(next[pluginId]) : {};
    _setOwn(table, key, value);
    _setOwn(next, pluginId, table);
    return next;
}

function reset(values, pluginId) {
    if (!isPluginId(pluginId))
        return null;
    var removedKeys = [];
    if (_has(values, pluginId)) {
        var table = values[pluginId];
        if (table && typeof table === "object" && !Array.isArray(table))
            removedKeys = Object.keys(table);
    }
    var next = {};
    if (values && typeof values === "object" && !Array.isArray(values)) {
        var ids = Object.keys(values);
        for (var i = 0; i < ids.length; i += 1) {
            if (ids[i] === pluginId)
                continue;
            _setOwn(next, ids[i], _cloneTable(values[ids[i]]));
        }
    }
    return {values: next, removedKeys: removedKeys};
}

function fromConfigSection(plugins) {
    var out = {};
    if (!plugins || typeof plugins !== "object" || Array.isArray(plugins))
        return out;
    var ids = Object.keys(plugins);
    for (var i = 0; i < ids.length; i += 1) {
        var table = plugins[ids[i]];
        if (!table || typeof table !== "object" || Array.isArray(table))
            continue;
        _setOwn(out, ids[i], _cloneTable(table));
    }
    return out;
}
