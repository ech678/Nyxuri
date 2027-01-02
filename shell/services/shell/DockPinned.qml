pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    property var pinned: []
    property bool ready: false

    readonly property var sectionPath: "dock"

    function defaultPinned() {
        return ["org.nyxuri.Settings"];
    }

    function entryToId(entry) {
        if (typeof entry === "string")
            return entry;
        if (!entry || typeof entry !== "object")
            return "";
        if (entry.kind === "separator")
            return "SEPARATOR";
        return String(entry.desktopId || entry.id || "");
    }

    function idToEntry(id) {
        if (id === "SEPARATOR")
            return {
                "kind": "separator"
            };
        return {
            "kind": "app",
            "desktopId": String(id)
        };
    }

    function normalizePinned(value) {
        const source = Array.isArray(value) ? value : [];
        const ids = [];
        for (let i = 0; i < source.length; i += 1) {
            const id = root.entryToId(source[i]);
            if (id.length > 0 && ids.indexOf(id) === -1)
                ids.push(id);
        }
        return ids;
    }

    function loadFromConfig() {
        const section = ConfigService.getSection(root.sectionPath, null);
        const value = section && typeof section === "object" ? section.pinned : null;
        if (!Array.isArray(value))
            root.pinned = root.defaultPinned();
        else
            root.pinned = root.normalizePinned(value);
        root.ready = true;
    }

    function setPinnedIds(ids) {
        const normalized = root.normalizePinned(ids);
        const section = ConfigService.getSection(root.sectionPath, null);
        const next = section && typeof section === "object" ? Object.assign({}, section) : ({
                "schemaVersion": 1
            });
        next.schemaVersion = 1;
        next.pinned = normalized.map(root.idToEntry);
        if (!next.options || typeof next.options !== "object")
            next.options = {};
        ConfigService.updateSection(root.sectionPath, next);
        root.pinned = normalized;
        root.ready = true;
    }

    function toggle(appId) {
        const id = String(appId || "");
        if (id.length === 0 || id === "SEPARATOR")
            return false;
        const ids = root.pinned.slice();
        const index = ids.indexOf(id);
        if (index !== -1)
            ids.splice(index, 1);
        else
            ids.push(id);
        root.setPinnedIds(ids);
        return index === -1;
    }

    function isPinned(appId) {
        return root.pinned.indexOf(String(appId || "")) !== -1;
    }

    Component.onCompleted: root.loadFromConfig()

    Connections {
        target: ConfigService
        ignoreUnknownSignals: true

        function onConfigLoaded() {
            root.loadFromConfig();
        }

        function onSectionChanged(path, data) {
            if (String(path) === root.sectionPath)
                root.loadFromConfig();
        }
    }
}
