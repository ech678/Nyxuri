pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import ".."
import "./SearchHighlight.js" as Highlight

// Fork & Trim from references/caelestia/modules/launcher/items/AppItem.qml
// Faithful Caelestia row geometry (57px height, clean spacing, no trailing "Open" clutter)
// with Nyxuri L1/L2 tokens (NexusStyle + StateLayer) and M3E badge support for non-app results.
Item {
    id: root

    required property var modelData
    required property int index
    required property bool selected
    property string query: ""
    property bool fileMode: false
    property bool commandList: false
    property bool unifiedSearch: false
    property bool controlHeld: false
    property bool hoverEnabled: true
    property int iconSize: 38

    signal selectionRequested(int idx)
    signal activationRequested(int idx)
    signal revealRequested(int idx)
    signal menuOpened
    signal menuClosed

    readonly property string providerKind: String(modelData?.provider || "")
    readonly property bool isWallpaper: providerKind === "wallpapers" || modelData?.iconKind === "wallpaper"
    readonly property bool isApp: !fileMode && !commandList && !isWallpaper && !modelData?.symbol
        && (providerKind === "" || providerKind === "apps")
    readonly property string titleText: String(modelData?.title || modelData?.name || "")
    readonly property string subtitleText: {
        if (fileMode && controlHeld && selected)
            return String(modelData?.location || modelData?.subtitle || "");
        return String(modelData?.subtitle || modelData?.desc || "");
    }
    readonly property string categoryHint: {
        if (!unifiedSearch || isApp)
            return "";
        switch (providerKind) {
        case "settings":
            return I18n.tr("Settings");
        case "actions":
            return I18n.tr("Actions");
        case "wallpapers":
            return I18n.tr("Wallpapers");
        case "extension":
            return modelData?.sourceId === "files" ? I18n.tr("Files") : I18n.tr("Web");
        default:
            return "";
        }
    }

    implicitHeight: 57

    StateLayer {
        anchors.fill: parent
        layerRadius: NexusStyle.rounding.large
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: Appearance.m3colors.m3onSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        anchors.rightMargin: revealButton.visible ? revealButton.width + NexusStyle.padding.small : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: root.fileMode ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        Accessible.name: root.titleText
        Accessible.role: Accessible.ListItem

        onPositionChanged: {
            if (root.hoverEnabled)
                root.selectionRequested(root.index);
        }
        onEntered: {
            if (root.hoverEnabled)
                root.selectionRequested(root.index);
        }
        onPressed: appDrag.resetGesture()
        onClicked: mouse => {
            if (appDrag.dragged)
                return;
            root.selectionRequested(root.index);
            if (root.fileMode && mouse.button === Qt.RightButton)
                fileMenu.popup();
            else
                root.activationRequested(root.index);
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: NexusStyle.padding.medium
        anchors.rightMargin: NexusStyle.padding.medium
        spacing: NexusStyle.spacing.medium

        // Leading visual: App icon / File icon / Wallpaper 16:9 thumbnail / M3E shape badge
        Item {
            id: iconContainer
            Layout.preferredWidth: root.isWallpaper ? 52 : root.iconSize
            Layout.preferredHeight: root.isWallpaper ? 32 : root.iconSize
            Layout.alignment: Qt.AlignVCenter

            FileThemeIcon {
                id: fileIcon
                anchors.fill: parent
                resolvedSources: ThemeService.resolveFileIcons(candidates)
                active: root.fileMode && !!root.modelData?.file
                visible: active
                entryKey: root.fileMode ? String(root.modelData?.id || "") : ""
                themeIcon: root.fileMode ? String(root.modelData?.icon || "") : ""
                mimeType: active ? String(root.modelData.file.mimeType || "") : ""
                directory: active && root.modelData.file.isDirectory
            }

            ThemeIcon {
                id: appIcon
                anchors.fill: parent
                visible: root.isApp
                iconSource: visible ? ApplicationService.iconSource(root.modelData?.appIcon || root.modelData?.icon || "") : ""
                sourceSize.width: root.iconSize * 2
                sourceSize.height: root.iconSize * 2
                asynchronous: true
                fillMode: Image.PreserveAspectFit
            }

            Item {
                id: wallpaperThumb
                anchors.fill: parent
                visible: root.isWallpaper

                layer.enabled: visible
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: wallpaperThumb.width
                        height: wallpaperThumb.height
                        radius: NexusStyle.rounding.small
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.m3colors.m3surfaceContainerHigh
                }

                Image {
                    anchors.fill: parent
                    source: root.isWallpaper ? String(root.modelData?.previewUrl || root.modelData?.preview || "") : ""
                    sourceSize.width: 104
                    sourceSize.height: 64
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                }
            }

            Item {
                id: symbolBadge
                anchors.fill: parent
                visible: !fileIcon.visible && !appIcon.visible && !wallpaperThumb.visible

                MaterialShapeCanvas {
                    anchors.centerIn: parent
                    implicitSize: root.iconSize
                    shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                    color: root.selected ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHigh
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: String(root.modelData?.symbol || root.modelData?.icon || "terminal")
                    iconSize: NexusStyle.icon.small
                    fill: root.selected ? 1 : 0
                    color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant
                }
            }
        }

        // Labels (Caelestia bodyMedium + bodySmall m3outline)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                text: Highlight.highlightContent(root.titleText, root.query, Appearance.colors.colPrimary)
                textFormat: Text.StyledText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: root.selected ? Font.Medium : Font.Normal
                color: Appearance.colors.colOnSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtitleText !== ""
                text: root.subtitleText
                textFormat: Text.PlainText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3outline
                elide: root.fileMode && root.controlHeld && root.selected ? Text.ElideMiddle : Text.ElideRight
                maximumLineCount: 1
            }
        }

        // Subtle category badge for non-app unified search rows
        StyledText {
            Layout.alignment: Qt.AlignVCenter
            visible: root.categoryHint !== "" && !revealButton.visible
            text: root.categoryHint
            textFormat: Text.PlainText
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.labelSmall
            color: Appearance.m3colors.m3outline
        }

        // File reveal action button
        IconButton {
            id: revealButton
            visible: root.fileMode && (root.selected || itemMouse.containsMouse)
            controlSize: 32
            iconSize: NexusStyle.icon.small
            iconName: "folder_open"
            tooltipText: I18n.tr("Show in file manager")
            iconColor: Appearance.colors.colOnSurfaceVariant
            onClicked: root.revealRequested(root.index)
        }
    }

    SpotlightAppDrag {
        id: appDrag
        desktopId: !root.fileMode && !root.commandList && root.modelData?.appObject
            ? String(root.modelData.appObject.id)
            : ""
        iconItem: root.modelData?.symbol ? symbolBadge : appIcon
    }

    Menu {
        id: fileMenu
        onOpened: root.menuOpened()
        onClosed: root.menuClosed()

        MenuItem {
            text: I18n.tr("Open")
            onTriggered: root.activationRequested(root.index)
        }
        MenuItem {
            text: I18n.tr("Show in file manager")
            onTriggered: root.revealRequested(root.index)
        }
    }
}
