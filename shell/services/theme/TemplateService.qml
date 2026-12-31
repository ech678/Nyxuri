pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.services.shell
import qs.commons.i18n
import "../../commons/lib/ThemePalette.js" as ThemePalette
import "../../commons/lib/TemplateExpr.js" as TemplateExpr

Singleton {
    id: root

    property var templates: []
    readonly property var builtinTemplates: templates.filter(t => t.origin === "builtin")
    readonly property var userTemplates: templates.filter(t => t.origin === "user")
    property bool ready: false
    property string error: ""
    property string operationError: ""
    readonly property bool busy: mutation.running || pendingOperation !== null
    readonly property bool adding: busy && (pendingOperation ? pendingOperation.name : operation) === "add"
    property var pendingOperation: null
    property bool refreshPending: false
    property string operation: ""
    property string operationId: ""
    readonly property string script: Paths.scriptPath("theme", "manage-matugen-templates.sh")

    signal validated(bool valid)
    signal added(string templateId)
    signal removed(string templateId)

    // Template engine state (P4): the dual-mode palette written by the
    // generation script feeds the Noctalia palette mirror and every template
    // render.
    property var tokenColors: ({})
    property string activeMode: PersonalizationConfig.themeMode === "light" ? "light" : "dark"
    property string mirrorError: ""
    property string paletteError: ""
    property var renderErrors: ({})
    property string mirrorPath: Paths.xdgConfigHome + "/noctalia/palettes/nyxuri.json"
    property string _paletteSignature: ""
    property string _mirrorText: ""
    property bool _mirrorReady: false

    FileView {
        id: modesFile

        path: Paths.generatedHome + "/nyxuri/palette-modes.json"
        watchChanges: true
        printErrors: false
        onLoaded: {
            root.paletteError = "";
            try {
                root.applyPaletteModes(JSON.parse(modesFile.text()));
            } catch (e) {
                console.warn("Unable to apply palette modes:", e);
                root.paletteError = String(e);
                root.tokenColors = {};
                root._paletteSignature = "";
            }
        }
        onFileChanged: modesFile.reload()
        onLoadFailed: error => {
            root.paletteError = FileViewError.toString(error);
            root.tokenColors = {};
            root._paletteSignature = "";
        }
    }

    FileView {
        id: mirrorFile

        path: root.mirrorPath
        watchChanges: false
        atomicWrites: true
        printErrors: false
        onLoaded: root._mirrorReady = true
        onLoadFailed: root._mirrorReady = false
        onSaved: {
            root._mirrorReady = true;
            root.mirrorError = "";
        }
        onSaveFailed: error => {
            root._mirrorReady = false;
            root.mirrorError = FileViewError.toString(error);
        }
    }

    function applyPaletteModes(data) {
        if (!data || typeof data !== "object" || Array.isArray(data)) {
            throw new Error("Expected a palette-modes object");
        }
        const dark = data.dark;
        const light = data.light;
        if (!dark || typeof dark !== "object" || Array.isArray(dark)) {
            throw new Error("Missing dark palette");
        }
        if (!light || typeof light !== "object" || Array.isArray(light)) {
            throw new Error("Missing light palette");
        }
        const optsKey = PersonalizationConfig.terminalColors + "|" + String(PersonalizationConfig.pureBlackDark);
        const signature = JSON.stringify(dark) + "\n" + JSON.stringify(light) + "\n" + optsKey;
        const unchanged = Object.keys(root.tokenColors).length > 0 && signature === root._paletteSignature;
        root._paletteSignature = signature;
        if (!unchanged) {
            const modes = {
                "dark": dark,
                "light": light
            };
            const termOptions = {
                "terminalColors": PersonalizationConfig.terminalColors,
                "pureBlackDark": PersonalizationConfig.pureBlackDark
            };
            const colors = {};
            for (const mode in modes) {
                const withTerminals = ThemePalette.paletteWithTerminals(modes[mode], mode, termOptions);
                for (const token in withTerminals) {
                    if (!colors[token]) {
                        colors[token] = {};
                    }
                    colors[token][mode] = withTerminals[token];
                }
            }
            root.tokenColors = colors;
            root.writeMirror(dark, light);
            root.renderAll();
            return;
        }
        if (!root._mirrorReady || root._mirrorText === "")
            root.writeMirror(dark, light);
    }

    // Managed artifact: the Noctalia custom palette directory only receives
    // this one generated file; user-created palettes next to it are never
    // touched. Atomic write keeps the previous copy readable on failure.
    function writeMirror(darkPalette, lightPalette) {
        const body = ThemePalette.noctaliaPaletteJson(darkPalette, lightPalette);
        const text = JSON.stringify(body, null, 2) + "\n";
        if (root._mirrorReady && text === root._mirrorText)
            return;
        root._mirrorText = text;
        mirrorFile.setText(text);
    }

    function templateById(templateId) {
        return root.templates.find(t => t.id === templateId) || null;
    }
    function containsId(templateId) {
        return root.templateById(templateId) !== null;
    }
    function refresh() {
        if (listing.running || mutation.running) {
            root.refreshPending = true;
            return;
        }
        root.refreshPending = false;
        listing.running = true;
    }
    function runOperation(name, args) {
        if (root.busy)
            return false;
        root.operationError = "";
        if (listing.running) {
            root.pendingOperation = {
                name: name,
                args: args
            };
            return true;
        }
        root.operation = name;
        root.operationId = args[0];
        mutation.command = ["bash", root.script, name, ...args];
        mutation.running = true;
        return true;
    }
    function validate(templateId, source, output, hook) {
        return root.runOperation("validate", [templateId, source, output, hook]);
    }
    function add(templateId, source, output, hook) {
        return root.runOperation("add", [templateId, source, output, hook]);
    }
    function remove(templateId) {
        return root.runOperation("remove", [templateId]);
    }
    function openLocation(template) {
        const path = template && typeof template.inputPath === "string" ? template.inputPath : "";
        if (!path.startsWith("/") || path.endsWith("/") || /[\u0000-\u001f\u007f]/.test(path) || path.endsWith("/.") || path.endsWith("/..")) {
            console.warn("Cannot open template location: invalid absolute source path");
            return;
        }
        FileActionService.run("reveal", path);
    }

    // ---- render queue ----------------------------------------------------
    // One template at a time: load its source, render through the expression
    // subset, atomically write the output, run its hook. Failures are recorded
    // per template and never block the remaining queue.

    function enabledTemplateIds() {
        const ids = [];
        for (const template of root.templates) {
            if (template.valid && PersonalizationConfig.isMatugenTemplateEnabled(template.id) && ids.indexOf(template.id) === -1)
                ids.push(template.id);
        }
        return ids;
    }

    function renderAll() {
        if (!root.ready || Object.keys(root.tokenColors).length === 0) {
            return;
        }
        root.activeMode = PersonalizationConfig.themeMode === "light" ? "light" : "dark";
        root.renderQueue = root.enabledTemplateIds();
        root.forcedHookIds = root.forcedHookIds.filter(id => root.renderQueue.indexOf(id) !== -1);
        LogService.info("template", "renderAll: " + root.renderQueue.length + " templates (mode=" + root.activeMode + ")");
        root.renderNext();
    }

    function renderTemplate(id) {
        if (root.forcedHookIds.indexOf(id) === -1) {
            root.forcedHookIds.push(id);
        }
        if (!root.ready || Object.keys(root.tokenColors).length === 0) {
            return;
        }
        root.activeMode = PersonalizationConfig.themeMode === "light" ? "light" : "dark";
        if (root.renderQueue.indexOf(id) === -1) {
            root.renderQueue.push(id);
        }
        root.renderNext();
    }

    property var renderQueue: []
    property var forcedHookIds: []
    property bool renderingForceHook: false
    property string renderingId: ""
    property string renderingOutput: ""
    property string renderingHook: ""
    property bool renderingHookAsync: false
    property var _asyncHookQueues: ({})
    property var _asyncHookRunning: ({})
    property var _requiresProbeHandle: null
    // The current hook's Process, created per hook from hookProcessComponent.
    property var hookProcess: null
    // Diagnostic surface for the render queue: hookRunning distinguishes a
    // wedged hook (stuck true) from a spawn request that never landed.
    readonly property bool hookRunning: root.hookProcess !== null
    // The output FileView rebinds per template; its path-change load (or the
    // FileNotFound miss on first render) must settle before setText, or the
    // async load can race the write. Both asset views report readiness and
    // writeOutput fires once input text AND output path are settled.
    property bool outputReady: false
    property string pendingRendered: ""
    // The output view's content, captured when its settle event fires and
    // updated to the rendered text when a write completes. The identical-
    // render check reads this instead of calling FileView.text(): a text()
    // call in the settle window starts a second async read on the view, and
    // the following save disowns it — Quickshell 0.3.1 then drops the save
    // completion and the queue wedges.
    property string outputContent: ""

    function isCompositorSupported(template) {
        if (!template)
            return false;
        const required = String(template.compositor || "").trim();
        if (required === "")
            return true;
        const current = CompositorDriver.sessionCompositor;
        return current === "" || current === required;
    }

    function normalizeIds(idOrIds) {
        if (typeof idOrIds === "string") {
            const single = idOrIds.trim();
            return single !== "" ? [single] : [];
        }
        // QML Repeater proxies JS arrays as QVariantList/QJSValue where
        // Array.isArray() returns false even though .length is numeric.
        if (idOrIds && typeof idOrIds === "object" && typeof idOrIds.length === "number") {
            const out = [];
            for (let i = 0; i < idOrIds.length; i += 1) {
                const value = String(idOrIds[i] || "").trim();
                if (value !== "")
                    out.push(value);
            }
            return out;
        }
        return [];
    }

    function setTemplateEnabled(idOrIds, enabled) {
        const ids = root.normalizeIds(idOrIds);
        let anyChanged = false;
        for (const id of ids) {
            const changed = PersonalizationConfig.setMatugenTemplateEnabled(id, enabled);
            if (changed) {
                anyChanged = true;
                if (enabled)
                    root.renderTemplate(id);
            }
        }
        return anyChanged;
    }

    function retryTemplate(idOrIds) {
        const ids = root.normalizeIds(idOrIds);
        if (Object.keys(root.tokenColors).length === 0) {
            for (const id of ids) {
                if (PersonalizationConfig.isMatugenTemplateEnabled(id) && root.forcedHookIds.indexOf(id) === -1)
                    root.forcedHookIds.push(id);
            }
            ColorExtractionService.regenerateFromCurrentWallpaper();
            return;
        }
        for (const id of ids) {
            if (PersonalizationConfig.isMatugenTemplateEnabled(id))
                root.renderTemplate(id);
        }
    }

    function displayEntries() {
        const result = [];
        const groups = {};
        for (const t of root.templates) {
            const groupKey = String(t.group || "").trim();
            if (groupKey === "") {
                const renderErr = String(root.renderErrors[t.id] || "");
                const supported = root.isCompositorSupported(t);
                result.push({
                    "key": t.id,
                    "title": t.title || t.id,
                    "category": t.category || (t.origin === "user" ? "user" : "misc"),
                    "icon": t.icon || "palette",
                    "description": t.description || "",
                    "origin": t.origin,
                    "compositor": t.compositor || "",
                    "compositorSupported": supported,
                    "members": [t],
                    "memberIds": [t.id],
                    "valid": t.valid,
                    "error": t.error || "",
                    "renderError": renderErr,
                    "hasPostHook": !!t.hasPostHook,
                    "postHooks": t.postHook ? [t.postHook] : [],
                    "outputPaths": t.outputPath ? [t.outputPath] : [],
                    "primaryOutput": t.outputPath || ""
                });
                continue;
            }
            if (!groups[groupKey]) {
                const entry = {
                    "key": groupKey,
                    "title": t.title || groupKey,
                    "category": t.category || "misc",
                    "icon": t.icon || "palette",
                    "description": t.description || "",
                    "origin": t.origin,
                    "compositor": t.compositor || "",
                    "compositorSupported": root.isCompositorSupported(t),
                    "members": [],
                    "memberIds": [],
                    "valid": true,
                    "error": "",
                    "renderError": "",
                    "hasPostHook": false,
                    "postHooks": [],
                    "outputPaths": [],
                    "primaryOutput": ""
                };
                groups[groupKey] = entry;
                result.push(entry);
            }
            const g = groups[groupKey];
            g.members.push(t);
            g.memberIds.push(t.id);
            if (!t.valid) {
                g.valid = false;
                if (t.error && g.error.indexOf(t.error) === -1)
                    g.error = g.error ? (g.error + "; " + t.error) : t.error;
            }
            const memberErr = String(root.renderErrors[t.id] || "");
            if (memberErr !== "")
                g.renderError = g.renderError ? (g.renderError + "\n" + t.id + ": " + memberErr) : memberErr;
            if (t.hasPostHook) {
                g.hasPostHook = true;
                if (t.postHook && g.postHooks.indexOf(t.postHook) === -1)
                    g.postHooks.push(t.postHook);
            }
            if (t.outputPath && g.outputPaths.indexOf(t.outputPath) === -1) {
                g.outputPaths.push(t.outputPath);
                if (g.primaryOutput === "")
                    g.primaryOutput = t.outputPath;
            }
            if (!root.isCompositorSupported(t))
                g.compositorSupported = false;
        }
        return result;
    }

    function renderNext() {
        if (root.renderingId !== "" || root.renderQueue.length === 0) {
            return;
        }
        const id = root.renderQueue.shift();
        const forceHook = root.forcedHookIds.indexOf(id) !== -1;
        if (forceHook)
            root.forcedHookIds = root.forcedHookIds.filter(item => item !== id);
        const template = root.templateById(id);
        if (!template || !template.valid || !PersonalizationConfig.isMatugenTemplateEnabled(id)) {
            root.renderNext();
            return;
        }
        if (!root.isCompositorSupported(template)) {
            root.renderNext();
            return;
        }
        root.renderingForceHook = forceHook;
        if (!template.outputPath) {
            // A render with no destination would stall the queue silently;
            // surface it like any other per-template failure instead.
            root.renderingId = id;
            root.renderFailed("Template has no output path");
            return;
        }
        root.renderingId = id;
        root.renderingOutput = template.outputPath;
        root.renderingHook = template.postHook || "";
        root.renderingHookAsync = template.hookAsync === true;
        root.pendingRendered = "";
        const reqPath = String(template.requiresPath || "").trim();
        if (reqPath !== "") {
            root.watchStep("Requires check");
            root._requiresProbeHandle = CommandRunner.run(["test", "-e", reqPath], { timeoutMs: 3000 }, result => {
                if (root.renderingId !== id)
                    return;
                root._requiresProbeHandle = null;
                if (result.exitCode !== 0) {
                    LogService.info("template", "skipped " + id + " (missing requires_path: " + reqPath + ")");
                    root.renderDone();
                    return;
                }
                root._beginTemplateRead(template);
            });
            return;
        }
        root._beginTemplateRead(template);
    }

    function _beginTemplateRead(template) {
        root.watchStep("Template read");
        // Rebinding to the same path (repeat render of one template) starts no
        // new load, so the settle wait only applies to a real rebind.
        if (templateOutput.path === template.outputPath) {
            root.outputReady = true;
        } else {
            root.outputReady = false;
            templateOutput.path = template.outputPath;
        }
        if (templateInput.path === template.inputPath) {
            templateInput.reload();
        } else {
            templateInput.path = template.inputPath;
        }
    }

    FileView {
        id: templateInput

        path: ""
        watchChanges: false
        printErrors: false
        onLoaded: root.renderLoaded(templateInput.text())
        onLoadFailed: error => root.renderFailed("Unable to read template: " + FileViewError.toString(error))
    }

    function renderLoaded(text) {
        if (root.renderingId === "") {
            // Late completion of a step the watchdog already failed.
            return;
        }
        let rendered;
        try {
            rendered = TemplateExpr.render(root.renderingId, text, root.tokenColors, root.activeMode);
        } catch (e) {
            root.renderFailed(String(e));
            return;
        }
        if (rendered === "") {
            // An empty render would silently stall writeOutput's non-empty
            // gate; fail the template like any other render error instead.
            root.renderFailed("Template rendered an empty result");
            return;
        }
        root.pendingRendered = rendered;
        root.writeOutput();
    }

    FileView {
        id: templateOutput

        path: ""
        watchChanges: false
        atomicWrites: true
        // Synchronous saves: Quickshell 0.3.1 loses FileView operation
        // completions under rapid interleaved reads and writes on one view
        // (observed: async writers whose saved() never arrives), which would
        // wedge the queue. An inline save has no async completion to lose.
        blockWrites: true
        printErrors: false
        onLoaded: root.outputSettled()
        onLoadFailed: root.outputSettled()
        onSaved: root.renderSaved()
        onSaveFailed: error => root.renderFailed("Unable to write output: " + FileViewError.toString(error))
    }

    function outputSettled() {
        if (root.renderingId === "" || root.outputReady) {
            return;
        }
        // The settle handler runs right after the view's updateState, so this
        // text() is served from the loaded state and starts no new read.
        root.outputContent = templateOutput.text();
        root.outputReady = true;
        root.writeOutput();
    }

    function writeOutput() {
        if (!root.outputReady || root.pendingRendered === "" || root.renderingId === "") {
            return;
        }
        if (!root.renderingOutput) {
            root.renderFailed("Template has no output path");
            return;
        }
        if (root.outputContent === root.pendingRendered) {
            // Quickshell FileView.setText no-ops when the text equals the
            // loaded file content: nothing is written and onSaved never
            // fires. An unchanged render is still a completed render —
            // finish it here, or the queue stalls on this template forever
            if (root.renderingForceHook) {
                root.renderSaved();
                return;
            }
            root.renderUnchanged();
            return;
        }
        root.watchStep("Output write");
        templateOutput.setText(root.pendingRendered);
    }

    function renderUnchanged() {
        LogService.info("template", "unchanged " + root.renderingId + " → " + root.renderingOutput);
        root.renderDone();
    }

    function renderSaved() {
        const id = root.renderingId;
        const nextErrors = JSON.parse(JSON.stringify(root.renderErrors));
        delete nextErrors[id];
        root.renderErrors = nextErrors;
        root.outputContent = root.pendingRendered;
        LogService.info("template", "rendered " + id + " → " + root.renderingOutput);
        const hook = root.renderingHook;
        if (hook === "") {
            root.renderDone();
            return;
        }
        // Hooks come from the registry (builtin or user-managed); they run as
        // one argument to bash -c with the template directory injected, never
        // concatenated with other shell words. XDG_* values are the raw user
        // homes — Paths.cacheHome already carries the nyxuri suffix and the
        // vendored hooks append their own. A fresh Process per hook: a reused
        // instance was observed to silently drop a spawn request, and a lost
        // exit would freeze the queue exactly like the setText no-op. The
        // watchdog keeps that class of failure bounded either way.
        const inputDir = templateInput.path.substring(0, templateInput.path.lastIndexOf("/"));
        const hookEnv = {
            "TEMPLATE_DIR": inputDir,
            "SCRIPTS_DIR": Paths.scriptsDir,
            "NYXURI_ORIGINAL_CACHE_HOME": Paths.xdgCacheHome,
            "HOME": Paths.homeDir,
            "XDG_CONFIG_HOME": Paths.xdgConfigHome,
            "XDG_CACHE_HOME": Paths.xdgCacheHome
        };
        if (root.renderingHookAsync) {
            root._enqueueAsyncHook(id, hook, hookEnv);
            root.renderDone();
            return;
        }
        const process = hookProcessComponent.createObject(root);
        root.hookProcess = process;
        process.command = ["bash", "-c", hook];
        process.environment = hookEnv;
        root.watchStep("Hook");
        LogService.info("template", "hook: " + hook.substring(0, 80));
        process.running = true;
    }

    function _enqueueAsyncHook(id, hook, hookEnv) {
        const nextQueues = Object.assign({}, root._asyncHookQueues);
        const list = Array.isArray(nextQueues[id]) ? nextQueues[id].slice() : [];
        list.push({ hook: hook, env: hookEnv });
        nextQueues[id] = list;
        root._asyncHookQueues = nextQueues;
        root._drainAsyncHook(id);
    }

    function _drainAsyncHook(id) {
        if (root._asyncHookRunning[id])
            return;
        const list = root._asyncHookQueues[id];
        if (!Array.isArray(list) || list.length === 0)
            return;
        const item = list[0];
        const nextQueues = Object.assign({}, root._asyncHookQueues);
        nextQueues[id] = list.slice(1);
        root._asyncHookQueues = nextQueues;
        const nextRunning = Object.assign({}, root._asyncHookRunning);
        nextRunning[id] = true;
        root._asyncHookRunning = nextRunning;
        LogService.info("template", "async hook: " + item.hook.substring(0, 80));
        CommandRunner.run(["bash", "-c", item.hook], { environment: item.env, timeoutMs: 15000 }, result => {
            if (result.exitCode !== 0) {
                const errText = String(result.stderr || "").trim();
                const msg = errText !== "" ? ("Async hook failed (exit " + result.exitCode + "): " + errText) : ("Async hook failed with exit code " + result.exitCode);
                LogService.error("template", msg + " (" + id + ")");
            }
            const doneRunning = Object.assign({}, root._asyncHookRunning);
            delete doneRunning[id];
            root._asyncHookRunning = doneRunning;
            root._drainAsyncHook(id);
        });
    }

    function finishHook(failed, message) {
        stepWatchdog.stop();
        const process = root.hookProcess;
        if (process) {
            process.finished = true;
            process.running = false;
            process.destroy();
            root.hookProcess = null;
        }
        if (failed) {
            LogService.error("template", message + " (while running: " + root.renderingHook.substring(0, 80) + ")");
            root.renderFailed(message);
        } else {
            root.renderDone();
        }
    }

    Component {
        id: hookProcessComponent

        Process {
            property bool finished: false
            stderr: StdioCollector {
                id: hookStderr
            }

            onExited: exitCode => {
                if (this.finished)
                    return;
                const errText = hookStderr.text.trim();
                const msg = errText !== "" ? ("Hook failed (exit " + exitCode + "): " + errText) : ("Hook failed with exit code " + exitCode);
                root.finishHook(exitCode !== 0, msg);
            }
        }
    }

    // Bounds every async wait in the queue (template read, output settle,
    // hook run): a lost FileView or Process event degrades to a recorded
    // per-template failure instead of a permanently stuck renderingId, which
    // would silently swallow every later renderAll.
    property string watchStepLabel: ""
    Timer {
        id: stepWatchdog

        interval: 10000
        onTriggered: {
            const message = root.watchStepLabel + " timed out after 10 seconds";
            if (root.hookProcess)
                root.finishHook(true, message);
            else
                root.renderFailed(message);
        }
    }

    function watchStep(step) {
        root.watchStepLabel = step;
        stepWatchdog.restart();
    }

    function renderFailed(message) {
        const id = root.renderingId;
        const nextErrors = JSON.parse(JSON.stringify(root.renderErrors));
        nextErrors[id] = message;
        root.renderErrors = nextErrors;
        LogService.error("template", "render failed: " + id + " — " + message);
        root.renderDone();
    }

    function renderDone() {
        stepWatchdog.stop();
        root.renderingId = "";
        root.renderingOutput = "";
        root.renderingHook = "";
        root.renderingHookAsync = false;
        root.renderingForceHook = false;
        Qt.callLater(root.renderNext);
    }

    Connections {
        target: PersonalizationConfig
        function onSettingsLoaded() {
            if (root.ready)
                PersonalizationConfig.discoverMatugenTemplates(root.templates);
        }
        function onThemeModeChanged() {
            root.activeMode = PersonalizationConfig.themeMode === "light" ? "light" : "dark";
            root.renderAll();
        }
        function onTerminalColorsChanged() {
            modesFile.reload();
        }
        function onPureBlackDarkChanged() {
            modesFile.reload();
        }
    }

    Component.onCompleted: root.refresh()

    FileView {
        path: Paths.userMatugenDir + "/config.toml"
        watchChanges: true
        printErrors: false
        onFileChanged: refreshDebounce.restart()
    }
    Timer {
        id: refreshDebounce
        interval: 150
        onTriggered: root.refresh()
    }
    Process {
        id: listing
        command: ["bash", root.script, "list"]
        stdout: StdioCollector {
            id: listOutput
        }
        stderr: StdioCollector {
            id: listError
        }
        onExited: exitCode => {
            try {
                if (exitCode !== 0)
                    throw new Error(listError.text.trim() || I18n.tr("Unable to read template"));
                const result = JSON.parse(listOutput.text);
                if (!result || typeof result !== "object" || result.schemaVersion !== 1 || !Array.isArray(result.templates))
                    throw new Error(I18n.tr("Invalid template data"));
                if (JSON.stringify(result.templates) !== JSON.stringify(root.templates))
                    root.templates = result.templates;
                root.error = Array.isArray(result.errors) ? result.errors.join("\n") : "";
                root.ready = true;
                PersonalizationConfig.discoverMatugenTemplates(root.templates);
                // The palette-modes FileView usually loads before this listing
                // process exits; its renderAll was gated on ready and skipped.
                // Drive one pass now so a boot-time regeneration still renders.
                root.renderAll();
            } catch (e) {
                root.error = String(e);
            }
            if (root.pendingOperation) {
                const pending = root.pendingOperation;
                root.pendingOperation = null;
                root.runOperation(pending.name, pending.args);
            } else if (root.refreshPending) {
                Qt.callLater(root.refresh);
            }
        }
    }
    Process {
        id: mutation
        stdout: StdioCollector {
            id: mutationOutput
        }
        stderr: StdioCollector {
            id: mutationError
        }
        onExited: exitCode => {
            let ok = false;
            try {
                const result = JSON.parse(mutationOutput.text);
                if (result.schemaVersion !== 1)
                    throw new Error(I18n.tr("Invalid template data"));
                ok = exitCode === 0 && result.ok === true;
                root.operationError = ok ? "" : result.error || I18n.tr("Template operation failed");
            } catch (e) {
                root.operationError = mutationError.text.trim() || String(e);
            }
            if (root.operation === "validate") {
                root.validated(ok);
            } else if (ok && root.operation === "add") {
                // Existing saved choices are respected, including a restored ID.
                root.added(root.operationId);
            } else if (ok && root.operation === "remove") {
                root.templates = root.templates.filter(t => t.origin !== "user" || t.id !== root.operationId);
                if (!root.containsId(root.operationId))
                    PersonalizationConfig.removeMatugenTemplate(root.operationId);
                root.removed(root.operationId);
            }
            root.refresh();
        }
    }

    Component.onDestruction: {
        refreshDebounce.stop();
        if (listing)
            listing.running = false;
        if (mutation)
            mutation.running = false;
        if (root.hookProcess) {
            root.hookProcess.running = false;
            root.hookProcess.destroy();
            root.hookProcess = null;
        }
        stepWatchdog.stop();
    }
}
