pragma Singleton
pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.commons
import "../commons/Toml.js" as Toml
import "../commons/i18n/Languages.js" as Languages
import "config/ConfigLayerEngine.js" as LayerEngine
import "config/ConfigSchema.js" as ConfigSchema
import "config/SchemaDefs.js" as SchemaDefs

// Layered TOML configuration service:
//   Layer 2: User declarative config (~/.config/nyxuri/config.toml + conf.d/*.toml) — NEVER rewritten by Shell
//   Layer 3: GUI diff-only overrides (~/.local/state/nyxuri/overrides.toml) — minimal diff against Layer 1+2
Singleton {
    id: root

    readonly property int schemaVersion: 8
    readonly property string userConfigPath: Paths.configHome + "/config.toml"
    readonly property string dropInDir: Paths.configHome + "/conf.d"
    readonly property string overridesPath: Paths.stateHome + "/overrides.toml"
    readonly property string filePath: root.overridesPath
    readonly property string configDir: Paths.configHome

    property var rawConfig: ({})
    property var userLayer: ({})
    property var userBase: ({})
    property var overridesData: ({})
    property var origins: ({})
    property var diagnostics: []
    property int overrideCount: 0
    property bool userConfigExists: false
    property bool overridesExists: false

    property bool storeReady: true
    property bool savePending: false
    property bool loading: false
    property bool degraded: _userParseError !== "" || _overridesParseError !== ""
    property string lastError: _overridesParseError || _userParseError
    property string _userParseError: ""
    property string _overridesParseError: ""

    property bool _userLoaded: false
    property bool _overridesLoaded: false
    property bool _writeInFlight: false
    property string _lastWrittenText: ""
    property var _userParsed: ({})
    property var _userFileLayers: []
    property var _cachedDefaults: null
    property var _cachedUserBaseOrigins: ({})
    property var _dropInParsedByUrl: ({})
    property var _dropInErrors: ({})
    property var _overridesParsed: ({})
    property bool promotePending: false
    property bool writeFailed: false
    property string writeError: ""

    signal configLoaded
    signal sectionChanged(string path, var data)
    signal saved
    signal saveFailed(string message)

    function _standardDir(location, fallbackName) {
        let p = String(StandardPaths.writableLocation(location) || "").trim();
        if (p.startsWith("file://")) {
            try {
                p = decodeURIComponent(p.substring(7));
            } catch (e) {
                p = p.substring(7);
            }
        }
        if (p !== "/" && p.endsWith("/"))
            p = p.replace(/\/+$/, "");
        if (p.startsWith("/"))
            return p;
        return Paths.homeDir + "/" + fallbackName;
    }

    function schemaContext() {
        const pics = root._standardDir(StandardPaths.PicturesLocation, "Pictures");
        const movies = root._standardDir(StandardPaths.MoviesLocation, "Videos");
        const music = root._standardDir(StandardPaths.MusicLocation, "Music");
        const langEnv = (Quickshell.env("LANG") || Quickshell.env("LC_ALL") || "en").toLowerCase();
        return {
            defaultWallpaperFolder: pics.startsWith("/") ? pics + "/Wallpapers" : Paths.dataHome + "/wallpapers",
            currentWallpaper: Paths.currentWallpaper,
            systemLanguage: Languages.normalizeLanguage(langEnv),
            defaultRecordingVideoDirectory: movies + "/Recordings",
            defaultRecordingGifDirectory: pics + "/GIFs",
            defaultRecordingMicrophoneDirectory: music + "/Recordings/Microphone",
            defaultRecordingSystemAudioDirectory: music + "/Recordings/System"
        };
    }

    function _stripRuntimeKeys(obj) {
        if (!LayerEngine.isPlainObject(obj))
            return {};
        const copy = LayerEngine.cloneValue(obj);
        if (LayerEngine.isPlainObject(copy.idle)) {
            delete copy.idle.inhibited;
            if (Object.keys(copy.idle).length === 0)
                delete copy.idle;
        }
        if (LayerEngine.isPlainObject(copy.wallpaper)) {
            delete copy.wallpaper.recentColors;
            if (Object.keys(copy.wallpaper).length === 0)
                delete copy.wallpaper;
        }
        if (LayerEngine.isPlainObject(copy.preferences)) {
            delete copy.preferences.dndEnabled;
            delete copy.preferences.drawerGridLayout;
            delete copy.preferences.systemCards;
            delete copy.preferences.controlPlaneResourceSampling;
            if (Object.keys(copy.preferences).length === 0)
                delete copy.preferences;
        }
        return copy;
    }

    function _countLeafOverrides(obj) {
        if (!LayerEngine.isPlainObject(obj))
            return obj === undefined || obj === null ? 0 : 1;
        let count = 0;
        const keys = Object.keys(obj);
        for (let i = 0; i < keys.length; ++i)
            count += root._countLeafOverrides(obj[keys[i]]);
        return count;
    }

    function _orderedDropInFiles() {
        const files = [];
        for (let i = 0; i < dropInModel.count; ++i) {
            const name = dropInModel.get(i, "fileName");
            const url = String(dropInModel.get(i, "fileUrl") || "");
            const parsed = root._dropInParsedByUrl[url];
            if (parsed && LayerEngine.isPlainObject(parsed))
                files.push({
                    label: "conf.d/" + name,
                    data: root._stripRuntimeKeys(parsed)
                });
        }
        return files;
    }

    function _rebuildEffective() {
        if (!root._userLoaded || !root._overridesLoaded)
            return;

        const prevEffective = root.rawConfig;
        root.loading = true;
        const diags = [];
        const ctx = root.schemaContext();
        const defaultsTree = ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, ctx);
        root._cachedDefaults = defaultsTree;

        const userFiles = [];
        const cleanUser = root._stripRuntimeKeys(root._userParsed);
        if (Object.keys(cleanUser).length > 0)
            userFiles.push({
                label: "config.toml",
                data: cleanUser
            });

        const dropIns = root._orderedDropInFiles();
        for (let i = 0; i < dropIns.length; ++i)
            userFiles.push({
                label: dropIns[i].label,
                data: dropIns[i].data
            });
        const dropInErrors = root._dropInErrors || {};
        for (const url in dropInErrors) {
            const failure = dropInErrors[url];
            if (failure)
                diags.push({
                    source: failure.label,
                    path: "",
                    message: failure.message
                });
        }

        const overridesClean = root._stripRuntimeKeys(root._overridesParsed);

        const layered = LayerEngine.buildLayeredConfig(defaultsTree, userFiles, overridesClean);
        root._userFileLayers = userFiles;
        const baseLayered = LayerEngine.buildLayeredConfig(defaultsTree, userFiles, {});
        root._cachedUserBaseOrigins = baseLayered.origins || {};
        const normalizedEffective = ConfigSchema.normalizeTree(layered.effective, SchemaDefs.SCHEMA, ctx, diags);
        const prunedOverrides = LayerEngine.diffAgainstBase(normalizedEffective, layered.userBase) || {};

        root.userLayer = layered.userLayer;
        root.userBase = layered.userBase;
        root.overridesData = prunedOverrides;
        root.rawConfig = normalizedEffective;
        root.origins = layered.origins;
        root.diagnostics = diags;
        root.overrideCount = root._countLeafOverrides(prunedOverrides);
        root.loading = false;

        const changedSections = LayerEngine.changedTopSections(prevEffective, normalizedEffective);
        root.configLoaded();
        for (let i = 0; i < changedSections.length; ++i) {
            const sec = changedSections[i];
            root.sectionChanged(sec, normalizedEffective[sec]);
        }

        if (root.savePending)
            root.saveNow();
    }

    function getSection(path, fallback) {
        return LayerEngine.getAtPath(root.rawConfig, path, fallback);
    }

    // Diff baseline for sparse GUI writers: the declarative layer's
    // effective value (factory defaults ⊕ config.toml ⊕ conf.d) — what the
    // tree would hold with overrides.toml absent. A GUI value equal to this
    // is not a deviation, so it never re-persists into overrides.toml after
    // a promote.
    function declarativeSection(path, fallback) {
        return LayerEngine.getAtPath(root.userBase, path, fallback);
    }

    function originOf(path) {
        if (!path || !root.origins)
            return {
                layer: "default",
                source: "builtin"
            };
        return root.origins[String(path)] || {
            layer: "default",
            source: "builtin"
        };
    }

    function isOverridden(path) {
        return root.originOf(path).layer === "override";
    }

    function _markOverrideOrigins(origins, obj, prefix) {
        if (!LayerEngine.isPlainObject(obj)) {
            if (prefix)
                origins[prefix] = { layer: "override", source: "overrides.toml" };
            return;
        }
        const keys = Object.keys(obj);
        if (keys.length === 0 && prefix) {
            origins[prefix] = { layer: "override", source: "overrides.toml" };
            return;
        }
        for (let i = 0; i < keys.length; ++i) {
            const k = keys[i];
            const path = prefix ? (prefix + "." + k) : k;
            root._markOverrideOrigins(origins, obj[k], path);
        }
    }

    function _commitEffectiveCandidate(candidate, emitSections, prebuiltDefaults) {
        const diff = LayerEngine.diffAgainstBase(candidate, root.userBase) || {};
        const nextEffective = LayerEngine.deepMerge(root.userBase, diff);
        const prevEffective = root.rawConfig;

        root.overridesData = diff;
        root.rawConfig = nextEffective;
        root.overrideCount = root._countLeafOverrides(diff);

        // Fast incremental origin refresh: clone cached user-base origins and
        // overlay only override leaf paths instead of rebuilding defaults + layers.
        if (root._cachedUserBaseOrigins && Object.keys(root._cachedUserBaseOrigins).length > 0) {
            const nextOrigins = Object.assign({}, root._cachedUserBaseOrigins);
            root._markOverrideOrigins(nextOrigins, diff, "");
            root.origins = nextOrigins;
        } else {
            const defaultsTree = prebuiltDefaults || root._cachedDefaults || ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, root.schemaContext());
            root._cachedDefaults = defaultsTree;
            const layers = Array.isArray(root._userFileLayers) && root._userFileLayers.length > 0 ? root._userFileLayers : [{
                label: "config.toml",
                data: root.userLayer
            }];
            const reLayered = LayerEngine.buildLayeredConfig(defaultsTree, layers, diff);
            root.origins = reLayered.origins;
        }

        const changed = emitSections || LayerEngine.changedTopSections(prevEffective, nextEffective);
        for (let i = 0; i < changed.length; ++i) {
            const sec = changed[i];
            root.sectionChanged(sec, LayerEngine.getAtPath(nextEffective, sec, undefined));
        }
        root.requestSave();
    }

    function updateSection(path, data) {
        if (!path)
            return;
        const candidate = LayerEngine.setAtPath(root.rawConfig, path, data);
        root._commitEffectiveCandidate(candidate, [path]);
    }

    function updateSections(sections) {
        if (!LayerEngine.isPlainObject(sections))
            return;
        const ctx = root.schemaContext();
        const defaultsTree = root._cachedDefaults || ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, ctx);
        root._cachedDefaults = defaultsTree;
        const candidate = LayerEngine.cloneValue(root.rawConfig);
        const keys = Object.keys(sections);
        for (let i = 0; i < keys.length; ++i) {
            const k = keys[i];
            if (k === "configVersion")
                continue;
            const val = sections[k];
            const emptied = LayerEngine.isPlainObject(val) && Object.keys(val).length === 0;
            if (emptied) {
                if (defaultsTree[k] !== undefined)
                    candidate[k] = LayerEngine.cloneValue(defaultsTree[k]);
                else
                    delete candidate[k];
            } else {
                candidate[k] = LayerEngine.cloneValue(val);
            }
        }
        root._commitEffectiveCandidate(candidate, null, defaultsTree);
    }

    function promoteOverridesToUserConfig() {
        if (root.degraded || root.promotePending)
            return false;
        try {
            const merged = root.exportMergedToml();
            root.promotePending = true;
            userConfigFile.setText(merged);
            return true;
        } catch (e) {
            root.promotePending = false;
            root.lastError = String(e);
            console.warn("[ConfigService] promoteOverridesToUserConfig failed:", e);
            return false;
        }
    }

    function resetOverride(path) {
        if (!path)
            return;
        const nextOverrides = LayerEngine.deleteAtPath(root.overridesData, path);
        const candidate = LayerEngine.deepMerge(root.userBase, nextOverrides);
        root._commitEffectiveCandidate(candidate, null);
        root.configLoaded();
    }

    function resetAllOverrides() {
        root._commitEffectiveCandidate(LayerEngine.cloneValue(root.userBase), null);
        root.configLoaded();
    }

    function exportMergedToml() {
        const ctx = root.schemaContext();
        const defaultsTree = ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, ctx);
        const clean = root._stripRuntimeKeys(root.rawConfig);
        delete clean.configVersion;
        const minimal = LayerEngine.diffAgainstBase(clean, defaultsTree) || {};
        minimal.configVersion = root.schemaVersion;
        return "# ====================================================================\n" + "# Nyxuri Shell Configuration\n" + "# nyxuri-config-schema: " + root.schemaVersion + "\n" + "# ====================================================================\n\n" + Toml.stringify(minimal);
    }

    function requestSave() {
        if (root.degraded)
            return;
        if (!root.storeReady || root.loading) {
            root.savePending = true;
            return;
        }
        saveDebounce.restart();
    }

    function saveNow() {
        if (root.degraded) {
            root.savePending = false;
            return false;
        }
        if (!root.storeReady || root.loading) {
            root.savePending = true;
            return false;
        }
        root.savePending = false;
        try {
            let payload = {};
            const sourceObj = (root.overridesData && typeof root.overridesData === "object" && !Array.isArray(root.overridesData)) ? root.overridesData : {};
            for (const k in sourceObj) {
                const value = sourceObj[k];
                const emptied = value && typeof value === "object" && !Array.isArray(value) && Object.keys(value).length === 0;
                if (!emptied)
                    payload[k] = value;
            }
            let tomlText = "# ====================================================================\n" + "# Nyxuri Shell GUI Overrides (diff-only)\n" + "# nyxuri-config-schema: " + root.schemaVersion + "\n" + "# User declarative config lives in ~/.config/nyxuri/config.toml.\n" + "# ====================================================================\n\n";
            if (Object.keys(payload).length > 0)
                tomlText += Toml.stringify(payload);
            root._lastWrittenText = tomlText;
            root._writeInFlight = true;
            if (typeof writeGuard !== "undefined")
                writeGuard.restart();
            configFile.setText(tomlText);
            root.overridesExists = true;
            return true;
        } catch (e) {
            root._writeInFlight = false;
            root.lastError = String(e);
            console.warn("[ConfigService] save failed:", e);
            root.saveFailed(root.lastError);
            return false;
        }
    }

    Timer {
        id: saveDebounce
        interval: 50
        repeat: false
        onTriggered: root.saveNow()
    }

    Timer {
        id: reloadDebounce
        interval: 50
        repeat: false
        onTriggered: {
            if (!root._writeInFlight)
                configFile.reload();
        }
    }

    Timer {
        id: userReloadDebounce
        interval: 80
        repeat: false
        onTriggered: userConfigFile.reload()
    }

    Timer {
        id: writeGuard
        interval: 250
        repeat: false
        onTriggered: root._writeInFlight = false
    }

    // Read-only user declarative config (~/.config/nyxuri/config.toml)
    FileView {
        id: userConfigFile
        path: root.storeReady ? root.userConfigPath : ""
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: userReloadDebounce.restart()
        onLoaded: {
            root.userConfigExists = true;
            try {
                const text = userConfigFile.text().trim();
                root._userParsed = text === "" ? {} : Toml.parse(text);
                root._userParseError = "";
            } catch (error) {
                root._userParseError = "config.toml: " + String(error);
                console.warn("[ConfigService] parse error in config.toml; leaving existing config untouched:", error);
            }
            root._userLoaded = true;
            root._rebuildEffective();
        }
        onLoadFailed: error => {
            root.userConfigExists = false;
            root._userParsed = {};
            if (error !== FileViewError.FileNotFound) {
                root._userParseError = "config.toml: " + String(error);
                console.warn("[ConfigService] could not read " + root.userConfigPath + ": " + error);
            } else {
                root._userParseError = "";
            }
            root._userLoaded = true;
            root._rebuildEffective();
        }
    }

    // Optional read-only drop-in directory (~/.config/nyxuri/conf.d/*.toml)
    FolderListModel {
        id: dropInModel
        folder: root.storeReady ? Paths.fileUrl(root.dropInDir) : ""
        nameFilters: ["*.toml"]
        showDirs: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }

    Instantiator {
        id: dropInFiles
        model: dropInModel
        delegate: FileView {
            id: dropFile
            required property string fileUrl
            required property string fileName
            path: fileUrl.startsWith("file://") ? decodeURIComponent(fileUrl.slice(7)) : fileUrl
            blockLoading: true
            watchChanges: true
            printErrors: false
            onFileChanged: dropFile.reload()
            onLoaded: {
                try {
                    const rawText = dropFile.text().trim();
                    const parsed = rawText === "" ? {} : Toml.parse(rawText);
                    const next = Object.assign({}, root._dropInParsedByUrl);
                    next[fileUrl] = parsed;
                    root._dropInParsedByUrl = next;
                    if (root._dropInErrors && root._dropInErrors[fileUrl] !== undefined) {
                        const nextErrors = Object.assign({}, root._dropInErrors);
                        delete nextErrors[fileUrl];
                        root._dropInErrors = nextErrors;
                    }
                    root._rebuildEffective();
                } catch (e) {
                    console.warn("[ConfigService] parse error in conf.d/" + fileName + ":", e);
                    const nextErrors = Object.assign({}, root._dropInErrors);
                    nextErrors[fileUrl] = {
                        label: "conf.d/" + fileName,
                        message: String(e)
                    };
                    root._dropInErrors = nextErrors;
                    if (root._dropInParsedByUrl && root._dropInParsedByUrl[fileUrl] !== undefined) {
                        const next = Object.assign({}, root._dropInParsedByUrl);
                        delete next[fileUrl];
                        root._dropInParsedByUrl = next;
                    }
                    root._rebuildEffective();
                }
            }
            onLoadFailed: error => {
                let changed = false;
                if (root._dropInParsedByUrl && root._dropInParsedByUrl[fileUrl] !== undefined) {
                    const next = Object.assign({}, root._dropInParsedByUrl);
                    delete next[fileUrl];
                    root._dropInParsedByUrl = next;
                    changed = true;
                }
                if (error !== FileViewError.FileNotFound) {
                    console.warn("[ConfigService] could not read conf.d/" + fileName + ":", error);
                    const nextErrors = Object.assign({}, root._dropInErrors);
                    nextErrors[fileUrl] = {
                        label: "conf.d/" + fileName,
                        message: String(error)
                    };
                    root._dropInErrors = nextErrors;
                    changed = true;
                } else if (root._dropInErrors && root._dropInErrors[fileUrl] !== undefined) {
                    const nextErrors = Object.assign({}, root._dropInErrors);
                    delete nextErrors[fileUrl];
                    root._dropInErrors = nextErrors;
                    changed = true;
                }
                if (changed)
                    root._rebuildEffective();
            }
            Component.onDestruction: {
                let changed = false;
                if (root._dropInParsedByUrl && root._dropInParsedByUrl[fileUrl] !== undefined) {
                    const next = Object.assign({}, root._dropInParsedByUrl);
                    delete next[fileUrl];
                    root._dropInParsedByUrl = next;
                    changed = true;
                }
                if (root._dropInErrors && root._dropInErrors[fileUrl] !== undefined) {
                    const nextErrors = Object.assign({}, root._dropInErrors);
                    delete nextErrors[fileUrl];
                    root._dropInErrors = nextErrors;
                    changed = true;
                }
                if (changed)
                    root._rebuildEffective();
            }
        }
    }

    // Writable GUI overrides (~/.local/state/nyxuri/overrides.toml)
    FileView {
        id: configFile
        path: root.storeReady ? root.overridesPath : ""
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        watchChanges: true
        onFileChanged: {
            if (!root._writeInFlight)
                reloadDebounce.restart();
        }
        onLoaded: {
            const rawText = configFile.text();
            if (root._writeInFlight && rawText === root._lastWrittenText) {
                root._writeInFlight = false;
                try {
                    const text = rawText.trim();
                    root._overridesParsed = text === "" ? {} : Toml.parse(text);
                    root._overridesParseError = "";
                    root.overridesExists = true;
                } catch (error) {
                    root._overridesParseError = String(error);
                    console.warn("[ConfigService] own-write parse error:", error);
                }
                return;
            }
            root._writeInFlight = false;
            root.overridesExists = true;
            try {
                const text = rawText.trim();
                root._overridesParsed = text === "" ? {} : Toml.parse(text);
                root._overridesParseError = "";
            } catch (error) {
                root._overridesParseError = String(error);
                root._overridesParsed = {};
                root._overridesLoaded = true;
                root.loading = false;
                root.savePending = false;
                console.warn("[ConfigService] parse error; leaving existing config untouched:", error);
                root._rebuildEffective();
                return;
            }
            root._overridesLoaded = true;
            root._rebuildEffective();
        }
        onLoadFailed: error => {
            root._writeInFlight = false;
            root.overridesExists = false;
            root._overridesParsed = {};
            if (error === FileViewError.FileNotFound) {
                root._overridesParseError = "";
                root._overridesLoaded = true;
                root._rebuildEffective();
                root.saveNow();
            } else {
                root._overridesParseError = String(error);
                root.loading = false;
                console.warn("[ConfigService] could not load " + root.overridesPath + ": " + error);
                root._overridesLoaded = true;
                root._rebuildEffective();
            }
        }
        onSaved: {
            root.writeFailed = false;
            root.writeError = "";
            root.saved();
        }
        onSaveFailed: error => {
            root._writeInFlight = false;
            root.writeFailed = true;
            root.writeError = String(error);
            console.warn("[ConfigService] save failed to disk:", error);
            root.saveFailed(root.writeError);
        }
    }

    Connections {
        target: userConfigFile
        function onSaved() {
            if (root.promotePending) {
                root.promotePending = false;
                root.resetAllOverrides();
            }
        }
        function onSaveFailed(error) {
            if (root.promotePending) {
                root.promotePending = false;
                root.lastError = String(error);
                console.warn("[ConfigService] promote to config.toml failed:", error);
            }
        }
    }

    Component.onCompleted: {
        ShellStartupService.registerQmlResource("ConfigService", "fileview", configFile);
        ShellStartupService.registerQmlResource("ConfigServiceUser", "fileview", userConfigFile);
    }

    Component.onDestruction: {
        saveDebounce.stop();
        reloadDebounce.stop();
        userReloadDebounce.stop();
        writeGuard.stop();
        ShellStartupService.unregisterQmlResource("ConfigService", "fileview", configFile);
        ShellStartupService.unregisterQmlResource("ConfigServiceUser", "fileview", userConfigFile);
    }
}
