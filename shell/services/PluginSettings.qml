pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import "config/ConfigLayerEngine.js" as LayerEngine
import "config/PluginSettingsDefaults.js" as SettingsDefaults
import "config/PluginSettingsStore.js" as SettingsStore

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
        return SettingsStore.fullKey(pluginId, key);
    }

    function value(pluginId, key, fallback) {
        if (!SettingsStore.isPluginId(pluginId) || !SettingsStore.isLeafKey(key)) {
            console.warn("[PluginSettings] invalid plugin or key:", pluginId, key);
            return fallback;
        }
        const stored = SettingsStore.read(root.values, pluginId, key);
        if (stored.found)
            return stored.value;
        const declared = root.defaultValue(pluginId, key);
        return declared !== undefined ? declared : fallback;
    }

    function defaultValue(pluginId, key) {
        return SettingsDefaults.defaultFor(PluginRegistry.settingsRoutes, pluginId, key);
    }

    function _syncToConfigService(pluginId, key, val) {
        const pluginsSection = LayerEngine.cloneValue(ConfigService.getSection("plugins", {}) || {});
        if (!LayerEngine.isPlainObject(pluginsSection[pluginId]))
            pluginsSection[pluginId] = {};
        pluginsSection[pluginId][key] = val;
        ConfigService.updateSection("plugins", pluginsSection);
    }

    function setValue(pluginId, key, val) {
        if (!SettingsStore.isPluginId(pluginId) || !SettingsStore.isLeafKey(key)) {
            console.warn("[PluginSettings] refused invalid plugin or key:", pluginId, key);
            return false;
        }
        if (!SettingsStore.ownsKey(PluginRegistry.settingsRoutes, pluginId, key)) {
            console.warn("[PluginSettings] refused undeclared key '" + key + "' for plugin '" + pluginId + "'");
            return false;
        }
        const current = SettingsStore.read(root.values, pluginId, key);
        if (current.found && current.value === val)
            return true;
        const next = SettingsStore.write(root.values, pluginId, key, val);
        if (next === null)
            return false;
        root.values = next;
        root.valueChanged(root.fullKey(pluginId, key));
        if (ConfigService.storeReady)
            root._syncToConfigService(pluginId, key, val);
        return true;
    }

    function resetPlugin(pluginId) {
        if (!pluginId)
            return;
        if (!SettingsStore.isPluginId(pluginId)) {
            console.warn("[PluginSettings] refused reset for invalid plugin id:", pluginId);
            return;
        }
        const result = SettingsStore.reset(root.values, pluginId);
        if (result === null)
            return;
        if (result.removedKeys.length > 0)
            root.values = result.values;
        for (let i = 0; i < result.removedKeys.length; i += 1)
            root.valueChanged(root.fullKey(pluginId, result.removedKeys[i]));

        const pluginsSection = LayerEngine.cloneValue(ConfigService.getSection("plugins", {}) || {});
        if (Object.prototype.hasOwnProperty.call(pluginsSection, pluginId)) {
            delete pluginsSection[pluginId];
            ConfigService.updateSection("plugins", pluginsSection);
        }
    }

    function _loadFromConfigService() {
        const plugins = ConfigService.getSection("plugins", null);
        root.values = SettingsStore.fromConfigSection(plugins);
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
