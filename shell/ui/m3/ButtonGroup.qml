pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Material 3 Expressive canonical ButtonGroup (Standard with neighbor width
// compression, and Connected 2dp replacing deprecated SegmentedButton).
// Supports both data-driven `model` arrays and declarative child items with
// full pressed-neighbor compression and selection sync in both modes.
Item {
    id: root

    property string variant: "standard"      // "standard" | "connected"
    property string size: "s"                // "xs" | "s" | "m" | "l" | "xl"
    property string shape: "round"           // "round" | "square"
    property string buttonVariant: "tonal"   // "filled" | "tonal" | "elevated" | "outlined"
    property string selectionMode: ""        // "" (auto) | "none" | "single" | "multi"
    property bool selectionRequired: false
    property bool fillWidth: false
    property var model: []
    property int selectedIndex: -1
    property var selectedIndices: []
    property int pressedIndex: -1
    property real expansionRatio: 0.15

    default property alias content: customRow.data

    readonly property bool isConnected: root.variant === "connected"
    readonly property string effectiveSelectionMode: root.selectionMode.length > 0
        ? root.selectionMode
        : (root.isConnected ? "single" : "none")
    readonly property bool useModel: root.model !== undefined && root.model !== null && root.model.length > 0

    property var _customKids: []
    property var _customHandlers: []
    property int _customPressedIndex: -1

    readonly property int groupSpacing: {
        if (root.isConnected)
            return M3Tokens.dp(2);
        switch (root.size) {
        case "xs":
            return M3Tokens.dp(18);
        case "s":
            return M3Tokens.dp(12);
        default: // "m", "l", "xl"
            return M3Tokens.dp(8);
        }
    }

    readonly property real connectedInnerRadius: {
        switch (root.size) {
        case "xs":
            return M3Tokens.shape.extraSmall;
        case "l":
            return M3Tokens.shape.large;
        case "xl":
            return M3Tokens.shape.largeIncreased;
        default: // "s", "m"
            return M3Tokens.shape.small;
        }
    }

    readonly property real connectedOuterRadius: root.shape === "round"
        ? M3Tokens.shape.full
        : root.connectedInnerRadius

    signal selectionChanged(var indices)
    signal itemClicked(int index)

    function isItemSelected(idx) {
        if (root.effectiveSelectionMode === "single")
            return root.selectedIndex === idx;
        if (root.effectiveSelectionMode === "multi")
            return root.selectedIndices.indexOf(idx) !== -1;
        return false;
    }

    function segmentItemAt(index) {
        if (index < 0)
            return null;
        if (root.useModel)
            return index < modelRepeater.count ? modelRepeater.itemAt(index) : null;
        return index < root._customKids.length ? root._customKids[index] : null;
    }

    function _selectItem(idx) {
        if (root.effectiveSelectionMode === "single") {
            if (root.selectedIndex === idx) {
                if (!root.selectionRequired)
                    root.selectedIndex = -1;
            } else {
                root.selectedIndex = idx;
            }
            root.selectedIndices = root.selectedIndex >= 0 ? [root.selectedIndex] : [];
            root.selectionChanged(root.selectedIndices);
        } else if (root.effectiveSelectionMode === "multi") {
            const next = root.selectedIndices.slice();
            const pos = next.indexOf(idx);
            if (pos !== -1) {
                if (!root.selectionRequired || next.length > 1)
                    next.splice(pos, 1);
            } else {
                next.push(idx);
            }
            root.selectedIndices = next;
            root.selectedIndex = next.length > 0 ? next[0] : -1;
            root.selectionChanged(root.selectedIndices);
        }
        root.itemClicked(idx);
    }

    function _cornerOverride(idx, count, side, selected) {
        if (!root.isConnected)
            return -1;
        if (selected)
            return M3Tokens.shape.full;
        if (count <= 1)
            return root.connectedOuterRadius;
        if (side === "left")
            return idx === 0 ? root.connectedOuterRadius : root.connectedInnerRadius;
        return idx === count - 1 ? root.connectedOuterRadius : root.connectedInnerRadius;
    }

    function _activePressedIndex(count) {
        if (root.pressedIndex >= 0 && root.pressedIndex < count)
            return root.pressedIndex;
        if (root.useModel) {
            for (let i = 0; i < modelRepeater.count; ++i) {
                const item = modelRepeater.itemAt(i);
                if (item && item.item && item.item.pressed)
                    return i;
            }
            return -1;
        }
        if (root._customPressedIndex >= 0 && root._customPressedIndex < count)
            return root._customPressedIndex;
        for (let i = 0; i < root._customKids.length; ++i) {
            const c = root._customKids[i];
            if (c && c.pressed)
                return i;
        }
        return -1;
    }

    function _widthDeltaFor(idx, count, baseW) {
        if (root.isConnected)
            return 0;
        const pIdx = root._activePressedIndex(count);
        if (pIdx < 0 || count < 2)
            return 0;
        const expandPx = Math.round(Math.max(M3Tokens.dp(40), baseW) * root.expansionRatio);
        if (idx === pIdx)
            return expandPx;
        const hasLeft = pIdx - 1 >= 0;
        const hasRight = pIdx + 1 < count;
        if (idx === pIdx - 1)
            return hasRight ? -expandPx / 2 : -expandPx;
        if (idx === pIdx + 1)
            return hasLeft ? -expandPx / 2 : -expandPx;
        return 0;
    }

    function _equalSegmentWidth(count) {
        if (!root.isConnected || !root.fillWidth || count <= 0 || root.width <= 0)
            return 0;
        return Math.max(M3Tokens.size.touchTarget, (root.width - root.groupSpacing * (count - 1)) / count);
    }

    function _disconnectCustomChildren() {
        for (let i = 0; i < root._customHandlers.length; ++i) {
            const h = root._customHandlers[i];
            if (!h || !h.child)
                continue;
            if (h.onPressed && h.child.pressedChanged)
                h.child.pressedChanged.disconnect(h.onPressed);
            if (h.onClicked && h.child.clicked)
                h.child.clicked.disconnect(h.onClicked);
        }
        root._customHandlers = [];
    }

    function _rebuildCustomChildren() {
        root._disconnectCustomChildren();
        if (root.useModel) {
            root._customKids = [];
            root._customPressedIndex = -1;
            return;
        }
        const kids = [];
        for (let i = 0; i < customRow.children.length; ++i) {
            const c = customRow.children[i];
            if (c && c.overrideTopLeftRadius !== undefined)
                kids.push(c);
        }
        const handlers = [];
        for (let i = 0; i < kids.length; ++i) {
            const child = kids[i];
            const idx = i;
            const onPressed = () => {
                if (!root)
                    return;
                root._customPressedIndex = child.pressed ? idx : (root._customPressedIndex === idx ? -1 : root._customPressedIndex);
                root._syncCustomChildren();
            };
            const onClicked = () => {
                if (!root)
                    return;
                root._selectItem(idx);
            };
            if (child.pressedChanged)
                child.pressedChanged.connect(onPressed);
            if (child.clicked)
                child.clicked.connect(onClicked);
            handlers.push({ child: child, onPressed: onPressed, onClicked: onClicked });
        }
        root._customKids = kids;
        root._customHandlers = handlers;
        root._syncCustomChildren();
    }

    function _syncCustomChildren() {
        if (root.useModel)
            return;
        const kids = root._customKids;
        const n = kids.length;
        const eqW = root._equalSegmentWidth(n);
        const minW = eqW > 0
            ? eqW
            : ((root.isConnected && (root.size === "xs" || root.size === "s")) ? M3Tokens.size.touchTarget : 0);
        for (let i = 0; i < n; ++i) {
            const child = kids[i];
            if (!child)
                continue;
            child.size = root.size;
            child.shape = root.shape;
            if (child.toggleable !== undefined)
                child.toggleable = root.effectiveSelectionMode !== "none";
            if (child.autoToggle !== undefined)
                child.autoToggle = false;
            const sel = root.isItemSelected(i);
            if (child.checked !== undefined)
                child.checked = sel;
            const leftR = root._cornerOverride(i, n, "left", sel);
            const rightR = root._cornerOverride(i, n, "right", sel);
            child.overrideTopLeftRadius = leftR;
            child.overrideBottomLeftRadius = leftR;
            child.overrideTopRightRadius = rightR;
            child.overrideBottomRightRadius = rightR;
            child.extraWidthDelta = root._widthDeltaFor(i, n, child.baseWidth || child.implicitWidth);
            if (child.minWidth !== undefined)
                child.minWidth = minW;
        }
    }

    onVariantChanged: root._syncCustomChildren()
    onSizeChanged: root._syncCustomChildren()
    onShapeChanged: root._syncCustomChildren()
    onSelectionModeChanged: root._syncCustomChildren()
    onFillWidthChanged: root._syncCustomChildren()
    onWidthChanged: {
        if (root.isConnected && root.fillWidth)
            root._syncCustomChildren();
    }
    onSelectedIndexChanged: root._syncCustomChildren()
    onSelectedIndicesChanged: root._syncCustomChildren()
    onPressedIndexChanged: root._syncCustomChildren()
    onUseModelChanged: root._rebuildCustomChildren()

    Component.onCompleted: Qt.callLater(() => root._rebuildCustomChildren())
    Component.onDestruction: root._disconnectCustomChildren()

    implicitWidth: root.useModel ? modelRow.implicitWidth : customRow.implicitWidth
    implicitHeight: root.useModel ? modelRow.implicitHeight : customRow.implicitHeight

    Row {
        id: modelRow

        visible: root.useModel
        spacing: root.groupSpacing

        Repeater {
            id: modelRepeater

            model: root.useModel ? root.model : []

            delegate: Loader {
                id: entryLoader

                required property var modelData
                required property int index

                readonly property string itemText: entryLoader.modelData && (entryLoader.modelData.text || entryLoader.modelData.label) ? String(entryLoader.modelData.text || entryLoader.modelData.label) : ""
                readonly property string itemIcon: entryLoader.modelData && entryLoader.modelData.icon ? String(entryLoader.modelData.icon) : ""
                readonly property bool itemEnabled: entryLoader.modelData && entryLoader.modelData.enabled !== undefined ? Boolean(entryLoader.modelData.enabled) : true
                readonly property bool iconOnly: entryLoader.itemText.length === 0 && entryLoader.itemIcon.length > 0
                readonly property bool selected: root.isItemSelected(entryLoader.index)
                readonly property int count: root.useModel ? root.model.length : 0
                readonly property real leftRad: root._cornerOverride(entryLoader.index, entryLoader.count, "left", entryLoader.selected)
                readonly property real rightRad: root._cornerOverride(entryLoader.index, entryLoader.count, "right", entryLoader.selected)
                readonly property real segMinWidth: {
                    const eqW = root._equalSegmentWidth(entryLoader.count);
                    if (eqW > 0)
                        return eqW;
                    return (root.isConnected && (root.size === "xs" || root.size === "s")) ? M3Tokens.size.touchTarget : 0;
                }

                sourceComponent: entryLoader.iconOnly ? iconBtnComp : textBtnComp
            }
        }
    }

    // Hoisted delegate components (defined once per group, not twice per item).
    Component {
        id: textBtnComp

        Button {
            readonly property var slot: parent

            size: root.size
            variant: root.buttonVariant
            shape: root.shape
            toggleable: root.effectiveSelectionMode !== "none"
            autoToggle: false
            minWidth: slot ? slot.segMinWidth : 0
            checked: slot ? slot.selected : false
            text: slot ? slot.itemText : ""
            icon: slot ? slot.itemIcon : ""
            enabled: slot ? slot.itemEnabled : true
            overrideTopLeftRadius: slot ? slot.leftRad : -1
            overrideBottomLeftRadius: slot ? slot.leftRad : -1
            overrideTopRightRadius: slot ? slot.rightRad : -1
            overrideBottomRightRadius: slot ? slot.rightRad : -1
            extraWidthDelta: (root.isConnected || !slot) ? 0 : root._widthDeltaFor(slot.index, slot.count, baseWidth)
            onClicked: if (slot) root._selectItem(slot.index)
        }
    }

    Component {
        id: iconBtnComp

        IconButton {
            readonly property var slot: parent

            size: root.size
            variant: root.buttonVariant
            shape: root.shape
            toggleable: root.effectiveSelectionMode !== "none"
            autoToggle: false
            minWidth: slot ? slot.segMinWidth : 0
            checked: slot ? slot.selected : false
            icon: slot ? slot.itemIcon : ""
            accessibleName: slot && slot.modelData && slot.modelData.accessibleName ? String(slot.modelData.accessibleName) : (slot ? slot.itemIcon : "")
            enabled: slot ? slot.itemEnabled : true
            overrideTopLeftRadius: slot ? slot.leftRad : -1
            overrideBottomLeftRadius: slot ? slot.leftRad : -1
            overrideTopRightRadius: slot ? slot.rightRad : -1
            overrideBottomRightRadius: slot ? slot.rightRad : -1
            extraWidthDelta: (root.isConnected || !slot) ? 0 : root._widthDeltaFor(slot.index, slot.count, baseWidth)
            onClicked: if (slot) root._selectItem(slot.index)
        }
    }

    Row {
        id: customRow

        visible: !root.useModel
        spacing: root.groupSpacing
        onChildrenChanged: Qt.callLater(() => root._rebuildCustomChildren())
    }
}
