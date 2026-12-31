.pragma library

.import "ProtocolSpec.js" as ProtocolSpec

// PluginHostContract — table-driven interpreter over ProtocolSpec.js (generated
// from nyxuri/deploy/protocol_spec.json). Mirrors nyxuri/deploy/host_contract.py.

var _SPEC = ProtocolSpec.SPEC;
var _HC = _SPEC.hostContract;

var FIRST_PARTY_DOMAINS = _HC.firstPartyDomains.slice();
var RESERVED_PLUGIN_PREFIXES = _HC.reservedPluginPrefixes.slice();
var RESERVED_BAR_WIDGET_IDS = _HC.reservedBarWidgetIds.slice();
var RESERVED_SIDEBAR_VOCABULARY = _SPEC.shared.sidebarBuiltinVocabulary.slice();
var RESERVED_ACTION_TARGETS = _HC.reservedActionTargets.slice();

var _CLAIM_KEYS = _HC.claimKeys;
var _RECORD_KEYS = _HC.recordKeys;
var _INVALID_HANDLER_TARGETS = _HC.invalidHandlerTargets;
var _ID_CLAIM_RULES = [
    ["settingsIds", "settings id"],
    ["actionIds", "action id"],
    ["aliases", "alias"]
];

function _text(value) {
    if (value === undefined || value === null)
        return "";
    if (typeof value === "boolean")
        return value ? "true" : "";
    if (typeof value === "number" && (value === 0 || isNaN(value)))
        return "";
    return String(value);
}

function isReservedTarget(target) {
    return RESERVED_ACTION_TARGETS.indexOf(_text(target)) !== -1;
}

function _isObj(value) {
    return !!value && typeof value === "object" && !Array.isArray(value);
}

function _toRecordList(input) {
    if (!input)
        return [];
    if (Array.isArray(input))
        return input;
    if (typeof input === "object") {
        for (var k = 0; k < _RECORD_KEYS.length; k++) {
            if (input[_RECORD_KEYS[k]] !== undefined)
                return [input];
        }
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
    if (!_isObj(value))
        return false;
    for (var i = 0; i < _CLAIM_KEYS.length; i++) {
        if (value[_CLAIM_KEYS[i]] !== undefined)
            return true;
    }
    return false;
}

function _recordId(record) {
    return _isObj(record) && record.id !== undefined && record.id !== null ? String(record.id) : "";
}

function _recordDomain(record, id) {
    if (_isObj(record) && typeof record.domain === "string" && record.domain !== "")
        return record.domain;
    return id.indexOf("shell.") === 0 ? id.slice("shell.".length) : id;
}

function _settingsEntries(record) {
    if (!_isObj(record))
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

function _listField(record, key) {
    return _isObj(record) && Array.isArray(record[key]) ? record[key] : [];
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

function _barWidgetIds(record) {
    if (!_isObj(record))
        return [];
    var recordId = _recordId(record);
    if (Array.isArray(record.barWidgets)) {
        return record.barWidgets.map(function (item) {
            return (_isObj(item) ? _text(item.id) : "") || recordId;
        });
    }
    if (_isObj(record.barWidget))
        return [_text(record.barWidget.id) || recordId];
    return [];
}

function _sidebarEntries(record) {
    if (!_isObj(record))
        return [];
    var recordId = _recordId(record);
    var entries = [];
    if (Array.isArray(record.sidebars))
        entries = record.sidebars;
    else if (_isObj(record.sidebar))
        entries = [record.sidebar];
    else if (Array.isArray(record.sidebarPanels))
        entries = record.sidebarPanels;
    var out = [];
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i];
        if (!_isObj(entry))
            continue;
        out.push([_text(entry.id) || recordId, _strList(entry.aliases)]);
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
        if (visiting[node])
            return stack.slice(stack.indexOf(node)).concat([node]);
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
    Object.defineProperty(map, key, {value: owner, enumerable: true, writable: true, configurable: true});
}

function _recordClaims(claims, record) {
    var id = _recordId(record);
    if (!id)
        return;
    var domain = _recordDomain(record, id);
    _claim(claims.pluginIds, id, id);
    _claim(claims.domains, domain, id);
    _claim(claims.targets, id, id);
    _claim(claims.targets, domain, id);
    var settings = _settingsEntries(record);
    for (var s = 0; s < settings.length; s++) {
        var entry = settings[s];
        if (!_isObj(entry))
            continue;
        _claim(claims.settingsIds, _text(entry.id), id);
        var aliases = _strList(entry.aliases);
        for (var a = 0; a < aliases.length; a++)
            _claim(claims.aliases, aliases[a], id);
    }
    var actions = _listField(record, "actions");
    for (var j = 0; j < actions.length; j++) {
        if (_isObj(actions[j])) {
            _claim(claims.actionIds, _text(actions[j].id), id);
            _claim(claims.targets, _text(actions[j].target), id);
        }
    }
    var tools = _listField(record, "tools");
    for (var t = 0; t < tools.length; t++) {
        if (_isObj(tools[t]))
            _claim(claims.toolActions, _text(tools[t].action), id);
    }
    if (_isObj(record.handlers)) {
        if (_isObj(record.handlers.ipc)) {
            for (var ipcTarget in record.handlers.ipc) {
                if (Object.prototype.hasOwnProperty.call(record.handlers.ipc, ipcTarget))
                    _claim(claims.targets, String(ipcTarget), id);
            }
        }
        var intents = _strList(record.handlers.intents);
        for (var hi = 0; hi < intents.length; hi++)
            _claim(claims.targets, intents[hi], id);
    }
    var widgetIds = _barWidgetIds(record);
    for (var wi = 0; wi < widgetIds.length; wi++)
        _claim(claims.barWidgetIds, widgetIds[wi], id);
    var sidebarEntries = _sidebarEntries(record);
    for (var se = 0; se < sidebarEntries.length; se++) {
        _claim(claims.sidebarIds, sidebarEntries[se][0], id);
        for (var sa = 0; sa < sidebarEntries[se][1].length; sa++)
            _claim(claims.sidebarAliases, sidebarEntries[se][1][sa], id);
    }
    var deps = _strList(record.dependencies);
    if (deps.length && !Object.prototype.hasOwnProperty.call(claims.dependencies, id))
        Object.defineProperty(claims.dependencies, id, {value: deps, enumerable: true, writable: true, configurable: true});
}

function claimsFromRecords(records) {
    var claims = {};
    for (var k = 0; k < _CLAIM_KEYS.length; k++)
        claims[_CLAIM_KEYS[k]] = {};
    var list = _toRecordList(records);
    for (var i = 0; i < list.length; i++) {
        if (_isObj(list[i]))
            _recordClaims(claims, list[i]);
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
    var key = _text(value);
    for (var i = 0; i < RESERVED_PLUGIN_PREFIXES.length; i++) {
        if (key.indexOf(RESERVED_PLUGIN_PREFIXES[i]) === 0)
            return true;
    }
    return false;
}

function _owner(map, key, excludeOwner) {
    if (!map || key === undefined || key === null || !Object.prototype.hasOwnProperty.call(map, key))
        return "";
    var owner = map[key];
    if (owner === undefined || owner === null || (excludeOwner && owner === excludeOwner))
        return "";
    return owner;
}

function _firstOwner(claims, names, key, excludeOwner) {
    for (var i = 0; i < names.length; i++) {
        var owner = _owner(claims[names[i]] || {}, key, excludeOwner);
        if (owner)
            return owner;
    }
    return "";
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

function _makeConflictSink() {
    var conflicts = [];
    var seen = Object.create(null);
    return {
        list: conflicts,
        add: function (message) {
            if (!seen[message]) {
                seen[message] = true;
                conflicts.push(message);
            }
        }
    };
}

function _checkIdentityKey(label, key, claims, excludeOwner, addConflict) {
    if (_hasReservedPrefix(key)) {
        addConflict(label + " '" + key + "' uses a reserved namespace");
        return;
    }
    if (FIRST_PARTY_DOMAINS.indexOf(key) !== -1) {
        addConflict(label + " '" + key + "' collides with a first-party domain");
        return;
    }
    var owner = _owner(claims.pluginIds, key, excludeOwner);
    if (owner) {
        addConflict(label + " '" + key + "' conflicts with existing plugin '" + owner + "'");
        return;
    }
    owner = _owner(claims.domains, key, excludeOwner);
    if (owner) {
        addConflict(label + " '" + key + "' conflicts with existing domain of '" + owner + "'");
        return;
    }
    if (isReservedTarget(key))
        addConflict(label + " '" + key + "' collides with a reserved action target");
}

function _checkIdClaims(label, key, claims, excludeOwner, addConflict) {
    for (var i = 0; i < _ID_CLAIM_RULES.length; i++) {
        var rule = _ID_CLAIM_RULES[i];
        var owner = _owner(claims[rule[0]], key, excludeOwner);
        if (owner)
            addConflict(label + " '" + key + "' conflicts with existing " + rule[1] + " owned by '" + owner + "'");
    }
}

function _checkSettingsAndActions(candidate, claims, excludeOwner, addConflict) {
    var candidateSettings = _settingsEntries(candidate);
    var candidateActions = _listField(candidate, "actions");
    var candidateIds = Object.create(null);
    var settingsIds = [];
    var actionIds = [];
    for (var s = 0; s < candidateSettings.length; s++) {
        var sid = _isObj(candidateSettings[s]) ? _text(candidateSettings[s].id) : "";
        if (sid) {
            settingsIds.push(sid);
            candidateIds[sid] = true;
        }
    }
    for (var a = 0; a < candidateActions.length; a++) {
        var aid = _isObj(candidateActions[a]) ? _text(candidateActions[a].id) : "";
        if (aid) {
            actionIds.push(aid);
            candidateIds[aid] = true;
        }
    }
    for (var si = 0; si < settingsIds.length; si++)
        _checkIdClaims("settings id", settingsIds[si], claims, excludeOwner, addConflict);
    for (var ai = 0; ai < actionIds.length; ai++)
        _checkIdClaims("action id", actionIds[ai], claims, excludeOwner, addConflict);
    var aliasesSeen = Object.create(null);
    for (var s2 = 0; s2 < candidateSettings.length; s2++) {
        if (!_isObj(candidateSettings[s2]))
            continue;
        var aliases = _strList(candidateSettings[s2].aliases);
        for (var al = 0; al < aliases.length; al++) {
            var alias = aliases[al];
            if (candidateIds[alias])
                addConflict("alias '" + alias + "' conflicts with candidate id");
            if (aliasesSeen[alias])
                addConflict("duplicate alias '" + alias + "' in candidate");
            aliasesSeen[alias] = true;
            _checkIdClaims("alias", alias, claims, excludeOwner, addConflict);
        }
    }
    for (var a2 = 0; a2 < candidateActions.length; a2++) {
        var action = candidateActions[a2];
        if (!_isObj(action))
            continue;
        var actionId = _text(action.id);
        var target = _text(action.target);
        var method = _text(action.method);
        if (actionId && target && method) {
            var prefix = "nyxuri:" + target + ":" + method;
            if (actionId !== prefix && actionId.indexOf(prefix + ":") !== 0)
                addConflict("action id '" + actionId + "' must start with '" + prefix + "'");
        }
        if (!target)
            continue;
        if (isReservedTarget(target)) {
            addConflict("action '" + actionId + "' target '" + target + "' is reserved for first-party plugins");
            continue;
        }
        var targetOwner = _firstOwner(claims, ["targets", "pluginIds", "domains"], target, excludeOwner);
        if (targetOwner)
            addConflict("action '" + actionId + "' target '" + target + "' conflicts with existing owner '" + targetOwner + "'");
    }
}

function _checkToolsAndDeps(candidate, candidateId, claims, excludeOwner, addConflict) {
    var tools = _listField(candidate, "tools");
    for (var t = 0; t < tools.length; t++) {
        if (!_isObj(tools[t]))
            continue;
        var toolAction = _text(tools[t].action);
        var toolOwner = toolAction ? _owner(claims.toolActions, toolAction, excludeOwner) : "";
        if (toolOwner)
            addConflict("tool action '" + toolAction + "' conflicts with existing tool owner '" + toolOwner + "'");
    }
    var deps = _strList(candidate.dependencies);
    var selfDep = false;
    for (var d = 0; d < deps.length; d += 1) {
        var dep = deps[d];
        if (candidateId && dep === candidateId) {
            addConflict("dependency '" + dep + "' is a self-dependency");
            selfDep = true;
        } else if (!_owner(claims.pluginIds || {}, dep, excludeOwner)) {
            addConflict("dependency '" + dep + "' is not installed");
        }
    }
    if (candidateId && deps.length > 0 && !selfDep) {
        var graph = Object.create(null);
        var existingDeps = _isObj(claims.dependencies) ? claims.dependencies : {};
        for (var ownerId in existingDeps) {
            if (!Object.prototype.hasOwnProperty.call(existingDeps, ownerId))
                continue;
            var ownerText = _text(ownerId);
            if (ownerText && (!excludeOwner || ownerText !== excludeOwner))
                graph[ownerText] = _strList(existingDeps[ownerId]);
        }
        graph[candidateId] = deps.slice();
        var cycle = _dependencyCycle(graph, candidateId);
        if (cycle.length)
            addConflict("dependency cycle detected: " + cycle.join(" -> "));
    }
}

function _checkWidgetsAndSidebars(candidate, candidateId, claims, excludeOwner, addConflict) {
    var seenWidgets = Object.create(null);
    var widgets = _barWidgetIds(candidate);
    for (var w = 0; w < widgets.length; w += 1) {
        var widgetId = widgets[w];
        if (!widgetId)
            continue;
        if (RESERVED_BAR_WIDGET_IDS.indexOf(widgetId) !== -1 || widgetId.indexOf(".") === -1) {
            addConflict("bar widget id '" + widgetId + "' is reserved for built-in widgets");
            continue;
        }
        if (candidateId && widgetId !== candidateId && widgetId.indexOf(candidateId + ".") !== 0)
            addConflict("bar widget id '" + widgetId + "' must be namespaced under plugin '" + candidateId + "'");
        if (seenWidgets[widgetId])
            addConflict("duplicate bar widget id '" + widgetId + "' in candidate");
        seenWidgets[widgetId] = true;
        var widgetOwner = _owner(claims.barWidgetIds || {}, widgetId, excludeOwner);
        if (widgetOwner)
            addConflict("bar widget id '" + widgetId + "' conflicts with existing widget owned by '" + widgetOwner + "'");
    }
    var sidebarEntries = _sidebarEntries(candidate);
    var sidebarIds = Object.create(null);
    for (var sbi = 0; sbi < sidebarEntries.length; sbi += 1) {
        if (sidebarEntries[sbi][0])
            sidebarIds[sidebarEntries[sbi][0]] = true;
    }
    var seenSidebars = Object.create(null);
    var sbRules = [
        ["sidebarIds", "conflicts with existing sidebar owned by"],
        ["pluginIds", "conflicts with existing plugin"],
        ["domains", "conflicts with existing domain of"],
        ["sidebarAliases", "conflicts with existing sidebar alias owned by"]
    ];
    for (var sb = 0; sb < sidebarEntries.length; sb += 1) {
        var sid = sidebarEntries[sb][0];
        if (!sid) {
            addConflict("sidebar id must be a non-empty string");
            continue;
        }
        if (RESERVED_SIDEBAR_VOCABULARY.indexOf(sid) !== -1)
            addConflict("sidebar id '" + sid + "' collides with a built-in sidebar role");
        else if (sid.indexOf(".") === -1)
            addConflict("sidebar id '" + sid + "' must be namespaced (contain '.')");
        if (seenSidebars[sid])
            addConflict("duplicate sidebar id '" + sid + "' in candidate");
        seenSidebars[sid] = true;
        for (var r = 0; r < sbRules.length; r += 1) {
            var owner = _owner(claims[sbRules[r][0]] || {}, sid, excludeOwner);
            if (owner)
                addConflict("sidebar id '" + sid + "' " + sbRules[r][1] + " '" + owner + "'");
        }
    }
    var seenAliases = Object.create(null);
    for (var sba = 0; sba < sidebarEntries.length; sba += 1) {
        var aliasList = sidebarEntries[sba][1];
        for (var sai = 0; sai < aliasList.length; sai += 1) {
            var alias = aliasList[sai];
            if (RESERVED_SIDEBAR_VOCABULARY.indexOf(alias) !== -1)
                addConflict("sidebar alias '" + alias + "' collides with a built-in sidebar role");
            if (alias !== alias.toLowerCase())
                addConflict("sidebar alias '" + alias + "' must be lowercase");
            if (sidebarIds[alias])
                addConflict("sidebar alias '" + alias + "' conflicts with candidate sidebar id");
            if (seenAliases[alias])
                addConflict("duplicate sidebar alias '" + alias + "' in candidate");
            seenAliases[alias] = true;
            var aOwner = _owner(claims.sidebarAliases || {}, alias, excludeOwner);
            if (aOwner)
                addConflict("sidebar alias '" + alias + "' conflicts with existing sidebar alias owned by '" + aOwner + "'");
            aOwner = _owner(claims.sidebarIds || {}, alias, excludeOwner);
            if (aOwner)
                addConflict("sidebar alias '" + alias + "' conflicts with existing sidebar id owned by '" + aOwner + "'");
        }
    }
}

function validateCandidate(candidate, existing, options) {
    var sink = _makeConflictSink();
    if (!_isObj(candidate) || !isThirdPartyRecord(candidate))
        return sink.list;
    options = options || {};
    var excludeOwner = options.excludeOwner !== undefined && options.excludeOwner !== null
        ? String(options.excludeOwner) : "";
    var claims = _claimsFor(existing, candidate, excludeOwner);
    var candidateId = _recordId(candidate);
    var candidateDomain = _recordDomain(candidate, candidateId);
    if (candidateId)
        _checkIdentityKey("plugin id", candidateId, claims, excludeOwner, sink.add);
    if (candidateDomain && candidateDomain !== candidateId)
        _checkIdentityKey("plugin domain", candidateDomain, claims, excludeOwner, sink.add);
    _checkSettingsAndActions(candidate, claims, excludeOwner, sink.add);
    _checkToolsAndDeps(candidate, candidateId, claims, excludeOwner, sink.add);
    _checkWidgetsAndSidebars(candidate, candidateId, claims, excludeOwner, sink.add);
    return sink.list;
}

function _checkHandlerOwner(label, target, claims, candidateId, candidateDomain, excludeOwner, addConflict) {
    if (isReservedTarget(target)) {
        addConflict(label + " target '" + target + "' is reserved for first-party plugins");
        return;
    }
    var owner = _firstOwner(claims, ["targets", "pluginIds", "domains"], target, excludeOwner);
    if (owner && owner !== candidateId && owner !== candidateDomain)
        addConflict(label + " target '" + target + "' conflicts with existing owner '" + owner + "'");
}

function validateHandlers(declarations, candidate, existing, options) {
    var sink = _makeConflictSink();
    if (!_isObj(candidate) || !isThirdPartyRecord(candidate))
        return sink.list;
    options = options || {};
    var excludeOwner = options.excludeOwner !== undefined && options.excludeOwner !== null
        ? String(options.excludeOwner) : "";
    var claims = _claimsFor(existing, candidate, excludeOwner);
    var candidateId = _recordId(candidate);
    var candidateDomain = _recordDomain(candidate, candidateId);
    var ipc = declarations && Array.isArray(declarations.ipc) ? declarations.ipc : [];
    var intents = declarations && Array.isArray(declarations.intents) ? declarations.intents : [];
    var ipcSeen = Object.create(null);
    var ipcByTarget = Object.create(null);
    var intentSeen = Object.create(null);
    for (var i = 0; i < ipc.length; i += 1) {
        var target = _isObj(ipc[i]) ? _text(ipc[i].target) : "";
        if (!target)
            continue;
        if (_INVALID_HANDLER_TARGETS.indexOf(target) !== -1) {
            sink.add("invalid IpcHandler target '" + target + "'");
            continue;
        }
        if (ipcSeen[target])
            sink.add("duplicate IpcHandler target '" + target + "'");
        ipcSeen[target] = true;
        if (!ipcByTarget[target])
            ipcByTarget[target] = [];
        var methods = Array.isArray(ipc[i].methods) ? ipc[i].methods : [];
        var methodSeen = Object.create(null);
        for (var m = 0; m < methods.length; m += 1) {
            var method = _text(methods[m]);
            if (!method)
                continue;
            if (methodSeen[method])
                sink.add("duplicate IpcHandler method '" + target + "." + method + "'");
            methodSeen[method] = true;
            if (ipcByTarget[target].indexOf(method) === -1)
                ipcByTarget[target].push(method);
        }
        _checkHandlerOwner("IpcHandler", target, claims, candidateId, candidateDomain, excludeOwner, sink.add);
    }
    for (var j = 0; j < intents.length; j += 1) {
        var intentTarget = _isObj(intents[j]) ? _text(intents[j].target) : "";
        if (!intentTarget)
            continue;
        if (_INVALID_HANDLER_TARGETS.indexOf(intentTarget) !== -1) {
            sink.add("invalid registerIntentHandler target '" + intentTarget + "'");
            continue;
        }
        if (intentSeen[intentTarget])
            sink.add("duplicate registerIntentHandler target '" + intentTarget + "'");
        intentSeen[intentTarget] = true;
        if (ipcSeen[intentTarget])
            sink.add("target '" + intentTarget + "' is declared as both IpcHandler and registerIntentHandler");
        _checkHandlerOwner("registerIntentHandler", intentTarget, claims, candidateId, candidateDomain, excludeOwner, sink.add);
    }
    var actions = _listField(candidate, "actions");
    for (var a = 0; a < actions.length; a += 1) {
        if (!_isObj(actions[a]))
            continue;
        var actionId = _text(actions[a].id);
        var actionTarget = _text(actions[a].target);
        var actionMethod = _text(actions[a].method);
        if (ipcByTarget[actionTarget]) {
            if (ipcByTarget[actionTarget].indexOf(actionMethod) === -1)
                sink.add("action '" + actionId + "' target '" + actionTarget + "' has no IpcHandler method '" + actionMethod + "'");
        } else if (!intentSeen[actionTarget]) {
            sink.add("action '" + actionId + "' target '" + actionTarget + "' has no IpcHandler or registerIntentHandler in the plugin");
        }
    }
    return sink.list;
}
