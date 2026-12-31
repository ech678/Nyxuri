.pragma library

function _maskSource(text) {
    var source = String(text || "");
    var out = "";
    var i = 0;
    while (i < source.length) {
        var ch = source.charAt(i);
        if (ch === "/" && source.charAt(i + 1) === "/") {
            out += "  ";
            i += 2;
            while (i < source.length && source.charAt(i) !== "\n") {
                out += " ";
                i += 1;
            }
            continue;
        }
        if (ch === "/" && source.charAt(i + 1) === "*") {
            out += "  ";
            i += 2;
            while (i < source.length && !(source.charAt(i) === "*" && source.charAt(i + 1) === "/")) {
                out += source.charAt(i) === "\n" ? "\n" : " ";
                i += 1;
            }
            if (i < source.length) {
                out += "  ";
                i += 2;
            }
            continue;
        }
        if (ch === "\"" || ch === "'" || ch === "`") {
            var quote = ch;
            out += quote;
            i += 1;
            while (i < source.length) {
                var inner = source.charAt(i);
                if (inner === "\\") {
                    out += i + 1 < source.length ? "  " : " ";
                    i += 2;
                    continue;
                }
                if (inner === quote) {
                    out += quote;
                    i += 1;
                    break;
                }
                out += inner === "\n" ? "\n" : " ";
                i += 1;
            }
            continue;
        }
        out += ch;
        i += 1;
    }
    return out;
}

function _readString(source, position) {
    var i = position;
    while (i < source.length && /\s/.test(source.charAt(i)))
        i += 1;
    if (i >= source.length)
        return null;
    var quote = source.charAt(i);
    if (quote !== "\"" && quote !== "'" && quote !== "`")
        return null;
    var out = "";
    i += 1;
    while (i < source.length) {
        var ch = source.charAt(i);
        if (ch === "\\") {
            var next = source.charAt(i + 1);
            if (next === "n")
                out += "\n";
            else if (next === "t")
                out += "\t";
            else if (next !== "")
                out += next;
            i += 2;
            continue;
        }
        if (ch === quote)
            return out;
        out += ch;
        i += 1;
    }
    return null;
}

function _blockEnd(masked, openIndex) {
    var depth = 0;
    for (var i = openIndex; i < masked.length; i += 1) {
        var ch = masked.charAt(i);
        if (ch === "{")
            depth += 1;
        else if (ch === "}") {
            depth -= 1;
            if (depth === 0)
                return i + 1;
        }
    }
    return masked.length;
}

function _collectIpc(source, masked, path, declarations) {
    var pattern = /\bIpcHandler\s*\{/g;
    var match;
    while ((match = pattern.exec(masked)) !== null) {
        var blockStart = match.index;
        var blockEnd = _blockEnd(masked, match.index + match[0].length - 1);
        var block = masked.slice(blockStart, blockEnd);
        var targetMatch = /\btarget\s*:/.exec(block);
        if (!targetMatch)
            continue;
        var target = _readString(source, blockStart + targetMatch.index + targetMatch[0].length);
        if (target === null || target === "")
            continue;
        var methods = [];
        var depth = 0;
        var index = blockStart;
        while (index < blockEnd) {
            var ch = masked.charAt(index);
            if (ch === "{") {
                depth += 1;
                index += 1;
                continue;
            }
            if (ch === "}") {
                depth -= 1;
                index += 1;
                continue;
            }
            if (depth === 1 && ch === "f") {
                var before = index > blockStart ? masked.charAt(index - 1) : "";
                if (!/[A-Za-z0-9_$]/.test(before)) {
                    var methodMatch = /^function\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*\(/.exec(masked.slice(index));
                    if (methodMatch) {
                        methods.push(methodMatch[1]);
                        index += methodMatch[0].length;
                        continue;
                    }
                }
            }
            index += 1;
        }
        declarations.ipc.push({target: target, methods: methods, file: path});
    }
}

function _collectIntents(source, masked, path, declarations) {
    var pattern = /\bregisterIntentHandler\s*\(/g;
    var match;
    while ((match = pattern.exec(masked)) !== null) {
        var target = _readString(source, match.index + match[0].length);
        if (target === null || target === "")
            continue;
        declarations.intents.push({target: target, file: path});
    }
}

function collect(files) {
    var declarations = {ipc: [], intents: []};
    var list = Array.isArray(files) ? files.slice() : [];
    list.sort(function (a, b) {
        var left = String(a && a.path !== undefined ? a.path : "");
        var right = String(b && b.path !== undefined ? b.path : "");
        return left < right ? -1 : (left > right ? 1 : 0);
    });
    for (var i = 0; i < list.length; i += 1) {
        var entry = list[i] || {};
        var path = String(entry.path || "");
        var content = String(entry.content || "");
        if (!path || !content)
            continue;
        var masked = _maskSource(content);
        _collectIpc(content, masked, path, declarations);
        _collectIntents(content, masked, path, declarations);
    }
    return declarations;
}

function _appendUnique(list, value) {
    if (list.indexOf(value) === -1)
        list.push(value);
}

function canonical(declarations) {
    var source = declarations || {};
    var ipcIn = Array.isArray(source.ipc) ? source.ipc : [];
    var intentsIn = Array.isArray(source.intents) ? source.intents : [];
    var ipcOut = {};
    var intentsOut = [];
    for (var i = 0; i < ipcIn.length; i += 1) {
        var entry = ipcIn[i] || {};
        var target = String(entry.target || "");
        if (!target)
            continue;
        if (!Object.prototype.hasOwnProperty.call(ipcOut, target))
            ipcOut[target] = [];
        var methods = Array.isArray(entry.methods) ? entry.methods : [];
        for (var j = 0; j < methods.length; j += 1) {
            var method = String(methods[j] || "");
            if (method)
                _appendUnique(ipcOut[target], method);
        }
    }
    for (var k = 0; k < intentsIn.length; k += 1) {
        var intent = intentsIn[k] || {};
        var intentTarget = String(intent.target || "");
        if (intentTarget)
            _appendUnique(intentsOut, intentTarget);
    }
    return {ipc: ipcOut, intents: intentsOut};
}
