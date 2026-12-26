pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import ".."
import qs.ui.m3 as M3
import qs.ui.legacy

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property var wallpaperModel
    required property int selectedIndex
    property bool hasMore: false
    property bool activeMode: false
    property real viewportMaskRadius: NexusStyle.rounding.large
    property real bottomSpacer: 0
    readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)

    readonly property int columnCount: style.wallpaperColumnsForWidth(width)
    readonly property real computedCellWidth: width / Math.max(1, columnCount)
    readonly property real previewWidth: Math.max(1, computedCellWidth - style.wallpaperGridGap)
    readonly property real previewHeight: previewWidth / style.wallpaperPreviewAspectRatio
    readonly property real computedCellHeight: previewHeight + style.wallpaperLabelGap + style.wallpaperLabelHeight + style.wallpaperGridGap

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal moreRequested(int minimumCount)

    function checkLoadMore(): void {
        if (!root.activeMode || !root.hasMore)
            return;
        const remaining = contentHeight - contentY - height;
        if (remaining > computedCellHeight * 1.5)
            return;
        root.moreRequested(count + columnCount * 4);
    }

    clip: true
    layer.enabled: true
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
    model: activeMode ? wallpaperModel : null
    currentIndex: selectedIndex
    cellWidth: computedCellWidth
    cellHeight: computedCellHeight
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    highlight: Item {}
    highlightMoveDuration: style.resultScrollDuration
    cacheBuffer: 0
    onContentYChanged: checkLoadMore()
    onHeightChanged: Qt.callLater(checkLoadMore)
    onCountChanged: Qt.callLater(checkLoadMore)

    ScrollBar.vertical: StyledScrollBar {}
    WheelScrollController {
        flickable: root
    }

    delegate: Item {
        id: wallpaperDelegate

        required property int index
        required property string wallpaperPath
        readonly property var entry: root.results[wallpaperDelegate.index] || ({})
        readonly property bool selected: wallpaperDelegate.index === root.selectedIndex
        readonly property bool isCurrentWallpaper: {
            const wp = ActionGateway.wallpaperHost;
            if (!wp)
                return false;
            const cur = wp.currentWallpaper || (wp.wallpaperForScreen ? wp.wallpaperForScreen("") : "");
            if (wp.normalizedPath)
                return wp.normalizedPath(wallpaperDelegate.entry.path) === wp.normalizedPath(cur);
            return String(wallpaperDelegate.entry.path || "").trim() === String(cur || "").trim();
        }

        width: root.cellWidth
        height: root.cellHeight

        Rectangle {
            id: wallpaperCard

            anchors.fill: parent
            anchors.margins: root.style.wallpaperGridGap / 2
            radius: NexusStyle.rounding.large
            color: wallpaperDelegate.selected ? Appearance.colors.colSecondaryContainer : "transparent"

            Behavior on color {
                M3.ColorAnim {
                    speed: M3Motion.fast
                }
            }

            StateLayer {
                anchors.fill: parent
                layerRadius: NexusStyle.rounding.large
                hovered: wallpaperMouse.containsMouse
                pressed: wallpaperMouse.pressed
                color: wallpaperDelegate.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
            }

            Item {
                id: previewFrame

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: width / root.style.wallpaperPreviewAspectRatio

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: previewFrame.width
                        height: previewFrame.height
                        radius: NexusStyle.rounding.large
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.m3colors.m3surfaceContainerHigh
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "image"
                    iconSize: NexusStyle.icon.large
                    fill: 1
                    color: Appearance.colors.colOutline
                }

                Image {
                    anchors.fill: parent
                    source: wallpaperDelegate.entry.preview || ""
                    sourceSize.width: Math.ceil(previewFrame.width * 2)
                    sourceSize.height: Math.ceil(previewFrame.height * 2)
                    asynchronous: true
                    cache: true
                    smooth: true
                    fillMode: Image.PreserveAspectCrop
                    scale: wallpaperMouse.containsMouse || wallpaperDelegate.selected ? root.style.wallpaperHoverScale : 1

                    Behavior on scale {
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: NexusStyle.padding.small
                    width: root.style.wallpaperCurrentMarkSize
                    height: width
                    radius: width / 2
                    color: Appearance.colors.colPrimaryContainer
                    visible: wallpaperDelegate.isCurrentWallpaper

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: NexusStyle.icon.small
                        fill: 1
                        color: Appearance.colors.colOnPrimaryContainer
                    }
                }
            }

            StyledText {
                anchors.top: previewFrame.bottom
                anchors.topMargin: root.style.wallpaperLabelGap
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: NexusStyle.padding.small
                anchors.rightMargin: NexusStyle.padding.small
                height: root.style.wallpaperLabelHeight
                text: wallpaperDelegate.entry.title || ""
                color: wallpaperDelegate.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelLarge
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: wallpaperMouse
            anchors.fill: wallpaperCard
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onEntered: root.selectionRequested(wallpaperDelegate.index)
            onClicked: {
                root.selectionRequested(wallpaperDelegate.index);
                root.activationRequested(wallpaperDelegate.index);
            }
        }
    }
}
