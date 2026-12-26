.pragma library

var FILES = {
    island: "island/DynamicIsland.qml",
    clock: "widgets/ClockWidget.qml",
    tray: "widgets/SysTray.qml",
    weather: "widgets/WeatherBar.qml",
    visualizer: "widgets/Visualizer.qml",
    battery: "widgets/BatteryIndicator.qml",
    launcherButton: "widgets/LauncherButton.qml",
    powerButton: "widgets/PowerButton.qml",
    workspaces: "widgets/Workspaces.qml",
    activeWindow: "widgets/ActiveWindow.qml",
    media: "widgets/Media.qml",
    separator: "widgets/Separator.qml",
    spacer: "widgets/Spacer.qml",
    customButton: "widgets/CustomButton.qml",
    taskbar: "widgets/Taskbar.qml",
    lockKeys: "widgets/LockKeys.qml",
    volume: "widgets/VolumeWidget.qml",
    brightness: "widgets/BrightnessWidget.qml",
    microphone: "widgets/MicrophoneWidget.qml",
    network: "widgets/NetworkWidget.qml",
    bluetooth: "widgets/BluetoothWidget.qml",
    keyboardLayout: "widgets/KeyboardLayoutWidget.qml",
    notificationHistory: "widgets/NotificationHistoryWidget.qml",
    darkMode: "widgets/DarkModeWidget.qml",
    keepAwake: "widgets/KeepAwakeWidget.qml",
    nightLight: "widgets/NightLightWidget.qml",
    powerProfile: "widgets/PowerProfileWidget.qml",
    settingsButton: "widgets/SettingsButtonWidget.qml",
    cpuUsage: "widgets/CpuUsageWidget.qml",
    memoryUsage: "widgets/MemoryUsageWidget.qml",
    cpuTemp: "widgets/CpuTempWidget.qml",
    diskUsage: "widgets/DiskUsageWidget.qml",
    swapUsage: "widgets/SwapUsageWidget.qml",
    screenSnip: "widgets/ScreenSnipWidget.qml",
    colorPicker: "widgets/ColorPickerWidget.qml",
    networkSpeed: "widgets/NetworkSpeed.qml",
    leftSidebarButton: "widgets/SidebarButton.qml",
    rightSidebarButton: "widgets/SidebarButton.qml",
    updatesCount: "widgets/UpdatesCount.qml",
    dockToPanel: "widgets/DocktoPanel.qml"
};

function fileFor(id) {
    return FILES[String(id || "")] || "";
}
