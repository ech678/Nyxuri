pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.commons
import qs.services
import qs.services.surfaces
import qs.ui
import ".."

// Shared symmetric wallpaper preview frame used on both Desktop & Overview tabs.
Item {
    id: root

    property string sourcePath: ""
    property bool actionsEnabled: true
    property bool paletteEnabled: true
    property string previewSource: ""
    readonly property bool sourceIsColor: WallpaperService.isColorSource(sourcePath)

    signal chooseFile
    signal chooseColor
    signal clearWallpaper

    implicitWidth: M3Tokens.dp(320)
    implicitHeight: M3Tokens.dp(190)

    Rectangle {
        anchors.fill: parent
        radius: M3Tokens.shape.large
        color: root.sourceIsColor ? root.sourcePath : M3Tokens.color.m3surfaceContainerHigh
        border.width: M3Tokens.size.divider
        border.color: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.5)
    }

    WallpaperImageViewport {
        anchors.fill: parent
        anchors.margins: M3Tokens.size.divider
        sourcePath: root.previewSource || root.sourcePath
        layer.enabled: Boolean(root.previewSource || root.sourcePath)
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: previewMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    Rectangle {
        id: previewMask

        anchors.fill: parent
        anchors.margins: M3Tokens.size.divider
        radius: M3Tokens.innerRadius(M3Tokens.shape.large, M3Tokens.size.divider)
        color: M3Tokens.color.m3scrim
        visible: false
        layer.enabled: Boolean(root.previewSource || root.sourcePath)
    }

    MaterialSymbol {
        anchors.centerIn: parent
        text: "image"
        iconSize: M3Tokens.size.iconL
        color: M3Tokens.color.m3onSurfaceVariant
        visible: root.sourcePath === ""
    }

    WallpaperActions {
        anchors.fill: parent
        topRadius: M3Tokens.shape.large
        bottomRadius: M3Tokens.shape.large
        actionsEnabled: root.actionsEnabled
        paletteEnabled: root.paletteEnabled
        onChooseFile: root.chooseFile()
        onChooseColor: root.chooseColor()
        onClearWallpaper: root.clearWallpaper()
    }
}
