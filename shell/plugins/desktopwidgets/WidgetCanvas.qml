// Fork & Trim: end4-pC modules/common/widgets/widgetCanvas/WidgetCanvas.qml
// Dynamic grid pitch adapted from noctalia-legacy-v4 DraggableDesktopWidget.qml.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons

MouseArea {
    id: root

    required property string screenName
    readonly property bool isWidgetCanvas: true
    readonly property bool editActive: DesktopWidgetState.editing
    readonly property bool gridVisible: root.editActive && DesktopWidgetState.gridSnap && root.showGrid

    // Dynamic grid size so lines pass cleanly through the screen center
    readonly property int gridSize: {
        const w = Math.round(root.width);
        const h = Math.round(root.height);
        if (w <= 0 || h <= 0)
            return 24;
        const base = Math.max(16, Math.min(48, Math.round(w * 0.015)));
        const cx = w / 2;
        const cy = h / 2;
        let best = base;
        let bestDist = Infinity;
        for (let off = -8; off <= 8; ++off) {
            const cand = base + off;
            if (cand < 16 || cand > 48)
                continue;
            const d = Math.abs(cx % cand) + Math.abs(cy % cand);
            if (d === 0)
                return cand;
            if (d < bestDist) {
                bestDist = d;
                best = cand;
            }
        }
        return best;
    }

    property bool showGrid: false
    property bool centerXActive: false
    property bool centerYActive: false

    property var registeredWidgets: []
    property bool selecting: false
    property point selectionStartPoint: Qt.point(0, 0)
    property rect selectionRect: Qt.rect(0, 0, 0, 0)

    property var groupDragMemberStarts: []
    property real groupDragStartX: 0
    property real groupDragStartY: 0
    property bool groupDragHistoryRecorded: false

    signal widgetsChanged

    acceptedButtons: root.editActive ? (Qt.LeftButton | Qt.RightButton) : Qt.NoButton

    function setDragging(active) {
        root.showGrid = active;
        if (!active) {
            root.centerXActive = false;
            root.centerYActive = false;
        }
    }

    function setCenterActive(xActive, yActive) {
        root.centerXActive = xActive;
        root.centerYActive = yActive;
    }

    function registerWidget(widget) {
        if (!widget || root.registeredWidgets.indexOf(widget) !== -1)
            return;
        root.registeredWidgets = root.registeredWidgets.concat([widget]);
        root.widgetsChanged();
    }

    function unregisterWidget(widget) {
        root.registeredWidgets = root.registeredWidgets.filter(w => w !== widget);
        root.widgetsChanged();
    }

    function widgetById(id) {
        const key = String(id || "");
        for (let i = 0; i < root.registeredWidgets.length; ++i) {
            if (root.registeredWidgets[i].instanceId === key)
                return root.registeredWidgets[i];
        }
        return null;
    }

    function rectsIntersect(a, b) {
        return a.x < b.x + b.width && a.x + a.width > b.x
            && a.y < b.y + b.height && a.y + a.height > b.y;
    }

    function selectWithinRect(rect) {
        const hits = [];
        for (let i = 0; i < root.registeredWidgets.length; ++i) {
            const w = root.registeredWidgets[i];
            const wRect = Qt.rect(w.x, w.y, w.width, w.height);
            if (root.rectsIntersect(rect, wRect))
                hits.push(w.instanceId);
        }
        DesktopWidgetState.selectedIds = hits;
    }

    function beginGroupDrag(initiator) {
        root.groupDragHistoryRecorded = false;
        if (!DesktopWidgetState.isSelected(initiator.instanceId)) {
            root.groupDragMemberStarts = [];
            return;
        }
        root.groupDragStartX = initiator.liveX;
        root.groupDragStartY = initiator.liveY;
        root.groupDragMemberStarts = root.registeredWidgets
            .filter(w => DesktopWidgetState.isSelected(w.instanceId) && w !== initiator)
            .map(w => ({ widget: w, startX: w.x, startY: w.y }));
        for (let i = 0; i < root.groupDragMemberStarts.length; ++i) {
            const entry = root.groupDragMemberStarts[i];
            entry.widget.liveX = entry.startX;
            entry.widget.liveY = entry.startY;
            entry.widget.groupDragActive = true;
        }
    }

    function updateGroupDrag(initiator) {
        if (root.groupDragMemberStarts.length === 0)
            return;
        const dx = initiator.liveX - root.groupDragStartX;
        const dy = initiator.liveY - root.groupDragStartY;
        for (let i = 0; i < root.groupDragMemberStarts.length; ++i) {
            const entry = root.groupDragMemberStarts[i];
            entry.widget.liveX = Math.max(0, Math.min(root.width - entry.widget.width, entry.startX + dx));
            entry.widget.liveY = Math.max(0, Math.min(root.height - entry.widget.height, entry.startY + dy));
        }
    }

    function endGroupDrag(initiator) {
        const members = root.groupDragMemberStarts.slice();
        const patches = [{
            id: initiator.instanceId,
            patch: { x: Math.round(initiator.liveX), y: Math.round(initiator.liveY) }
        }];
        for (let i = 0; i < members.length; ++i) {
            const w = members[i].widget;
            patches.push({
                id: w.instanceId,
                patch: { x: Math.round(w.liveX), y: Math.round(w.liveY) }
            });
        }
        root.groupDragMemberStarts = [];
        // Commit BEFORE clearing groupDragActive so members never snap back to stale coordinates.
        DesktopWidgetState.updateInstancesBatch(patches, true);
        for (let i = 0; i < members.length; ++i)
            members[i].widget.groupDragActive = false;
    }

    function nudgeSelected(dx, dy) {
        const ids = DesktopWidgetState.selectedIds;
        if (!ids || ids.length === 0 || DesktopWidgetState.locked)
            return false;
        const patches = [];
        for (let i = 0; i < ids.length; ++i) {
            const inst = DesktopWidgetState.instanceById(ids[i]);
            if (!inst)
                continue;
            const wItem = root.widgetById(inst.id);
            const maxX = Math.max(0, root.width - (wItem ? wItem.width : 100));
            const maxY = Math.max(0, root.height - (wItem ? wItem.height : 100));
            patches.push({
                id: inst.id,
                patch: {
                    x: Math.round(Math.max(0, Math.min(maxX, inst.x + dx))),
                    y: Math.round(Math.max(0, Math.min(maxY, inst.y + dy)))
                }
            });
        }
        if (patches.length > 0)
            DesktopWidgetState.updateInstancesBatch(patches, true);
        return patches.length > 0;
    }

    function flashLines(verticalPositions, horizontalPositions) {
        if (!DesktopWidgetState.showSnapLines)
            return;
        for (let i = 0; i < verticalPositions.length; ++i)
            flashLineComponent.createObject(root, { vertical: true, linePos: verticalPositions[i] });
        for (let i = 0; i < horizontalPositions.length; ++i)
            flashLineComponent.createObject(root, { vertical: false, linePos: horizontalPositions[i] });
    }

    onPressed: mouse => {
        if (!root.editActive)
            return;
        if (mouse.button === Qt.RightButton) {
            DesktopWidgetState.clearSelection();
            return;
        }
        if (DesktopWidgetState.locked)
            return;
        root.selecting = true;
        root.selectionStartPoint = Qt.point(mouse.x, mouse.y);
        root.selectionRect = Qt.rect(mouse.x, mouse.y, 0, 0);
        if (!(mouse.modifiers & Qt.ControlModifier))
            DesktopWidgetState.clearSelection();
    }

    onPositionChanged: mouse => {
        if (!root.selecting)
            return;
        const sx = root.selectionStartPoint.x;
        const sy = root.selectionStartPoint.y;
        root.selectionRect = Qt.rect(Math.min(sx, mouse.x), Math.min(sy, mouse.y), Math.abs(mouse.x - sx), Math.abs(mouse.y - sy));
        root.selectWithinRect(root.selectionRect);
    }

    onReleased: {
        root.selecting = false;
    }

    // Subtle dot/cross grid shown only while dragging in edit mode
    Repeater {
        id: crossRepeater

        readonly property int cols: Math.ceil(root.width / root.gridSize) + 1
        readonly property int rows: Math.ceil(root.height / root.gridSize) + 1
        model: root.gridVisible ? cols * rows : 0

        delegate: Item {
            id: crossPoint

            required property int index
            readonly property int col: index % crossRepeater.cols
            readonly property int row: Math.floor(index / crossRepeater.cols)
            readonly property int crossSize: 5

            x: col * root.gridSize - crossSize / 2
            y: row * root.gridSize - crossSize / 2
            width: crossSize
            height: crossSize

            Rectangle {
                anchors.centerIn: parent
                width: crossPoint.crossSize
                height: 1
                color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.55)
            }
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: crossPoint.crossSize
                color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.55)
            }
        }
    }

    // Magnetic center guides
    Rectangle {
        visible: root.editActive && root.showGrid
        x: root.width / 2 - width / 2
        width: root.centerXActive ? 2 : 1
        height: root.height
        color: root.centerXActive ? Appearance.m3colors.m3primary : Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.65)
        opacity: root.centerXActive ? 0.95 : 0.6
        z: 9990
    }

    Rectangle {
        visible: root.editActive && root.showGrid
        y: root.height / 2 - height / 2
        width: root.width
        height: root.centerYActive ? 2 : 1
        color: root.centerYActive ? Appearance.m3colors.m3primary : Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.65)
        opacity: root.centerYActive ? 0.95 : 0.6
        z: 9990
    }

    // Rubber-band marquee selection rectangle
    Rectangle {
        visible: root.selecting
        x: root.selectionRect.x
        y: root.selectionRect.y
        width: root.selectionRect.width
        height: root.selectionRect.height
        radius: NexusStyle.rounding.extraSmall
        color: Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.14)
        border.width: 1
        border.color: Appearance.m3colors.m3primary
        z: 9995
    }

    Component {
        id: flashLineComponent

        Rectangle {
            id: flashLine

            property bool vertical: true
            property real linePos: 0

            color: Appearance.m3colors.m3primary
            x: vertical ? linePos : 0
            y: vertical ? 0 : linePos
            width: vertical ? 2 : root.width
            height: vertical ? root.height : 2
            z: 9992

            NumberAnimation on opacity {
                from: 0.85
                to: 0
                duration: 900
                easing.type: Easing.OutCubic
                running: true
                onFinished: flashLine.destroy()
            }
        }
    }
}
