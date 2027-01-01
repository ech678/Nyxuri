pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.shell
import qs.services.theme
import qs.ui
import qs.commons.i18n
import ".."
import "SearchHighlight.js" as Highlight
import qs.ui.m3 as M3
import "../components"
import qs.ui.containers
import qs.ui.effects

// Fork & Trim from references/caelestia/modules/launcher/items/AppItem.qml
// Faithful Caelestia row geometry (56dp M3 list row, clean spacing, no trailing "Open" clutter)
// with Nyxuri L1/L2 tokens (M3Tokens + M3.StateLayer) and M3E badge support for non-app results.
Item {
    id: root

    required property var modelData
    required property int index
    required property bool selected
    property real itemRadius: M3Tokens.shape.large
    property string query: ""
    property bool fileMode: false
    property bool commandList: false
    property bool unifiedSearch: false
    property bool controlHeld: false
    property bool hoverEnabled: true
    property int iconSize: M3Tokens.dp(40)

    signal selectionRequested(int idx)
    signal activationRequested(int idx)
    signal revealRequested(int idx)
    signal menuOpened
    signal menuClosed

    readonly property string providerKind: String(modelData?.provider || "")
    readonly property bool isWallpaper: providerKind === "wallpapers" || modelData?.iconKind === "wallpaper"
    readonly property bool isApp: !fileMode && !commandList && !isWallpaper && !modelData?.symbol && (providerKind === "" || providerKind === "apps")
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

    implicitHeight: M3Tokens.size.controlM

    M3.StateLayer {
        id: itemState
        anchors.fill: parent
        radius: root.itemRadius
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: M3Tokens.color.m3onSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        anchors.rightMargin: revealButtonLoader.visible && revealButtonLoader.item ? revealButtonLoader.item.width + M3Tokens.padding.small : 0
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
        onPressed: mouse => {
            appDrag.resetGesture();
            itemState.startRipple(mouse.x, mouse.y);
        }
        onReleased: itemState.finishRipple()
        onCanceled: itemState.clearRipple()
        onClicked: mouse => {
            if (appDrag.dragged)
                return;
            root.selectionRequested(root.index);
            if (root.fileMode && mouse.button === Qt.RightButton) {
                if (fileMenuLoader.item)
                    fileMenuLoader.item.popup();
                else
                    fileMenuLoader.active = true;
            } else {
                root.activationRequested(root.index);
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large
        spacing: M3Tokens.spacing.medium

        // Leading visual: App icon / File icon / Wallpaper 16:9 thumbnail / M3E shape badge
        Item {
            id: iconContainer
            Layout.preferredWidth: root.isWallpaper ? 52 : root.iconSize
            Layout.preferredHeight: root.isWallpaper ? 32 : root.iconSize
            Layout.alignment: Qt.AlignVCenter

            FileThemeIcon {
                id: fileIcon
                anchors.fill: parent
                resolvedSources: IconThemeService.resolveFileIcons(candidates)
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
                        radius: M3Tokens.shape.small
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: M3Tokens.color.m3surfaceContainerHigh
                }

                Image {
                    anchors.fill: parent
                    source: root.isWallpaper ? String(root.modelData?.previewUrl || root.modelData?.preview || "") : ""
                    sourceSize.width: 104
                    sourceSize.height: 64
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                }
            }

            Item {
                id: symbolBadge
                anchors.fill: parent
                visible: !fileIcon.visible && !appIcon.visible && !wallpaperThumb.visible

                Loader {
                    anchors.centerIn: parent
                    active: symbolBadge.visible
                    sourceComponent: MaterialShapeCanvas {
                        implicitSize: root.iconSize
                        shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                        color: root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
                    }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: String(root.modelData?.symbol || root.modelData?.icon || "terminal")
                    iconSize: M3Tokens.size.iconS
                    fill: root.selected ? 1 : 0
                    color: root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                }
            }
        }

        // Labels (Caelestia bodyMedium + bodySmall m3onSurfaceVariant)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.dp(2)

            M3.Label {
                Layout.fillWidth: true
                text: Highlight.highlightContent(root.titleText, root.query, M3Tokens.color.m3primary)
                textFormat: Text.StyledText
                role: "bodyMedium"
                emphasized: root.selected
                color: M3Tokens.color.m3onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            M3.Label {
                Layout.fillWidth: true
                visible: root.subtitleText !== ""
                text: root.subtitleText
                textFormat: Text.PlainText
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                elide: root.fileMode && root.controlHeld && root.selected ? Text.ElideMiddle : Text.ElideRight
                maximumLineCount: 1
            }
        }

        // Subtle category badge for non-app unified search rows
        M3.Label {
            Layout.alignment: Qt.AlignVCenter
            visible: root.categoryHint !== "" && !revealButtonLoader.visible
            text: root.categoryHint
            textFormat: Text.PlainText
            role: "labelSmall"
            color: M3Tokens.color.m3onSurfaceVariant
        }

        // File reveal action button (lazy-instantiated only when hovered/selected in file mode)
        Loader {
            id: revealButtonLoader
            active: root.fileMode && (root.selected || itemMouse.containsMouse)
            visible: active
            sourceComponent: M3.IconButton {
                id: revealButton
                size: "xs"
                variant: "standard"
                icon: "folder_open"
                accessibleName: I18n.tr("Show in file manager")
                onClicked: root.revealRequested(root.index)

                PopupToolTip {
                    extraVisibleCondition: revealButton.hovered
                    text: I18n.tr("Show in file manager")
                }
            }
        }
    }

    SpotlightAppDrag {
        id: appDrag
        desktopId: !root.fileMode && !root.commandList && root.modelData?.appObject ? String(root.modelData.appObject.id) : ""
        iconItem: root.modelData?.symbol ? symbolBadge : appIcon
    }

    Loader {
        id: fileMenuLoader
        active: false
        onLoaded: {
            if (item && root.fileMode)
                item.popup();
        }
        sourceComponent: Component {
            StyledMenu {
                id: fileMenu
                onOpened: root.menuOpened()
                onClosed: {
                    root.menuClosed();
                    Qt.callLater(() => {
                        if (fileMenuLoader.item && !fileMenuLoader.item.visible)
                            fileMenuLoader.active = false;
                    });
                }

                StyledMenuItem {
                    text: I18n.tr("Open")
                    iconName: "open_in_new"
                    onTriggered: root.activationRequested(root.index)
                }
                StyledMenuItem {
                    text: I18n.tr("Show in file manager")
                    iconName: "folder_open"
                    onTriggered: root.revealRequested(root.index)
                }
            }
        }
    }
}
