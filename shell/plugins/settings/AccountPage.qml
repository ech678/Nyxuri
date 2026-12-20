pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import "../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

// Account page (M3 rebuild): NexusPageBase scaffold + AccountProfileHeader
// hero, then Language / Bluetooth / Keyboard shortcuts / Personalization
// connected groups built from the M1 atom suite. Business truths (identity,
// avatar, wallpaper, bluetooth, network, shortcuts, language) keep their
// owners; only the presentation changed. Custom rows survive where the atom
// suite has no shape: paired-device rows and the wallpaper quick grid.
NexusPageBase {
    id: root

    title: I18n.tr("Account")

    // Window contract surface — consumed by ControlCenterWindow.
    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    signal navigateRequested(string pageId)

    onPresentationActiveChanged: SystemIdentityService.setUptimeConsumer("account-page", root.presentationActive)
    Component.onDestruction: SystemIdentityService.setUptimeConsumer("account-page", false)

    function closeChildWindows() {
        bannerEditor.close();
        avatarPicker.dismiss();
    }

    readonly property var languageOptions: I18nService.supportedLanguages.map(lang => ({
                "label": lang.label,
                "value": lang.code
            }))
    readonly property var hotCornerIds: ["top-left", "top-right", "bottom-left", "bottom-right"]
    readonly property var hotCornerLabels: ({
            "top-left": I18n.tr("Top left"),
            "top-right": I18n.tr("Top right"),
            "bottom-left": I18n.tr("Bottom left"),
            "bottom-right": I18n.tr("Bottom right")
        })
    readonly property var hotCornerActionOptions: {
        const options = [
            {
                "value": "disabled",
                "label": I18n.tr("Disabled")
            },
            {
                "value": "overview",
                "label": I18n.tr("Overview")
            }
        ];
        if (CompositorDriver.supportsSpreadOverview) {
            options.push({
                "value": "spread",
                "label": I18n.tr("Window spread")
            });
        }
        return options.concat([
            {
                "value": "dashboard:info",
                "label": I18n.tr("Dashboard · Info")
            },
            {
                "value": "dashboard:drawer",
                "label": I18n.tr("Dashboard · Drawer")
            },
            {
                "value": "dashboard:weather",
                "label": I18n.tr("Dashboard · Weather")
            },
            {
                "value": "quicksettings:settings",
                "label": I18n.tr("Quick settings · Settings")
            },
            {
                "value": "quicksettings:network",
                "label": I18n.tr("Quick settings · Network")
            },
            {
                "value": "quicksettings:bluetooth",
                "label": I18n.tr("Quick settings · Bluetooth")
            },
            {
                "value": "quicksettings:audio",
                "label": I18n.tr("Quick settings · Audio")
            },
            {
                "value": "quicksettings:microphone",
                "label": I18n.tr("Quick settings · Microphone")
            },
            {
                "value": "quicksettings:idle",
                "label": I18n.tr("Quick settings · Idle")
            },
            {
                "value": "quicksettings:night",
                "label": I18n.tr("Quick settings · Night light")
            }
        ]);
    }
    readonly property var colorModeOptions: [
        {
            "label": I18n.tr("Light"),
            "value": "light"
        },
        {
            "label": I18n.tr("Dark"),
            "value": "dark"
        }
    ]
    // Quick-pick tiles always tile the full row: 6 items divide exactly into
    // 6 columns (wide) or 2 rows of 3 (narrow), so there is never a ragged
    // trailing cell or dead side space. The tile width is derived from the
    // row, never capped — the old 152px cap was tuned for a ~450px card and
    // broke apart inside the 800px Nexus column.
    readonly property int wallpaperColumns: wallpaperGrid.width >= M3Tokens.dp(640) ? 6 : 3
    readonly property real wallpaperPreviewWidth: (wallpaperGrid.width - (wallpaperColumns - 1) * M3Tokens.spacing.small) / wallpaperColumns
    readonly property real wallpaperPreviewHeight: Math.round(root.wallpaperPreviewWidth / 1.25)
    readonly property var pairedBluetoothDevices: {
        const result = [];
        const seen = {};
        const groups = [BluetoothService.connectedDevices.filter(device => device.paired || device.bonded || device.trusted), BluetoothService.pairedDevices];
        for (const group of groups) {
            for (const device of group) {
                const key = String(device.address || device.id || device.name || "");
                if (seen[key])
                    continue;
                seen[key] = true;
                result.push(device);
            }
        }
        return result;
    }
    readonly property var wallpaperChoices: {
        const values = [];
        const wp = ActionGateway.wallpaperHost;
        const current = wp ? wp.currentWallpaper : "";
        if (current)
            values.push(current);
        const wps = wp ? (wp.wallpapers || []) : [];
        for (const path of wps) {
            if (values.indexOf(path) < 0)
                values.push(path);
            if (values.length >= 6)
                break;
        }
        return values;
    }

    function bluetoothIcon(device) {
        const icon = String(device && device.icon || "").toLowerCase();
        if (icon.indexOf("head") >= 0 || icon.indexOf("audio") >= 0)
            return "headphones";
        if (icon.indexOf("keyboard") >= 0)
            return "keyboard";
        if (icon.indexOf("mouse") >= 0)
            return "mouse";
        if (icon.indexOf("phone") >= 0)
            return "smartphone";
        return "bluetooth";
    }

    function bluetoothState(device) {
        if (device.connected)
            return I18n.tr("Connected");
        return I18n.tr("Paired");
    }

    function bluetoothAction(device) {
        if (device.connected)
            BluetoothService.disconnectDevice(device);
        else
            BluetoothService.connectDevice(device);
    }

    function bluetoothActionText(device) {
        if (device.connected)
            return I18n.tr("Disconnect");
        return I18n.tr("Connect");
    }

    function networkStatusIcon() {
        return NetworkService.wifiMaterialSymbol;
    }

    function networkStatusText() {
        if (!NetworkService.available)
            return I18n.tr("Network unavailable");
        if (NetworkService.wifiConnecting)
            return NetworkService.connectTargetSsid || I18n.tr("Connecting");
        if (NetworkService.connected)
            return NetworkService.activeConnection;
        return I18n.tr("Not connected");
    }

    function networkStatusDetail() {
        if (NetworkService.wifiConnecting)
            return NetworkService.connectTargetSsid ? I18n.tr("Connecting") : "";
        if (!NetworkService.connected)
            return "";
        if (NetworkService.activeNetwork && NetworkService.activeNetwork.type === "wired")
            return I18n.tr("Connected, wired");
        return NetworkService.activeWifi && NetworkService.activeWifi.isSecure ? I18n.tr("Connected, secure") : I18n.tr("Connected, open");
    }

    // Connected group row for one paired device — the atom suite has no
    // device-row shape (trailing action button + overflow menu).
    component DeviceRow: ConnectedRect {
        id: deviceRow

        required property var modelData

        Layout.fillWidth: true
        implicitHeight: Math.max(M3Tokens.dp(64), deviceContent.implicitHeight + M3Tokens.padding.medium * 2)

        RowLayout {
            id: deviceContent

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.medium

            MaterialSymbol {
                iconSize: M3Tokens.size.iconM
                fill: 1
                text: root.bluetoothIcon(deviceRow.modelData)
                color: M3Tokens.color.m3primary
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.dp(2)

                StyledText {
                    Layout.fillWidth: true
                    text: deviceRow.modelData.name || I18n.tr("Unnamed device")
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.bluetoothState(deviceRow.modelData)
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    elide: Text.ElideRight
                }
            }

            M3Button {
                size: "xs"
                variant: deviceRow.modelData.connected ? "tonal" : "filled"
                text: root.bluetoothActionText(deviceRow.modelData)
                enabled: BluetoothService.enabled && !BluetoothService.busy
                onClicked: root.bluetoothAction(deviceRow.modelData)
            }

            Item {
                Layout.preferredWidth: moreButton.implicitWidth
                Layout.preferredHeight: moreButton.implicitHeight

                M3IconButton {
                    id: moreButton

                    anchors.fill: parent
                    size: "xs"
                    variant: "standard"
                    enabled: !BluetoothService.busy
                    icon: "more_horiz"
                    accessibleName: I18n.tr("More options for %1").arg(deviceRow.modelData.name || I18n.tr("Unnamed device"))
                    onClicked: forgetMenu.open()
                }

                StyledMenu {
                    id: forgetMenu

                    parent: moreButton
                    x: moreButton.width - width
                    y: moreButton.height

                    StyledMenuItem {
                        iconName: "delete"
                        destructive: true
                        text: I18n.tr("Forget device")
                        onTriggered: BluetoothService.forgetDevice(deviceRow.modelData)
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        SystemIdentityService.setUptimeConsumer("account-page", root.presentationActive);
        const wp = ActionGateway.wallpaperHost;
        if (wp && (wp.wallpapers || []).length === 0 && !wp.scanning && wp.scan)
            wp.scan();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        anchors.top: parent ? parent.top : undefined
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Hero — profile banner, avatar, identity and network status.
        AccountProfileHeader {
            id: accountHeader

            Layout.fillWidth: true
            wallpaperIsImage: WallpaperSource.isImage(wallpaperPath)
            wallpaperComponent: Component {
                Item {
                    id: pwRoot
                    property string sourcePath: accountHeader.wallpaperPath
                    property string previewPath: accountHeader.previewWallpaperPath
                    readonly property bool ready: !WallpaperSource.isImage(sourcePath) || pwImage.status === Image.Ready || pwImage.status === Image.Null

                    Image {
                        id: pwImage
                        anchors.fill: parent
                        source: WallpaperSource.isImage(pwRoot.sourcePath) ? Paths.fileUrl(pwRoot.sourcePath) : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: source !== ""
                    }
                }
            }
            wallpaperPath: bannerEditor.source || PersonalizationConfig.wallpaperPath || (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "")
            previewWallpaperPath: bannerEditor.previewSource
            colorWallpaper: WallpaperSource.isSolid(wallpaperPath)
            avatarUrl: AvatarService.avatarUrl
            fallbackAvatarUrl: Paths.fileUrl(Paths.defaultAvatar)
            accountIdentity: SystemIdentityService.accountIdentity
            distroId: SystemIdentityService.distroId
            distroName: SystemIdentityService.distroName
            uptimeText: SystemIdentityService.uptimeText
            showNetworkStatus: true
            networkIconName: root.networkStatusIcon()
            networkStatusText: root.networkStatusText()
            networkStatusDetail: root.networkStatusDetail()
            onBannerFileActivated: bannerEditor.chooseFile()
            onBannerColorActivated: bannerEditor.chooseColor()
            onBannerCleared: bannerEditor.clear()
            onAvatarActivated: avatarPicker.openAt("")
            onNetworkActivated: root.navigateRequested("network")
        }

        // Language
        PreferenceHeader {
            text: I18n.tr("Language")
        }

        PreferenceSelect {
            id: languageSelect

            first: true
            last: true
            label: I18n.tr("Display language")
            model: root.languageOptions
            currentValue: UiPreferences.language
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setLanguage(value)

            SettingsSearchAnchor {
                target: languageSelect
                anchorId: "account.section.language"
            }
        }

        // Bluetooth
        PreferenceHeader {
            text: I18n.tr("Bluetooth")
        }

        PreferenceToggle {
            id: bluetoothToggle

            first: true
            text: BluetoothService.enabled ? I18n.tr("Bluetooth") : I18n.tr("Turn on Bluetooth to connect devices")
            checked: BluetoothService.enabled
            enabled: BluetoothService.available && !BluetoothService.busy
            onToggled: BluetoothService.setBluetoothEnabled(checked)

            SettingsSearchAnchor {
                target: bluetoothToggle
                anchorId: "account.section.bluetooth-devices"
            }
        }

        Repeater {
            model: root.pairedBluetoothDevices

            delegate: DeviceRow {}
        }

        ConnectedRect {
            Layout.fillWidth: true
            visible: BluetoothService.enabled && root.pairedBluetoothDevices.length === 0
            implicitHeight: noDevicesLabel.implicitHeight + M3Tokens.padding.medium * 2

            StyledText {
                id: noDevicesLabel

                anchors.centerIn: parent
                width: parent.width - M3Tokens.padding.largeIncreased * 2
                text: I18n.tr("No paired devices")
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                horizontalAlignment: Text.AlignHCenter
            }
        }

        PreferenceAction {
            last: true
            text: I18n.tr("More Bluetooth settings")
            onClicked: root.navigateRequested("connected-devices")
        }

        // Keyboard shortcuts
        PreferenceHeader {
            text: I18n.tr("Keyboard shortcuts")
        }

        PreferenceAction {
            id: shortcutsRow

            first: true
            last: true
            text: I18n.tr("Shortcut map")
            trailingIcon: "open_in_new"
            onClicked: ShortcutMapService.open(root.parentModal ? root.parentModal.screen : null)

            SettingsSearchAnchor {
                target: shortcutsRow
                anchorId: "account.section.keyboard-shortcuts"
            }
        }

        // Hot corners
        PreferenceHeader {
            id: hotCornersHeader
            text: I18n.tr("Hot corners")

            SettingsSearchAnchor {
                target: hotCornersHeader
                anchorId: "account.section.hot-corners"
            }
        }

        Repeater {
            model: root.hotCornerIds

            delegate: PreferenceSelect {
                required property string modelData

                first: modelData === "top-left"
                last: modelData === "bottom-right"
                label: root.hotCornerLabels[modelData]
                model: root.hotCornerActionOptions
                currentValue: PersonalizationConfig.hotCornerActions[modelData] ?? "disabled"
                inputRegionService: PopupInputRegionService
                modified: (PersonalizationConfig.hotCornerActions[modelData] ?? "disabled") !== (modelData === "top-left" ? "overview" : "disabled")
                onSelected: value => PersonalizationConfig.setHotCornerAction(modelData, String(value))
                onResetRequested: PersonalizationConfig.setHotCornerAction(modelData, modelData === "top-left" ? "overview" : "disabled")
            }
        }

        // Personalization
        PreferenceHeader {
            text: I18n.tr("Personalization")
        }

        ConnectedRect {
            id: wallpaperGridRow

            first: true
            Layout.fillWidth: true
            implicitHeight: wallpaperGrid.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: wallpaperGridRow
                anchorId: "account.section.personalization"
            }

            GridLayout {
                id: wallpaperGrid

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                columns: root.wallpaperColumns
                columnSpacing: M3Tokens.spacing.small
                rowSpacing: M3Tokens.spacing.small

                Repeater {
                    model: root.wallpaperChoices

                    delegate: M3Surface {
                        id: wallpaperChoice

                        required property string modelData
                        readonly property bool isCurrent: (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "") === wallpaperChoice.modelData

                        Layout.preferredWidth: root.wallpaperPreviewWidth
                        Layout.preferredHeight: root.wallpaperPreviewHeight
                        radius: wpMouse.pressed ? M3Tokens.shape.small : M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.small)
                        surfaceColor: WallpaperSource.isSolid(wallpaperChoice.modelData) ? wallpaperChoice.modelData : M3Tokens.color.m3surfaceContainerHigh
                        Accessible.name: I18n.tr("Use wallpaper %1").arg(modelData.split("/").pop())

                        Image {
                            id: wallpaperImage

                            anchors.fill: parent
                            source: WallpaperSource.isImage(wallpaperChoice.modelData) ? Paths.fileUrl(wallpaperChoice.modelData) : ""
                            sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: false
                            mipmap: false
                            visible: source !== ""
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: wallpaperMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1
                            }
                        }

                        Rectangle {
                            id: wallpaperMask

                            anchors.fill: parent
                            radius: wallpaperChoice.radius
                            color: M3Tokens.color.m3scrim
                            visible: false
                            layer.enabled: true
                        }

                        M3StateLayer {
                            id: wpState
                            anchors.fill: parent
                            color: M3Tokens.color.m3onSurface
                            hovered: wpMouse.containsMouse
                            pressed: wpMouse.pressed
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: wallpaperChoice.radius
                            color: "transparent"
                            border.width: M3Tokens.dp(2)
                            border.color: M3Tokens.color.m3primary
                            visible: wallpaperChoice.isCurrent
                        }

                        MouseArea {
                            id: wpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => wpState.startRipple(mouse.x, mouse.y)
                            onReleased: wpState.finishRipple()
                            onCanceled: wpState.finishRipple()
                            onClicked: {
                                const wp = ActionGateway.wallpaperHost;
                                if (wp)
                                    wp.setWallpaper(wallpaperChoice.modelData);
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.columnSpan: root.wallpaperColumns
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.wallpaperPreviewHeight
                    visible: root.wallpaperChoices.length === 0
                    radius: M3Tokens.shape.medium
                    color: M3Tokens.color.m3surfaceContainerHighest

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: (ActionGateway.wallpaperHost && ActionGateway.wallpaperHost.scanning) ? "progress_activity" : "wallpaper"
                        iconSize: M3Tokens.size.iconM
                        color: M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }
        }

        PreferenceSelect {
            label: I18n.tr("Color mode")
            model: root.colorModeOptions
            currentValue: PersonalizationConfig.themeMode
            inputRegionService: PopupInputRegionService
            onSelected: value => ThemeService.setThemeMode(value)
        }

        PreferenceAction {
            icon: "wallpaper"
            text: I18n.tr("Wallpaper")
            onClicked: root.navigateRequested("wallpaper")
        }

        PreferenceAction {
            last: true
            icon: "palette"
            text: I18n.tr("Theme")
            onClicked: root.navigateRequested("theme")
        }

        // Non-visual children live inside the content column (NexusPageBase
        // takes a single Item; a page-level child on the root is a type
        // error that kills the whole page — 2026-10-25 lesson).
        ProfileBannerEditor {
            id: bannerEditor

            parentModal: root.parentModal
        }

        Item {
            id: avatarPicker

            property bool requested: false
            property string pendingPath: ""

            function openAt(path) {
                pendingPath = String(path || "");
                requested = true;
                if (avatarPickerLoader.item) {
                    const target = pendingPath;
                    pendingPath = "";
                    avatarPickerLoader.item.openAt(target);
                }
            }

            function dismiss() {
                pendingPath = "";
                if (avatarPickerLoader.item)
                    avatarPickerLoader.item.dismiss();
                requested = false;
            }

            LazyLoader {
                id: avatarPickerLoader

                active: avatarPicker.requested
                onItemChanged: {
                    if (item && avatarPicker.requested) {
                        const target = avatarPicker.pendingPath;
                        avatarPicker.pendingPath = "";
                        item.openAt(target);
                    }
                }

                FilePickerWindow {
                    parentModal: root.parentModal
                    requiresParentWindow: true
                    dialogTitle: I18n.tr("Choose avatar")
                    onAccepted: (path, isDirectory) => {
                        if (!isDirectory)
                            AvatarService.setAvatar(path);
                        Qt.callLater(() => {
                            avatarPicker.requested = false;
                        });
                    }
                    onRejected: Qt.callLater(() => {
                        avatarPicker.requested = false;
                    })
                    onVisibleChanged: {
                        if (!visible)
                            Qt.callLater(() => {
                                avatarPicker.requested = false;
                            });
                    }
                }
            }
        }
    }
}
