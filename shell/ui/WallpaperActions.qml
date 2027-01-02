pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root
    property bool actionsEnabled: true
    property bool paletteEnabled: true
    property real topRadius: Appearance.rounding.normal
    property real bottomRadius: topRadius
    property string fileTooltip: I18n.tr("Choose folder", "WallpaperPage")
    property string clearTooltip: I18n.tr("Clear wallpaper", "WallpaperPage")
    signal chooseFile
    signal chooseColor
    signal clearWallpaper

    component HoverActionButton: Item {
        id: action

        property string iconName: ""
        property string tooltipText: ""
        property bool darkOverlay: false
        property bool disabledHoverFeedback: false
        readonly property bool hovered: actionMouse.containsMouse

        signal clicked()

        implicitWidth: M3Tokens.dp(32)
        implicitHeight: M3Tokens.dp(32)

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) / 2
            color: action.darkOverlay ? Qt.alpha("white", 0.18) : M3Tokens.color.m3surfaceContainerHigh
            opacity: action.enabled ? 1 : M3Tokens.stateOpacity.disabledContent

            M3.StateLayer {
                id: actionState
                anchors.fill: parent
                enabled: action.enabled
                radius: Math.min(width, height) / 2
                hovered: action.hovered
                pressed: actionMouse.pressed
                color: action.darkOverlay ? "white" : M3Tokens.color.m3onSurface
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: action.iconName
                iconSize: M3Tokens.dp(18)
                fill: 1
                color: action.darkOverlay ? "white" : M3Tokens.color.m3onSurface
            }
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            enabled: action.enabled || action.disabledHoverFeedback
            hoverEnabled: true
            cursorShape: action.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                if (action.enabled)
                    actionState.startRipple(mouse.x, mouse.y);
            }
            onReleased: actionState.finishRipple()
            onCanceled: actionState.clearRipple()
            onClicked: {
                if (action.enabled)
                    action.clicked();
            }
        }

        PopupToolTip {
            extraVisibleCondition: action.hovered && action.tooltipText !== ""
            text: action.tooltipText
        }
    }

    HoverHandler {
        id: overlayHover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    Rectangle {
        anchors.fill: parent
        topLeftRadius: root.topRadius
        topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius
        bottomRightRadius: root.bottomRadius
        color: Qt.alpha(M3Tokens.color.m3scrim, 0.7)
        opacity: overlayHover.hovered ? 1 : 0

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: M3Tokens.spacing.extraSmall

            HoverActionButton {
                iconName: "folder_open"
                tooltipText: root.fileTooltip
                darkOverlay: true
                enabled: root.actionsEnabled
                onClicked: root.chooseFile()
            }

            HoverActionButton {
                iconName: "palette"
                tooltipText: root.paletteEnabled ? I18n.tr("Choose color", "WallpaperPage") : I18n.tr("Color and gradient wallpapers require the Quickshell backend", "WallpaperPage")
                darkOverlay: true
                enabled: root.actionsEnabled && root.paletteEnabled
                disabledHoverFeedback: !root.paletteEnabled
                onClicked: root.chooseColor()
            }

            HoverActionButton {
                iconName: "clear"
                tooltipText: root.clearTooltip
                darkOverlay: true
                enabled: root.actionsEnabled
                onClicked: root.clearWallpaper()
            }
        }
    }
}
