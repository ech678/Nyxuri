pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import qs.commons.i18n
import "."

DockButton {
    id: root

    property var appToplevel
    property var appListRoot
    property int listIndex: -1
    property int lastFocused: -1
    property real iconSize: DockService.iconSize
    property real countDotWidth: 10
    property real countDotHeight: 4

    readonly property bool isSeparator: !!appToplevel?.isSeparator
    readonly property string appKey: String(appToplevel?.key ?? "")
    readonly property var toplevels: (appListRoot?.toplevelsByKey?.[appKey] ?? DockService.toplevelsByKey[appKey] ?? [])
    readonly property bool hasWindows: toplevels.length > 0
    readonly property bool appIsActive: {
        const focusedId = DockService.focusedWindowId;
        if (focusedId < 0)
            return false;
        for (let i = 0; i < toplevels.length; i++) {
            if (Number(toplevels[i]?.id ?? -1) === focusedId)
                return true;
        }
        return false;
    }
    readonly property int focusedWindowIndex: {
        if (!appIsActive || toplevels.length <= 1)
            return 0;
        const focusedId = DockService.focusedWindowId;
        for (let i = 0; i < toplevels.length; i++) {
            if (Number(toplevels[i]?.id ?? -1) === focusedId)
                return i;
        }
        return 0;
    }

    readonly property bool floatStyle: DockService.style === "float"
    readonly property bool panelStyle: DockService.style === "panel"
    readonly property bool pillStyle: DockService.style === "pill"

    property var dragDownAction: null
    property var dragMoveAction: null
    property var dragReleaseAction: null
    property var dragCancelAction: null

    customInteraction: true
    customHovered: !isSeparator && pointerInteraction.containsMouse
    enabled: !isSeparator

    readonly property real dockHeight: DockService.dockHeight
    readonly property real separatorSize: Math.max(20, dockHeight - 24)
    readonly property real slotSize: Math.max(46, iconSize + 12)

    implicitWidth: isSeparator ? (vertical ? separatorSize : 8) : slotSize
    implicitHeight: isSeparator ? (vertical ? 8 : separatorSize) : slotSize
    buttonRadius: panelStyle ? Appearance.rounding.small : Appearance.rounding.normal
    background.implicitWidth: implicitWidth
    background.implicitHeight: implicitHeight
    background.visible: !isSeparator && !pillStyle && !floatStyle

    colBackground: panelStyle && appIsActive
        ? Appearance.applyAlpha(Appearance.colors.colPrimary, 0.14)
        : "transparent"
    colBackgroundHover: floatStyle ? "transparent" : Appearance.colors.colLayer1Hover
    colRipple: floatStyle ? "transparent" : Appearance.colors.colLayer1Active

    onButtonHoveredChanged: {
        if (root.isSeparator || !root.appListRoot)
            return;
        if (buttonHovered) {
            if (appListRoot.contextMenuOpen && appListRoot.contextMenuSourceButton !== root)
                appListRoot.closeContextMenu(false);
            appListRoot.lastHoveredButton = root;
            appListRoot.buttonHovered = true;
        } else if (appListRoot.lastHoveredButton === root) {
            appListRoot.buttonHovered = false;
        }
    }

    DockPillItem {
        id: pillBackground
        anchors.fill: parent
        visible: root.pillStyle && !root.isSeparator
        appIsActive: root.appIsActive
        hasWindows: root.hasWindows
        windowCount: root.toplevels.length
        focusedWindowIndex: root.focusedWindowIndex
        vertical: root.vertical
        countDotWidth: root.countDotWidth
        countDotHeight: root.countDotHeight
    }

    DockFloatItem {
        id: floatItem
        anchors.fill: parent
        visible: root.floatStyle && !root.isSeparator
        appIsActive: root.appIsActive
        hasWindows: root.hasWindows
        buttonHovered: root.buttonHovered
        previewVisible: false
        vertical: root.vertical
        neighborDistance: {
            const hi = root.appListRoot?.floatHoveredIndex ?? -1;
            return (hi < 0 || root.listIndex < 0) ? 99 : Math.abs(root.listIndex - hi);
        }
        windowCount: root.toplevels.length
        focusedWindowIndex: root.focusedWindowIndex
    }

    StyledRectangularShadow {
        target: root.pillStyle ? pillBackground : root.background
        visible: !root.floatStyle && !root.isSeparator
        opacity: root.buttonHovered ? (Appearance.m3colors.darkmode ? 0.18 : 0.35) : 0
        spread: 0
        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }
    }

    Loader {
        active: root.isSeparator
        anchors.centerIn: parent
        sourceComponent: Rectangle {
            width: root.vertical ? root.separatorSize : 1
            height: root.vertical ? 1 : root.separatorSize
            color: Appearance.colors.colOutlineVariant
        }
    }

    function cycleWindows(step) {
        const total = toplevels.length;
        if (total === 0)
            return;
        const base = root.appIsActive ? root.focusedWindowIndex : lastFocused;
        lastFocused = ((base + step) % total + total) % total;
        const target = toplevels[lastFocused];
        if (target && target.id !== undefined)
            DockService.focusWindow(target.id);
    }

    function activatePrimary() {
        if (appListRoot?.contextMenuOpen)
            appListRoot.closeContextMenu(true);

        if (appListRoot?._suppressNextClick) {
            appListRoot._suppressNextClick = false;
            return;
        }
        if (root.floatStyle)
            floatItem.clickPulse();
        if (toplevels.length === 0) {
            DockService.launch(root.appKey);
            return;
        }
        cycleWindows(1);
    }

    function buildContextMenuModel() {
        const desktopId = String(root.appToplevel?.desktopId ?? "");
        const actions = desktopId ? DockService.desktopActions(desktopId) : [];
        const model = [];

        if (desktopId.length > 0 || root.appToplevel?.pinned) {
            model.push({
                iconName: root.appToplevel?.pinned ? "keep_off" : "keep",
                text: root.appToplevel?.pinned ? I18n.tr("Unpin from Dock") : I18n.tr("Pin to Dock"),
                monochromeIcon: true,
                action: () => DockService.togglePin(root.appKey)
            });
        }

        // Open windows listed right inside context menu (Noctalia style)
        if (root.hasWindows) {
            if (model.length > 0)
                model.push({ type: "separator" });
            for (const win of root.toplevels) {
                const winId = win.id;
                const isFocused = Number(winId) === DockService.focusedWindowId;
                model.push({
                    iconName: isFocused ? "radio_button_checked" : "window",
                    text: String(win.title || root.appToplevel?.name || I18n.tr("Window")),
                    monochromeIcon: true,
                    active: isFocused,
                    action: () => DockService.focusWindow(winId),
                    closeAction: () => DockService.closeWindow(winId)
                });
            }
        }

        if (actions.length > 0) {
            if (model.length > 0)
                model.push({ type: "separator" });
            for (const act of actions) {
                model.push({
                    iconName: act.icon ? String(act.icon) : "play_arrow",
                    text: String(act.name),
                    monochromeIcon: !act.icon,
                    action: () => DockService.launchDesktopAction(desktopId, act.id)
                });
            }
        }

        if (desktopId.length > 0) {
            if (model.length > 0)
                model.push({ type: "separator" });
            model.push({
                iconName: root.appToplevel?.icon || desktopId,
                text: String(root.appToplevel?.name || desktopId),
                monochromeIcon: false,
                action: () => DockService.launch(root.appKey)
            });
        }

        if (root.hasWindows) {
            model.push({ type: "separator" });
            model.push({
                iconName: "close",
                text: root.toplevels.length > 1 ? I18n.tr("Close all windows") : I18n.tr("Close window"),
                monochromeIcon: true,
                destructive: true,
                action: () => DockService.closeAllWindows(root.appKey)
            });
        }

        return model;
    }

    function showContextMenu() {
        if (root.appListRoot)
            root.appListRoot.requestContextMenu(root, root.buildContextMenuModel());
    }

    Component.onDestruction: {
        if (root.appListRoot && root.appListRoot.contextMenuSourceButton === root)
            root.appListRoot.closeContextMenu(true);
    }

    MouseArea {
        id: pointerInteraction
        anchors.fill: parent
        z: 10
        enabled: !root.isSeparator
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onPressed: event => {
            if (event.button === Qt.RightButton) {
                root.showContextMenu();
                return;
            }
            if (event.button === Qt.MiddleButton) {
                if (root.appListRoot?.contextMenuOpen)
                    root.appListRoot.closeContextMenu(true);
                DockService.launch(root.appKey);
                return;
            }
            root.pointerPressActive = true;
            root.down = true;
            root.beginRipple(event.x, event.y);
            if (root.dragDownAction)
                root.dragDownAction(event);
        }

        onPositionChanged: event => {
            if (root.dragMoveAction)
                root.dragMoveAction(event);
        }

        onReleased: event => {
            if (event.button !== Qt.LeftButton)
                return;
            root.down = false;
            root.pointerPressActive = false;
            root.finishRipple();
            if (root.dragReleaseAction)
                root.dragReleaseAction();
            if (containsMouse)
                root.activatePrimary();
        }

        onCanceled: {
            root.down = false;
            root.pointerPressActive = false;
            root.finishRipple();
            if (root.dragCancelAction)
                root.dragCancelAction();
        }
    }

    WheelHandler {
        enabled: root.toplevels.length > 1 && !root.isSeparator
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real _accumulated: 0
        onWheel: event => {
            if (root.appListRoot?.contextMenuOpen)
                root.appListRoot.closeContextMenu(true);
            _accumulated += event.angleDelta.y;
            while (Math.abs(_accumulated) >= 120) {
                const direction = _accumulated > 0 ? 1 : -1;
                _accumulated -= direction * 120;
                root.cycleWindows(-direction);
            }
        }
    }

    PopupToolTip {
        text: String(root.appToplevel?.name ?? "")
        alternativeVisibleCondition: root.buttonHovered
            && !root.isSeparator
            && text.length > 0
            && !(root.appListRoot?.dragActive ?? false)
            && !(root.appListRoot?.contextMenuOpen ?? false)
        extraVisibleCondition: false
    }

    contentItem: Loader {
        active: !root.isSeparator
        sourceComponent: Item {
            id: contentRoot
            anchors.centerIn: parent

            scale: root.floatStyle ? floatItem.iconScale : 1.0
            transformOrigin: root.vertical ? Item.Right : Item.Bottom
            // Noctalia-style subtle contrast: focused/hovered full brightness, idle pinned slightly softer
            opacity: (root.appIsActive || root.buttonHovered) ? 1.0 : (root.hasWindows ? 0.92 : 0.82)

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
            }

            ThemeIcon {
                id: dockIcon
                anchors.centerIn: parent
                width: root.iconSize
                height: root.iconSize
                visible: iconSource.toString().length > 0
                iconSource: DockService.iconSourceFor(
                    root.appToplevel?.icon ?? "",
                    root.appToplevel?.desktopId ?? ""
                )
                sourceSize: Qt.size(Math.round(root.iconSize * 1.5), Math.round(root.iconSize * 1.5))
            }

            Loader {
                active: !root.floatStyle && !root.pillStyle && root.hasWindows && !root.isSeparator
                anchors {
                    top: dockIcon.bottom
                    topMargin: 2
                    horizontalCenter: parent.horizontalCenter
                }

                sourceComponent: Row {
                    spacing: 3

                    Repeater {
                        model: {
                            if (root.appIsActive || DockService.showAllWindowDots)
                                return Math.min(root.toplevels.length, 5);
                            return 0;
                        }

                        delegate: Rectangle {
                            required property int index

                            readonly property bool isFocusedWindow: {
                                if (!root.appIsActive)
                                    return false;
                                if (!DockService.smartIndicator)
                                    return true;
                                if (root.toplevels.length <= 1)
                                    return true;
                                return index === root.focusedWindowIndex;
                            }

                            radius: Math.min(width, height) / 2
                            implicitWidth: isFocusedWindow ? (root.panelStyle ? 14 : root.countDotWidth) : (root.panelStyle ? 5 : root.countDotHeight)
                            implicitHeight: root.countDotHeight
                            color: isFocusedWindow
                                ? Appearance.colors.colPrimary
                                : Appearance.applyAlpha(Appearance.colors.colOnLayer0, 0.55)

                            Behavior on implicitWidth {
                                enabled: Appearance.animationsEnabled
                                NumberAnimation {
                                    duration: Appearance.animation.elementMoveFast.duration
                                    easing.type: Appearance.animation.elementMoveFast.type
                                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                                }
                            }
                            Behavior on color {
                                enabled: Appearance.animationsEnabled
                                ColorAnimation {
                                    duration: Appearance.animation.elementMoveFast.duration
                                    easing.type: Appearance.animation.elementMoveFast.type
                                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                                }
                            }
                        }
                    }

                    Rectangle {
                        opacity: (!root.appIsActive && root.hasWindows && !DockService.showAllWindowDots) ? 1 : 0
                        visible: opacity > 0
                        width: 5
                        height: 5
                        radius: 2.5
                        color: Appearance.applyAlpha(Appearance.colors.colOnLayer0, 0.5)
                    }
                }
            }
        }
    }
}
