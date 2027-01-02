pragma Singleton
pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import "../commons/lib/SpotlightAppOrder.js" as AppOrder
import Quickshell
import Quickshell.Io
import qs.commons
import "../commons/lib/SpotlightSearch.js" as SpotlightSearch
import "../commons/i18n/Languages.js" as Languages
import qs.commons.i18n
import "UiPreferencesMath.js" as PrefsMath

Singleton {
    id: root

    readonly property string configDir: Paths.configHome
    readonly property string filePath: ConfigService.filePath
    readonly property bool storeReady: ConfigService.storeReady
    property string launcherStyle: "spotlight"
    property string spotlightSearchEngine: "google"
    readonly property var searchEngines: SpotlightSearch.engines
    property string spotlightAppOrder: "name"
    property string spotlightAppStyle: "list"
    property string spotlightClipboardStyle: "notes"
    property string clipboardAutoPasteMode: "auto"
    property string clipboardOrderOnUse: "keep"
    property bool dndEnabled: SessionState.dndEnabled
    property bool darkMode: PersonalizationConfig.themeMode === "dark"

    Connections {
        target: SessionState
        function onDndEnabledChanged() {
            root.dndEnabled = SessionState.dndEnabled;
        }
        function onControlPlaneResourceSamplingChanged() {
            root.controlPlaneResourceSampling = SessionState.controlPlaneResourceSampling;
        }
        function onDrawerGridLayoutChanged() {
            root.drawerGridLayout = SessionState.drawerGridLayout;
        }
        function onSystemCardsChanged() {
            root.systemCards = SessionState.systemCards;
        }
    }

    Connections {
        target: PersonalizationConfig

        function onThemeModeChanged() {
            root.darkMode = PersonalizationConfig.themeMode === "dark";
        }
    }

    // Emitted when the system scheme poller observes an out-of-band mode
    // change (nyxuri theme CLI without shell IPC). ThemeService closes the
    // loop into PersonalizationConfig.themeMode; same-value emissions no-op
    // there, so our own writes never loop back.
    signal systemThemeModeObserved(string mode)
    property string language: root.systemLanguage
    property string weatherTemperatureUnit: "celsius"
    property string weatherLocationMode: "auto"
    property real weatherManualLatitude: 0.0
    property real weatherManualLongitude: 0.0
    property string weatherManualLocationName: ""
    property string systemTemperatureUnit: "celsius"
    property string systemMonitorGpuId: "auto"
    property string systemMonitorDiskDevice: ""
    property string systemMonitorNetworkInterface: ""
    property string storageCapacityDiskDevice: "follow-io"
    property int systemMonitorIntervalMs: 2000
    // R11 control-plane self sampling. Default off: persisted in SessionState.
    property bool controlPlaneResourceSampling: SessionState.controlPlaneResourceSampling
    property bool useTwelveHourClock: true
    property string sidebarClockStyle: "digital"
    property int sidebarCookieSides: 14
    property bool sidebarCookieConstantlyRotate: true
    property bool sidebarCookieHourMarks: false
    property bool sidebarCookieTimeIndicators: true
    property string sidebarCookieDialStyle: "full"
    property string sidebarCookieHourHandStyle: "fill"
    property string sidebarCookieMinuteHandStyle: "medium"
    property string sidebarCookieSecondHandStyle: "dot"
    property string sidebarCookieDateStyle: "bubble"
    property bool preferencesReady: false
    property bool _systemThemePollingRequested: false
    property bool savePending: false
    property var pendingExport: null
    property var baselineExport: null
    property bool systemThemeWriteQueued: false
    property bool requestedDarkMode: PersonalizationConfig.themeMode === "dark"
    property bool _lastSyncedDarkMode: PersonalizationConfig.themeMode === "dark"
    property bool _systemThemeWritePendingAck: false
    property bool startupAligned: false
    property string systemThemeLastError: ""
    property bool _systemThemeWriterStarted: false
    property var drawerGridLayout: SessionState.drawerGridLayout
    property var systemCards: SessionState.systemCards
    readonly property string defaultRecordingVideoDirectory: root.standardDirectory(StandardPaths.MoviesLocation, "Videos") + "/Recordings"
    readonly property string defaultRecordingGifDirectory: root.standardDirectory(StandardPaths.PicturesLocation, "Pictures") + "/GIFs"
    readonly property string defaultRecordingMicrophoneDirectory: root.standardDirectory(StandardPaths.MusicLocation, "Music") + "/Recordings/Microphone"
    readonly property string defaultRecordingSystemAudioDirectory: root.standardDirectory(StandardPaths.MusicLocation, "Music") + "/Recordings/System"
    property string recordingVideoDirectory: defaultRecordingVideoDirectory
    property string recordingGifDirectory: defaultRecordingGifDirectory
    property string recordingMicrophoneDirectory: defaultRecordingMicrophoneDirectory
    property string recordingSystemAudioDirectory: defaultRecordingSystemAudioDirectory

    function normalizedLanguage(value) {
        return Languages.normalizeLanguage(value);
    }

    readonly property string systemLanguage: Languages.normalizeLanguage(Quickshell.env("LANG") || Quickshell.env("LC_ALL") || "")

    function setLauncherStyle(value) {
        const normalized = root.allowedValue(value, ["spotlight", "edge"], "spotlight");
        if (root.launcherStyle === normalized)
            return;
        root.launcherStyle = normalized;
        root.save();
    }

    function setSpotlightSearchEngine(value) {
        const normalized = SpotlightSearch.normalizedEngine(value);
        if (root.spotlightSearchEngine === normalized)
            return;

        root.spotlightSearchEngine = normalized;
        root.save();
    }

    function setSpotlightAppOrder(value) {
        const normalized = AppOrder.normalizedOrder(value);
        if (root.spotlightAppOrder === normalized)
            return;
        root.spotlightAppOrder = normalized;
        root.save();
    }

    function setSpotlightAppStyle(value) {
        const normalized = root.allowedValue(value, ["list", "grid"], "list");
        if (root.spotlightAppStyle === normalized)
            return;

        root.spotlightAppStyle = normalized;
        root.save();
    }

    function setSpotlightClipboardStyle(value) {
        const normalized = root.allowedValue(value, ["notes", "details", "default"], "notes");
        if (root.spotlightClipboardStyle === normalized)
            return;
        root.spotlightClipboardStyle = normalized;
        root.save();
    }

    function setClipboardAutoPasteMode(value) {
        const normalized = root.allowedValue(value, ["auto", "ctrl_v", "ctrl_shift_v", "shift_insert"], "auto");
        if (root.clipboardAutoPasteMode === normalized)
            return;
        root.clipboardAutoPasteMode = normalized;
        root.save();
    }

    function setClipboardOrderOnUse(value) {
        const normalized = root.allowedValue(value, ["keep", "promote"], "keep");
        if (root.clipboardOrderOnUse === normalized)
            return;
        root.clipboardOrderOnUse = normalized;
        root.save();
    }

    function setDndEnabled(value) {
        const next = !!value;
        root.dndEnabled = next;
        SessionState.setDndEnabled(next);
    }

    function toggleDnd() {
        root.setDndEnabled(!root.dndEnabled);
    }

    function setLanguage(value) {
        const normalized = root.normalizedLanguage(value);
        if (root.language === normalized)
            return;

        root.language = normalized;
        root.save();
    }

    function normalizedTemperatureUnit(value) {
        return String(value || "").toLowerCase() === "fahrenheit" ? "fahrenheit" : "celsius";
    }

    function setWeatherTemperatureUnit(value) {
        const normalized = root.normalizedTemperatureUnit(value);
        if (root.weatherTemperatureUnit === normalized)
            return;

        root.weatherTemperatureUnit = normalized;
        root.save();
    }

    function normalizedWeatherLocationMode(value) {
        return String(value || "").toLowerCase() === "manual" ? "manual" : "auto";
    }

    function setWeatherManualLocation(lat, lon, name) {
        const latNum = Number(lat);
        const lonNum = Number(lon);
        if (!isFinite(latNum) || !isFinite(lonNum) || latNum < -90 || latNum > 90 || lonNum < -180 || lonNum > 180)
            return false;

        const cleanName = String(name || "").trim() || (latNum.toFixed(4) + ", " + lonNum.toFixed(4));
        if (root.weatherLocationMode === "manual" && Math.abs(root.weatherManualLatitude - latNum) < 1e-6 && Math.abs(root.weatherManualLongitude - lonNum) < 1e-6 && root.weatherManualLocationName === cleanName)
            return true;

        root.weatherLocationMode = "manual";
        root.weatherManualLatitude = latNum;
        root.weatherManualLongitude = lonNum;
        root.weatherManualLocationName = cleanName;
        root.save();
        return true;
    }

    function clearWeatherManualLocation() {
        if (root.weatherLocationMode === "auto" && root.weatherManualLatitude === 0.0 && root.weatherManualLongitude === 0.0 && root.weatherManualLocationName === "")
            return true;

        root.weatherLocationMode = "auto";
        root.weatherManualLatitude = 0.0;
        root.weatherManualLongitude = 0.0;
        root.weatherManualLocationName = "";
        root.save();
        return true;
    }

    function setSystemTemperatureUnit(value) {
        const normalized = root.normalizedTemperatureUnit(value);
        if (root.systemTemperatureUnit === normalized)
            return;

        root.systemTemperatureUnit = normalized;
        root.save();
    }

    function normalizedSystemMonitorGpuId(value) { return PrefsMath.normalizedSystemMonitorGpuId(value); }

    function setSystemMonitorGpuId(value) {
        const normalized = root.normalizedSystemMonitorGpuId(value);
        if (root.systemMonitorGpuId === normalized)
            return;

        root.systemMonitorGpuId = normalized;
        root.save();
    }

    function normalizedDiskDevice(value, fallback) { return PrefsMath.normalizedDiskDevice(value, fallback); }

    function setSystemMonitorDiskDevice(value) {
        const normalized = root.normalizedDiskDevice(value, "");
        if (root.systemMonitorDiskDevice === normalized)
            return;

        root.systemMonitorDiskDevice = normalized;
        root.save();
    }

    function setSystemMonitorNetworkInterface(value) {
        const normalized = String(value || "").trim();
        if (root.systemMonitorNetworkInterface === normalized)
            return;

        root.systemMonitorNetworkInterface = normalized;
        root.save();
    }

    function setStorageCapacityDiskDevice(value) {
        const normalized = root.normalizedDiskDevice(value, "follow-io");
        if (root.storageCapacityDiskDevice === normalized)
            return;

        root.storageCapacityDiskDevice = normalized;
        root.save();
    }

    function normalizedSystemMonitorIntervalMs(value) { return PrefsMath.normalizedSystemMonitorIntervalMs(value); }

    function setSystemMonitorIntervalMs(value) {
        const normalized = root.normalizedSystemMonitorIntervalMs(value);
        if (normalized < 0 || root.systemMonitorIntervalMs === normalized)
            return;

        root.systemMonitorIntervalMs = normalized;
        root.save();
    }

    function setUseTwelveHourClock(value) {
        const enabled = !!value;
        if (root.useTwelveHourClock === enabled)
            return;

        root.useTwelveHourClock = enabled;
        root.save();
    }

    function setControlPlaneResourceSampling(value) {
        const enabled = value === true;
        if (root.controlPlaneResourceSampling === enabled)
            return;

        root.controlPlaneResourceSampling = enabled;
        SessionState.setControlPlaneResourceSampling(enabled);
    }

    function allowedValue(value, allowed, fallback) { return PrefsMath.allowedValue(value, allowed, fallback); }

    function setSidebarClockStyle(value) {
        const normalized = root.allowedValue(value, ["digital", "cookie"], "digital");
        if (root.sidebarClockStyle === normalized)
            return;

        root.sidebarClockStyle = normalized;
        root.save();
    }

    function setSidebarCookieSides(value) {
        const normalized = Math.max(0, Math.min(40, Math.round(Number(value) || 0)));
        if (root.sidebarCookieSides === normalized)
            return;

        root.sidebarCookieSides = normalized;
        root.save();
    }

    function setSidebarCookieConstantlyRotate(value) {
        root.sidebarCookieConstantlyRotate = !!value;
        root.save();
    }

    function setSidebarCookieHourMarks(value) {
        root.sidebarCookieHourMarks = !!value;
        root.save();
    }

    function setSidebarCookieTimeIndicators(value) {
        root.sidebarCookieTimeIndicators = !!value;
        root.save();
    }

    function setSidebarCookieDialStyle(value) {
        root.sidebarCookieDialStyle = root.allowedValue(value, ["none", "dots", "full", "numbers"], "full");
        if (root.sidebarCookieDialStyle !== "dots" && root.sidebarCookieDialStyle !== "full")
            root.sidebarCookieHourMarks = false;

        if (root.sidebarCookieDialStyle === "numbers")
            root.sidebarCookieTimeIndicators = false;

        root.save();
    }

    function setSidebarCookieHourHandStyle(value) {
        root.sidebarCookieHourHandStyle = root.allowedValue(value, ["hide", "classic", "hollow", "fill"], "fill");
        root.save();
    }

    function setSidebarCookieMinuteHandStyle(value) {
        root.sidebarCookieMinuteHandStyle = root.allowedValue(value, ["hide", "classic", "thin", "medium", "bold"], "medium");
        root.save();
    }

    function setSidebarCookieSecondHandStyle(value) {
        root.sidebarCookieSecondHandStyle = root.allowedValue(value, ["hide", "classic", "line", "dot"], "dot");
        root.save();
    }

    function setSidebarCookieDateStyle(value) {
        root.sidebarCookieDateStyle = root.allowedValue(value, ["hide", "bubble", "border", "rect"], "bubble");
        root.save();
    }

    function convertedTemperature(value, unit) {
        const numberValue = Number(value);
        if (!isFinite(numberValue))
            return NaN;

        return root.normalizedTemperatureUnit(unit) === "fahrenheit" ? numberValue * 9 / 5 + 32 : numberValue;
    }

    function weatherTemperature(value) {
        return root.convertedTemperature(value, root.weatherTemperatureUnit);
    }

    function systemTemperature(value) {
        return root.convertedTemperature(value, root.systemTemperatureUnit);
    }

    function weatherTemperatureSymbol() {
        return root.weatherTemperatureUnit === "fahrenheit" ? "°F" : "°C";
    }

    function systemTemperatureSymbol() {
        return root.systemTemperatureUnit === "fahrenheit" ? "°F" : "°C";
    }

    function shortTime(value) {
        return Qt.formatDateTime(value, root.useTwelveHourClock ? "hh:mm AP" : "HH:mm");
    }

    function hourTime(value) {
        return Qt.formatDateTime(value, root.useTwelveHourClock ? "hh AP" : "HH:00");
    }

    function setDarkMode(value) {
        const enabled = !!value;
        root.darkMode = enabled;
        root.requestedDarkMode = enabled;
        root._systemThemeWritePendingAck = true;
        root.save();
        root.systemThemeWriteQueued = true;
        themePoller.running = false;
        root.writeSystemColorScheme();
    }

    function startSystemThemePolling() {
        root._systemThemePollingRequested = true;
        root._startSystemThemePollingIfReady();
    }

    function _startSystemThemePollingIfReady() {
        if (!root._systemThemePollingRequested || !root.preferencesReady)
            return;
        root._systemThemePollingRequested = false;
        themePollTimer.start();
        themePoller.running = true;
    }

    onPreferencesReadyChanged: root._startSystemThemePollingIfReady()

    function writeSystemColorScheme() {
        if (systemThemeWriter.running) {
            root.systemThemeWriteQueued = true;
            return;
        }
        root.systemThemeWriteQueued = false;
        root.systemThemeLastError = "";
        root._systemThemeWriterStarted = false;
        systemThemeWriter.command = [Paths.binHome + "/nyxuri", "theme", root.requestedDarkMode ? "dark" : "light"];
        systemThemeWriter.running = true;
        systemThemeWriterSpawnWatch.restart();
    }

    // Publish both documents before scheduling their single durable write in SessionState.
    function setCardLayouts(cards, layout) {
        const nextCards = JSON.parse(JSON.stringify(cards));
        const nextLayout = JSON.parse(JSON.stringify(layout));
        root.systemCards = nextCards;
        root.drawerGridLayout = nextLayout;
        SessionState.setCardLayouts(nextCards, nextLayout);
    }

    function normalizedLocalPath(value) {
        let path = String(value || "").trim();
        if (path.startsWith("file://")) {
            try {
                path = decodeURIComponent(path.substring(7));
            } catch (error) {
                path = path.substring(7);
            }
        }
        if (!path.startsWith("/"))
            return "";

        return path === "/" ? path : path.replace(/\/+$/, "");
    }

    function standardDirectory(location, fallbackName) {
        const standardPath = root.normalizedLocalPath(StandardPaths.writableLocation(location));
        if (standardPath !== "")
            return standardPath;

        const homePath = root.normalizedLocalPath(StandardPaths.writableLocation(StandardPaths.HomeLocation));
        return homePath === "" ? "/" + fallbackName : homePath + "/" + fallbackName;
    }

    function normalizedRecordingDirectory(value, fallback) {
        const normalized = root.normalizedLocalPath(value);
        return normalized === "" ? fallback : normalized;
    }

    function setRecordingDirectory(key, value) {
        const fallbacks = {
            "recordingVideoDirectory": root.defaultRecordingVideoDirectory,
            "recordingGifDirectory": root.defaultRecordingGifDirectory,
            "recordingMicrophoneDirectory": root.defaultRecordingMicrophoneDirectory,
            "recordingSystemAudioDirectory": root.defaultRecordingSystemAudioDirectory
        };
        if (!(key in fallbacks))
            return false;

        const normalized = root.normalizedRecordingDirectory(value, fallbacks[key]);
        if (root[key] === normalized)
            return true;

        root[key] = normalized;
        root.save();
        return true;
    }

    function exportPreferences() {
        return {
            language: root.language,
            weatherTemperatureUnit: root.weatherTemperatureUnit,
            weatherLocationMode: root.weatherLocationMode,
            weatherManualLatitude: root.weatherManualLatitude,
            weatherManualLongitude: root.weatherManualLongitude,
            weatherManualLocationName: root.weatherManualLocationName,
            systemTemperatureUnit: root.systemTemperatureUnit,
            launcherStyle: root.launcherStyle,
            spotlightSearchEngine: root.spotlightSearchEngine,
            spotlightAppStyle: root.spotlightAppStyle,
            spotlightAppOrder: root.spotlightAppOrder,
            spotlightClipboardStyle: root.spotlightClipboardStyle,
            clipboardAutoPasteMode: root.clipboardAutoPasteMode,
            clipboardOrderOnUse: root.clipboardOrderOnUse,
            systemMonitorGpuId: root.systemMonitorGpuId,
            systemMonitorDiskDevice: root.systemMonitorDiskDevice,
            systemMonitorNetworkInterface: root.systemMonitorNetworkInterface,
            storageCapacityDiskDevice: root.storageCapacityDiskDevice,
            systemMonitorIntervalMs: root.systemMonitorIntervalMs,
            useTwelveHourClock: root.useTwelveHourClock,
            sidebarClockStyle: root.sidebarClockStyle,
            sidebarCookieSides: root.sidebarCookieSides,
            sidebarCookieConstantlyRotate: root.sidebarCookieConstantlyRotate,
            sidebarCookieHourMarks: root.sidebarCookieHourMarks,
            sidebarCookieTimeIndicators: root.sidebarCookieTimeIndicators,
            sidebarCookieDialStyle: root.sidebarCookieDialStyle,
            sidebarCookieHourHandStyle: root.sidebarCookieHourHandStyle,
            sidebarCookieMinuteHandStyle: root.sidebarCookieMinuteHandStyle,
            sidebarCookieSecondHandStyle: root.sidebarCookieSecondHandStyle,
            sidebarCookieDateStyle: root.sidebarCookieDateStyle,
            recordingVideoDirectory: root.recordingVideoDirectory,
            recordingGifDirectory: root.recordingGifDirectory,
            recordingMicrophoneDirectory: root.recordingMicrophoneDirectory,
            recordingSystemAudioDirectory: root.recordingSystemAudioDirectory
        };
    }

    function save() {
        const snapshot = root.exportPreferences();
        if (!root.storeReady) {
            root.savePending = true;
            root.pendingExport = snapshot;
            return;
        }
        root.savePending = false;
        root.pendingExport = null;
        ConfigService.updateSection("preferences", snapshot);
    }

    function mergeDirty(target, baseline, pending) {
        const merged = Object.assign({}, target && typeof target === "object" ? target : {});
        const base = baseline && typeof baseline === "object" ? baseline : {};
        for (const key in pending) {
            if (JSON.stringify(pending[key]) !== JSON.stringify(base[key]))
                merged[key] = pending[key];
        }
        return merged;
    }

    function loadFromObject(parsed) {
        if (!parsed || typeof parsed !== "object")
            return;

        root.language = root.normalizedLanguage(parsed.language || root.systemLanguage);
        root.weatherTemperatureUnit = root.normalizedTemperatureUnit(parsed.weatherTemperatureUnit);
        const parsedMode = root.normalizedWeatherLocationMode(parsed.weatherLocationMode);
        const parsedLat = Number(parsed.weatherManualLatitude);
        const parsedLon = Number(parsed.weatherManualLongitude);
        if (parsedMode === "manual" && isFinite(parsedLat) && isFinite(parsedLon) && parsedLat >= -90 && parsedLat <= 90 && parsedLon >= -180 && parsedLon <= 180) {
            root.weatherLocationMode = "manual";
            root.weatherManualLatitude = parsedLat;
            root.weatherManualLongitude = parsedLon;
            root.weatherManualLocationName = String(parsed.weatherManualLocationName || "").trim();
        } else {
            root.weatherLocationMode = "auto";
            root.weatherManualLatitude = 0.0;
            root.weatherManualLongitude = 0.0;
            root.weatherManualLocationName = "";
        }
        root.systemTemperatureUnit = root.normalizedTemperatureUnit(parsed.systemTemperatureUnit);
        root.spotlightClipboardStyle = root.allowedValue(parsed.spotlightClipboardStyle, ["notes", "details", "default"], "notes");
        root.clipboardAutoPasteMode = root.allowedValue(parsed.clipboardAutoPasteMode, ["auto", "ctrl_v", "ctrl_shift_v", "shift_insert"], "auto");
        root.clipboardOrderOnUse = root.allowedValue(parsed.clipboardOrderOnUse, ["keep", "promote"], "keep");
        root.launcherStyle = root.allowedValue(parsed.launcherStyle, ["spotlight", "edge"], "spotlight");
        root.spotlightSearchEngine = SpotlightSearch.normalizedEngine(parsed.spotlightSearchEngine);
        root.spotlightAppOrder = AppOrder.normalizedOrder(parsed.spotlightAppOrder);
        root.spotlightAppStyle = root.allowedValue(parsed.spotlightAppStyle, ["list", "grid"], "list");
        root.systemMonitorGpuId = root.normalizedSystemMonitorGpuId(parsed.systemMonitorGpuId);
        root.systemMonitorDiskDevice = root.normalizedDiskDevice(parsed.systemMonitorDiskDevice, "");
        root.systemMonitorNetworkInterface = String(parsed.systemMonitorNetworkInterface || "").trim();
        root.storageCapacityDiskDevice = root.normalizedDiskDevice(parsed.storageCapacityDiskDevice, "follow-io");
        const monitorInterval = root.normalizedSystemMonitorIntervalMs(parsed.systemMonitorIntervalMs === undefined ? 2000 : parsed.systemMonitorIntervalMs);
        root.systemMonitorIntervalMs = monitorInterval < 0 ? 2000 : monitorInterval;
        root.useTwelveHourClock = typeof parsed.useTwelveHourClock === "boolean" ? parsed.useTwelveHourClock : true;
        root.sidebarClockStyle = root.allowedValue(parsed.sidebarClockStyle, ["digital", "cookie"], "digital");
        root.sidebarCookieSides = Math.max(0, Math.min(40, Math.round(Number(parsed.sidebarCookieSides === undefined ? 14 : parsed.sidebarCookieSides) || 0)));
        root.sidebarCookieConstantlyRotate = parsed.sidebarCookieConstantlyRotate === undefined ? true : !!parsed.sidebarCookieConstantlyRotate;
        root.sidebarCookieHourMarks = !!parsed.sidebarCookieHourMarks;
        root.sidebarCookieTimeIndicators = parsed.sidebarCookieTimeIndicators === undefined ? true : !!parsed.sidebarCookieTimeIndicators;
        root.sidebarCookieDialStyle = root.allowedValue(parsed.sidebarCookieDialStyle, ["none", "dots", "full", "numbers"], "full");
        root.sidebarCookieHourHandStyle = root.allowedValue(parsed.sidebarCookieHourHandStyle, ["hide", "classic", "hollow", "fill"], "fill");
        root.sidebarCookieMinuteHandStyle = root.allowedValue(parsed.sidebarCookieMinuteHandStyle, ["hide", "classic", "thin", "medium", "bold"], "medium");
        root.sidebarCookieSecondHandStyle = root.allowedValue(parsed.sidebarCookieSecondHandStyle, ["hide", "classic", "line", "dot"], "dot");
        root.sidebarCookieDateStyle = root.allowedValue(parsed.sidebarCookieDateStyle, ["hide", "bubble", "border", "rect"], "bubble");
        if (root.sidebarCookieDialStyle !== "dots" && root.sidebarCookieDialStyle !== "full")
            root.sidebarCookieHourMarks = false;

        if (root.sidebarCookieDialStyle === "numbers")
            root.sidebarCookieTimeIndicators = false;

        root.recordingVideoDirectory = root.normalizedRecordingDirectory(parsed.recordingVideoDirectory, root.defaultRecordingVideoDirectory);
        root.recordingGifDirectory = root.normalizedRecordingDirectory(parsed.recordingGifDirectory, root.defaultRecordingGifDirectory);
        root.recordingMicrophoneDirectory = root.normalizedRecordingDirectory(parsed.recordingMicrophoneDirectory, root.defaultRecordingMicrophoneDirectory);
        root.recordingSystemAudioDirectory = root.normalizedRecordingDirectory(parsed.recordingSystemAudioDirectory, root.defaultRecordingSystemAudioDirectory);
    }

    function loadFromConfigStore() {
        const prefData = ConfigService.getSection("preferences", null);
        const loaded = prefData && typeof prefData === "object" ? prefData : {};
        if (root.pendingExport) {
            const pending = root.pendingExport;
            const baseline = root.baselineExport;
            root.pendingExport = null;
            root.baselineExport = null;
            root.savePending = false;
            root.loadFromObject(root.mergeDirty(loaded, baseline, pending));
            root.preferencesReady = true;
            root.save();
            return;
        }
        root.loadFromObject(loaded);
        root.preferencesReady = true;
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root.loadFromConfigStore();
        }
        function onSectionChanged(path, data) {
            if (path === "preferences")
                root.loadFromConfigStore();
        }
    }

    Component.onCompleted: {
        root.baselineExport = root.exportPreferences();
        root.startSystemThemePolling();
        if (ConfigService.storeReady)
            root.loadFromConfigStore();
    }

    Process {
        id: themePoller

        command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                if (systemThemeWriter.running || root.systemThemeWriteQueued)
                    return;
                const observed = this.text.toLowerCase();
                const prefersDark = observed.includes("prefer-dark");
                const prefersLight = observed.includes("prefer-light");
                if (!prefersDark && !prefersLight)
                    return;
                if (!root.startupAligned) {
                    if (!PersonalizationConfig.loaded)
                        return;
                    root.startupAligned = true;
                    const userDark = PersonalizationConfig.themeMode === "dark";
                    root.requestedDarkMode = userDark;
                    if (userDark !== prefersDark) {
                        LogService.info("theme", "startup align system scheme: " + (prefersDark ? "dark" : "light") + " -> " + (userDark ? "dark" : "light"));
                        root.setDarkMode(userDark);
                        return;
                    }
                    root._lastSyncedDarkMode = prefersDark;
                    root._systemThemeWritePendingAck = false;
                }
                if (prefersDark !== root.requestedDarkMode) {
                    if (systemThemeWriter.running || root._systemThemeWritePendingAck) {
                        LogService.info("theme", "ignoring stale system scheme " + (prefersDark ? "dark" : "light") + " while awaiting " + (root.requestedDarkMode ? "dark" : "light"));
                        return;
                    }
                    root.systemThemeLastError = "";
                }
                const observedMode = prefersDark ? "dark" : "light";
                if (prefersDark !== root._lastSyncedDarkMode || root.darkMode !== prefersDark)
                    LogService.info("theme", "system scheme observed: " + observedMode + " (requested=" + (root.requestedDarkMode ? "dark" : "light") + ")");
                root._lastSyncedDarkMode = prefersDark;
                root.requestedDarkMode = prefersDark;
                root._systemThemeWritePendingAck = false;
                root.darkMode = prefersDark;
                root.systemThemeModeObserved(observedMode);
            }
        }
        onExited: exitCode => {
            if (exitCode === 0)
                return;
            root.systemThemeLastError = I18n.tr("Unable to sync the system color scheme");
        }
    }

    Process {
        id: systemThemeWriter

        // The spawning shell already applied the mode in-process; the CLI
        // must not IPC back into us (a guaranteed same-value no-op).
        environment: ({
                "NYXURI_THEME_SOURCE": "shell"
            })

        onStarted: root._systemThemeWriterStarted = true
        onExited: exitCode => {
            systemThemeWriterSpawnWatch.stop();
            if (exitCode !== 0) {
                root.systemThemeLastError = systemThemeWriteError.text.trim() || I18n.tr("Unable to sync the system color scheme");
                console.warn("UiPreferences failed to set system color scheme:", root.systemThemeLastError);
                LogService.warn("theme", "system scheme writer failed (exit=" + exitCode + "): " + root.systemThemeLastError);
                if (root.systemThemeWriteQueued)
                    root.writeSystemColorScheme();
                return;
            }
            root._lastSyncedDarkMode = root.requestedDarkMode;
            root._systemThemeWritePendingAck = false;
            if (root.systemThemeWriteQueued) {
                root.writeSystemColorScheme();
                return;
            }
            themeDebounce.restart();
        }

        stderr: StdioCollector {
            id: systemThemeWriteError
        }
    }

    Timer {
        id: systemThemeWriterSpawnWatch

        interval: 1500
        repeat: false
        onTriggered: {
            if (root._systemThemeWriterStarted)
                return;
            systemThemeWriter.running = false;
            root.systemThemeWriteQueued = false;
            root.systemThemeLastError = I18n.tr("Unable to sync the system color scheme");
            console.warn("UiPreferences system color scheme writer could not start");
            LogService.warn("theme", "system scheme writer timed out before start");
        }
    }

    Timer {
        id: themePollTimer
        interval: 60000
        running: false
        repeat: true
        onTriggered: {
            if (!systemThemeWriter.running && !root.systemThemeWriteQueued)
                themePoller.running = true;
        }
    }

    Timer {
        id: themeDebounce

        interval: 350
        running: false
        repeat: false
        onTriggered: themePoller.running = true
    }

    Component.onDestruction: {
        themePollTimer.stop();
        themeDebounce.stop();
        if (systemThemeWriter)
            systemThemeWriter.running = false;
        if (themePoller)
            themePoller.running = false;
    }
}
