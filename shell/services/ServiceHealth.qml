import QtQuick
import qs.services
import "ServiceHealthPolicy.js" as Policy

Item {
    id: root

    property var unit: null
    property var host: null
    property int restarts: 0
    property bool supervised: root.unit !== null && root.unit !== undefined
        && root.unit.service !== null && root.unit.service !== undefined
    property string lastVerdict: ""

    readonly property var contract: Policy.contract(root.unit ? root.unit.service : null)
    readonly property string readyProperty: root.contract.readyProperty
    readonly property string errorProperty: root.contract.errorProperty
    readonly property int healthTimeoutMs: root.contract.healthTimeoutMs
    readonly property string restartPolicy: root.contract.restart
    readonly property int maxRestarts: root.contract.maxRestarts
    readonly property int backoffMs: root.contract.backoffMs

    visible: false
    width: 0
    height: 0

    property double _armedAt: 0
    property bool _trippedHere: false
    property string _reportedUnit: ""

    function _report(state) {
        if (!root.unit)
            return;
        root._reportedUnit = root.unit.unitId;
        ShellStartupService.recordServiceReport(
            root.unit.unitId, state, root.restarts, root.maxRestarts, root.lastVerdict);
    }

    function slot() {
        if (!root.host || typeof root.host.slotFor !== "function" || !root.unit)
            return null;
        return root.host.slotFor(root.unit.unitId, root.unit.kind);
    }

    function serviceItem() {
        const loader = root.slot();
        return loader ? loader.item : null;
    }

    function _propertyValue(item, name) {
        if (!item || name === "")
            return undefined;
        return item[name];
    }

    function _errored(item) {
        const value = root._propertyValue(item, root.errorProperty);
        if (value === undefined || value === null)
            return false;
        return String(value).length > 0;
    }

    function _ready(item) {
        return root._propertyValue(item, root.readyProperty) === true;
    }

    function evaluate() {
        if (!root.supervised) {
            root._armedAt = 0;
            if (root._reportedUnit !== "")
                ShellStartupService.clearServiceReport(root._reportedUnit);
            root._reportedUnit = "";
            return;
        }
        const loader = root.slot();
        if (!loader || !loader.active) {
            root._armedAt = 0;
            root._report("inactive");
            return;
        }
        const item = loader.item;
        if (item === null) {
            root._armedAt = 0;
            if (!tick.running)
                tick.start();
            return;
        }
        if (root._armedAt === 0)
            root._armedAt = Date.now();
        if (root._armedAt > Date.now()) {
            root._report("waiting");
            if (!tick.running)
                tick.start();
            return;
        }
        const state = {
            ready: root._ready(item),
            errored: root._errored(item),
            elapsedMs: Date.now() - root._armedAt,
            timeoutMs: root.healthTimeoutMs,
            restart: root.restartPolicy,
            restarts: root.restarts,
            maxRestarts: root.maxRestarts
        };
        const verdict = Policy.verdict(state);
        root.lastVerdict = verdict;
        if (verdict === "ok") {
            if (root._trippedHere) {
                root._trippedHere = false;
                ShellStartupService.clearUnitTripped(root.unit.unitId);
            }
            root.restarts = 0;
            root._report("ready");
            return;
        }
        if (verdict === "wait") {
            root._report("waiting");
            if (!tick.running)
                tick.start();
            return;
        }
        if (verdict === "restart") {
            root.restarts += 1;
            root._armedAt = Date.now() + root.backoffMs;
            root._report("restarting");
            loader.serviceRestarting = true;
            Qt.callLater(() => {
                loader.serviceRestarting = false;
                if (!tick.running)
                    tick.start();
            });
            LogService.warn("service", "unit " + root.unit.unitId + " not ready; restarting ("
                + root.restarts + "/" + root.maxRestarts + ")");
            return;
        }
        if (verdict === "trip") {
            loader.tripped = true;
            root._trippedHere = true;
            root._report("tripped");
            ShellStartupService.recordUnitTripped(root.unit.unitId, "service", "service-health");
            LogService.error("service", "unit " + root.unit.unitId
                + " failed its [service] health contract; tripped until the unit is toggled");
            tick.stop();
            return;
        }
        root._report("disabled");
        tick.stop();
    }

    Timer {
        id: tick

        interval: 500
        repeat: true
        running: false
        onTriggered: root.evaluate()
    }

    onUnitChanged: {
        if (root._reportedUnit !== "")
            ShellStartupService.clearServiceReport(root._reportedUnit);
        root._reportedUnit = "";
        root.restarts = 0;
        root._armedAt = 0;
        root.lastVerdict = "";
        if (root.supervised)
            tick.start();
        else
            tick.stop();
        Qt.callLater(root.evaluate);
    }

    Connections {
        target: PluginRegistry

        function onPluginsChanged() {
            root._armedAt = 0;
            Qt.callLater(root.evaluate);
        }
    }

    Component.onCompleted: {
        if (root.supervised)
            tick.start();
        Qt.callLater(root.evaluate);
    }

    Component.onDestruction: {
        tick.stop();
        if (root._reportedUnit !== "")
            ShellStartupService.clearServiceReport(root._reportedUnit);
    }
}
