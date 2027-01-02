pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import Quickshell.Services.Notifications
import qs.ui
import qs.commons

Item {
    id: root

    property string appIcon: ""
    property url resolvedAppIcon: ""
    property string image: ""
    property string summary: ""
    property var urgency: NotificationUrgency.Normal
    property bool imageLoaded: false
    property bool imageLoadFailed: false
    property bool appIconLoadFailed: false
    readonly property bool isUrgent: urgency === NotificationUrgency.Critical || String(urgency).endsWith("Critical")
    readonly property real tileRadius: root.isUrgent ? Appearance.rounding.normal : root.width / 2
    readonly property bool appIconIsFile: appIcon.startsWith("file://") || appIcon.startsWith("/")
    readonly property string imageSource: normalizeSource(image)
    readonly property string appIconSource: appIcon === "" ? "" : appIconIsFile ? normalizeSource(appIcon) : root.resolvedAppIcon.toString()
    readonly property bool hasImage: imageSource !== "" && !image.startsWith("icon:")
    readonly property bool hasAppIcon: appIconSource !== ""
    readonly property bool showImage: hasImage && imageLoaded && !imageLoadFailed
    readonly property bool showAppIcon: !showImage && hasAppIcon && !appIconLoadFailed
    readonly property bool showSymbol: !showImage && (!hasAppIcon || appIconLoadFailed)

    function normalizeSource(source) {
        if (!source)
            return "";

        if (!source.startsWith("/"))
            return source;

        return "file://" + source.split("/").map(segment => encodeURIComponent(segment)).join("/");
    }

    implicitWidth: 44
    implicitHeight: 44
    onImageChanged: {
        root.imageLoaded = false;
        root.imageLoadFailed = false;
    }
    onAppIconChanged: root.appIconLoadFailed = false

    Rectangle {
        anchors.fill: parent
        radius: root.tileRadius
        color: root.isUrgent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer
    }

    Text {
        anchors.centerIn: parent
        visible: root.showSymbol
        text: root.isUrgent ? "priority_high" : "notifications"
        renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        font.family: Fonts.materialSymbolsRounded
        font.pixelSize: root.width * 0.55
        color: root.isUrgent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
    }

    ThemeIcon {
        id: appIconImage

        anchors.fill: parent
        anchors.margins: root.appIconIsFile ? 0 : root.width * 0.12
        iconSource: root.appIconSource
        fillMode: root.appIconIsFile ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        asynchronous: true
        visible: root.showAppIcon && !root.appIconIsFile
        onStatusChanged: root.appIconLoadFailed = status === Image.Error
    }

    OpacityMask {
        anchors.fill: parent
        source: appIconImage
        maskSource: imageMask
        visible: root.showAppIcon && root.appIconIsFile
    }

    Image {
        id: notificationImage

        anchors.fill: parent
        source: root.imageSource
        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
        fillMode: Image.PreserveAspectCrop
        cache: false
        asynchronous: true
        visible: false
        onStatusChanged: {
            root.imageLoaded = status === Image.Ready;
            root.imageLoadFailed = status === Image.Error;
        }
    }

    Rectangle {
        id: imageMask

        anchors.fill: parent
        radius: root.tileRadius
        visible: false
    }

    OpacityMask {
        anchors.fill: parent
        source: notificationImage
        maskSource: imageMask
        visible: root.showImage
    }

    Rectangle {
        width: 18
        height: 18
        radius: width / 2
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        color: Appearance.colors.colLayer4
        visible: root.showImage && root.hasAppIcon

        ThemeIcon {
            anchors.centerIn: parent
            width: 14
            height: 14
            iconSource: root.appIconSource
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
    }
}
