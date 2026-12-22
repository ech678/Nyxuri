.pragma library

var root = null;
var ConfigService = null;

function bind(host, configService) {
    root = host;
    ConfigService = configService;
}

function mergeDirty(target, baseline, pending) {
    if (!pending || typeof pending !== "object")
        return target;
    const base = baseline && typeof baseline === "object" ? baseline : {};
    const source = target && typeof target === "object" ? target : {};
    const names = {};
    for (const name in source)
        names[name] = true;
    for (const name in pending)
        names[name] = true;
    const merged = {};
    for (const name in names) {
        const pendingValue = pending[name];
        const baseValue = base[name];
        const targetValue = source[name];
        if (pendingValue && typeof pendingValue === "object" && !Array.isArray(pendingValue) && baseValue && typeof baseValue === "object" && !Array.isArray(baseValue) && targetValue && typeof targetValue === "object" && !Array.isArray(targetValue)) {
            merged[name] = mergeDirty(targetValue, baseValue, pendingValue);
        } else if (pendingValue !== undefined && JSON.stringify(pendingValue) !== JSON.stringify(baseValue)) {
            merged[name] = pendingValue;
        } else if (targetValue !== undefined) {
            merged[name] = targetValue;
        }
    }
    return merged;
}

function save() {
    root._hasUnpersistedPreview = false;
    if (!root.storeReady || root.loading) {
        root.pendingTree = root.toJson();
        return;
    }

    root.pendingTree = null;
    ConfigService.updateSections(root.toJson());
}

function finishLoad() {
    const pending = root.pendingTree;
    const baseline = root.baselineTree;
    root.pendingTree = null;
    root.baselineTree = null;
    root.loading = true;
    if (pending)
        root.loadFromObject(mergeDirty(ConfigService.rawConfig, baseline, pending));
    else
        root.loadFromObject(ConfigService.rawConfig);
    root.loading = false;
    root.loaded = true;
    if (pending)
        root.save();
    root.settingsLoaded();
}
