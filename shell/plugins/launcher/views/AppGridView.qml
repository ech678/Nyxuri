pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.services
import qs.services.shell
import ".."
import qs.ui.m3 as M3
import "../components"
import qs.ui.containers

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property int selectedIndex
    property bool searchActive: false
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0
    readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
    readonly property int columns: Math.max(1, Math.min(PersonalizationConfig.spotlightGridColumns, Math.floor(width / style.appGridCellWidth)))

    signal selectionRequested(int index)
    signal activationRequested(int index)

    model: root.results
    currentIndex: root.selectedIndex
    cellWidth: Math.min(width, root.style.appGridCellWidth)
    cellHeight: root.style.appGridCellHeight
    clip: true
    layer.enabled: root.visible && root.maskRadius > 0
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            color: "white"
            antialiasing: true
            topLeftRadius: root.maskRadius
            topRightRadius: root.maskRadius
            bottomLeftRadius: root.maskRadius
            bottomRightRadius: root.maskRadius
        }
    }
    footer: Item {
        width: root.width
        height: root.bottomSpacer
    }
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    interactive: !LauncherState.externalDragActive
    highlight: Item {}
    highlightMoveDuration: root.style.resultScrollDuration

    ScrollBar.vertical: StyledScrollBar {}
    WheelScrollController {
        flickable: root
    }

    delegate: Item {
        id: tile

        required property int index
        required property var modelData
        readonly property bool selected: tile.index === root.selectedIndex
        width: root.cellWidth
        height: root.cellHeight

        M3.Surface {
            id: tileSurface

            anchors.fill: parent
            anchors.margins: root.style.appGridGap / 2
            radius: root.viewportMaskRadius
            animateRadius: false
            colorAnimSpeed: M3Motion.fast
            surfaceColor: (root.searchActive && tile.selected) ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerLow
            scale: tileMouse.pressed ? root.style.appGridPressedScale : 1

            Behavior on scale {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            M3.StateLayer {
                id: tileState
                anchors.fill: parent
                radius: tileSurface.radius
                hovered: tileMouse.containsMouse
                pressed: tileMouse.pressed
                color: (root.searchActive && tile.selected) ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            }

            ThemeIcon {
                id: appIcon

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: M3Tokens.padding.medium
                width: root.style.appGridIconSize
                height: width
                visible: !tile.modelData.symbol
                iconSource: visible ? ApplicationService.iconSource(tile.modelData.icon) : ""
                sourceSize.width: root.style.appGridIconSize * 2
                sourceSize.height: root.style.appGridIconSize * 2
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                scale: tile.selected || tileMouse.containsMouse ? root.style.appGridHoverScale : 1

                Behavior on scale {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            Item {
                id: appSymbol
                anchors.centerIn: appIcon
                width: root.style.appGridIconSize
                height: width
                visible: !!tile.modelData.symbol
                scale: appIcon.scale

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: tile.modelData.symbol || ""
                    iconSize: root.style.appGridIconSize
                    color: root.searchActive && tile.selected ? M3Tokens.color.m3onSecondaryContainer : (tile.modelData.appObject?.dragOnly ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3primary)
                    transform: Scale {
                        origin.x: appSymbol.width / 2
                        xScale: tile.modelData.appObject?.id === ApplicationService.smallSpaceApplication.id ? 0.5 : 1
                    }
                }
            }

            M3.Label {
                id: appName

                anchors.top: appIcon.bottom
                anchors.topMargin: M3Tokens.spacing.small
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: M3Tokens.padding.small
                height: root.style.appGridLabelHeight
                text: tile.modelData.title
                textFormat: Text.PlainText
                role: "bodyMedium"
                emphasized: true
                color: root.searchActive && tile.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: tileMouse

            anchors.fill: tileSurface
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            Accessible.description: tile.modelData.subtitle || ""
            Accessible.name: tile.modelData.title
            Accessible.role: Accessible.ListItem
            Accessible.selected: tile.selected
            onPositionChanged: {
                if (containsMouse)
                    root.selectionRequested(tile.index);
            }
            onPressed: mouse => {
                appDrag.resetGesture();
                tileState.startRipple(mouse.x, mouse.y);
            }
            onReleased: tileState.finishRipple()
            onCanceled: tileState.clearRipple()
            onClicked: {
                if (appDrag.dragged)
                    return;
                root.selectionRequested(tile.index);
                root.activationRequested(tile.index);
            }
        }

        SpotlightAppDrag {
            id: appDrag
            desktopId: tile.modelData.appObject ? String(tile.modelData.appObject.id) : ""
            iconItem: tile.modelData.symbol ? appSymbol : appIcon
        }

        PopupToolTip {
            extraVisibleCondition: tileMouse.containsMouse && (appName.truncated || !!tile.modelData.appObject?.dragOnly) && !LauncherState.externalDragActive
            text: tile.modelData.appObject?.dragOnly ? tile.modelData.subtitle : tile.modelData.title
        }
    }
}
