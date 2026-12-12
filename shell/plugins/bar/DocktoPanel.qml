import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.commons
import qs.commons.i18n
import qs.ui
import "BarStyle.js" as BarStyle

Item {
    id: root

    // Upstream hardcoded 23/28 against its own fixed 40px bar. iNiR's bar
    // height is user-configurable (bar.height), so at anything but 40 the
    // icons floated as small chips in a taller bar. Scale off the real bar
    // size and let bar.m3.dockToPanel.* override with an explicit px value.
    property var widgetEntry: null
    property var widgetBar: null
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property real slotSize: root.vertical ? root.barAxes.verticalThickness : root.barAxes.barThickness
    readonly property real naturalIconSize: Math.round(root.slotSize * 0.62)
    readonly property real naturalButtonSize: Math.round(root.slotSize * 0.78)
    readonly property real requestedIconSize: root.naturalIconSize
    readonly property real requestedButtonSize: root.naturalButtonSize
    property real btnSize: Math.max(root.requestedButtonSize, root.requestedIconSize + 4)
    property real iconSize: Math.min(root.requestedIconSize, root.btnSize - 4) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
    property real btnSpacing: 2
    property real buttonPadding: Math.max(2, Math.round(root.btnSize * 0.1))
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    implicitWidth: root.vertical ? Math.max(root.btnSize, flow.implicitWidth) : flow.implicitWidth + 4
    implicitHeight: root.vertical ? flow.implicitHeight + 4 : Math.max(root.btnSize, flow.implicitHeight)

    Item {
        id: pill
        anchors.centerIn: parent
        implicitWidth: flow.implicitWidth + 4
        implicitHeight: flow.implicitHeight + 4

        function toplevelFor(window) {
            return {
                appId: String(window.appId || ""),
                title: String(window.title || ""),
                niriWindowId: Number(window.id ?? -1),
                activated: !!window.isFocused,
                activate: () => CompositorDriver.focusWindow(window.id),
                close: () => CompositorDriver.closeWindow(window.id)
            };
        }

        readonly property var runningApps: {
            const groups = [];
            const indexByAppId = ({});
            const windows = root.runningWindows;
            for (let i = 0; i < windows.length; i += 1) {
                const window = windows[i];
                const appId = String(window.appId || window.app_id || "");
                if (appId.length === 0)
                    continue;
                let group = indexByAppId[appId];
                if (!group) {
                    group = {
                        appId: appId,
                        pinned: root.pinnedApps.indexOf(appId) !== -1,
                        toplevels: []
                    };
                    indexByAppId[appId] = group;
                    groups.push(group);
                }
                group.toplevels.push(root.toplevelFor(window));
            }
            return groups;
        }

        function appEntryFor(appId) {
            const key = String(appId || "").toLowerCase();
            const entry = root.runningApps.find(app => String(app.appId || "").toLowerCase() === key);
            return entry ?? null;
        }

        function deskEntryFor(appId) {
            return ApplicationService.findById(String(appId || ""));
        }

        function launchEntry(entry) {
            if (entry)
                ApplicationService.launchApplication(entry);
        }

        function launchDesktopAction(entry, action) {
            if (!entry || !action)
                return;
            ApplicationService.launchApplicationAction(entry.id, action.id);
        }

        function guessIcon(appId) {
            const entry = root.deskEntryFor(appId);
            return entry && entry.icon ? ApplicationService.iconSource(entry.icon) : ApplicationService.iconSource(String(appId || "application-x-executable"));
        }

        function togglePin(appId) {
            DockPinned.toggle(String(appId || ""));
        }

        readonly property var activeUnpinned: root.runningApps.filter(a => !a.pinned && a.appId !== "SEPARATOR" && a.toplevels.length > 0)
        property bool showSeparator: _workOrder.length > 0 && activeUnpinned.length > 0
        property var _workOrder: pinnedApps.slice()
        property int activeDragVisualIndex: -1
        property bool _dragging: false
        readonly property var focusedWindow: CompositorDriver.focusedWindow
        readonly property int focusedWindowId: Number(root.focusedWindow?.id ?? -1)

        function toplevelIsActive(toplevel): bool {
            if (!toplevel)
                return false;
            if (CompositorDriver.available) {
                if (root.focusedWindowId < 0)
                    return false;
                if (Number(toplevel.niriWindowId ?? -1) === root.focusedWindowId)
                    return true;
                const focusedAppId = String(root.focusedWindow?.app_id ?? "").toLowerCase();
                const toplevelAppId = String(toplevel.appId ?? "").toLowerCase();
                if (focusedAppId.length === 0 || toplevelAppId !== focusedAppId)
                    return false;
                return String(toplevel.title ?? "") === String(root.focusedWindow?.title ?? "");
            }
            return toplevel.activated ?? false;
        }

        function indicatorIsActive(toplevels, index: int): bool {
            if (!toplevels || index < 0 || index >= toplevels.length)
                return false;
            if (index === 2 && toplevels.length > 3)
                return toplevels.slice(2).some(toplevel => root.toplevelIsActive(toplevel));
            return root.toplevelIsActive(toplevels[index]);
        }

        Component.onDestruction: root._dragging = false

        onPinnedAppsChanged: {
            if (!_dragging)
                _workOrder = pinnedApps.slice();
        }

        implicitWidth: vertical ? (isMaterial ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) - 10) : pill.implicitWidth
        implicitHeight: vertical ? pill.implicitHeight : PersonalizationConfig.resolvedBarHeight(root.barAxes)

        function swapSlots(from, to) {
            if (from === to)
                return;
            if (from < 0 || from >= _workOrder.length)
                return;
            if (to < 0 || to >= _workOrder.length)
                return;
            let arr = _workOrder.slice();
            let tmp = arr[from];
            arr[from] = arr[to];
            arr[to] = tmp;
            _workOrder = arr;
        }

        function commitOrder() {
            DockPinned.setPinnedIds(_workOrder.slice());
        }

        Rectangle {
            id: pillRect
            anchors.centerIn: parent
            color: "transparent"
            radius: Appearance.rounding.full

            implicitWidth: root.isMaterial && !root.vertical ? flow.implicitWidth + Math.round(root.btnSize * 0.36) : root.vertical ? (root.isMaterial ? root.btnSize + 6 : PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) - 10) : flow.implicitWidth + 4

            implicitHeight: root.isMaterial && root.vertical ? flow.implicitHeight + Math.round(root.btnSize * 0.36) : root.isMaterial ? root.btnSize + 6 : root.vertical ? flow.implicitHeight + 4 : PersonalizationConfig.resolvedBarHeight(root.barAxes)

            Behavior on implicitWidth {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Behavior on implicitHeight {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            Flow {
                id: flow
                anchors.centerIn: parent
                flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
                spacing: root.btnSpacing

                // ── 1. PINNED APPS ───────────────────────────────────────────
                Repeater {
                    id: pinnedRepeater
                    model: root._workOrder.length

                    delegate: Item {
                        id: slotItem
                        required property int index

                        property string appId: root._workOrder[index] ?? ""
                        readonly property var appEntry: root.appEntryFor(appId)
                        readonly property var deskEntry: root.deskEntryFor(appId)
                        property int _lastFocused: -1

                        width: root.btnSize
                        height: root.btnSize

                        opacity: 1
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 110
                            }
                        }

                        RippleButton {
                            id: pinnedButton
                            anchors.fill: parent
                            buttonRadius: Appearance.rounding.small
                            hoverEnabled: true

                            onClicked: {
                                const entry = slotItem.appEntry;
                                if (!entry || entry.toplevels.length === 0) {
                                    root.launchEntry(slotItem.deskEntry);
                                    return;
                                }
                                const next = (slotItem._lastFocused + 1) % entry.toplevels.length;
                                slotItem._lastFocused = next;
                                entry.toplevels[next].activate();
                            }
                            middleClickAction: () => {
                                root.launchEntry(slotItem.deskEntry);
                            }
                            // Upstream unpinned the app on right click, so a stray
                            // right click silently destroyed the layout. Right click
                            // opens the menu, exactly like iNiR's own dock.
                            altAction: () => {
                                pinnedMenu.requestOpen();
                            }

                            ContextMenu {
                                id: pinnedMenu
                                anchorItem: pinnedButton
                                anchorHovered: pinnedButton.hovered
                                popupAbove: root.barAxes.position === "bottom"
                                popupSide: root.vertical ? (root.barAxes.position === "right" ? Edges.Left : Edges.Right) : 0
                                closeOnHoverLost: false
                                model: [
                                    {
                                        iconName: "open_in_new",
                                        text: I18n.tr("New window"),
                                        monochromeIcon: true,
                                        action: () => root.launchEntry(slotItem.deskEntry)
                                    },
                                    ...((slotItem.deskEntry?.actions?.length ?? 0) > 0 ? slotItem.deskEntry.actions.map(action => ({
                                                    iconName: action.icon ?? "",
                                                    text: action.name,
                                                    action: () => root.launchDesktopAction(slotItem.deskEntry, action)
                                                })).concat({
                                            type: "separator"
                                        }) : []),
                                    {
                                        iconName: "keep_off",
                                        text: I18n.tr("Unpin from dock"),
                                        monochromeIcon: true,
                                        action: () => root.togglePin(slotItem.appId)
                                    },
                                    ...((slotItem.appEntry?.toplevels?.length ?? 0) > 0 ? [
                                            {
                                                type: "separator"
                                            },
                                            {
                                                iconName: "close",
                                                text: slotItem.appEntry.toplevels.length > 1 ? I18n.tr("Close all windows") : I18n.tr("Close window"),
                                                monochromeIcon: true,
                                                action: () => slotItem.appEntry.toplevels.forEach(toplevel => toplevel.close())
                                            }
                                        ] : [])]
                            }

                            contentItem: Item {
                                anchors.centerIn: parent

                                IconImage {
                                    id: pinnedIcon
                                    anchors.centerIn: parent
                                    source: Quickshell.iconPath(root.guessIcon(slotItem.appId), "image-missing")
                                    implicitSize: root.iconSize
                                }

                                Loader {
                                    active: Config.options.dock.monochromeIcons
                                    anchors.fill: pinnedIcon
                                    sourceComponent: Item {
                                        Desaturate {
                                            id: desat
                                            visible: false
                                            anchors.fill: parent
                                            source: pinnedIcon
                                            desaturation: 0.8
                                        }
                                        ColorOverlay {
                                            anchors.fill: desat
                                            source: desat
                                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9)
                                        }
                                    }
                                }

                                Flow {
                                    flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
                                    spacing: 2
                                    anchors {
                                        left: root.vertical ? pinnedIcon.right : undefined
                                        top: root.vertical ? undefined : pinnedIcon.bottom
                                        leftMargin: root.vertical ? 1 : 0
                                        topMargin: root.vertical ? 0 : 1
                                        horizontalCenter: root.vertical ? undefined : parent.horizontalCenter
                                        verticalCenter: root.vertical ? parent.verticalCenter : undefined
                                    }
                                    Repeater {
                                        model: Math.min(slotItem.appEntry?.toplevels?.length ?? 0, 3)
                                        delegate: Rectangle {
                                            required property int index
                                            radius: Appearance.rounding.full
                                            implicitWidth: root.vertical ? 2 : (slotItem.appEntry?.toplevels?.length ?? 0) <= 3 ? 4 : 2
                                            implicitHeight: root.vertical ? ((slotItem.appEntry?.toplevels?.length ?? 0) <= 3 ? 4 : 2) : 2
                                            color: root.indicatorIsActive(slotItem.appEntry?.toplevels, index) ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.4)
                                        }
                                    }
                                }
                            }
                        }

                        DragHandler {
                            id: dragHandler
                            target: null
                            grabPermissions: PointerHandler.CanTakeOverFromAnything

                            onActiveChanged: {
                                if (active) {
                                    root._dragging = true;
                                    root.activeDragVisualIndex = index;
                                    return;
                                }
                                root.activeDragVisualIndex = -1;
                                root._dragging = false;
                                root.commitOrder();
                            }

                            onCentroidChanged: {
                                if (!active)
                                    return;
                                const currentIdx = root.activeDragVisualIndex;
                                if (currentIdx < 0)
                                    return;
                                const dragPos = root.vertical ? dragHandler.centroid.scenePosition.y : dragHandler.centroid.scenePosition.x;

                                let minDist = Infinity, nearest = currentIdx;

                                for (let i = 0; i < pinnedRepeater.count; i++) {
                                    if (i === currentIdx)
                                        continue;
                                    const child = pinnedRepeater.itemAt(i);
                                    if (!child)
                                        continue;
                                    const cc = child.mapToItem(null, child.width / 2, child.height / 2);
                                    const ccPos = root.vertical ? cc.y : cc.x;
                                    const dist = Math.abs(dragPos - ccPos);
                                    if (dist < minDist) {
                                        minDist = dist;
                                        nearest = i;
                                    }
                                }

                                if (nearest !== currentIdx) {
                                    const nb = pinnedRepeater.itemAt(nearest);
                                    if (!nb)
                                        return;
                                    const nc = nb.mapToItem(null, nb.width / 2, nb.height / 2);
                                    const ncPos = root.vertical ? nc.y : nc.x;
                                    const shouldSwap = (nearest > currentIdx) ? (dragPos >= ncPos) : (dragPos <= ncPos);
                                    if (shouldSwap) {
                                        root.swapSlots(currentIdx, nearest);
                                        root.activeDragVisualIndex = nearest;
                                    }
                                }
                            }
                        }
                    }
                }

                // ── 2. SEPARATOR ─────────────────────────────────────────────
                Item {
                    width: root.vertical ? root.btnSize : (root.showSeparator ? (1 + root.btnSpacing * 3) : 0)
                    height: root.vertical ? (root.showSeparator ? (1 + root.btnSpacing * 3) : 0) : root.btnSize
                    visible: root.showSeparator

                    Rectangle {
                        anchors.centerIn: parent
                        width: root.vertical ? Math.round(root.btnSize * 0.6) : 1
                        height: root.vertical ? 1 : Math.round(root.btnSize * 0.6)
                        color: root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.45) : Appearance.colors.colOutlineVariant
                    }
                }

                // ── 3. ACTIVE UNPINNED APPS ───────────────────────────────────
                Repeater {
                    id: activeRepeater
                    model: ScriptModel {
                        values: root.activeUnpinned
                    }

                    delegate: Item {
                        id: activeSlot
                        required property var modelData

                        property int _lastFocused: -1
                        readonly property var deskEntry: root.deskEntryFor(activeSlot.modelData.appId)

                        width: root.btnSize
                        height: root.btnSize

                        RippleButton {
                            id: activeButton
                            anchors.fill: parent
                            buttonRadius: Appearance.rounding.small
                            hoverEnabled: true

                            onClicked: {
                                if (activeSlot.modelData.toplevels.length === 0)
                                    return;
                                const next = (activeSlot._lastFocused + 1) % activeSlot.modelData.toplevels.length;
                                activeSlot._lastFocused = next;
                                activeSlot.modelData.toplevels[next].activate();
                            }
                            middleClickAction: () => {
                                root.launchEntry(activeSlot.deskEntry);
                            }
                            altAction: () => {
                                activeMenu.requestOpen();
                            }

                            ContextMenu {
                                id: activeMenu
                                anchorItem: activeButton
                                anchorHovered: activeButton.hovered
                                popupAbove: root.barAxes.position === "bottom"
                                popupSide: root.vertical ? (root.barAxes.position === "right" ? Edges.Left : Edges.Right) : 0
                                closeOnHoverLost: false
                                model: [
                                    {
                                        iconName: "open_in_new",
                                        text: I18n.tr("New window"),
                                        monochromeIcon: true,
                                        action: () => root.launchEntry(activeSlot.deskEntry)
                                    },
                                    ...((activeSlot.deskEntry?.actions?.length ?? 0) > 0 ? activeSlot.deskEntry.actions.map(action => ({
                                                    iconName: action.icon ?? "",
                                                    text: action.name,
                                                    action: () => root.launchDesktopAction(activeSlot.deskEntry, action)
                                                })).concat({
                                            type: "separator"
                                        }) : []),
                                    {
                                        iconName: "keep",
                                        text: I18n.tr("Pin to dock"),
                                        monochromeIcon: true,
                                        action: () => root.togglePin(activeSlot.modelData.appId)
                                    },
                                    {
                                        type: "separator"
                                    },
                                    {
                                        iconName: "close",
                                        text: activeSlot.modelData.toplevels.length > 1 ? I18n.tr("Close all windows") : I18n.tr("Close window"),
                                        monochromeIcon: true,
                                        action: () => activeSlot.modelData.toplevels.forEach(toplevel => toplevel.close())
                                    }
                                ]
                            }

                            contentItem: Item {
                                anchors.centerIn: parent

                                IconImage {
                                    id: activeIcon
                                    anchors.centerIn: parent
                                    source: Quickshell.iconPath(root.guessIcon(activeSlot.modelData.appId), "image-missing")
                                    implicitSize: root.iconSize
                                }

                                Loader {
                                    active: Config.options.dock.monochromeIcons
                                    anchors.fill: activeIcon
                                    sourceComponent: Item {
                                        Desaturate {
                                            id: desat2
                                            visible: false
                                            anchors.fill: parent
                                            source: activeIcon
                                            desaturation: 0.8
                                        }
                                        ColorOverlay {
                                            anchors.fill: desat2
                                            source: desat2
                                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9)
                                        }
                                    }
                                }

                                Flow {
                                    flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
                                    spacing: 2
                                    anchors {
                                        left: root.vertical ? activeIcon.right : undefined
                                        top: root.vertical ? undefined : activeIcon.bottom
                                        leftMargin: root.vertical ? 1 : 0
                                        topMargin: root.vertical ? 0 : 1
                                        horizontalCenter: root.vertical ? undefined : parent.horizontalCenter
                                        verticalCenter: root.vertical ? parent.verticalCenter : undefined
                                    }
                                    Repeater {
                                        model: Math.min(activeSlot.modelData.toplevels.length, 3)
                                        delegate: Rectangle {
                                            required property int index
                                            radius: Appearance.rounding.full
                                            implicitWidth: root.vertical ? 2 : activeSlot.modelData.toplevels.length <= 3 ? 4 : 2
                                            implicitHeight: root.vertical ? (activeSlot.modelData.toplevels.length <= 3 ? 4 : 2) : 2
                                            color: root.indicatorIsActive(activeSlot.modelData.toplevels, index) ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.4)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
