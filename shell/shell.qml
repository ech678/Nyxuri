//@ pragma UseQApplication
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QT_WAYLAND_DISABLE_WINDOWDECORATION=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

// Pragmas must stay contiguous at the top of the file: a plain comment between
// two //@ lines ends the block and silently drops the rest. The wheel pragma
// matches end4-pC's feel; the dashboard's long lists and wallpaper grid crawl at
// Qt's default deceleration.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

import qs.commons
import qs.commons.cards
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.input
import qs.services.media
import qs.services.net
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.services.theme
import qs.services.cards
import qs.ui
import qs.ui.containers
import qs.ui.effects
import qs.ui.m3
import qs.ui.preferences

// ShellRoot — the Omarchy microkernel host skeleton (P0 / lain-connect).
// It owns assembly (slot Repeater), host-level intent sources (corner gestures),
// generic IPC surfaces (unit / shell / theme / shortcut-map / wallpaper) and
// lifecycle guards. Zero unit components are instantiated here by name: every
// unit loads through data-driven Loaders keyed by StateProjection.
ShellRoot {
    id: shellRoot

    LazyLoader {
        active: PluginRegistry.scanError !== "" && PluginRegistry.units.length === 0

        component: PanelWindow {
            id: pluginScanFallback

            visible: true
            screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
            color: "#121216"

            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            StyledText {
                anchors.centerIn: parent
                width: Math.min(parent.width - 96, 680)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: "#f4f4f8"
                font.pixelSize: M3Tokens.type.baseline.bodyLarge.size
                text: I18n.tr("Unable to scan plugins") + "\n" + PluginRegistry.scanError
            }

            Component.onCompleted: {
                ShellStartupService.recordRealFirstFrame("plugin-scan-error");
                ShellStartupService.recordFailure("plugin scan failed: " + PluginRegistry.scanError);
            }
        }
    }

    Item {
        id: root

        Component.onCompleted: {
            SpotlightCatalog.actionExecutor = ActionGateway.executeIntent;
            ActionGateway.registerIntentHandler("shortcut-map", action => {
                ShortcutMapService.open();
                return true;
            }, "shell");
            SpotlightCatalog.islandAvailable = Qt.binding(() => Boolean(ActionGateway.islandHost));
            // These services initialize themselves when their singleton is first
            // instantiated. Calling them here used to duplicate work: FontService
            // performed a second full font enumeration, I18nService reparsed its
            // catalog, SystemIdentityService re-entered its guarded probes, and
            // ThemeService reloaded the palette a second time. Keep the host's
            // completion path limited to wiring and stage markers; service-owned
            // initialization remains lazy and preserves the same public state.
            ShellStartupService.recordCoreReady();
            Qt.callLater(() => {
                ShellStartupService.recordFirstFrame();
                ShellStartupService.recordIpcReady();
                SuperKeyService.ensureStarted();
            });
        }

        Component.onDestruction: {
            healTimer.stop();
            releaseSuppressed.stop();
        }

        // Real first-frame probe: one-shot listener on the first window that
        // commits a frame. Only units whose entry root is itself a window
        // (exposes contentItem) can be watched from here; the legacy
        // Qt.callLater marker stays as the comparison baseline.
        function watchFirstFrame(item, source) {
            if (!item || !item.contentItem)
                return;
            const win = item.contentItem.Window.window;
            if (!win)
                return;
            const handler = () => {
                win.frameSwapped.disconnect(handler);
                ShellStartupService.recordRealFirstFrame(source);
            };
            win.frameSwapped.connect(handler);
        }

        // ------------------------------------------------------------- Slot assembly
        function slotActive(unit) {
            if (!StateProjection.isEnabledUnit(unit.unitId)) {
                return ActionGateway.unitProtected(unit.unitId);
            }
            // Compositor service plugins are mutually exclusive: only the plugin
            // matching the active session compositor instantiates; others stay cold.
            if (unit.category === "compositor" && unit.id !== CompositorDriver.sessionCompositor)
                return false;
            // Slot contract: the island owns popup:notification while the bar
            // unit is on and the island is a bar layout member (B9.3: layout
            // membership is the only truth, not the retired islandEnabled
            // key). D4g 批四: the rail island faces landed (批三), so the old
            // "vertical edge keeps the standalone host" exemption is gone —
            // DiNotifs serves the icon compact face on rails. The rule is
            // kind-keyed, so a third-party popup host yields exactly like the
            // first-party one (S1-3 seating rule).
            if (unit.kind === "popup:notification" && StateProjection.isEnabledUnit("shell.bar") && PersonalizationConfig.islandInLayout)
                return false;
            return true;
        }

        function slotFor(unitId, kind) {
            for (let i = 0; i < PluginRegistry.units.length; i++) {
                if (PluginRegistry.units[i].unitId === unitId
                    && (kind === undefined || PluginRegistry.units[i].kind === kind))
                    return slotRepeater.itemAt(i);
            }
            return null;
        }

        function dependencySettled(unit) {
            if (!PluginRegistry.dependenciesReady(unit.unitId))
                return false;
            const deps = Array.isArray(unit.dependencies) ? unit.dependencies : [];
            for (let d = 0; d < deps.length; d++) {
                const dep = String(deps[d] || "");
                let depUnit = null;
                for (let i = 0; i < PluginRegistry.units.length; i++) {
                    if (PluginRegistry.units[i].pluginId === dep) {
                        depUnit = PluginRegistry.units[i];
                        break;
                    }
                }
                if (depUnit === null)
                    continue;
                if (!StateProjection.isEnabledUnit(depUnit.unitId))
                    return false;
                if (!ShellStartupService.isUnitLoaded(depUnit.unitId))
                    return false;
            }
            return true;
        }

        Repeater {
            id: slotRepeater

            model: PluginRegistry.units

            delegate: Loader {
                id: delegate

                required property var modelData
                // Self-heal gate (Quickshell 0.3.2): a unit can fail its cold
                // compile and come up as a silent null item. The host retries
                // such units at most twice, then trips the circuit breaker
                // (`tripped = true`) until the ledger flips the unit
                // (unit-changed resets the counter and re-arms the heal timer).
                property bool suppressed: false
                property bool tripped: false
                property int failedHeals: 0
                property bool hotReloading: false
                property bool serviceRestarting: false
                property bool depsSettled: root.dependencySettled(modelData)

                active: StateProjection.primed && root.slotActive(modelData)
                    && depsSettled && !suppressed && !tripped
                    && !hotReloading && !serviceRestarting
                source: modelData.entryUrl
                    + (modelData.sourceRevision ? "?v=" + encodeURIComponent(modelData.sourceRevision) : "")
                onActiveChanged: {
                    ShellStartupService.updateQmlLoader(modelData.unitId, modelData.id, delegate);
                    root.armHealFor(delegate, modelData);
                }
                onStatusChanged: {
                    ShellStartupService.updateQmlLoader(modelData.unitId, modelData.id, delegate);
                    root.armHealFor(delegate, modelData);
                }
                onTrippedChanged: ShellStartupService.updateQmlLoader(modelData.unitId, modelData.id, delegate)
                onItemChanged: {
                    ShellStartupService.updateQmlLoader(modelData.unitId, modelData.id, delegate);
                    root.armHealFor(delegate, modelData);
                }
                Component.onCompleted: ShellStartupService.registerQmlLoader(modelData.unitId, modelData.id, delegate)
                Component.onDestruction: ShellStartupService.unregisterQmlLoader(modelData.unitId, modelData.id)
                onLoaded: {
                    failedHeals = 0;
                    tripped = false;
                    ShellStartupService.clearUnitTripped(modelData.unitId);
                    if (item) {
                        root.watchFirstFrame(item, modelData.id);
                    } else {
                        root.armHealFor(delegate, modelData);
                    }
                }
            }
        }

        Repeater {
            model: PluginRegistry.units.filter(unit => unit.kind === "service")

            delegate: ServiceHealth {
                required property var modelData

                unit: modelData
                host: root
            }
        }

        // Compile-failure self-heal: "the ledger says loaded but the item is
        // null" means the unit's QML died in compilation. Two bounded retry
        // passes (fresh compile, cache already cleared at launch); after the
        // second failure the unit stays dark — an unbounded retry would spam
        // the log every 4s forever. Every retry and the final give-up are logged
        // loudly. A later unit-changed (off → on) resets failedHeals and
        // re-arms the heal timer.
        readonly property int healPassLimit: 2
        property int _healPasses: 0

        function armHealFor(loader, unit) {
            if (!loader || !loader.active || !unit)
                return;
            if (loader.status === Loader.Loading)
                return;
            if (loader.status === Loader.Error || loader.item === null)
                healTimer.restart();
        }

        function noteUnitChanged() {
            _healPasses = 0;
            ShellStartupService.clearAllTrippedUnits();
            for (let i = 0; i < PluginRegistry.units.length; i++) {
                const loader = slotRepeater.itemAt(i);
                if (loader) {
                    loader.failedHeals = 0;
                    loader.tripped = false;
                }
            }
            healTimer.restart();
        }

        Timer {
            id: healTimer

            interval: 4000
            repeat: true
            running: false

            onTriggered: {
                root._healPasses += 1;
                let retried = 0;
                for (let i = 0; i < PluginRegistry.units.length; i++) {
                    const unit = PluginRegistry.units[i];
                    const loader = slotRepeater.itemAt(i);
                    if (!loader || loader.suppressed || loader.tripped)
                        continue;
                    if (!loader.active || !root.slotActive(unit) || loader.status === Loader.Loading || loader.item !== null)
                        continue;
                    if (loader.failedHeals >= root.healPassLimit)
                        continue; // given up — stays tripped until unit-changed
                    loader.failedHeals += 1;
                    if (loader.failedHeals >= root.healPassLimit) {
                        const reason = loader.status === Loader.Error ? "load-error" : "compiled-empty";
                        loader.tripped = true;
                        ShellStartupService.recordUnitTripped(unit.unitId, unit.kind, reason);
                        LogService.error("host", "unit " + unit.unitId + " tripped circuit breaker after " + root.healPassLimit + " heal passes (" + reason + "); toggle the unit to retry");
                    } else {
                        retried += 1;
                        LogService.error("host", "unit " + unit.unitId + " enabled but compiled empty — reloading (pass " + loader.failedHeals + "/" + root.healPassLimit + ")");
                        loader.suppressed = true;
                    }
                }
                if (retried > 0) {
                    releaseSuppressed.restart();
                } else {
                    stop();
                }
            }
        }

        Timer {
            id: releaseSuppressed

            interval: 250
            repeat: false
            onTriggered: {
                for (let i = 0; i < PluginRegistry.units.length; i++) {
                    const loader = slotRepeater.itemAt(i);
                    if (loader)
                        loader.suppressed = false;
                }
            }
        }

        // Host-level intent source (corner gestures translate to gateway intents)
        HotCorners {
            locked: ActionGateway.lockEngaged
            onTriggered: (action, screenName) => {
                if (action === "overview") {
                    WidgetState.closeAllPopups();
                    CompositorDriver.toggleOverview();
                    return;
                }
                if (action === "spread") {
                    WidgetState.closeAllPopups();
                    CompositorDriver.toggleSpreadOverview();
                    return;
                }
                const target = action.split(":");
                if (target.length === 2) {
                    if (CompositorDriver.inOverview)
                        CompositorDriver.toggleOverview();
                    ActionGateway.requestSidebarOpenOnScreen(target[0], target[1], screenName);
                }
            }
        }

        // Freeze file watching for the duration of the lock
        Binding {
            target: Quickshell
            property: "watchFiles"
            value: !ActionGateway.lockEngaged
        }

        Loader {
            active: ShortcutMapService.visible
            source: Qt.resolvedUrl("services/surfaces/ShortcutMap.qml")
            onLoaded: {
                if (item) {
                    item.targetScreen = ShortcutMapService.targetScreen;
                    if (item.dismissed)
                        item.dismissed.connect(ShortcutMapService.close);
                }
            }
        }

        // delivers `qs ipc call unit reload`): re-read the ledger, re-project.
        IpcHandler {
            target: "unit"

            function reload(): string {
                // Observable trace for the single event channel: a switch that
                // lands the ledger but never reaches this line is a delivery
                // bug, not a UI bug.
                LogService.info("units", "unit projection reload requested");
                StateProjection.reload();
                TemplateService.refresh();
                root.noteUnitChanged();
                return StateProjection.degraded ? "DEGRADED" : "OK";
            }
        }

        IpcHandler {
            target: "plugin"

            function rescan(): string {
                PluginRegistry.rescan();
                return "OK";
            }

            function revision(): string {
                return String(PluginRegistry.registryRevision);
            }
        }

        IpcHandler {
            target: "super-key"

            function down(): string {
                GlobalStates.superDown = true;
                return "DOWN";
            }

            function up(): string {
                GlobalStates.superDown = false;
                return "UP";
            }

            function state(): string {
                return GlobalStates.superDown ? "DOWN" : "UP";
            }
        }

        IpcHandler {
            target: "shortcut-map"

            function open(): void {
                ShortcutMapService.open();
            }

            function close(): void {
                ShortcutMapService.close();
            }

            function toggle(): void {
                ShortcutMapService.toggle();
            }
        }

        IpcHandler {
            target: "theme"

            function set(mode: string): string {
                if (mode !== "dark" && mode !== "light")
                    return "INVALID_MODE";
                ThemeService.setThemeMode(mode, true, "ipc");
                return "OK";
            }

            function toggle(): string {
                ThemeService.toggleThemeMode();
                return "OK";
            }

            function status(): string {
                return PersonalizationConfig.themeMode;
            }
        }

        IpcHandler {
            target: "shell"

            function status(): string {
                return JSON.stringify(ShellStartupService.startupMetrics());
            }

            function stage(): string {
                return ShellStartupService.currentStage;
            }

            function isReady(): bool {
                return ShellStartupService.currentStage === ShellStartupService.stageIpcReady || ShellStartupService.currentStage === ShellStartupService.stageReady;
            }

            function metrics(): string {
                return JSON.stringify(ShellStartupService.startupMetrics());
            }

            // Sanitized diagnostics (no env, no config contents, home paths masked)
            function diagnostics(): string {
                try {
                    const payload = ShellDiagnosticsService.diagnosticsJson();
                    return typeof payload === "string" && payload.length > 0 ? payload : JSON.stringify({
                        status: "unavailable",
                        reason: "diagnostics payload empty"
                    });
                } catch (err) {
                    return JSON.stringify({
                        status: "unavailable",
                        reason: "diagnostics failed: " + String(err)
                    });
                }
            }

            // Structured session log (LogService ring)
            function log(): string {
                return LogService.text();
            }
        }

        // Wallpaper capability IPC stays host-level on purpose: the unit switch
        // owns the wallpaper visual, while set/random/cycle remain meaningful
        // against the wallpaper state (and the theme pipeline reads it).
        IpcHandler {
            target: "wallpaper"

            function set(path: string): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.setWallpaper(path || "", "") ? "OK" : "INVALID") : "NOT_AVAILABLE";
            }

            function setForScreen(path: string, screenName: string): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.setWallpaper(path || "", screenName || "") ? "OK" : "INVALID") : "NOT_AVAILABLE";
            }

            function clear(): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.clearWallpaper("") ? "OK" : "INVALID") : "NOT_AVAILABLE";
            }

            function clearForScreen(screenName: string): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.clearWallpaper(screenName || "") ? "OK" : "INVALID") : "NOT_AVAILABLE";
            }

            function previous(): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.cyclePrevious() ? "OK" : "PENDING") : "NOT_AVAILABLE";
            }

            function next(): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.cycleNext() ? "OK" : "PENDING") : "NOT_AVAILABLE";
            }

            function random(): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.cycleRandom() ? "OK" : "PENDING") : "NOT_AVAILABLE";
            }

            function setFolder(path: string): string {
                const host = ActionGateway.wallpaperHost;
                return host ? (host.setWallpaperFolder(path || "") ? "OK" : "INVALID") : "NOT_AVAILABLE";
            }
        }
    }
}
