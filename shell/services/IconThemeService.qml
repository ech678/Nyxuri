pragma Singleton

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

    function resolveIcon(name) {
        const revision = root.iconThemeRevision;
        if (!name)
            return "";
        return Quickshell.iconPath(name, "image-missing") || "image://icon/" + name;
    }

    function resolveFileIcons(candidates) {
        const revision = root.iconThemeRevision;
        const sources = [];
        for (const name of candidates) {
            if (!Quickshell.hasThemeIcon(name))
                continue;
            const source = Quickshell.iconPath(name, true);
            if (source && sources.indexOf(source) === -1)
                sources.push(source);
        }
        return sources;
    }

    function mediaIcon(player) {
        const revision = root.iconThemeRevision;
        if (!player)
            return "";
        const entry = DesktopEntries.heuristicLookup(player.desktopEntry || "") || DesktopEntries.heuristicLookup(player.identity || "");
        return entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : "";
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
        if (root.themesDetected || detectIconThemesProcess.running || detectCursorThemesProcess.running)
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
        detectIconThemesProcess.command = ["bash", script, "icon", ...paths];
        detectCursorThemesProcess.command = ["bash", script, "cursor", ...paths];
        detectIconThemesProcess.running = false;
        detectCursorThemesProcess.running = false;
        detectIconThemesProcess.running = true;
        detectCursorThemesProcess.running = true;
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

    onSystemDefaultCursorThemeChanged: root.applyCursorSettings()

    Process {
        id: detectIconThemesProcess
        onExited: code => {
            if (code !== 0) {
                root.themeDetectionError = I18n.tr("Unable to detect icon themes");
                root.themesDetected = false;
                return;
            }
            root._iconThemesDetected = true;
            root.themeDetectionError = "";
            root.themesDetected = root._iconThemesDetected && root._cursorThemesDetected;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root.availableIconThemes = root.parseDetectedThemes(this.text, I18n.tr("System default"), PersonalizationConfig.iconTheme, false);
            }
        }
    }

    Process {
        id: detectCursorThemesProcess
        onExited: code => {
            if (code !== 0) {
                root.themeDetectionError = I18n.tr("Unable to detect cursor themes");
                root.themesDetected = false;
                return;
            }
            root._cursorThemesDetected = true;
            root.themeDetectionError = "";
            root.themesDetected = root._iconThemesDetected && root._cursorThemesDetected;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root.availableCursorThemes = root.parseDetectedThemes(this.text, I18n.tr("System default"), PersonalizationConfig.cursorTheme, true);
            }
        }
    }

    Component.onDestruction: {
        if (detectIconThemesProcess)
            detectIconThemesProcess.running = false;
        if (detectCursorThemesProcess)
            detectCursorThemesProcess.running = false;
    }
}
