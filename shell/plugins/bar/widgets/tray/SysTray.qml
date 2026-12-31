import qs.commons
import qs.services
import qs.ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import "../../common"
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import "../../host/BarPalette.js" as BarPalette
import qs.ui.m3 as M3
import ".."

// Pure system tray widget: supports auto / drawer (single circular toggle button) / inline.
Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property bool vertical: false
    property bool invertSide: false
    property bool trayOverflowOpen: false
    property var activeMenu: null

    readonly property bool tintIcons: BarWidgetDefaults.option("tray", root.widgetEntry, "tintIcons") !== false
    readonly property bool showItemId: BarWidgetDefaults.option("tray", root.widgetEntry, "showItemId") === true
    readonly property bool hidePassive: BarWidgetDefaults.option("tray", root.widgetEntry, "hidePassive") !== false
    readonly property string drawerMode: String(BarWidgetDefaults.option("tray", root.widgetEntry, "drawerMode") || "auto")
    readonly property real iconSizeScale: Number(BarWidgetDefaults.option("tray", root.widgetEntry, "iconSizeScale") ?? 1.0)
    readonly property string configuredIcon: String(BarWidgetDefaults.option("tray", root.widgetEntry, "iconName") || "")

    readonly property var visibleNotInList: root.hidePassive ? TrayService.itemsNotInUserList.filter(i => i.status !== Status.Passive) : TrayService.itemsNotInUserList
    readonly property var visiblePinnedList: root.hidePassive ? TrayService.itemsInUserList.filter(i => i.status !== Status.Passive) : TrayService.itemsInUserList
    property list<var> pinnedItems: TrayService.invertPins ? root.visibleNotInList : root.visiblePinnedList
    property list<var> unpinnedItems: TrayService.invertPins ? root.visiblePinnedList : root.visibleNotInList

    readonly property var inlineItems: {
        if (root.drawerMode === "drawer")
            return [];
        if (root.drawerMode === "inline")
            return root.pinnedItems.concat(root.unpinnedItems);
        return root.pinnedItems;
    }

    readonly property var popupItems: {
        if (root.drawerMode === "drawer")
            return root.pinnedItems.concat(root.unpinnedItems);
        if (root.drawerMode === "inline")
            return [];
        return root.unpinnedItems;
    }

    readonly property bool showDrawerButton: root.popupItems.length > 0 || root.drawerMode === "drawer"
    readonly property bool overflowVisible: root.showDrawerButton
    readonly property int pinnedCount: root.inlineItems.length
    readonly property int unpinnedCount: root.popupItems.length
    readonly property bool totalHasItems: root.inlineItems.length > 0 || root.popupItems.length > 0
    readonly property bool hasContent: root.totalHasItems || root.drawerMode === "drawer"
    readonly property bool circularWhenCompact: root.inlineItems.length === 0 && root.showDrawerButton

    function grabFocus() {
    }

    function setExtraWindowAndGrabFocus(_window) {
    }

    function releaseFocus() {
    }

    function closeOverflowMenu() {
        root.trayOverflowOpen = false;
        if (root.activeMenu) {
            root.activeMenu.close();
            root.activeMenu = null;
        }
    }

    Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
    visible: root.hasContent
    implicitWidth: !root.hasContent ? 0 : (root.vertical ? Math.max(24, gridLayout.implicitWidth) : gridLayout.implicitWidth)
    implicitHeight: !root.hasContent ? 0 : (root.vertical ? gridLayout.implicitHeight : Math.max(20, gridLayout.implicitHeight))

    GridLayout {
        id: gridLayout
        columns: root.vertical ? 1 : -1
        anchors.centerIn: parent
        rowSpacing: 4
        columnSpacing: 4

        Item {
            id: trayOverflowButton
            visible: root.showDrawerButton
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
            implicitWidth: Math.round(20 * BarScale.iconFor(root.widgetBar, root.widgetEntry))
            implicitHeight: Math.round(20 * BarScale.iconFor(root.widgetBar, root.widgetEntry))

            MaterialSymbol {
                anchors.centerIn: parent
                iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                text: root.configuredIcon !== "" ? root.configuredIcon : (root.barAxes.position === "bottom" ? "keyboard_control_key" : "expand_more")
                horizontalAlignment: Text.AlignHCenter
                color: root.iconColorOverridden ? root.iconColor : root.contentColor
                rotation: root.configuredIcon !== "" ? 0 : ((root.trayOverflowOpen ? 180 : 0) - (90 * root.vertical) + (180 * root.invertSide))
                Behavior on rotation {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    if (root.popupItems.length > 0)
                        root.trayOverflowOpen = !root.trayOverflowOpen;
                }
            }

            StyledPopup {
                id: overflowPopup
                widgetBar: root.widgetBar
                hoverTarget: trayOverflowButton
                hoverActivates: false
                closeOnOutsideClick: true
                pinnedOpen: root.trayOverflowOpen && root.popupItems.length > 0
                onRequestClose: root.closeOverflowMenu()

                GridLayout {
                    id: trayOverflowLayout
                    anchors.centerIn: parent
                    columns: Math.max(1, Math.ceil(Math.sqrt(root.popupItems.length)))
                    columnSpacing: 6
                    rowSpacing: 6

                    Repeater {
                        model: root.popupItems
                        delegate: SysTrayItem {
                            required property SystemTrayItem modelData
                            item: modelData
                            widgetBar: root.widgetBar
                            widgetEntry: root.widgetEntry
                            tintIcon: root.tintIcons
                            iconTintColor: root.iconColorOverridden ? root.iconColor : BarPalette.pillInk("tray", M3Tokens.color, ColorUtils)
                            showItemId: root.showItemId
                            iconScale: root.iconSizeScale
                            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                            onMenuClosed: root.releaseFocus()
                            onMenuOpened: qsWindow => root.setExtraWindowAndGrabFocus(qsWindow)
                        }
                    }
                }
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.inlineItems
            }
            delegate: SysTrayItem {
                required property SystemTrayItem modelData
                item: modelData
                widgetBar: root.widgetBar
                widgetEntry: root.widgetEntry
                tintIcon: root.tintIcons
                iconTintColor: root.iconColorOverridden ? root.iconColor : BarPalette.pillInk("tray", M3Tokens.color, ColorUtils)
                showItemId: root.showItemId
                iconScale: root.iconSizeScale
                Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                onMenuClosed: root.releaseFocus()
                onMenuOpened: qsWindow => root.setExtraWindowAndGrabFocus(qsWindow)
            }
        }
    }
}
