pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons.i18n
import qs.ui
import qs.services

Singleton {
    id: root

    readonly property var verticalModes: ["stack", "rotate", "iconPopup"]
    readonly property int revision: PluginRegistry.registryRevision + StateProjection.revision
    readonly property var pluginRows: PluginRegistry.barWidgets || []
    property var loadFailures: ({})
    readonly property var all: {
        const rows = root.pluginRows;
        const extra = [];
        for (let i = 0; i < rows.length; i++) {
            const row = rows[i];
            extra.push({
                id: row.id,
                label: row.label || row.id,
                icon: row.icon || "widgets",
                orientations: Array.isArray(row.orientations) ? row.orientations : ["horizontal"],
                verticalMode: row.verticalMode || "",
                defaults: row.defaults || {},
                materialPill: row.materialPill !== false,
                palette: row.palette || "default",
                plugin: true,
                unitId: row.unitId,
                entryUrl: row.entryUrl || "",
                optionsUrl: row.optionsUrl || ""
            });
        }
        return builtin.all.concat(extra);
    }

    readonly property var _builtinIds: {
        const ids = {};
        for (let i = 0; i < builtin.all.length; i++)
            ids[builtin.all[i].id] = true;
        ids["capsuleGroup"] = true;
        return ids;
    }

    function _pluginRow(id) {
        const key = String(id || "");
        const rows = root.pluginRows;
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].id === key)
                return rows[i];
        }
        return null;
    }

    function isPluginWidget(id) {
        return root._pluginRow(id) !== null;
    }

    function isNamespaceId(id) {
        return /^[A-Za-z0-9][A-Za-z0-9.:-]*\.[A-Za-z0-9.:-]*$/.test(String(id || ""));
    }

    function knownOrReserved(id) {
        const key = String(id || "");
        return root._builtinIds[key] === true || root.isPluginWidget(key) || root.isNamespaceId(key);
    }

    function isAvailable(id) {
        const key = String(id || "");
        const row = root._pluginRow(key);
        if (row)
            return StateProjection.isEnabledUnit(row.unitId) && PluginRegistry.dependenciesReady(row.unitId);
        return root._builtinIds[key] === true;
    }

    function availableAll() {
        return root.all.filter(entry => root.isAvailable(entry.id));
    }

    function byId(id) {
        const key = String(id || "");
        for (let i = 0; i < root.all.length; i++) {
            if (root.all[i].id === key)
                return root.all[i];
        }
        return {id: key, label: key, icon: "widgets", orientations: ["horizontal"]};
    }

    function displayName(entry) {
        if (!entry || !entry.label)
            return "";
        return I18n.tr(entry.label);
    }

    function sourceUrl(id) {
        const row = root._pluginRow(id);
        if (!row)
            return "";
        const rev = String(row.sourceRevision || "");
        return (row.entryUrl || "") + (rev ? "?v=" + encodeURIComponent(rev) : "");
    }

    function optionsUrl(id) {
        const row = root._pluginRow(id);
        return row ? (row.optionsUrl || "") : "";
    }

    function optionsFile(id) {
        return builtin.optionsFile(id);
    }

    function hasOptions(id) {
        return builtin.hasOptions(id) || root.optionsUrl(id) !== "";
    }

    function supportsVertical(id) {
        const entry = root.byId(id);
        return Array.isArray(entry.orientations) && entry.orientations.indexOf("vertical") !== -1;
    }

    function verticalMode(id) {
        return root.byId(id).verticalMode ?? "";
    }

    function options() {
        return root.availableAll().map(entry => ({
            value: entry.id,
            label: root.displayName(entry),
            icon: entry.icon
        }));
    }

    function defaultValue(widgetId, key) {
        const row = root._pluginRow(widgetId);
        if (!row || !row.defaults || row.defaults[key] === undefined)
            return undefined;
        return row.defaults[key];
    }

    function materialPill(widgetId) {
        const row = root._pluginRow(widgetId);
        return row ? row.materialPill !== false : undefined;
    }

    function palette(widgetId) {
        const row = root._pluginRow(widgetId);
        return row ? String(row.palette || "default") : undefined;
    }

    function option(widgetId, entry, key) {
        if (entry && entry.overrides && entry.overrides[key] !== undefined)
            return entry.overrides[key];
        const declared = root.defaultValue(widgetId, key);
        return declared !== undefined ? declared : undefined;
    }

    function reportLoadFailure(widgetId, message) {
        const id = String(widgetId || "");
        if (id === "")
            return;
        const detail = String(message || "");
        if (root.loadFailures[id] === detail)
            return;
        const next = Object.assign({}, root.loadFailures);
        next[id] = detail;
        root.loadFailures = next;
    }

    function clearLoadFailure(widgetId) {
        const id = String(widgetId || "");
        if (!Object.prototype.hasOwnProperty.call(root.loadFailures, id))
            return;
        const next = Object.assign({}, root.loadFailures);
        delete next[id];
        root.loadFailures = next;
    }

    function loadFailureRows() {
        return Object.keys(root.loadFailures).sort().map(id => ({
            "id": id,
            "message": String(root.loadFailures[id] || "")
        }));
    }

    BarWidgetCatalog {
        id: builtin
    }
}
