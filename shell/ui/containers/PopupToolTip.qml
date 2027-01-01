import QtQuick
import QtQuick.Controls
import Quickshell
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.effects

Item {
    id: root

    property string text: ""
    property int textFormat: Text.AutoText
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property real horizontalMargin: horizontalPadding
    property real verticalMargin: verticalPadding
    readonly property string contextualEdge: findContextEdge(root.parent)
    property var anchorEdges: edgeToAnchor(contextualEdge)
    property var anchorGravity: anchorEdges
    property font font

    font {
        family: Fonts.ui
        pixelSize: M3Tokens.type.baseline.bodySmall.size
        hintingPreference: Font.PreferNoHinting
    }

    function findContextEdge(item) {
        let current = item;
        while (current !== null && current !== undefined) {
            if (current.popupEdge !== undefined)
                return current.popupEdge;
            current = current.parent;
        }
        return "top";
    }

    function edgeToAnchor(edge) {
        switch (edge) {
        case "bottom":
            return Edges.Top;
        case "left":
            return Edges.Right;
        case "right":
            return Edges.Left;
        default:
            return Edges.Bottom;
        }
    }

    readonly property var anchorWindow: root.QsWindow.window
    readonly property bool anchorWindowReady: root.anchorWindow !== null && root.anchorWindow !== undefined && root.anchorWindow.backingWindowVisible
    readonly property bool usingFallback: fallbackLoader.item ? fallbackLoader.item.visible : false
    // Visibility is intentionally based on the direct anchor only. Walking
    // the QML parent hierarchy from a binding makes the tooltip's Loader and
    // its Controls/layout ancestors depend on one another.
    readonly property bool internalVisibleCondition: root.visible && ((extraVisibleCondition && (root.parent === null || root.parent.hovered === undefined || root.parent.hovered)) || alternativeVisibleCondition)
    readonly property var popupWindow: tooltipLoader.item

    function updateAnchor() {
        if (tooltipLoader.item)
            tooltipLoader.item.anchor.updateAnchor();
    }

    Loader {
        id: tooltipLoader

        anchors.fill: parent
        active: root.internalVisibleCondition && root.anchorWindowReady

        sourceComponent: PopupWindow {
            id: tooltipWindow

            readonly property alias tooltipContentItem: tooltipContent

            visible: true
            color: "transparent"
            implicitWidth: tooltipContent.implicitWidth + root.horizontalMargin * 2
            implicitHeight: tooltipContent.implicitHeight + root.verticalMargin * 2

            Component.onCompleted: tooltipContent.shown = true

            anchor {
                window: root.anchorWindow
                item: root.parent
                edges: root.anchorEdges
                gravity: root.anchorGravity
            }

            mask: Region {
                item: null
            }

            TooltipContent {
                id: tooltipContent

                x: root.horizontalMargin
                y: root.verticalMargin
                text: root.text
                textFormat: root.textFormat
                shown: false
                horizontalPadding: root.horizontalPadding
                verticalPadding: root.verticalPadding
                font: root.font
            }

            CompositorBlurRegion {
                targetWindow: tooltipWindow
                backgroundItem: tooltipContent.blurBackgroundItem
                blurEnabled: tooltipContent.shown
            }
        }
    }

    Loader {
        id: fallbackLoader

        active: root.internalVisibleCondition && (root.anchorWindow === null || root.anchorWindow === undefined)
        sourceComponent: Component {
            ToolTip {
                id: fallbackTooltip

                visible: true
                delay: 0
                padding: 0
                background: null

                contentItem: TooltipContent {
                    text: root.text
                    textFormat: root.textFormat
                    shown: fallbackTooltip.visible
                    horizontalPadding: root.horizontalPadding
                    verticalPadding: root.verticalPadding
                    font: root.font
                }
            }
        }
    }

    component TooltipContent: Item {
        id: contentRoot

        property int textFormat: Text.AutoText
        required property string text
        property bool shown: false
        property real horizontalPadding: 10
        property real verticalPadding: 5
        property alias font: tooltipText.font
        readonly property alias blurBackgroundItem: backgroundRectangle

        implicitWidth: tooltipText.implicitWidth + contentRoot.horizontalPadding * 2
        implicitHeight: tooltipText.implicitHeight + contentRoot.verticalPadding * 2
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            id: backgroundRectangle

            anchors {
                bottom: contentRoot.bottom
                horizontalCenter: contentRoot.horizontalCenter
            }

            color: Appearance.applyAlpha(Appearance.colors.colTooltip, Appearance.backgroundOpacity)
            radius: 8
            opacity: contentRoot.shown ? 1 : 0
            width: contentRoot.shown ? contentRoot.implicitWidth : 0
            height: contentRoot.shown ? contentRoot.implicitHeight : 0
            clip: true

            Behavior on width {
                M3.SpatialAnim {
                    alwaysRunToEnd: true
                    speed: M3Motion.fast
                    exiting: !contentRoot.shown
                }
            }

            Behavior on height {
                M3.SpatialAnim {
                    alwaysRunToEnd: true
                    speed: M3Motion.fast
                    exiting: !contentRoot.shown
                }
            }

            Behavior on opacity {
                M3.EffectsAnim {
                    alwaysRunToEnd: true
                    speed: M3Motion.fast
                }
            }

            Text {
                id: tooltipText

                anchors.centerIn: parent
                text: contentRoot.text
                textFormat: contentRoot.textFormat
                renderType: Fonts.renderType !== undefined ? Fonts.renderType : Text.NativeRendering
                color: Appearance.colors.colOnTooltip
                wrapMode: Text.Wrap
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                font.hintingPreference: Font.PreferNoHinting
            }
        }
    }
}
