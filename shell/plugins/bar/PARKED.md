# 暂缓件（B 卷运行态审计下架）

> 2026-11-14 实机审计后下架的部件。改代码前先读这里，别把死件重新接进选装集。
> 分期与验收见 [ROADMAP](../../ROADMAP.md) §B，症状登记见
> [known-issues](../../../llms-wiki/shell/known-issues.md)。
>
> 2026-11-14 B8.4/B8.5 复核：岛 OSD 已接线（`DynamicIsland` 监听音量/亮度/
> 键盘锁服务，`DiOsd` 是真实消费者），`islandStyle/islandOverlay/islandPosition/
> hoverAction/click*/media*Style/keyhole` 已从配置与设置页退役——它们不再是
> “待接线”，而是明确删除。`DiTimers.qml` 曾按服务缺失口径停车，2026-12-07 已接
`TimerState` 恢复。
>
> 2026-11-14 B8.2 复核：旧条目里「缺基件、参考树也没有」的判定是错的——
> `BarWidgetSwitcher*`、`ClippedProgressBar`、`Clipped*CircularProgress`、
> `StyledProgressBar`、`ResourceCard`、`ResourceUsage` 在 `references/end4-pC`
> 与 `references/iNiR` 都有源，已整抄入 `shell/plugins/bar` 与 `shell/services`。
> 下表记录已解冻、已恢复与曾列孤儿现已接线的部件；当前无未接线孤儿。

## 已解冻（不再是暂缓件）

| 文件 | 处理 |
| --- | --- |
| `Resources.qml` / `ResourcesPopup.qml` / `Resource.qml` | 基件整抄后进选装集（`systemMonitor`） |
| `ClockWidget.qml` / `ClockWidgetPopup.qml` | `BarWidgetSwitcher` + `DateTime` 到位，进选装集（`clock`） |
| `BatteryIndicator.qml` / `BatteryPopup.qml` | `ClippedProgressBar` 到位，进选装集（`battery`） |
| `SystemIcons.qml` | B9.2 重做为固定 26px 状态槽（`SystemIconSlot`），直连 Nyxuri 服务，进选装集（`systemIcons`） |
| `PowerButton.qml` / `LauncherButton.qml` | 对齐 end4 原件，进选装集 |
| `BarGroupStylePopup.qml` | 右键就地调色已接线，样式持久化在 `PersonalizationConfig.barWidgetStyles` |
| `NetworkSpeed.qml` / `NetworkSpeedPopup.qml` | 2026-12-07 接线：速度读 `SystemMonitorService.network` 租约，弹层改读 `NetworkService`（activeNetwork/wifiConnected/signalStrength），进选装集（`networkSpeed`） |
| `LeftSidebarButton.qml` / `RightSidebarButton.qml` | 2026-12-07 接线：去掉 `ShellLayoutController`/`Ai`/`Booru`/`SystemInfo` 死依赖，开合走 `ActionGateway.requestSidebarToggle`，状态读 `WidgetState.dashboardSidebarOpen` / `quickSettingsOpen`，进选装集（`leftSidebarButton` / `rightSidebarButton`） |
| `UpdatesCount.qml` | 2026-12-07 接线：新增 `services/UpdatesService.qml`（checkupdates → pacman 回退 + AUR helper 探测，暴击包判定），进选装集（`updatesCount`） |
| `Workspaces.qml` | B9.6 重写为 end4 骨架整抄 + iNiR `dynamicCount` 槽位口径（实机定案），选装集默认部件 |

## 曾下架、现已恢复（岛面三件）

| 文件 | 恢复方式 |
| --- | --- |
| `DiTimers.qml` | 接 `services/TimerState.qml`（pomodoro/stopwatch，会话间持久化），provider + `timer` IPC 回归 |
| 录制面 `DiRecording.qml` | 接 `RecordingService` / `AudioRecordingService`（wf-recorder/parecord，GIF 转换与降级），目录设置回到 `IslandPage`，录制 IPC 回归 |
| 歌词面 `DiLyrics.qml` | 接 `LyricsService`（kugou/lrclib、翻译、偏移），设置与媒体面歌词行同批落地 |

## 曾列为孤儿、现已接线

| 文件 | 状况 |
| --- | --- |
| `DocktoPanel.qml` | 2026-12-07 接线：固定项抽到 `services/DockPinned.qml`（读写 ConfigService `dock` 段，与 dock 插件同源），运行窗口/聚焦/关闭走 `CompositorDriver`，应用查找/启动走 `ApplicationService`；进选装集（`dockToPanel`），配置桥补 `dock.pinnedApps` 与 `bar.m3.dockToPanel` |

（Weather 三件与 Visualizer 已随 D1 解冻进选装集：`WeatherBar`/`WeatherPopup`
换绑 `WeatherService`（租约制），`Visualizer` 经 `IslandVisualizerService`
按需租约——2026-11-21。）

## 判定口径

- 「下架」= 从 `barComponentIds` / `barComponentOptions` / provider 表 / 设置页
  摘除，配置里残留的 id 在装载时被规范化过滤；**文件不删**（删除需作者确认）。
- 下架件不得出现在设置页、搜索锚点、manifest 路由与 IPC 面里——UI 不承诺
  不存在的能力。
