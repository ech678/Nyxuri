.pragma library

const LAYOUT_ORDER = ["notes", "details", "default"];

function indexOfEntryId(entries, id) {
    const target = String(id || "");
    if (target === "")
        return -1;
    const list = Array.isArray(entries) ? entries : [];
    for (let i = 0; i < list.length; i++) {
        if (String(list[i]?.id || "") === target)
            return i;
    }
    return -1;
}

function menuIndex(entries, menuEntryId) {
    return indexOfEntryId(entries, menuEntryId);
}

function nextLayout(current) {
    const idx = LAYOUT_ORDER.indexOf(current);
    return LAYOUT_ORDER[(idx + 1) % LAYOUT_ORDER.length];
}

function categoryCounts(source, categoryOf) {
    const counts = {
        pinned: 0,
        image: 0,
        link: 0,
        code: 0,
        color: 0,
        file: 0
    };
    const list = Array.isArray(source) ? source : [];
    for (let i = 0; i < list.length; i++) {
        const item = list[i];
        if (item.isPin || item.pinned)
            counts.pinned += 1;
        const cat = categoryOf(item);
        if (counts[cat] !== undefined)
            counts[cat] += 1;
    }
    return counts;
}

function resolveEffectiveCategory(activeCategory, counts) {
    return activeCategory !== "all" && (counts[activeCategory] || 0) === 0 ? "all" : activeCategory;
}

function visibleCategories(catDefs, counts, effectiveCategory) {
    const visible = [];
    for (let i = 0; i < catDefs.length; i++) {
        const c = catDefs[i];
        if (c.value === "all" || c.value === effectiveCategory || (counts[c.value] || 0) > 0)
            visible.push(c);
    }
    return visible;
}

function searchHaystack(item) {
    const fileNames = Array.isArray(item.files) ? item.files.map(f => String(f.name || "")).join(" ") : "";
    return [String(item.preview || ""), String(item.searchText || ""), fileNames, String(item.mimeType || "")].join("\n").toLocaleLowerCase();
}

function matchesSearch(item, needle) {
    return searchHaystack(item).indexOf(needle) >= 0;
}

function filterEntries(source, effectiveCategory, needle, categoryOf) {
    const query = String(needle || "").toLocaleLowerCase();
    const next = [];
    for (let i = 0; i < source.length; i++) {
        const item = source[i];
        if (effectiveCategory === "pinned") {
            if (!item.isPin && !item.pinned)
                continue;
        } else if (effectiveCategory !== "all") {
            if (categoryOf(item) !== effectiveCategory)
                continue;
        }
        if (query === "" || matchesSearch(item, query))
            next.push(item);
    }
    return next;
}

function cycleCategoryValue(items, activeCategory, delta) {
    if (!items || items.length <= 1)
        return activeCategory;
    let idx = items.findIndex(c => c.value === activeCategory);
    if (idx < 0)
        idx = 0;
    const nextIdx = (idx + delta + items.length) % items.length;
    return items[nextIdx].value;
}

function clampIndex(count, idx) {
    return count === 0 ? -1 : Math.max(0, Math.min(count - 1, idx));
}

function findRestoredIndex(entries, previousId) {
    return previousId !== "" ? entries.findIndex(e => String(e.id || "") === previousId) : -1;
}
