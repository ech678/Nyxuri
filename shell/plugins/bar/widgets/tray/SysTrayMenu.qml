pragma ComponentBehavior: Bound

import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.m3 as M3
import ".."
import qs.ui.effects

PopupWindow {
    id: root
    required property QsMenuHandle trayItemMenuHandle
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property bool barVertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool barAtEnd: root.barAxes.position === "bottom" || root.barAxes.position === "right"
    property string trayItemId: ""
    property real popupBackgroundMargin: 0
    property bool opened: false
    property bool menuOpen: false
    property bool registeredContextMenu: false

    signal menuClosed
    signal menuOpened(qsWindow: var) // Correct type is QsWindow, but QML does not like that

    color: "transparent"
    grabFocus: CompositorDriver.available
    property real padding: Appearance.sizes.elevationMargin
    onVisibleChanged: {
        if (!visible)
            root.finishClose();
    }

    implicitHeight: {
        let result = 0;
        for (let child of stackView.children) {
            result = Math.max(child.implicitHeight, result);
        }
        return result + popupBackground.padding * 2 + root.padding * 2;
    }
    implicitWidth: {
        let result = 0;
        for (let child of stackView.children) {
            result = Math.max(child.implicitWidth, result);
        }
        return result + popupBackground.padding * 2 + root.padding * 2;
    }

    function open() {
        root.opened = true;
        root.menuOpen = true;
        root.visible = true;
        if (!root.registeredContextMenu) {
            GlobalStates.activeContextMenuCount++;
            root.registeredContextMenu = true;
        }
        root.menuOpened(root);
    }

    function finishClose() {
        if (!root.opened)
            return;
        root.opened = false;
        root.menuOpen = false;
        if (root.registeredContextMenu) {
            GlobalStates.activeContextMenuCount = Math.max(0, GlobalStates.activeContextMenuCount - 1);
            root.registeredContextMenu = false;
        }
        while (stackView.depth > 1)
            stackView.pop();
        root.menuClosed();
    }

    Component.onDestruction: {
        if (root.registeredContextMenu)
            GlobalStates.activeContextMenuCount = Math.max(0, GlobalStates.activeContextMenuCount - 1);
    }

    function close() {
        if (!root.menuOpen) {
            root.visible = false;
            return;
        }
        root.menuOpen = false;
        if (!M3Motion.enabled)
            root.visible = false;
    }

    LazyLoader {
        active: root.visible && CompositorDriver.available

        component: PanelWindow {
            visible: true
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:m3TrayMenuBackdrop"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.RightButton
        onPressed: event => {
            if ((event.button === Qt.BackButton || event.button === Qt.RightButton) && stackView.depth > 1)
                stackView.pop();
        }

        M3.RevealContainer {
            id: menuReveal
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: root.barVertical ? parent.verticalCenter : undefined
                top: root.barVertical ? undefined : root.barAtEnd ? undefined : parent.top
                bottom: root.barVertical ? undefined : root.barAtEnd ? parent.bottom : undefined
                margins: root.padding
            }
            implicitWidth: popupBackground.implicitWidth
            implicitHeight: popupBackground.implicitHeight
            open: root.menuOpen
            originEdge: root.barAxes.position
            revealMode: "grow"
            speed: M3Motion.fast
            collapsedScale: 0.94
            onClosed: {
                if (!root.menuOpen)
                    root.visible = false;
            }

            StyledRectangularShadow {
                target: popupBackground
            }

            Rectangle {
                id: popupBackground
                readonly property real padding: 4
                anchors.fill: parent

                // B9.6: the zzz/angel/inir skin branches read tokens that do not
                // exist on Nyxuri's Appearance (undefined constant-false); the
                // resolved end4 defaults are the only live path.
                color: Appearance.colors.colLayer0
                radius: M3Tokens.shape.large
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                clip: true

                implicitWidth: stackView.implicitWidth + popupBackground.padding * 2
                implicitHeight: stackView.implicitHeight + popupBackground.padding * 2

                Behavior on implicitHeight {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }
                Behavior on implicitWidth {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }

                StackView {
                    id: stackView
                    anchors {
                        fill: parent
                        margins: popupBackground.padding
                    }
                    layer.enabled: visible && width > 0 && height > 0
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: stackView.width
                            height: stackView.height
                            radius: Math.max(0, popupBackground.radius - popupBackground.padding)
                            color: "white"
                            antialiasing: true
                        }
                    }
                    pushEnter: NoAnim {}
                    pushExit: NoAnim {}
                    popEnter: NoAnim {}
                    popExit: NoAnim {}

                    implicitWidth: currentItem.implicitWidth
                    implicitHeight: currentItem.implicitHeight

                    initialItem: SubMenu {
                        handle: root.trayItemMenuHandle
                    }
                }
            }
        }
    }

    component NoAnim: Transition {}

    component SubMenu: ColumnLayout {
        id: submenu
        required property QsMenuHandle handle
        property bool isSubMenu: false
        property bool shown: false
        opacity: shown ? 1 : 0

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        Component.onCompleted: shown = true
        StackView.onActivating: shown = true
        StackView.onDeactivating: shown = false
        StackView.onRemoved: destroy()

        QsMenuOpener {
            id: menuOpener
            menu: submenu.handle
        }

        spacing: 0

        Loader {
            Layout.fillWidth: true
            visible: submenu.isSubMenu
            active: visible
            sourceComponent: M3.Surface {
                id: backButton
                property real horizontalPadding: 12
                radius: Math.max(0, popupBackground.radius - popupBackground.padding)
                surfaceColor: "transparent"
                animateRadius: false
                implicitWidth: backRow.implicitWidth + horizontalPadding * 2
                implicitHeight: 36

                HoverHandler { id: backHover }
                M3.StateLayer {
                    anchors.fill: parent
                    hovered: backHover.hovered
                    color: M3Tokens.color.m3primary
                    radius: backButton.radius
                }
                TapHandler {
                    onTapped: stackView.pop()
                }

                RowLayout {
                    id: backRow
                    anchors {
                        verticalCenter: parent.verticalCenter
                        left: parent.left
                        right: parent.right
                        leftMargin: backButton.horizontalPadding
                        rightMargin: backButton.horizontalPadding
                    }
                    spacing: 8
                    MaterialSymbol {
                        iconSize: 20
                        text: "chevron_left"
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Back")
                    }
                }
            }
        }
        M3.Surface {
            id: pinEntry
            property real horizontalPadding: 12
            radius: Math.max(0, popupBackground.radius - popupBackground.padding)
            surfaceColor: "transparent"
            animateRadius: false
            implicitWidth: pinRow.implicitWidth + horizontalPadding * 2
            implicitHeight: 36
            Layout.topMargin: 0
            Layout.bottomMargin: 0
            Layout.fillWidth: true

            visible: root.trayItemId !== undefined && root.trayItemId.length > 0 && stackView.depth === 1

            HoverHandler { id: pinHover }
            M3.StateLayer {
                anchors.fill: parent
                hovered: pinHover.hovered
                color: M3Tokens.color.m3primary
                radius: pinEntry.radius
            }
            TapHandler {
                onTapped: {
                    TrayService.togglePin(root.trayItemId);
                    root.close();
                }
            }

            RowLayout {
                id: pinRow
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                    right: parent.right
                    leftMargin: pinEntry.horizontalPadding
                    rightMargin: pinEntry.horizontalPadding
                }
                spacing: 8

                MaterialSymbol {
                    iconSize: 18
                    text: "push_pin"
                }

                StyledText {
                    Layout.fillWidth: true
                    text: TrayService.isPinned(root.trayItemId) ? I18n.tr("Unpin") : I18n.tr("Pin")
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Appearance.colors.colSubtext
            Layout.topMargin: 4
            Layout.bottomMargin: 4
        }

        Repeater {
            id: menuEntriesRepeater
            property bool iconColumnNeeded: {
                for (let i = 0; i < menuOpener.children.values.length; i++) {
                    if (menuOpener.children.values[i].icon.length > 0)
                        return true;
                }
                return false;
            }
            property bool specialInteractionColumnNeeded: {
                for (let i = 0; i < menuOpener.children.values.length; i++) {
                    if (menuOpener.children.values[i].buttonType !== QsMenuButtonType.None)
                        return true;
                }
                return false;
            }
            model: menuOpener.children
            delegate: SysTrayMenuEntry {
                required property QsMenuEntry modelData
                forceIconColumn: menuEntriesRepeater.iconColumnNeeded
                forceSpecialInteractionColumn: menuEntriesRepeater.specialInteractionColumnNeeded
                menuEntry: modelData

                buttonRadius: popupBackground.radius - popupBackground.padding

                onDismiss: root.close()
                onOpenSubmenu: handle => {
                    stackView.push(subMenuComponent.createObject(null, {
                        handle: handle,
                        isSubMenu: true
                    }));
                }
            }
        }
    }

    Component {
        id: subMenuComponent
        SubMenu {}
    }
}
