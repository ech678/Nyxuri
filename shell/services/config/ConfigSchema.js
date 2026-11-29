.pragma library

// Declarative schema validator, default-tree generator, and diagnostic collector.
// Schema node shapes:
//   Leaf spec: { type: "bool"|"int"|"real"|"enum"|"string"|"stringList"|"color"|"custom", default, ... }
//   Subtable:  plain object of child specs (detected by absence of `type`).

function isPlainObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isSpecLeaf(node) {
    return isPlainObject(node) && typeof node.type === "string";
}

function resolveDefault(spec, ctx) {
    const d = spec.default;
    if (typeof d === "function")
        return d(ctx || {});
    if (Array.isArray(d))
        return d.slice();
    if (isPlainObject(d))
        return Object.assign({}, d);
    return d;
}

function buildDefaults(schemaNode, ctx) {
    if (isSpecLeaf(schemaNode))
        return resolveDefault(schemaNode, ctx);
    const out = {};
    if (!isPlainObject(schemaNode))
        return out;
    const keys = Object.keys(schemaNode);
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const child = buildDefaults(schemaNode[k], ctx);
        if (child !== undefined)
            out[k] = child;
    }
    return out;
}

function clampInt(value, fallback, min, max) {
    if (typeof value === "boolean" || value === null || value === undefined || value === "")
        return { value: fallback, valid: false };
    const n = Number(value);
    if (!isFinite(n))
        return { value: fallback, valid: false };
    let r = Math.round(n);
    if (typeof min === "number" && r < min)
        r = min;
    if (typeof max === "number" && r > max)
        r = max;
    return { value: r, valid: true };
}

function clampReal(value, fallback, min, max, sentinel) {
    if (typeof value === "boolean" || value === null || value === undefined || value === "")
        return { value: fallback, valid: false };
    const n = Number(value);
    if (!isFinite(n))
        return { value: fallback, valid: false };
    if (typeof sentinel === "number" && n < 0)
        return { value: sentinel, valid: true };
    let r = n;
    if (typeof min === "number" && r < min)
        r = min;
    if (typeof max === "number" && r > max)
        r = max;
    return { value: r, valid: true };
}

function normalizeLeaf(raw, spec, path, ctx, diagnostics) {
    const fallback = resolveDefault(spec, ctx);
    if (raw === undefined || raw === null)
        return fallback;

    if (spec.type === "custom") {
        if (typeof spec.normalize === "function")
            return spec.normalize(raw, fallback, ctx, path, diagnostics);
        return raw;
    }

    if (spec.type === "bool") {
        if (typeof raw === "boolean")
            return raw;
        if (diagnostics)
            diagnostics.push({ path: path, message: "expected boolean, using default" });
        return fallback;
    }

    if (spec.type === "int") {
        const res = clampInt(raw, fallback, spec.min, spec.max);
        if (!res.valid && diagnostics)
            diagnostics.push({ path: path, message: "expected integer, using default" });
        return res.value;
    }

    if (spec.type === "real") {
        const res = clampReal(raw, fallback, spec.min, spec.max, spec.sentinel);
        if (!res.valid && diagnostics)
            diagnostics.push({ path: path, message: "expected number, using default" });
        return res.value;
    }

    if (spec.type === "enum") {
        const str = String(raw);
        if (Array.isArray(spec.values) && spec.values.indexOf(str) !== -1)
            return str;
        if (diagnostics)
            diagnostics.push({ path: path, message: "invalid option '" + str + "', using default" });
        return fallback;
    }

    if (spec.type === "string") {
        if (typeof raw !== "string") {
            if (diagnostics)
                diagnostics.push({ path: path, message: "expected string, using default" });
            return fallback;
        }
        let s = spec.trim ? raw.trim() : raw;
        if (typeof spec.maxLength === "number" && s.length > spec.maxLength)
            s = "";
        if (spec.noControl && /[\u0000-\u001f\u007f]/.test(s))
            s = "";
        if (spec.nonEmpty && s === "")
            return fallback;
        return s;
    }

    if (spec.type === "stringList") {
        if (!Array.isArray(raw)) {
            if (diagnostics)
                diagnostics.push({ path: path, message: "expected array, using default" });
            return fallback;
        }
        const out = [];
        for (let i = 0; i < raw.length; ++i) {
            const item = String(raw[i] || "");
            if (Array.isArray(spec.allowed) && spec.allowed.indexOf(item) === -1)
                continue;
            if (spec.unique && out.indexOf(item) !== -1)
                continue;
            out.push(item);
        }
        if (spec.fallbackIfEmpty && out.length === 0)
            return fallback;
        return out;
    }

    if (spec.type === "color") {
        const c = String(raw || "").trim().toLowerCase();
        if (/^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(c))
            return c;
        if (c === "" && spec.allowEmpty)
            return "";
        if (diagnostics)
            diagnostics.push({ path: path, message: "expected #rrggbb color, using default" });
        return fallback;
    }

    return fallback;
}

function normalizeNode(rawObj, schemaNode, path, ctx, diagnostics) {
    if (isSpecLeaf(schemaNode))
        return normalizeLeaf(rawObj, schemaNode, path, ctx, diagnostics);

    const src = isPlainObject(rawObj) ? rawObj : {};
    const out = {};
    const keys = Object.keys(schemaNode);
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const childPath = path ? (path + "." + k) : k;
        out[k] = normalizeNode(src[k], schemaNode[k], childPath, ctx, diagnostics);
    }
    return out;
}

// Normalizes `rawTree` against `schemaRoot`, preserving any undeclared sections
// (like [plugins."..."] or user custom tables) so hand-edited metadata survives.
function normalizeTree(rawTree, schemaRoot, ctx, diagnostics) {
    const src = isPlainObject(rawTree) ? rawTree : {};
    const out = normalizeNode(src, schemaRoot, "", ctx, diagnostics);
    const srcKeys = Object.keys(src);
    for (let i = 0; i < srcKeys.length; ++i) {
        const k = srcKeys[i];
        if (!Object.prototype.hasOwnProperty.call(schemaRoot, k))
            out[k] = src[k];
    }
    return out;
}
