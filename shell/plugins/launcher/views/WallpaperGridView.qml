pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import ".."
import qs.ui.m3 as M3
import "../components"
import qs.ui.containers

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property var wallpaperModel
    required property int selectedIndex
    property bool hasMore: false
    property bool activeMode: false
    property real viewportMaskRadius: M3Tokens.shape.large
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

        M3.Surface {
            id: wallpaperCard

            anchors.fill: parent
            anchors.margins: root.style.wallpaperGridGap / 2
            radius: root.viewportMaskRadius
            animateRadius: false
            colorAnimSpeed: M3Motion.fast
            surfaceColor: wallpaperDelegate.selected ? M3Tokens.color.m3secondaryContainer : "transparent"

            M3.StateLayer {
                id: cardState
                anchors.fill: parent
                radius: wallpaperCard.radius
                hovered: wallpaperMouse.containsMouse
                pressed: wallpaperMouse.pressed
                color: wallpaperDelegate.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            }

            Item {
                id: previewFrame

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: width / root.style.wallpaperPreviewAspectRatio

                layer.enabled: previewImage.status === Image.Ready
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: previewFrame.width
                        height: previewFrame.height
                        radius: wallpaperCard.radius
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: M3Tokens.color.m3surfaceContainerHigh
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "image"
                    iconSize: M3Tokens.size.iconL
                    fill: 1
                    color: M3Tokens.color.m3outline
                }

                Image {
                    id: previewImage
                    anchors.fill: parent
                    source: WallpaperThumbnailService.revision >= 0 ? WallpaperThumbnailService.thumbnailUrl(wallpaperDelegate.entry.path || "", 480, 320) : ""
                    sourceSize: Qt.size(Math.max(1, Math.ceil(previewFrame.width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(previewFrame.height * Screen.devicePixelRatio)))
                    asynchronous: true
                    cache: false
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
                    anchors.margins: M3Tokens.padding.small
                    width: root.style.wallpaperCurrentMarkSize
                    height: width
                    radius: width / 2
                    color: M3Tokens.color.m3primaryContainer
                    visible: wallpaperDelegate.isCurrentWallpaper

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: M3Tokens.size.iconS
                        fill: 1
                        color: M3Tokens.color.m3onPrimaryContainer
                    }
                }
            }

            M3.Label {
                anchors.top: previewFrame.bottom
                anchors.topMargin: root.style.wallpaperLabelGap
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: M3Tokens.padding.small
                anchors.rightMargin: M3Tokens.padding.small
                height: root.style.wallpaperLabelHeight
                text: wallpaperDelegate.entry.title || ""
                color: wallpaperDelegate.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                role: "labelLarge"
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
            onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)
            onReleased: cardState.finishRipple()
            onCanceled: cardState.clearRipple()
            onClicked: {
                root.selectionRequested(wallpaperDelegate.index);
                root.activationRequested(wallpaperDelegate.index);
            }
        }
    }
}
