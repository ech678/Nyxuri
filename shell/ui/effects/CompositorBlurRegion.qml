import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons

Item {
    id: root

    required property var targetWindow
    required property Item backgroundItem
    property var additionalBackgroundItems: []
    property var additionalRegions: []
    property var subtractedBackgroundItems: []
    property var postSubtractionBackgroundItems: []
    property Item postSubtractionClipItem: null
    property bool blurEnabled: true
    // Gate on the shell's blur setting. `Appearance` carries the value because
    // this layer may not read config or probe the compositor itself.
    property bool compositorEnabled: Appearance.compositorBlurEnabled
    property real radius: 0
    // Wayland ext-background-effect-v1 regions are integer-quantized while QML
    // rounded corners are antialiased; inset rounded plates by 1px so blurred
    // edges never halo past the painted border (Fork & Trim from iNiR SurfaceBlurRegion).
    // Square / full-window surfaces (radius <= 0) keep inset = 0 for flush coverage.
    property real edgeInset: 1
    property Item clipItem: null

    property bool surfaceReady: false
    property bool publishPending: false
    property bool destroying: false
    property bool _transformWatcherChecked: false
    property bool _transformWatcherSupported: true
    property var _transformWatcherComponent: null
    property var _regionObjects: []
    property var _subtractionRegionObjects: []
    property var _postSubtractionRegionObjects: []
    property var _appliedBackgroundItems: []
    property var _appliedSubtractedItems: []
    property var _appliedPostSubtractionItems: []
    property var _appliedAdditionalRegions: []
    property Item _appliedClipItem: null
    property bool _combinedInitialized: false

    function _resolvedCornerRadius(rawRadius, w, h, inset) {
        const r = Math.min(Math.max(0, Number(rawRadius) || 0), Math.max(0, w) / 2, Math.max(0, h) / 2);
        if (r <= 0)
            return 0;
        return Math.max(0, Math.floor(r - inset + Math.max(0, 1 - inset)));
    }

    function _rawItemRadius(sourceItem) {
        if (sourceItem && sourceItem.radius !== undefined)
            return Math.max(0, Number(sourceItem.radius) || 0);
        return Math.max(0, Number(root.radius) || 0);
    }

    function _itemsMatch(a, b) {
        if (!a && !b)
            return true;
        if (!a || !b)
            return false;
        if (a.length !== b.length)
            return false;
        for (let i = 0; i < a.length; ++i) {
            if (a[i] !== b[i])
                return false;
        }
        return true;
    }

    readonly property bool regionTrackingActive: root.compositorEnabled && root.blurEnabled && !!root.targetWindow && root.targetWindow.visible
    readonly property int visibleBackgroundCount: {
        if (!root.regionTrackingActive)
            return 0;
        let count = 0;
        const items = root.allBackgroundItems().concat(root.allPostSubtractionBackgroundItems());
        for (let index = 0; index < items.length; ++index) {
            const item = items[index];
            if (item && item.visible && item.opacity > 0 && item.width > 0 && item.height > 0)
                ++count;
        }
        return count;
    }
    readonly property bool shouldSubmit: root.regionTrackingActive && root.surfaceReady && root.visibleBackgroundCount > 0
    readonly property var submittedRegion: root.shouldSubmit ? combinedRegion : null
    readonly property alias region: combinedRegion
    readonly property alias regionObjects: root._regionObjects
    readonly property alias subtractionRegionObjects: root._subtractionRegionObjects
    readonly property alias postSubtractionRegionObjects: root._postSubtractionRegionObjects

    visible: false

    function allBackgroundItems() {
        const items = [];
        if (root.backgroundItem)
            items.push(root.backgroundItem);
        const additional = root.additionalBackgroundItems || [];
        for (let index = 0; index < additional.length; ++index) {
            const item = additional[index];
            if (item && items.indexOf(item) < 0)
                items.push(item);
        }
        return items;
    }

    function combinedRegionCount() {
        return combinedRegion.regions.length;
    }

    function allSubtractedBackgroundItems() {
        const items = [];
        const subtracted = root.subtractedBackgroundItems || [];
        for (let index = 0; index < subtracted.length; ++index) {
            const item = subtracted[index];
            if (item && items.indexOf(item) < 0)
                items.push(item);
        }
        return items;
    }

    function allPostSubtractionBackgroundItems() {
        const items = [];
        const postSubtraction = root.postSubtractionBackgroundItems || [];
        for (let index = 0; index < postSubtraction.length; ++index) {
            const item = postSubtraction[index];
            if (item && items.indexOf(item) < 0)
                items.push(item);
        }
        return items;
    }

    function _destroyRegionList(list) {
        for (let index = 0; index < list.length; ++index) {
            if (list[index])
                list[index].destroy();
        }
    }

    function _syncClipTransformWatcher() {
        if (!root.regionTrackingActive || !root.clipItem) {
            if (root.clipTransformWatcher) {
                root.clipTransformWatcher.destroy();
                root.clipTransformWatcher = null;
            }
            return;
        }
        const winItem = root.targetWindow ? root.targetWindow.contentItem : null;
        if (!root.clipTransformWatcher)
            root.clipTransformWatcher = root._createTransformWatcher(root, winItem, root.clipItem);
        else {
            root.clipTransformWatcher.a = winItem;
            root.clipTransformWatcher.b = root.clipItem;
        }
    }

    function _teardownRegions() {
        const hadObjects = root._regionObjects.length > 0
            || root._subtractionRegionObjects.length > 0
            || root._postSubtractionRegionObjects.length > 0
            || combinedRegion.regions.length > 0;
        root._destroyRegionList(root._regionObjects);
        root._destroyRegionList(root._subtractionRegionObjects);
        root._destroyRegionList(root._postSubtractionRegionObjects);
        if (root._regionObjects.length > 0)
            root._regionObjects = [];
        if (root._subtractionRegionObjects.length > 0)
            root._subtractionRegionObjects = [];
        if (root._postSubtractionRegionObjects.length > 0)
            root._postSubtractionRegionObjects = [];
        if (root._appliedBackgroundItems.length > 0)
            root._appliedBackgroundItems = [];
        if (root._appliedSubtractedItems.length > 0)
            root._appliedSubtractedItems = [];
        if (root._appliedPostSubtractionItems.length > 0)
            root._appliedPostSubtractionItems = [];
        if (root._appliedAdditionalRegions.length > 0)
            root._appliedAdditionalRegions = [];
        root._appliedClipItem = null;
        root._combinedInitialized = false;
        if (hadObjects)
            combinedRegion.regions = [];
        if (root.clipTransformWatcher) {
            root.clipTransformWatcher.destroy();
            root.clipTransformWatcher = null;
        }
        root.publishPending = false;
        root.clear();
    }

    function _syncCombinedRegions() {
        const extra = root.additionalRegions || [];
        root._appliedAdditionalRegions = extra.slice();
        root._appliedClipItem = root.clipItem;
        root._combinedInitialized = true;

        const combinedRegions = root._regionObjects.slice();
        for (let index = 0; index < extra.length; ++index) {
            if (extra[index])
                combinedRegions.push(extra[index]);
        }
        for (let index = 0; index < root._subtractionRegionObjects.length; ++index)
            combinedRegions.push(root._subtractionRegionObjects[index]);
        for (let index = 0; index < root._postSubtractionRegionObjects.length; ++index)
            combinedRegions.push(root._postSubtractionRegionObjects[index]);
        if (root.clipItem)
            combinedRegions.push(clipRegion);
        if (root.targetWindow && root.targetWindow.contentItem)
            combinedRegions.push(windowClipRegion);
        combinedRegion.regions = combinedRegions;
        root.publish();
    }

    function rebuildRegions() {
        if (root.destroying || !root.regionTrackingActive) {
            root._teardownRegions();
            return;
        }
        const items = root.allBackgroundItems();
        const subtractedItems = root.allSubtractedBackgroundItems();
        const postSubtractionItems = root.allPostSubtractionBackgroundItems();
        const extraRegions = root.additionalRegions || [];

        if (root._combinedInitialized
            && root._itemsMatch(items, root._appliedBackgroundItems)
            && root._itemsMatch(subtractedItems, root._appliedSubtractedItems)
            && root._itemsMatch(postSubtractionItems, root._appliedPostSubtractionItems)) {
            if (!root._itemsMatch(extraRegions, root._appliedAdditionalRegions)
                || root.clipItem !== root._appliedClipItem) {
                root._syncCombinedRegions();
            }
            return;
        }

        root._appliedBackgroundItems = items.slice();
        root._appliedSubtractedItems = subtractedItems.slice();
        root._appliedPostSubtractionItems = postSubtractionItems.slice();

        root._destroyRegionList(root._regionObjects);
        root._destroyRegionList(root._subtractionRegionObjects);
        root._destroyRegionList(root._postSubtractionRegionObjects);

        const regions = [];
        for (let index = 0; index < items.length; ++index) {
            const region = itemRegionComponent.createObject(combinedRegion, {
                "sourceItem": items[index]
            });
            if (region)
                regions.push(region);
        }
        root._regionObjects = regions;

        const subtractionRegions = [];
        for (let index = 0; index < subtractedItems.length; ++index) {
            const region = subtractionRegionComponent.createObject(combinedRegion, {
                "sourceItem": subtractedItems[index]
            });
            if (region)
                subtractionRegions.push(region);
        }
        root._subtractionRegionObjects = subtractionRegions;

        const postSubtractionRegions = [];
        for (let index = 0; index < postSubtractionItems.length; ++index) {
            const region = clippedItemRegionComponent.createObject(combinedRegion, {
                "sourceItem": postSubtractionItems[index]
            });
            if (region)
                postSubtractionRegions.push(region);
        }
        root._postSubtractionRegionObjects = postSubtractionRegions;

        root._syncCombinedRegions();
    }

    function publish() {
        if (root.destroying || !root.targetWindow)
            return;
        if (!root.regionTrackingActive || !root.submittedRegion) {
            root.clear();
            return;
        }
        if (root.publishPending)
            return;
        root.publishPending = true;
        Qt.callLater(root._executeCommit);
    }

    function _executeCommit() {
        if (!root.destroying)
            root.commit();
    }

    function commit() {
        root.publishPending = false;
        if (!root.targetWindow || !root.targetWindow.BackgroundEffect)
            return;
        const targetRegion = root.submittedRegion || null;
        if (root.targetWindow.BackgroundEffect.blurRegion !== targetRegion)
            root.targetWindow.BackgroundEffect.blurRegion = targetRegion;
    }

    function clear(forceNull) {
        if (!root.targetWindow || !root.targetWindow.BackgroundEffect)
            return;
        // On Umbriel with client_requests = true, null leaves matching layer/window
        // rules in charge (blur = true keeps blurring), whereas an empty Region
        // explicitly disables blur even under a rule. Clear to null when hidden or
        // destroying so torn-down surfaces keep zero protocol state.
        const target = (!forceNull && !root.destroying && root.targetWindow.visible)
            ? emptyBlurRegion
            : null;
        if (root.targetWindow.BackgroundEffect.blurRegion !== target)
            root.targetWindow.BackgroundEffect.blurRegion = target;
    }

    onRegionTrackingActiveChanged: {
        root._syncClipTransformWatcher();
        if (root.regionTrackingActive)
            root.rebuildRegions();
        else
            root._teardownRegions();
    }
    onBackgroundItemChanged: if (root.regionTrackingActive) rebuildRegions()
    onAdditionalBackgroundItemsChanged: if (root.regionTrackingActive) rebuildRegions()
    onAdditionalRegionsChanged: if (root.regionTrackingActive) rebuildRegions()
    onSubtractedBackgroundItemsChanged: if (root.regionTrackingActive) rebuildRegions()
    onPostSubtractionBackgroundItemsChanged: if (root.regionTrackingActive) rebuildRegions()
    onPostSubtractionClipItemChanged: {
        for (let index = 0; index < root._postSubtractionRegionObjects.length; ++index) {
            const reg = root._postSubtractionRegionObjects[index];
            if (reg && reg.viewportWatcher)
                reg.viewportWatcher.b = root.postSubtractionClipItem;
        }
        if (root.regionTrackingActive)
            publish();
    }
    onClipItemChanged: {
        root._syncClipTransformWatcher();
        if (root.regionTrackingActive)
            rebuildRegions();
    }
    onSubmittedRegionChanged: publish()

    Component.onCompleted: {
        root.surfaceReady = !!root.targetWindow && root.targetWindow.visible;
        if (root.regionTrackingActive) {
            root._syncClipTransformWatcher();
            root.rebuildRegions();
        } else if (root.surfaceReady) {
            root.clear();
        }
    }

    Component.onDestruction: {
        root.destroying = true;
        root._teardownRegions();
    }

    Connections {
        target: root.targetWindow
        enabled: root.targetWindow !== null
        ignoreUnknownSignals: true

        function onResourcesLost() {
            root.surfaceReady = false;
            root.clear(true);
        }

        function onWindowConnected() {
            root.surfaceReady = root.targetWindow.visible;
            root.publish();
        }

        function onVisibleChanged() {
            root.surfaceReady = root.targetWindow.visible;
            if (root.surfaceReady)
                root.publish();
            else
                root.clear();
        }
    }

    Connections {
        target: clipRegion
        function onChanged() {
            root.publish();
        }
    }

    function _createTransformWatcher(parent, itemA, itemB) {
        if (root._transformWatcherChecked && !root._transformWatcherSupported)
            return null;
        if (!root._transformWatcherComponent) {
            try {
                const comp = Qt.createQmlObject(
                    'import QtQuick; import Quickshell; Component { TransformWatcher {} }',
                    root,
                    "TransformWatcherComponent"
                );
                root._transformWatcherChecked = true;
                if (!comp) {
                    root._transformWatcherSupported = false;
                    return null;
                }
                root._transformWatcherComponent = comp;
            } catch (e) {
                root._transformWatcherChecked = true;
                root._transformWatcherSupported = false;
                return null;
            }
        }
        const w = root._transformWatcherComponent.createObject(parent, {
            "a": itemA,
            "b": itemB
        });
        if (!w)
            return null;
        w.transformChanged.connect(() => root.publish());
        return w;
    }

    property var clipTransformWatcher: null
    onTargetWindowChanged: {
        if (root.clipTransformWatcher)
            root.clipTransformWatcher.a = root.targetWindow ? root.targetWindow.contentItem : null;
    }

    Region {
        id: emptyBlurRegion
    }

    Region {
        id: combinedRegion
        onChanged: root.publish()
    }

    Region {
        id: clipRegion
        item: root.clipItem && root.clipItem.visible && root.clipItem.width > 0 && root.clipItem.height > 0 ? root.clipItem : null
        intersection: Intersection.Intersect
    }

    // Clamp submitted blur regions to the surface bounds so off-screen animation
    // frames never degenerate into a full-surface blur on wlroots/Hyprland compositors.
    Region {
        id: windowClipRegion
        item: root.targetWindow && root.targetWindow.contentItem && root.targetWindow.width > 0 && root.targetWindow.height > 0
            ? root.targetWindow.contentItem
            : null
        intersection: Intersection.Intersect
    }

    Component {
        id: itemRegionComponent
        Region {
            id: itemReg
            required property Item sourceItem
            property var geometryWatcher: null
            readonly property real rawRadius: root._rawItemRadius(sourceItem)
            readonly property real appliedInset: rawRadius > 0 ? Math.max(0, root.edgeInset) : 0
            readonly property bool sourceActive: sourceItem && sourceItem.visible && sourceItem.opacity > 0 && sourceItem.width > 0 && sourceItem.height > 0
            readonly property bool useInset: sourceActive && appliedInset > 0 && sourceItem.width > appliedInset * 2 && sourceItem.height > appliedInset * 2
            property Item insetProxy: Item {
                parent: itemReg.useInset ? itemReg.sourceItem : null
                anchors.fill: parent
                anchors.margins: itemReg.appliedInset
                visible: false
            }
            Component.onCompleted: {
                geometryWatcher = root._createTransformWatcher(
                    itemReg,
                    root.targetWindow ? root.targetWindow.contentItem : null,
                    sourceItem
                );
            }
            onSourceItemChanged: if (geometryWatcher) geometryWatcher.b = sourceItem
            onChanged: root.publish()
            item: sourceActive ? (useInset ? insetProxy : sourceItem) : null
            radius: sourceActive
                ? root._resolvedCornerRadius(rawRadius, sourceItem.width, sourceItem.height, useInset ? appliedInset : 0)
                : 0
            intersection: Intersection.Combine
        }
    }

    Component {
        id: subtractionRegionComponent
        Region {
            id: subReg
            required property Item sourceItem
            property var geometryWatcher: null
            Component.onCompleted: {
                geometryWatcher = root._createTransformWatcher(
                    subReg,
                    root.targetWindow ? root.targetWindow.contentItem : null,
                    sourceItem
                );
            }
            onSourceItemChanged: if (geometryWatcher) geometryWatcher.b = sourceItem
            onChanged: root.publish()
            item: sourceItem && sourceItem.visible && sourceItem.width > 0 && sourceItem.height > 0 ? sourceItem : null
            radius: sourceItem && sourceItem.radius !== undefined ? Math.max(0, Math.round(sourceItem.radius)) : Math.max(0, Math.round(root.radius))
            intersection: Intersection.Subtract
        }
    }

    Component {
        id: clippedItemRegionComponent
        Region {
            id: clippedReg
            required property Item sourceItem
            intersection: Intersection.Combine
            onChanged: root.publish()
            property var sourceWatcher: null
            property var viewportWatcher: null
            Component.onCompleted: {
                const winItem = root.targetWindow ? root.targetWindow.contentItem : null;
                sourceWatcher = root._createTransformWatcher(clippedReg, winItem, sourceItem);
                viewportWatcher = root._createTransformWatcher(clippedReg, winItem, root.postSubtractionClipItem);
            }
            onSourceItemChanged: if (sourceWatcher) sourceWatcher.b = sourceItem
            Region {
                item: sourceItem && sourceItem.visible && sourceItem.opacity > 0 && sourceItem.width > 0 && sourceItem.height > 0 ? sourceItem : null
                radius: sourceItem && sourceItem.radius !== undefined ? sourceItem.radius : root.radius
                intersection: Intersection.Combine
                onChanged: root.publish()
            }
            Region {
                item: root.postSubtractionClipItem && root.postSubtractionClipItem.visible && root.postSubtractionClipItem.width > 0 && root.postSubtractionClipItem.height > 0 ? root.postSubtractionClipItem : null
                radius: root.postSubtractionClipItem && root.postSubtractionClipItem.radius !== undefined ? root.postSubtractionClipItem.radius : root.radius
                intersection: root.postSubtractionClipItem ? Intersection.Intersect : Intersection.Combine
                onChanged: root.publish()
            }
        }
    }
}
