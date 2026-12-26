pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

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
    property Component headerComponent: null
    readonly property var item: currentLayer ? currentLayer.page : null
    readonly property bool ready: currentLayer !== null && currentLayer.pageSource === source && pendingLayer === null
    property var currentLayer: null
    property var pendingLayer: null

    signal loaded

    function contextOwner() {
        for (let item = root.parent; item; item = item.parent) {
            if ("searchAnchorOwner" in item && String(item.searchAnchorOwner) !== "")
                return String(item.searchAnchorOwner);
        }
        return "";
    }

    function loadPage() {
        if (pendingLayer) {
            pendingLayer.destroy();
            pendingLayer = null;
        }
        if (!source.toString().length || (currentLayer && currentLayer.pageSource === source))
            return;
        const next = pageComponent.createObject(root, {
            route: root.route,
            navigationDepth: root.navigationDepth,
            header: root.headerComponent,
            searchAnchorOwner: root.owner || root.contextOwner()
        });
        if (!next)
            return;
        pendingLayer = next;
        next.load(source);
    }

    function flushPending() {
        if (!holdPresentation && pendingLayer && pendingLayer.loadedReady)
            present(pendingLayer);
    }

    onHoldPresentationChanged: flushPending()

    function present(nextLayer) {
        if (pendingLayer !== nextLayer || nextLayer.pageSource !== root.source)
            return;
        if (root.holdPresentation)
            return;
        const previous = currentLayer;
        // Peers fade in place; deeper routes and back navigation share an axis.
        // With animationsEnabled false the host swaps instantly — an owning
        // window can drive its own container-level transition instead.
        const direction = previous ? Math.sign(nextLayer.navigationDepth - previous.navigationDepth) : 0;
        const readingDirection = root.LayoutMirroring.enabled ? -1 : 1;
        nextLayer.enterOffset = direction * readingDirection * M3Tokens.dp(30);
        nextLayer.animate = previous !== null && root.animationsEnabled;
        currentLayer = nextLayer;
        pendingLayer = null;
        loaded();
        nextLayer.active = true;
        if (previous) {
            previous.exitOffset = -direction * readingDirection * M3Tokens.dp(30);
            previous.animate = root.animationsEnabled;
            previous.retired = true;
            previous.active = false;
            if (!previous.visible)
                previous.destroy();
        }
    }

    onSourceChanged: {
        if (!root.animationsEnabled)
            root.loadPage();
        else
            Qt.callLater(root.loadPage);
    }
    clip: true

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
            property bool loadedReady: false
            readonly property var page: loader.item
            readonly property url pageSource: loader.source

            function load(url) {
                loadedReady = false;
                loader.source = url;
            }

            // Animate visual properties only; page geometry stays fixed.
            width: root.width
            height: root.height
            enabled: active
            visible: active || opacity > 0
            opacity: active ? 1 : 0
            x: active ? 0 : (retired ? exitOffset : enterOffset)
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
                if (retired && !visible)
                    destroy();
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
                onLoaded: {
                    // Schema pages (S0-3b) receive their route id by injection;
                    // panel pages ignore the property entirely.
                    if (item && item.settingsRoute !== undefined)
                        item.settingsRoute = pageLayer.route;
                    pageLayer.loadedReady = true;
                    root.present(pageLayer);
                }
            }
        }
    }
}
