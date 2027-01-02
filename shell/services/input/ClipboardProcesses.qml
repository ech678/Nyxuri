pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    readonly property bool watcherActive: textWatcherProcess.running || imageWatcherProcess.running
    readonly property bool listRunning: listProcess.running
    readonly property bool inspectRunning: inspectProcess.running
    readonly property bool actionRunning: actionProcess.running
    readonly property bool deletePrepRunning: deletePrepProcess.running
    readonly property bool undoRestoreRunning: undoRestoreProcess.running
    readonly property bool pinDecodeRunning: pinDecodeProcess.running

    signal probeFinished(string stdoutText)
    signal watcherExited
    signal listFinished(string stdoutText, string stderrText, int exitCode)
    signal listTimedOut
    signal inspectFinished(string stdoutText, string stderrText, int exitCode)
    signal inspectTimedOut
    signal pasteFinished(int exitCode, string stderrText)
    signal deletePrepFinished(int exitCode, string stderrText)
    signal deletePrepTimedOut
    signal undoRestoreFinished(int exitCode, string stderrText)
    signal undoRestoreTimedOut
    signal pinDecodeFinished(string stdoutText, string stderrText, int exitCode)
    signal pinDecodeTimedOut
    signal actionFinished(int exitCode, string stderrText)
    signal actionTimedOut

    function startProbe(command) {
        probeProcess.command = command;
        probeProcess.running = true;
    }

    function startTextWatcher(command) {
        if (textWatcherProcess.running)
            return;
        textWatcherProcess.command = command;
        textWatcherProcess.running = true;
    }

    function startImageWatcher(command) {
        if (imageWatcherProcess.running)
            return;
        imageWatcherProcess.command = command;
        imageWatcherProcess.running = true;
    }

    function stopWatchers() {
        if (textWatcherProcess.running)
            textWatcherProcess.running = false;
        if (imageWatcherProcess.running)
            imageWatcherProcess.running = false;
    }

    function startList(command) {
        listProcess.command = command;
        listProcess.running = true;
    }

    function startInspect(command) {
        inspectProcess.command = command;
        inspectProcess._out = "";
        inspectProcess._err = "";
        inspectProcess._outDone = false;
        inspectProcess._exited = false;
        inspectProcess._code = -1;
        inspectProcess.running = true;
    }

    function startPaste(command) {
        if (pasteProcess.running)
            pasteProcess.running = false;
        pasteProcess.command = command;
        pasteProcess.running = true;
    }

    function startDeletePrep(command) {
        deletePrepProcess.command = command;
        deletePrepProcess.running = true;
    }

    function startUndoRestore(command) {
        undoRestoreProcess.command = command;
        undoRestoreProcess.running = true;
    }

    function startPinDecode(command) {
        pinDecodeProcess.command = command;
        pinDecodeProcess.running = true;
    }

    function startAction(command, stdinPayload, stdinEnabled) {
        actionProcess._payload = String(stdinPayload || "");
        actionProcess.stdinEnabled = stdinEnabled === true;
        actionProcess.command = command;
        actionProcess.running = true;
    }

    function shutdown() {
        if (probeProcess.running)
            probeProcess.running = false;
        if (pasteProcess.running)
            pasteProcess.running = false;
        if (textWatcherProcess.running)
            textWatcherProcess.running = false;
        if (imageWatcherProcess.running)
            imageWatcherProcess.running = false;
        if (listProcess.running)
            listProcess.running = false;
        if (inspectProcess.running)
            inspectProcess.running = false;
        if (actionProcess.running)
            actionProcess.running = false;
        if (deletePrepProcess.running)
            deletePrepProcess.running = false;
        if (undoRestoreProcess.running)
            undoRestoreProcess.running = false;
        if (pinDecodeProcess.running)
            pinDecodeProcess.running = false;
        listWatchdog.stop();
        inspectWatchdog.stop();
        deletePrepWatchdog.stop();
        undoRestoreWatchdog.stop();
        pinDecodeWatchdog.stop();
        actionWatchdog.stop();
    }

    Component.onDestruction: root.shutdown()

    Process {
        id: pasteProcess
        property string _err: ""
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        onRunningChanged: {
            if (running)
                _err = "";
        }
        stderr: StdioCollector {
            onStreamFinished: pasteProcess._err = this.text
        }
        onExited: exitCode => root.pasteFinished(exitCode, pasteProcess._err)
    }

    Process {
        id: probeProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        stdout: StdioCollector {
            onStreamFinished: root.probeFinished(this.text)
        }
    }

    Process {
        id: textWatcherProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        onExited: exitCode => root.watcherExited()
    }

    Process {
        id: imageWatcherProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        onExited: exitCode => root.watcherExited()
    }

    Process {
        id: listProcess
        property string _out: ""
        property string _err: ""
        property bool _outDone: false
        property bool _exited: false
        property int _code: -1
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        function _tryFinish() {
            if (_done || !_outDone || !_exited)
                return;
            _done = true;
            root.listFinished(_out, _err, _code);
        }

        onRunningChanged: {
            if (running) {
                _out = "";
                _err = "";
                _outDone = false;
                _exited = false;
                _code = -1;
                _done = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                listProcess._out = this.text;
                listProcess._outDone = true;
                listProcess._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: listProcess._err = this.text
        }
        onExited: exitCode => {
            listProcess._code = exitCode;
            listProcess._exited = true;
            listProcess._tryFinish();
        }
    }

    Timer {
        id: listWatchdog
        interval: 6000
        repeat: false
        running: listProcess.running
        onTriggered: {
            if (!listProcess.running)
                return;
            listProcess._done = true;
            listProcess.running = false;
            root.listTimedOut();
        }
    }

    Process {
        id: inspectProcess
        property string _out: ""
        property string _err: ""
        property bool _outDone: false
        property bool _exited: false
        property int _code: -1
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        function _tryFinish() {
            if (_done || !_outDone || !_exited)
                return;
            _done = true;
            root.inspectFinished(_out, _err, _code);
        }

        onRunningChanged: {
            if (running)
                _done = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                inspectProcess._out = this.text;
                inspectProcess._outDone = true;
                inspectProcess._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: inspectProcess._err = this.text
        }
        onExited: exitCode => {
            inspectProcess._code = exitCode;
            inspectProcess._exited = true;
            inspectProcess._tryFinish();
        }
    }

    Timer {
        id: inspectWatchdog
        interval: 7000
        repeat: false
        running: inspectProcess.running
        onTriggered: {
            if (!inspectProcess.running)
                return;
            inspectProcess._err = "cliphist inspect timed out";
            inspectProcess._code = 1;
            inspectProcess._outDone = true;
            inspectProcess._exited = true;
            inspectProcess._tryFinish();
            if (inspectProcess.running)
                inspectProcess.running = false;
        }
    }

    Process {
        id: deletePrepProcess
        property string _err: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
            }
        }

        stderr: StdioCollector {
            onStreamFinished: deletePrepProcess._err = this.text
        }

        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            root.deletePrepFinished(exitCode, deletePrepProcess._err);
        }
    }

    Timer {
        id: deletePrepWatchdog
        interval: 12000
        repeat: false
        running: deletePrepProcess.running
        onTriggered: {
            if (!deletePrepProcess.running)
                return;
            deletePrepProcess._done = true;
            deletePrepProcess.running = false;
            root.deletePrepTimedOut();
        }
    }

    Process {
        id: undoRestoreProcess
        property string _err: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
            }
        }

        stderr: StdioCollector {
            onStreamFinished: undoRestoreProcess._err = this.text
        }

        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            root.undoRestoreFinished(exitCode, undoRestoreProcess._err);
        }
    }

    Timer {
        id: undoRestoreWatchdog
        interval: 12000
        repeat: false
        running: undoRestoreProcess.running
        onTriggered: {
            if (!undoRestoreProcess.running)
                return;
            undoRestoreProcess._done = true;
            undoRestoreProcess.running = false;
            root.undoRestoreTimedOut();
        }
    }

    Process {
        id: pinDecodeProcess
        property string _out: ""
        property string _err: ""
        property bool _outDone: false
        property bool _exited: false
        property int _code: -1
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        function _tryFinish() {
            if (_done || !_outDone || !_exited)
                return;
            _done = true;
            root.pinDecodeFinished(_out, _err, _code);
        }

        onRunningChanged: {
            if (running) {
                _out = "";
                _err = "";
                _outDone = false;
                _exited = false;
                _code = -1;
                _done = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                pinDecodeProcess._out = this.text;
                pinDecodeProcess._outDone = true;
                pinDecodeProcess._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: pinDecodeProcess._err = this.text
        }
        onExited: exitCode => {
            pinDecodeProcess._code = exitCode;
            pinDecodeProcess._exited = true;
            pinDecodeProcess._tryFinish();
        }
    }

    Timer {
        id: pinDecodeWatchdog
        interval: 8000
        repeat: false
        running: pinDecodeProcess.running
        onTriggered: {
            if (!pinDecodeProcess.running)
                return;
            pinDecodeProcess._done = true;
            pinDecodeProcess.running = false;
            root.pinDecodeTimedOut();
        }
    }

    Process {
        id: actionProcess
        property string _err: ""
        property string _payload: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
                if (stdinEnabled && _payload !== "") {
                    write(_payload);
                    stdinEnabled = false;
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: actionProcess._err = this.text
        }
        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            root.actionFinished(exitCode, String(_err || ""));
        }
    }

    Timer {
        id: actionWatchdog
        interval: 12000
        repeat: false
        running: actionProcess.running
        onTriggered: {
            if (!actionProcess.running)
                return;
            actionProcess._err = "clipboard action timed out";
            actionProcess._done = true;
            actionProcess.running = false;
            root.actionTimedOut();
        }
    }
}
