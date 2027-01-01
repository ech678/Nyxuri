pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.services.shell
import "pages/ShellSamplerMath.js" as SamplerMath

// Shell control-plane backend (R11). Owns exactly the I/O the Shell page
// cannot do as a view, nothing else:
//
// 1. Self sampling. A timer re-reads /proc/self so the page can show the
//    shell's own footprint. The gate is "page mounted AND user opted in":
//    closing the page or flipping the switch off stops the timer, abandons
//    in-flight reads and clears every retained number.
// 2. Diagnostics. Assembles an allowlisted payload from the single-source
//    services, sanitizes it through ShellDiagnostics.js and writes it into
//    the cache directory. Module states are read from their owners at build
//    time; nothing is mirrored here.
Singleton {
    id: root

    // ── Sampling ──────────────────────────────────────────────────────────
    // Low frequency by design; not a setting. First sample fires immediately
    // when the gate opens so the page never waits a full interval.
    readonly property int sampleIntervalMs: 5000
    readonly property string samplingSource: "/proc/self/status + /proc/self/stat"

    property bool pageMounted: false
    readonly property bool samplingActive: pageMounted && UiPreferences.controlPlaneResourceSampling
    property double cpuPercent: -1
    property double rssKb: -1
    property double lastSampleMs: 0

    property double _previousJiffies: -1
    property double _previousSampleMs: 0
    property bool _sampleReadInFlight: false

    onSamplingActiveChanged: root._applyGate()

    function setPageMounted(mounted) {
        const next = mounted === true;
        if (root.pageMounted === next)
            return;
        root.pageMounted = next;
        root._applyGate();
    }

    function _applyGate() {
        if (root.samplingActive) {
            root._previousJiffies = -1;
            root._previousSampleMs = 0;
            root._sampleNow();
            sampleTimer.restart();
        } else {
            sampleTimer.stop();
            root._clearSamples();
        }
    }

    function _clearSamples() {
        root.cpuPercent = -1;
        root.rssKb = -1;
        root.lastSampleMs = 0;
        root._previousJiffies = -1;
        root._previousSampleMs = 0;
    }

    function _sampleNow() {
        if (!root.samplingActive || root._sampleReadInFlight)
            return;
        root._sampleReadInFlight = true;
        procStatus.reload();
    }

    function _sampleReadFinished() {
        root._sampleReadInFlight = false;
    }

    Binding {
        target: ShellDiagnosticsService
        property: "samplingEnabled"
        value: root.samplingActive
    }

    Binding {
        target: ShellDiagnosticsService
        property: "samplingCpuPercent"
        value: root.cpuPercent
    }

    Binding {
        target: ShellDiagnosticsService
        property: "samplingRssKb"
        value: root.rssKb
    }

    Binding {
        target: ShellDiagnosticsService
        property: "samplingLastSampleMs"
        value: root.lastSampleMs
    }

    readonly property string diagnosticsDir: ShellDiagnosticsService.diagnosticsDir
    readonly property string lastExportPath: ShellDiagnosticsService.lastExportPath
    readonly property string lastExportError: ShellDiagnosticsService.lastExportError

    function buildUnitRows() {
        return ShellDiagnosticsService.buildUnitRows();
    }

    function buildDiagnostics() {
        return ShellDiagnosticsService.buildDiagnostics();
    }

    function diagnosticsJson() {
        return ShellDiagnosticsService.diagnosticsJson();
    }

    function exportDiagnostics() {
        return ShellDiagnosticsService.exportDiagnostics();
    }

    FileView {
        id: procStatus

        path: "/proc/self/status"
        blockLoading: true
        watchChanges: false
        onLoaded: {
            if (!root.samplingActive)
                return;
            const rss = SamplerMath.parseVmRssKb(procStatus.text());
            if (rss >= 0)
                root.rssKb = rss;
            procStat.reload();
        }
        onLoadFailed: root._sampleReadFinished()
    }

    FileView {
        id: procStat

        path: "/proc/self/stat"
        blockLoading: true
        watchChanges: false
        onLoaded: {
            if (!root.samplingActive)
                return;
            const jiffies = SamplerMath.parseCpuJiffies(procStat.text());
            const now = Date.now();
            root.cpuPercent = SamplerMath.percentFromJiffies(jiffies, root._previousJiffies, now - root._previousSampleMs);
            if (jiffies >= 0) {
                root._previousJiffies = jiffies;
                root._previousSampleMs = now;
            }
            root.lastSampleMs = now;
            root._sampleReadFinished();
        }
        onLoadFailed: root._sampleReadFinished()
    }

    Timer {
        id: sampleTimer

        interval: root.sampleIntervalMs
        repeat: true
        running: false
        onTriggered: root._sampleNow()
    }

    Component.onDestruction: {
        sampleTimer.stop();
        root._clearSamples();
        root.pageMounted = false;
    }
}
