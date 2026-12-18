pragma Singleton

import QtCore
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.commons
import "../commons/Toml.js" as Toml
import "config/ConfigLayerEngine.js" as LayerEngine
import "config/ConfigSchema.js" as ConfigSchema
import "config/SchemaDefs.js" as SchemaDefs
import "ConfigMigrations.js" as ConfigMigrations
import "BarDefaults.js" as BarDefaults
import "BarWidgetDefaults.js" as BarWidgetDefaults

// Layered TOML configuration service:
//   Layer 1: Built-in schema defaults (SchemaDefs + BarDefaults)
//   Layer 2: User declarative config (~/.config/nyxuri/config.toml + conf.d/*.toml) — NEVER rewritten by Shell
//   Layer 3: GUI diff-only overrides (~/.local/state/nyxuri/overrides.toml) — minimal diff against Layer 1+2
Singleton {
    id: root

    readonly property string userConfigPath: Paths.configHome + "/config.toml"
    readonly property string dropInDir: Paths.configHome + "/conf.d"
    readonly property string overridesPath: Paths.stateHome + "/overrides.toml"
    readonly property string legacyPluginSettingsPath: Paths.configHome + "/plugin-settings.json"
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

    property bool storeReady: false
    property bool savePending: false
    property bool loading: false
    property bool degraded: _userParseError !== "" || _overridesParseError !== ""
    property string lastError: _overridesParseError || _userParseError
    property string _userParseError: ""
    property string _overridesParseError: ""

    property bool _userLoaded: false
    property bool _overridesLoaded: false
    property bool _legacyPluginsChecked: false
    property bool _writeInFlight: false
    property string _lastWrittenText: ""
    property var _userParsed: ({})
    property var _userFileLayers: []
    property var _dropInParsedByUrl: ({})
    property var _dropInErrors: ({})
    property var _overridesParsed: ({})
    property int _overridesSchemaVersion: 0
    property var _legacyAbsorbed: null
    property var _legacyPluginValues: null
    property bool _legacySessionChecked: false
    property bool legacyCleanupPending: false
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
            systemLanguage: langEnv.startsWith("zh") ? "zh_CN" : "en_US",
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

    function _legacyLayoutLanes(obj) {
        const bar = obj && obj.bar && typeof obj.bar === "object" && !Array.isArray(obj.bar) ? obj.bar : null;
        if (!bar)
            return null;
        let hasLegacy = false;
        for (let i = 0; i < ConfigMigrations.LEGACY_LAYOUT_KEYS.length; ++i) {
            if (bar[ConfigMigrations.LEGACY_LAYOUT_KEYS[i]] !== undefined) {
                hasLegacy = true;
                break;
            }
        }
        if (!hasLegacy)
            return null;
        const normalized = raw => {
            if (!Array.isArray(raw))
                return [];
            const seen = {};
            const out = [];
            raw.forEach(id => {
                const candidate = BarWidgetDefaults.canonicalId(id);
                if (!BarWidgetDefaults.isKnownId(candidate) || seen[candidate])
                    return;
                seen[candidate] = true;
                out.push(candidate);
            });
            return out;
        };
        const equal = (first, second) => {
            if (first.length !== second.length)
                return false;
            for (let i = 0; i < first.length; ++i) {
                if (first[i] !== second[i])
                    return false;
            }
            return true;
        };
        const hasLayouts = "barLayoutLeft" in bar || "barLayoutMiddle" in bar || "barLayoutRight" in bar;
        const hasComponents = Array.isArray(bar.barLeadingComponents) || Array.isArray(bar.barTrailingComponents);
        const island = obj.island && typeof obj.island === "object" && !Array.isArray(obj.island) ? obj.island : {};
        let left;
        let middle;
        let right;
        if (hasLayouts) {
            left = normalized(bar.barLayoutLeft);
            middle = normalized(bar.barLayoutMiddle);
            right = normalized(bar.barLayoutRight);
            if (island.layoutMigrated !== true && middle.length === 0)
                middle = ["island"];
            const leading = normalized(bar.barLeadingComponents);
            const trailing = normalized(bar.barTrailingComponents);
            if (!equal(leading, left) && hasComponents) {
                left = leading;
                right = trailing;
            }
        } else {
            left = normalized(bar.barLeadingComponents);
            middle = ["island"];
            right = normalized(bar.barTrailingComponents);
        }
        if (island.enabled === false) {
            const withoutIsland = list => list.filter(id => id !== "island");
            left = withoutIsland(left);
            middle = withoutIsland(middle);
            right = withoutIsland(right);
        }
        return {
            left: left,
            middle: middle,
            right: right
        };
    }

    function _runMemoryMigrations(obj, isOverlay) {
        const copy = LayerEngine.cloneValue(obj || {});
        let injectedVersion = false;
        if (isOverlay && copy.configVersion === undefined && root._overridesSchemaVersion >= 2) {
            copy.configVersion = root._overridesSchemaVersion;
            injectedVersion = true;
        }
        const seed = {
            lanes: root._legacyLayoutLanes(copy),
            defaults: BarWidgetDefaults.DEFAULTS,
            barDefaults: BarDefaults.DEFAULTS
        };
        const result = ConfigMigrations.migrateConfig(copy, seed);
        if (injectedVersion && result && result.config)
            delete result.config.configVersion;
        return result;
    }

    function _rebuildEffective() {
        if (!root._userLoaded || !root._overridesLoaded)
            return;

        const prevEffective = root.rawConfig;
        root.loading = true;
        const diags = [];
        const ctx = root.schemaContext();
        const defaultsTree = ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, ctx);

        // One-time absorption of runtime state keys from legacy config.toml / overrides.toml
        if (!root._legacySessionChecked) {
            root._legacySessionChecked = true;
            SessionState.absorbLegacyState(root._userParsed);
            SessionState.absorbLegacyState(root._overridesParsed);
        }

        const userFiles = [];
        const cleanUser = root._stripRuntimeKeys(root._userParsed);
        if (Object.keys(cleanUser).length > 0) {
            const migratedUser = root._runMemoryMigrations(cleanUser);
            if (migratedUser.changed)
                diags.push({
                    source: "config.toml",
                    path: "configVersion",
                    message: "Legacy keys migrated in memory; update config.toml when convenient."
                });
            userFiles.push({
                label: "config.toml",
                data: migratedUser.config
            });
        }

        const dropIns = root._orderedDropInFiles();
        for (let i = 0; i < dropIns.length; ++i) {
            const migDrop = root._runMemoryMigrations(dropIns[i].data);
            userFiles.push({
                label: dropIns[i].label,
                data: migDrop.config
            });
        }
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

        let overridesClean = root._stripRuntimeKeys(root._overridesParsed);
        if (root._legacyAbsorbed && Object.keys(overridesClean).length === 0) {
            overridesClean = root._stripRuntimeKeys(root._legacyAbsorbed);
            root.savePending = true;
        }
        root._legacyAbsorbed = null;
        if (root._legacyPluginValues && Object.keys(root._legacyPluginValues).length > 0) {
            if (!LayerEngine.isPlainObject(overridesClean.plugins))
                overridesClean.plugins = {};
            const flatKeys = Object.keys(root._legacyPluginValues);
            for (let i = 0; i < flatKeys.length; ++i) {
                const fullKey = flatKeys[i];
                const dot = fullKey.lastIndexOf(".");
                if (dot <= 0)
                    continue;
                const pluginId = fullKey.slice(0, dot);
                const key = fullKey.slice(dot + 1);
                if (!LayerEngine.isPlainObject(overridesClean.plugins[pluginId]))
                    overridesClean.plugins[pluginId] = {};
                if (overridesClean.plugins[pluginId][key] === undefined)
                    overridesClean.plugins[pluginId][key] = root._legacyPluginValues[fullKey];
            }
            root._legacyPluginValues = null;
            root.savePending = true;
        }

        const migOverrides = root._runMemoryMigrations(overridesClean, true);
        if (migOverrides.changed)
            root.savePending = true;
        overridesClean = migOverrides.config;

        const layered = LayerEngine.buildLayeredConfig(defaultsTree, userFiles, overridesClean);
        root._userFileLayers = userFiles;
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

    function _commitEffectiveCandidate(candidate, emitSections, prebuiltDefaults) {
        const diff = LayerEngine.diffAgainstBase(candidate, root.userBase) || {};
        const nextEffective = LayerEngine.deepMerge(root.userBase, diff);
        const prevEffective = root.rawConfig;

        root.overridesData = diff;
        root.rawConfig = nextEffective;
        root.overrideCount = root._countLeafOverrides(diff);

        // Refresh origins quickly from userBase + diff
        const defaultsTree = prebuiltDefaults || ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, root.schemaContext());
        const layers = Array.isArray(root._userFileLayers) && root._userFileLayers.length > 0 ? root._userFileLayers : [{
            label: "config.toml",
            data: root.userLayer
        }];
        const reLayered = LayerEngine.buildLayeredConfig(defaultsTree, layers, diff);
        root.origins = reLayered.origins;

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
        const defaultsTree = ConfigSchema.buildDefaults(SchemaDefs.SCHEMA, ctx);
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
        minimal.configVersion = ConfigMigrations.CURRENT_VERSION;
        return "# ====================================================================\n" + "# Nyxuri Shell Configuration\n" + "# nyxuri-config-schema: " + ConfigMigrations.CURRENT_VERSION + "\n" + "# ====================================================================\n\n" + Toml.stringify(minimal);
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
            let tomlText = "# ====================================================================\n" + "# Nyxuri Shell GUI Overrides (diff-only)\n" + "# nyxuri-config-schema: 8\n" + "# User declarative config lives in ~/.config/nyxuri/config.toml.\n" + "# ====================================================================\n\n";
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

    Process {
        id: initProcess
        command: ["python3", Paths.systemScriptsDir + "/migrate_config.py", "--config-dir", Paths.configHome, "--state-file", Paths.stateHome + "/state.json"]
        running: false
        stdout: StdioCollector {
            id: migrationStdout
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                console.warn("[ConfigService] legacy config migration failed (exit " + exitCode + "); legacy settings were not absorbed");
            try {
                const raw = migrationStdout.text ? migrationStdout.text.trim() : "";
                if (raw && raw.length > 2) {
                    const parsed = JSON.parse(raw);
                    if (LayerEngine.isPlainObject(parsed) && Object.keys(parsed).length > 0) {
                        root._legacyAbsorbed = parsed;
                        root.legacyCleanupPending = true;
                        root.savePending = true;
                    }
                }
            } catch (e) {
                console.warn("[ConfigService] legacy absorption parse failed:", e);
            }
            root.storeReady = true;
        }
    }

    Process {
        id: cleanupProcess
        command: ["python3", Paths.systemScriptsDir + "/migrate_config.py", "--config-dir", Paths.configHome, "--state-file", Paths.stateHome + "/state.json", "--cleanup"]
        running: false
        onExited: exitCode => {
            if (exitCode !== 0)
                console.warn("[ConfigService] legacy file cleanup failed (exit " + exitCode + ")");
        }
    }

    FileView {
        id: configProbe
        path: root.userConfigPath
        blockLoading: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            const text = configProbe.text();
            // D4a–D4f: the stamp version tracks config.toml's configVersion
            // key (schema 7 = atomic bar style axes). 2..7 all
            // take the fast path — older files migrate in QML at load
            // (ConfigMigrations), not through the legacy-JSON python helper.
            const stamped = ["# nyxuri-config-schema: 2", "# nyxuri-config-schema: 3", "# nyxuri-config-schema: 4", "# nyxuri-config-schema: 5", "# nyxuri-config-schema: 6", "# nyxuri-config-schema: 7", "# nyxuri-config-schema: 8"].some(stamp => text.indexOf(stamp) !== -1);
            if (stamped && text.indexOf("[keystone") === -1)
                root.storeReady = true;
            else
                initProcess.running = true;
        }
        onLoadFailed: error => {
            initProcess.running = true;
        }
    }

    // Legacy plugin-settings.json one-time absorption (non-destructive)
    FileView {
        id: legacyPluginFile
        path: root.legacyPluginSettingsPath
        blockLoading: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(legacyPluginFile.text().trim() || "{}");
                if (LayerEngine.isPlainObject(parsed) && Object.keys(parsed).length > 0)
                    root._legacyPluginValues = parsed;
            } catch (e) {
                console.warn("[ConfigService] legacy plugin-settings.json ignored:", e);
            }
            root._legacyPluginsChecked = true;
            root._rebuildEffective();
        }
        onLoadFailed: {
            root._legacyPluginsChecked = true;
        }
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
                    const stampMatch = rawText.match(/^#\s*nyxuri-config-schema:\s*(\d+)/m);
                    root._overridesSchemaVersion = stampMatch ? Number(stampMatch[1]) : 0;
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
                const stampMatch = rawText.match(/^#\s*nyxuri-config-schema:\s*(\d+)/m);
                root._overridesSchemaVersion = stampMatch ? Number(stampMatch[1]) : 0;
                const text = rawText.trim();
                root._overridesParsed = text === "" ? {} : Toml.parse(text);
                root._overridesParseError = "";
            } catch (error) {
                root._overridesParseError = String(error);
                root._overridesParsed = {};
                root._overridesSchemaVersion = 0;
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
            if (root.legacyCleanupPending) {
                root.legacyCleanupPending = false;
                cleanupProcess.running = true;
            }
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
        if (initProcess)
            initProcess.running = false;
        if (cleanupProcess)
            cleanupProcess.running = false;
        ShellStartupService.unregisterQmlResource("ConfigService", "fileview", configFile);
        ShellStartupService.unregisterQmlResource("ConfigServiceUser", "fileview", userConfigFile);
    }
}
