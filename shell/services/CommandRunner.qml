pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Fresh-per-invocation one-shot Process runner honoring Quickshell 0.3.2
// runtime constraints (never reuses a Process instance across spawns).
Singleton {
    id: root

    property int activeCount: 0
    property var _inflight: ({})
    property int _nextId: 1

    function run(command, options, onFinished) {
        if (!Array.isArray(command) || command.length === 0) {
            if (typeof onFinished === "function")
                onFinished({ exitCode: 1, stdout: "", stderr: "empty command", timedOut: false, spawnFailed: true });
            return null;
        }
        const opts = (options && typeof options === "object") ? options : {};
        const id = root._nextId;
        root._nextId += 1;

        const proc = _processComponent.createObject(root, {
            "command": command.map(part => String(part)),
            "stdinEnabled": opts.stdin !== undefined && opts.stdin !== null && String(opts.stdin) !== "",
            "_stdinPayload": opts.stdin !== undefined && opts.stdin !== null ? String(opts.stdin) : "",
            "_timeoutMs": Number(opts.timeoutMs) > 0 ? Math.round(Number(opts.timeoutMs)) : 0,
            "_onFinished": typeof onFinished === "function" ? onFinished : null,
            "_jobId": id
        });
        if (!proc) {
            if (typeof onFinished === "function")
                onFinished({ exitCode: 127, stdout: "", stderr: "failed to create process", timedOut: false, spawnFailed: true });
            return null;
        }
        if (opts.environment && typeof opts.environment === "object")
            proc.environment = opts.environment;

        const nextMap = Object.assign({}, root._inflight);
        nextMap[id] = proc;
        root._inflight = nextMap;
        root.activeCount = Object.keys(root._inflight).length;
        proc.running = true;

        return {
            id: id,
            cancel: function() {
                proc.cancel();
            }
        };
    }

    function _unregister(id) {
        if (!root._inflight[id])
            return;
        const nextMap = Object.assign({}, root._inflight);
        delete nextMap[id];
        root._inflight = nextMap;
        root.activeCount = Object.keys(root._inflight).length;
    }

    Component.onDestruction: {
        const ids = Object.keys(root._inflight);
        for (let i = 0; i < ids.length; i += 1) {
            const proc = root._inflight[ids[i]];
            if (proc && typeof proc.cancel === "function")
                proc.cancel();
        }
    }

    Component {
        id: _processComponent

        Process {
            id: job

            property int _jobId: 0
            property string _stdinPayload: ""
            property int _timeoutMs: 0
            property var _onFinished: null
            property bool _started: false
            property bool _settled: false
            property bool _stdoutDone: false
            property bool _stderrDone: false
            property bool _exited: false
            property int _exitCode: -1
            property string _stdoutText: ""
            property string _stderrText: ""

            function _finish(code, timedOut, spawnFailed) {
                if (job._settled)
                    return;
                job._settled = true;
                job._watchdog.stop();
                const cb = job._onFinished;
                job._onFinished = null;
                root._unregister(job._jobId);
                if (job.running)
                    job.running = false;
                if (cb) {
                    cb({
                        exitCode: code,
                        stdout: job._stdoutText,
                        stderr: job._stderrText,
                        timedOut: !!timedOut,
                        spawnFailed: !!spawnFailed
                    });
                }
                job.destroy();
            }

            function _tryComplete() {
                if (!job._exited || !job._stdoutDone || !job._stderrDone)
                    return;
                job._finish(job._exitCode, false, false);
            }

            function cancel() {
                if (job._settled)
                    return;
                job._settled = true;
                job._watchdog.stop();
                job._onFinished = null;
                root._unregister(job._jobId);
                if (job.running)
                    job.running = false;
                job.destroy();
            }

            property Timer _watchdog: Timer {
                interval: Math.max(100, job._timeoutMs)
                repeat: false
                running: job._timeoutMs > 0 && !job._settled
                onTriggered: job._finish(124, true, false)
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    job._stdoutText = this.text;
                    job._stdoutDone = true;
                    job._tryComplete();
                }
            }

            stderr: StdioCollector {
                onStreamFinished: {
                    job._stderrText = this.text;
                    job._stderrDone = true;
                    job._tryComplete();
                }
            }

            onStarted: {
                job._started = true;
                if (job.stdinEnabled && job._stdinPayload !== "")
                    job.write(job._stdinPayload);
            }

            onRunningChanged: {
                if (!running && !job._started && !job._settled)
                    job._finish(127, false, true);
            }

            onExited: exitCode => {
                job._exitCode = exitCode;
                job._exited = true;
                job._tryComplete();
            }
        }
    }
}
