import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical ButtonGroup (Standard with neighbor width
// compression, and Connected 2dp replacing deprecated SegmentedButton).
// Supports both data-driven `model` arrays and declarative child items.
Item {
    id: root

    property string variant: "standard"      // "standard" | "connected"
    property string size: "s"                // "xs" | "s" | "m" | "l" | "xl"
    property string shape: "round"           // "round" | "square"
    property string buttonVariant: "tonal"   // "filled" | "tonal" | "elevated" | "outlined"
    property string selectionMode: ""        // "" (auto) | "none" | "single" | "multi"
    property bool selectionRequired: false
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

    function _syncCustomChildren() {
        if (root.useModel)
            return;
        const kids = [];
        for (let i = 0; i < customRow.children.length; ++i) {
            const c = customRow.children[i];
            if (c && c.overrideTopLeftRadius !== undefined)
                kids.push(c);
        }
        const n = kids.length;
        for (let i = 0; i < n; ++i) {
            const child = kids[i];
            child.size = root.size;
            child.shape = root.shape;
            const sel = root.isItemSelected(i);
            const leftR = root._cornerOverride(i, n, "left", sel);
            const rightR = root._cornerOverride(i, n, "right", sel);
            child.overrideTopLeftRadius = leftR;
            child.overrideBottomLeftRadius = leftR;
            child.overrideTopRightRadius = rightR;
            child.overrideBottomRightRadius = rightR;
            child.extraWidthDelta = root._widthDeltaFor(i, n, child.baseWidth || child.implicitWidth);
            if (child.minWidth !== undefined)
                child.minWidth = (root.isConnected && (root.size === "xs" || root.size === "s")) ? M3Tokens.size.touchTarget : 0;
        }
    }

    onVariantChanged: root._syncCustomChildren()
    onSizeChanged: root._syncCustomChildren()
    onShapeChanged: root._syncCustomChildren()
    onSelectedIndexChanged: root._syncCustomChildren()
    onSelectedIndicesChanged: root._syncCustomChildren()
    onPressedIndexChanged: root._syncCustomChildren()
    Component.onCompleted: Qt.callLater(() => root._syncCustomChildren())

    implicitWidth: root.useModel ? modelRow.implicitWidth : customRow.implicitWidth
    implicitHeight: root.useModel ? modelRow.implicitHeight : customRow.implicitHeight
    width: implicitWidth
    height: implicitHeight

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

                readonly property string itemText: entryLoader.modelData && entryLoader.modelData.text ? String(entryLoader.modelData.text) : ""
                readonly property string itemIcon: entryLoader.modelData && entryLoader.modelData.icon ? String(entryLoader.modelData.icon) : ""
                readonly property bool itemEnabled: entryLoader.modelData && entryLoader.modelData.enabled !== undefined ? Boolean(entryLoader.modelData.enabled) : true
                readonly property bool iconOnly: entryLoader.itemText.length === 0 && entryLoader.itemIcon.length > 0
                readonly property bool selected: root.isItemSelected(entryLoader.index)
                readonly property int count: root.useModel ? root.model.length : 0
                readonly property real leftRad: root._cornerOverride(entryLoader.index, entryLoader.count, "left", entryLoader.selected)
                readonly property real rightRad: root._cornerOverride(entryLoader.index, entryLoader.count, "right", entryLoader.selected)

                sourceComponent: entryLoader.iconOnly ? iconBtnComp : textBtnComp

                Component {
                    id: textBtnComp

                    M3Button {
                        size: root.size
                        variant: root.buttonVariant
                        shape: root.shape
                        toggleable: root.effectiveSelectionMode !== "none"
                        autoToggle: false
                        minWidth: (root.isConnected && (root.size === "xs" || root.size === "s")) ? M3Tokens.size.touchTarget : 0
                        checked: entryLoader.selected
                        text: entryLoader.itemText
                        icon: entryLoader.itemIcon
                        enabled: entryLoader.itemEnabled
                        overrideTopLeftRadius: entryLoader.leftRad
                        overrideBottomLeftRadius: entryLoader.leftRad
                        overrideTopRightRadius: entryLoader.rightRad
                        overrideBottomRightRadius: entryLoader.rightRad
                        extraWidthDelta: root._widthDeltaFor(entryLoader.index, entryLoader.count, baseWidth)
                        onClicked: root._selectItem(entryLoader.index)
                    }
                }

                Component {
                    id: iconBtnComp

                    M3IconButton {
                        size: root.size
                        variant: root.buttonVariant
                        shape: root.shape
                        toggleable: root.effectiveSelectionMode !== "none"
                        autoToggle: false
                        minWidth: (root.isConnected && (root.size === "xs" || root.size === "s")) ? M3Tokens.size.touchTarget : 0
                        checked: entryLoader.selected
                        icon: entryLoader.itemIcon
                        accessibleName: entryLoader.modelData && entryLoader.modelData.accessibleName ? String(entryLoader.modelData.accessibleName) : entryLoader.itemIcon
                        enabled: entryLoader.itemEnabled
                        overrideTopLeftRadius: entryLoader.leftRad
                        overrideBottomLeftRadius: entryLoader.leftRad
                        overrideTopRightRadius: entryLoader.rightRad
                        overrideBottomRightRadius: entryLoader.rightRad
                        extraWidthDelta: root._widthDeltaFor(entryLoader.index, entryLoader.count, baseWidth)
                        onClicked: root._selectItem(entryLoader.index)
                    }
                }
            }
        }
    }

    Row {
        id: customRow

        visible: !root.useModel
        spacing: root.groupSpacing
        onChildrenChanged: Qt.callLater(() => root._syncCustomChildren())
    }
}
