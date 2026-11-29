pragma Singleton

import QtQuick
import Quickshell
import "config/ConfigLayerEngine.js" as LayerEngine

// PluginSettings — host-owned value store for schema-declared settings
// controls (S0-3b), backed by the unified TOML layered ConfigService under
// [plugins."<pluginId>"].
Singleton {
    id: root

    signal valueChanged(string key)

    property var values: ({})
    readonly property bool storeReady: ConfigService.storeReady
    readonly property bool degraded: ConfigService.degraded
    readonly property string saveError: ConfigService.lastError
    readonly property string filePath: ConfigService.filePath

    function fullKey(pluginId, key) {
        return pluginId + "." + key;
    }

    function value(pluginId, key, fallback) {
        const id = root.fullKey(pluginId, key);
        const stored = root.values[id];
        if (stored === undefined || stored === null)
            return fallback;
        return stored;
    }

    function _syncToConfigService(pluginId, key, val) {
        const pluginsSection = LayerEngine.cloneValue(ConfigService.getSection("plugins", {}) || {});
        if (!LayerEngine.isPlainObject(pluginsSection[pluginId]))
            pluginsSection[pluginId] = {};
        pluginsSection[pluginId][key] = val;
        ConfigService.updateSection("plugins", pluginsSection);
    }

    function setValue(pluginId, key, val) {
        const id = root.fullKey(pluginId, key);
        if (root.values[id] === val)
            return;
        const next = Object.assign({}, root.values);
        next[id] = val;
        root.values = next;
        root.valueChanged(id);
        if (ConfigService.storeReady)
            root._syncToConfigService(pluginId, key, val);
    }

    function resetPlugin(pluginId) {
        if (!pluginId)
            return;
        const prefix = pluginId + ".";
        let changed = false;
        const next = Object.assign({}, root.values);
        for (const k in next) {
            if (k.indexOf(prefix) === 0) {
                delete next[k];
                changed = true;
                root.valueChanged(k);
            }
        }
        if (changed)
            root.values = next;

        const pluginsSection = LayerEngine.cloneValue(ConfigService.getSection("plugins", {}) || {});
        if (pluginsSection[pluginId] !== undefined) {
            delete pluginsSection[pluginId];
            ConfigService.updateSection("plugins", pluginsSection);
        }
    }

    function _loadFromConfigService() {
        const plugins = ConfigService.getSection("plugins", null);
        const flat = {};
        if (LayerEngine.isPlainObject(plugins)) {
            const pluginIds = Object.keys(plugins);
            for (let i = 0; i < pluginIds.length; ++i) {
                const pid = pluginIds[i];
                const table = plugins[pid];
                if (!LayerEngine.isPlainObject(table))
                    continue;
                const keys = Object.keys(table);
                for (let j = 0; j < keys.length; ++j)
                    flat[pid + "." + keys[j]] = table[keys[j]];
            }
        }
        root.values = flat;
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root._loadFromConfigService();
        }
        function onSectionChanged(path, data) {
            if (path === "plugins")
                root._loadFromConfigService();
        }
    }

    Component.onCompleted: {
        if (ConfigService.storeReady)
            root._loadFromConfigService();
    }
}
