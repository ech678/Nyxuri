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
        readonly property bool isHorizontalPopup: root.popupSide !== 0
        readonly property bool isLeftSide: root.popupSide === Edges.Left
        readonly property real settledMargin: root.ambientShadowWidth + root.visualMargin
        readonly property real hiddenMargin: settledMargin - 8
        property real sourceEdgeMargin: hiddenMargin

        implicitWidth: realContent.implicitWidth + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
        implicitHeight: realContent.implicitHeight + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)

        mask: Region {
            item: realContent
        }

        anchor {
            adjustment: isHorizontalPopup
                ? (PopupAdjustment.ResizeX | PopupAdjustment.SlideY)
                : (PopupAdjustment.ResizeY | PopupAdjustment.SlideX)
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
            realContent.shown = true;
            Qt.callLater(() => keyHandler.forceActiveFocus());
            openAnim.start();
        }

        function close() {
            if (!Appearance.animationsEnabled) {
                root.active = false;
                return;
            }
            popupWindow.closing = true;
            realContent.shown = false;
            closeAnim.start();
        }

        // Transparent layer backdrop for reliable outside-click dismissal on Niri.
        PanelWindow {
            id: clickOutsideBackdrop
            visible: popupWindow.visible && !popupWindow.closing
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nyxuri:dock-menu-backdrop"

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
            running: popupWindow.visible
                     && !popupWindow.closing
                     && !popupHoverHandler.hovered
                     && !root.anchorHovered
                     && popupWindow.popupWasHovered
            onTriggered: popupWindow.close()
        }

        PropertyAnimation {
            id: openAnim
            target: popupWindow
            property: "sourceEdgeMargin"
            to: popupWindow.settledMargin
            duration: Appearance.animation.elementMoveEnter.duration
            easing.type: Appearance.animation.elementMoveEnter.type
            easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
        }

        SequentialAnimation {
            id: closeAnim
            PropertyAnimation {
                target: popupWindow
                property: "sourceEdgeMargin"
                to: popupWindow.hiddenMargin
                duration: Appearance.animation.emphasizedAccel.duration
                easing.type: Appearance.animation.emphasizedAccel.type
                easing.bezierCurve: Appearance.animation.emphasizedAccel.bezierCurve
            }
            ScriptAction {
                script: root.active = false
            }
        }

        StyledRectangularShadow {
            target: realContent
        }

        CompositorBlurRegion {
            targetWindow: popupWindow
            backgroundItem: realContent
            blurEnabled: DockService.blurEnabled && realContent.shown
            radius: realContent.radius
        }

        Rectangle {
            id: realContent
            z: 1
            property bool shown: false

            anchors {
                left: !popupWindow.isHorizontalPopup ? parent.left : (popupWindow.isLeftSide ? undefined : parent.left)
                right: !popupWindow.isHorizontalPopup ? parent.right : (popupWindow.isLeftSide ? parent.right : undefined)
                top: !popupWindow.isHorizontalPopup ? (root.popupAbove ? undefined : parent.top) : parent.top
                bottom: !popupWindow.isHorizontalPopup ? (root.popupAbove ? parent.bottom : undefined) : parent.bottom

                margins: popupWindow.settledMargin
                bottomMargin: !popupWindow.isHorizontalPopup && root.popupAbove ? popupWindow.sourceEdgeMargin : popupWindow.settledMargin
                topMargin: !popupWindow.isHorizontalPopup && !root.popupAbove ? popupWindow.sourceEdgeMargin : popupWindow.settledMargin
                leftMargin: popupWindow.isHorizontalPopup && !popupWindow.isLeftSide ? popupWindow.sourceEdgeMargin : popupWindow.settledMargin
                rightMargin: popupWindow.isHorizontalPopup && popupWindow.isLeftSide ? popupWindow.sourceEdgeMargin : popupWindow.settledMargin
            }

            color: Appearance.colors.colSurfaceContainerHigh
            radius: Appearance.rounding.normal
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant

            opacity: shown ? 1 : 0
            implicitWidth: menuColumn.implicitWidth + (root.padding * 2)
            implicitHeight: menuColumn.implicitHeight + (root.padding * 2)

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: popupWindow.closing
                        ? Appearance.animation.emphasizedAccel.duration
                        : Appearance.animation.elementMoveEnter.duration
                    easing.type: popupWindow.closing
                        ? Appearance.animation.emphasizedAccel.type
                        : Appearance.animation.elementMoveEnter.type
                    easing.bezierCurve: popupWindow.closing
                        ? Appearance.animation.emphasizedAccel.bezierCurve
                        : Appearance.animation.elementMoveEnter.bezierCurve
                }
            }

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

                            RippleButton {
                                id: menuBtn
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                enabled: !entryDelegate.isSep && (entryDelegate.modelData?.enabled !== false)
                                opacity: enabled ? 1 : 0.45

                                implicitWidth: Math.min(280, Math.max(168, menuRow.implicitWidth + 20))
                                implicitHeight: 34
                                buttonRadius: Appearance.rounding.small
                                colBackground: entryDelegate.isActiveRow
                                    ? Appearance.applyAlpha(Appearance.colors.colPrimary, 0.14)
                                    : "transparent"
                                colBackgroundHover: entryDelegate.modelData?.destructive
                                    ? Appearance.colors.colError
                                    : Appearance.colors.colPrimary
                                colRipple: entryDelegate.modelData?.destructive
                                    ? Appearance.colors.colError
                                    : Appearance.colors.colPrimary

                                onClicked: {
                                    if (!enabled)
                                        return;
                                    const action = entryDelegate.modelData?.action;
                                    root.close();
                                    if (action)
                                        action();
                                }

                                contentItem: RowLayout {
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
                                                color: entryDelegate.modelData?.destructive
                                                    ? Appearance.colors.colError
                                                    : (entryDelegate.isActiveRow
                                                        ? Appearance.colors.colPrimary
                                                        : Appearance.colors.colOnSurface)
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
                                        font.pixelSize: NexusStyle.font.labelLarge
                                        font.weight: entryDelegate.isActiveRow ? Font.Medium : Font.Normal
                                        color: entryDelegate.modelData?.destructive
                                            ? Appearance.colors.colError
                                            : (entryDelegate.isActiveRow
                                                ? Appearance.colors.colPrimary
                                                : Appearance.colors.colOnSurface)
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }
                            }

                            IconButton {
                                visible: entryDelegate.hasCloseAction
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                Layout.rightMargin: 4
                                controlSize: 26
                                iconSize: 16
                                iconName: "close"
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
