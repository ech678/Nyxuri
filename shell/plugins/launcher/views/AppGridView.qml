pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import qs.commons
import qs.ui
import qs.services
import ".."

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property int selectedIndex
    property bool searchActive: false
    readonly property int columns: Math.max(1, Math.min(PersonalizationConfig.spotlightGridColumns, Math.floor(width / style.appGridCellWidth)))

    signal selectionRequested(int index)
    signal activationRequested(int index)

    model: root.results
    currentIndex: root.selectedIndex
    cellWidth: Math.min(width, root.style.appGridCellWidth)
    cellHeight: root.style.appGridCellHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    interactive: !ActionGateway.externalDragActive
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

        Rectangle {
            id: tileSurface

            anchors.fill: parent
            anchors.margins: root.style.appGridGap / 2
            radius: NexusStyle.rounding.large
            color: (root.searchActive && tile.selected)
                ? Appearance.colors.colSecondaryContainer
                : Appearance.m3colors.m3surfaceContainerLow
            scale: tileMouse.pressed ? root.style.appGridPressedScale : 1

            Behavior on color {
                ColorAnimation {
                    duration: Animations.durations.expressiveFastEffects
                    easing.type: Appearance.animation.expressiveFastEffects.type
                    easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Appearance.animation.expressiveFastSpatial.duration
                    easing.type: Appearance.animation.expressiveFastSpatial.type
                    easing.bezierCurve: Appearance.animation.expressiveFastSpatial.bezierCurve
                }
            }

            StateLayer {
                anchors.fill: parent
                layerRadius: NexusStyle.rounding.large
                hovered: tileMouse.containsMouse
                pressed: tileMouse.pressed
                color: tile.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
            }

            ThemeIcon {
                id: appIcon

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: NexusStyle.padding.medium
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
                    NumberAnimation {
                        duration: Appearance.animation.expressiveFastSpatial.duration
                        easing.type: Appearance.animation.expressiveFastSpatial.type
                        easing.bezierCurve: Appearance.animation.expressiveFastSpatial.bezierCurve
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
                    color: root.searchActive && tile.selected
                        ? Appearance.colors.colOnSecondaryContainer
                        : (tile.modelData.appObject?.dragOnly ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colPrimary)
                    transform: Scale {
                        origin.x: appSymbol.width / 2
                        xScale: tile.modelData.appObject?.id === ApplicationService.smallSpaceApplication.id ? 0.5 : 1
                    }
                }
            }

            StyledText {
                id: appName

                anchors.top: appIcon.bottom
                anchors.topMargin: NexusStyle.spacing.small
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: NexusStyle.padding.small
                height: root.style.appGridLabelHeight
                text: tile.modelData.title
                textFormat: Text.PlainText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: Font.Medium
                color: root.searchActive && tile.selected
                    ? Appearance.colors.colOnSecondaryContainer
                    : Appearance.colors.colOnSurface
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
            onPressed: appDrag.resetGesture()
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
            extraVisibleCondition: tileMouse.containsMouse && (appName.truncated || !!tile.modelData.appObject?.dragOnly) && !ActionGateway.externalDragActive
            text: tile.modelData.appObject?.dragOnly ? tile.modelData.subtitle : tile.modelData.title
        }
    }
}
