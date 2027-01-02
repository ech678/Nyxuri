pragma ComponentBehavior: Bound
import QtQuick

// Declarative reference-count lease helper for demand-gated singletons.
// Calls service.acquire([arg]) while `active` is true and releases on
// deactivation, target swap, or destruction.
QtObject {
    id: root

    property var service: null
    property bool active: true
    property var arg: undefined

    property var _heldService: null
    property var _heldArg: undefined
    property bool _acquired: false

    function _releaseHeld(): void {
        if (!root._acquired)
            return;
        const svc = root._heldService;
        const heldArg = root._heldArg;
        root._acquired = false;
        root._heldService = null;
        root._heldArg = undefined;
        if (svc && typeof svc.release === "function") {
            if (heldArg !== undefined)
                svc.release(heldArg);
            else
                svc.release();
        }
    }

    function _sync(): void {
        const want = root.active && root.service !== null && root.service !== undefined;
        if (root._acquired && (!want || root._heldService !== root.service || root._heldArg !== root.arg))
            root._releaseHeld();
        if (want && !root._acquired) {
            const svc = root.service;
            const curArg = root.arg;
            if (typeof svc.acquire === "function") {
                root._heldService = svc;
                root._heldArg = curArg;
                root._acquired = true;
                if (curArg !== undefined)
                    svc.acquire(curArg);
                else
                    svc.acquire();
            }
        }
    }

    onServiceChanged: root._sync()
    onActiveChanged: root._sync()
    onArgChanged: root._sync()
    Component.onCompleted: root._sync()
    Component.onDestruction: root._releaseHeld()
}
