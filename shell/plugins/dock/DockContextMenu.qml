pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.commons.i18n
import "."
import qs.ui.m3 as M3
import qs.ui.effects

Loader {
    id: root

    property var model: []
    property Item anchorItem: null
    property bool anchorHovered: false
    readonly property string dockPosition: DockService.position
    readonly property bool isVertical: dockPosition === "left" || dockPosition === "right"
    readonly property bool popupAbove: !isVertical && dockPosition !== "top"
    readonly property int popupSide: isVertical ? (dockPosition === "left" ? Edges.Right : Edges.Left) : 0
    readonly property bool hasIcons: model.some(item => item && item.iconName !== undefined && item.iconName !== "")

    property real padding: 6
    property real visualMargin: 8
    property real ambientShadowWidth: 1
    property int closeOnHoverLostDelay: 650

    active: false
    visible: active

    function requestOpen() {
        root.active = true;
    }

    function updateAnchor() {
        if (item)
            item.anchor.updateAnchor();
    }

    function close() {
        if (item)
            item.close();
        else
            root.active = false;
    }

    sourceComponent: PopupWindow {
        id: popupWindow

        visible: true
        grabFocus: true
        color: "transparent"

        property bool closing: false
        property bool popupWasHovered: false
        readonly property real settledMargin: root.ambientShadowWidth + root.visualMargin

        implicitWidth: realContent.implicitWidth + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
        implicitHeight: realContent.implicitHeight + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)

        mask: Region {
            item: realContent
        }

        anchor {
            adjustment: isHorizontalPopup ? (PopupAdjustment.ResizeX | PopupAdjustment.SlideY) : (PopupAdjustment.ResizeY | PopupAdjustment.SlideX)
            item: root.anchorItem
            rect.x: 0
            rect.y: 0
            rect.width: root.anchorItem ? root.anchorItem.width : 1
            rect.height: root.anchorItem ? root.anchorItem.height : 1
            gravity: isHorizontalPopup ? root.popupSide : (root.popupAbove ? Edges.Top : Edges.Bottom)
            edges: isHorizontalPopup ? root.popupSide : (root.popupAbove ? Edges.Top : Edges.Bottom)
        }

        onClosed: {
            if (root.active)
                root.active = false;
        }

        Component.onCompleted: {
            Qt.callLater(() => keyHandler.forceActiveFocus());
        }

        function close() {
            if (!Appearance.animationsEnabled) {
                root.active = false;
                return;
            }
            popupWindow.closing = true;
        }

        // Transparent layer backdrop for reliable outside-click dismissal on Niri.
        PanelWindow {
            id: clickOutsideBackdrop
            visible: popupWindow.visible && !popupWindow.closing
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nyxuri-sys-dock-backdrop"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: popupWindow.close()
            }
        }

        Item {
            id: keyHandler
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    popupWindow.close();
                    event.accepted = true;
                }
            }
        }

        HoverHandler {
            id: popupHoverHandler
            onHoveredChanged: {
                if (hovered)
                    popupWindow.popupWasHovered = true;
            }
        }

        Timer {
            id: closeTimer
            interval: root.closeOnHoverLostDelay
            running: popupWindow.visible && !popupWindow.closing && !popupHoverHandler.hovered && !root.anchorHovered && popupWindow.popupWasHovered
            onTriggered: popupWindow.close()
        }

        CompositorBlurRegion {
            targetWindow: popupWindow
            backgroundItem: realContent
            blurEnabled: menuReveal.settled && M3Tokens.material.shouldBlur(DockService.opacity, DockService.blurEnabled)
            radius: realContent.radius
        }

        M3.RevealContainer {
            id: menuReveal
            z: 1
            anchors {
                fill: parent
                margins: popupWindow.settledMargin
            }
            open: !popupWindow.closing
            originEdge: root.dockPosition
            revealMode: "grow"
            speed: M3Motion.fast
            slideDistance: M3Tokens.spacing.small
            collapsedScale: 0.96
            onClosed: {
                if (popupWindow.closing)
                    root.active = false;
            }

            StyledRectangularShadow {
                target: realContent
            }

            Rectangle {
                id: realContent
                anchors.fill: parent

                color: M3Tokens.material.surfaceColor(M3Tokens.color.m3surfaceContainerHigh, DockService.opacity, DockService.blurEnabled)
                radius: Appearance.rounding.normal
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant

                implicitWidth: menuColumn.implicitWidth + (root.padding * 2)
                implicitHeight: menuColumn.implicitHeight + (root.padding * 2)

            ColumnLayout {
                id: menuColumn
                anchors.centerIn: parent
                spacing: 2

                Repeater {
                    model: root.model
                    delegate: Item {
                        id: entryDelegate
                        required property var modelData
                        readonly property bool isSep: modelData && modelData.type === "separator"
                        readonly property bool isActiveRow: !!(modelData && modelData.active)
                        readonly property bool hasCloseAction: !!(modelData && modelData.closeAction)

                        Layout.fillWidth: true
                        implicitWidth: isSep ? 180 : Math.min(310, Math.max(188, rowLayout.implicitWidth + 16))
                        implicitHeight: isSep ? 9 : 34

                        Rectangle {
                            visible: entryDelegate.isSep
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 6
                                rightMargin: 6
                            }
                            height: 1
                            color: Appearance.colors.colOutlineVariant
                        }

                        RowLayout {
                            id: rowLayout
                            visible: !entryDelegate.isSep
                            anchors.fill: parent
                            spacing: 2

                            Item {
                                id: menuBtn
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                enabled: !entryDelegate.isSep && (entryDelegate.modelData?.enabled !== false)
                                opacity: enabled ? 1 : 0.45

                                implicitWidth: Math.min(280, Math.max(168, menuRow.implicitWidth + 20))
                                implicitHeight: 34

                                readonly property color accentColor: entryDelegate.modelData?.destructive ? Appearance.colors.colError : Appearance.colors.colPrimary

                                Rectangle {
                                    anchors.fill: parent
                                    radius: M3Tokens.shape.small
                                    color: entryDelegate.isActiveRow ? Qt.alpha(Appearance.colors.colPrimary, 0.14) : "transparent"

                                    M3.StateLayer {
                                        id: menuStateLayer
                                        anchors.fill: parent
                                        enabled: menuBtn.enabled
                                        radius: M3Tokens.shape.small
                                        hovered: menuMouse.containsMouse
                                        pressed: menuMouse.pressed
                                        color: menuBtn.accentColor
                                    }
                                }

                                RowLayout {
                                    id: menuRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Loader {
                                        active: root.hasIcons
                                        visible: active
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18

                                        sourceComponent: entryDelegate.modelData?.monochromeIcon === true ? materialIconComp : iconImageComp

                                        Component {
                                            id: materialIconComp
                                            MaterialSymbol {
                                                text: entryDelegate.modelData?.iconName ?? ""
                                                iconSize: 18
                                                color: entryDelegate.modelData?.destructive ? Appearance.colors.colError : (entryDelegate.isActiveRow ? Appearance.colors.colPrimary : Appearance.colors.colOnSurface)
                                            }
                                        }

                                        Component {
                                            id: iconImageComp
                                            ThemeIcon {
                                                iconSource: DockService.iconSourceFor(entryDelegate.modelData?.iconName ?? "", "")
                                                sourceSize: Qt.size(18, 18)
                                            }
                                        }
                                    }

                                    StyledText {
                                        text: entryDelegate.modelData?.text ?? ""
                                        font.pixelSize: M3Tokens.type.baseline.labelLarge.size
                                        font.weight: entryDelegate.isActiveRow ? Font.Medium : Font.Normal
                                        color: entryDelegate.modelData?.destructive ? Appearance.colors.colError : (entryDelegate.isActiveRow ? Appearance.colors.colPrimary : Appearance.colors.colOnSurface)
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }

                                MouseArea {
                                    id: menuMouse
                                    anchors.fill: parent
                                    enabled: menuBtn.enabled
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => menuStateLayer.startRipple(mouse.x, mouse.y)
                                    onReleased: menuStateLayer.finishRipple()
                                    onCanceled: menuStateLayer.clearRipple()
                                    onClicked: {
                                        const action = entryDelegate.modelData?.action;
                                        root.close();
                                        if (action)
                                            action();
                                    }
                                }
                            }

                            M3.IconButton {
                                visible: entryDelegate.hasCloseAction
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                Layout.rightMargin: 4
                                size: "xs"
                                variant: "standard"
                                expandTouchTarget: false
                                icon: "close"
                                accessibleName: I18n.tr("Close window")
                                onClicked: {
                                    const closeFn = entryDelegate.modelData?.closeAction;
                                    root.close();
                                    if (closeFn)
                                        closeFn();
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
