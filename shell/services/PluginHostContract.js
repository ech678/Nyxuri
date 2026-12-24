.pragma library


var FIRST_PARTY_DOMAINS = [
    "bar",
    "clipboard",
    "desktopcards",
    "dock",
    "launcher",
    "lock",
    "niri",
    "notifications",
    "power",
    "regionselector",
    "settings",
    "sidebars",
    "umbriel",
    "wallpaper"
];

var RESERVED_PLUGIN_PREFIXES = ["shell.", "nyxuri."];

var RESERVED_BAR_WIDGET_IDS = ["capsuleGroup", "island"];

var RESERVED_SIDEBAR_VOCABULARY = [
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

var RESERVED_ACTION_TARGETS = [
    "bar",
    "bluetoothPairing",
    "clipboard",
    "control-center",
    "desktopcards",
    "dock",
    "dockToPanel",
    "idle",
    "island",
    "launcher",
    "lock",
    "lyrics",
    "niri",
    "notifications",
    "plugin",
    "power",
    "power-menu",
    "recording",
    "regionselector",
    "settings",
    "shell",
    "shortcut-map",
    "sidebar",
    "sidebars",
    "spotlight",
    "super-key",
    "theme",
    "timer",
    "umbriel",
    "unit",
    "updates",
    "wallpaper"
];

function isReservedTarget(target) {
    return RESERVED_ACTION_TARGETS.indexOf(String(target || "")) !== -1;
}

function _toRecordList(input) {
    if (!input)
        return [];
    if (Array.isArray(input))
        return input;
    if (typeof input === "object") {
        if (input.id !== undefined || input.settingsRoutes !== undefined
                || input.settingsAnchors !== undefined || input.settings !== undefined
                || input.actions !== undefined || input.tools !== undefined
                || input.domain !== undefined || input.barWidgets !== undefined
                || input.barWidget !== undefined || input.sidebar !== undefined
                || input.sidebars !== undefined
                || input.dependencies !== undefined)
            return [input];
        var out = [];
        for (var key in input) {
            if (Object.prototype.hasOwnProperty.call(input, key) && input[key] && typeof input[key] === "object")
                out.push(input[key]);
        }
        return out;
    }
    return [];
}

function _isClaims(value) {
    if (!value || typeof value !== "object" || Array.isArray(value))
        return false;
    return value.pluginIds !== undefined || value.domains !== undefined
        || value.settingsIds !== undefined || value.aliases !== undefined
        || value.actionIds !== undefined || value.targets !== undefined
        || value.toolActions !== undefined || value.barWidgetIds !== undefined
        || value.sidebarIds !== undefined || value.sidebarAliases !== undefined
        || value.dependencies !== undefined;
}

function _recordId(record) {
    return String(record && record.id !== undefined && record.id !== null ? record.id : "");
}

function _recordDomain(record, id) {
    if (record && typeof record.domain === "string" && record.domain !== "")
        return record.domain;
    if (id.indexOf("shell.") === 0)
        return id.slice("shell.".length);
    return id;
}

function _settingsEntries(record) {
    if (!record || typeof record !== "object")
        return [];
    if (Array.isArray(record.settingsRoutes) || Array.isArray(record.settingsAnchors)) {
        var out = [];
        if (Array.isArray(record.settingsRoutes))
            out = out.concat(record.settingsRoutes);
        if (Array.isArray(record.settingsAnchors))
            out = out.concat(record.settingsAnchors);
        return out;
    }
    return Array.isArray(record.settings) ? record.settings : [];
}

function _actions(record) {
    return record && Array.isArray(record.actions) ? record.actions : [];
}

function _tools(record) {
    return record && Array.isArray(record.tools) ? record.tools : [];
}

function _strList(value) {
    if (typeof value === "string")
        return value === "" ? [] : [value];
    if (!Array.isArray(value))
        return [];
    var out = [];
    for (var i = 0; i < value.length; i++) {
        if (typeof value[i] === "string" && value[i] !== "")
            out.push(value[i]);
    }
    return out;
}

function _dependencies(record) {
    return record && typeof record === "object" ? _strList(record.dependencies) : [];
}

function _barWidgetIds(record) {
    var out = [];
    if (!record || typeof record !== "object")
        return out;
    var recordId = _recordId(record);
    if (Array.isArray(record.barWidgets)) {
        for (var i = 0; i < record.barWidgets.length; i++) {
            var item = record.barWidgets[i];
            var widgetId = "";
            if (item && typeof item === "object" && item.id !== undefined && item.id !== null)
                widgetId = String(item.id);
            out.push(widgetId || recordId);
        }
        return out;
    }
    if (record.barWidget && typeof record.barWidget === "object" && !Array.isArray(record.barWidget)) {
        var legacyId = record.barWidget.id !== undefined && record.barWidget.id !== null
            ? String(record.barWidget.id) : "";
        out.push(legacyId || recordId);
    }
    return out;
}

function _sidebarEntries(record) {
    var out = [];
    if (!record || typeof record !== "object")
        return out;
    var recordId = _recordId(record);
    var entries = [];
    if (Array.isArray(record.sidebars))
        entries = record.sidebars;
    else if (record.sidebar && typeof record.sidebar === "object" && !Array.isArray(record.sidebar))
        entries = [record.sidebar];
    else if (Array.isArray(record.sidebarPanels))
        entries = record.sidebarPanels;
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i];
        if (!entry || typeof entry !== "object" || Array.isArray(entry))
            continue;
        var sidebarId = entry.id !== undefined && entry.id !== null ? String(entry.id) : "";
        out.push([sidebarId || recordId, _strList(entry.aliases)]);
    }
    return out;
}

function _dependencyCycle(graph, start) {
    if (!start)
        return [];
    var visiting = Object.create(null);
    var done = Object.create(null);
    var stack = [];
    function visit(node) {
        if (visiting[node]) {
            var index = stack.indexOf(node);
            return stack.slice(index).concat([node]);
        }
        if (done[node])
            return [];
        visiting[node] = true;
        stack.push(node);
        var deps = graph[node];
        if (Array.isArray(deps)) {
            for (var i = 0; i < deps.length; i++) {
                var cycle = visit(String(deps[i]));
                if (cycle.length)
                    return cycle;
            }
        }
        stack.pop();
        delete visiting[node];
        done[node] = true;
        return [];
    }
    return visit(start);
}

function _claim(map, key, owner) {
    if (!key || Object.prototype.hasOwnProperty.call(map, key))
        return;
    Object.defineProperty(map, key, {
        value: owner,
        enumerable: true,
        writable: true,
        configurable: true
    });
}

function claimsFromRecords(records) {
    var list = _toRecordList(records);
    var claims = {
        pluginIds: {},
        domains: {},
        settingsIds: {},
        aliases: {},
        actionIds: {},
        targets: {},
        toolActions: {},
        barWidgetIds: {},
        sidebarIds: {},
        sidebarAliases: {},
        dependencies: {}
    };
    for (var i = 0; i < list.length; i++) {
        var record = list[i];
        if (!record || typeof record !== "object")
            continue;
        var id = _recordId(record);
        if (!id)
            continue;
        var domain = _recordDomain(record, id);
        _claim(claims.pluginIds, id, id);
        _claim(claims.domains, domain, id);
        _claim(claims.targets, id, id);
        _claim(claims.targets, domain, id);
        var settings = _settingsEntries(record);
        for (var s = 0; s < settings.length; s++) {
            var entry = settings[s];
            if (!entry || typeof entry !== "object")
                continue;
            var sid = String(entry.id || "");
            if (sid)
                _claim(claims.settingsIds, sid, id);
            var aliases = _strList(entry.aliases);
            for (var a = 0; a < aliases.length; a++)
                _claim(claims.aliases, aliases[a], id);
        }
        var actions = _actions(record);
        for (var j = 0; j < actions.length; j++) {
            var action = actions[j];
            if (!action || typeof action !== "object")
                continue;
            var aid = String(action.id || "");
            if (aid)
                _claim(claims.actionIds, aid, id);
            var target = String(action.target || "");
            if (target)
                _claim(claims.targets, target, id);
        }
        var tools = _tools(record);
        for (var t = 0; t < tools.length; t++) {
            var tool = tools[t];
            if (!tool || typeof tool !== "object")
                continue;
            var toolAction = String(tool.action || "");
            if (toolAction)
                _claim(claims.toolActions, toolAction, id);
        }
        var handlers = record.handlers;
        if (handlers && typeof handlers === "object" && !Array.isArray(handlers)) {
            var ipc = handlers.ipc;
            if (ipc && typeof ipc === "object" && !Array.isArray(ipc)) {
                for (var ipcTarget in ipc) {
                    if (Object.prototype.hasOwnProperty.call(ipc, ipcTarget))
                        _claim(claims.targets, String(ipcTarget), id);
                }
            }
            var intents = _strList(handlers.intents);
            for (var hi = 0; hi < intents.length; hi++)
                _claim(claims.targets, intents[hi], id);
        }
        var widgetIds = _barWidgetIds(record);
        for (var wi = 0; wi < widgetIds.length; wi++) {
            if (widgetIds[wi])
                _claim(claims.barWidgetIds, widgetIds[wi], id);
        }
        var sidebarEntries = _sidebarEntries(record);
        for (var se = 0; se < sidebarEntries.length; se++) {
            var sidebarId = sidebarEntries[se][0];
            if (sidebarId)
                _claim(claims.sidebarIds, sidebarId, id);
            var sidebarAliases = sidebarEntries[se][1];
            for (var sa = 0; sa < sidebarAliases.length; sa++)
                _claim(claims.sidebarAliases, sidebarAliases[sa], id);
        }
        var dependencies = _dependencies(record);
        if (dependencies.length && !Object.prototype.hasOwnProperty.call(claims.dependencies, id)) {
            Object.defineProperty(claims.dependencies, id, {
                value: dependencies,
                enumerable: true,
                writable: true,
                configurable: true
            });
        }
    }
    return claims;
}

function claimsFromRecord(record) {
    return claimsFromRecords([record]);
}

function isThirdPartyRecord(record) {
    if (!record || typeof record !== "object")
        return false;
    if (record.isThirdParty === true)
        return true;
    if (record.isThirdParty === false)
        return false;
    if (record.origin === "third-party")
        return true;
    if (record.origin === "official" || record.origin === "shell")
        return false;
    return _recordId(record).indexOf("shell.") !== 0;
}

function _hasReservedPrefix(value) {
    var key = String(value || "");
    for (var i = 0; i < RESERVED_PLUGIN_PREFIXES.length; i++) {
        if (key.indexOf(RESERVED_PLUGIN_PREFIXES[i]) === 0)
            return true;
    }
    return false;
}

function _owner(map, key, excludeOwner) {
    if (!map || key === undefined || key === null
            || !Object.prototype.hasOwnProperty.call(map, key))
        return "";
    var owner = map[key];
    if (excludeOwner && owner === excludeOwner)
        return "";
    return owner;
}

function _claimsFor(existing, candidate, excludeOwner) {
    if (_isClaims(existing))
        return existing;
    var list = _toRecordList(existing);
    var filtered = [];
    for (var i = 0; i < list.length; i++) {
        var rec = list[i];
        if (!rec || rec === candidate)
            continue;
        if (excludeOwner && _recordId(rec) === excludeOwner)
            continue;
        filtered.push(rec);
    }
    return claimsFromRecords(filtered);
}

function validateCandidate(candidate, existing, options) {
    var conflicts = [];
    if (!candidate || typeof candidate !== "object" || Array.isArray(candidate))
        return conflicts;
    if (!isThirdPartyRecord(candidate))
        return conflicts;
    options = options || {};
    var excludeOwner = options.excludeOwner !== undefined && options.excludeOwner !== null
        ? String(options.excludeOwner) : "";
    var claims = _claimsFor(existing, candidate, excludeOwner);
    var seen = {};
    function conflict(message) {
        if (!seen[message]) {
            seen[message] = true;
            conflicts.push(message);
        }
    }
    function identityConflict(label, key) {
        if (FIRST_PARTY_DOMAINS.indexOf(key) !== -1)
            return label + " '" + key + "' collides with a first-party domain";
        var owner = _owner(claims.pluginIds, key, excludeOwner);
        if (owner)
            return label + " '" + key + "' conflicts with existing plugin '" + owner + "'";
        owner = _owner(claims.domains, key, excludeOwner);
        if (owner)
            return label + " '" + key + "' conflicts with existing domain of '" + owner + "'";
        return "";
    }
    function idConflict(label, key) {
        var owner = _owner(claims.settingsIds, key, excludeOwner);
        if (owner)
            conflict(label + " '" + key + "' conflicts with existing settings id owned by '" + owner + "'");
        owner = _owner(claims.actionIds, key, excludeOwner);
        if (owner)
            conflict(label + " '" + key + "' conflicts with existing action id owned by '" + owner + "'");
        owner = _owner(claims.aliases, key, excludeOwner);
        if (owner)
            conflict(label + " '" + key + "' conflicts with existing alias owned by '" + owner + "'");
    }

    var candidateId = _recordId(candidate);
    var candidateDomain = _recordDomain(candidate, candidateId);
    if (candidateId) {
        if (_hasReservedPrefix(candidateId))
            conflict("plugin id '" + candidateId + "' uses a reserved namespace");
        else {
            var idMessage = identityConflict("plugin id", candidateId);
            if (idMessage)
                conflict(idMessage);
            else if (isReservedTarget(candidateId))
                conflict("plugin id '" + candidateId + "' collides with a reserved action target");
        }
    }
    if (candidateDomain && candidateDomain !== candidateId) {
        if (_hasReservedPrefix(candidateDomain))
            conflict("plugin domain '" + candidateDomain + "' uses a reserved namespace");
        else {
            var domainMessage = identityConflict("plugin domain", candidateDomain);
            if (domainMessage)
                conflict(domainMessage);
            else if (isReservedTarget(candidateDomain))
                conflict("plugin domain '" + candidateDomain + "' collides with a reserved action target");
        }
    }

    var candidateSettings = _settingsEntries(candidate);
    var candidateActions = _actions(candidate);
    var candidateIds = {};
    var settingsIds = [];
    var actionIds = [];
    for (var s = 0; s < candidateSettings.length; s++) {
        var entry = candidateSettings[s];
        if (!entry || typeof entry !== "object")
            continue;
        var sid = String(entry.id || "");
        if (sid) {
            settingsIds.push(sid);
            candidateIds[sid] = true;
        }
    }
    for (var a = 0; a < candidateActions.length; a++) {
        var action = candidateActions[a];
        if (!action || typeof action !== "object")
            continue;
        var aid = String(action.id || "");
        if (aid) {
            actionIds.push(aid);
            candidateIds[aid] = true;
        }
    }
    for (var si = 0; si < settingsIds.length; si++)
        idConflict("settings id", settingsIds[si]);
    for (var ai = 0; ai < actionIds.length; ai++)
        idConflict("action id", actionIds[ai]);

    var aliasesSeen = {};
    for (var s2 = 0; s2 < candidateSettings.length; s2++) {
        var aliasEntry = candidateSettings[s2];
        if (!aliasEntry || typeof aliasEntry !== "object")
            continue;
        var aliases = _strList(aliasEntry.aliases);
        for (var al = 0; al < aliases.length; al++) {
            var alias = aliases[al];
            if (candidateIds[alias])
                conflict("alias '" + alias + "' conflicts with candidate id");
            if (aliasesSeen[alias])
                conflict("duplicate alias '" + alias + "' in candidate");
            aliasesSeen[alias] = true;
            var aliasOwner = _owner(claims.settingsIds, alias, excludeOwner);
            if (aliasOwner)
                conflict("alias '" + alias + "' conflicts with existing settings id owned by '" + aliasOwner + "'");
            aliasOwner = _owner(claims.actionIds, alias, excludeOwner);
            if (aliasOwner)
                conflict("alias '" + alias + "' conflicts with existing action id owned by '" + aliasOwner + "'");
            aliasOwner = _owner(claims.aliases, alias, excludeOwner);
            if (aliasOwner)
                conflict("alias '" + alias + "' conflicts with existing alias owned by '" + aliasOwner + "'");
        }
    }

    for (var a2 = 0; a2 < candidateActions.length; a2++) {
        var candidateAction = candidateActions[a2];
        if (!candidateAction || typeof candidateAction !== "object")
            continue;
        var actionId = String(candidateAction.id || "");
        var target = String(candidateAction.target || "");
        var method = String(candidateAction.method || "");
        if (actionId && target && method) {
            var prefix = "nyxuri:" + target + ":" + method;
            if (actionId !== prefix && actionId.indexOf(prefix + ":") !== 0)
                conflict("action id '" + actionId + "' must start with '" + prefix + "'");
        }
        if (!target)
            continue;
        if (isReservedTarget(target)) {
            conflict("action '" + actionId + "' target '" + target + "' is reserved for first-party plugins");
            continue;
        }
        var targetOwner = _owner(claims.targets, target, excludeOwner);
        if (!targetOwner)
            targetOwner = _owner(claims.pluginIds, target, excludeOwner);
        if (!targetOwner)
            targetOwner = _owner(claims.domains, target, excludeOwner);
        if (targetOwner)
            conflict("action '" + actionId + "' target '" + target + "' conflicts with existing owner '" + targetOwner + "'");
    }
    var candidateTools = _tools(candidate);
    for (var t2 = 0; t2 < candidateTools.length; t2++) {
        var candidateTool = candidateTools[t2];
        if (!candidateTool || typeof candidateTool !== "object")
            continue;
        var toolAction = String(candidateTool.action || "");
        if (!toolAction)
            continue;
        var toolOwner = _owner(claims.toolActions, toolAction, excludeOwner);
        if (toolOwner)
            conflict("tool action '" + toolAction + "' conflicts with existing tool owner '" + toolOwner + "'");
    }
    var candidateDependencies = _dependencies(candidate);
    var selfDependency = false;
    for (var d = 0; d < candidateDependencies.length; d += 1) {
        var dependency = candidateDependencies[d];
        if (candidateId && dependency === candidateId) {
            conflict("dependency '" + dependency + "' is a self-dependency");
            selfDependency = true;
            continue;
        }
        if (!_owner(claims.pluginIds || {}, dependency, excludeOwner))
            conflict("dependency '" + dependency + "' is not installed");
    }
    if (candidateId && candidateDependencies.length > 0 && !selfDependency) {
        var dependencyGraph = Object.create(null);
        var existingDependencies = claims.dependencies && typeof claims.dependencies === "object"
            ? claims.dependencies : {};
        for (var ownerId in existingDependencies) {
            if (!Object.prototype.hasOwnProperty.call(existingDependencies, ownerId))
                continue;
            var ownerText = String(ownerId || "");
            if (!ownerText || (excludeOwner && ownerText === excludeOwner))
                continue;
            dependencyGraph[ownerText] = _strList(existingDependencies[ownerId]);
        }
        dependencyGraph[candidateId] = candidateDependencies.slice();
        var dependencyCycle = _dependencyCycle(dependencyGraph, candidateId);
        if (dependencyCycle.length)
            conflict("dependency cycle detected: " + dependencyCycle.join(" -> "));
    }
    var seenWidgets = Object.create(null);
    var candidateWidgets = _barWidgetIds(candidate);
    for (var w = 0; w < candidateWidgets.length; w += 1) {
        var widgetId = candidateWidgets[w];
        if (!widgetId)
            continue;
        if (RESERVED_BAR_WIDGET_IDS.indexOf(widgetId) !== -1 || widgetId.indexOf(".") === -1) {
            conflict("bar widget id '" + widgetId + "' is reserved for built-in widgets");
            continue;
        }
        if (candidateId && widgetId !== candidateId
                && widgetId.indexOf(candidateId + ".") !== 0)
            conflict("bar widget id '" + widgetId + "' must be namespaced under plugin '" + candidateId + "'");
        if (seenWidgets[widgetId])
            conflict("duplicate bar widget id '" + widgetId + "' in candidate");
        seenWidgets[widgetId] = true;
        var widgetOwner = _owner(claims.barWidgetIds || {}, widgetId, excludeOwner);
        if (widgetOwner)
            conflict("bar widget id '" + widgetId + "' conflicts with existing widget owned by '" + widgetOwner + "'");
    }
    var sidebarEntries = _sidebarEntries(candidate);
    var candidateSidebarIds = Object.create(null);
    for (var sbi = 0; sbi < sidebarEntries.length; sbi += 1) {
        if (sidebarEntries[sbi][0])
            candidateSidebarIds[sidebarEntries[sbi][0]] = true;
    }
    var seenSidebars = Object.create(null);
    for (var sb = 0; sb < sidebarEntries.length; sb += 1) {
        var sidebarId = sidebarEntries[sb][0];
        if (!sidebarId) {
            conflict("sidebar id must be a non-empty string");
            continue;
        }
        if (RESERVED_SIDEBAR_VOCABULARY.indexOf(sidebarId) !== -1)
            conflict("sidebar id '" + sidebarId + "' collides with a built-in sidebar role");
        else if (sidebarId.indexOf(".") === -1)
            conflict("sidebar id '" + sidebarId + "' must be namespaced (contain '.')");
        if (seenSidebars[sidebarId])
            conflict("duplicate sidebar id '" + sidebarId + "' in candidate");
        seenSidebars[sidebarId] = true;
        var sidebarOwner = _owner(claims.sidebarIds || {}, sidebarId, excludeOwner);
        if (sidebarOwner)
            conflict("sidebar id '" + sidebarId + "' conflicts with existing sidebar owned by '" + sidebarOwner + "'");
        sidebarOwner = _owner(claims.pluginIds || {}, sidebarId, excludeOwner);
        if (sidebarOwner)
            conflict("sidebar id '" + sidebarId + "' conflicts with existing plugin '" + sidebarOwner + "'");
        sidebarOwner = _owner(claims.domains || {}, sidebarId, excludeOwner);
        if (sidebarOwner)
            conflict("sidebar id '" + sidebarId + "' conflicts with existing domain of '" + sidebarOwner + "'");
        sidebarOwner = _owner(claims.sidebarAliases || {}, sidebarId, excludeOwner);
        if (sidebarOwner)
            conflict("sidebar id '" + sidebarId + "' conflicts with existing sidebar alias owned by '" + sidebarOwner + "'");
    }
    var seenSidebarAliases = Object.create(null);
    for (var sba = 0; sba < sidebarEntries.length; sba += 1) {
        var sidebarAliasList = sidebarEntries[sba][1];
        for (var sai = 0; sai < sidebarAliasList.length; sai += 1) {
            var sidebarAlias = sidebarAliasList[sai];
            if (RESERVED_SIDEBAR_VOCABULARY.indexOf(sidebarAlias) !== -1)
                conflict("sidebar alias '" + sidebarAlias + "' collides with a built-in sidebar role");
            if (sidebarAlias !== sidebarAlias.toLowerCase())
                conflict("sidebar alias '" + sidebarAlias + "' must be lowercase");
            if (candidateSidebarIds[sidebarAlias])
                conflict("sidebar alias '" + sidebarAlias + "' conflicts with candidate sidebar id");
            if (seenSidebarAliases[sidebarAlias])
                conflict("duplicate sidebar alias '" + sidebarAlias + "' in candidate");
            seenSidebarAliases[sidebarAlias] = true;
            var aliasOwner = _owner(claims.sidebarAliases || {}, sidebarAlias, excludeOwner);
            if (aliasOwner)
                conflict("sidebar alias '" + sidebarAlias + "' conflicts with existing sidebar alias owned by '" + aliasOwner + "'");
            aliasOwner = _owner(claims.sidebarIds || {}, sidebarAlias, excludeOwner);
            if (aliasOwner)
                conflict("sidebar alias '" + sidebarAlias + "' conflicts with existing sidebar id owned by '" + aliasOwner + "'");
        }
    }
    return conflicts;
}

function validateHandlers(declarations, candidate, existing, options) {
    var conflicts = [];
    if (!candidate || typeof candidate !== "object" || Array.isArray(candidate))
        return conflicts;
    if (!isThirdPartyRecord(candidate))
        return conflicts;
    options = options || {};
    var excludeOwner = options.excludeOwner !== undefined && options.excludeOwner !== null
        ? String(options.excludeOwner) : "";
    var claims = _claimsFor(existing, candidate, excludeOwner);
    var candidateId = _recordId(candidate);
    var candidateDomain = _recordDomain(candidate, candidateId);
    var ipc = declarations && Array.isArray(declarations.ipc) ? declarations.ipc : [];
    var intents = declarations && Array.isArray(declarations.intents) ? declarations.intents : [];
    var seen = {};
    function conflict(message) {
        if (!Object.prototype.hasOwnProperty.call(seen, message)) {
            seen[message] = true;
            conflicts.push(message);
        }
    }
    function invalidTarget(target) {
        return target === "__proto__" || target === "constructor" || target === "prototype";
    }
    function ownerConflict(label, target) {
        if (isReservedTarget(target)) {
            conflict(label + " target '" + target + "' is reserved for first-party plugins");
            return;
        }
        var owner = _owner(claims.targets, target, excludeOwner);
        if (!owner)
            owner = _owner(claims.pluginIds, target, excludeOwner);
        if (!owner)
            owner = _owner(claims.domains, target, excludeOwner);
        if (owner && owner !== candidateId && owner !== candidateDomain)
            conflict(label + " target '" + target + "' conflicts with existing owner '" + owner + "'");
    }
    var ipcSeen = {};
    var ipcByTarget = {};
    var intentSeen = {};
    for (var i = 0; i < ipc.length; i += 1) {
        var declaration = ipc[i] || {};
        var target = String(declaration.target || "");
        if (!target)
            continue;
        if (invalidTarget(target)) {
            conflict("invalid IpcHandler target '" + target + "'");
            continue;
        }
        if (Object.prototype.hasOwnProperty.call(ipcSeen, target))
            conflict("duplicate IpcHandler target '" + target + "'");
        ipcSeen[target] = true;
        if (!Object.prototype.hasOwnProperty.call(ipcByTarget, target))
            ipcByTarget[target] = [];
        var methods = Array.isArray(declaration.methods) ? declaration.methods : [];
        var methodSeen = {};
        for (var m = 0; m < methods.length; m += 1) {
            var method = String(methods[m] || "");
            if (!method)
                continue;
            if (Object.prototype.hasOwnProperty.call(methodSeen, method))
                conflict("duplicate IpcHandler method '" + target + "." + method + "'");
            methodSeen[method] = true;
            if (ipcByTarget[target].indexOf(method) === -1)
                ipcByTarget[target].push(method);
        }
        ownerConflict("IpcHandler", target);
    }
    for (var j = 0; j < intents.length; j += 1) {
        var intent = intents[j] || {};
        var intentTarget = String(intent.target || "");
        if (!intentTarget)
            continue;
        if (invalidTarget(intentTarget)) {
            conflict("invalid registerIntentHandler target '" + intentTarget + "'");
            continue;
        }
        if (Object.prototype.hasOwnProperty.call(intentSeen, intentTarget))
            conflict("duplicate registerIntentHandler target '" + intentTarget + "'");
        intentSeen[intentTarget] = true;
        if (Object.prototype.hasOwnProperty.call(ipcSeen, intentTarget))
            conflict("target '" + intentTarget + "' is declared as both IpcHandler and registerIntentHandler");
        ownerConflict("registerIntentHandler", intentTarget);
    }
    var actions = _actions(candidate);
    for (var a = 0; a < actions.length; a += 1) {
        var action = actions[a];
        if (!action || typeof action !== "object")
            continue;
        var actionId = String(action.id || "");
        var actionTarget = String(action.target || "");
        var actionMethod = String(action.method || "");
        if (Object.prototype.hasOwnProperty.call(ipcByTarget, actionTarget)) {
            if (ipcByTarget[actionTarget].indexOf(actionMethod) === -1)
                conflict("action '" + actionId + "' target '" + actionTarget
                         + "' has no IpcHandler method '" + actionMethod + "'");
        } else if (Object.prototype.hasOwnProperty.call(intentSeen, actionTarget)) {
            continue;
        } else {
            conflict("action '" + actionId + "' target '" + actionTarget
                     + "' has no IpcHandler or registerIntentHandler in the plugin");
        }
    }
    return conflicts;
}
