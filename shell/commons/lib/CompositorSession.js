.pragma library


function _numberOr(value, fallback) {
    return typeof value === "number" && isFinite(value) ? value : fallback;
}

function _envList(value) {
    if (typeof value === "string")
        return value === "" ? [] : [value];
    if (!Array.isArray(value))
        return [];
    var out = [];
    for (var i = 0; i < value.length; i++)
        out.push(String(value[i]));
    return out;
}

function _envValue(env, name) {
    if (!name)
        return "";
    if (typeof env === "function") {
        var fnValue = env(name);
        return fnValue === undefined || fnValue === null ? "" : String(fnValue);
    }
    if (env && typeof env === "object") {
        if (!Object.prototype.hasOwnProperty.call(env, name))
            return "";
        var value = env[name];
        return value === undefined || value === null ? "" : String(value);
    }
    return "";
}

function _desktopIncludes(desktopRaw, token) {
    var raw = String(desktopRaw || "").toLowerCase();
    var wanted = String(token || "").trim().toLowerCase();
    if (!raw || !wanted)
        return false;
    var parts = raw.split(":");
    for (var i = 0; i < parts.length; i++) {
        if (parts[i].trim() === wanted)
            return true;
    }
    return false;
}

function _hasDesktop(rule) {
    return rule && rule.desktop !== undefined && rule.desktop !== null && String(rule.desktop) !== "";
}

function ruleMatches(rule, env, desktopRaw) {
    if (!rule || typeof rule !== "object")
        return false;
    var hasDesktop = _hasDesktop(rule);
    var envNames = _envList(rule.env);
    if (!hasDesktop && envNames.length === 0)
        return false;
    if (hasDesktop && !_desktopIncludes(desktopRaw, rule.desktop))
        return false;
    for (var i = 0; i < envNames.length; i++) {
        if (_envValue(env, envNames[i]).length === 0)
            return false;
    }
    return true;
}

function _entryOrder(entry) {
    return _numberOr(entry ? entry.order : undefined, 0);
}

function _entryId(entry) {
    if (!entry)
        return "";
    if (entry.pluginId !== undefined && entry.pluginId !== null && String(entry.pluginId) !== "")
        return String(entry.pluginId);
    if (entry.id !== undefined && entry.id !== null)
        return String(entry.id);
    return String(entry.domain !== undefined && entry.domain !== null ? entry.domain : "");
}

function _entryDomain(entry) {
    if (!entry)
        return "";
    if (entry.domain !== undefined && entry.domain !== null)
        return String(entry.domain);
    if (entry.id !== undefined && entry.id !== null)
        return String(entry.id);
    return _entryId(entry);
}

function _better(candidate, current) {
    if (candidate.priority !== current.priority)
        return candidate.priority > current.priority;
    var candidateDesktop = _hasDesktop(candidate.rule);
    var currentDesktop = _hasDesktop(current.rule);
    if (candidateDesktop !== currentDesktop)
        return candidateDesktop;
    if (candidate.order !== current.order)
        return candidate.order < current.order;
    if (candidate.pluginId !== current.pluginId)
        return candidate.pluginId < current.pluginId;
    if (candidate.domain !== current.domain)
        return candidate.domain < current.domain;
    return candidate.ruleIndex < current.ruleIndex;
}

function resolve(entries, env, desktopRaw) {
    var list = Array.isArray(entries) ? entries : [];
    var best = null;
    for (var i = 0; i < list.length; i++) {
        var entry = list[i];
        if (!entry || typeof entry !== "object")
            continue;
        var rules = Array.isArray(entry.rules) ? entry.rules : [];
        for (var r = 0; r < rules.length; r++) {
            var rule = rules[r];
            if (!ruleMatches(rule, env, desktopRaw))
                continue;
            var candidate = {
                domain: _entryDomain(entry),
                pluginId: _entryId(entry),
                ruleIndex: r,
                rule: rule,
                priority: _numberOr(rule.priority, 0),
                order: _entryOrder(entry)
            };
            if (best === null || _better(candidate, best))
                best = candidate;
        }
    }
    return best;
}

function label(entries, resolution) {
    if (!resolution)
        return "";
    const list = Array.isArray(entries) ? entries : [];
    const pluginId = String(resolution.pluginId || "");
    const domain = String(resolution.domain || "");
    for (let i = 0; i < list.length; ++i) {
        const entry = list[i];
        if (entry && entry.label && pluginId !== "" && _entryId(entry) === pluginId)
            return String(entry.label);
    }
    for (let j = 0; j < list.length; ++j) {
        const entry = list[j];
        if (entry && entry.label && domain !== "" && _entryDomain(entry) === domain)
            return String(entry.label);
    }
    return "";
}

function _capabilityList(entry) {
    if (!entry || !Array.isArray(entry.capabilities))
        return [];
    var out = [];
    for (var i = 0; i < entry.capabilities.length; i++) {
        var capability = entry.capabilities[i];
        if (typeof capability === "string" && capability !== "" && out.indexOf(capability) === -1)
            out.push(capability);
    }
    return out;
}

function _entryFor(entries, resolution) {
    var list = Array.isArray(entries) ? entries : [];
    if (!resolution)
        return null;
    var pluginId = String(resolution.pluginId || "");
    var domain = String(resolution.domain || "");
    for (var i = 0; i < list.length; i++) {
        var entry = list[i];
        if (entry && pluginId !== "" && _entryId(entry) === pluginId)
            return entry;
    }
    for (var j = 0; j < list.length; j++) {
        var candidate = list[j];
        if (candidate && domain !== "" && _entryDomain(candidate) === domain)
            return candidate;
    }
    return null;
}

function capabilities(entries, resolution) {
    return _capabilityList(_entryFor(entries, resolution));
}

function hasCapability(entries, resolution, name) {
    var key = String(name || "");
    if (!key)
        return false;
    return capabilities(entries, resolution).indexOf(key) !== -1;
}
