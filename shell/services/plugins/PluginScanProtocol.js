.pragma library

.import "../../commons/i18n/Languages.js" as Languages

var MAGIC = "@@NYXURI-SCAN@@";
var VERSION = "1";
var ROLES = ["configroot", "firstparty", "thirdparty"];
var TYPES = ["dirs", "manifest", "i18n", "files", "revision", "source", "limit"];
var PLUGIN_I18N_LANGS = Languages.translationLanguages();

function _utf8Decode(bytes) {
    var out = "";
    var i = 0;
    while (i < bytes.length) {
        var b = bytes[i];
        if (b < 0x80) {
            out += String.fromCharCode(b);
            i += 1;
            continue;
        }
        var cp = 0;
        var extra = 0;
        if ((b & 0xE0) === 0xC0) {
            cp = b & 0x1F;
            extra = 1;
        } else if ((b & 0xF0) === 0xE0) {
            cp = b & 0x0F;
            extra = 2;
        } else if ((b & 0xF8) === 0xF0) {
            cp = b & 0x07;
            extra = 3;
        } else {
            out += "\uFFFD";
            i += 1;
            continue;
        }
        if (i + extra >= bytes.length) {
            out += "\uFFFD";
            i += 1;
            continue;
        }
        var valid = true;
        for (var j = 1; j <= extra; j += 1) {
            var cont = bytes[i + j];
            if ((cont & 0xC0) !== 0x80) {
                valid = false;
                break;
            }
            cp = (cp << 6) | (cont & 0x3F);
        }
        if (!valid || (extra === 1 && cp < 0x80) || (extra === 2 && cp < 0x800)
                || (extra === 3 && cp < 0x10000) || cp > 0x10FFFF
                || (cp >= 0xD800 && cp <= 0xDFFF)) {
            out += "\uFFFD";
            i += 1;
            continue;
        }
        if (cp > 0xFFFF) {
            cp -= 0x10000;
            out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
        } else {
            out += String.fromCharCode(cp);
        }
        i += extra + 1;
    }
    return out;
}

function _decodeHex(value) {
    var text = String(value || "");
    if (text === "-")
        return "";
    if (!text || text.length % 2 !== 0)
        return null;
    var bytes = [];
    for (var i = 0; i < text.length; i += 2) {
        var pair = text.slice(i, i + 2);
        if (!/^[0-9a-fA-F]{2}$/.test(pair))
            return null;
        bytes.push(parseInt(pair, 16));
    }
    return _utf8Decode(bytes);
}

function parseFrames(text) {
    var frames = [];
    var errors = [];
    var lines = String(text || "").split("\n");
    for (var i = 0; i < lines.length; i += 1) {
        var line = lines[i];
        if (line.indexOf(MAGIC) === -1)
            continue;
        var tokens = line.split(" ");
        if (tokens.length !== 7 || tokens[0] !== MAGIC || tokens[1] !== VERSION) {
            errors.push("malformed frame at line " + (i + 1));
            continue;
        }
        var role = tokens[2];
        var type = tokens[3];
        if (ROLES.indexOf(role) === -1 || TYPES.indexOf(type) === -1) {
            errors.push("unknown frame kind at line " + (i + 1));
            continue;
        }
        var dir = _decodeHex(tokens[4]);
        var key = _decodeHex(tokens[5]);
        var body = _decodeHex(tokens[6]);
        if (dir === null || key === null || body === null || dir === "") {
            errors.push("invalid frame payload at line " + (i + 1));
            continue;
        }
        frames.push({role: role, type: type, dir: dir, key: key, body: body});
    }
    return {frames: frames, errors: errors};
}

function _normRoot(root) {
    var text = String(root || "");
    while (text.length > 1 && text.charAt(text.length - 1) === "/")
        text = text.slice(0, -1);
    return text;
}

function _parentDir(path) {
    var text = String(path || "");
    var index = text.lastIndexOf("/");
    if (index < 0)
        return "";
    if (index === 0)
        return "/";
    return text.slice(0, index);
}

function _leafName(path) {
    var text = String(path || "");
    var index = text.lastIndexOf("/");
    return index < 0 ? text : text.slice(index + 1);
}

function _isSafeLeaf(name) {
    var text = String(name || "");
    if (!text || text === "." || text === "..")
        return false;
    if (text.indexOf("/") !== -1 || text.indexOf("\\") !== -1)
        return false;
    for (var i = 0; i < text.length; i += 1) {
        var code = text.charCodeAt(i);
        if (code < 32 || code === 127)
            return false;
    }
    return true;
}

function _isSafeRel(path) {
    var text = String(path || "");
    if (!text || text.charAt(0) === "/" || text.indexOf("\\") !== -1)
        return false;
    var parts = text.split("/");
    for (var i = 0; i < parts.length; i += 1) {
        if (!_isSafeLeaf(parts[i]))
            return false;
    }
    return true;
}

function _isI18nLang(lang) {
    return /^[A-Za-z0-9][A-Za-z0-9_.-]*$/.test(String(lang || ""));
}

function _parseInventory(payload) {
    var files = {};
    var records = String(payload || "").split("\u0000");
    for (var i = 0; i < records.length; i += 1) {
        var record = records[i];
        if (record.length < 3 || record.charAt(1) !== " ")
            continue;
        var rel = record.slice(2);
        if (!rel)
            continue;
        files[rel] = record.charAt(0);
    }
    return files;
}

function _newGroup(role, dir) {
    return {
        role: role,
        dir: dir,
        manifest: null,
        manifestSeen: false,
        duplicateManifest: false,
        files: null,
        filesSeen: false,
        duplicateFiles: false,
        revision: "",
        revisionSeen: false,
        i18n: [],
        sources: [],
        limited: false,
        badSource: false
    };
}

function _revisionSeed(group) {
    var parts = [String(group.manifest || "")];
    var sources = Array.isArray(group.sources) ? group.sources.slice() : [];
    sources.sort(function (a, b) {
        return a.path < b.path ? -1 : (a.path > b.path ? 1 : 0);
    });
    for (var i = 0; i < sources.length; i += 1)
        parts.push(String(sources[i].path || "") + "\u0000" + String(sources[i].content || ""));
    return parts.join("\u0000");
}

function _revision(group) {
    if (group && typeof group.revision === "string" && group.revision !== "")
        return group.revision;
    var text = _revisionSeed(group);
    var hash = 0x811c9dc5;
    for (var i = 0; i < text.length; i += 1) {
        hash ^= text.charCodeAt(i) & 0xff;
        hash = (hash * 0x01000193) >>> 0;
    }
    return text.length + ":" + hash.toString(16);
}

function _dependencyCycleFrom(graph, start) {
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
            for (var i = 0; i < deps.length; i += 1) {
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

function run(text, deps) {
    deps = deps || {};
    var roots = {
        configroot: _normRoot(deps.roots && deps.roots.configroot),
        firstparty: _normRoot(deps.roots && deps.roots.firstparty),
        thirdparty: _normRoot(deps.roots && deps.roots.thirdparty)
    };
    var parsed = parseFrames(text);
    var protocolErrors = parsed.errors.slice();
    var warnings = [];
    var groups = {};
    function groupFor(dir, role) {
        if (!Object.prototype.hasOwnProperty.call(groups, dir))
            groups[dir] = _newGroup(role, dir);
        return groups[dir];
    }
    for (var fi = 0; fi < parsed.frames.length; fi += 1) {
        var frame = parsed.frames[fi];
        var role = frame.role;
        var dir = frame.dir;
        if (frame.type === "dirs") {
            if (role !== "configroot" || dir !== roots.configroot) {
                protocolErrors.push("frame outside its root: " + role + " dirs " + dir);
                continue;
            }
            var listed = String(frame.body || "").split("\u0000");
            for (var li = 0; li < listed.length; li += 1) {
                var child = listed[li];
                if (!child)
                    continue;
                if (!_isSafeLeaf(_leafName(child)) || _parentDir(child) !== roots.configroot) {
                    protocolErrors.push("config dir outside its root: " + child);
                    continue;
                }
                groupFor(child, role);
            }
            continue;
        }
        if (!_isSafeLeaf(_leafName(dir)) || _parentDir(dir) !== roots[role]) {
            protocolErrors.push("frame outside its root: " + role + " " + frame.type + " " + dir);
            continue;
        }
        var group = groupFor(dir, role);
        if (group.role !== role) {
            protocolErrors.push("frame role mismatch for " + dir);
            continue;
        }
        if (role === "configroot") {
            if (frame.type === "manifest") {
                if (group.manifestSeen) {
                    group.duplicateManifest = true;
                    protocolErrors.push("duplicate manifest frame for " + dir);
                } else {
                    group.manifest = frame.body;
                    group.manifestSeen = true;
                }
                continue;
            }
            protocolErrors.push("unexpected config root frame '" + frame.type + "' at " + dir);
            continue;
        }
        if (frame.type === "manifest") {
            if (group.manifestSeen) {
                group.duplicateManifest = true;
                protocolErrors.push("duplicate manifest frame for " + dir);
            } else {
                group.manifest = frame.body;
                group.manifestSeen = true;
            }
        } else if (frame.type === "files") {
            if (group.filesSeen) {
                group.duplicateFiles = true;
                protocolErrors.push("duplicate files frame for " + dir);
            } else {
                group.files = _parseInventory(frame.body);
                group.filesSeen = true;
            }
        } else if (frame.type === "revision") {
            if (group.revisionSeen) {
                protocolErrors.push("duplicate revision frame for " + dir);
            } else if (String(frame.body || "") === "") {
                protocolErrors.push("empty revision frame for " + dir);
            } else {
                group.revision = String(frame.body);
                group.revisionSeen = true;
            }
        } else if (frame.type === "i18n") {
            if (!_isI18nLang(frame.key)) {
                warnings.push("ignored i18n frame with invalid language at " + dir);
                continue;
            }
            group.i18n.push({lang: frame.key, content: frame.body});
        } else if (frame.type === "source") {
            if (!_isSafeRel(frame.key)) {
                group.badSource = true;
                warnings.push("ignored unsafe source path at " + dir);
                continue;
            }
            group.sources.push({path: frame.key, content: frame.body});
        } else if (frame.type === "limit") {
            group.limited = true;
        } else {
            protocolErrors.push("unexpected frame '" + frame.type + "' at " + dir);
        }
    }

    var dirs = Object.keys(groups).sort();
    var configRootPlugins = [];
    for (var ci = 0; ci < dirs.length; ci += 1) {
        var cgroup = groups[dirs[ci]];
        if (cgroup.role !== "configroot")
            continue;
        var cleaf = _leafName(dirs[ci]);
        var crecord = null;
        if (cgroup.manifestSeen && !cgroup.duplicateManifest) {
            try {
                var craw = deps.parseToml(cgroup.manifest);
                if (typeof deps.baselineRecord === "function")
                    crecord = deps.baselineRecord(craw, cleaf, dirs[ci]);
            } catch (error) {
                warnings.push("config root manifest unreadable at " + dirs[ci] + ": " + String(error));
            }
        }
        if (!crecord) {
            crecord = {
                id: cleaf,
                domain: cleaf,
                dir: dirs[ci],
                settingsRoutes: [],
                settingsAnchors: [],
                actions: [],
                dependencies: [],
                barWidgets: [],
                sidebar: null,
                sidebars: []
            };
        }
        crecord.id = cleaf;
        crecord.domain = cleaf;
        crecord.dir = dirs[ci];
        configRootPlugins.push(crecord);
    }

    var failed = [];
    var firstParty = {};
    var idPrefix = String(deps.idPrefix || "");
    for (var fpi = 0; fpi < dirs.length; fpi += 1) {
        var fpGroup = groups[dirs[fpi]];
        if (fpGroup.role !== "firstparty")
            continue;
        var fpExpected = idPrefix + _leafName(dirs[fpi]);
        if (fpGroup.duplicateManifest || fpGroup.duplicateFiles) {
            failed.push({id: fpExpected, error: "duplicate scan frame"});
            continue;
        }
        if (!fpGroup.manifestSeen) {
            failed.push({id: fpExpected, error: "manifest missing"});
            continue;
        }
        var fpRaw;
        try {
            fpRaw = deps.parseToml(fpGroup.manifest);
        } catch (fpError) {
            failed.push({id: fpExpected, error: String(fpError)});
            continue;
        }
        var fpRecord = null;
        try {
            fpRecord = deps.validateManifest(fpRaw, fpExpected, dirs[fpi], {files: fpGroup.files || {}});
        } catch (fpValidateError) {
            failed.push({id: fpExpected, error: String(fpValidateError)});
            continue;
        }
        if (!fpRecord) {
            failed.push({id: fpExpected, error: "manifest rejected"});
            continue;
        }
        fpRecord.sourceRevision = _revision(fpGroup);
        firstParty[fpRecord.id] = fpRecord;
    }

    var thirdParty = {};
    var thirdPartyGroups = {};
    for (var tpi = 0; tpi < dirs.length; tpi += 1) {
        var tpGroup = groups[dirs[tpi]];
        if (tpGroup.role !== "thirdparty")
            continue;
        var tpExpected = _leafName(dirs[tpi]);
        if (tpGroup.limited || tpGroup.badSource) {
            failed.push({
                id: tpExpected,
                error: tpGroup.badSource
                    ? "unsafe source path in plugin"
                    : "plugin source exceeds static handler scan limit"
            });
            continue;
        }
        if (tpGroup.duplicateManifest || tpGroup.duplicateFiles) {
            failed.push({id: tpExpected, error: "duplicate scan frame"});
            continue;
        }
        if (!tpGroup.manifestSeen) {
            failed.push({id: tpExpected, error: "manifest missing"});
            continue;
        }
        var tpRaw;
        try {
            tpRaw = deps.parseToml(tpGroup.manifest);
        } catch (tpError) {
            failed.push({id: tpExpected, error: String(tpError)});
            continue;
        }
        var tpRecord = null;
        try {
            tpRecord = deps.validateManifest(tpRaw, tpExpected, dirs[tpi], {files: tpGroup.files || {}});
        } catch (tpValidateError) {
            failed.push({id: tpExpected, error: String(tpValidateError)});
            continue;
        }
        if (!tpRecord) {
            failed.push({id: tpExpected, error: "manifest rejected"});
            continue;
        }
        tpRecord.sourceRevision = _revision(tpGroup);
        if (!deps.isReverseDns(tpRecord.id)) {
            failed.push({id: tpRecord.id, error: "id is not safe or reserved"});
            continue;
        }
        thirdParty[tpRecord.id] = tpRecord;
        thirdPartyGroups[tpRecord.id] = tpGroup;
    }

    var merged = {};
    for (var firstKey in firstParty)
        merged[firstKey] = firstParty[firstKey];
    var accepted = Object.keys(firstParty).map(function (id) {
        return firstParty[id];
    });
    var firstPartyDomains = accepted.map(function (record) {
        return record.domain;
    });
    var baselineRecords = accepted.concat(configRootPlugins);
    var thirdKeys = Object.keys(thirdParty).sort(function (a, b) {
        var ra = thirdParty[a];
        var rb = thirdParty[b];
        return (ra.order - rb.order) || (a < b ? -1 : 1);
    });
    var pending = [];
    for (var ti = 0; ti < thirdKeys.length; ti += 1) {
        var tk = thirdKeys[ti];
        if (firstParty[tk] !== undefined || tk.indexOf("shell.") === 0 || tk.indexOf("nyxuri.") === 0) {
            failed.push({id: tk, error: "id is reserved for first-party plugins"});
            continue;
        }
        if (deps.isReservedThirdPartyDomain(thirdParty[tk].domain, firstPartyDomains)) {
            failed.push({id: tk, error: "id collides with a first-party domain"});
            continue;
        }
        pending.push(tk);
    }
    var pendingSet = Object.create(null);
    for (var pi = 0; pi < pending.length; pi += 1)
        pendingSet[pending[pi]] = true;
    var processed = Object.create(null);
    var remaining = pending.slice();
    function attemptAccept(acceptId) {
        var tpGroupForAccept = thirdPartyGroups[acceptId] || _newGroup("thirdparty", thirdParty[acceptId].dir);
        var declarations = typeof deps.collectHandlers === "function"
            ? deps.collectHandlers(tpGroupForAccept.sources)
            : {ipc: [], intents: []};
        var candidate = thirdParty[acceptId];
        candidate.handlers = typeof deps.canonicalHandlers === "function"
            ? deps.canonicalHandlers(declarations)
            : {ipc: {}, intents: []};
        var conflicts = deps.validateCandidate(candidate, baselineRecords) || [];
        var handlerConflicts = typeof deps.validateHandlers === "function"
            ? (deps.validateHandlers(declarations, candidate, baselineRecords) || [])
            : [];
        conflicts = conflicts.concat(handlerConflicts);
        if (conflicts.length > 0) {
            failed.push({id: acceptId, error: "host contract conflict: " + conflicts.join("; ")});
            return;
        }
        merged[acceptId] = candidate;
        baselineRecords.push(candidate);
    }
    while (remaining.length > 0) {
        var readyIndex = -1;
        for (var ri = 0; ri < remaining.length; ri += 1) {
            var candidateId = remaining[ri];
            var candidateDeps = Array.isArray(thirdParty[candidateId].dependencies)
                ? thirdParty[candidateId].dependencies : [];
            var blocked = false;
            for (var di = 0; di < candidateDeps.length; di += 1) {
                var depId = String(candidateDeps[di] || "");
                if (pendingSet[depId] && !processed[depId]) {
                    blocked = true;
                    break;
                }
            }
            if (!blocked) {
                readyIndex = ri;
                break;
            }
        }
        if (readyIndex === -1)
            break;
        var readyId = remaining.splice(readyIndex, 1)[0];
        processed[readyId] = true;
        attemptAccept(readyId);
    }
    if (remaining.length > 0) {
        var remainingSet = Object.create(null);
        for (var rsi = 0; rsi < remaining.length; rsi += 1)
            remainingSet[remaining[rsi]] = true;
        var remainingGraph = Object.create(null);
        for (var rgi = 0; rgi < remaining.length; rgi += 1) {
            var nodeId = remaining[rgi];
            var nodeDeps = Array.isArray(thirdParty[nodeId].dependencies)
                ? thirdParty[nodeId].dependencies : [];
            var edges = [];
            for (var edi = 0; edi < nodeDeps.length; edi += 1) {
                var edgeId = String(nodeDeps[edi] || "");
                if (remainingSet[edgeId])
                    edges.push(edgeId);
            }
            remainingGraph[nodeId] = edges;
        }
        for (var rfi = 0; rfi < remaining.length; rfi += 1) {
            var stuckId = remaining[rfi];
            var cycle = _dependencyCycleFrom(remainingGraph, stuckId);
            if (cycle.length > 0) {
                failed.push({
                    id: stuckId,
                    error: "host contract conflict: dependency cycle detected: " + cycle.join(" -> ")
                });
                continue;
            }
            attemptAccept(stuckId);
        }
    }

    var acceptedDirs = {};
    for (var mergedKey in merged)
        acceptedDirs[merged[mergedKey].dir] = true;
    var pluginI18n = {};
    for (var di = 0; di < dirs.length; di += 1) {
        if (!acceptedDirs[dirs[di]])
            continue;
        var i18nGroup = groups[dirs[di]];
        for (var ii = 0; ii < i18nGroup.i18n.length; ii += 1) {
            var entry = i18nGroup.i18n[ii];
            if (!entry.content)
                continue;
            if (PLUGIN_I18N_LANGS.indexOf(entry.lang) === -1) {
                warnings.push("ignored plugin i18n locale '" + entry.lang + "' at " + dirs[di]);
                continue;
            }
            if (!Object.prototype.hasOwnProperty.call(pluginI18n, entry.lang))
                pluginI18n[entry.lang] = [];
            pluginI18n[entry.lang].push(entry.content);
        }
    }

    return {
        records: merged,
        configRootPlugins: configRootPlugins,
        failed: failed,
        pluginI18n: pluginI18n,
        warnings: protocolErrors.concat(warnings),
        protocolErrors: protocolErrors
    };
}
