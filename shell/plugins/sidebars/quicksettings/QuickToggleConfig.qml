pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services

Singleton {
    id: root

    readonly property string configDir: Paths.configHome
    readonly property string filePath: ConfigService.filePath

    readonly property bool storeReady: ConfigService.storeReady
    readonly property var availableTypes: ["network", "bluetooth", "caffeine", "mic", "audio", "theme", "dnd", "night"]
    property var toggles: defaultToggles()
    property bool _writing: false

    function defaultToggles() {
        return [
            {
                "type": "network",
                "size": 2
            },
            {
                "type": "bluetooth",
                "size": 2
            },
            {
                "type": "caffeine",
                "size": 1
            },
            {
                "type": "mic",
                "size": 1
            },
            {
                "type": "audio",
                "size": 2
            },
            {
                "type": "theme",
                "size": 2
            },
            {
                "type": "dnd",
                "size": 1
            },
            {
                "type": "night",
                "size": 2
            }
        ];
    }

    function normalizeToggles(rawToggles) {
        if (!Array.isArray(rawToggles))
            return root.defaultToggles();

        const validTypes = root.availableTypes;
        const seen = {};
        const normalized = [];
        for (const item of rawToggles) {
            const type = item && typeof item.type === "string" ? item.type : "";
            if (validTypes.indexOf(type) === -1 || seen[type])
                continue;

            seen[type] = true;
            normalized.push({
                "type": type,
                "size": Number(item.size) === 2 ? 2 : 1
            });
        }
        return normalized;
    }

    function indexOfType(type) {
        return root.toggles.findIndex(toggle => toggle.type === type);
    }

    function refreshBindings() {
        root.toggles = root.toggles.slice();
        root.save();
    }

    function toggleEnabled(type) {
        if (root.availableTypes.indexOf(type) === -1)
            return;
        const index = root.indexOfType(type);
        if (index === -1) {
            root.toggles.push({
                "type": type,
                "size": 1
            });
        } else {
            if (root.toggles.length <= 1)
                return;
            root.toggles.splice(index, 1);
        }
        root.refreshBindings();
    }

    function toggleSize(type) {
        const index = root.indexOfType(type);
        if (index === -1)
            return;

        const current = root.toggles[index];
        root.toggles[index] = {
            "type": current.type,
            "size": current.size === 2 ? 1 : 2
        };
        root.refreshBindings();
    }

    function move(type, offset) {
        const index = root.indexOfType(type);
        const target = index + offset;
        if (index === -1 || target < 0 || target >= root.toggles.length)
            return;

        const current = root.toggles[index];
        root.toggles[index] = root.toggles[target];
        root.toggles[target] = current;
        root.refreshBindings();
    }

    function resetDefaults() {
        root.toggles = root.defaultToggles();
        root.save();
    }

    function save() {
        if (!root.storeReady)
            return;
        if (root._writing)
            return;
        root._writing = true;
        try {
            ConfigService.updateSection("bar.quickToggles", root.toggles);
        } finally {
            root._writing = false;
        }
    }

    function loadFromConfigStore() {
        if (root._writing)
            return;
        const qtData = ConfigService.getSection("bar.quickToggles", null);
        root.toggles = qtData ? root.normalizeToggles(qtData) : root.defaultToggles();
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root.loadFromConfigStore();
        }
        function onSectionChanged(path, data) {
            if (path === "bar.quickToggles" || path === "bar")
                root.loadFromConfigStore();
        }
    }

    Component.onCompleted: {
        if (ConfigService.storeReady)
            root.loadFromConfigStore();
    }
}
