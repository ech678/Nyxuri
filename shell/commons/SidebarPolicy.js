.pragma library

var ROLES = {
    dashboard: {
        id: "dashboard",
        aliases: ["dashboard", "left", "weather"],
        component: "dashboard",
        closeCancelsDrag: true,
        targetViews: {
            tools: "tools",
            weather: "weather",
            drawer: "info"
        },
        views: [
            {
                id: "info",
                aliases: ["info", "notifications", "drawer", "settings"],
                label: "Notifications",
                icon: "notifications",
                subview: false,
                inhibitsPopup: true,
                configLabel: "Dashboard · Notifications",
                configAliases: [
                    {
                        id: "drawer",
                        label: "Dashboard · Drawer"
                    }
                ]
            },
            {
                id: "tools",
                aliases: ["tools", "calendar", "todo", "timer"],
                label: "Tools",
                icon: "widgets",
                subview: false,
                primaryOnly: true,
                configLabel: "Dashboard · Tools"
            },
            {
                id: "weather",
                aliases: ["weather"],
                label: "Weather",
                icon: "cloud",
                subview: false,
                primaryOnly: true,
                configLabel: "Dashboard · Weather"
            }
        ],
        defaultView: "info",
        positionKey: "dashboard",
        sideKey: "dashboardSide",
        defaultSide: "left"
    },
    quicksettings: {
        id: "quicksettings",
        aliases: ["quicksettings", "right", "controlcenter"],
        component: "quicksettings",
        closeCancelsDrag: false,
        targetViews: {},
        views: [
            {
                id: "settings",
                aliases: ["settings", "info"],
                label: "Quick Settings",
                icon: "tune",
                subview: false,
                configLabel: "Quick settings · Settings"
            },
            {
                id: "network",
                aliases: ["network"],
                label: "Network",
                icon: "wifi",
                subview: true,
                configLabel: "Quick settings · Network"
            },
            {
                id: "bluetooth",
                aliases: ["bluetooth"],
                label: "Bluetooth",
                icon: "bluetooth",
                subview: true,
                configLabel: "Quick settings · Bluetooth"
            },
            {
                id: "audio",
                aliases: ["audio"],
                label: "Audio",
                icon: "volume_up",
                subview: true,
                configLabel: "Quick settings · Audio"
            },
            {
                id: "microphone",
                aliases: ["microphone"],
                label: "Microphone",
                icon: "mic",
                subview: true,
                configLabel: "Quick settings · Microphone"
            },
            {
                id: "idle",
                aliases: ["idle"],
                label: "Idle management",
                icon: "schedule",
                subview: true,
                configLabel: "Quick settings · Idle"
            },
            {
                id: "night",
                aliases: ["night"],
                label: "Night Mode",
                icon: "nightlight",
                subview: true,
                configLabel: "Quick settings · Night light"
            }
        ],
        defaultView: "settings",
        positionKey: "quickSettings",
        sideKey: "quickSettingsSide",
        defaultSide: "right"
    }
};

var ROLE_ORDER = Object.keys(ROLES);

var EXTENSIONS = {};
var EXTENSION_ORDER = [];

function setExtensionRoles(rows) {
    var next = {};
    var order = [];
    var list = Array.isArray(rows) ? rows : [];
    for (var i = 0; i < list.length; i += 1) {
        var row = list[i];
        if (!row || typeof row !== "object")
            continue;
        var id = String(row.id || "").trim().toLowerCase();
        if (!id || ROLES[id] !== undefined || next[id] !== undefined)
            continue;
        var side = row.side === "left" ? "left" : (row.side === "right" ? "right" : "");
        if (!side)
            continue;
        var aliases = [id];
        var rawAliases = Array.isArray(row.aliases) ? row.aliases : [];
        for (var a = 0; a < rawAliases.length; a += 1) {
            var alias = String(rawAliases[a] || "").trim().toLowerCase();
            if (alias && aliases.indexOf(alias) === -1)
                aliases.push(alias);
        }
        next[id] = {
            id: id,
            aliases: aliases,
            component: "",
            extension: true,
            pluginId: String(row.pluginId || ""),
            label: String(row.label || id),
            icon: String(row.icon || "widgets"),
            width: Number(row.width) > 0 ? Number(row.width) : 420,
            targetViews: {},
            views: [],
            defaultView: "",
            positionKey: "panel:" + id,
            sideKey: "panel:" + id,
            defaultSide: side,
            closeCancelsDrag: false
        };
        order.push(id);
    }
    EXTENSIONS = next;
    EXTENSION_ORDER = order;
}

function extensionIds() {
    return EXTENSION_ORDER.slice();
}

function visibleExtensionRows(rows, isEnabledUnit, dependenciesReady) {
    var list = Array.isArray(rows) ? rows : [];
    var out = [];
    for (var i = 0; i < list.length; i += 1) {
        var row = list[i];
        if (!row || typeof row !== "object" || !row.id || !row.entryUrl)
            continue;
        if (typeof isEnabledUnit === "function" && !isEnabledUnit(row.unitId))
            continue;
        if (typeof dependenciesReady === "function" && !dependenciesReady(row.unitId))
            continue;
        out.push(row);
    }
    return out;
}

function normalizeSide(value, fallback) {
    return value === "left" || value === "right" ? value : fallback;
}

function roleSide(roleId, positions) {
    const entry = resolveRole(roleId);
    if (!entry)
        return "";
    const config = positionConfig(positions);
    const value = Object.prototype.hasOwnProperty.call(config, entry.positionKey)
        ? config[entry.positionKey]
        : config[entry.sideKey];
    return normalizeSide(value, entry.defaultSide);
}

function edgePeerPresented(roleId, presented, positions) {
    const entry = resolveRole(roleId);
    if (!entry)
        return false;
    const side = roleSide(entry.id, positions);
    const source = presented && typeof presented === "object" ? presented : {};
    const ids = roleIds();
    for (let i = 0; i < ids.length; ++i) {
        const id = ids[i];
        if (id !== entry.id && openFlag(source[id]) && roleSide(id, positions) === side)
            return true;
    }
    return false;
}

function roleIds() {
    return ROLE_ORDER.concat(EXTENSION_ORDER);
}

function defaultRole() {
    return ROLE_ORDER[0];
}

function roles() {
    return roleIds().map(function (id) {
        return ROLES[id] !== undefined ? ROLES[id] : EXTENSIONS[id];
    });
}

function role(id) {
    const key = String(id || "").trim().toLowerCase();
    if (ROLE_ORDER.indexOf(key) >= 0)
        return ROLES[key];
    if (EXTENSION_ORDER.indexOf(key) >= 0)
        return EXTENSIONS[key];
    for (let i = 0; i < EXTENSION_ORDER.length; ++i) {
        const entry = EXTENSIONS[EXTENSION_ORDER[i]];
        if (entry.aliases.indexOf(key) >= 0)
            return entry;
    }
    return null;
}

function resolveRole(value) {
    return role(value) || role(normalizeTarget(value));
}

function targetView(target) {
    const key = String(target || "").trim().toLowerCase();
    if (key === "")
        return "";
    const ids = roleIds();
    for (let i = 0; i < ids.length; ++i) {
        const entry = ROLES[ids[i]] !== undefined ? ROLES[ids[i]] : EXTENSIONS[ids[i]];
        if (entry.targetViews && Object.prototype.hasOwnProperty.call(entry.targetViews, key))
            return String(entry.targetViews[key] || "");
    }
    return "";
}

function normalizeTarget(value) {
    const target = String(value || "").trim().toLowerCase();
    if (target === "")
        return "";
    const ids = roleIds();
    for (let i = 0; i < ids.length; ++i) {
        const entry = ROLES[ids[i]] !== undefined ? ROLES[ids[i]] : EXTENSIONS[ids[i]];
        if (entry.aliases.indexOf(target) >= 0)
            return entry.id;
        if (entry.targetViews && Object.prototype.hasOwnProperty.call(entry.targetViews, target))
            return entry.id;
    }
    return "";
}

function views(roleId) {
    const entry = resolveRole(roleId);
    return entry ? entry.views.slice() : [];
}

function viewIds(roleId) {
    return views(roleId).map(function (entry) {
        return entry.id;
    });
}

function view(roleId, viewId) {
    const entries = views(roleId);
    const requested = String(viewId || "").trim().toLowerCase();
    for (let i = 0; i < entries.length; ++i) {
        if (entries[i].id === requested || (entries[i].aliases || []).indexOf(requested) >= 0)
            return entries[i];
    }
    return null;
}

function viewFlag(roleId, viewId, flag) {
    const entry = resolveRole(roleId);
    if (!entry)
        return false;
    const viewEntry = view(entry.id, viewId);
    return !!viewEntry && viewEntry[flag] === true;
}

function viewInhibitsPopup(roleId, viewId) {
    return viewFlag(roleId, viewId, "inhibitsPopup");
}

function viewPrimaryOnly(roleId, viewId) {
    return viewFlag(roleId, viewId, "primaryOnly");
}

function popupInhibited(states, views) {
    const source = states && typeof states === "object" ? states : {};
    const viewSource = views && typeof views === "object" ? views : {};
    const ids = roleIds();
    for (let i = 0; i < ids.length; ++i) {
        const entry = ROLES[ids[i]] !== undefined ? ROLES[ids[i]] : EXTENSIONS[ids[i]];
        const raw = source[entry.id];
        if (!openFlag(raw))
            continue;
        let current = viewSource[entry.id];
        if ((current === undefined || current === null || current === "") && raw && typeof raw === "object")
            current = raw.view;
        if (viewInhibitsPopup(entry.id, current))
            return true;
    }
    return false;
}

function configViews(roleId) {
    const entry = resolveRole(roleId);
    if (!entry)
        return [];
    const out = [];
    entry.views.forEach(function (viewEntry) {
        if (viewEntry.config === false)
            return;
        out.push({
            id: viewEntry.id,
            view: viewEntry.id,
            label: viewEntry.configLabel || viewEntry.label
        });
        (viewEntry.configAliases || []).forEach(function (alias) {
            out.push({
                id: alias.id,
                view: viewEntry.id,
                label: alias.label || alias.id
            });
        });
    });
    return out;
}

function configViewIds(roleId) {
    return configViews(roleId).map(function (entry) {
        return entry.id;
    });
}

function configTargetEntries() {
    const out = [];
    roles().forEach(function (entry) {
        configViews(entry.id).forEach(function (viewEntry) {
            out.push({
                id: entry.id + ":" + viewEntry.id,
                role: entry.id,
                view: viewEntry.view || viewEntry.id,
                label: viewEntry.label
            });
        });
    });
    return out;
}

function configTargets() {
    return configTargetEntries().map(function (entry) {
        return entry.id;
    });
}

function subviewIds(roleId) {
    return views(roleId).filter(function (entry) {
        return entry.subview === true;
    }).map(function (entry) {
        return entry.id;
    });
}

function defaultView(roleId) {
    const entry = resolveRole(roleId);
    return entry ? entry.defaultView : "";
}

function normalizeView(roleId, viewId) {
    const entry = resolveRole(roleId);
    if (!entry)
        return "";
    const requested = String(viewId || "").trim().toLowerCase();
    if (requested === "")
        return "";
    for (let i = 0; i < entry.views.length; ++i) {
        const candidate = entry.views[i];
        if (candidate.id === requested || (candidate.aliases || []).indexOf(requested) >= 0)
            return candidate.id;
    }
    const configured = configViews(entry.id);
    for (let j = 0; j < configured.length; ++j) {
        if (configured[j].id === requested)
            return configured[j].view || configured[j].id;
    }
    return "";
}

function initialState() {
    const out = {};
    roles().forEach(function (entry) {
        out[entry.id] = {
            open: false,
            view: entry.defaultView,
            screenName: ""
        };
    });
    return out;
}

function positionConfig(config) {
    const raw = config && typeof config === "object" ? config : {};
    if (raw.sidebar && typeof raw.sidebar === "object" && !Array.isArray(raw.sidebar))
        return raw.sidebar;
    if (raw.sidebarPositions && typeof raw.sidebarPositions === "object" && !Array.isArray(raw.sidebarPositions))
        return raw.sidebarPositions;
    return raw;
}

function restoredPositions(config) {
    const sidebar = positionConfig(config);
    const out = {};
    roles().forEach(function (entry) {
        const value = Object.prototype.hasOwnProperty.call(sidebar, entry.sideKey)
            ? sidebar[entry.sideKey]
            : sidebar[entry.positionKey];
        out[entry.positionKey] = normalizeSide(value, entry.defaultSide);
    });
    return out;
}

function resolveOpenState(dashboard, quickSettings, preferred, dashboardSide, quickSettingsSide) {
    if (dashboard !== null && typeof dashboard === "object" && !Array.isArray(dashboard))
        return resolveSidebarStates(dashboard, quickSettings, preferred);
    if (dashboard && quickSettings && dashboardSide === quickSettingsSide) {
        dashboard = preferred !== "quicksettings";
        quickSettings = !dashboard;
    }
    return { dashboard: dashboard, quickSettings: quickSettings };
}

function openFlag(value) {
    if (value === true)
        return true;
    return value !== null && typeof value === "object" && value.open === true;
}

function resolveSidebarStates(states, preferred, positions) {
    const out = {};
    const sides = {};
    const preferredId = normalizeTarget(preferred) || String(preferred || "");
    const source = states && typeof states === "object" ? states : {};
    const config = positionConfig(positions);
    roles().forEach(function (entry) {
        out[entry.id] = openFlag(source[entry.id]);
        const sideValue = Object.prototype.hasOwnProperty.call(config, entry.positionKey)
            ? config[entry.positionKey]
            : config[entry.sideKey];
        sides[entry.id] = normalizeSide(sideValue, entry.defaultSide);
    });
    const groups = {};
    roles().forEach(function (entry) {
        if (!out[entry.id])
            return;
        const side = sides[entry.id];
        if (!groups[side])
            groups[side] = [];
        groups[side].push(entry.id);
    });
    Object.keys(groups).forEach(function (side) {
        const group = groups[side];
        if (group.length < 2)
            return;
        const keeper = group.indexOf(preferredId) >= 0 ? preferredId : group[0];
        group.forEach(function (id) {
            if (id !== keeper)
                out[id] = false;
        });
    });
    return out;
}

function edgeOpen(side, dashboard, quickSettings, dashboardSide, quickSettingsSide) {
    if (dashboard !== null && typeof dashboard === "object" && !Array.isArray(dashboard)) {
        const states = dashboard;
        const config = positionConfig(quickSettings);
        const ids = roleIds();
        for (let i = 0; i < ids.length; ++i) {
            const entry = ROLES[ids[i]] !== undefined ? ROLES[ids[i]] : EXTENSIONS[ids[i]];
            if (!openFlag(states[entry.id]))
                continue;
            const sideValue = Object.prototype.hasOwnProperty.call(config, entry.positionKey)
                ? config[entry.positionKey]
                : config[entry.sideKey];
            if (normalizeSide(sideValue, entry.defaultSide) === side)
                return true;
        }
        return false;
    }
    return (dashboard && dashboardSide === side) || (quickSettings && quickSettingsSide === side);
}

function positionsShareEdge(positions) {
    const config = positionConfig(positions);
    const seen = {};
    for (let i = 0; i < ROLE_ORDER.length; ++i) {
        const entry = ROLES[ROLE_ORDER[i]];
        const sideValue = Object.prototype.hasOwnProperty.call(config, entry.positionKey)
            ? config[entry.positionKey]
            : config[entry.sideKey];
        const side = normalizeSide(sideValue, entry.defaultSide);
        if (seen[side])
            return true;
        seen[side] = true;
    }
    return false;
}

function targetOpen(target, dashboard, quicksettings, view, quickSettingsView) {
    if (dashboard !== null && typeof dashboard === "object" && !Array.isArray(dashboard))
        return targetOpenState(target, dashboard, quicksettings);
    const entry = resolveRole(target);
    if (!entry)
        return null;
    const open = entry.id === "dashboard" ? dashboard : quicksettings;
    if (!open)
        return false;
    const implied = targetView(target);
    if (implied === "")
        return true;
    const current = entry.id === "dashboard" ? view : quickSettingsView;
    return normalizeView(entry.id, current) === implied || String(current || "").trim().toLowerCase() === implied;
}

function targetOpenState(target, openStates, viewByRole) {
    const entry = resolveRole(target);
    if (!entry)
        return null;
    const open = openStates && typeof openStates === "object" ? openFlag(openStates[entry.id]) : false;
    if (!open)
        return false;
    const implied = targetView(target);
    if (implied === "")
        return true;
    const current = viewByRole && typeof viewByRole === "object" ? viewByRole[entry.id] : "";
    return normalizeView(entry.id, current) === implied || String(current || "").trim().toLowerCase() === implied;
}

function openOnScreen(target, view) {
    const entry = resolveRole(target);
    if (!entry)
        return null;
    if (entry.extension === true)
        return { role: entry.id, view: "" };
    const normalized = normalizeView(entry.id, view);
    if (normalized === "")
        return null;
    return { role: entry.id, view: normalized };
}

function openRequest(target, view) {
    const entry = resolveRole(target);
    if (!entry)
        return null;
    if (entry.extension === true)
        return { role: entry.id, view: "" };
    const implied = targetView(target);
    let normalized = implied !== "" ? implied : normalizeView(entry.id, view);
    if (normalized === "" && String(view || "").trim() === "")
        normalized = entry.defaultView;
    if (normalized === "")
        return null;
    return { role: entry.id, view: normalized };
}
