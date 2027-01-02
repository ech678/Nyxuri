pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.commons.i18n
import "SettingsSearchPolicy.js" as SearchPolicy

// SettingsSearch — the settings deep-search state machine (S0-3a): the
// runtime anchor registry plus the reveal loop that drives the active
// settings window to the searched control. Split out of SettingsBackend so
// settings pages owned by other plugins register anchors through this
// service instead of reaching into the aggregator plugin; window lifecycle
// (open / close / focus / pending pages) stays on SettingsBackend, which
// also owns registering the window adapter here.
Singleton {
    id: root

    // The active settings window adapter (advanceSearchTarget /
    // searchPageAnchor), registered by SettingsBackend.registerWindow().
    property var searchWindow: null

    property var searchAnchors: ({})
    property var _anchorMap: ({})
    property bool _anchorPublishQueued: false
    property bool applyingSearch: false
    property int searchSerial: 0
    property var searchTarget: null
    property string searchError: ""
    property string settledGeometry: ""
    property bool _retryQueued: false
    property var _pendingAnchors: []

    function _scheduleAnchorPublish() {
        if (root._anchorPublishQueued)
            return;
        root._anchorPublishQueued = true;
        Qt.callLater(() => {
            root._anchorPublishQueued = false;
            root.searchAnchors = Object.assign({}, root._anchorMap);
            root.retrySearch();
        });
    }

    function registerSearchAnchor(anchor) {
        const decision = SearchPolicy.canRegister(PluginRegistry.settingsAnchors, root._anchorMap, anchor);
        if (!decision.ok) {
            if (!PluginRegistry.ready && decision.reason.indexOf("not declared") >= 0) {
                if (root._pendingAnchors.indexOf(anchor) < 0)
                    root._pendingAnchors = root._pendingAnchors.concat([anchor]);
                return false;
            }
            console.warn("[SettingsSearch] refused anchor registration: " + decision.reason);
            return false;
        }
        if (root._pendingAnchors.indexOf(anchor) >= 0)
            root._pendingAnchors = root._pendingAnchors.filter(item => item !== anchor);
        root._anchorMap[anchor.anchorId] = anchor;
        root._scheduleAnchorPublish();
        return true;
    }

    function flushPendingAnchors() {
        if (root._pendingAnchors.length === 0)
            return;
        const pending = root._pendingAnchors;
        root._pendingAnchors = [];
        for (let i = 0; i < pending.length; i += 1)
            root.registerSearchAnchor(pending[i]);
    }

    function unregisterSearchAnchor(anchor) {
        if (root._pendingAnchors.indexOf(anchor) >= 0)
            root._pendingAnchors = root._pendingAnchors.filter(item => item !== anchor);
        if (root._anchorMap[anchor.anchorId] !== anchor)
            return;
        delete root._anchorMap[anchor.anchorId];
        root._scheduleAnchorPublish();
    }

    function cancelSearch() {
        searchSerial += 1;
        searchTarget = null;
        settledGeometry = "";
        searchDeadline.stop();
        root._retryQueued = false;
    }

    Connections {
        target: PluginRegistry
        function onPluginsChanged() {
            root.flushPendingAnchors();
        }
    }

    function reportSearchError(message) {
        searchError = message;
        if (!searchWindow || !searchWindow.visible) {
            ActionGateway.execute(["notify-send", "-a", "Nyxuri Shell", I18n.tr("Settings", "ControlCenterWindow"), message], "settings");
        }
    }

    // Adopt a resolved SpotlightCatalog entry as the live search target and
    // arm the deadline; the caller orchestrates opening the window.
    function beginSearch(entry) {
        searchTarget = entry;
        searchDeadline.restart();
    }

    function retrySearch() {
        if (!searchTarget || _retryQueued)
            return;
        _retryQueued = true;
        const serial = searchSerial;
        Qt.callLater(() => {
            _retryQueued = false;
            if (serial === root.searchSerial)
                root.trySearch();
        });
    }

    function trySearch() {
        if (!searchTarget || !searchWindow || !searchWindow.visible)
            return;
        if (typeof searchWindow.advanceSearchTarget !== "function") {
            cancelSearch();
            reportSearchError(I18n.tr("This setting is currently unavailable"));
            return;
        }
        applyingSearch = true;
        const state = searchWindow.advanceSearchTarget(searchTarget, searchSerial);
        applyingSearch = false;
        if (state === "cancelled") {
            cancelSearch();
            return;
        }
        if (state !== "ready")
            return;
        const anchor = searchTarget.anchor ? searchAnchors[searchTarget.id] : searchWindow.searchPageAnchor;
        if (anchor)
            anchor.polishTarget();
        if (!anchor || !anchor.target || !anchor.target.visible || anchor.target.width <= 0 || anchor.target.height <= 0)
            return;
        const geometry = [searchSerial, anchor.target.x, anchor.target.y, anchor.target.width, anchor.target.height].join(":");
        if (settledGeometry !== geometry) {
            settledGeometry = geometry;
            retrySearch();
            return;
        }
        if (anchor.reveal(searchSerial)) {
            searchTarget = null;
            searchDeadline.stop();
        }
    }

    Timer {
        id: searchDeadline
        interval: 4000
        onTriggered: {
            if (!root.searchTarget)
                return;
            root.cancelSearch();
            root.reportSearchError(I18n.tr("This setting is currently unavailable"));
        }
    }
}
