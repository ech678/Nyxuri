pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import Qt5Compat.GraphicalEffects
import qs.services
import qs.commons
import qs.ui
import "../../common"
import "../../host/BarPalette.js" as BarPalette
import ".."
import qs.ui.containers

MouseArea {
    id: root
    required property SystemTrayItem item
    property var widgetBar: null
    property var widgetEntry: null
    property real iconScale: 1.0
    readonly property real effectiveScale: BarScale.iconFor(root.widgetBar, root.widgetEntry) * Math.max(0.6, Math.min(1.4, Number(root.iconScale) || 1.0))
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property bool barVertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool barAtEnd: root.barAxes.position === "bottom" || root.barAxes.position === "right"
    property bool targetMenuOpen: false
    // Injected by the SysTray delegates (D4b entry axes).
    property bool tintIcon: true
    property color iconTintColor: BarPalette.pillInk("tray", M3Tokens.color, ColorUtils)
    property bool showItemId: false

    signal menuOpened(qsWindow: var)
    signal menuClosed

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: Math.round(20 * root.effectiveScale)
    implicitHeight: Math.round(20 * root.effectiveScale)
    onPressed: event => {
        switch (event.button) {
        case Qt.LeftButton:
            item.activate();
            break;
        case Qt.RightButton:
            if (item.hasMenu)
                if (menu.active && menu.item && typeof menu.item.close === "function")
                    menu.item.close();
                else
                    menu.open();
            break;
        }
        event.accepted = true;
    }
    onEntered: {
        tooltip.text = TrayService.getTooltipForItem(root.item, root.showItemId);
    }

    Loader {
        id: menu
        function open() {
            menu.active = true;
        }
        active: false
        sourceComponent: SysTrayMenu {
            Component.onCompleted: this.open()
            widgetBar: root.widgetBar
            trayItemMenuHandle: root.item.menu
            trayItemId: root.item.id
            anchor {
                window: root.QsWindow.window
                item: root
                gravity: root.barVertical ? (root.barAtEnd ? Edges.Left : Edges.Right) : (root.barAtEnd ? Edges.Top : Edges.Bottom)
                edges: root.barVertical ? (root.barAtEnd ? Edges.Left : Edges.Right) : (root.barAtEnd ? Edges.Top : Edges.Bottom)
                adjustment: root.barVertical ? PopupAdjustment.SlideY : PopupAdjustment.SlideX
            }
            onMenuOpened: window => root.menuOpened(window)
            onMenuClosed: {
                root.menuClosed();
                menu.active = false;
            }
        }
    }

    IconImage {
        id: trayIcon
        source: TrayService.getSafeIcon(root.item)
        anchors.centerIn: parent
        implicitSize: Math.round(18 * root.effectiveScale)
        width: Math.round(18 * root.effectiveScale)
        height: Math.round(18 * root.effectiveScale)
    }

    Loader {
        active: root.tintIcon
        anchors.fill: trayIcon
        sourceComponent: Item {
            Desaturate {
                id: desaturatedIcon
                visible: false
                anchors.fill: parent
                source: trayIcon
                desaturation: 0.8
            }
            ColorOverlay {
                anchors.fill: desaturatedIcon
                source: desaturatedIcon
                color: ColorUtils.transparentize(root.iconTintColor, 0.9)
            }
        }
    }

    PopupToolTip {
        id: tooltip
        extraVisibleCondition: root.containsMouse
        alternativeVisibleCondition: extraVisibleCondition
        anchorEdges: (!root.barAtEnd && !root.barVertical) ? Edges.Bottom : Edges.Top
    }
}
