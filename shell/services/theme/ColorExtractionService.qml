pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "../../commons/lib/WallpaperSource.js" as WallpaperSource
import qs.commons.i18n

Singleton {
    id: root

    readonly property string colorsPath: Paths.generatedHome + "/nyxuri/colors.json"
    readonly property string previewsPath: Paths.generatedHome + "/nyxuri/scheme-previews.json"
    property string paletteError: ""
    property string generationError: ""
    property var pendingGeneration: null
    property bool coreReloaded: false
    property bool generating: false
    property string lastSource: ""
    property var schemePreviews: ({})
    property string _appliedColorsText: ""
    property string _modesSource: ""
    property string _modesScheme: ""
    property var _modesData: ({})
    property string _modesSignature: ""
    property string _modesText: ""
    property bool _colorsMissing: false
    property bool _colorsLoaded: false
    property bool _modesLoaded: false
    property bool _signatureLoaded: false
    property bool _startupRegenPending: false
    property var _verifyActive: null
    property var _verifyPending: null
    property var _verifyProcess: null
    property int _verifySequence: 0

    function snakeToM3(key) {
        const parts = key.split("_");
        let result = "m3" + parts[0];
        for (let i = 1; i < parts.length; i += 1)
            result += parts[i].charAt(0).toUpperCase() + parts[i].slice(1);
        return result;
    }

    function applyColorMap(generatedColors) {
        if (!generatedColors || typeof generatedColors !== "object" || Array.isArray(generatedColors))
            throw new Error("Expected a palette object");
        const updates = [];
        for (let key in generatedColors) {
            const propertyName = root.snakeToM3(key);
            if (propertyName in Appearance.m3colors && propertyName !== "darkmode") {
                if (typeof generatedColors[key] !== "string")
                    throw new Error("Invalid palette color: " + key);
                const color = Qt.color(generatedColors[key]);
                if (!color.valid)
                    throw new Error("Invalid palette color: " + key);
                updates.push([propertyName, color]);
            }
        }
        for (const update of updates)
            Appearance.m3colors[update[0]] = update[1];
        LogService.info("theme", "palette applied: " + updates.length + " tokens (source: " + root.lastSource + ")");
    }

    function applyGeneratedColors(text) {
        root.applyColorMap(JSON.parse(text));
    }

    function reloadColors() {
        colorFile.reload();
    }

    function reloadPaletteMetadata() {
        modesDataFile.reload();
        sourceSignatureFile.reload();
    }

    function opaqueHexFromColor(value) {
        const color = Qt.color(value);
        const r = Math.round(Math.max(0, Math.min(1, color.r)) * 255).toString(16).padStart(2, "0");
        const g = Math.round(Math.max(0, Math.min(1, color.g)) * 255).toString(16).padStart(2, "0");
        const b = Math.round(Math.max(0, Math.min(1, color.b)) * 255).toString(16).padStart(2, "0");
        return "#" + r + g + b;
    }

    function sourceSignatureMatches(signature, source) {
        if (signature.startsWith("image|"))
            return signature.startsWith("image|" + source + "|");
        return signature === "color|" + source;
    }

    function expectedImageSignature(source) {
        const prefix = "image|" + source + "|";
        if (!root._modesSignature.startsWith(prefix))
            return "";
        return root._modesSignature.substring(prefix.length);
    }

    function adoptCachedSource(sourceKey, scheme) {
        if (root._modesSource === sourceKey && root._modesScheme === scheme)
            return true;
        if (root._modesSource !== "" || root._modesScheme !== "")
            return false;
        if (!root._modesData || root._modesData.scheme !== scheme)
            return false;
        if (!root.sourceSignatureMatches(root._modesSignature, sourceKey))
            return false;
        root._modesSource = sourceKey;
        root._modesScheme = scheme;
        return true;
    }

    function persistPaletteMode(mode) {
        if (!root._modesData || typeof root._modesData !== "object" || Array.isArray(root._modesData))
            return;
        const next = Object.assign({}, root._modesData);
        next.mode = mode;
        const text = JSON.stringify(next, null, 2) + "\n";
        if (text === root._modesText)
            return;
        root._modesData = next;
        root._modesText = text;
        modesWriterFile.setText(text);
    }

    function generationCommand(sourceKey, scheme, kind, reuse) {
        const params = kind === "color" ? ["--color", sourceKey] : ["--image", sourceKey];
        const command = reuse ? [] : ["nice", "-n", "5"];
        return command.concat(["bash", Paths.scriptPath("theme", "generate-matugen-colors.sh")]).concat(reuse ? ["--from-modes"] : []).concat(params).concat(["--scheme", scheme, "--mode", PersonalizationConfig.themeMode, "--generated-home", Paths.generatedHome, "--no-previews"]);
    }

    function verifyReuseSource(sourceKey, scheme, kind) {
        if (kind !== "image")
            return;
        const expected = root.expectedImageSignature(sourceKey);
        if (expected === "")
            return;
        if (root._verifyActive && root._verifyActive.source === sourceKey && root._verifyActive.signature === root._modesSignature)
            return;
        root._verifyPending = {
            "source": sourceKey,
            "scheme": scheme,
            "signature": root._modesSignature,
            "expected": expected
        };
        if (root._verifyProcess === null)
            root.startSignatureCheck();
    }

    function startSignatureCheck() {
        const next = root._verifyPending;
        root._verifyPending = null;
        if (!next)
            return;
        root._verifySequence += 1;
        next.id = root._verifySequence;
        root._verifyActive = next;
        const process = signatureCheckComponent.createObject(root, {
            "requestId": next.id
        });
        if (process === null) {
            root._verifyActive = null;
            return;
        }
        root._verifyProcess = process;
        process.command = ["stat", "-c", "%s|%Y|%Z", "--", next.source];
        process.running = true;
        signatureCheckWatch.restart();
    }

    function finishSignatureCheck(requestId, exitCode, output) {
        const active = root._verifyActive;
        if (!active || active.id !== requestId)
            return;
        signatureCheckWatch.stop();
        root._verifyActive = null;
        if (root._verifyProcess) {
            root._verifyProcess.destroy();
            root._verifyProcess = null;
        }
        if (exitCode !== 0 || String(output || "").trim() !== active.expected) {
            if (root.lastSource === active.source && root._modesSource === active.source && root._modesScheme === active.scheme && root._modesSignature === active.signature && !generateColorsProcess.running && !root.pendingGeneration) {
                root._verifyPending = null;
                root.startGeneration(root.generationCommand(active.source, active.scheme, "image", true), active.source, active.scheme, true, "image");
                return;
            }
        }
        if (root._verifyPending)
            root.startSignatureCheck();
    }

    function applyCachedMode(sourceKey, scheme, mode) {
        if (root._modesSource !== sourceKey || root._modesScheme !== scheme)
            return false;
        if (!root._modesData || root._modesData.scheme !== scheme)
            return false;
        if (!root.sourceSignatureMatches(root._modesSignature, sourceKey))
            return false;
        if (root._colorsMissing)
            return false;
        const normalizedMode = mode === "light" ? "light" : "dark";
        const palette = root._modesData[normalizedMode];
        if (!palette || typeof palette !== "object" || Array.isArray(palette) || Object.keys(palette).length !== 50)
            return false;
        const text = JSON.stringify(palette, null, 2) + "\n";
        try {
            if (text !== root._appliedColorsText || root.paletteError !== "") {
                root.applyColorMap(palette);
                root._appliedColorsText = text;
                colorWriterFile.setText(text);
            }
        } catch (error) {
            LogService.warn("theme", "direct palette apply failed: " + error);
            return false;
        }
        root.persistPaletteMode(normalizedMode);
        return true;
    }

    function generateFromWallpaper(path) {
        if (!path || path === "")
            return;

        ThemeService.applyConfigToAppearance();
        root.lastSource = path;
        const scheme = PersonalizationConfig.matugenScheme;
        root.adoptCachedSource(path, scheme);
        const reuse = root._modesSource === path && root._modesScheme === scheme;
        if (reuse && !generateColorsProcess.running && !root.pendingGeneration && root.expectedImageSignature(path) !== "" && root.applyCachedMode(path, scheme, PersonalizationConfig.themeMode)) {
            root.generationError = "";
            root.coreReloaded = false;
            LogService.info("theme", "palette reuse started: " + root.lastSource + " mode=" + PersonalizationConfig.themeMode);
            root.verifyReuseSource(path, scheme, "image");
            return;
        }
        root.startGeneration(root.generationCommand(path, scheme, "image", reuse), path, scheme, reuse, "image");
    }

    function generateFromColor(value) {
        if (!value || value === "")
            return;

        const sourceColor = root.opaqueHexFromColor(value);
        ThemeService.applyConfigToAppearance();
        root.lastSource = value;
        const scheme = PersonalizationConfig.matugenScheme;
        root.adoptCachedSource(sourceColor, scheme);
        const reuse = root._modesSource === sourceColor && root._modesScheme === scheme;
        if (reuse && !generateColorsProcess.running && !root.pendingGeneration && root.applyCachedMode(sourceColor, scheme, PersonalizationConfig.themeMode)) {
            root.generationError = "";
            root.coreReloaded = false;
            LogService.info("theme", "palette reuse started: " + root.lastSource + " mode=" + PersonalizationConfig.themeMode);
            return;
        }
        root.startGeneration(root.generationCommand(sourceColor, scheme, "color", reuse), sourceColor, scheme, reuse, "color");
    }

    function regenerateFromCurrentWallpaper() {
        const wpHost = ActionGateway.wallpaperHost;
        const path = (wpHost ? wpHost.currentWallpaper : "") || PersonalizationConfig.wallpaperPath;
        if (path && path !== "" && WallpaperSource.isImage(path))
            root.generateFromWallpaper(path);
        else if (path && WallpaperSource.primary(path))
            root.generateFromColor(WallpaperSource.primary(path));
    }

    function maybeRunStartupRegen() {
        if (!root._startupRegenPending)
            return;
        if (!root._colorsLoaded || !root._modesLoaded || !root._signatureLoaded)
            return;
        root._startupRegenPending = false;
        root.regenerateFromCurrentWallpaper();
    }

    function startGeneration(command, sourceKey, scheme, reuse, kind) {
        const request = {
            "command": command,
            "source": String(sourceKey || ""),
            "scheme": String(scheme || PersonalizationConfig.matugenScheme),
            "reuse": reuse === true,
            "kind": String(kind || "image")
        };
        if (generateColorsProcess.running || !PersonalizationConfig.ready) {
            root.pendingGeneration = request;
            LogService.warn("theme", "generation deferred (" + (generateColorsProcess.running ? "busy" : "services not ready") + "), last request wins");
            return;
        }
        root.pendingGeneration = null;
        root.generationError = "";
        root.coreReloaded = false;
        generateColorsProcess.requestSource = request.source;
        generateColorsProcess.requestScheme = request.scheme;
        generateColorsProcess.requestReuse = request.reuse;
        generateColorsProcess.requestKind = request.kind;
        generateColorsProcess.command = command;
        generateColorsProcess.running = true;
        if (request.reuse)
            LogService.info("theme", "palette reuse started: " + root.lastSource + " mode=" + PersonalizationConfig.themeMode);
        else
            LogService.info("theme", "generation started: " + root.lastSource + " scheme=" + PersonalizationConfig.matugenScheme + " mode=" + PersonalizationConfig.themeMode);
    }

    function resumeGeneration(reuseReady) {
        if (!root.pendingGeneration)
            return;
        const pending = root.pendingGeneration;
        const scheme = PersonalizationConfig.matugenScheme;
        const completedReuse = reuseReady === true && pending.source === root._modesSource && scheme === root._modesScheme;
        const reusable = completedReuse && (pending.kind !== "image" || root.expectedImageSignature(pending.source) !== "");
        if (reusable && root.applyCachedMode(pending.source, scheme, PersonalizationConfig.themeMode)) {
            root.pendingGeneration = null;
            root.generationError = "";
            root.coreReloaded = false;
            LogService.info("theme", "palette reuse started: " + root.lastSource + " mode=" + PersonalizationConfig.themeMode);
            root.verifyReuseSource(pending.source, scheme, pending.kind);
            return;
        }
        const reuse = pending.reuse === true || completedReuse;
        root.startGeneration(root.generationCommand(pending.source, scheme, pending.kind, reuse), pending.source, scheme, reuse, pending.kind);
    }

    FileView {
        id: colorFile

        path: root.colorsPath
        watchChanges: true
        onLoaded: {
            root._colorsMissing = false;
            root._colorsLoaded = true;
            const text = colorFile.text();
            if (text === root._appliedColorsText && root.paletteError === "") {
                root.maybeRunStartupRegen();
                return;
            }
            try {
                root.applyGeneratedColors(text);
                root._appliedColorsText = text;
                root.paletteError = "";
            } catch (error) {
                root.paletteError = String(error);
                LogService.error("theme", "palette apply failed: " + error);
            }
            root.maybeRunStartupRegen();
        }
        onFileChanged: root.reloadColors()
        onLoadFailed: error => {
            root._colorsMissing = true;
            root._colorsLoaded = true;
            root.paletteError = error === FileViewError.FileNotFound ? "" : FileViewError.toString(error);
            if (root.paletteError !== "")
                LogService.warn("theme", "colors.json unreadable: " + root.paletteError);
            root.maybeRunStartupRegen();
        }
    }

    FileView {
        id: colorWriterFile

        path: root.colorsPath
        watchChanges: false
        atomicWrites: true
        printErrors: false
        onSaved: root._colorsMissing = false
        onSaveFailed: error => {
            root._colorsMissing = true;
            LogService.warn("theme", "colors.json write failed: " + FileViewError.toString(error));
        }
    }

    FileView {
        id: modesDataFile

        path: Paths.generatedHome + "/nyxuri/palette-modes.json"
        watchChanges: true
        printErrors: false
        onLoaded: {
            root._modesText = modesDataFile.text();
            try {
                const parsed = JSON.parse(modesDataFile.text());
                root._modesData = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({});
            } catch (e) {
                root._modesData = ({});
            }
            root._modesLoaded = true;
            root.maybeRunStartupRegen();
        }
        onFileChanged: modesDataFile.reload()
        onLoadFailed: {
            root._modesData = ({});
            root._modesText = "";
            root._modesLoaded = true;
            root.maybeRunStartupRegen();
        }
    }

    FileView {
        id: modesWriterFile

        path: Paths.generatedHome + "/nyxuri/palette-modes.json"
        watchChanges: false
        atomicWrites: true
        printErrors: false
        onSaveFailed: error => {
            root._modesText = "";
            LogService.warn("theme", "palette-modes.json write failed: " + FileViewError.toString(error));
        }
    }

    FileView {
        id: sourceSignatureFile

        path: Paths.generatedHome + "/nyxuri/.palette-source"
        watchChanges: true
        printErrors: false
        onLoaded: {
            root._modesSignature = String(sourceSignatureFile.text() || "").trim();
            root._signatureLoaded = true;
            root.maybeRunStartupRegen();
        }
        onFileChanged: sourceSignatureFile.reload()
        onLoadFailed: {
            root._modesSignature = "";
            root._signatureLoaded = true;
            root.maybeRunStartupRegen();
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

        property string requestSource: ""
        property string requestScheme: ""
        property bool requestReuse: false
        property string requestKind: "image"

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
                        root.reloadPaletteMetadata();
                    } else if (status.event === "cache-hit") {
                        LogService.info("theme", "palette cache hit: " + root.lastSource + " mode=" + PersonalizationConfig.themeMode);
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
            const requestSource = generateColorsProcess.requestSource;
            const requestScheme = generateColorsProcess.requestScheme;
            const requestReuse = generateColorsProcess.requestReuse;
            const requestKind = generateColorsProcess.requestKind;
            if (exitCode === 0) {
                root._modesSource = requestSource;
                root._modesScheme = requestScheme;
                if (!root.coreReloaded) {
                    root.reloadColors();
                    root.reloadPaletteMetadata();
                }
            } else if (exitCode === 3 && requestReuse) {
                if (!root.pendingGeneration) {
                    const scheme = PersonalizationConfig.matugenScheme;
                    let fallback = generateColorsProcess.command.filter(arg => arg !== "--from-modes");
                    if (fallback[0] !== "nice")
                        fallback = ["nice", "-n", "5", ...fallback];
                    fallback[fallback.indexOf("--scheme") + 1] = scheme;
                    fallback[fallback.indexOf("--mode") + 1] = PersonalizationConfig.themeMode;
                    Qt.callLater(() => root.startGeneration(fallback, requestSource, scheme, false, requestKind));
                    return;
                }
            } else if (exitCode !== 0) {
                root.generationError = root.generationError || generationStderr.text.trim() || I18n.tr("Failed to generate Matugen colors");
                LogService.error("theme", "generation failed (exit " + exitCode + "): " + generationStderr.text.trim().substring(0, 300));
            }
            if (root.pendingGeneration)
                Qt.callLater(() => root.resumeGeneration(exitCode === 0));
        }
    }

    Component {
        id: signatureCheckComponent

        Process {
            id: signatureCheckProcess
            property int requestId: 0
            property int exitCode: 0
            property bool exited: false
            property bool streamed: false
            property string output: ""
            stdout: StdioCollector {
                id: signatureCheckStdout
                waitForEnd: true
                onStreamFinished: {
                    signatureCheckProcess.output = signatureCheckStdout.text;
                    signatureCheckProcess.streamed = true;
                    signatureCheckProcess.finishIfReady();
                }
            }
            onExited: code => {
                signatureCheckProcess.exitCode = code;
                signatureCheckProcess.exited = true;
                signatureCheckProcess.finishIfReady();
            }
            function finishIfReady() {
                if (signatureCheckProcess.requestId === 0 || !signatureCheckProcess.exited || !signatureCheckProcess.streamed)
                    return;
                const requestId = signatureCheckProcess.requestId;
                signatureCheckProcess.requestId = 0;
                root.finishSignatureCheck(requestId, signatureCheckProcess.exitCode, signatureCheckProcess.output);
            }
        }
    }

    Timer {
        id: signatureCheckWatch

        interval: 1500
        repeat: false
        onTriggered: {
            if (root._verifyActive === null)
                return;
            const active = root._verifyActive;
            if (root._verifyProcess) {
                root._verifyProcess.running = false;
                root._verifyProcess.requestId = 0;
            }
            root.finishSignatureCheck(active.id, -1, "");
        }
    }

    Component.onCompleted: {
        // Defer past assembly turn and initial cache metadata loads so warm
        // boots reuse palette-modes.json instead of spawning matugen early.
        root._startupRegenPending = true;
        Qt.callLater(root.maybeRunStartupRegen);
    }

    Component.onDestruction: {
        if (generateColorsProcess)
            generateColorsProcess.running = false;
        if (root._verifyProcess) {
            root._verifyProcess.running = false;
            root._verifyProcess.destroy();
            root._verifyProcess = null;
        }
    }
}
