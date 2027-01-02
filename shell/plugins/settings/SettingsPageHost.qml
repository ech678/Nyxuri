pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// SettingsPageHost — bounded LRU page cache (4 pages), off-main-thread
// component precompilation on nav hover, zero-wait cached swaps, and
// incremental 50ms teardown of evicted pages (dux-shell pattern).
Item {
    id: root

    property url source
    property string route: ""
    property string owner: ""
    property int navigationDepth: 0
    property bool presentationActive: false
    property bool animationsEnabled: true
    property bool asynchronous: true
    property bool holdPresentation: false
    property int cacheLimit: 4
    property int prewarmLimit: 6
    property Component headerComponent: null
    readonly property var item: currentLayer ? currentLayer.page : null
    readonly property bool ready: currentLayer !== null && currentLayer.pageSource === source && pendingLayer === null
    property var currentLayer: null
    property var pendingLayer: null

    // Bounded LRU entries: [{ key, layer }], oldest at index 0.
    property var _cache: []
    property var _doomed: []
    property var _prewarmedComponents: ({})
    property var _prewarmOrder: []

    signal loaded

    function contextOwner() {
        for (let item = root.parent; item; item = item.parent) {
            if ("searchAnchorOwner" in item && String(item.searchAnchorOwner) !== "")
                return String(item.searchAnchorOwner);
        }
        return "";
    }

    function _keyFor(url) {
        return url ? url.toString() : "";
    }

    function isCached(url) {
        const key = root._keyFor(url);
        if (!key)
            return false;
        if (currentLayer && root._keyFor(currentLayer.pageSource) === key)
            return true;
        for (let i = 0; i < root._cache.length; ++i) {
            if (root._cache[i].key === key)
                return true;
        }
        return false;
    }

    function _dropPrewarmed(key) {
        const comp = root._prewarmedComponents[key];
        if (comp && typeof comp.destroy === "function")
            comp.destroy();
        delete root._prewarmedComponents[key];
        root._prewarmOrder = root._prewarmOrder.filter(k => k !== key);
    }

    // Off-main-thread type precompilation (zero object instantiation / zero VRAM).
    function prewarm(url) {
        const key = root._keyFor(url);
        if (!key || root.isCached(url) || root._prewarmedComponents[key])
            return;
        if (root.prewarmLimit <= 0)
            return;
        while (root._prewarmOrder.length >= root.prewarmLimit) {
            const oldestKey = root._prewarmOrder[0];
            root._dropPrewarmed(oldestKey);
        }
        const comp = Qt.createComponent(url, Component.Asynchronous);
        if (!comp)
            return;
        if (comp.status === Component.Error) {
            if (typeof comp.destroy === "function")
                comp.destroy();
            return;
        }
        root._prewarmedComponents[key] = comp;
        root._prewarmOrder = root._prewarmOrder.concat([key]);
        if (comp.statusChanged) {
            comp.statusChanged.connect(() => {
                if (comp.status === Component.Error && root._prewarmedComponents[key] === comp)
                    root._dropPrewarmed(key);
            });
        }
    }

    function _takeCached(key) {
        for (let i = 0; i < root._cache.length; ++i) {
            if (root._cache[i].key === key) {
                const entry = root._cache[i];
                const next = root._cache.slice();
                next.splice(i, 1);
                root._cache = next;
                return entry.layer;
            }
        }
        return null;
    }

    function _parkLayer(layer) {
        if (!layer)
            return;
        const key = root._keyFor(layer.pageSource);
        if (!key || root.cacheLimit <= 0) {
            root._enqueueDestroy(layer);
            return;
        }
        if (currentLayer && currentLayer !== layer && root._keyFor(currentLayer.pageSource) === key) {
            root._enqueueDestroy(layer);
            return;
        }
        layer.active = false;
        layer.visible = false;
        layer.retired = false;
        if (layer.page && typeof layer.page.closeChildWindows === "function")
            layer.page.closeChildWindows();
        if (layer.page && "presentationActive" in layer.page)
            layer.page.presentationActive = false;
        const next = root._cache.filter(entry => entry.key !== key && entry.layer !== layer);
        next.push({
            key: key,
            layer: layer
        });
        while (next.length > root.cacheLimit) {
            const evicted = next.shift();
            if (evicted && evicted.layer)
                root._enqueueDestroy(evicted.layer);
        }
        root._cache = next;
    }

    function _enqueueDestroy(layer) {
        if (!layer)
            return;
        layer.active = false;
        layer.visible = false;
        layer.retired = true;
        if (layer.page && typeof layer.page.closeChildWindows === "function")
            layer.page.closeChildWindows();
        const next = root._doomed.slice();
        if (next.indexOf(layer) < 0)
            next.push(layer);
        root._doomed = next;
        if (!reapTimer.running)
            reapTimer.start();
    }

    function flushCache() {
        reapTimer.stop();
        if (pendingLayer) {
            pendingLayer.destroy();
            pendingLayer = null;
        }
        if (currentLayer) {
            const cur = currentLayer;
            currentLayer = null;
            if (cur.page && typeof cur.page.closeChildWindows === "function")
                cur.page.closeChildWindows();
            cur.destroy();
        }
        const cached = root._cache;
        root._cache = [];
        for (let i = 0; i < cached.length; ++i) {
            if (cached[i] && cached[i].layer)
                cached[i].layer.destroy();
        }
        const doomed = root._doomed;
        root._doomed = [];
        for (let i = 0; i < doomed.length; ++i) {
            if (doomed[i])
                doomed[i].destroy();
        }
        const prewarmKeys = Object.keys(root._prewarmedComponents);
        for (let i = 0; i < prewarmKeys.length; ++i) {
            const comp = root._prewarmedComponents[prewarmKeys[i]];
            if (comp && typeof comp.destroy === "function")
                comp.destroy();
        }
        root._prewarmedComponents = ({});
        root._prewarmOrder = [];
        // Reset source so reopening Settings onto the exact same route after
        // flushCache() always triggers onSourceChanged and reloads the page.
        root.source = "";
    }

    function loadPage() {
        if (pendingLayer) {
            pendingLayer.destroy();
            pendingLayer = null;
        }
        const key = root._keyFor(source);
        if (!key.length || (currentLayer && root._keyFor(currentLayer.pageSource) === key))
            return;

        // LRU cache hit: zero-wait instant swap without recompiling or re-instantiating.
        const cached = root._takeCached(key);
        if (cached) {
            cached.route = root.route;
            cached.navigationDepth = root.navigationDepth;
            cached.searchAnchorOwner = root.owner || root.contextOwner();
            cached.retired = false;
            pendingLayer = cached;
            cached.loadedReady = true;
            if (!root.holdPresentation)
                root.present(cached);
            return;
        }

        const next = pageComponent.createObject(root, {
            route: root.route,
            navigationDepth: root.navigationDepth,
            header: root.headerComponent,
            searchAnchorOwner: root.owner || root.contextOwner()
        });
        if (!next)
            return;
        pendingLayer = next;
        const prewarmed = root._prewarmedComponents[key] || null;
        next.load(source, prewarmed);
    }

    function flushPending() {
        if (!holdPresentation && pendingLayer && pendingLayer.loadedReady)
            present(pendingLayer);
    }

    onHoldPresentationChanged: flushPending()

    function present(nextLayer) {
        if (pendingLayer !== nextLayer || root._keyFor(nextLayer.pageSource) !== root._keyFor(root.source))
            return;
        if (root.holdPresentation)
            return;
        const previous = currentLayer;
        const direction = previous ? Math.sign(nextLayer.navigationDepth - previous.navigationDepth) : 0;
        const readingDirection = root.LayoutMirroring.enabled ? -1 : 1;
        nextLayer.enterOffset = direction * readingDirection * M3Tokens.dp(30);
        nextLayer.animate = previous !== null && root.animationsEnabled;
        currentLayer = nextLayer;
        pendingLayer = null;
        nextLayer.active = true;
        nextLayer.visible = true;
        loaded();
        if (previous) {
            if (root.cacheLimit > 0 && !root.animationsEnabled) {
                root._parkLayer(previous);
            } else if (root.cacheLimit > 0 && root.animationsEnabled) {
                previous.exitOffset = -direction * readingDirection * M3Tokens.dp(30);
                previous.animate = true;
                previous.parkOnHide = true;
                previous.active = false;
                if (!previous.visible)
                    root._parkLayer(previous);
            } else {
                previous.exitOffset = -direction * readingDirection * M3Tokens.dp(30);
                previous.animate = root.animationsEnabled;
                previous.retired = true;
                previous.active = false;
                if (!previous.visible)
                    previous.destroy();
            }
        }
    }

    onSourceChanged: {
        if (!root.animationsEnabled)
            root.loadPage();
        else
            Qt.callLater(root.loadPage);
    }
    clip: true

    Component.onDestruction: root.flushCache()

    Timer {
        id: reapTimer
        interval: 50
        repeat: true
        running: false
        onTriggered: {
            if (root._doomed.length === 0) {
                stop();
                return;
            }
            const next = root._doomed.slice();
            const victim = next.shift();
            root._doomed = next;
            if (victim)
                victim.destroy();
            if (root._doomed.length === 0)
                stop();
        }
    }

    Component {
        id: pageComponent

        Item {
            id: pageLayer

            required property string route
            required property int navigationDepth
            property string searchAnchorOwner: ""
            property bool active: false
            property bool animate: false
            property real enterOffset: 0
            property real exitOffset: 0
            property Component header
            property bool retired: false
            property bool parkOnHide: false
            property bool loadedReady: false
            readonly property var page: loader.item
            property url _sourceUrl: ""
            readonly property url pageSource: pageLayer._sourceUrl

            function load(url, prewarmedComp) {
                loadedReady = false;
                _sourceUrl = url;
                if (prewarmedComp && prewarmedComp.status === Component.Ready) {
                    loader.sourceComponent = prewarmedComp;
                } else {
                    loader.source = url;
                }
            }

            function _finishLoad() {
                if (loader.item && loader.item.settingsRoute !== undefined)
                    loader.item.settingsRoute = pageLayer.route;
                pageLayer.loadedReady = true;
                root.present(pageLayer);
            }

            // Animate visual properties only; page geometry stays fixed.
            width: root.width
            height: root.height
            enabled: active
            visible: active || opacity > 0
            opacity: active ? 1 : 0
            x: active ? 0 : (retired || parkOnHide ? exitOffset : enterOffset)
            z: active ? 1 : 0

            Behavior on opacity {
                enabled: root.presentationActive && pageLayer.animate
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }

            Behavior on x {
                enabled: root.presentationActive && pageLayer.animate
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }
            onVisibleChanged: {
                if (visible)
                    return;
                if (parkOnHide) {
                    parkOnHide = false;
                    root._parkLayer(pageLayer);
                } else if (retired) {
                    destroy();
                }
            }

            Loader {
                id: headerLoader

                readonly property string route: pageLayer.route
                width: parent.width
                sourceComponent: pageLayer.header
            }

            Loader {
                id: loader

                anchors.fill: parent
                anchors.topMargin: headerLoader.height
                asynchronous: root.asynchronous
                onLoaded: pageLayer._finishLoad()
            }
        }
    }
}
