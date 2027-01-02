pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import qs.commons.i18n
import qs.services
import qs.services.media
import qs.services.net
import qs.services.system
import qs.services.theme
import "BarGestureActions.js" as GestureActions
import "BarWidgetDefaults.js" as BarWidgetDefaults

// Unified gesture & action dispatcher aligned with Noctalia v5 (9 gestures,
// 4-layer inheritance, pure argv exec arrays — never sh -c).
QtObject {
    id: root

    readonly property var gestures: GestureActions.GESTURES
    readonly property var actionIds: GestureActions.ACTION_IDS
    readonly property var actionCategories: GestureActions.ACTION_CATEGORIES
    readonly property var builtinDefaults: GestureActions.BUILTIN_GLOBAL_DEFAULTS
    readonly property var deadZoneDefaults: GestureActions.DEAD_ZONE_DEFAULTS

    function label(id) {
        if (GestureActions.isExecSpec(id))
            return id.exec.join(" ");
        switch (String(id || "")) {
        case "none":
            return I18n.tr("Disabled");
        case "widget-settings":
            return I18n.tr("Widget settings");
        case "dashboard":
            return I18n.tr("Dashboard");
        case "quicksettings":
            return I18n.tr("Quick settings");
        case "launcher":
            return I18n.tr("Launcher");
        case "settings":
            return I18n.tr("Settings");
        case "overview":
            return I18n.tr("Overview");
        case "power-menu":
            return I18n.tr("Power menu");
        case "lock":
            return I18n.tr("Lock");
        case "clipboard":
            return I18n.tr("Clipboard");
        case "volume-up":
            return I18n.tr("Volume up");
        case "volume-down":
            return I18n.tr("Volume down");
        case "volume-mute":
            return I18n.tr("Toggle mute");
        case "mic-volume-up":
            return I18n.tr("Mic volume up");
        case "mic-volume-down":
            return I18n.tr("Mic volume down");
        case "mic-mute":
            return I18n.tr("Toggle mic mute");
        case "brightness-up":
            return I18n.tr("Brightness up");
        case "brightness-down":
            return I18n.tr("Brightness down");
        case "media-toggle":
            return I18n.tr("Play / pause");
        case "media-next":
            return I18n.tr("Next track");
        case "media-prev":
            return I18n.tr("Previous track");
        case "workspace-prev":
            return I18n.tr("Previous workspace");
        case "workspace-next":
            return I18n.tr("Next workspace");
        case "workspace-content-prev":
            return I18n.tr("Scroll overview left");
        case "workspace-content-next":
            return I18n.tr("Scroll overview right");
        case "dnd-toggle":
            return I18n.tr("Toggle Do Not Disturb");
        case "bluetooth-toggle":
            return I18n.tr("Toggle Bluetooth");
        case "network-toggle":
            return I18n.tr("Toggle Wi-Fi");
        case "caffeine-toggle":
            return I18n.tr("Toggle keep awake");
        case "nightlight-toggle":
            return I18n.tr("Toggle night light");
        case "theme-mode-toggle":
            return I18n.tr("Toggle dark / light mode");
        case "power-profile-next":
            return I18n.tr("Next power profile");
        case "power-profile-prev":
            return I18n.tr("Previous power profile");
        case "keyboard-layout-cycle":
            return I18n.tr("Switch keyboard layout");
        case "screenshot-region":
            return I18n.tr("Region screenshot");
        case "color-pick":
            return I18n.tr("Color picker");
        default:
            return String(id || "");
        }
    }

    function gestureLabel(gesture) {
        switch (String(gesture || "")) {
        case "left":
            return I18n.tr("Left click");
        case "right":
            return I18n.tr("Right click");
        case "middle":
            return I18n.tr("Middle click");
        case "back":
            return I18n.tr("Back button");
        case "forward":
            return I18n.tr("Forward button");
        case "scroll_up":
            return I18n.tr("Scroll up");
        case "scroll_down":
            return I18n.tr("Scroll down");
        case "scroll_left":
            return I18n.tr("Scroll left");
        case "scroll_right":
            return I18n.tr("Scroll right");
        default:
            return String(gesture || "");
        }
    }

    function gestureForButton(button) {
        if (button === Qt.LeftButton)
            return "left";
        if (button === Qt.RightButton)
            return "right";
        if (button === Qt.MiddleButton)
            return "middle";
        if (button === Qt.BackButton)
            return "back";
        if (button === Qt.ForwardButton)
            return "forward";
        return "";
    }

    function option(widgetId, entry, key) {
        if (BarWidgetRegistry.isPluginWidget(widgetId))
            return BarWidgetRegistry.option(widgetId, entry, key);
        return BarWidgetDefaults.option(widgetId, entry, key);
    }

    function inheritedActionFor(widgetId, gesture, barActions) {
        return GestureActions.inheritedActionFor(widgetId, gesture, barActions);
    }

    function resolveBindings(widgetId, barActions, widgetActions, reservedGestures) {
        return GestureActions.resolveBindings(widgetId, barActions, widgetActions, reservedGestures);
    }

    function resolveDeadZoneBindings(deadZoneActions) {
        return GestureActions.resolveDeadZoneBindings(deadZoneActions);
    }

    function scrollRepeatsEveryStep(mode, spec) {
        return GestureActions.scrollRepeatsEveryStep(mode, spec);
    }

    function normalizeActionSpec(raw) {
        return GestureActions.normalizeActionSpec(raw);
    }

    function dispatch(actionSpec, owner, ctx) {
        const spec = GestureActions.normalizeActionSpec(actionSpec);
        if (spec === null)
            return false;
        if (spec === "none")
            return true;
        if (GestureActions.isExecSpec(spec))
            return ActionGateway.execute(spec.exec, owner || "bar-widget");
        const screen = ctx && ctx.screen ? ctx.screen : null;
        switch (spec) {
        case "widget-settings":
            if (ctx && typeof ctx.openWidgetSettings === "function") {
                ctx.openWidgetSettings();
                return true;
            }
            return false;
        case "dashboard": {
            const sn = screen ? String(screen.name || "") : "";
            return sn ? ActionGateway.requestSidebarToggleOnScreen("dashboard", sn) : ActionGateway.requestSidebarToggle("dashboard");
        }
        case "quicksettings": {
            const sn = screen ? String(screen.name || "") : "";
            return sn ? ActionGateway.requestSidebarToggleOnScreen("quicksettings", sn) : ActionGateway.requestSidebarToggle("quicksettings");
        }
        case "launcher":
            ActionGateway.executeIntent({ "target": "launcher" });
            return true;
        case "settings":
            ActionGateway.executeIntent({ "target": "settings" });
            return true;
        case "overview":
            WidgetState.closeAllPopups();
            CompositorDriver.toggleOverview();
            return true;
        case "power-menu":
            return ActionGateway.requestSessionToggle(screen);
        case "lock":
            ActionGateway.executeIntent({ "target": "lock" });
            return true;
        case "clipboard":
            ActionGateway.executeIntent({ "target": "clipboard" });
            return true;
        case "volume-up":
            VolumeService.setSinkVolume(VolumeService.sinkVolume + 0.05);
            return true;
        case "volume-down":
            VolumeService.setSinkVolume(VolumeService.sinkVolume - 0.05);
            return true;
        case "volume-mute":
            VolumeService.toggleSinkMute();
            return true;
        case "mic-volume-up":
            VolumeService.setSourceVolume(VolumeService.sourceVolume + 0.05);
            return true;
        case "mic-volume-down":
            VolumeService.setSourceVolume(VolumeService.sourceVolume - 0.05);
            return true;
        case "mic-mute":
            VolumeService.toggleSourceMute();
            return true;
        case "brightness-up": {
            const mon = BrightnessService.getMonitorForScreen(screen);
            const cur = mon ? mon.brightness : BrightnessService.brightnessValue;
            BrightnessService.setBrightnessForScreen(screen, cur + 0.05, false);
            return true;
        }
        case "brightness-down": {
            const mon = BrightnessService.getMonitorForScreen(screen);
            const cur = mon ? mon.brightness : BrightnessService.brightnessValue;
            BrightnessService.setBrightnessForScreen(screen, cur - 0.05, false);
            return true;
        }
        case "media-toggle":
            if (!MediaService.barActive)
                return false;
            MprisController.playPauseForPlayer(MediaService.barActive);
            return true;
        case "media-next":
            if (!MediaService.barActive)
                return false;
            MprisController.nextForPlayer(MediaService.barActive);
            return true;
        case "media-prev":
            if (!MediaService.barActive)
                return false;
            MprisController.previousForPlayer(MediaService.barActive);
            return true;
        case "workspace-prev":
            CompositorDriver.focusWorkspaceUp();
            return true;
        case "workspace-next":
            CompositorDriver.focusWorkspaceDown();
            return true;
        case "workspace-content-prev":
            CompositorDriver.scrollWorkspaceContent(-1);
            return true;
        case "workspace-content-next":
            CompositorDriver.scrollWorkspaceContent(1);
            return true;
        case "dnd-toggle":
            UiPreferences.toggleDnd();
            return true;
        case "bluetooth-toggle":
            BluetoothService.toggle();
            return true;
        case "network-toggle":
            NetworkService.toggleWifi();
            return true;
        case "caffeine-toggle":
            IdleInhibitorService.toggle();
            return true;
        case "nightlight-toggle":
            DisplayColor.setPreference("nightEnabled", !DisplayColor.preferences.nightEnabled);
            return true;
        case "theme-mode-toggle":
            ThemeService.toggleThemeMode();
            return true;
        case "power-profile-next": {
            const list = PowerProfiles.hasPerformanceProfile
                ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
                : [PowerProfile.PowerSaver, PowerProfile.Balanced];
            const idx = list.indexOf(PowerProfiles.profile);
            PowerProfiles.profile = list[((idx < 0 ? 0 : idx) + 1) % list.length];
            return true;
        }
        case "power-profile-prev": {
            const list = PowerProfiles.hasPerformanceProfile
                ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
                : [PowerProfile.PowerSaver, PowerProfile.Balanced];
            const idx = list.indexOf(PowerProfiles.profile);
            PowerProfiles.profile = list[((idx < 0 ? 0 : idx) - 1 + list.length) % list.length];
            return true;
        }
        case "keyboard-layout-cycle":
            CompositorDriver.switchKeyboardLayout();
            return true;
        case "screenshot-region":
            GlobalActions.runById("screenshot", "");
            return true;
        case "color-pick":
            GlobalActions.runById("color-picker", "");
            return true;
        default:
            return false;
        }
    }
}
