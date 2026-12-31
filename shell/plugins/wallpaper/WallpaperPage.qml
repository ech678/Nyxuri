pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import "components"

// Wallpaper page (M3 Expressive × Noctalia density): thin host over 3
// orthogonal sub-tabs: Desktop | Motion & Parallax | Overview.
// All lazy modal/picker proxies live outside the scrolling ColumnLayout.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("wallpaper")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property string activeTab: "desktop"
    property string selectedDesktopOutput: ""
    property string selectedOverviewOutput: ""

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Desktop"),
            "icon": "wallpaper",
            "value": "desktop"
        },
        {
            "label": I18n.tr("Motion & Parallax"),
            "icon": "animation",
            "value": "motion"
        },
        {
            "label": I18n.tr("Overview"),
            "icon": "dashboard",
            "value": "overview"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root.activeTab)
                return i;
        }
        return 0;
    }

    readonly property var outputOptions: {
        const result = [
            {
                "value": "",
                "label": I18n.tr("Global")
            }
        ];
        for (let index = 0; index < Quickshell.screens.length; index += 1) {
            const name = String(Quickshell.screens[index].name);
            result.push({
                "value": name,
                "label": name
            });
        }
        return result;
    }

    readonly property string currentWallpaperPath: WallpaperService.wallpaperForScreen(selectedDesktopOutput)
    readonly property string currentOverviewPath: WallpaperService.overviewWallpaperForScreen(selectedOverviewOutput)
    readonly property string currentDesktopFillMode: selectedDesktopOutput !== "" ? PersonalizationConfig.monitorFillMode(selectedDesktopOutput) : PersonalizationConfig.wallpaperFillMode
    readonly property bool panoramaSelected: currentDesktopFillMode === "panorama"

    function showTab(tab) {
        const valid = tab === "motion" || tab === "overview" ? tab : "desktop";
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "wallpaper.section.transition" || anchorId === "wallpaper.section.parallax-effects")
            return "motion";
        if (anchorId === "wallpaper.section.overview-background")
            return "overview";
        return "desktop";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("wallpaper.section.") === 0)
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        root.showTab(root.tabForAnchor(id));
        return "ready";
    }

    function chooseWallpaperFile() {
        const base = WallpaperService.isImagePath(root.currentWallpaperPath) ? WallpaperService.parentFolder(root.currentWallpaperPath) : PersonalizationConfig.wallpaperFolder;
        wallpaperFileBrowser.openAt(base || PersonalizationConfig.wallpaperFolder);
    }

    function chooseWallpaperColor() {
        wallpaperColorPicker.showFor("desktop", root.selectedDesktopOutput);
    }

    function chooseOverviewFile() {
        const base = WallpaperService.isImagePath(root.currentOverviewPath) ? WallpaperService.parentFolder(root.currentOverviewPath) : PersonalizationConfig.wallpaperFolder;
        overviewFileBrowser.openAt(base || PersonalizationConfig.wallpaperFolder);
    }

    function chooseOverviewColor() {
        overviewColorPicker.showFor("overview", root.selectedOverviewOutput);
    }

    function closeChildWindows() {
        wallpaperFileBrowser.dismiss();
        wallpaperColorPicker.close();
        overviewFileBrowser.dismiss();
        overviewColorPicker.close();
        bezierCurveLayerEditor.dismiss();
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        WallpaperService.refreshOverviewBackdropRule();
    }

    component LazyFileBrowser: Item {
        id: browserProxy

        property var parentModal: null
        property string startPath: ""
        property bool _requested: false
        property string _pendingPath: ""

        signal fileSelected(string path)
        signal folderSelected(string path)

        function openAt(path) {
            _pendingPath = String(path || "");
            _requested = true;
            if (browserLoader.item) {
                const target = _pendingPath;
                _pendingPath = "";
                browserLoader.item.openAt(target);
            }
        }

        function dismiss() {
            _pendingPath = "";
            if (browserLoader.item)
                browserLoader.item.dismiss();
            _requested = false;
        }

        LazyLoader {
            id: browserLoader

            active: browserProxy._requested
            onItemChanged: {
                if (item && browserProxy._requested) {
                    const target = browserProxy._pendingPath;
                    browserProxy._pendingPath = "";
                    item.openAt(target);
                }
            }

            WallpaperFileBrowser {
                parentModal: browserProxy.parentModal
                startPath: browserProxy.startPath
                onFolderSelected: path => {
                    browserProxy.folderSelected(path);
                    Qt.callLater(() => {
                        browserProxy._requested = false;
                    });
                }
                onFileSelected: path => {
                    browserProxy.fileSelected(path);
                    Qt.callLater(() => {
                        browserProxy._requested = false;
                    });
                }
                onRejected: Qt.callLater(() => {
                    browserProxy._requested = false;
                })
                onVisibleChanged: {
                    if (!visible)
                        Qt.callLater(() => {
                            browserProxy._requested = false;
                        });
                }
            }
        }
    }

    component LazyColorPicker: Item {
        id: colorProxy

        property var parentModal: null
        property bool _requested: false
        property string _pendingTarget: ""
        property string _pendingOutput: ""

        function showFor(target, output) {
            _pendingTarget = String(target || "");
            _pendingOutput = String(output || "");
            _requested = true;
            if (colorLoader.item) {
                const targetArg = _pendingTarget;
                const outputArg = _pendingOutput;
                _pendingTarget = "";
                _pendingOutput = "";
                colorLoader.item.showFor(targetArg, outputArg);
                if (!colorLoader.item.shouldBeVisible)
                    Qt.callLater(() => {
                        colorProxy._requested = false;
                    });
            }
        }

        function close() {
            _pendingTarget = "";
            _pendingOutput = "";
            if (colorLoader.item)
                colorLoader.item.close();
            _requested = false;
        }

        LazyLoader {
            id: colorLoader

            active: colorProxy._requested
            onItemChanged: {
                if (item && colorProxy._requested) {
                    const targetArg = colorProxy._pendingTarget;
                    const outputArg = colorProxy._pendingOutput;
                    colorProxy._pendingTarget = "";
                    colorProxy._pendingOutput = "";
                    item.showFor(targetArg, outputArg);
                    if (!item.shouldBeVisible)
                        Qt.callLater(() => {
                            colorProxy._requested = false;
                        });
                }
            }

            WallpaperColorPicker {
                parentModal: colorProxy.parentModal
                onShouldBeVisibleChanged: {
                    if (!shouldBeVisible)
                        Qt.callLater(() => {
                            colorProxy._requested = false;
                        });
                }
            }
        }
    }

    Item {
        id: contentRoot

        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.spacing.medium

            M3.ButtonGroup {
                id: wallpaperTabBar

                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "s"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                selectedIndex: root.activeTabIndex
                model: root.tabOptions
                onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
            }

            WallpaperDesktopSection {
                visible: root.activeTab === "desktop"
                selectedOutput: root.selectedDesktopOutput
                outputOptions: root.outputOptions
                onOutputSelected: out => root.selectedDesktopOutput = out
                onChooseFileRequested: root.chooseWallpaperFile()
                onChooseColorRequested: root.chooseWallpaperColor()
            }

            WallpaperMotionSection {
                visible: root.activeTab === "motion"
                cappedWidth: root.cappedWidth
                panoramaSelected: root.panoramaSelected
                onBezierEditorRequested: curve => bezierCurveLayerEditor.openWithCurve(curve)
            }

            WallpaperOverviewSection {
                visible: root.activeTab === "overview"
                selectedOutput: root.selectedOverviewOutput
                outputOptions: root.outputOptions
                onOutputSelected: out => root.selectedOverviewOutput = out
                onChooseFileRequested: root.chooseOverviewFile()
                onChooseColorRequested: root.chooseOverviewColor()
            }
        }

        // Non-visual lazy window proxies kept outside ColumnLayout to avoid phantom gaps.
        Item {
            visible: false

            LazyFileBrowser {
                id: wallpaperFileBrowser

                parentModal: root.parentModal
                startPath: PersonalizationConfig.wallpaperFolder
                onFolderSelected: path => WallpaperService.setWallpaperFolder(path)
                onFileSelected: path => WallpaperService.setWallpaperFromFile(path, root.selectedDesktopOutput)
            }

            LazyColorPicker {
                id: wallpaperColorPicker
                parentModal: root.parentModal
            }

            LazyFileBrowser {
                id: overviewFileBrowser

                parentModal: root.parentModal
                startPath: PersonalizationConfig.wallpaperFolder
                onFileSelected: path => WallpaperService.setOverviewWallpaper(path, root.selectedOverviewOutput)
            }

            LazyColorPicker {
                id: overviewColorPicker
                parentModal: root.parentModal
            }

            Item {
                id: bezierCurveLayerEditor

                property bool _requested: false
                property var _pendingCurve: null

                function openWithCurve(curve) {
                    _pendingCurve = curve;
                    _requested = true;
                    if (bezierLoader.item) {
                        const targetCurve = _pendingCurve;
                        _pendingCurve = null;
                        bezierLoader.item.openWithCurve(targetCurve);
                    }
                }

                function dismiss() {
                    _pendingCurve = null;
                    if (bezierLoader.item)
                        bezierLoader.item.dismiss();
                    _requested = false;
                }

                LazyLoader {
                    id: bezierLoader

                    active: bezierCurveLayerEditor._requested
                    onItemChanged: {
                        if (item && bezierCurveLayerEditor._requested) {
                            const targetCurve = bezierCurveLayerEditor._pendingCurve;
                            bezierCurveLayerEditor._pendingCurve = null;
                            item.openWithCurve(targetCurve);
                        }
                    }

                    BezierCurveLayerEditor {
                        parentModal: root.parentModal
                        onCurveEdited: nextCurve => WallpaperService.setTransitionBezierCurve(nextCurve)
                        onVisibleChanged: {
                            if (!visible)
                                Qt.callLater(() => {
                                    bezierCurveLayerEditor._requested = false;
                                });
                        }
                    }
                }
            }
        }
    }
}
