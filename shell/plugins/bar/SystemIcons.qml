// Fork & Trim: iNiR modules/ii/barM3/SystemIcons.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// D2 SystemIcons QS expansion (ROADMAP D-2):
//   - UtilButton 26↔54px hover expansion skeleton (200ms) with 150ms intent
//     delay to prevent jitter from rapid mouse sweeps;
//   - expanded area presents one line of status data (volume %, SSID, Bluetooth
//     device count, peripheral battery %, etc.);
//   - Audio/Network/Bluetooth/Notifications stay the owning Nyxuri services
//     (VolumeService/NetworkService/BluetoothService/NotificationService);
//     the mic route is VolumeService.toggleSourceMute();
//   - peripheral low/critical batteries come from PeripheralBattery (the end4
//     service, forked in services/), with the end4 UPowerDeviceType glyph map;
//   - the 22px Nyxuri `larger` token is replaced by the 17px bar baseline
//     (`Appearance.sizes.barUtilIconSize`), matching the util buttons;
//   - contentColor/contentColorOverridden stay for BarGroup's per-widget style
//     override.

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.commons
import qs.commons.i18n
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "BarStyle.js" as BarStyle

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)

    readonly property bool showVolume: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showVolume")
    readonly property bool showMic: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showMic")
    readonly property bool showKeyboard: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showKeyboard")
    readonly property bool showWifi: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showWifi")
    readonly property bool showBluetooth: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showBluetooth")
    readonly property bool showPeripheralBattery: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showPeripheralBattery")
    readonly property bool showNotifications: BarWidgetDefaults.option("systemIcons", root.widgetEntry, "showNotifications")
    readonly property color resolvedIconColor: root.iconColorOverridden ? root.iconColor : (root.contentColorOverridden ? root.contentColor : (root.isMaterial ? M3Palette.pillInk("systemIcons") : Appearance.colors.colOnLayer1))

    // Probe surface (scripts/dev/probe-bar.sh): the probe walks this container
    // to read every slot's fixed geometry and visibility without duplicating
    // the layout.
    readonly property Item slotContainer: flow

    implicitWidth: root.vertical ? 32 : flow.implicitWidth + (root.isMaterial ? 12 : 4)
    implicitHeight: root.vertical ? flow.implicitHeight + 4 : 32

    function wifiIcon(): string {
        if (!NetworkService.available)
            return "signal_wifi_off";
        if (NetworkService.wiredConnected)
            return "settings_ethernet";
        if (!NetworkService.wifiConnected)
            return "signal_wifi_0_bar";
        const strength = NetworkService.signalStrength;
        if (strength >= 75)
            return "signal_wifi_4_bar";
        if (strength >= 50)
            return "signal_wifi_3_bar";
        if (strength >= 25)
            return "signal_wifi_2_bar";
        return "signal_wifi_1_bar";
    }

    function peripheralIcon(type): string {
        switch (type) {
        case UPowerDeviceType.Mouse:
            return "mouse";
        case UPowerDeviceType.Keyboard:
            return "keyboard";
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones:
            return "headphones";
        case UPowerDeviceType.GamingInput:
            return "sports_esports";
        case UPowerDeviceType.Phone:
            return "smartphone";
        default:
            return "battery_alert";
        }
    }

    // Independent click language: open the owning quick-settings view on this
    // bar's screen; a second click on the same view closes the panel again.
    function openQuickSettings(view) {
        if (WidgetState.quickSettingsOpen && WidgetState.quickSettingsView === view) {
            ActionGateway.requestSidebarToggle("quicksettings");
            return;
        }
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", view, screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }

    function openNotifications() {
        if (WidgetState.dashboardSidebarOpen && WidgetState.dashboardSidebarView === "info") {
            ActionGateway.requestSidebarToggle("dashboard");
            return;
        }
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }

    Flow {
        id: flow

        anchors.centerIn: parent
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: root.isMaterial ? 2 : 4

        SystemIconSlot {
            id: volumeSlot

            slotKey: "volume"

            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showVolume
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            iconText: VolumeService.sinkMuted ? "volume_off" : "volume_up"
            dataText: VolumeService.sinkMuted ? I18n.tr("Muted") : `${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
            toolTipText: VolumeService.sinkMuted ? I18n.tr("Muted") : `${I18n.tr("Volume")} ${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
            onClicked: event => {
                if (event.button === Qt.MiddleButton)
                    VolumeService.toggleSinkMute();
                else
                    root.openQuickSettings("audio");
            }
            onWheeled: delta => {
                if (delta > 0)
                    VolumeService.setSinkVolume(VolumeService.sinkVolume + 0.05);
                else if (delta < 0)
                    VolumeService.setSinkVolume(VolumeService.sinkVolume - 0.05);
            }
        }

        SystemIconSlot {
            slotKey: "mic"
            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showMic && VolumeService.sourceMuted
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            iconText: "mic_off"
            dataText: I18n.tr("Muted")
            toolTipText: I18n.tr("Microphone is muted")
            onClicked: VolumeService.toggleSourceMute()
        }

        SystemIconSlot {
            slotKey: "keyboard"
            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showKeyboard && KeyboardIndicators.hasPanelIndicators
            clickable: false
            expandable: false
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            toolTipText: KeyboardIndicators.currentLayoutName.length > 0 ? KeyboardIndicators.currentLayoutName : I18n.tr("Keyboard indicators")

            HyprlandXkbIndicator {
                widgetBar: root.widgetBar
                vertical: root.vertical
                color: root.resolvedIconColor
            }
        }

        SystemIconSlot {
            slotKey: "wifi"
            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showWifi
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            iconText: root.wifiIcon()
            dataText: !NetworkService.available ? I18n.tr("Off") : (NetworkService.wiredConnected ? I18n.tr("Eth") : (NetworkService.wifiConnected ? (NetworkService.activeSsid || I18n.tr("Wi-Fi")) : I18n.tr("Off")))
            toolTipText: NetworkService.connected ? (NetworkService.activeSsid || I18n.tr("Wi-Fi")) : I18n.tr("Wi-Fi")
            onClicked: root.openQuickSettings("network")
        }

        SystemIconSlot {
            slotKey: "bluetooth"
            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showBluetooth && BluetoothService.available
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            iconText: BluetoothService.connected ? "bluetooth_connected" : BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled"
            dataText: !BluetoothService.enabled ? I18n.tr("Off") : (!BluetoothService.connected ? "0" : `${BluetoothService.connectedDevices.length}`)
            toolTipText: BluetoothService.connected ? (BluetoothService.connectedName || I18n.tr("Bluetooth")) : I18n.tr("Bluetooth")
            onClicked: root.openQuickSettings("bluetooth")
        }

        Repeater {
            model: root.showPeripheralBattery ? PeripheralBattery.lowDevices : []

            delegate: SystemIconSlot {
                required property var modelData

                readonly property bool critical: PeripheralBattery.isCritical(modelData)

                slotKey: "peripheral"
                isMaterial: root.isMaterial
                widgetBar: root.widgetBar
                vertical: root.vertical
                clickable: false
                isActive: true
                iconText: root.peripheralIcon(modelData.type)
                dataText: `${Math.round(modelData.percentage * 100)}%`
                contentColor: critical ? Appearance.colors.colError : root.resolvedIconColor
                contentColorOverridden: true
                toolTipText: `${modelData.model || I18n.tr("Device")} • ${Math.round(modelData.percentage * 100)}%`
            }
        }

        SystemIconSlot {
            id: notificationSlot

            slotKey: "notifications"

            isMaterial: root.isMaterial
            widgetBar: root.widgetBar
            vertical: root.vertical
            visible: root.showNotifications && (NotificationService.silent || NotificationService.unread > 0)
            contentColor: root.resolvedIconColor
            contentColorOverridden: true
            dataText: NotificationService.silent ? I18n.tr("DND") : `${NotificationService.unread}`
            toolTipText: I18n.tr("Notifications")
            onClicked: event => {
                if (event.button === Qt.MiddleButton)
                    UiPreferences.toggleDnd();
                else
                    root.openNotifications();
            }

            Item {
                width: 26
                height: 26

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: NotificationService.silent ? "notifications_paused" : "notifications"
                    iconSize: Appearance.sizes.barUtilIconSize * BarScale.iconFor(root.widgetBar)
                    color: notificationSlot.hovered && root.isMaterial ? M3Palette.primaryForeground : root.resolvedIconColor
                }

                Rectangle {
                    readonly property bool showCount: Config.options.bar.m3.indicators.notifications.showUnreadCount

                    visible: !NotificationService.silent && NotificationService.unread > 0
                    anchors {
                        right: parent.right
                        top: parent.top
                        rightMargin: 0
                        topMargin: 1
                    }
                    radius: Appearance.rounding.full
                    color: root.isMaterial ? M3Palette.primaryForeground : Appearance.colors.colOnLayer0
                    implicitHeight: showCount ? Math.max(countLabel.implicitWidth, countLabel.implicitHeight) : 8
                    implicitWidth: implicitHeight

                    StyledText {
                        id: countLabel

                        visible: parent.showCount
                        anchors.centerIn: parent
                        font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(root.widgetBar)
                        color: root.isMaterial ? M3Palette.primary : Appearance.colors.colLayer0
                        text: NotificationService.unread
                    }
                }
            }
        }
    }
}
