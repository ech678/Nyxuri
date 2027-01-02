pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.commons.i18n

// UnitControl — the only route settings surfaces may take to flip a Shell
// unit: dispatch `nyxuri on/off <unitId>` (the full ledger key: "shell.<domain>"
// first-party, the reverse-DNS id third-party) and let the kernel
// transaction land the ledger record (unit-model.md §6 single switch
// truth). The UI never flips optimistically; switches re-project when the
// kernel's unit-changed event arrives via StateProjection.
Singleton {
    id: root

    property bool busy: false
    property string lastError: ""
    property string pendingUnitId: ""
    property bool _pendingEnable: false
    property var _activeHandle: null

    // A held session lock refuses to be turned off (shell AGENTS: 锁屏中
    // 禁止停用 lock); ActionGateway.unitProtected owns the rule. `unitId` is
    // the full ledger key ("shell.<domain>" first-party, reverse-DNS).
    function canToggle(unitId) {
        return !ActionGateway.unitProtected(unitId);
    }

    function setUnit(unitId, enable) {
        if (root.busy || !root.canToggle(unitId))
            return false;
        root.lastError = "";
        root.pendingUnitId = unitId;
        root._pendingEnable = enable;
        root.busy = true;
        // Parameter array, never a shell string (LIFE004).
        const argv = [Paths.binHome + "/nyxuri", enable ? "on" : "off", unitId];
        LogService.info("units", "dispatch: nyxuri " + (enable ? "on" : "off") + " " + unitId);
        root._activeHandle = CommandRunner.run(argv, { timeoutMs: 15000 }, result => {
            root._activeHandle = null;
            root.busy = false;
            if (root.pendingUnitId === "")
                return;
            if (result.spawnFailed) {
                root.lastError = I18n.tr("The nyxuri command line tool is unavailable");
                LogService.error("units", root.lastError);
            } else if (result.timedOut) {
                root.lastError = "nyxuri unit switch timed out";
                LogService.error("units", root.lastError);
            } else if (result.exitCode !== 0) {
                root.lastError = "nyxuri " + (root._pendingEnable ? "on" : "off") + " " + root.pendingUnitId + " failed (exit " + result.exitCode + ")";
                LogService.error("units", root.lastError);
            } else {
                LogService.info("units", "unit switch done: " + root.pendingUnitId);
            }
            root.pendingUnitId = "";
        });
        return true;
    }

    Component.onDestruction: {
        const handle = root._activeHandle;
        root._activeHandle = null;
        if (handle && typeof handle.cancel === "function")
            handle.cancel();
        root.busy = false;
        root.pendingUnitId = "";
    }
}
