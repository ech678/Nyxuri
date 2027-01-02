pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.commons.i18n

// Desktop icon & cursor theme service (split out of ThemeService, following
// iNiR's IconThemeService separation).
Singleton {
    id: root

    QtObject {
        id: iconThemeController
        readonly property string systemThemeName: "hicolor"
        property string themeName: ""
        property int revision: 0
        signal changed
        function setThemeName(name) {
            if (themeName === name)
                return;
            themeName = name;
            revision++;
            changed();
        }
    }

    property bool themesDetected: false
    property bool _iconThemesDetected: false
    property bool _cursorThemesDetected: false
    property string themeDetectionError: ""
    property bool _previewingCursor: false
    property bool _cursorDirtyPreview: false
    property var _iconDetectHandle: null
    property var _cursorDetectHandle: null
    readonly property bool cursorIntegrationReady: CompositorDriver.cursorIntegrationReady
    readonly property string cursorLastError: CompositorDriver.cursorLastError
    readonly property bool cursorSyncBusy: CompositorDriver.cursorSyncBusy
    readonly property bool supportsCursorSync: CompositorDriver.supportsCursorConfig
    readonly property string systemDefaultIconTheme: iconThemeController.systemThemeName
    readonly property int iconThemeRevision: iconThemeController.revision
    property string systemDefaultCursorTheme: ""
    property var availableIconThemes: [({
                "label": I18n.tr("System default"),
                "value": ""
            })]
    property var availableCursorThemes: [({
                "label": I18n.tr("System default"),
                "value": ""
            })]
    property var _iconCache: ({
            revision: -1,
            entriesRevision: -1,
            icons: new Map(),
            files: new Map(),
            media: new Map()
        })
    property int _desktopEntriesRevision: 0

    function _cacheFor(revision) {
        const cache = root._iconCache;
        if (cache.revision !== revision) {
            cache.revision = revision;
            cache.icons.clear();
            cache.files.clear();
            cache.media.clear();
        }
        return cache;
    }

    function resolveIcon(name) {
        const revision = root.iconThemeRevision;
        if (!name)
            return "";
        const cache = root._cacheFor(revision);
        if (cache.icons.has(name))
            return cache.icons.get(name);
        const source = Quickshell.iconPath(name, "image-missing") || "image://icon/" + name;
        if (cache.icons.size >= 512)
            cache.icons.clear();
        cache.icons.set(name, source);
        return source;
    }

    function resolveFileIcons(candidates) {
        const revision = root.iconThemeRevision;
        const cache = root._cacheFor(revision);
        const sources = [];
        for (const name of candidates) {
            let source = "";
            if (cache.files.has(name)) {
                source = cache.files.get(name);
            } else {
                if (Quickshell.hasThemeIcon(name))
                    source = Quickshell.iconPath(name, true) || "";
                if (cache.files.size >= 512)
                    cache.files.clear();
                cache.files.set(name, source);
            }
            if (source && sources.indexOf(source) === -1)
                sources.push(source);
        }
        return sources;
    }

    function mediaIcon(player) {
        const revision = root.iconThemeRevision;
        if (!player)
            return "";
        const cache = root._cacheFor(revision);
        if (cache.entriesRevision !== root._desktopEntriesRevision) {
            cache.entriesRevision = root._desktopEntriesRevision;
            cache.media.clear();
        }
        const desktopEntry = player.desktopEntry || "";
        const identity = player.identity || "";
        const key = String(desktopEntry) + "\u0000" + String(identity);
        if (cache.media.has(key))
            return cache.media.get(key);
        const entry = DesktopEntries.heuristicLookup(desktopEntry) || DesktopEntries.heuristicLookup(identity);
        const source = entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : "";
        if (cache.media.size >= 512)
            cache.media.clear();
        cache.media.set(key, source);
        return source;
    }

    function setCursorTheme(value) {
        PersonalizationConfig.setCursorTheme(value);
    }

    function _setCursorValue(setter, value, persist) {
        const commit = persist !== false;
        root._previewingCursor = !commit;
        if (!commit)
            root._cursorDirtyPreview = true;
        setter.call(PersonalizationConfig, value, commit);
        root._previewingCursor = false;
        if (commit && root._cursorDirtyPreview) {
            root._cursorDirtyPreview = false;
            root.applyCursorSettings();
        }
    }

    function setCursorSize(value, persist) {
        root._setCursorValue(PersonalizationConfig.setCursorSize, value, persist);
    }

    function setCursorHideWhenTyping(value) {
        PersonalizationConfig.setCursorHideWhenTyping(value);
    }

    function setCursorHideAfterInactiveMs(value, persist) {
        root._setCursorValue(PersonalizationConfig.setCursorHideAfterInactiveMs, value, persist);
    }

    function setIconTheme(value) {
        PersonalizationConfig.setIconTheme(value);
    }

    function applyIconTheme() {
        if (PersonalizationConfig.ready)
            iconThemeController.setThemeName(PersonalizationConfig.iconTheme);
    }

    function effectiveCursorTheme() {
        return PersonalizationConfig.cursorTheme !== "" ? PersonalizationConfig.cursorTheme : root.systemDefaultCursorTheme;
    }

    function unique(values) {
        const result = [];
        const seen = {};
        for (let i = 0; i < values.length; i += 1) {
            const value = String(values[i] || "").trim();
            if (value === "" || seen[value])
                continue;
            seen[value] = true;
            result.push(value);
        }
        return result;
    }

    function dataDirs() {
        const raw = Quickshell.env("XDG_DATA_DIRS") || "";
        const base = raw.trim() !== "" ? raw.split(":") : ["/usr/local/share", "/usr/share"];
        return root.unique(base.concat([Paths.xdgDataHome, "/usr/local/share", "/usr/share"]));
    }

    function hasOption(options, value) {
        for (let i = 0; i < options.length; i += 1) {
            if (options[i].value === value)
                return true;
        }
        return false;
    }

    function defaultOption(label, systemDefault) {
        return {
            "label": systemDefault !== "" ? label + " · " + systemDefault : label,
            "value": ""
        };
    }

    function parseDetectedThemes(output, defaultLabel, currentValue, cursorThemes) {
        let systemDefault = cursorThemes ? "" : root.systemDefaultIconTheme;
        const names = [];
        const lines = String(output || "").split("\n");
        for (let i = 0; i < lines.length; i += 1) {
            const line = lines[i].trim();
            if (line === "")
                continue;
            if (line.indexOf("SYSDEFAULT:") === 0) {
                if (cursorThemes)
                    systemDefault = line.substring(11).trim();
                continue;
            }
            names.push(line);
        }

        if (cursorThemes)
            root.systemDefaultCursorTheme = systemDefault;

        const options = [root.defaultOption(defaultLabel, systemDefault)];
        const sorted = root.unique(names).sort((a, b) => a.localeCompare(b));
        for (let j = 0; j < sorted.length; j += 1)
            options.push({
                "label": sorted[j],
                "value": sorted[j]
            });

        if (currentValue !== "" && !root.hasOption(options, currentValue))
            options.splice(1, 0, {
                "label": currentValue,
                "value": currentValue
            });

        return options;
    }

    function ensureAvailableThemes() {
        if (root.themesDetected || root._iconDetectHandle || root._cursorDetectHandle)
            return;
        root.detectAvailableThemes();
    }

    function detectAvailableThemes() {
        root.themesDetected = false;
        root._iconThemesDetected = false;
        root._cursorThemesDetected = false;
        root.themeDetectionError = "";
        const paths = root.dataDirs().map(dir => dir + "/icons").concat([Paths.homeDir + "/.icons"]);
        const script = Paths.scriptPath("theme", "list-cursor-icon-themes.sh");
        if (root._iconDetectHandle && typeof root._iconDetectHandle.cancel === "function")
            root._iconDetectHandle.cancel();
        if (root._cursorDetectHandle && typeof root._cursorDetectHandle.cancel === "function")
            root._cursorDetectHandle.cancel();
        root._iconDetectHandle = CommandRunner.run(["bash", script, "icon", ...paths], {}, result => {
            root._iconDetectHandle = null;
            if (result.exitCode !== 0) {
                root.themeDetectionError = I18n.tr("Unable to detect icon themes");
                root.themesDetected = false;
                return;
            }
            root.availableIconThemes = root.parseDetectedThemes(result.stdout, I18n.tr("System default"), PersonalizationConfig.iconTheme, false);
            root._iconThemesDetected = true;
            root.themeDetectionError = "";
            root.themesDetected = root._iconThemesDetected && root._cursorThemesDetected;
        });
        root._cursorDetectHandle = CommandRunner.run(["bash", script, "cursor", ...paths], {}, result => {
            root._cursorDetectHandle = null;
            if (result.exitCode !== 0) {
                root.themeDetectionError = I18n.tr("Unable to detect cursor themes");
                root.themesDetected = false;
                return;
            }
            root.availableCursorThemes = root.parseDetectedThemes(result.stdout, I18n.tr("System default"), PersonalizationConfig.cursorTheme, true);
            root._cursorThemesDetected = true;
            root.themeDetectionError = "";
            root.themesDetected = root._iconThemesDetected && root._cursorThemesDetected;
        });
    }

    function applyCursorSettings() {
        if (root._previewingCursor || !root.supportsCursorSync || !PersonalizationConfig.ready)
            return;
        root.syncCompositorCursorConfig();
    }

    function syncCompositorCursorConfig() {
        if (PersonalizationConfig.ready)
            CompositorDriver.syncCursorConfig();
    }

    function refreshCursorIntegrationState() {
        CompositorDriver.refreshConfig();
    }

    Component.onCompleted: {
        root.applyIconTheme();
        root.applyCursorSettings();
    }

    Connections {
        target: PersonalizationConfig

        function onSettingsLoaded() {
            root.applyIconTheme();
            root.applyCursorSettings();
        }

        function onIconThemeChanged() {
            root.applyIconTheme();
        }

        function onCursorThemeChanged() {
            root.applyCursorSettings();
        }

        function onCursorSizeChanged() {
            root.applyCursorSettings();
        }

        function onCursorHideWhenTypingChanged() {
            root.applyCursorSettings();
        }

        function onCursorHideAfterInactiveMsChanged() {
            root.applyCursorSettings();
        }
    }

    Connections {
        target: DesktopEntries

        function onApplicationsChanged() {
            root._desktopEntriesRevision += 1;
        }
    }

    onSystemDefaultCursorThemeChanged: root.applyCursorSettings()

    Component.onDestruction: {
        if (root._iconDetectHandle && typeof root._iconDetectHandle.cancel === "function")
            root._iconDetectHandle.cancel();
        if (root._cursorDetectHandle && typeof root._cursorDetectHandle.cancel === "function")
            root._cursorDetectHandle.cancel();
        root._iconDetectHandle = null;
        root._cursorDetectHandle = null;
    }
}
