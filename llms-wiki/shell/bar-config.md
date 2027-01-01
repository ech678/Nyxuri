# Bar 自定义引擎契约 (Noctalia v5 正交架构)

> 本页记录 Bar 自定义引擎的现行契约。运行行为以源码（`shell/services/bar/`、`shell/plugins/bar/`）与契约测试（`tests/shell/bar/test_bar_v5_overhaul.py`、`tests/shell/bar/test_d4a_bar_config.py`、`tests/shell/bar/test_d4g_bar_config.py`、`tests/shell/bar/test_personalization_bar.py`、`tests/shell/bar/test_personalization_bar_style.py`）为准。

## Noctalia v5 正交轴真值（现行）

已彻底对齐 `references/noctalia` v5.8.0 正交物理轴模型，**零模式锁、零 `-1` 几何哨兵、零旧键迁移包袱**，同时完整保留原 Nyxuri 默认视觉：

- **定位、层与占位**：`position`（`top|bottom|left|right`）、`layer`（`top|overlay|auto`）、`reserveSpace`、`autoHide`、`autoHideSmart`、`autoHideReserveSpace`、`superReveal`、`peekOnWorkspaceSwitch`、`hideOnFullscreen`、`hideOnOverview`、`screenList`。
- **画布与几何**：`thickness`、`padding`、`widgetSpacing`、`marginEdge`、`marginEnds`（`LengthSpec`: 整数 px 或 `"0%".."49%"`）、`marginOppositeEdge`、`fitContent`、`splitSections`、`concaveEdgeCorners`（经 `BarCornerShape.js` 推导 `none` / `sectionHug` / `inner` / `screenFlare` 并严格分离 `convexRadii` 与 `concaveRadii`，`fitContent` + 贴边自动走 `screenFlare`，`sectionHug` 仅在 `marginEnds = 0` 生效）、`radius` 与 4 个独立角（`radiusTopLeft/TopRight/BottomLeft/BottomRight`）、`backgroundOpacity`、`surfaceColor`、`blurEnabled`、`shadow`/`shadowOpacity`、`border`/`borderWidth`、`screenFrame`/`frameThickness`/`frameRadius`/`bleedInset`。
- **胶囊与排版**：`capsule`、`capsuleJoin`（`fused|separate`）、`capsuleTint`、`capsuleThickness`（0.1–1.0 比例）、`capsuleRadius`（`null` 药丸或 px）、`capsuleFill`、`capsuleForeground`、`capsuleBorder`/`capsuleBorderWidth`、`capsulePadding`、`capsuleOpacity`、`scale`、`fontScale`、`fontFamily`、`fontWeight`。
- **三套一键非破坏预设**（`BarDefaults.STYLE_PRESETS`）：`nyxuriDefault`（出厂默认：浮动 `marginEdge=12` / `marginEnds=16`、三段外丸 `splitSections=true`、`backgroundOpacity=0.97`、M3 着色融合胶囊 `capsule=true, capsuleJoin="fused", capsuleTint=true`）、`noctaliaMinimal`、`noctaliaFlushConcave`。
- **9 手势 4 层动作矩阵**（`BarGestureActions.js` + `BarClickActions.qml`）：覆盖 `left|right|middle|back|forward|scroll_up|scroll_down|scroll_left|scroll_right`，按 `BUILTIN_GLOBAL_DEFAULTS < TYPE_DEFAULTS < bar.actions < widget.overrides.actions` 逐层覆盖（`"none"` 解绑，自定义命令仅接受纯 argv 数组 `{ exec: [...] }`，严禁 `sh -c`）；`deadZone` 统一承接空白区点击穿透、分/统一滚轮与动作绑定。原 `BarWidgetActions.qml` 与 `WidgetClickRows.qml` 已物理删除。
- **每屏稀疏覆盖**（`monitorOverrides`）：支持按 connector 精确匹配或 model/description 词边界匹配（`outputMatchesSelector`），扁平稀疏序列化，经 `resolveBarConfigForScreen` 合并生效。
- **智能隐藏语义**：`setBarAutoHideMode("smart")` 仅置 `autoHide = false, autoHideSmart = true`；`Bar.qml` 的 `autoHideEnabled` 按 `fullscreenAutoHide || (smartHideAxis ? workspaceHasWindows : axes.autoHide)` 解算，避免空工作区误隐藏；隐藏滑出距离为 `thickness + innerBulge`，确保内凹耳完整收起。
- **设置页 & 零遗留**：保留原版 **4 tab**（`Layout | Style | Widgets | Behavior`，单常驻 `tabHost Item`）与 `PreferenceCollapsibleGroup` 折叠抽屉（与其他设置页一致，**不设 `Advanced` / `Modified` 过滤按钮**）；预设以纯 M3 分段按钮行提供（无迷你轮廓预览卡）；`BarColorSpecRow` 为按 M3 语义角色（`surface` / `foreground` / `border`）过滤的纯 M3 下拉菜单（`Popup` + `PopupInputRegionService` + 透明斜线标识，自定义 `#hex` 按需展开）；`shell/plugins/bar/` 与 `shell/services/bar/` 已实现 `qs.ui.legacy` / `NexusStyle` / `Metrics` / `Appearance.rounding` / `BarColorHelper.js` 零残留（入 `ZERO_LEGACY_DIRS`），且 Bar 域 `I18n.tr` 100% 覆盖 `zh_CN.toml`。

## 铁原则

所有可调轴的默认值来自 [design-system](design-system.md) 契约；自定义引擎不另立默认
审美。用户调整是宪法之上的表达自由，高自定义与统一性不冲突。

- **目录分包**：`plugins/bar/` 根仅保留 `Bar.qml`、`GeneralBarPage.qml`、`manifest.toml`、`PARKED.md` 与 `options/`/`island/`；实现按 `common/`（纯逻辑与共享控件）、`host/`（窗口与 lane 宿主）、`widgets/`（部件池与私有弹层）、`settings/`（设置页）、`island/`（岛面与时钟）分包。
- **当前默认视觉基线**：`splitSections = true`、`capsule = true`、`capsuleJoin = "fused"`、`capsuleTint = true`、`marginEdge = 12`、`marginEnds = 16`、`backgroundOpacity = 0.97`、`blurEnabled = false`；顶栏默认三轨 `left = ["workspaces", "media"]`、`middle = ["island"]`、`right = ["tray", capsuleGroup(volume, microphone, keyboardLayout, network, bluetooth, notificationHistory), "powerButton"]`、`bar.tray.invertPinnedItems = true`（另有 `noctaliaMinimal` 与 `noctaliaFlushConcave` 两套预设在 `BarDefaults.STYLE_PRESETS`）。
- **岛歌词面与可选媒体图标**（2026-11-29 / 2026-12-12 精简）：独立媒体面 `DiMedia` 及媒体控制/频谱/悬停展开等冗余功能已移除，仅保留歌词面 `DiLyrics`（`islandShowLyrics` 默认 `true`，`lyricsAutoSwitch` 默认 `false` 不自动抢占时钟，`lyricsKeepClock` 默认 `false` 右侧可选保留可点击时钟芯片）；`showMediaArt`（默认 `true`）控制歌词左侧是否显示圆角媒体封面图标；`DEFAULTS.island` 含 `badgeMode`（默认 `"inline"`，胶囊内小图标提示不顶偏居中；可选 `"detached"` 两侧对称占位或 `"none"`）；设置入口统一收口于 `options/IslandCoreSection.qml`（2 行主卡 + 默认折叠的歌词微调与过滤器分组）。
- **Bar/Island 媒体屏蔽**（`[bar.media]`，2026-12-12）：与 `[bar.tray]` 同属 bar 域共享状态（`blockBrowsers = false`、`blockedPlayers = []`），由 `commons/MediaPlayerFilter.js` 执行匹配，过滤 `MediaService.barList`/`barActive`（供 bar `Media.qml`、`BarMediaPopup.qml`、`VisualizerWidget.qml` 与灵动岛 `DynamicIsland.qml`/`LyricsService.qml` 消费）；侧边栏与锁屏仍读取未过滤的 `MediaService.active`。点击媒体部件的表面由 `Media.popupMode` 决定：`dock`（默认，选项标签 “Sidebar media controls”）切换 QuickSettings 侧栏承载 `MediaPlayerCard`，`bar` 切换锚定在 bar 上的 `BarMediaPopup`。

## barConfigs schema（D4a）

存储真值是 `[[bar.configs]]` 数组（`config.toml` 用户声明层 + `overrides.toml` GUI 差量覆写层，详见 [config-architecture](config-architecture.md)），**单条起步、多 bar 就绪**
（D4e 解锁多实例）。每条 bar：

```toml
[[bar.configs]]
id = "default"
name = "Bar"

[bar.configs.lanes]
left = ["launcherButton", "workspaces"]           # 字符串条目
middle = [{ id = "island" }]                       # 对象条目（可带状态）
right = ["tray", { id = "clock", enabled = false }]  # 混排
```

- **lane 条目两种形态**：`"clock"` 字符串（= 默认态）或 `{id, enabled, ...overrides}`
  对象（= 有偏离默认的状态）。解析后统一为内存条目
  `{widgetId, uid, enabled, overrides}`。
- **lane 缺失 = 默认 lane；显式空 lane = 空**（最小化写入只省略等于默认的 lane）。
  这是 D4a 实现时踩过并写进 probe 的坑：缺失回退成空会把全新配置变成空 bar。
- **uid 是会话身份**，永不持久化：`widgetId@zone序号`，跨 bar 唯一，用于逐条目变更
  （enabled 开关、D4b 每实例轴）不误伤同类条目。
- **单例部件**（island）：全 bar 至多一条，normalize 期去重（岛占通知宿主，第二条
  会偷 islandHost）；其余部件允许同类型多实例（spacer/时钟可重复）。

bar 级几何/样式轴已随 D4c 迁入 configs 条目（见「bar 级轴（D4c）」节）。

## 三层默认值回退 + 单一取值入口（D4a）

`services/BarWidgetDefaults.js` 的 `option(widgetId, entry, key)` 是唯一取值入口：

```
entry.overrides[key] → DEFAULTS[widgetId][key] → GLOBAL_DEFAULTS[key]
```

**部件代码从不直接碰存储**：宿主（BarContent 单宿主，D4g 起横竖两向共用）把 lane 条目经
**属性注入协议**推进部件——声明 `property var widgetEntry` 的部件在 Loader
`onLoaded` 时收到条目对象，自身轴经 `option()` 解析。首个消费者是 Spacer
（`size` 轴）；D4b 的逐部件实例轴从条目 overrides 读取（旧扁平轴不再迁移）。

派生视图（`PersonalizationConfig`）：`barLayout*`（id 字符串视图，含禁用）、
`barLayoutEntries*`（条目视图，UI 消费）、`barLayoutEnabledIds(zone)`（enabled-only
id 视图——禁用部件不算「在场」；upstream-fork `Config.options` 兼容桥已删除，
需要「在场」判定的消费方直读该视图）。

## 最小化写入（D4a，范围 `[bar]` 段）

`toJson()` 的 `[bar]` 段是 diff-against-defaults 的稀疏对象；`[[bar.configs]]`
数组按**两级基线**写入（分层引擎对数组整值替换，条目内省略即丢真值）：

- 全默认 `[bar]` **整段消失**（不是空表头）；
- 声明层单独重推导即可复现真值时（同 id、轴、lane、name、enabled 全等），
  `configs` 整键省略——fresh boot 零写入，promote 后 overrides 趋于空；
- 任一条目偏离声明层时，**每个条目按工厂基线全量发射**（轴键、方向感知 lane
  区、name、enabled）：等于工厂的键重载即回到同值，发射对任意
  「声明 ⊕ GUI」状态无损；
- 条目内键/区等于工厂默认则省略（发射端稀疏）；条目无偏离坍缩回字符串；
  override 键等于类型默认时自我删除；
- 段级写入仍是整段重建（与其他段一致）：段内手改未知键会丢——与 D4a 前行为等价。

其他段（wallpaper/theme…）暂保持全量写；全文件最小化另立清账。

## Schema 8 冻结（当前唯一格式）

- 文件双处带版本：`# nyxuri-config-schema: 8` 头戳 + 顶层真实键 `configVersion = 8`；
  版本常量是 `ConfigService.schemaVersion = 8`，读写路径均不再做任何版本分支。
- **没有 `ConfigMigrations.js`，没有 v2–v7 版本链**：旧文件不迁移、旧键不识别；
  当前 schema 8 缺失的键走当前默认值，未知键不参与生效配置。
- `PersonalizationConfig.loadFromObject` 直接读取解析树；`resolveBarLayouts`、
  `normalizedBarLayoutIds`、`configVersionDirty` 与旧 `island.enabled` 迁移种子均已删除。
- 旧 id 与旧别名不再归一（见「id 命名」节）；可持久化的是当前 `BarWidgetDefaults.IDS`、
  `CONTAINER_IDS` 中的内建 id，以及含 `.` 的插件命名空间 id（第三方 `bar-widget` 插件 id；
  未安装/禁用的插件 id 保留为 orphan 不渲染，重装/启用后恢复）。

## 部件注册表：加部件 = 固定三处 + 第四选项映射（D4a/D4b）

| 登记 | 文件 | 职责 |
| --- | --- | --- |
| 1 | `services/BarWidgetDefaults.js` | `IDS` 白名单 + `DEFAULTS` 默认值 + `SINGLETON_IDS`（存储侧校验与回退源） |
| 2 | `ui/BarWidgetCatalog.qml` | id → label/icon（跨表面共享展示目录；label 惰性翻译，见 DashboardBarWidgets 前例） |
| 3 | `plugins/bar/common/BarWidgetFiles.js` | id → 组件文件（实例化映射；未知 id 落空并 warn，大小写兜底已处决） |

- 三处 id 集合相等由 `test_d4a_bar_config.py` 契约钉死；第 4 注册点（`BarWidgetDefaults` / `options/` 映射）与 9 手势 4 层动作矩阵由 `test_bar_v5_overhaul.py` 钉死；点击动作词表统一由 `shell/services/bar/BarClickActions.qml` + `BarGestureActions.js` 承载（原 `BarWidgetActions.qml` 已删除）。
- 旧三份分散目录已归一退役：`PersonalizationConfig.barComponentOptions`、
  `ui/DashboardBarWidgets.qml`、BarContent/VerticalBarContent 内联 url map。
- **第三方 bar widget 贡献**（`kinds=["bar-widget"]`）：插件在 manifest 声明 `[barWidget]`
  （`icon`/可选 `options`/`orientations`/`verticalMode`/`defaults`/`materialPill`/`palette`）与
  `entryPoints["bar-widget"]`，
  或 `[[barWidgets]]` 声明单插件多 widget（每项自带 `id`/`entry`/`icon`/`options`/`orientations`/
  `verticalMode`/`defaults`/`singleton`/`materialPill`/`palette`）。widget id 为含 `.` 的插件 id（多 widget 为 `<插件 id>` 或
  `<插件 id>.<后缀>`）。`shell/services/BarWidgetRegistry.qml` 合并内建目录与
  `PluginRegistry.barWidgets`（每行一个 widget），`BarContent`/`BarCapsule` 通过 `sourceUrl` 以绝对
  `file://` 装载，`BarWidgetPage` 经 `optionsUrl` 装载插件 options 页，`BarLayoutEngine.filterLayout` 按
  `isAvailable`（账本启用）过滤。`singleton = true` 的插件 widget 并入
  `BarWidgetDefaults.SINGLETON_IDS`（由 `PersonalizationConfig.syncPluginSingletonIds` 随 registry 同步），
  受全 bar 唯一约束。宿主点击动作由 `services/BarClickActions.qml` 承载，插件 widget 可
  `import qs.services` 直接使用；`materialPill`（缺省 true）覆盖插件 widget 的 material 胶囊开关，
  `palette`（`default`/`primary`/`secondary`/`tertiary`）经 `M3Palette.containerFor`/`containerInk` 决定
  胶囊容器色与默认墨色；内建 widget 仍按既有黑名单与按 id 分桶。
  内建注册点与 `test_d4a_bar_config.py` / `test_d4g_bar_config.py` / `test_bar_v5_overhaul.py` 契约保持不变；禁用隐藏并保留配置，
  卸载后 orphan 保留、重装恢复（详见 [extending](extending.md) §5 与 [manifest-schema](../manifest-schema.md)）。

## id 命名（D4a）

`separator` 与 `spacer` 是当前规范 id（`Spacer.qml` 默认尺寸 = design-system 间距
largeIncreased=20）。**不再保留旧 id 别名表**：`clockWidget`、`sysTray`、
`resources`、`batteryIndicator`、`divider`、`divisor`、`dynamicIsland` 等旧名不会
被归一，写入 lane 时按未知 id 丢弃；旧捆绑 id（`systemMonitor`/`systemIcons`/
`utilButtons`/`quickSettings`）也不再展开。

## 设置面（D4a 不重建）

- `BarComponentsCard` 三 lane 卡消费条目视图 + 共享目录；chip 有显隐开关
  （visibility 图标，禁用态 0.45 透明度保持几何）；可用池允许重复添加
  （spacer 类）；拖拽身份是 uid（重复 id 的 chip 各自独立隐藏/移动）。
- `LayoutDragCoordinator.dropped(uid, id, zone, index)`：uid 非空 = 移动既有条目
  （保 enabled/overrides），空 = 池内新增。
- Dashboard 布局卡走 `setBarLayouts` id 替换 API（该编辑器不感知 per-entry 状态，
  属有意边界）；`setBarLayouts` 语义 = 整段替换（禁用/覆盖状态重置）。

## bar 级轴（现行正交轴）

bar 级几何/样式轴以 `[[bar.configs]]` 条目平键存储，正典表 = `shell/services/bar/BarDefaults.js`。
**零 `-1` 几何哨兵**：几何轴全部使用真实逻辑像素默认值（`thickness = 36`、`padding = 5`、`widgetSpacing = 4`、`marginEdge = 12`、`marginEnds = 16`、`capsulePadding = 6`、`capsuleThickness = 0.78`、`capsuleRadius = null` 自动药丸）；`BarDefaults.STYLE_PRESETS` 提供 `nyxuriDefault` / `noctaliaMinimal` / `noctaliaFlushConcave` 三套非破坏预设。

- 轴表：`spacing`/`innerPadding`/`widgetPadding`（哨兵 −1 = per-style 基线）、
  `sideMarginPercent`（每侧边距 % 屏宽，0 = 通栏；吃掉 dux barLengthMode 三键）、
  `squareCorners` + `radius`（bar 壳圆角：显式值 > 方角 > 主题 screenRounding）、
  `fontScale`（乘算 NexusStyle type scale）、`surfaceColor`/`surfaceTransparency`、
  `border×4`（bar 面）、`widgetTransparency` + `widgetOutline×4`（部件层）、
  行为键 position/autoHide/screenList（D4e 多 bar 前置）。
- **解析出口唯一**：`PersonalizationConfig.resolvedBarSpacing/InnerPadding/WidgetPadding/
  ShellRadius`（消费面零哨兵分支）；样式上下文 `barStyleContext` 单点。
- **融合角**：`plugins/bar/common/SegmentRoles.js`（dux 原件整抄）算 lane 级 run 角色
  （solo/first/middle/last），宿主经活跃分支 Repeater 的 `hasContent` 供 participation
  ——隐藏部件（无曲目的 Media）重排邻居圆角、spacer/separator 断 run；BarGroup 以
  `segmentRole` 取代 totalCount/currentIndex。
- **flat 第五档**：borderless 词表加 `flat`（无胶囊几何的裸部件；`transparent` 保留
  「胶囊几何 + 透明填充」语义）。逐部件背景 = 右键弹层样式随条目走（见下）。
- **字体缩放**：`plugins/bar/common/BarScale.qml` 单例（qmldir 登记）乘算 bar 表面全部
  type-scale 读取（115 处绑定 `* BarScale.font`，权值枚举不缩放）；settings 页与
  双表面卡（dashboard 天气/资源卡）永不缩放。
- **旧平铺框轴不迁移**：`MIGRATED_BAR_GLOBALS`、`barWidgetStyles` 迁移与历史快路径已随
  schema 8 冻结删除；当前只读条目 axes/overrides，样式跟实例走。
- **明确不迁（登记边界）**：`iconScale`（bar 图标槽是 97 处 end4 字面基线，归 D4e
  密度预设——dux maximizeWidgetIcons 同族）；`shadow×5`（dux 阴影长在其 Frame 翼形
  窗口基建上，今日窗口内画必裁切，随 D4e 窗口增长基建回归）；island 时钟数字不参与
  fontScale（display 档几何）；旧 quickpanel 目录已移除。

## 行为与溢出（D4d）

行为轴与溢出系统，2026-11-22 落地。**默认全部 = D4d 前现行行为**，唯一例外：
`hoverPopoutDelay` 默认 150ms（D4d-1 拍板对齐 D2 intent 语义；旧 400ms 是
StyledPopup 硬编码，不是被认可的默认）。全部新键、无改名——schema 8 冻结，无版本链。

### 轴表（`BarDefaults.DEFAULTS` 增量）

| 轴 | 默认 | 语义 |
| --- | --- | --- |
| `autoHideDelay` | 0 | 离开宽限（hide grace）：指针离开后延迟收起，0=立即（现行） |
| `autoHideStrict` | false | 严格模式：**只解除弹层类锚定**（右键菜单/媒体弹层不再钉住 bar）；sidebar/快捷面板类保持锚定（几何上从 bar 生长，藏了断锚）——D4d-2 拍板 |
| `hideOnFullscreen` | false | 输出上有全屏 toplevel 时抬 Overlay 层并入 autoHide 通道（边缘条揭示）；默认关=现行 Top 层被全屏覆盖 |
| `clickThrough` | false | 输入掩码缩到三条 lane 矩形：空隙点击穿透到窗口；边缘滚轴/ScrollHint 在此模式下失效（登记边界） |
| `hoverPopouts` | true | 部件弹层 hover 打开（吸收退役的 tooltips 硬编码；false=点击打开） |
| `hoverPopoutDelay` | 150 | 弹层 intent 时长（D2 同源 150ms） |
| `left/middle/rightOverflowMode` | "auto" | 每 lane 溢出默认（词表 auto/bar），是逐部件 `section` 模式的回退值 |

条目轴（overrides 自由键，无需注册）：`overflowMode("section"/auto/bar/always)`、
`overflowPriority(数，低者先让位)`。

### 溢出系统（dux `OverflowLayout.js` + `CenterLayout.js` verbatim 整抄）

- **解算器**：两个 JS 原样入库（头注 Fork & Trim；契约测试钉 verbatim）。核心
  `resolve(sections, options, previous)`：flexible 先收缩（shrink-to-fit）再按
  priority 让位、`always` 直接入溢出、pinned（spacer/separator/island）永不离开、
  迟滞恢复（restoreMargin + previous 状态）。lane 名 middle↔center 在宿主边界映射。
- **引擎**（BarContent 单宿主，D4g 起横竖两向共用）：活跃分支 Repeater 测量 →
  `resolve()`（1ms Timer 防抖——**禁 Qt.callLater**：初始绑定求值排入的 callLater
  会在孵化完成前触发，引擎方法尚未挂载，probe 实证崩溃）→ 隐藏集回写
  `BarGroup.inOverflow`（融合角经 SegmentRoles 参与度自动重排）+ flexible 配给
  （`allottedPrimarySize`）。
- **测量协议**（BarGroup）：`overflowEntrySize/Min` 从部件本体读（组自身 implicit
  在溢出后塌 0，不能喂解算器）；flexible 部件暴露 `naturalPrimarySize`/
  `minimumPrimarySize`（现仅 Media：natural=未钳制行宽、min=minWidth 轴）。
  dux `placement()/priority()` 读**顶层**键，宿主测量时把 overrides 摊平传入。
- **迁居协议**：部件 Loader 在「lane 组 ↔ 溢出弹层」间 re-parent，**实例永不销毁**
  （状态保留、服务租约不断）。`BarGroup.widgetLoader` 在完成期一次性捕获——
  children 绑定会在迁居瞬间判 null（恢复变 no-op、部件随弹窗销毁，probe 实证）。
- **溢出按钮**（`LaneOverflowHost.qml`，dux SectionOverflow 换血）：BarGroup 胶囊
  chevron（`expanderIcon` 随 bar 边转向），按钮位用 dux 默认（right/bottom lane 首、
  余者尾=面向屏中心内侧）；弹层复用 StyledPopup（D4d-3 拍板，`pinnedOpen` 显式开
  路径）。**关闭必先迁回再灭活**——弹窗树随 LazyLoader 销毁。溢出弹层无滚动
  （隐藏集按构造很小，登记边界）。
- **按钮插入位不暴露设置**（登记边界，用 dux 默认）。

### 全屏检测

`NiriDriver._enrichWindow` 透传 `is_fullscreen`；`fullscreenToplevelOnScreen(output)`
经 `CompositorDriver` 门面（单一状态源原则）。Bar.qml 据此切 `WlrLayer.Overlay`。

### clickThrough × autoHide 组合

移植 dux `gapEnterSuppressed`/`inEdgeStrip`/`revealSettle` 语义：隐藏态掩码=边缘
条，揭示须真抵达边缘条（带宽 15%、最小 8px）；掩码随滑入动画扩张会制造伪 enter，
隐藏在 settle 窗口（600ms）内顺延。

### hoverPopouts 换绑

六消费者（clock/resources/battery/networkspeed/weather/media）从退役硬编码换到
`!PersonalizationConfig.barAxes.hoverPopouts`；StyledPopup `hoverOpenDelay` 吃轴。

## 每部件实例轴（D4b）
D4b 把 per-widget 轴从 `[bar]` 扁平键迁到 lane 条目 overrides，交付部件实例编辑页。
**每个默认值 = D4b 前的现行行为**：历史扁平轴值固化为默认，新轴默认现视觉——引擎不另立审美。

### 轴表（`BarWidgetDefaults.DEFAULTS`）

下表为常用轴摘要；**唯一真值是 `BarWidgetDefaults.DEFAULTS`**（新轴直接落表，不增长版本链）。

| 部件 | 轴（默认值） |
| --- | --- |
| spacer | size(20) |
| separator | style(rect)/spacing(4) |
| clock | showDate(true)/dateFormat("")/click·middle·rightAction(none)/clickCommand([]) |
| workspaces | showAppIcons(false)/alwaysShowNumbers(true)/indicatorStyle(dot)/style(default)/numberStyle(normal)/shown(10)/activeColorMode(theme)+activeCustomColor/occupiedColorMode(theme)+occupiedCustomColor |
| cpuUsage / memoryUsage / cpuTemp / diskUsage / swapUsage | displayMode(always)/visualization(value)/displayFormat(percent)/showIcon(true)/showUnit(true)/useMonospaceFont(true) |
| volume / brightness / microphone / network / bluetooth / keyboardLayout / notificationHistory / darkMode / keepAwake / nightLight / powerProfile / settingsButton / screenSnip / colorPicker | displayMode(按件)/iconName("")/click 三键/clickCommand([])（notificationHistory 另有 badgeStyle(dot)/hideWhenEmpty(false)） |
| tray | tintIcons(true)/hidePassive(true)/showItemId(false)/drawerMode(auto)/iconSizeScale(1.0)/iconName("") |
| battery | showPercent(true)/showPower(false)/displayMode(inline)/warningThreshold(20)/hideIfNotDetected(false)/hideIfIdle(false)/click 三键/clickCommand([]) |
| media | layoutStyle(stacked)/minWidth(160)/maxWidth(300)/showTitle(true)/idleMode(hide)/scrollAction(none) |
| activeWindow | maxWidth(280)/showIcon(false)/colorizeIcons(true)/compactMode(false)/click 三键/clickCommand([]) |
| weather / launcherButton / powerButton | click 三键(default = 内建行为)/clickCommand([]) |
| launcherButton / powerButton / customButton / taskbar / lockKeys / island / visualizer | 各自独立轴，见 `DEFAULTS` 与对应选项页 |

- 旧捆绑 id（`systemMonitor`/`systemIcons`/`utilButtons`/`quickSettings`）已退役；
  每个原子部件独立注册 ID 与选项页，没有共享的表或合成组件。
- workspaces 状态色只作用于默认皮肤（四皮肤里只有它承载状态色语义）；
  `numberStyle` 的 han/roman 字形数组是 `BarWidgetDefaults.workspaceNumberMap()` 纯函数。

### 点击与滚轮协议

- 规范词表 `services/BarClickActions.qml`（宿主能力面单例，`import qs.services` 可访问）：
  `default/none/dashboard/quicksettings/launcher/overview/power-menu/lock/command`。
  `default` 返回 false（部件落回内建行为）；`command` 执行**argv 数组**经
  `ActionGateway.execute(args, "bar-widget:<id>")`——不存 shell 字符串、不 `sh -c`
  （shell/AGENTS.md 红线）；设置页输入按空白拆分、不支持引号（登记边界）。
- 插件感知解析：`BarClickActions.option(widgetId, entry, key)` 对插件 widget 走
  `BarWidgetRegistry.option`（`entry.overrides` → manifest `defaults`），内建走
  `BarWidgetDefaults.option`（`entry.overrides` → `DEFAULTS` → `GLOBAL_DEFAULTS`）；
  `BarCapsule` 右键消费判定与 `BarContent` 空栏点击同样走该服务。
- 消费形状：`BarClickActions.dispatchMouse(widgetId, entry, button)` 一行接入（第三方 widget 直接
  `import qs.services`）；L/M/R 各自一轴（clickAction/middleClickAction/rightClickAction）。
  一方旧名 `plugins/bar/common/BarWidgetActions.qml`（qmldir 登记）保留为委托 facade，
  `ids`/`label`/`axisForButton`/`dispatch`/`dispatchMouse` API 不变。
- 胶囊材质：manifest `materialPill`（缺省 true）覆盖插件 widget 的 `shouldPaintMaterialPill`；
  `palette` 闭词表经 `M3Palette.containerFor` 映射容器色（`default`→primaryContainer、
  `primary`→primary、`secondary`→secondaryContainer、`tertiary`→tertiaryContainer），
  墨色由 `containerInk` 对应；bar 样式 `tint` 关闭时 material 胶囊仍不绘制。
- 滚轮：`media.scrollAction`（none/volume，步进与 bar 边缘滚动一致 0.05）。

### 旧扁平轴与 Schema 8 冻结

早期 `[bar]` 扁平轴与 `[time].dateFormat` 不再迁移到条目；当前只识别 schema 8 的
`[[bar.configs]]` 条目内 axes/overrides，缺失键走当前默认值，旧键不读取也不写回。
新增轴直接落在 `BarWidgetDefaults.DEFAULTS` 与条目内，不再增长版本链。

### tray 边界（域共享状态 vs 逐实例轴）

- 逐实例：tintIcons/hidePassive/showItemId——passive 过滤移到 `SysTray` 部件侧
  （`TrayService` 只供原始成员桶，永不过滤 `Status.Passive`）；tint/showItemId 由
  SysTray 委托注入 `SysTrayItem`。
- 域共享：`pinnedItems`/`invertPinnedItems` 留在 `[bar.tray]`——pin 是托盘域单事实
  （一份 pin 列表，多实例共享；`isPinned` 按成员资格取模反转推导）。

### 第四注册点与设置面

- `ui/BarWidgetCatalog.qml` 增 `optionsFiles` 映射（id → `plugins/bar/options/`
  页面文件）；契约：keys ⊆ IDS、文件存在；无专属选项页的部件走通用卡。
- `BarWidgetPage.qml`：实例编辑页宿主——uid 定位条目、`value()/set()` facade
  （选项页存储盲写，全走 `page.*`）、通用卡（显隐 + lane 位置）+ Loader 载选项页。
  **不是 manifest 路由**：uid 参数化页面不进导航/搜索（登记边界；bar.modules.tray
  搜索锚迁移到 TrayOptions 页内）。
- 入口：chip 齿轮（`SortableMultiSelectField.configureRequested(entryKey)` →
  `BarComponentsCard` → `BarModulesSection` → `GeneralBarPage.openWidgetEditor`）。
- 退役：`BarModulesSection` 的 widget-scoped 组（Workspaces/Utility/Resources/Tray
  约 25 行）与 end4 `isUsed` 门（条目的选项随条目存在而存在）、
  `BarAppearanceSection` 的 divider 三行与 Clock dateFormat 段。
- 旧 `barShowValues`/`barShowNames` 数据面形状键与 `plugins/bar/quickpanel/` 目录已随
  部件清理移除，对应设置入口不再保留，不进轴表。

### 明确不迁（登记边界）

- **island\* 轴**：岛设置页独立架构（D3 搁置连带），待 D4e 处置；岛条目暂无轴。
- ~~`barWidgetStyles`（右键改色弹层，per-(mode,widget)）~~ **已随 D4c 处置**：折叠进
  当前 borderless 档的条目 overrides（uid 寻址，重复部件各配各的），per-mode 维度退役。
- 旧 `quickSettingsComponents`（quickpanel 域组件集合）已随 quickpanel 移除。
- ~~overflow/placement = D4d 材料~~ **已随 D4d 落地**：`overflowMode`/`overflowPriority`
  条目轴 + lane 溢出默认轴（见「行为与溢出（D4d）」节）；密度/多 bar = D4e 材料。

## 多 bar 存储 / 窗口 / 轴穿线（D4e e1–e3）

D4e 落地时单 bar 闸门解除。三段交付按引擎连贯性落地（e1 存储 → e2 窗口 →
e3 轴穿线）；设置面（WidgetsTab 列表式/barSelector/reset 感知）与岛接入、
密度/iconScale 属后续 e4–e6，本页届时增量。

### e1 存储解锁

- **模块化实现（零包袱收尾）**：`PersonalizationBar.js` 为稳定 facade，实现拆为
  `PersonalizationBarNormalize.js`（归一化/默认轴/单例去重）、`PersonalizationBarStore.js`（多 bar CRUD 与派生视图）、
  `PersonalizationBarLanes.js`（lane/capsuleGroup 稀疏写与覆盖）、`PersonalizationBarCodec.js`（`toJson`/`barSection*`/编解码）；
  纯数据选项与默认布局表位于 `PersonalizationOptions.js`；bar 样式/尺寸解算位于 `PersonalizationBarStyle.js`，
  配置深合并/保存/装载编排位于 `PersonalizationLifecycle.js`；`PersonalizationConfig` 在 `_modulesBound` 中一次性绑定三组模块，
  保留全部公开函数与属性 facade 并逐函数转发，外部调用方与 probe 无需改动。模块行为由 `tests/shell/bar/test_personalization_bar.py` 直接以 mock host 执行真实 JS 断言；
  `test_d4a`–`test_d4i`/`test_config_stores` 通过 `tests/shell/_pc.py` 同时读取模块与 QML 宿主源码；
  `test_personalization_bar_style.py`/`test_personalization_lifecycle.py` 覆盖样式解算与生命周期合并。
- `normalizeBarConfigs` 保留全部条目：id 去重（首个赢，无 id 条目按序生成
  确定性 id `default` / `bar<n>`），**单例（island）跨整个数组去重**——共享
  `usedSingletons` 桶依次传给每个条目的 lanes 归一化，第一个条目赢。
- 条目根新增 `enabled`（机械键，与 id/name 同级，非样式轴）；稀疏写只在
  `enabled === false` 时落键。**多条目时每个条目必须落盘**（纯净兄弟条目以
  `{id}` 持久化——丢弃它会删掉那条 bar）；单条且全默认整段消失（快照不破）。
- **uid 带 bar 域**：`widgetId@barId.zoneindex`，跨 bar 唯一；迁移/替换 lane
  重新生成（会话身份，不持久化）。
- `selectedBarId` 会话态（不持久化，"" = 首条，失效回退首条）：设置面编辑哪条；
  **窗口层实例化全部条目，选择只是编辑器概念**。
- 变更核心 `withBarConfig(barId, mutator)`（mutator 收到条目与整个数组——
  跨 bar 单例守卫要看见兄弟）；`withBarConfigs` 路由到 settings-facing 条目。
  存储 API：`addBarConfig`（生成空闲 id，默认 lanes 尊重单例归属）、
  `deleteBarConfig`（拒绝 factory 条目与最后一条）、`setBarEnabled`、
  `renameBarConfig`。
- 单例守卫全链覆盖：`setBarLayouts`/`setBarLaneEntries`/`addBarEntry`/
  `moveBarComponent` 的加路径都按 `singletonIdsInUse` 拒绝宿主外的第二个岛
  （顺带修掉旧洞：同 bar 他 lane 编辑器可加第二个岛，直到下次 reload 才去重）。
- `islandInLayout` 扫描整个数组（通知槽仲裁真值）。
- **无版本迁移**：schema 8 冻结，数组 schema
  早已就位。

### e2 窗口多实例

- `Bar.qml`：Scope 持签名/宿主模型/探针/装载序，8 个 IPC 目标收敛到 `host/BarIpc.qml`；**`Item{ Repeater }`**（Repeater 需要
  Item 父级才能物化 delegate——Scope 是非视觉 QObject，挂 Scope 下 count 有值但
  delegate 为 null，无任何错误日志，probe 实测）→ delegate Item（持 `barConfig`
  实时绑定 + `enabled` + 就绪位）→ **delegate 内声明**的 `Component`
  （delegate 局部 id 按声明作用域词法解析，声明在文档级会静默拿不到 `barHost`）
  → Item → Variants（该条目 screenList 的屏）→ LazyLoader → PanelWindow。
  每窗口根持 `barConfig`/`axes`（`BarDefaults.DEFAULTS` 兜底信号重建空隙）。
- **签名重建**：`barLayoutStateJson()`（id/enabled/position/screenList，横向先
  按 id 排序）变化才重建窗口；样式编辑经 barConfig 绑定热更新。
- 装载序：横向 bar 先 claim exclusive zone，纵向等
  `horizontalReady >= horizontalWanted`（dux ShellCore 语义）。
- 屏幕热插拔靠 Variants model 重算跟随；`screenVariants` 与 `barLoader` 过滤空名占位屏（QtWayland 在 DPMS/挂起窗口期生成的 `QScreen(name="")`），窗口树跨越 `GlobalStates.screenLocked` 保持存活（由 `ext-session-lock-v1` 遮蔽，避免 DPMS/挂起恢复后重建丢失）；`qs ipc call bar status` 提供窗口与屏幕诊断快照。**不搬** dux 恢复风暴机制（登记边界）。
- `Appearance.sizes` 厚度链（barThickness/barStyleBoost）与 fontScale（BarScale
  单例）保留 settings-facing 回退；原经 `Config.options` 消费的样式叶已随桥删除
  改读每窗 axes。

### e3 轴穿线与解算层

- `PersonalizationConfig`：`barStyleContextOf(axes)` + `resolvedBar*` /
  `barStyleContext` / `barWidgetOutline*` / `barSurfaceBorder*` 全部接受可选
  `axes` 尾参（缺省 = settings-facing 条目）——宿主与 BarGroup 传自己的。
- 内容宿主（BarContent 单宿主，D4g 起横竖两向共用）：`barConfig` 注入（默认绑定
  active 保证 probe/独立装载可用，窗口覆写）；`axes` 别名；lanes 视图直接读
  `barConfig.lanes.*`；`isMaterial/isMaterialHug/isPanel`、laneMargin、
  shellRadius、背景色、rowSpacing/laneSpacing、overflow 回退、`onRight` 全部走
  自己的 axes。**盲替换踩过的坑**：布尔取反后的字符串比较
  （`!position === "bottom"` 恒 false）必须写成 `position !== "bottom"`，否则圆角
  几何静默坏掉。
- BarGroup：`barAxes` 注入（12 个实例化点传 `root.axes`）；borderless/groupColor/
  isMaterial/cornerStyle 判定、capsule padding/color、描边全部走 `barAxes`。
- 部件级：`injectWidgetEntry` 顺手推 `widgetBar`（第二注入，D4a 协议扩展）；
  hoverPopouts 六消费者、StyledPopup 延迟与弹层锚定轴（barEdge/edgeMargin/
  cornerStyle）、LaneOverflowHost 转发全部按"自己的 bar 优先，缺省回退
  settings-facing"解析。
- **顺带修掉的既有 bug**（probe 撞出）：Workspaces 5 处 `elementMoveSmall`
  令牌在 Nyxuri Animations 阶梯不存在（end4 同名令牌 = expressiveFastSpatial =
  Nyxuri `elementMoveFast`，动画此前静默失效 + 运行时 TypeError）；DynamicIsland
  的 `Qt.callLater` 补宿主守卫（销毁竞态下不得碰服务）。门禁：`test_d1`
  新增「全库 `Appearance.animation.<token>` 必须落在 Animations.qml 令牌表」。

### D4e e4–e6 设置面、岛接入与叶级收口（2026-11-28）

- **e4 设置面与共享原子**：
  - `shell/ui/` 新增四件复用原子 `PreferenceGroup.qml`（自动识别 `isPreferenceRow` 可见子行打圆角，避免手动 `first`/`last` 漂移）、`PreferenceCollapsibleGroup.qml`（高度裁剪折叠容器，规避 Quickshell `ColumnLayout` 切换 `visible` 的零宽 bug）、`PreferenceControlledBy.qml`、`PreferenceVisualPicker.qml`（`edge` / `icon` 视觉选择卡），并为 `PreferenceHeader` 与输入原子（Toggle / Slider / Select / Input）统一补齐 `modified` / `showReset` / `resetRequested` 复位槽。
  - `BarManagerCard.qml` 在 `GeneralBarPage` 顶部管理 `barConfigs`（单选激活 `selectBar`、内联重命名、新增（上限 4）、启停切换、保护默认/末条不删、全停警示）。
  - 退役 `BarComponentsCard.qml` / `SortableMultiSelectField.qml` / `LayoutDragCoordinator.qml`（chip 卡），改用 `BarModulesSection.qml` 中的跨栏拖拽协调器 + 三栏 `BarLaneSection.qml` 列表编辑器（拖拽手柄、溢出模式折页、spacer 内联 `MaterialStepper`、行点进 `BarWidgetPage`、单部件开关/删除、`BarWidgetPickerPopup` 添加并守卫 `island` 单例）；`quickSettingsComponents` 独立收口在 `QuickSettingsListCard.qml`。
  - 部件选项页 schema 化评估结论：**保留 13 页手写 `options/*.qml`**，`Manifest`/`SchemaSettingsPage.qml` 的 5 型 `controls` 词表绑定 `PluginSettings` 且缺节标题、`visibleWhen`、hex 校验、`PreferenceAction`、`argv` 拆分与 `SettingsSearchAnchor`；改为在手写页内升级 `PreferenceGroup` 与复位槽。
- **e5 灵动岛迁入条目**：
  - `BarWidgetDefaults.DEFAULTS.island` 接管五项外形键（`satellite: "clock"`、`showAvatar: true`、`showMediaControls: false`、`visualizerStyle: "dots"`、`hideDate: false`）。
  - 岛外形轴只从 `[[bar.configs]]` 的 `island` 条目读取；`horizontalClock` 仍为独立配置节，旧平铺 `[island]` 键不迁移。
  - `DynamicIsland` 接收 `widgetEntry`/`widgetBar` 并暴露 `option(key)`；`DiIdle`（按 `laneHasWidget()` 判定本轨已有部件）与 `DiMedia` 改读条目覆盖；`options/IslandOptions.qml` 注册到 `BarWidgetCatalog`。
- **e6 `DensityPresets`、`iconScale` 与叶级清扫**：
  - `DensityPresets.js`（Fork & Trim 自 dux `DensityPresets.js`）提供 `compact` / `comfortable`（对齐 `BarDefaults.DEFAULTS` 基线）/ `spacious` 三档预设，作用域为当前选中 bar（`applyBarDensityPreset`）。
  - `BarDefaults.DEFAULTS` 新增 `iconScale: 1.0`；`BarScale.qml` 提供 `fontFor(widgetBar)` 与 `iconFor(widgetBar)`；`PersonalizationConfig` 提供 `resolvedBarHeight(axes)` / `resolvedVerticalBarWidth(axes)` / `barStyleBoostFor(axes)`，解耦设置态与每窗实况高度。
  - `Bar` / `BarContent` / `VerticalBarContent` / `BarGroup` / `BarGroupStylePopup` / `StyledPopup` / `LaneOverflowHost` 及全部 bar 部件叶组件收敛为消费各自 `widgetBar` / `barAxes`、`resolved*` 尺寸与 `BarScale.fontFor` / `BarScale.iconFor`，断开对全局 `Config.options.bar.bottom` / `vertical` / `cornerStyle` 的回源依赖。

### D4e e1–e3 证据

- probe `d4e` 节（store / signature / windows 三段）：双 bar 存储往返、
  uid 唯一、单例归属、跨 bar 守卫、per-entry 稀疏写、回环归一；签名只随路由
  变化；窗口场景 `two`（bottombar 自带 clock-only lanes，窗口各 1、内容按条目）、
  `off`（禁用条目窗口归零）、`clean`（复原单 bar）。scene 模式全绿。
- 契约测试 `tests/shell/bar/test_d4e_bar_config.py`（16 例）+ d4a–d4d 及
  bar_end4/shell_architecture 的钉随形态升级；全量 784 例绿。
- 实机待验：多 bar 排布手感、屏幕集合、双 bar 弹层锚定。

## 单宿主与轨（D4g）

> 竖置 = 轨（rail），不是转 90° 的横条（D-9）。同一组轴横竖同值；orientation
> 真相是 `axes.position`（left/right → 轨），不再有第二份竖向宿主。

- **单宿主**（2026-11-28 批一）：`VerticalBarContent.qml` 退役并回
  `BarContent.qml`——一份 lane 树经 `AxisContext`（dux 原件整抄剪裁，61 行：
  `edge`/`isVertical`/`primarySize`/`crossSize`）在行与轨两种方向下排版。
  `Bar.qml` 单挂载（`sourceComponent: barContent`），翻边不再重建内容：
  几何绑定轴条件化重算，部件经 `injectWidgetEntry` 注入的
  `Qt.binding(() => root.axis.isVertical)` 活体换轴（widgetEntry/widgetBar
  注入协议不变）。
- **显式几何铁律**（承 Bar.qml 翻边回归）：所有随轴翻转的位置绑定用
  x/y/width/height 显式表达式，禁止条件锚（QML 绑定产出 `undefined` 不清锚）。
  三个 lane 的行/列布局合并为单个 `GridLayout`：`columns: vertical ? 1 :
  lane.length + 1`，子项 `fillWidth`/`fillHeight` 轴翻转。
- **zone 即真相**：lane 内部 id 与宿主引擎沿用 left/middle/right 存储区名——
  轨上 left = 起点（top）、right = 终点（bottom）；溢出按钮六 id
  （`left/middle/rightOverflowHost(Material)`）双方向共用。probe 面横竖并集
  导出（`laneCenterX/Width` + `laneCenterY/Height`、`laneLeft/RightWidth` +
  `laneTop/BottomHeight`、`centerPillX/Y/Width/Height`），各方向探针读自己那组。
- **轨保留 end4 竖向行为**：island 作为 middle lane 成员在轨上装载紧凑面、
  竖向 spacing ladder（`resolvedBarSpacing(true, axes)`）、融合角/胶囊壳半径
  按「镜像面朝屏幕附着边」逐角轴分支（行：top/bottom，轨：left/right）。
  边缘滚动条在轨上零延展（轨向滚动动作归 D4h）。
- **部件能力目录**：设置面据此对轨禁用并说明，引擎零消费。
  - `ui/BarWidgetCatalog.qml` 每条目声明 `orientations`（横/竖支持）；竖向可用的
    再加 `verticalMode`，词表闭合 D-9 三语法（`stack` 沿轨重排/`rotate` ±90°/
    `iconPopup` 轨上图标面 + 弹层）。**缺 `verticalMode` = 无轨面判定**，无第四值。
  - 分类以目录声明为唯一真值（现行全部已注册部件均声明轨面）；历史逐部件审计
    清单不再复述，探针 `d4gCatalog` 做数据级断言（词表闭合 + 逐行 vertical⟺mode）。
  - 设置面三处消费 `supportsVertical()`（选中 bar 为轨时生效）：添加 picker
    禁用（block 图标 + 「竖向状态栏上暂不可用」）、`BarLaneSection` 在册行
    subtitle 追加说明、`BarWidgetPage` 实例页 capability 提示行；**不删除用户
    配置，装载不变**。
  - helper `supportsVertical(id)` / `verticalMode(id)` 纯函数读目录声明；
    probe `d4gCatalog` 节做数据级断言（分类判定 + 词表闭合 + 逐行
    vertical⟺mode 配对），设置面禁用手感归作者实机。
- **竖向岛紧凑面与 clock 轨面**：
  - **竖向岛**：撤销 end4 的轨上岛过滤——岛作为 middle lane 成员在轨上装载，
    pill 沿轨生长（宽 = 轨厚 `resolvedVerticalBarWidth`，高 = 活动面沿轨长度
    `railPillLength`），整胶囊 `min(w,h)/2`，宽/高动画各随己轴（`Behavior
    enabled` 门，禁条件锚）。四面 column 变体（dux `compactColumn` /
    `pillTarget(along, cross)` 血统；岛住 middle lane，用整胶囊代 dux 贴边角
    拆分）：idle = 头像上 / 时钟卫星（`ClockContent` vertical，edge =
    `axes.position`）中 / 状态图标列下，长度经 `idleRailContentLength` 回调
    上报（同 `idleTextContentWidth` 模式）；OSD = 图标上 + 数值下（dux
    `SystemLevelCompact` `verticalFace` 血统，无滑杆故无轨道）；媒体 = 封面上
    + 播放键下，文字/控制/频谱半边是行面专属（挂窗口增长基建）；会话 = 四动作
    竖排（`ActionDelegate` inline component 复用）；通知 = 图标紧凑面（文本面
    同窗口增长基建）；电池警报 = 图标 + 百分数。badges 行仍横面专属。
  - **clock 轨面升级**：caelestia `modules/bar/components/Clock.qml` Fork &
    Trim 换血 colDefault/colMaterial——单 `RailClockFace` inline component
    （`materialSkin` 分色），日期块（weekday/日/分隔线，`showDate` 轴门控）+
    HH/MM 逐行 TextMetrics 光学匹配（`fontFor` 血统：窄行最多 +5%、"11" 固定
    +15%）+ am/pm 行；dateFormat 长格式仍是行面专属。两处对原件的偏离如实
    登记：fit 阶段（轨厚是 28–64 轴，基号向最宽行收缩，原件内宽固定充裕）与
    像素缩放代替可变字体 width 轴（钟体可配置不保证 variable）。
  - 数据断言：`test_d4g_bar_config.py`（含 IslandRailFaceTest）与 probe
    `d4gCatalog`（分类 + 轨面实况，default 场景 middle=[island]）。
- **批四a（轨默认布局 + 仲裁收口，2026-11-28）**：
  - **轨默认集**（D-9，作者拍板裁剪版）：`defaultRailLayout*` 独立成表——
    起点（left zone）`[launcherButton, workspaces]`、middle `[island]`、
    终点（right zone）`[tray, capsuleGroup(volume, microphone, keyboardLayout,
    network, bluetooth, notificationHistory), powerButton]`。activeWindow 不进轨
    默认（悬停弹层半边未建，裸图标无信息量）。横排三表原样保留。
  - **单入口解析**：`defaultBarLayoutsFor(position)` 是「缺 lane 读默认」的唯一
    入口——load normalize（`normalizeConfigLanes` 增 `position` 参）、lane 复位
    （`resetBarLanes` 传条目 `axes.position`）、sparse 写入比较三方同源，不漂移。
  - **翻边活体语义**：`setBarPosition` 先判 `barLanesMatchOrientationDefaults`
    （lanes 等于**当前方向**默认 = 未定制），翻边后未定制条目随新方向重解析
    （top↔rail 活体换默认集），定制过的随人。新建 bar 默认仍 top。
  - **sparse 方向感知**（坑修复）：`sparseBarConfigEntry` 的 lane 比较基线改
    `defaultBarLayoutsFor(truth.axes.position)`——原实现拿横排 fallback 比较，
    零定制轨条目会整段落盘，破最小化写入。
  - **分层差分基线（2026-11-29）**：axes/name/enabled/lanes 的差分基线从纯
    工厂默认升为**有效下层**（工厂默认 ⊕ config.toml/conf.d 同 id 声明，经
    `ConfigService.declarativeSection` 读 `userBase`）——与 config-architecture.md
    第 1 节「仅保存与内置默认+用户层不同的键」契约对齐。此前实现与加载端
    `diffAgainstBase` 剪除互相打架：promote 后同值重拖/任意无关保存都会把
    已声明键重新发射进 overrides.toml。lane 声明区按区替换工厂种子，未声明
    区维持方向感知默认。
  - **落盘合并根因修复**（批四踩响的既有潜伏 bug）：`updateSections` 按键合并
    覆盖，而 `toJson` 对全默认段 `delete json.bar`——段「非默认→变默认」的那次
    保存清不掉 `rawConfig` 里上一轮的旧段，debounce 落盘写回瞬态（翻边
    top→rail→top 实测复现）。修法：`toJson` 保留空段对象，`ConfigService.saveNow`
    落盘前统一剔除空段——文件契约不变（全默认 `[bar]` 仍整段消失）。
  - **数组替换 × 声明基线发射的丢失修复（2026-12-12）**：`deepMerge` 对数组整值
    替换（config-architecture §2 契约），发射端却对**声明基线**做条目内稀疏差
    分——省略的 lane 区/轴键在覆盖合并后直接跌回工厂默认，promote 后第一次 GUI
    写入就蚀刻掉声明层专属定制（实机案例：island hideDate、capsule 成员与
    padding、powerButton 样式、media idleMode 蒸发，且随重载逐轮漂移）。修法：
    省略条件升为**数组级**（`normalizeBarConfigs` 重推导声明层、与真值全等才省
    `configs` 键），发射端基线改回**工厂差分**（对数组替换无损）；声明基线的
    `declaredAxes/declaredLanes/declaredName/keepPristine/declaredBarConfig`
    机器全部退役。上一条（2026-11-29）的发射端声明基线就此作废，其「promote
    后同值不重发射」意图由数组级重推导承接。
- **桥视图退役**：upstream-fork `Config.options` 桥随后整体删除（含
  `bar.bottom`/`.vertical`/`edge` 派生）；当前没有任何 `Config.options` 读取。
  `SystemIconSlot` tooltip 改读注入 `barAxes`，probe 舞台改读
  `PersonalizationConfig.barPosition`。
  - **岛仲裁收口**：`shell.qml` popup:notification 仲裁删竖排豁免——批三轨面
    岛已落地，`islandInLayout` 即岛独占槽（轨上 DiNotifs 走图标紧凑面）。
  - **probe `d4g.defaults` 节**：store 视图断言轨默认集/横排集双向读回 +
    toml 稀疏快照（`left\t0`/`top\t0`，lanes 键零写入）。
  - 机器证据：`test_d4g_bar_config.py` RailDefaultLayoutTest（轨默认表/单入口/
    sparse 方向感知/翻边重解析/仲裁无方向门/桥零残留）；tests/shell 全量
    827 例绿；会话 probe exit=0 全绿零 logErrors。遗留补账：批三岛轨钉
    （test_bar_runtime ×6）、D4f schema 钉（stamp 6→7）、D4f 词典清账
    （死键 ×4 + 缺失文案 ×13）一并修复。实机项归作者：翻边手感与轨默认观感。
- **批四b（避让让位基建 + 转角接合，2026-11-28）**：
  - **投影单例**（唯一让位真相）：`services/ScreenBarLayout.qml` + 纯库
    `commons/BarScreenLayout.js`（dux `LayoutResolver.js` Fork & Trim：岛/
    帧/哥特翼/行堆叠等 dux 特有分支全裁）。输入只取 barConfigs × 屏（配置
    真相，不读窗口实例），输出每屏每边 band 预留 + 逐 bar tuck insets；
    预留 = `BarGeometry.screenReservation`（`edgeMargin + exclusiveZone`，其中窗口绑定的 `BarGeometry.exclusiveZone` 只含 `thickness + boostExtra + innerMargin`，避免在 `wlr-layer-shell` 中把 `edgeMargin` 叠算两次），autoHide 条目
    预留 0（dux `reserves` 血统）。屏幕列表语义沿 D4e（空 = 全屏，无匹配
    回落全屏）。
  - **转角接合**（作者拍板，偏离 dux）：同角相遇按 configOrder 裁决——先建
    图者通长占角、贴屏装饰归它；后建图者让出共享沿轴端 = 对方 band 预留 +
    4px 接缝（dux `spacing ?? 4` 血统）。逐角独立裁决，双端可同时 tuck
    （两侧轨都早于横 bar 时横 bar 让两端）。tuck 走窗口 margins 叠加
    （`windowMargins` 逐轴相加），exclusiveZone 不变；内容随缩短的窗口
    自动重排，融合角/胶囊装饰随内容边缘走。
  - **消费面**：通知 popup（per-screen 每边预留 + 12 呼吸，裸角 16 基线）、
    两侧栏面板（同边轨吃 x 跨度，上下横 bar 吃 y 跨度——Overlay 不再压过
    Top 层 bar）。**登记边界**：启动器（全屏 overlay 居中内容）不让位不改
    （登记）；dock 角接合不做（dock 不在 barConfigs，resolver 可扩）；通知
    只避 top/right（窄屏左轨重叠登记）；quickpanel 目录与旧按钮已移除，部件对
    `barPosition` 的读取统一归后续部件轴收口。
  - **桥键全退**：`Config.options.bar` 的 `edge`/`bottom`/`vertical` 三派生
    视图退役——StyledPopup 七实例全部由宿主 widget 注入 `widgetBar`（逐点
    核实），不可达 fallback 删除；通知 popup 迁投影；SystemIconSlot tooltip
    读注入 `barAxes`（批四a）。
  - **probe `d4g.avoid` 节**：配置侧三幕（solo 基线 41/0 → 后建轨 tuck
    top=45=topBand+4、top 零 tuck → autoHide 轨预留归零且 tuck 随塌 → 反序
    轨先建、后建 top bar tuck left=45）；窗口侧钉 margins 绑定
    （top = sideMargin + tuck，逐轴）+ 高度上界（session probe 与作者
    live shell 同屏，窗口高吸收环境 zone，不做精确断言——weston 沙箱可
    精确复验）。
  - 机器证据：`test_d4g_bar_config.py` CornerJunctionTest（fork 头/configOrder
    裁决/单源投影/margins 合并/消费面/桥零残留/probe 钉）；tests/shell 全量
    834 例绿；会话 probe exit=0 全绿零 logErrors。实机项归作者：双 bar 转角
    观感与接缝、通知/侧栏让位手感、autoHide 往返下的让位节奏。

## 行为补遗（D4h）

D4d 七轴之外的调研补件，2026-11-28 落地。**每个默认值 = D4h 前现行行为**，全新键、
schema 8 冻结（无版本链）。四个轴全部落在 `[[bar.configs]]` 条目上，
多 bar 各配各的。

### 轴表（`BarDefaults.DEFAULTS` 增量）

| 轴 | 默认 | 语义 |
| --- | --- | --- |
| `autoHideSmart` | false | 智能隐藏（noctalia `smart_auto_hide` 语义）：本输出活跃工作区有窗→入 autoHide 通道（边缘条揭示），无窗→常驻+占位。`autoHideEnabled = autoHide \|\| fullscreenAutoHide \|\| (smart && workspaceHasWindows)`，完全复用既有 hideHold/掩码/边缘条机器；数据面 `CompositorDriver.activeWorkspaceForOutput` + `windowsForWorkspace`（wallpaper 服务同型消费）。无驱动环境（探针）读作常驻。设置面一个三态分段控件（关/开/智能）经 `setBarAutoHideMode` 写两键 |
| `pushWindows` | false | 隐藏时占位：bar 显出期间保留 exclusiveZone（reservationShow/HideTimer 往返，D4d 既有机器）。原 `Config` 桥同名内部键升格为条目轴 |
| `superReveal` | false | 按住 Super 显出：Bar.qml `superShow` + Workspaces 图标演示面（`superPressAndHeld`）双消费者都读所在 bar 的条目轴。原桥 `showWhenPressingSuper.enable` 升格；delay 100ms 降为共享常量 `BarDefaults.SUPER_REVEAL_DELAY_MS`；`GlobalStates.superDown` 由 `SuperKeyService`（按 `[compositor].capabilities` 的 `super-key-a11y` 门控；niri 声明）或 `super-key` IPC（Umbriel/未声明能力的外部）生产，见下节 |
| `peekOnWorkspaceSwitch` | false | 切工作区 peek：本输出活跃工作区切换→80ms 去抖→450ms 停留（常量 `PEEK_DEBOUNCE_MS`/`PEEK_STAY_MS`，一套节奏不设轴）。`peekShow` 接进 `mustShow` 链（复用 reveal 机器，无第二套滑出实现）；有效→有效的 id 转换才算切换（驱动连接/开关翻转不触发）；设置面仅在自动隐藏开启时可见 |

### 轨滚动区（D-9 对照）

BarContent 两条滚轴区方向感知：行=中道两侧竖条（现状不变），轨=沿轨的上半/下半
（zone 即真相——start 半区吃 start 动作、end 半区吃 end 动作，**同一组轴横竖同值**，
按中道几何旋转，非字面对半）。动作沿用 `leftScrollAction`/`rightScrollAction`，
词表 brightness/volume/workspace/none + OSD + ScrollHint 全套复用，零新键。
ScrollHint 增 top/bottom 侧语义（贴中缝两端；箭头本就上下竖排）。clickThrough 下
与行侧滚轴同规失效（D4d 既有登记边界）。

### 桥收敛与登记边界

- **`Config.qml` 兼容桥已整体删除（零包袱清理）**：`deadPixelWorkaround`（恒
  false）、`battery.low`（20）、`resources.updateInterval`（1000）、
  `bar.m3.gapsOut`（5，已是 `BarDefaults.deriveStyle` 默认值）、
  `dock.monochromeIcons`（恒 false，连带死 Loader/Desaturate/ColorOverlay 删除）、
  `bar.autoHide.hoverRegionWidth`（2，收敛为 `Bar.qml` 的 `edgeHoverWidth`）与
  `bar.keyboardIndicators.*`（直读 `PersonalizationConfig`）均不再经桥读取。
  `pushWindows`/`showWhenPressingSuper` QtObject 形状退役（vendor 参考树不在运行时）。
- 设置面 Behavior 组：三态 picker 替换 Autohide toggle，五行（延迟/严格/占位/Super/
  peek）仅 mode≠off 可见——默认视图不增行；搜索锚 `bar.behavior.autohide` 登记 manifest。
- **Held-Super 生产者（`superReveal`）**：
  - **能力门控（`super-key-a11y`）**：`services/SuperKeyService.qml` 以
    `CompositorDriver.hasCapability("super-key-a11y")` 判断当前会话合成器是否声明该能力
    （`[compositor].capabilities`，niri 声明，umbriel/mango 不声明；`CompositorDriver.capabilities`
    读自 `PluginRegistry.compositorPlugins` 选中行），不再按方言名判断。
  - **Niri（full session）**：声明 `super-key-a11y` 后，`SuperKeyService` 启动
    `scripts/system/super-key-watch.py`，订阅
    `org.freedesktop.a11y.Manager`（`org.freedesktop.a11y.KeyboardMonitor.WatchKeyboard`），
    把物理 `Super_L`/`Super_R` 的按下/松开映射为 `GlobalStates.superDown` 的
    `true/false`。`WatchKeyboard` 只监听、不 grab；watcher 不保存/记录其它按键，
    且仅在至少一条 bar 的 `superReveal` 为 `true` 时启动（关闭设置即停止监听）。
    Niri 需以完整会话启动（`niri-session` 或显示管理器；a11y manager 自 25.08 起提供；
    nested/plain TTY 默认不暴露，可用 Niri debug 选项
    `debug { dbus-interfaces-in-non-session-instances }` 显式开启）；无服务时 watcher
    静默待机并周期重试，不报错、不改变 Niri 26.04 可解析的配置语法（未添加
    press/release 绑定）。watcher 需要 `python-gobject`（Gio）。
  - **未声明能力的合成器（Umbriel / 第三方 / 外部）**：`shell-action.sh super-down|super-up` →
    `nyxuri-shell --action` → `qs ipc call super-key down|up` →
    `GlobalStates.superDown`。Umbriel `binds.toml` 直接绑定物理 `Super_L`/`Super_R`
    （`action` + `release` 两相）：Umbriel 裸 `Mod` 只有 release 相位，且 wlroots 在
    修饰键的 key 事件之后才更新 modifier state，故不能写成 `Super+Super_L`；直接
    匹配键名可在按下/松开各触发一次。绑定消费该键事件，但 Umbriel 仍向客户端转发
    Super 修饰状态，`Mod+...` 与应用的 Super 修饰快捷键保持可用。Noctalia 作为
    活动外壳时这两个动作显式 no-op。
  - 手动/探针入口：`qs -p <shell> ipc call super-key down|up|state`；
    `tests/shell/bar/test_bar_runtime.py` 的 `d4h.windows.super{Held,Released}` 做运行态门禁。
- 登记边界：`ScreenBarLayout` 避让投影是静态配置投影，smart 隐藏（有窗）期间侧栏/
  通知仍按 band 让位——让位跟随轴、不跟随实况可见性，宁多让不让不足；实况级让位
  挂窗口增长基建（D5）。peek 的实窗证据由探针直驱 `noteWorkspaceSwitch()`（容器无
  合成器工作区事件）；工作区事件驱动的实况归作者实机验收。


## 证据

- **契约测试**：`tests/shell/bar/test_bar_v5_overhaul.py`、`tests/shell/bar/test_d4a_bar_config.py`、`tests/shell/bar/test_d4g_bar_config.py`、`tests/shell/bar/test_personalization_bar.py`、`tests/shell/bar/test_personalization_bar_style.py`、`tests/shell/bar/test_bar_layout_engine.py`、`tests/shell/bar/test_bar_media_filter.py`、`tests/shell/bar/test_bar_widget_wiring_567.py`、`tests/shell/bar/test_residual_bar_island.py`、`tests/shell/bar/test_super_key_reveal.py`、`tests/shell/bar/test_super_key_watch.py`（含 mock a11y D-Bus 服务集成）。
- **运行态探针**：`shell/scripts/dev/probe-bar.sh --json` 在 headless Wayland 会话（Sway/Weston）内覆盖六样式、自隐藏 lane、tray SNI、island OSD、键盘 OSD 与设置 sweep（`b97` 背景/分隔/编号/屏幕过滤/自动隐藏、`d4a`–`d4h` 含 probe shim `superDown`/`superUp` → `superShow` 显露、`b96`、`v8Decoupled`）；`tests/shell/bar/test_bar_runtime.py` 是门禁，要求 `ok=true`、`logErrors=[]`。
- **测试入口**：定向跑对应 `test_*.py`，或全量 `python3 -m unittest discover -s tests/shell -t .`；无合成器环境按契约 skip，不把 skip 当通过。
- **设置页与实测边界**：探针只证明装载/几何/设置往返；六档外观与设置交互的最终观感仍以作者实机验收为准。
