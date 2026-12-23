.pragma library

function localizedText(value, language) {
    if (!value)
        return "";
    if (typeof value === "string")
        return value;
    if (typeof value === "object") {
        const lang = String(language || "en").toLowerCase();
        if (lang.indexOf("zh") === 0 && value.zh)
            return String(value.zh);
        if (value.en)
            return String(value.en);
        for (const k in value) {
            if (typeof value[k] === "string" && value[k].length > 0)
                return value[k];
        }
    }
    return "";
}

function availableCategories(entries) {
    const seen = {};
    const list = entries || [];
    for (let i = 0; i < list.length; i++) {
        const cat = String(list[i].category || "").trim();
        if (cat)
            seen[cat] = true;
        const tags = list[i].tags || [];
        for (let j = 0; j < tags.length; j++) {
            const t = String(tags[j] || "").trim();
            if (t)
                seen[t] = true;
        }
    }
    return Object.keys(seen).sort();
}

function filteredCatalog(entries, query, filter, language) {
    const all = entries || [];
    const q = String(query || "").trim().toLowerCase();
    const f = filter;
    const out = [];
    for (let i = 0; i < all.length; i++) {
        const e = all[i];
        if (f === "official" && e.official !== true)
            continue;
        if (f === "installed" && e.installed !== true)
            continue;
        if (f === "available" && e.installed === true)
            continue;
        if (f !== "all" && f !== "official" && f !== "installed" && f !== "available") {
            const cat = String(e.category || "").trim();
            const tags = e.tags || [];
            if (cat !== f && tags.indexOf(f) === -1)
                continue;
        }
        if (q.length > 0) {
            const desc = localizedText(e.description, language);
            const hay = (String(e.id || "") + " " + String(e.name || "") + " " + desc + " " + String(e.author || "") + " " + String(e.repo_slug || "")).toLowerCase();
            if (hay.indexOf(q) === -1)
                continue;
        }
        out.push(e);
    }
    return out;
}

function settingsRouteForPlugin(routes, unitId) {
    const list = routes || [];
    for (let i = 0; i < list.length; i++) {
        if (list[i].pluginId === unitId)
            return list[i].id;
    }
    return "";
}

function shortCommit(sha) {
    const s = String(sha || "").trim();
    return s.length > 7 ? s.slice(0, 7) : s;
}

function formatTimestamp(iso) {
    const raw = String(iso || "").trim();
    if (!raw)
        return "";
    const dt = new Date(raw);
    if (isNaN(dt.getTime()))
        return raw;
    const pad = n => n < 10 ? "0" + n : String(n);
    return dt.getFullYear() + "-" + pad(dt.getMonth() + 1) + "-" + pad(dt.getDate()) + " " + pad(dt.getHours()) + ":" + pad(dt.getMinutes());
}

function formatOriginSubtext(modelData, isPending, isTripped, isEnabled, source, translate) {
    if (isPending)
        return translate("Applying…");
    if (isTripped)
        return translate("Failed (circuit breaker tripped — toggle to retry)");
    const parts = [isEnabled ? translate("Enabled") : translate("Disabled")];
    if (source) {
        if (source.repo_slug)
            parts.push(source.repo_slug);
        else if (source.local_only)
            parts.push(translate("Local"));
        else if (source.is_git)
            parts.push("git");
        if (source.subpath)
            parts.push("#" + source.subpath);
        if (source.commit)
            parts.push(shortCommit(source.commit));
    }
    return parts.join(" · ");
}
