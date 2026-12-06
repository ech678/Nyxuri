import QtQuick
import QtQuick.Layouts
import "../../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../common"
import "./notifications"
import "./infotools"

Item {
    id: root

    signal presentationClosed

    property var panelScreen: null
    property bool presentationAllowed: true
    property var weatherSourceOverride: null

    readonly property bool requestedOpen: WidgetState.dashboardSidebarOpen
    readonly property bool onLeft: PersonalizationConfig.dashboardSidebarSide === "left"
    readonly property string activeView: WidgetState.dashboardSidebarView
    readonly property bool isInfoView: activeView !== "weather"

    readonly property alias panelPresented: shade.panelPresented
    readonly property alias contentOperational: shade.contentOperational
    readonly property alias blurBackgroundItem: shade.blurBackgroundItem
    readonly property alias blurBackgroundItems: shade.blurBackgroundItems
    readonly property int instantiatedViewCount: sidebarContentLoader.item ? sidebarContentLoader.item.instantiatedViewCount : 0
    readonly property var weatherView: sidebarContentLoader.item ? sidebarContentLoader.item.weatherView : null
    readonly property bool contentReady: sidebarContentLoader.status === Loader.Ready && sidebarContentLoader.item !== null && sidebarContentLoader.item.readyForPresentation

    function finishClosing() {
        shade.finishClosing();
    }

    function containsPoint(hostX, hostY) {
        return shade.containsPoint(hostX, hostY);
    }

    SidebarShadeFrame {
        id: shade

        anchors.fill: parent
        panelScreen: root.panelScreen
        onLeft: root.onLeft
        requestedOpen: root.requestedOpen
        presentationAllowed: root.presentationAllowed
        contentReady: root.contentReady
        minimumContentHeight: 320
        desiredContentHeight: {
            const pad = NexusStyle.padding.large * 2;
            const primaryH = sidebarContentLoader.item ? sidebarContentLoader.item.desiredPrimaryHeight : (root.isInfoView ? 280 : 640);
            if (!root.isInfoView)
                return pad + primaryH;
            const notifH = notificationList.desiredContentHeight;
            const drawerH = infoDrawer.implicitHeight > 0 ? infoDrawer.implicitHeight : 64;
            return pad + primaryH + NexusStyle.spacing.medium + notifH + NexusStyle.spacing.medium + drawerH;
        }
        onPresentationClosed: root.presentationClosed()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.large
            spacing: NexusStyle.spacing.medium

            Loader {
                id: sidebarContentLoader

                Layout.fillWidth: true
                Layout.fillHeight: !root.isInfoView
                Layout.preferredHeight: root.isInfoView ? (item ? item.desiredPrimaryHeight : 280) : -1
                active: shade.contentRetained
                asynchronous: true
                sourceComponent: dashboardSidebarContentComponent
            }

            NotificationList {
                id: notificationList

                visible: root.isInfoView
                Layout.fillWidth: true
                Layout.fillHeight: !collapsed
                Layout.minimumHeight: collapsed ? implicitHeight : 140
                Layout.preferredHeight: collapsed ? implicitHeight : desiredContentHeight
                collapsed: NotificationService.list.length === 0 && PersonalizationConfig.collapseEmptyNotifications
            }

            InfoToolDrawer {
                id: infoDrawer

                visible: root.isInfoView
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                active: shade.contentOperational && root.isInfoView
            }
        }
    }

    // Keep file selection alive when the sidebar content is unloaded.
    FilePickerWindow {
        id: profileImagePicker

        property bool forAvatar: true

        dialogTitle: forAvatar ? I18n.tr("Choose avatar", "AccountPage") : I18n.tr("Choose banner image", "AccountProfileHeader")
        description: forAvatar ? I18n.tr("Choose an image for your user avatar", "FilePickerWindow") : ""
        selectionPrompt: forAvatar ? I18n.tr("Choose an image", "FilePickerWindow") : dialogTitle
        windowIconName: forAvatar ? "add_photo_alternate" : "wallpaper"

        function chooseImage(avatar) {
            forAvatar = avatar;
            targetScreen = root.panelScreen;
            WidgetState.closeAllPopups();
            const banner = PersonalizationConfig.bannerSource || (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "");
            const parentFolder = banner.substring(0, banner.lastIndexOf("/"));
            openAt(avatar ? picturesDir : (WallpaperSource.isImage(banner) ? parentFolder : PersonalizationConfig.wallpaperFolder));
        }

        onAccepted: (path, isDirectory) => {
            if (isDirectory)
                return;
            if (forAvatar)
                AvatarService.setAvatar(path);
            else
                PersonalizationConfig.setBannerSource(path);
        }
    }

    Loader {
        id: bannerColorPickerLoader
        active: StateProjection.isEnabled("wallpaper")
        source: Qt.resolvedUrl("../../wallpaper/WallpaperColorPicker.qml")
        onLoaded: {
            if (item)
                item.requiresParentWindow = false;
        }
    }

    Component {
        id: dashboardSidebarContentComponent

        DashboardSidebarContent {
            anchors.fill: parent
            screenName: root.panelScreen ? root.panelScreen.name : ""
            onImageSelectionRequested: forAvatar => profileImagePicker.chooseImage(forAvatar)
            onBannerColorRequested: {
                WidgetState.closeAllPopups();
                if (bannerColorPickerLoader.item)
                    bannerColorPickerLoader.item.showFor("banner", "");
            }
            weatherSourceOverride: root.weatherSourceOverride
            foreground: shade.contentOperational
            presentationActive: shade.contentOperational
        }
    }
}
