"""Path resolution for bar plugin files after the package split."""

from __future__ import annotations

import os
from pathlib import Path

from tests.utils import REPO_ROOT

BAR_DIR = REPO_ROOT / "shell" / "plugins" / "bar"

_COMMON = (
    "BarStyle.js", "BarColorHelper.js", "BarModel.js", "BarLayoutEngine.js",
    "BarOverflow.js", "BarCapsulePaintPolicy.js", "SegmentRoles.js", "OverflowLayout.js",
    "CenterLayout.js", "BarWidgetFiles.js",
    "AxisContext.qml", "BarHoverPill.qml", "RoundCorner.qml", "StyledPopup.qml",
    "StyledPopupValueRow.qml", "StyledRectangle.qml", "Box.qml", "Circle.qml",
    "Pill.qml", "Colorizer.qml", "FadeLoader.qml", "MaskMultiEffect.qml",
    "ButtonMouseArea.qml", "GroupedList.qml", "ClippedProgressBar.qml",
    "ClippedOutlineCircularProgress.qml", "StyledProgressBar.qml", "ResourceCard.qml",
    "BarScale.qml", "BarWidgetActions.qml",
)
_HOST = (
    "BarIpc.qml", "BarContent.qml", "BarCapsule.qml", "BarFrameOverlay.qml", "LaneOverflowHost.qml",
    "ScrollHint.qml", "BluetoothPairingPrompt.qml",
)
_WIDGETS = (
    "ActiveWindow.qml", "AnimatedTabIndexPair.qml", "AtomicBarPillWidget.qml",
    "BarMediaPopup.qml", "BatteryIndicator.qml", "BatteryPopup.qml", "BluetoothWidget.qml",
    "BrightnessWidget.qml", "CavaProcess.qml", "ClockWidget.qml", "ClockWidgetPopup.qml",
    "ColorPickerWidget.qml", "CpuTempWidget.qml", "CpuUsageWidget.qml", "CustomButton.qml",
    "DarkModeWidget.qml", "DiskUsageWidget.qml", "DocktoPanel.qml", "KeepAwakeWidget.qml",
    "KeyboardLayoutWidget.qml", "LauncherButton.qml", "LockKeys.qml",
    "Media.qml", "MediaArtworkResolver.qml", "MediaCrossSlideImage.qml",
    "MemoryUsageWidget.qml", "MicrophoneWidget.qml", "NetworkSpeed.qml",
    "NetworkSpeedPopup.qml", "NetworkWidget.qml", "NightLightWidget.qml",
    "NotificationHistoryWidget.qml", "PowerButton.qml", "PowerProfileWidget.qml",
    "ResourceUsageMonitor.qml", "ScreenSnipWidget.qml",
    "Separator.qml", "SettingsButtonWidget.qml", "SidebarButton.qml", "Spacer.qml", "SwapUsageWidget.qml",
    "SysTray.qml", "SysTrayItem.qml", "SysTrayMenu.qml", "SysTrayMenuEntry.qml",
    "Taskbar.qml", "TrayService.qml", "UpdatesCount.qml", "VisualizerWidget.qml",
    "VolumeWidget.qml", "WeatherBar.qml", "WeatherCard.qml", "WeatherPopup.qml",
    "Workspaces.qml", "WorkspacesAlt.qml",
)
_ISLAND = (
    "DynamicIsland.qml", "IslandModel.js", "DiIdle.qml", "DiLyrics.qml", "DiLyricsArt.qml",
    "DiLyricsLine.qml", "DiLyricsSpectrum.qml", "DiLyricsVertical.qml", "DiNotifs.qml",
    "DiOsd.qml", "DiRecording.qml", "DiTimers.qml",
    "IslandPage.qml", "HorizontalClockPage.qml", "HorizontalClockPreview.qml",
)
_SETTINGS = (
    "BarLayoutSection.qml", "BarStyleSection.qml", "BarSegmentedRow.qml", "BarBehaviorSection.qml", "BarCapsuleGroupDialog.qml",
    "BarCapsuleGroupEditor.qml", "BarLiveEditorWindow.qml", "BarManagerCard.qml",
    "BarModulesSection.qml", "BarSectionGrid.qml", "BarWidgetPage.qml",
    "BarWidgetStyleSection.qml",
    "BarWidgetPickerPopup.qml",
)
_ROOT = ("Bar.qml", "GeneralBarPage.qml", "manifest.toml", "PARKED.md")
_RETIRED = {
    "NotificationUnreadCount.qml": "widgets",
    "UtilButtons.qml": "widgets",
    "SystemIconSlot.qml": "widgets",
    "SystemIcons.qml": "widgets",
    "DiMedia.qml": "island",
    "StateLayer.qml": "common",
    "StateOverlay.qml": "common",
    "BarComponentsCard.qml": "settings",
    "SortableMultiSelectField.qml": "settings",
    "LayoutDragCoordinator.qml": "settings",
    "QuickSettingsListCard.qml": "settings",
}
_OPTIONS = tuple(
    name for name in (
        "ActiveWindowOptions.qml", "AtomicPillOptions.qml", "BarMediaFilterSection.qml",
        "BatteryOptions.qml", "ClockOptions.qml", "CustomButtonOptions.qml",
        "IslandCoreSection.qml", "IslandOptions.qml", "LauncherButtonOptions.qml",
        "LockKeysOptions.qml", "MediaOptions.qml", "NotificationHistoryOptions.qml",
        "PowerButtonOptions.qml", "SeparatorOptions.qml", "SpacerOptions.qml",
        "SysmonMetricOptions.qml", "TaskbarOptions.qml", "TrayOptions.qml",
        "VisualizerOptions.qml", "WeatherOptions.qml", "WidgetClickRows.qml",
        "WorkspacesOptions.qml",
    )
)

PACKAGE_BY_FILE = {}
for _pkg, _names in (
    ("common", _COMMON), ("host", _HOST), ("widgets", _WIDGETS),
    ("island", _ISLAND), ("settings", _SETTINGS), ("options", _OPTIONS), ("", _ROOT),
):
    for _name in _names:
        PACKAGE_BY_FILE[_name] = _pkg
PACKAGE_BY_FILE["ClockContent.qml"] = "island/clock"
PACKAGE_BY_FILE.update(_RETIRED)


def bar_rel(name: str) -> str:
    """Plugin-relative path for a bar file name or already-relative path."""
    if "/" in name:
        return name
    package = PACKAGE_BY_FILE.get(name, "")
    return f"{package}/{name}" if package else name


# Refresh PACKAGE_BY_FILE from the live tree so subpackages (common/lib,
# widgets/{tray,media,compositor,system,controls}, options/{system,compositor})
# always resolve without manual table drift.
for _p in sorted(BAR_DIR.rglob("*")):
    if _p.is_file() and "__pycache__" not in _p.parts:
        _rel_parent = _p.parent.relative_to(BAR_DIR).as_posix()
        PACKAGE_BY_FILE[_p.name] = "" if _rel_parent == "." else _rel_parent


def bar_file(name: str) -> str:
    return os.path.join(str(BAR_DIR), bar_rel(name))


def bar_path(name: str) -> Path:
    return BAR_DIR / bar_rel(name)


def bar_files(suffix: str | None = None):
    """Yield every bar plugin file (recursively), skipping caches."""
    for root, dirs, files in os.walk(BAR_DIR):
        dirs[:] = [d for d in dirs if d != "__pycache__"]
        for name in sorted(files):
            if suffix is None or name.endswith(suffix):
                yield Path(root) / name
