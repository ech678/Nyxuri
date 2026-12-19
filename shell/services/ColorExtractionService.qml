pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "../commons/WallpaperSource.js" as WallpaperSource
import qs.commons.i18n

// Palette extraction service: isolates the color-extraction backend (currently
// matugen via generate-matugen-colors.sh), owns colors.json hot-reload, the
// detached-free preview sweep process, and scheme-previews.json.
Singleton {
    id: root

    readonly property string colorsPath: Paths.generatedHome + "/nyxuri/colors.json"
    readonly property string previewsPath: Paths.generatedHome + "/nyxuri/scheme-previews.json"
    property string paletteError: ""
    property string generationError: ""
    property var pendingGeneration: null
    property var _pendingPreviewArgs: null
    property bool coreReloaded: false
    property bool generating: false
    property string lastSource: ""
    property var schemePreviews: ({})

    function snakeToM3(key) {
        const parts = key.split("_");
        let result = "m3" + parts[0];
        for (let i = 1; i < parts.length; i += 1)
            result += parts[i].charAt(0).toUpperCase() + parts[i].slice(1);
        return result;
    }

    function applyGeneratedColors(text) {
        const generatedColors = JSON.parse(text);
        if (!generatedColors || typeof generatedColors !== "object" || Array.isArray(generatedColors))
            throw new Error("Expected a palette object");
        const updates = [];
        for (let key in generatedColors) {
            const propertyName = root.snakeToM3(key);
            if (propertyName in Appearance.m3colors && propertyName !== "darkmode") {
                if (typeof generatedColors[key] !== "string" || !Qt.color(generatedColors[key]).valid)
                    throw new Error("Invalid palette color: " + key);
                updates.push([propertyName, Qt.color(generatedColors[key])]);
            }
        }
        for (const update of updates)
            Appearance.m3colors[update[0]] = update[1];
        LogService.info("theme", "palette applied: " + updates.length + " tokens (source: " + root.lastSource + ")");
    }

    function reloadColors() {
        colorFile.reload();
    }

    function opaqueHexFromColor(value) {
        const color = Qt.color(value);
        const r = Math.round(Math.max(0, Math.min(1, color.r)) * 255).toString(16).padStart(2, "0");
        const g = Math.round(Math.max(0, Math.min(1, color.g)) * 255).toString(16).padStart(2, "0");
        const b = Math.round(Math.max(0, Math.min(1, color.b)) * 255).toString(16).padStart(2, "0");
        return "#" + r + g + b;
    }

    function generateFromWallpaper(path) {
        if (!path || path === "")
            return;

        ThemeService.applyConfigToAppearance();
        root.lastSource = path;
        const command = ["bash", Paths.scriptPath("theme", "generate-matugen-colors.sh"), "--image", path, "--scheme", PersonalizationConfig.matugenScheme, "--mode", PersonalizationConfig.themeMode, "--generated-home", Paths.generatedHome, "--no-previews"];
        root.startGeneration(command, ["--image", path, "--mode", PersonalizationConfig.themeMode]);
    }

    function generateFromColor(value) {
        if (!value || value === "")
            return;

        const sourceColor = root.opaqueHexFromColor(value);
        ThemeService.applyConfigToAppearance();
        root.lastSource = value;
        const command = ["bash", Paths.scriptPath("theme", "generate-matugen-colors.sh"), "--color", sourceColor, "--scheme", PersonalizationConfig.matugenScheme, "--mode", PersonalizationConfig.themeMode, "--generated-home", Paths.generatedHome, "--no-previews"];
        root.startGeneration(command, ["--color", sourceColor, "--mode", PersonalizationConfig.themeMode]);
    }

    function regenerateFromCurrentWallpaper() {
        const wpHost = ActionGateway.wallpaperHost;
        const path = (wpHost ? wpHost.currentWallpaper : "") || PersonalizationConfig.wallpaperPath;
        if (path && path !== "" && WallpaperSource.isImage(path))
            root.generateFromWallpaper(path);
        else if (path && WallpaperSource.primary(path))
            root.generateFromColor(WallpaperSource.primary(path));
    }

    function startGeneration(command, previewArgs) {
        if (generateColorsProcess.running || !PersonalizationConfig.ready) {
            root.pendingGeneration = {
                "command": command,
                "previewArgs": previewArgs || null
            };
            LogService.warn("theme", "generation deferred (" + (generateColorsProcess.running ? "busy" : "services not ready") + "), last request wins");
            return;
        }
        root.pendingGeneration = null;
        root._pendingPreviewArgs = previewArgs || null;
        root.generationError = "";
        root.coreReloaded = false;
        generateColorsProcess.command = command;
        generateColorsProcess.running = true;
        LogService.info("theme", "generation started: " + root.lastSource + " scheme=" + PersonalizationConfig.matugenScheme + " mode=" + PersonalizationConfig.themeMode);
    }

    function resumeGeneration() {
        if (!root.pendingGeneration)
            return;
        const command = root.pendingGeneration.command.slice();
        command[command.indexOf("--scheme") + 1] = PersonalizationConfig.matugenScheme;
        command[command.indexOf("--mode") + 1] = PersonalizationConfig.themeMode;
        const previewArgs = root.pendingGeneration.previewArgs ? root.pendingGeneration.previewArgs.slice() : null;
        if (previewArgs) {
            const modeIdx = previewArgs.indexOf("--mode");
            if (modeIdx !== -1 && modeIdx + 1 < previewArgs.length)
                previewArgs[modeIdx + 1] = PersonalizationConfig.themeMode;
        }
        root.startGeneration(command, previewArgs);
    }

    function schedulePreviews(previewArgs) {
        if (!previewArgs || previewArgs.length === 0)
            return;
        previewsProcess.running = false;
        previewsProcess.command = ["bash", Paths.scriptPath("theme", "generate-matugen-previews.sh"), ...previewArgs];
        previewsProcess.environment = {
            "NYXURI_SHELL_GENERATED_HOME": Paths.generatedHome,
            "HOME": Paths.homeDir,
            "XDG_CONFIG_HOME": Paths.xdgConfigHome,
            "XDG_CACHE_HOME": Paths.xdgCacheHome
        };
        previewsProcess.running = true;
    }

    FileView {
        id: colorFile

        path: root.colorsPath
        watchChanges: true
        onLoaded: {
            try {
                root.applyGeneratedColors(colorFile.text());
                root.paletteError = "";
            } catch (error) {
                root.paletteError = String(error);
                LogService.error("theme", "palette apply failed: " + error);
            }
        }
        onFileChanged: root.reloadColors()
        onLoadFailed: error => {
            root.paletteError = error === FileViewError.FileNotFound ? "" : FileViewError.toString(error);
            if (root.paletteError !== "")
                LogService.warn("theme", "colors.json unreadable: " + root.paletteError);
        }
    }

    // Per-scheme preview palettes generated by generate-matugen-previews.sh.
    FileView {
        id: previewsFile

        path: root.previewsPath
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(previewsFile.text());
                root.schemePreviews = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({});
            } catch (e) {
                root.schemePreviews = ({});
            }
        }
        onFileChanged: previewsFile.reload()
        onLoadFailed: {
            root.schemePreviews = ({});
        }
    }

    Connections {
        target: PersonalizationConfig
        function onReadyChanged() {
            if (PersonalizationConfig.ready && root.pendingGeneration)
                root.resumeGeneration();
        }
        function onSettingsLoaded() {
            if (root.pendingGeneration)
                root.resumeGeneration();
        }
    }

    Process {
        id: generateColorsProcess

        onRunningChanged: if (running)
            root.generating = true
        stderr: StdioCollector {
            id: generationStderr
        }
        stdout: SplitParser {
            onRead: data => {
                try {
                    const status = JSON.parse(data);
                    if (status.schemaVersion !== 1)
                        return;
                    if (status.event === "core-ready") {
                        root.coreReloaded = true;
                        root.reloadColors();
                    } else if (status.event === "core-error") {
                        root.generationError = status.error;
                        LogService.error("theme", "matugen core error: " + status.error);
                    }
                } catch (e) {
                    LogService.warn("theme", "invalid generation status line: " + data);
                }
            }
        }
        onExited: exitCode => {
            root.generating = false;
            const previewArgs = root._pendingPreviewArgs;
            root._pendingPreviewArgs = null;
            if (exitCode === 0 && !root.coreReloaded)
                root.reloadColors();
            if (exitCode === 0 && previewArgs)
                root.schedulePreviews(previewArgs);
            if (exitCode !== 0) {
                root.generationError = root.generationError || generationStderr.text.trim() || I18n.tr("Failed to generate Matugen colors");
                LogService.error("theme", "generation failed (exit " + exitCode + "): " + generationStderr.text.trim().substring(0, 300));
            }
            if (root.pendingGeneration)
                Qt.callLater(root.resumeGeneration);
        }
    }

    Process {
        id: previewsProcess
    }

    Component.onCompleted: {
        // The palette is generated, not read from config. Defer past the
        // assembly turn so starting matugen does not compete with first frame.
        Qt.callLater(root.regenerateFromCurrentWallpaper);
    }

    Component.onDestruction: {
        if (generateColorsProcess)
            generateColorsProcess.running = false;
        if (previewsProcess)
            previewsProcess.running = false;
    }
}
