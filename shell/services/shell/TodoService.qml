pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services

Singleton {
    id: root

    readonly property string stateDir: Paths.stateHome
    readonly property string filePath: stateDir + "/todo.json"

    property bool storeReady: false
    property bool ready: false
    property bool loadCorrupt: false
    property string saveError: ""
    property var list: []

    function normalizeList(value) {
        if (!Array.isArray(value))
            return [];

        return value.filter(item => item && typeof item.content === "string").map(item => ({
                    "content": item.content,
                    "done": item.done === true
                }));
    }

    function save() {
        if (!root.storeReady || !root.ready || root.loadCorrupt)
            return;
        todoFile.setText(JSON.stringify(root.list, null, 2));
    }

    function addTask(description) {
        const content = String(description || "").trim();
        if (content.length === 0)
            return false;

        root.list = [...root.list,
            {
                "content": content,
                "done": false
            }
        ];
        root.save();
        return true;
    }

    function setDone(index, done) {
        if (index < 0 || index >= root.list.length)
            return;

        const updated = root.list.slice();
        updated[index] = {
            "content": updated[index].content,
            "done": done
        };
        root.list = updated;
        root.save();
    }

    function markDone(index) {
        root.setDone(index, true);
    }

    function markUnfinished(index) {
        root.setDone(index, false);
    }

    function deleteItem(index) {
        if (index < 0 || index >= root.list.length)
            return;

        const updated = root.list.slice();
        updated.splice(index, 1);
        root.list = updated;
        root.save();
    }

    Process {
        id: ensureStateDir

        command: ["mkdir", "-p", root.stateDir]
        running: true

        onExited: {
            root.storeReady = true;
            todoFile.reload();
        }
    }

    FileView {
        id: todoFile

        path: root.filePath
        blockWrites: true
        atomicWrites: true

        onLoaded: {
            try {
                const parsed = JSON.parse(todoFile.text().trim() || "[]");
                if (!Array.isArray(parsed))
                    throw new Error("todo.json is not an array");
                root.list = root.normalizeList(parsed);
                root.loadCorrupt = false;
            } catch (error) {
                console.warn("TodoService failed to load:", error);
                root.list = [];
                root.loadCorrupt = true;
            }

            root.ready = true;
        }

        onLoadFailed: error => {
            if (!root.storeReady)
                return;

            if (error !== FileViewError.FileNotFound) {
                console.warn("TodoService failed to open; leaving the existing file untouched:", error);
                root.loadCorrupt = true;
                root.ready = true;
                return;
            }

            root.loadCorrupt = false;
            root.list = [];
            root.ready = true;
            root.save();
        }

        onSaved: root.saveError = ""
        onSaveFailed: error => {
            root.saveError = FileViewError.toString(error);
            console.warn("TodoService failed to save:", root.saveError);
        }
    }

    Component.onDestruction: {
        if (ensureStateDir)
            ensureStateDir.running = false;
    }
}
