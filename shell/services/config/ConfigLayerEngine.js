.pragma library

// Pure layered-TOML merge, diff, and origin-tracking engine.
// Zero Qt/Quickshell dependencies so it runs identically in QJSEngine and Node/CLI probes.

function isPlainObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function hasOwn(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key);
}

function cloneValue(value) {
    if (Array.isArray(value))
        return value.map(cloneValue);
    if (isPlainObject(value)) {
        const out = {};
        const keys = Object.keys(value);
        for (let i = 0; i < keys.length; ++i) {
            const k = keys[i];
            if (value[k] !== undefined)
                out[k] = cloneValue(value[k]);
        }
        return out;
    }
    return value;
}

function deepEqual(a, b) {
    if (a === b)
        return true;
    if (a === null || b === null || a === undefined || b === undefined)
        return false;
    if (typeof a !== typeof b)
        return false;
    if (Array.isArray(a)) {
        if (!Array.isArray(b) || a.length !== b.length)
            return false;
        for (let i = 0; i < a.length; ++i) {
            if (!deepEqual(a[i], b[i]))
                return false;
        }
        return true;
    }
    if (Array.isArray(b))
        return false;
    if (isPlainObject(a) && isPlainObject(b)) {
        const ka = Object.keys(a);
        const kb = Object.keys(b);
        if (ka.length !== kb.length)
            return false;
        for (let i = 0; i < ka.length; ++i) {
            const k = ka[i];
            if (!hasOwn(b, k) || !deepEqual(a[k], b[k]))
                return false;
        }
        return true;
    }
    return false;
}

// Non-mutating recursive table merge: plain objects merge key-by-key;
// scalars and arrays from overlay replace base.
function deepMerge(base, overlay) {
    const out = isPlainObject(base) ? cloneValue(base) : {};
    if (!isPlainObject(overlay))
        return out;
    const keys = Object.keys(overlay);
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const ov = overlay[k];
        if (ov === undefined || ov === null)
            continue;
        if (isPlainObject(ov) && isPlainObject(out[k]))
            out[k] = deepMerge(out[k], ov);
        else
            out[k] = cloneValue(ov);
    }
    return out;
}

// Recursive minimal diff: returns undefined when `effective` equals `base`,
// drops default/base-matching keys, and collapses emptied tables.
function diffAgainstBase(effective, base) {
    if (effective === undefined || effective === null)
        return undefined;
    if (!isPlainObject(effective))
        return deepEqual(effective, base) ? undefined : cloneValue(effective);

    const baseObj = isPlainObject(base) ? base : {};
    const out = {};
    const keys = Object.keys(effective);
    let count = 0;
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const diffed = diffAgainstBase(effective[k], baseObj[k]);
        if (diffed === undefined)
            continue;
        out[k] = diffed;
        count += 1;
    }
    return count > 0 ? out : undefined;
}

function recordOrigins(obj, layer, source, prefix, origins) {
    if (!isPlainObject(obj))
        return;
    const keys = Object.keys(obj);
    for (let i = 0; i < keys.length; ++i) {
        const k = keys[i];
        const val = obj[k];
        if (val === undefined || val === null)
            continue;
        const path = prefix ? (prefix + "." + k) : k;
        if (isPlainObject(val)) {
            const childKeys = Object.keys(val);
            if (childKeys.length === 0)
                origins[path] = { layer: layer, source: source };
            else
                recordOrigins(val, layer, source, path, origins);
        } else {
            origins[path] = { layer: layer, source: source };
        }
    }
}

// Merges built-in defaults, ordered user files [{label, data}], and GUI overrides.
// Returns { userLayer, userBase, effective, origins }.
function buildLayeredConfig(defaultsObj, userFiles, overridesObj) {
    const origins = {};
    const defaults = isPlainObject(defaultsObj) ? cloneValue(defaultsObj) : {};
    recordOrigins(defaults, "default", "builtin", "", origins);

    let userLayer = {};
    const files = Array.isArray(userFiles) ? userFiles : [];
    for (let i = 0; i < files.length; ++i) {
        const entry = files[i];
        if (!entry || !isPlainObject(entry.data))
            continue;
        userLayer = deepMerge(userLayer, entry.data);
        recordOrigins(entry.data, "user", String(entry.label || "config.toml"), "", origins);
    }

    const userBase = deepMerge(defaults, userLayer);
    const overrides = isPlainObject(overridesObj) ? overridesObj : {};
    const effective = deepMerge(userBase, overrides);
    recordOrigins(overrides, "override", "overrides.toml", "", origins);

    return {
        userLayer: userLayer,
        userBase: userBase,
        effective: effective,
        origins: origins
    };
}

function getAtPath(obj, path, fallback) {
    if (!path || !isPlainObject(obj))
        return fallback;
    const parts = String(path).split(".");
    let curr = obj;
    for (let i = 0; i < parts.length; ++i) {
        if (!isPlainObject(curr) || !hasOwn(curr, parts[i]))
            return fallback;
        curr = curr[parts[i]];
    }
    return curr !== undefined && curr !== null ? curr : fallback;
}

function setAtPath(obj, path, value) {
    if (!path)
        return isPlainObject(obj) ? cloneValue(obj) : {};
    const parts = String(path).split(".");
    const root = isPlainObject(obj) ? cloneValue(obj) : {};
    let curr = root;
    for (let i = 0; i < parts.length - 1; ++i) {
        const key = parts[i];
        if (!isPlainObject(curr[key]))
            curr[key] = {};
        else
            curr[key] = cloneValue(curr[key]);
        curr = curr[key];
    }
    curr[parts[parts.length - 1]] = cloneValue(value);
    return root;
}

function deleteAtPath(obj, path) {
    if (!path || !isPlainObject(obj))
        return isPlainObject(obj) ? cloneValue(obj) : {};
    const parts = String(path).split(".");
    const root = cloneValue(obj);
    const stack = [];
    let curr = root;
    for (let i = 0; i < parts.length - 1; ++i) {
        const key = parts[i];
        if (!isPlainObject(curr[key]))
            return root;
        stack.push({ parent: curr, key: key });
        curr = curr[key];
    }
    delete curr[parts[parts.length - 1]];
    for (let i = stack.length - 1; i >= 0; --i) {
        const frame = stack[i];
        if (Object.keys(frame.parent[frame.key]).length === 0)
            delete frame.parent[frame.key];
        else
            break;
    }
    return root;
}

function changedTopSections(prevObj, nextObj) {
    const prev = isPlainObject(prevObj) ? prevObj : {};
    const next = isPlainObject(nextObj) ? nextObj : {};
    const seen = {};
    const changed = [];
    const allKeys = Object.keys(prev).concat(Object.keys(next));
    for (let i = 0; i < allKeys.length; ++i) {
        const k = allKeys[i];
        if (hasOwn(seen, k))
            continue;
        seen[k] = true;
        if (!deepEqual(prev[k], next[k]))
            changed.push(k);
    }
    return changed;
}
