pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import "."

Item {
    id: root

    property bool vertical: false
    property string dockPosition: DockService.position
    readonly property bool floatStyle: DockService.style === "float"
    readonly property bool pillStyle: DockService.style === "pill"
    readonly property var toplevelsByKey: DockService.toplevelsByKey

    property int floatHoveredIndex: -1
    Timer {
        id: floatHoverResetTimer
        interval: 32
        repeat: false
        onTriggered: root.floatHoveredIndex = -1
    }

    property Item lastHoveredButton: null
    property bool buttonHovered: false
    property bool contextMenuPending: false
    property Item contextMenuSourceButton: null
    property var pendingContextMenuModel: []
    property real contextMenuAnchorX: 0
    property real contextMenuAnchorY: 0
    property real contextMenuAnchorWidth: 1
    property real contextMenuAnchorHeight: 1
    readonly property bool contextMenuOpen: contextMenuPending || dockContextMenu.active
    readonly property bool requestDockShow: contextMenuOpen || dragActive
    property bool _suppressNextClick: false

    function requestContextMenu(button, model) {
        if (!button || dragActive)
            return;
        const anchorPoint = button.mapToItem(root, 0, 0);
        contextMenuAnchorX = anchorPoint.x;
        contextMenuAnchorY = anchorPoint.y;
        contextMenuAnchorWidth = Math.max(1, button.width);
        contextMenuAnchorHeight = Math.max(1, button.height);
        contextMenuSourceButton = button;
        pendingContextMenuModel = model ?? [];
        contextMenuPending = true;

        if (dockContextMenu.active)
            dockContextMenu.active = false;

        Qt.callLater(() => root._openPendingContextMenu());
    }

    function _openPendingContextMenu() {
        if (!contextMenuPending || dragActive || !contextMenuSourceButton) {
            contextMenuPending = false;
            pendingContextMenuModel = [];
            contextMenuSourceButton = null;
            return;
        }
        dockContextMenu.model = pendingContextMenuModel;
        dockContextMenu.requestOpen();
        contextMenuPending = false;
        Qt.callLater(() => {
            if (dockContextMenu.active)
                dockContextMenu.updateAnchor();
        });
    }

    function closeContextMenu(immediate) {
        contextMenuPending = false;
        pendingContextMenuModel = [];
        contextMenuSourceButton = null;
        if (!dockContextMenu.active)
            return;
        if (immediate)
            dockContextMenu.active = false;
        else
            dockContextMenu.close();
    }

    Layout.fillHeight: !vertical
    Layout.fillWidth: vertical
    implicitWidth: listView.contentWidth
    implicitHeight: listView.contentHeight

    // Drag & Drop state
    readonly property bool dragEnabled: DockService.enableDragReorder
    property bool dragActive: false
    property int dragIndex: -1
    property int dropTargetIndex: -1
    property string dragKey: ""
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragCurrentX: 0
    property real dragCurrentY: 0

    property bool dropSettlingActive: false
    property string dropSettleKey: ""
    property real dropSettleOffsetX: 0
    property real dropSettleOffsetY: 0
    readonly property real dragThreshold: 14

    function getDragDisplacement(itemIndex) {
        if (!dragActive || dragIndex < 0 || dropTargetIndex < 0)
            return 0;
        if (itemIndex === dragIndex)
            return 0;

        const draggedItem = listView.itemAtIndex(dragIndex);
        const step = draggedItem
            ? (vertical ? draggedItem.height : draggedItem.width) + listView.spacing
            : 52 + listView.spacing;

        if (dragIndex < dropTargetIndex) {
            if (itemIndex > dragIndex && itemIndex <= dropTargetIndex)
                return -step;
        } else if (dragIndex > dropTargetIndex) {
            if (itemIndex >= dropTargetIndex && itemIndex < dragIndex)
                return step;
        }
        return 0;
    }

    function startDrag(index, key, listX, listY) {
        if (!dragEnabled)
            return;
        closeContextMenu(true);

        dragIndex = index;
        dragKey = key;
        dragStartX = listX;
        dragStartY = listY;
        dragCurrentX = listX;
        dragCurrentY = listY;
        dropTargetIndex = index;
        dragActive = true;
    }

    function updateDrag(listX, listY) {
        if (!dragActive || dragIndex < 0)
            return;
        dragCurrentX = listX;
        dragCurrentY = listY;

        const items = DockService.dockItems;
        const count = items.length;
        if (count === 0)
            return;

        let bestIndex = dropTargetIndex;
        let bestDist = Infinity;
        for (let i = 0; i < count; i++) {
            const item = listView.itemAtIndex(i);
            if (!item)
                continue;
            const midX = item.x + item.width / 2;
            const midY = item.y + item.height / 2;
            const dist = vertical ? Math.abs(listY - midY) : Math.abs(listX - midX);
            if (dist < bestDist) {
                bestDist = dist;
                bestIndex = i;
            }
        }

        if (bestIndex >= 0 && bestIndex < count && items[bestIndex].isSeparator) {
            const movingForward = vertical ? (listY > dragStartY) : (listX > dragStartX);
            if (movingForward && bestIndex + 1 < count)
                bestIndex++;
            else if (!movingForward && bestIndex - 1 >= 0)
                bestIndex--;
        }
        dropTargetIndex = bestIndex;
    }

    function endDrag() {
        if (!dragActive)
            return;
        const items = DockService.dockItems;
        const fromItem = items[dragIndex];
        const toItem = items[dropTargetIndex];

        dropSettleKey = fromItem ? String(fromItem.key || "") : dragKey;
        dropSettleOffsetX = 0;
        dropSettleOffsetY = 0;
        dropSettlingActive = true;

        if (dragIndex >= 0 && dropTargetIndex >= 0 && dragIndex !== dropTargetIndex && fromItem && toItem)
            DockService.reorderApps(fromItem.key, toItem.key);

        _resetDragState(false);
        dropSettleResetTimer.restart();
    }

    function cancelDrag() {
        _resetDragState(true);
    }

    function _resetDragState(clearDropSettle) {
        dragActive = false;
        dragIndex = -1;
        dropTargetIndex = -1;
        dragKey = "";
        dragStartX = 0;
        dragStartY = 0;
        dragCurrentX = 0;
        dragCurrentY = 0;
        if (clearDropSettle) {
            dropSettleResetTimer.stop();
            dropSettlingActive = false;
            dropSettleKey = "";
            dropSettleOffsetX = 0;
            dropSettleOffsetY = 0;
        }
    }

    Timer {
        id: dropSettleResetTimer
        interval: 2
        repeat: false
        onTriggered: {
            root.dropSettlingActive = false;
            root.dropSettleKey = "";
            root.dropSettleOffsetX = 0;
            root.dropSettleOffsetY = 0;
        }
    }

    ListView {
        id: listView
        spacing: root.floatStyle ? 4 : (root.pillStyle ? 6 : 2)
        orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
        anchors {
            top: root.vertical ? undefined : parent.top
            bottom: root.vertical ? undefined : parent.bottom
            left: root.vertical ? parent.left : undefined
            right: root.vertical ? parent.right : undefined
        }
        implicitWidth: contentWidth
        implicitHeight: contentHeight
        interactive: false

        Behavior on implicitWidth {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementResize.duration
                easing.type: Appearance.animation.elementResize.type
                easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
            }
        }
        Behavior on implicitHeight {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementResize.duration
                easing.type: Appearance.animation.elementResize.type
                easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
            }
        }

        readonly property bool _animOk: Appearance.animationsEnabled && !root.dragActive

        add: Transition {
            enabled: listView._animOk
            NumberAnimation {
                properties: "opacity,scale"
                from: 0
                to: 1
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }
        remove: Transition {
            enabled: listView._animOk
            NumberAnimation {
                properties: "opacity,scale"
                to: 0
                duration: Appearance.animation.emphasizedAccel.duration
                easing.type: Appearance.animation.emphasizedAccel.type
                easing.bezierCurve: Appearance.animation.emphasizedAccel.bezierCurve
            }
        }
        displaced: Transition {}
        addDisplaced: Transition {}
        removeDisplaced: Transition {}
        move: Transition {}
        moveDisplaced: Transition {}

        model: ScriptModel {
            objectProp: "key"
            values: DockService.enabled ? DockService.dockItems : []
        }

        delegate: DockAppButton {
            id: dockDelegate
            required property var modelData
            required property int index

            appToplevel: modelData
            appListRoot: root
            listIndex: index
            vertical: root.vertical
            dockPosition: root.dockPosition

            anchors.verticalCenter: !root.vertical ? parent?.verticalCenter : undefined
            anchors.horizontalCenter: root.vertical ? parent?.horizontalCenter : undefined

            onButtonHoveredChanged: {
                if (root.floatStyle) {
                    if (buttonHovered) {
                        floatHoverResetTimer.stop();
                        root.floatHoveredIndex = index;
                    } else {
                        floatHoverResetTimer.restart();
                    }
                }
            }

            readonly property bool isBeingDragged: root.dragActive && root.dragIndex === index
            readonly property bool isDropTarget: root.dragActive && root.dropTargetIndex === index && root.dragIndex !== index
            readonly property bool isDropSettling: !isBeingDragged && root.dropSettleKey !== "" && root.dropSettleKey === (appToplevel?.key ?? "")
            readonly property real dragDisplacement: root.getDragDisplacement(index)

            property real _dragOffsetX: isBeingDragged ? (root.dragCurrentX - root.dragStartX) : 0
            property real _dragOffsetY: isBeingDragged ? (root.dragCurrentY - root.dragStartY) : 0

            transform: Translate {
                x: dockDelegate.isBeingDragged
                    ? (root.vertical ? 0 : dockDelegate._dragOffsetX)
                    : dockDelegate.isDropSettling
                        ? (root.vertical ? 0 : root.dropSettleOffsetX)
                        : (root.vertical ? 0 : dockDelegate.dragDisplacement)
                y: dockDelegate.isBeingDragged
                    ? (root.vertical ? dockDelegate._dragOffsetY : 0)
                    : dockDelegate.isDropSettling
                        ? (root.vertical ? root.dropSettleOffsetY : 0)
                        : (root.vertical ? dockDelegate.dragDisplacement : 0)

                Behavior on x {
                    enabled: Appearance.animationsEnabled && !root.dropSettlingActive && !dockDelegate.isBeingDragged && !dockDelegate.isDropSettling
                    NumberAnimation {
                        duration: Appearance.animation.elementResize.duration
                        easing.type: Appearance.animation.elementResize.type
                        easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
                    }
                }
                Behavior on y {
                    enabled: Appearance.animationsEnabled && !root.dropSettlingActive && !dockDelegate.isBeingDragged && !dockDelegate.isDropSettling
                    NumberAnimation {
                        duration: Appearance.animation.elementResize.duration
                        easing.type: Appearance.animation.elementResize.type
                        easing.bezierCurve: Appearance.animation.elementResize.bezierCurve
                    }
                }
            }

            z: isBeingDragged ? 100 : 0
            scale: isBeingDragged ? 1.08 : (root.floatStyle ? 1.0 : (dockDelegate.appIsActive ? 1.05 : 1.0))
            opacity: isBeingDragged ? 0.8 : (root.dragActive ? 0.85 : 1.0)

            Behavior on scale {
                enabled: Appearance.animationsEnabled && !root.floatStyle
                NumberAnimation {
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
            }
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
            }

            Rectangle {
                visible: dockDelegate.isDropTarget && !dockDelegate.isSeparator
                z: 50
                readonly property bool forward: root.dragIndex >= 0 && root.dragIndex < root.dropTargetIndex
                width: root.vertical ? (parent.width * 0.55) : 3
                height: root.vertical ? 3 : (parent.height * 0.55)
                radius: 1.5
                x: root.vertical
                    ? (parent.width - width) / 2
                    : (forward ? parent.width + (listView.spacing - width) / 2 : -(listView.spacing + width) / 2)
                y: root.vertical
                    ? (forward ? parent.height + (listView.spacing - height) / 2 : -(listView.spacing + height) / 2)
                    : (parent.height - height) / 2
                color: Appearance.colors.colPrimary
                opacity: dockDelegate.isDropTarget ? 0.9 : 0
            }

            property real _pressMouseX: 0
            property real _pressMouseY: 0
            property bool _hasPressPos: false
            property bool _dragPrimed: false
            property bool _longPressTriggered: false

            Timer {
                id: _dockPrimeTimer
                interval: 160
                onTriggered: dockDelegate._dragPrimed = true
            }

            dragDownAction: event => {
                if (!root.dragEnabled || dockDelegate.isSeparator)
                    return;
                _longPressTriggered = false;
                _dragPrimed = false;
                _pressMouseX = event.x;
                _pressMouseY = event.y;
                _hasPressPos = true;
                _dockPrimeTimer.restart();
            }

            dragMoveAction: event => {
                if (!dockDelegate.down || !_hasPressPos)
                    return;
                const dx = event.x - _pressMouseX;
                const dy = event.y - _pressMouseY;
                const dist2 = dx * dx + dy * dy;

                if (_dockPrimeTimer.running && !_dragPrimed) {
                    if (dist2 > root.dragThreshold * root.dragThreshold)
                        _dockPrimeTimer.stop();
                    return;
                }

                if (_dragPrimed && !root.dragActive && dist2 > root.dragThreshold * root.dragThreshold) {
                    _longPressTriggered = true;
                    const listPos = dockDelegate.mapToItem(listView, _pressMouseX, _pressMouseY);
                    root.startDrag(dockDelegate.index, dockDelegate.appKey, listPos.x, listPos.y);
                }

                if (root.dragActive && root.dragIndex === dockDelegate.index) {
                    const listPos = dockDelegate.mapToItem(listView, event.x, event.y);
                    root.updateDrag(listPos.x, listPos.y);
                }
            }

            dragReleaseAction: () => {
                _dockPrimeTimer.stop();
                _dragPrimed = false;
                if (dockDelegate._longPressTriggered) {
                    if (root.dragActive && root.dragIndex === dockDelegate.index)
                        root.endDrag();
                    root._suppressNextClick = true;
                    Qt.callLater(() => {
                        if (root._suppressNextClick)
                            root._suppressNextClick = false;
                    });
                    dockDelegate._longPressTriggered = false;
                }
                _hasPressPos = false;
            }

            dragCancelAction: () => {
                _dockPrimeTimer.stop();
                _dragPrimed = false;
                if (_longPressTriggered && root.dragActive && root.dragIndex === dockDelegate.index)
                    root.endDrag();
                _longPressTriggered = false;
                _hasPressPos = false;
            }
        }
    }

    Item {
        id: contextMenuAnchor
        x: root.contextMenuAnchorX
        y: root.contextMenuAnchorY
        width: root.contextMenuAnchorWidth
        height: root.contextMenuAnchorHeight
    }

    DockContextMenu {
        id: dockContextMenu
        anchorItem: contextMenuAnchor
        anchorHovered: root.contextMenuSourceButton?.buttonHovered ?? false
        onActiveChanged: {
            if (!active && !root.contextMenuPending) {
                root.pendingContextMenuModel = [];
                root.contextMenuSourceButton = null;
            }
        }
    }
}
