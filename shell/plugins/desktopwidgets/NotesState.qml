pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Plugin-local notes store for desktopwidgets NotesWidget.
// Persists in Paths.stateHome/desktop-notes.json (zero churn on global services).
Singleton {
    id: root

    readonly property string stateDir: Paths.stateHome
    readonly property string filePath: stateDir + "/desktop-notes.json"

    property bool storeReady: false
    property bool ready: false
    property bool loadCorrupt: false
    property string saveError: ""
    property var list: []

    function _normalize(raw) {
        if (!Array.isArray(raw))
            return [];
        return raw.filter(item => item && typeof item.content === "string").map((item, idx) => ({
            id: String(item.id || ("note-" + idx + "-" + Date.now())),
            content: item.content,
            updatedAt: Number(item.updatedAt) || Date.now()
        }));
    }

    function _save() {
        if (!root.storeReady || !root.ready || root.loadCorrupt)
            return;
        notesFile.setText(JSON.stringify(root.list, null, 2));
    }

    function addNote(content) {
        const text = String(content || "").trim();
        if (text.length === 0)
            return false;
        const entry = {
            id: "note-" + Date.now().toString(36) + "-" + Math.floor(Math.random() * 10000),
            content: text,
            updatedAt: Date.now()
        };
        root.list = [entry].concat(root.list);
        root._save();
        return true;
    }

    function updateNote(id, content) {
        const key = String(id || "");
        const text = String(content || "").trim();
        if (text.length === 0) {
            root.deleteNote(key);
            return true;
        }
        let found = false;
        root.list = root.list.map(function (item) {
            if (item.id !== key)
                return item;
            found = true;
            return {
                id: item.id,
                content: text,
                updatedAt: Date.now()
            };
        });
        if (found)
            root._save();
        return found;
    }

    function deleteNote(id) {
        const key = String(id || "");
        const next = root.list.filter(item => item.id !== key);
        if (next.length === root.list.length)
            return false;
        root.list = next;
        root._save();
        return true;
    }

    Process {
        id: ensureStateDir

        command: ["mkdir", "-p", root.stateDir]
        running: true

        onExited: {
            root.storeReady = true;
            notesFile.reload();
        }
    }

    FileView {
        id: notesFile

        path: root.filePath
        blockWrites: true
        atomicWrites: true
        printErrors: false

        onLoaded: {
            try {
                const parsed = JSON.parse(notesFile.text().trim() || "[]");
                if (!Array.isArray(parsed))
                    throw new Error("desktop-notes.json is not an array");
                root.list = root._normalize(parsed);
                root.loadCorrupt = false;
            } catch (error) {
                console.warn("[NotesState] failed to load:", error);
                root.list = [];
                root.loadCorrupt = true;
            }
            root.ready = true;
        }

        onLoadFailed: error => {
            if (!root.storeReady)
                return;
            if (error !== FileViewError.FileNotFound) {
                console.warn("[NotesState] failed to open; leaving existing file untouched:", error);
                root.loadCorrupt = true;
                root.ready = true;
                return;
            }
            root.loadCorrupt = false;
            root.list = [];
            root.ready = true;
        }

        onSaved: root.saveError = ""
        onSaveFailed: error => {
            root.saveError = FileViewError.toString(error);
            console.warn("[NotesState] failed to save:", root.saveError);
        }
    }

    Component.onDestruction: {
        if (ensureStateDir)
            ensureStateDir.running = false;
    }
}
