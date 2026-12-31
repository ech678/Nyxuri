.pragma library

var FILES = {
    island: "island/DynamicIsland.qml",
    clock: "widgets/system/ClockWidget.qml",
    tray: "widgets/tray/SysTray.qml",
    weather: "widgets/WeatherBar.qml",
    visualizer: "widgets/media/VisualizerWidget.qml",
    battery: "widgets/system/BatteryIndicator.qml",
    launcherButton: "widgets/controls/LauncherButton.qml",
    powerButton: "widgets/controls/PowerButton.qml",
    workspaces: "widgets/compositor/Workspaces.qml",
    activeWindow: "widgets/compositor/ActiveWindow.qml",
    media: "widgets/media/Media.qml",
    separator: "widgets/controls/Separator.qml",
    spacer: "widgets/controls/Spacer.qml",
    customButton: "widgets/controls/CustomButton.qml",
    taskbar: "widgets/compositor/Taskbar.qml",
    lockKeys: "widgets/system/LockKeys.qml",
    volume: "widgets/controls/VolumeWidget.qml",
    brightness: "widgets/controls/BrightnessWidget.qml",
    microphone: "widgets/controls/MicrophoneWidget.qml",
    network: "widgets/controls/NetworkWidget.qml",
    bluetooth: "widgets/controls/BluetoothWidget.qml",
    keyboardLayout: "widgets/system/KeyboardLayoutWidget.qml",
    notificationHistory: "widgets/controls/NotificationHistoryWidget.qml",
    darkMode: "widgets/controls/DarkModeWidget.qml",
    keepAwake: "widgets/controls/KeepAwakeWidget.qml",
    nightLight: "widgets/controls/NightLightWidget.qml",
    powerProfile: "widgets/controls/PowerProfileWidget.qml",
    settingsButton: "widgets/controls/SettingsButtonWidget.qml",
    cpuUsage: "widgets/system/CpuUsageWidget.qml",
    memoryUsage: "widgets/system/MemoryUsageWidget.qml",
    cpuTemp: "widgets/system/CpuTempWidget.qml",
    diskUsage: "widgets/system/DiskUsageWidget.qml",
    swapUsage: "widgets/system/SwapUsageWidget.qml",
    screenSnip: "widgets/controls/ScreenSnipWidget.qml",
    colorPicker: "widgets/controls/ColorPickerWidget.qml",
    networkSpeed: "widgets/system/NetworkSpeed.qml",
    leftSidebarButton: "widgets/controls/SidebarButton.qml",
    rightSidebarButton: "widgets/controls/SidebarButton.qml",
    updatesCount: "widgets/system/UpdatesCount.qml",
    dockToPanel: "widgets/compositor/DocktoPanel.qml"
};

function fileFor(id) {
    return FILES[String(id || "")] || "";
}
