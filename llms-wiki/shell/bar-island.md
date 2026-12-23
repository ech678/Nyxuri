# Bar & Island 统一工作页（B 卷）

> 本页回答：Bar/Island 现在由哪些文件承载、样式与几何的真值在哪、怎么验证。
> 验收标准与断裂提醒见 [ROADMAP](../../ROADMAP.md)；
> 症状见 [known-issues](known-issues.md)，下架件与恢复条件见
> [PARKED](../../shell/plugins/bar/PARKED.md)。B0–B7 的计划叙事已归档，不再冒充事实。

## 结构

- `plugins/bar/` 是一个单元（`shell.bar`），五种几何插槽里的 `edge`；岛不再是独立单元，
  而是中段布局部件 `componentId: "island"`，设置随 bar 页的 `bar.island` 子页。
  根目录只保留 `Bar.qml`、`GeneralBarPage.qml`、`manifest.toml`、`PARKED.md` 与 `options/`/`island/`；实现按 `common/`（纯逻辑与共享控件，`qmldir` 登记 `BarScale`/`BarWidgetActions`）、`host/`（窗口与 lane 宿主）、`widgets/`（部件池，`qmldir` 登记 `TrayService`）、`settings/`、`island/` 分包。
- `Bar.qml`：Scope 签名/宿主模型/探针与窗口壳（layer/exclusive/nonExclusive/autohide/delay/overview/屏框 `host/BarFrameOverlay.qml` 按需装载）；8 个 bar/island/timer/lyrics/recording/bluetoothPairing/dockToPanel/updates IPC 目标位于 `host/BarIpc.qml`（`BarIpc { bar: bar }`）。
- `host/BarContent.qml`：唯一单树分发点。三段 lane（left/middle/right 各 1 组 `Repeater`），通过 `common/BarStyle.js` 与 `BarDefaults` 原子轴按需叠加底布/段胶囊/阴影，并承载空白区滚轮（含 Niri `"content"` 列滚动）与中/右键动作；部件通过 `common/BarWidgetFiles.js` 的 `fileFor()` 装载；溢出分段/测量/求解与应用计算在 `common/BarOverflow.js`。
- `host/BarCapsule.qml`（取代历史 `BarGroup.qml`）：统一单层胶囊容器——兼容 **Nyxuri 融合态**（`common/SegmentRoles.js` 首中尾融合、`M3Palette` 着色与分段外裹底丸）与 **Noctalia v5 解耦独立胶囊 / 可逆胶囊组（`capsuleGroup`）**（1:1 圆形图标、手风琴展开、组色/边距/圆角/字体图标缩放/内缩独立覆盖，且不再嵌套双层底板或双 `StateLayer`）。
- `island/DynamicIsland.qml` + `island/Di*.qml`：岛本体与 Notif/Battery/OSD/Media 面；`island/IslandModel.js` 承载 provider 仲裁/OSD/电池/录制视图纯逻辑；`island/` 下是路由页面与横排时钟编辑器。
- 部件池：完整涵盖独立原子小部件（`clock`、`workspaces`、`activeWindow`、`media`、`battery`、`weather`、`tray`、`visualizer`、`launcherButton`、`powerButton`、`spacer`、`separator`、`island`、`customButton`、`taskbar`、`lockKeys`、`volume`、`brightness`、`microphone`、`network`、`bluetooth`、`keyboardLayout`、`notificationHistory`、`darkMode`、`keepAwake`、`nightLight`、`powerProfile`、`settingsButton`、`cpuUsage`、`memoryUsage`、`cpuTemp`、`diskUsage`、`swapUsage`、`screenSnip`、`colorPicker`、`networkSpeed`、`leftSidebarButton`、`rightSidebarButton`、`updatesCount`、`dockToPanel`），以及容器条目 `capsuleGroup`（`CONTAINER_IDS`）；旧捆绑件（`systemMonitor`、`systemIcons`、`utilButtons`、`quickSettings`）已在 schema v8 迁移进 `capsuleGroup`。
- 设置：`GeneralBarPage.qml` 是瘦组合根——`settings/BarManagerCard.qml` + **Appearance / Modules / Behavior** 三 tab（`StyledButtonGroup` 页内切换，`barTab` 状态）+ 页尾 island 入口 + `bar.island` 路由子页（已取消无用静态 `BarLivePreview` 与僵尸 `QuickSettingsListCard`）；`settings/BarAppearanceSection.qml` 按外形/尺寸/排版/画布/胶囊五节正交组织，`settings/BarModulesSection.qml` + `settings/BarSectionGrid.qml` 负责左/中/右三区 3 列筹码网格与 `capsuleGroup` 可逆合散编辑（`settings/BarCapsuleGroupEditor.qml` / `settings/BarCapsuleGroupDialog.qml`，右键实机胶囊呼出 `settings/BarLiveEditorWindow.qml` 复用同一编辑器），`settings/BarBehaviorSection.qml` 承接自动隐藏/窗口可见性/交互/多屏开关；`settings/BarWidgetPage.qml` 按「部件状态 → 部件专属选项 → 溢出 → 默认折叠的 Style & Appearance」秩序呈现。锚点 `bar.appearance.*` / `bar.modules.*` / `bar.behavior.*` 按归属前缀判别 tab（`openSearchPath` 读 `SettingsSearch.searchTarget.id`，父路由 path 不带锚点段）。
  **tab 宿主约束**：三个 section 必须做单个常驻 `tabHost Item` 下的 visibility 翻转（island 翻转同构），禁止作为 ColumnLayout 子项直接 `visible` 切换——本 Quickshell 运行时对「首布局时隐藏、后来才显示」的 layout 子项永不补发 fill 宽度（实机探针定案 2026-11-15，内联翻转可复现），modules tab 会零宽塌缩。

- 岛设置：`options/IslandCoreSection.qml` 作为单一真值共享组件，同时服务 `options/IslandOptions.qml` 与 `island/IslandPage.qml`（底座、媒体面模式与暂停策略、歌词展示与优先面、播放器过滤）；`IslandPage.qml` 保留 `HorizontalClockPreview` 并宿主键盘指示、横排时钟样式与录制目录。

## 样式与几何真值

- 视觉基线是 end4-pC：胶囊几何、分组色、每部件 M3Palette 色调、material 黑名单、
  workspaces dots/数字/占用态、岛自画胶囊。
- material 判定只有一个来源：`PersonalizationConfig.barIsMaterial`（3||4）、
  `barIsMaterialHug`（4）、`barIsPanel`（5）。部件不得自行 `=== 3`。
- 中段定位是显式 `x: (parent.width - width) / 2`；宽度由活动分支决定。两套 lane
  同时声明，但部件 Loader 按分支门控——否则每屏两个岛，隐藏岛会抢
  `ActionGateway.islandHost`。
- 窗口层：3 档用 `layerGap`，4/5 档 exclusive zone 额外 +4；4 档挂左右圆角装饰，
  按 lane 是否为空显示。
- 岛 OSD 是岛内生产：监听 `VolumeService`/`BrightnessService`/`KeyboardIndicators`
  （iNiR 整抄的 panel/popup 服务），写入 `GlobalStates.osdKind`，仅主屏岛发布；
  `DiOsd` 只读该状态。键盘布局由 `KeyboardLayoutService` 从
  `niri msg -j keyboard-layouts` + 事件流投影。
- 岛 idle 卫星由 `islandSatellite`（clock/weather/none）控制，默认时钟；
  不是 end4 `leftWidget` 的硬编码。

## 岛屿定案与联动试点（D-3，2026-11-21）

- **终局**：end4 岛为默认且唯一现行形态；Clavis 撑大岛 opt-in 风格试点**暂时放弃**
  （D-6，2026-11-21，恢复触发条件见 [delayed-decisions](../delayed-decisions.md)）。
  定案见 [ROADMAP](../../ROADMAP.md) 与 [bar-config](bar-config.md)。
- **Keystone 机制摘要**（references/clavis-15403b9，整抄剪裁来源）：三窗口架构——
  全屏交互窗（`exclusiveZone: -1`，承接展开与动画）+ 贴边细条预留窗（只预留收起态
  厚度，桌面工作区不随展开变化）+ 1×1 键盘窗（避免重 map 掉帧）。撑大 = 窗内 Item
  锚定屏幕边向屏内生长（width/height/radius Behavior，展开 500ms 弹性）；输入区域用
  窗口级 `mask: Region` 限定在岛实际范围。SDF 液态融合用 `long_split.frag.qsb`
  （纯 QML ShaderEffect，不违纯 QML 红线）。
- 岛媒体面解冻（B-10）执行归 D1；竖向岛：沿轨紧凑面进 D4g（D-9，基线是 dux `DIsland`
  的轴向模型），文本面挂 D5 窗口增长基建——「无基线可抄」只对 end4 成立。

## 验证

```bash
python3 -m unittest tests.shell.bar.test_bar_runtime            # 运行态探针（无 Wayland 显式跳过）
shell/scripts/dev/probe-bar.sh --json                       # 同一探针的 JSON 输出
shell/scripts/dev/probe-bar.sh --json --session             # 在现有图形会话跑（无窗口）
python3 -m unittest tests.shell.bar.test_bar_end4 tests.shell.bar.test_island_end4
```

探针把 `BarContent` 装进隔离 shell，逐档 cornerStyle 1/3/4/5 重建，断言所有 active
`Loader.Ready`、无 pending/failed、几何有限且中段居中、岛可见，并扫描日志中的
TypeError/ReferenceError/compiled empty。静态字符串测试只作结构回归，不作为完成证据。

## 不抄与停车

- 不抄 blob C++ 形状/透明度调色系统；以同色矩形 + blur/实色近似。
- Timer/Recording 无服务实体，provider/设置/IPC/i18n 已下架，`DiTimers.qml` 留文件。
- lyrics 面板、岛悬浮模式、竖排 bar 岛角部按钮、battery 岛面在停车场；
  未复活前不回到搜索、设置或默认键位。
- `HyprlandXkbIndicator` 已随零包袱清理退役；依赖 iNiR 单例名的
  `NetworkSpeed*`/`Weather*`/`DocktoPanel`/`SidebarButton` 已于 2026-12-07 接线并进
  选装集；清单以 PARKED.md 为准。
