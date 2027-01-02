pragma ComponentBehavior: Bound

import Qt.labs.folderlistmodel
import QtCore
import QtQuick
import QtQuick.Controls.Material
import QtQuick.Effects
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import qs.services.shell
import qs.services.theme
import qs.commons.i18n
import "FilePickerMath.js" as FilePickerMath
import qs.ui.m3 as M3

FloatingWindow {
    id: root

    enum SelectionMode {
        Files,
        Folders,
        FilesAndFolders
    }

    property var targetScreen: null
    property int selectionMode: FilePickerWindow.Files
    property string description: I18n.tr("Choose an image for your user avatar")
    property string dialogTitle: I18n.tr("Choose image")
    property string startPath: picturesDir
    property var nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif"]
    property string windowIconName: "add_photo_alternate"
    property string emptyStateText: I18n.tr("No selectable images in this folder")
    property string selectionPrompt: I18n.tr("Choose an image")
    property string acceptLabel: I18n.tr("Choose")
    property string formatSummary: "JPG · PNG · WebP\nBMP · GIF"
    property var parentModal: null
    property bool requiresParentWindow: false
    property bool allowCurrentFolderSelection: false
    property string currentPath: startPath
    property string selectedPath: ""
    property string selectedName: ""
    property bool selectedIsDir: false
    property bool showHiddenFiles: false
    property bool pathEditing: false
    property string pathDraft: ""
    property bool _completionHandled: true
    property bool _folderModelAttached: true
    property bool destroying: false
    property int _activationAttempts: 0

    readonly property string homeDir: StandardPaths.writableLocation(StandardPaths.HomeLocation)
    readonly property string desktopDir: StandardPaths.writableLocation(StandardPaths.DesktopLocation)
    readonly property string documentsDir: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
    readonly property string musicDir: StandardPaths.writableLocation(StandardPaths.MusicLocation)
    readonly property string picturesDir: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
    readonly property string videosDir: StandardPaths.writableLocation(StandardPaths.MoviesLocation)
    readonly property string downloadsDir: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
    readonly property bool hasSelection: selectedPath !== ""
    readonly property bool currentFolderIsSelection: allowCurrentFolderSelection && selectionMode !== FilePickerWindow.Files && selectedPath === ""
    readonly property bool selectionValid: currentFolderIsSelection || (selectedPath !== "" && ((selectedIsDir && selectionMode !== FilePickerWindow.Files) || (!selectedIsDir && selectionMode !== FilePickerWindow.Folders)))
    readonly property alias blurController: pickerBlurController
    readonly property alias blurBackground: outerBackground
    readonly property alias fileGridView: fileGrid
    readonly property real fileGridInset: 10
    readonly property real fileGridContainerRadius: Appearance.rounding.large
    readonly property real fileGridRadius: Math.max(0, root.fileGridContainerRadius - root.fileGridInset)

    signal accepted(string path, bool isDirectory)
    signal rejected

    visible: false
    title: "nyxuri-file-picker"
    implicitWidth: 920
    implicitHeight: 600
    minimumSize: Qt.size(680, 440)
    color: "transparent"
    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: Appearance.colors.colPrimary

    onTargetScreenChanged: {
        if (targetScreen)
            screen = targetScreen;
    }
    onParentModalChanged: WindowCompat.syncTransientParent(root, root.parentModal)
    onCurrentPathChanged: Qt.callLater(root.refreshBreadcrumbs)
    onVisibleChanged: {
        if (visible) {
            WindowCompat.syncTransientParent(root, root.parentModal);
            Qt.callLater(fileGrid.refreshLayout);
            _activationAttempts = 0;
            activationRetry.restart();
        } else {
            activationRetry.stop();
            _activationAttempts = 0;
        }
    }
    onClosed: {
        if (_completionHandled)
            return;
        _completionHandled = true;
        visible = false;
        pathEditing = false;
        clearSelection();
        rejected();
    }
    Component.onCompleted: {
        ShellStartupService.registerQmlResource("FilePickerWindow", "window", root);
        Qt.callLater(() => WindowCompat.syncTransientParent(root, root.parentModal));
        currentPath = normalizePath(currentPath) || normalizePath(picturesDir) || "/";
        pathDraft = currentPath;
        refreshBreadcrumbs();
    }

    Shortcut {
        enabled: root.visible
        sequence: "Escape"
        onActivated: root.handleEscape()
    }
    Shortcut {
        enabled: root.visible
        sequences: ["Return", "Enter"]
        onActivated: root.handleReturn()
    }
    Connections {
        target: dialogFocus.Window
        function onActiveChanged() {
            if (dialogFocus.Window.active)
                root.restoreFocus();
        }
    }
    Timer {
        id: activationRetry
        interval: 80
        repeat: true
        onTriggered: root.requestActivation()
    }
    Component.onDestruction: {
        root.destroying = true;
        ShellStartupService.unregisterQmlResource("FilePickerWindow", "window", root);
    }

    function encodeFileUrl(path) {
        return FilePickerMath.encodeFileUrl(path, root.homeDir);
    }

    function normalizePath(path) {
        return FilePickerMath.normalizePath(path, root.homeDir);
    }

    function buildBreadcrumbItems(path) {
        const model = FilePickerMath.breadcrumbModel(path, root.homeDir);
        const items = [];
        if (model.insideHome) {
            items.push({
                label: I18n.tr("Home"),
                path: model.homePath,
                iconName: "home"
            });
        } else {
            items.push({
                label: I18n.tr("File system"),
                path: "/",
                iconName: "hard_drive"
            });
        }
        for (const part of model.parts) {
            items.push({
                label: part.label,
                path: part.path,
                iconName: ""
            });
        }
        return items;
    }

    function refreshBreadcrumbs() {
        if (root.destroying)
            return;
        const items = root.buildBreadcrumbItems(currentPath);
        breadcrumbModel.clear();
        for (const item of items)
            breadcrumbModel.append(item);
        Qt.callLater(() => {
            if (root.destroying || !pathBar)
                return;
            pathBar.revealCurrent();
        });
    }

    function beginPathEditing() {
        pathDraft = currentPath;
        pathEditing = true;
        Qt.callLater(() => {
            pathBar.pathEditor.forceActiveFocus();
            pathBar.pathEditor.selectAll();
        });
    }

    function cancelPathEditing() {
        if (!pathEditing)
            return;
        pathEditing = false;
        pathDraft = currentPath;
        Qt.callLater(root.restoreFocus);
    }

    function commitPathEditing() {
        const normalized = normalizePath(pathDraft);
        if (normalized !== "")
            navigateTo(normalized);
        else
            cancelPathEditing();
        if (normalized !== "" && visible)
            Qt.callLater(root.restoreFocus);
    }

    function handleEscape() {
        if (!visible || _completionHandled)
            return;
        if (pathEditing)
            cancelPathEditing();
        else
            dismiss();
    }

    function handleReturn() {
        if (!visible || _completionHandled)
            return;
        if (pathEditing) {
            commitPathEditing();
            return;
        }
        if (selectionValid)
            acceptSelection();
    }

    function restoreFocus() {
        if (!visible || destroying)
            return;
        if (pathEditing) {
            pathBar.pathEditor.forceActiveFocus();
            return;
        }
        dialogFocus.forceActiveFocus();
        fileGrid.forceActiveFocus();
    }

    function activateWindow() {
        if (!visible || destroying)
            return false;
        const target = ToplevelManager.toplevels.values.find(window => window.title === root.title);
        if (!target)
            return false;
        target.activate();
        return true;
    }

    function requestActivation() {
        if (!visible || destroying || _activationAttempts >= 12) {
            activationRetry.stop();
            return;
        }
        _activationAttempts += 1;
        const activated = activateWindow();
        restoreFocus();
        if (activated)
            activationRetry.stop();
    }

    function openAt(path) {
        if (root.requiresParentWindow && !root.parentModal) {
            console.warn("FilePickerWindow cannot open without parentModal");
            return;
        }
        currentPath = normalizePath(path && path !== "" ? path : picturesDir) || normalizePath(picturesDir) || "/";
        pathEditing = false;
        pathDraft = currentPath;
        refreshBreadcrumbs();
        clearSelection();
        if (targetScreen)
            screen = targetScreen;
        _completionHandled = false;
        visible = true;
        Qt.callLater(root.restoreFocus);
    }

    function dismiss() {
        if (!visible || _completionHandled)
            return;
        _completionHandled = true;
        visible = false;
        pathEditing = false;
        clearSelection();
        rejected();
    }

    function acceptSelection() {
        if (!selectionValid)
            return;
        const path = currentFolderIsSelection ? currentPath : selectedPath;
        const isDirectory = currentFolderIsSelection || selectedIsDir;
        _completionHandled = true;
        visible = false;
        clearSelection();
        accepted(path, isDirectory);
    }

    function clearSelection() {
        selectedPath = "";
        selectedName = "";
        selectedIsDir = false;
    }

    function navigateTo(path) {
        const normalized = normalizePath(path);
        if (normalized === "")
            return;
        currentPath = normalized;
        pathDraft = normalized;
        pathEditing = false;
        clearSelection();
        refreshBreadcrumbs();
    }

    function navigateUp() {
        if (currentPath === "/")
            return;
        const index = currentPath.lastIndexOf("/");
        navigateTo(index <= 0 ? "/" : currentPath.substring(0, index));
    }

    function selectEntry(path, name, isDir) {
        const normalized = normalizePath(path);
        if (normalized === "") {
            clearSelection();
            return;
        }
        selectedPath = normalized;
        selectedName = String(name || "");
        selectedIsDir = Boolean(isDir);
    }

    function openEntry(path, name, isDir) {
        if (isDir)
            navigateTo(path);
        else {
            selectEntry(path, name, false);
            acceptSelection();
        }
    }

    function setHiddenFilesVisible(visible) {
        if (showHiddenFiles === visible)
            return;

        clearSelection();
        _folderModelAttached = false;
        Qt.callLater(() => {
            showHiddenFiles = visible;
            Qt.callLater(() => {
                _folderModelAttached = true;
                fileGrid.positionViewAtBeginning();
                Qt.callLater(fileGrid.refreshLayout);
            });
        });
    }

    function isImageName(name) {
        return FilePickerMath.isImageName(name);
    }

    FolderListModel {
        id: folderModel

        folder: (root.visible && root._folderModelAttached) ? root.encodeFileUrl(root.currentPath) : ""
        showDirs: true
        showFiles: root.selectionMode !== FilePickerWindow.Folders
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: root.showHiddenFiles
        caseSensitive: false
        nameFilters: root.nameFilters
        sortField: FolderListModel.Name
    }

    ListModel {
        id: breadcrumbModel
    }

    FocusScope {
        id: dialogFocus

        property real revealProgress: root.visible ? 1 : 0

        anchors.fill: parent
        focus: root.visible
        opacity: revealProgress
        scale: 0.97 + revealProgress * 0.03

        Behavior on revealProgress {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Keys.onEscapePressed: event => {
            root.handleEscape();
            event.accepted = true;
        }
        Keys.onReturnPressed: event => {
            root.handleReturn();
            event.accepted = true;
        }
        Keys.onEnterPressed: event => {
            root.handleReturn();
            event.accepted = true;
        }
        Keys.onPressed: event => {
            if (!root.pathEditing && event.key === Qt.Key_Backspace) {
                root.navigateUp();
                event.accepted = true;
            }
        }

        Rectangle {
            id: outerBackground

            anchors.fill: parent
            z: -2
            color: BlurService.backgroundColor(Appearance.m3colors.m3surface)
        }

        CompositorBlurRegion {
            id: pickerBlurController

            targetWindow: root
            backgroundItem: outerBackground
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            z: -1
            onPressed: event => {
                if (event.button === Qt.LeftButton && root.pathEditing)
                    root.cancelPathEditing();
                event.accepted = true;
            }
            onClicked: event => event.accepted = true
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: eventPoint => {
                if (!root.pathEditing)
                    return;

                const pathEditor = pathBar.pathEditor;
                const topLeft = pathEditor.mapToItem(dialogFocus, 0, 0);
                const position = eventPoint.position;
                const insideEditor = position.x >= topLeft.x && position.x <= topLeft.x + pathEditor.width && position.y >= topLeft.y && position.y <= topLeft.y + pathEditor.height;
                if (!insideEditor)
                    root.cancelPathEditing();
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 12

            Item {
                id: titleBar

                Layout.fillWidth: true
                Layout.preferredHeight: 58

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 2
                    spacing: 14

                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colPrimaryContainer

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.windowIconName
                            iconSize: 25
                            fill: 1
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        StyledText {
                            Layout.fillWidth: true
                            text: root.dialogTitle
                            color: Appearance.colors.colOnSurface
                            font.family: Fonts.ui
                            font.pixelSize: M3Tokens.type.baseline.bodyLarge.size
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.description
                            color: Appearance.colors.colSubtext
                            font.family: Fonts.ui
                            font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                            elide: Text.ElideRight
                        }
                    }

                    FilePickerToolButton {
                        iconName: "close"
                        tooltipText: I18n.tr("Close")
                        onClicked: root.dismiss()
                    }
                }

                DragHandler {
                    target: null
                    acceptedButtons: Qt.LeftButton
                    onActiveChanged: {
                        if (active)
                            WindowCompat.startSystemMove(root);
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                FilePickerPlacesSidebar {
                    currentPath: root.currentPath
                    homeDir: root.homeDir
                    desktopDir: root.desktopDir
                    documentsDir: root.documentsDir
                    musicDir: root.musicDir
                    picturesDir: root.picturesDir
                    videosDir: root.videosDir
                    downloadsDir: root.downloadsDir
                    formatSummary: root.formatSummary
                    onNavigateRequested: path => root.navigateTo(path)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    FilePickerPathBar {
                        id: pathBar

                        currentPath: root.currentPath
                        pathEditing: root.pathEditing
                        pathDraft: root.pathDraft
                        showHiddenFiles: root.showHiddenFiles
                        breadcrumbModel: breadcrumbModel
                        onNavigateUpRequested: root.navigateUp()
                        onPathDraftEdited: value => root.pathDraft = value
                        onPathCommitRequested: root.commitPathEditing()
                        onPathCancelRequested: root.cancelPathEditing()
                        onBeginEditingRequested: root.beginPathEditing()
                        onHiddenFilesToggled: root.setHiddenFilesVisible(!root.showHiddenFiles)
                        onBreadcrumbRequested: path => root.navigateTo(path)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: root.fileGridContainerRadius
                        color: Appearance.colors.colSurfaceContainer
                        clip: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            visible: folderModel.count === 0

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: "scan_delete"
                                iconSize: 52
                                color: Appearance.colors.colOutline
                            }

                            StyledText {
                                text: root.emptyStateText
                                color: Appearance.colors.colSubtext
                                font.family: Fonts.ui
                                font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
                            }
                        }

                        StyledGridView {
                            id: fileGrid

                            function refreshLayout() {
                                if (!root.visible || width <= 0 || height <= 0)
                                    return;
                                forceLayout();
                            }

                            anchors.fill: parent
                            anchors.margins: root.fileGridInset
                            clip: true
                            layer.enabled: root.visible && root.fileGridRadius > 0
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: fileGrid.width
                                    height: fileGrid.height
                                    color: "white"
                                    antialiasing: true
                                    topLeftRadius: root.fileGridRadius
                                    topRightRadius: root.fileGridRadius
                                    bottomLeftRadius: root.fileGridRadius
                                    bottomRightRadius: root.fileGridRadius
                                }
                            }
                            // Keep the file picker virtualized tightly around the
                            // viewport. Large folders may expose thousands of
                            // entries; the delegate already owns its thumbnail
                            // and must not be retained in an off-screen buffer.
                            cacheBuffer: 0
                            cellWidth: width > 0 ? width / Math.max(1, Math.floor(width / 146)) : 146
                            cellHeight: 142
                            model: root._folderModelAttached ? folderModel : null
                            animateAppearance: false
                            animateMovement: false
                            onWidthChanged: Qt.callLater(fileGrid.refreshLayout)
                            onHeightChanged: Qt.callLater(fileGrid.refreshLayout)
                            onCellWidthChanged: Qt.callLater(fileGrid.refreshLayout)
                            footer: Item {
                                width: fileGrid.width
                                height: M3Tokens.dp(24)
                            }

                            delegate: Item {
                                id: fileItem

                                required property int index
                                required property string fileName
                                required property string filePath
                                required property bool fileIsDir

                                property bool appeared: fileItem.index >= 24
                                readonly property bool selected: root.selectedPath === root.normalizePath(filePath)
                                readonly property real initialX: ((index * 37) % 3 - 1) * 24
                                readonly property real initialY: ((index * 53) % 5 - 2) * 10

                                width: fileGrid.cellWidth - 8
                                height: fileGrid.cellHeight - 8
                                opacity: appeared ? 1 : 0
                                scale: appeared ? 1 : 0.76
                                rotation: appeared ? 0 : ((index % 3) - 1) * 3
                                transform: Translate {
                                    x: fileItem.appeared ? 0 : fileItem.initialX
                                    y: fileItem.appeared ? 0 : fileItem.initialY
                                }

                                Behavior on opacity {
                                    enabled: !fileItem.appeared
                                    M3.EffectsAnim {
                                        speed: M3Motion.fast
                                    }
                                }
                                Behavior on scale {
                                    enabled: !fileItem.appeared
                                    M3.SpatialAnim {
                                        speed: M3Motion.normal
                                    }
                                }
                                Behavior on rotation {
                                    enabled: !fileItem.appeared
                                    M3.SpatialAnim {
                                        speed: M3Motion.normal
                                    }
                                }

                                Loader {
                                    active: !fileItem.appeared
                                    sourceComponent: Timer {
                                        interval: Math.min(260, fileItem.index * 18) + ((fileItem.index * 29) % 5) * 8
                                        running: true
                                        repeat: false
                                        onTriggered: fileItem.appeared = true
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: M3Tokens.shape.large
                                    color: fileItem.selected ? M3Tokens.color.m3secondaryContainer : "transparent"

                                    M3.StateLayer {
                                        id: fileState
                                        anchors.fill: parent
                                        radius: M3Tokens.shape.large
                                        hovered: fileMouse.containsMouse
                                        pressed: fileMouse.pressed
                                        color: fileItem.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                    }
                                }

                                Item {
                                    anchors.fill: parent

                                    Item {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 8
                                        height: 92

                                        Image {
                                            id: previewImage

                                            anchors.fill: parent
                                            source: !fileItem.fileIsDir && root.isImageName(fileItem.fileName) && WallpaperThumbnailService.revision >= 0 ? WallpaperThumbnailService.thumbnailUrl(fileItem.filePath, 256, 256) : ""
                                            sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: false
                                            visible: false
                                        }

                                        // Only allocate the mask + MultiEffect FBO for ready image tiles (not directories/docs).
                                        Loader {
                                            anchors.fill: parent
                                            active: !fileItem.fileIsDir && previewImage.status === Image.Ready
                                            sourceComponent: Item {
                                                anchors.fill: parent

                                                Rectangle {
                                                    id: previewMask

                                                    anchors.fill: parent
                                                    radius: Appearance.rounding.normal
                                                    color: "black"
                                                    visible: false
                                                    layer.enabled: true
                                                }

                                                MultiEffect {
                                                    anchors.fill: parent
                                                    source: previewImage
                                                    maskEnabled: true
                                                    maskSource: previewMask
                                                    maskThresholdMin: 0.5
                                                    maskSpreadAtMin: 1
                                                }
                                            }
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: Appearance.rounding.normal
                                            color: Appearance.colors.colSurfaceContainerHighest
                                            visible: fileItem.fileIsDir || previewImage.status !== Image.Ready

                                            MaterialSymbol {
                                                anchors.centerIn: parent
                                                text: fileItem.fileIsDir ? "folder" : root.isImageName(fileItem.fileName) ? "image" : "draft"
                                                iconSize: 38
                                                fill: fileItem.fileIsDir ? 1 : 0
                                                color: fileItem.fileIsDir ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
                                            }
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 6
                                            width: 27
                                            height: 27
                                            radius: Appearance.rounding.full
                                            visible: fileItem.selected
                                            color: Appearance.colors.colPrimary

                                            MaterialSymbol {
                                                anchors.centerIn: parent
                                                text: "check"
                                                iconSize: 17
                                                color: Appearance.colors.colOnPrimary
                                            }
                                        }
                                    }

                                    StyledText {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        anchors.bottomMargin: 9
                                        text: fileItem.fileName
                                        color: fileItem.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                        font.family: Fonts.ui
                                        font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                                        font.weight: fileItem.selected ? Font.DemiBold : Font.Normal
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideMiddle
                                    }
                                }

                                MouseArea {
                                    id: fileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => fileState.startRipple(mouse.x, mouse.y)
                                    onReleased: fileState.finishRipple()
                                    onCanceled: fileState.clearRipple()
                                    onClicked: root.selectEntry(filePath, fileName, fileIsDir)
                                    onDoubleClicked: root.openEntry(filePath, fileName, fileIsDir)
                                }
                            }
                        }
                    }

                    FilePickerActionBar {
                        selectedPath: root.selectedPath
                        selectedName: root.selectedName
                        selectedIsDir: root.selectedIsDir
                        selectionValid: root.selectionValid
                        currentPath: root.currentPath
                        currentFolderIsSelection: root.currentFolderIsSelection
                        selectionPrompt: root.selectionPrompt
                        acceptLabel: root.acceptLabel
                        hasSelection: root.hasSelection
                        onClearRequested: root.clearSelection()
                        onAcceptRequested: root.acceptSelection()
                    }
                }
            }
        }
    }
}
