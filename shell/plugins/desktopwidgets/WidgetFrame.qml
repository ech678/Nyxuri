// Fork & Trim: end4-pC modules/common/widgets/widgetCanvas/AbstractWidget.qml
// Edit chrome & resize handle inspired by dux-shell and noctalia-legacy-v4.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import "WidgetCatalog.js" as Catalog

Item {
    id: root

    required property var instanceData
    required property var canvasItem
    readonly property string instanceId: String(instanceData?.id || "")
    readonly property var liveData: DesktopWidgetState.instanceById(root.instanceId) || instanceData
    readonly property string widgetKey: String(liveData?.key || "")
    readonly property var catalogEntry: Catalog.byKey(root.widgetKey)
    readonly property var widgetConfig: liveData?.config || ({})
    readonly property real baseWidth: contentLoader.item && contentLoader.item.implicitWidth > 0
        ? contentLoader.item.implicitWidth
        : (catalogEntry ? catalogEntry.defaultSize.width : 200)
    readonly property real baseHeight: contentLoader.item && contentLoader.item.implicitHeight > 0
        ? contentLoader.item.implicitHeight
        : (catalogEntry ? catalogEntry.defaultSize.height : 120)

    readonly property bool editing: DesktopWidgetState.editing
    readonly property bool locked: DesktopWidgetState.locked
    readonly property bool selected: DesktopWidgetState.isSelected(root.instanceId)
    readonly property bool draggable: root.editing && !root.locked

    property bool dragging: false
    property bool resizing: false
    property bool groupDragActive: false
    property real liveX: Number(liveData?.x) || 0
    property real liveY: Number(liveData?.y) || 0
    property real liveScale: Number(liveData?.scale) || 1.0

    readonly property real effectiveScale: root.resizing ? root.liveScale : (Number(liveData?.scale) || 1.0)
    readonly property real effectiveX: (root.dragging || root.groupDragActive) ? root.liveX : Math.max(0, Math.min(Math.max(0, canvasItem.width - width), Number(liveData?.x) || 0))
    readonly property real effectiveY: (root.dragging || root.groupDragActive) ? root.liveY : Math.max(0, Math.min(Math.max(0, canvasItem.height - height), Number(liveData?.y) || 0))

    x: root.effectiveX
    y: root.effectiveY
    z: Number(liveData?.z) || 0
    width: Math.max(48, root.baseWidth * root.effectiveScale)
    height: Math.max(48, root.baseHeight * root.effectiveScale)
    opacity: Number(liveData?.opacity !== undefined ? liveData.opacity : 1.0)

    function snap(val) {
        const gs = canvasItem ? canvasItem.gridSize : 24;
        return Math.round(val / gs) * gs;
    }

    function updateCenterGuide(px, py) {
        if (!canvasItem)
            return;
        const gs = canvasItem.gridSize;
        const cx = px + root.width / 2;
        const cy = py + root.height / 2;
        canvasItem.setCenterActive(Math.abs(cx - canvasItem.width / 2) < gs, Math.abs(cy - canvasItem.height / 2) < gs);
    }

    function updateConfig(key, value) {
        DesktopWidgetState.updateInstanceConfig(root.instanceId, key, value, false);
    }

    Component.onCompleted: {
        if (canvasItem && typeof canvasItem.registerWidget === "function")
            canvasItem.registerWidget(root);
    }

    Component.onDestruction: {
        if (canvasItem && typeof canvasItem.unregisterWidget === "function")
            canvasItem.unregisterWidget(root);
    }

    onLiveXChanged: {
        if (root.dragging && canvasItem)
            canvasItem.updateGroupDrag(root);
    }
    onLiveYChanged: {
        if (root.dragging && canvasItem)
            canvasItem.updateGroupDrag(root);
    }

    // Scaled widget content — disabled hit-testing while editing so clicks select/drag cleanly
    Item {
        id: scaledWrap

        width: root.baseWidth
        height: root.baseHeight
        transform: Scale {
            xScale: root.effectiveScale
            yScale: root.effectiveScale
        }
        enabled: !root.editing

        Loader {
            id: contentLoader

            anchors.fill: parent
            active: root.catalogEntry !== null
            source: root.catalogEntry ? Qt.resolvedUrl(root.catalogEntry.source) : ""
            onLoaded: {
                if (!item)
                    return;
                if (item.hasOwnProperty("instanceData"))
                    item.instanceData = Qt.binding(() => root.liveData);
                if (item.hasOwnProperty("widgetConfig"))
                    item.widgetConfig = Qt.binding(() => root.widgetConfig);
                if (item.hasOwnProperty("showSurface"))
                    item.showSurface = Qt.binding(() => root.liveData ? root.liveData.showBackground !== false : true);
                if (item.hasOwnProperty("frameItem"))
                    item.frameItem = root;
            }
        }
    }

    // Edit-mode overlay: selection, drag, double-click to inspect
    Item {
        anchors.fill: parent
        visible: root.editing
        z: 10

        HoverHandler {
            id: frameHover
        }

        Rectangle {
            anchors.fill: parent
            radius: NexusStyle.rounding.extraLarge
            color: root.selected
                ? Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.08)
                : (frameHover.hovered ? Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.04) : "transparent")
            border.width: root.selected ? 2 : (frameHover.hovered ? 1 : 0)
            border.color: root.selected ? Appearance.m3colors.m3primary : Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.55)
        }

        DragHandler {
            id: dragHandler

            property real startSceneX: 0
            property real startSceneY: 0
            property real startX: 0
            property real startY: 0
            property bool started: false

            target: null
            enabled: root.draggable
            acceptedButtons: Qt.LeftButton

            onActiveChanged: {
                if (active) {
                    started = true;
                    DesktopWidgetState.bringToFront(root.instanceId);
                    if (!DesktopWidgetState.isSelected(root.instanceId))
                        DesktopWidgetState.selectOnly(root.instanceId);
                    startSceneX = centroid.scenePosition.x;
                    startSceneY = centroid.scenePosition.y;
                    startX = root.x;
                    startY = root.y;
                    root.liveX = root.x;
                    root.liveY = root.y;
                    root.dragging = true;
                    root.canvasItem.setDragging(true);
                    root.canvasItem.beginGroupDrag(root);
                } else if (started) {
                    started = false;
                    const dropX = root.liveX;
                    const dropY = root.liveY;
                    // Commit new positions BEFORE disabling dragging so effectiveX/Y
                    // never snaps back to stale instanceData mid-release.
                    root.canvasItem.endGroupDrag(root);
                    root.dragging = false;
                    root.canvasItem.setDragging(false);

                    const gs = root.canvasItem.gridSize;
                    const vLines = [dropX, dropX + root.width];
                    const hLines = [dropY, dropY + root.height];
                    if (Math.abs((dropX + root.width / 2) - root.canvasItem.width / 2) < gs / 2)
                        vLines.push(root.canvasItem.width / 2);
                    if (Math.abs((dropY + root.height / 2) - root.canvasItem.height / 2) < gs / 2)
                        hLines.push(root.canvasItem.height / 2);
                    root.canvasItem.flashLines(vLines, hLines);
                }
            }

            onCentroidChanged: {
                if (!active)
                    return;
                // Use scenePosition (window coordinates) so moving root never feeds back
                // into the delta calculation.
                let nx = startX + (centroid.scenePosition.x - startSceneX);
                let ny = startY + (centroid.scenePosition.y - startSceneY);
                if (DesktopWidgetState.gridSnap) {
                    nx = root.snap(nx);
                    ny = root.snap(ny);
                }
                nx = Math.max(0, Math.min(Math.max(0, root.canvasItem.width - root.width), nx));
                ny = Math.max(0, Math.min(Math.max(0, root.canvasItem.height - root.height), ny));
                root.liveX = nx;
                root.liveY = ny;
                root.updateCenterGuide(nx, ny);
            }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: eventPoint => {
                DesktopWidgetState.bringToFront(root.instanceId);
                if (eventPoint.modifiers & Qt.ControlModifier)
                    DesktopWidgetState.toggleSelected(root.instanceId);
                else
                    DesktopWidgetState.selectOnly(root.instanceId);
            }
            onDoubleTapped: {
                DesktopWidgetState.selectOnly(root.instanceId);
                DesktopWidgetState.inspectedId = root.instanceId;
            }
        }

        // Top-right action chips while selected or hovered
        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: -14
            anchors.rightMargin: 8
            spacing: NexusStyle.spacing.extraSmall
            visible: root.selected || frameHover.hovered
            z: 20

            IconButton {
                controlSize: 28
                iconSize: 16
                variant: "tonal"
                iconName: "tune"
                tooltipText: I18n.tr("Configure widget")
                onClicked: {
                    DesktopWidgetState.selectOnly(root.instanceId);
                    DesktopWidgetState.inspectedId = DesktopWidgetState.inspectedId === root.instanceId ? "" : root.instanceId;
                }
            }

            IconButton {
                controlSize: 28
                iconSize: 16
                variant: "tonal"
                iconName: "close"
                tooltipText: I18n.tr("Remove widget")
                onClicked: DesktopWidgetState.removeInstances([root.instanceId])
            }
        }

        // Bottom-right corner scale handle (adapted from noctalia-legacy-v4)
        Rectangle {
            id: resizeHandle

            visible: root.selected && !root.locked
            width: 22
            height: 22
            radius: NexusStyle.rounding.full
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -10
            anchors.bottomMargin: -10
            color: Appearance.m3colors.m3primary
            border.width: 2
            border.color: Appearance.m3colors.m3surface
            z: 20

            HoverHandler {
                cursorShape: Qt.SizeFDiagCursor
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "open_in_full"
                iconSize: 12
                color: Appearance.m3colors.m3onPrimary
            }

            DragHandler {
                property real startScale: 1.0
                property real startDist: 100
                property real originSceneX: 0
                property real originSceneY: 0
                property bool started: false

                target: null
                acceptedButtons: Qt.LeftButton

                onActiveChanged: {
                    if (active) {
                        started = true;
                        startScale = Number(root.liveData?.scale) || 1.0;
                        const origin = root.mapToItem(null, 0, 0);
                        originSceneX = origin.x;
                        originSceneY = origin.y;
                        const dx = centroid.scenePosition.x - originSceneX;
                        const dy = centroid.scenePosition.y - originSceneY;
                        startDist = Math.max(40, Math.hypot(dx, dy));
                        root.liveScale = startScale;
                        root.resizing = true;
                    } else if (started) {
                        started = false;
                        // Commit scale BEFORE disabling resizing so the frame never snaps back.
                        DesktopWidgetState.updateInstance(root.instanceId, {
                            scale: Math.round(root.liveScale * 100) / 100
                        }, true);
                        root.resizing = false;
                    }
                }

                onCentroidChanged: {
                    if (!active)
                        return;
                    const dx = centroid.scenePosition.x - originSceneX;
                    const dy = centroid.scenePosition.y - originSceneY;
                    const dist = Math.max(40, Math.hypot(dx, dy));
                    const nextScale = Math.max(0.5, Math.min(2.5, startScale * (dist / startDist)));
                    root.liveScale = nextScale;
                }
            }
        }
    }

    Behavior on x {
        enabled: !root.dragging && !root.groupDragActive && !root.resizing
        NumberAnimation {
            duration: Appearance.animation.expressiveFastEffects.duration
            easing.type: Appearance.animation.expressiveFastEffects.type
            easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
        }
    }

    Behavior on y {
        enabled: !root.dragging && !root.groupDragActive && !root.resizing
        NumberAnimation {
            duration: Appearance.animation.expressiveFastEffects.duration
            easing.type: Appearance.animation.expressiveFastEffects.type
            easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
        }
    }
}
