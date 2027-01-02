# Nyxuri Shell 五层架构与依赖边界

本页规定 Nyxuri Shell 各层的职责、文件归属、导入规则和副作用边界。R4-C-05/06 移除了 `native/` 和 CMake 构建链；当前为五层结构：`shell.qml` 宿主根（纯装配与生命周期协调）+ `commons/` + `ui/` + `services/` + `plugins/`。早期的 `app/`、`units/`、`shared/`、`modules/`、`native/` 均已退出；插件代码与 `manifest.toml` 放在同一目录，内核 registry 以目录名派生 `shell.<domain>` id。

---

## 1. 五层分工总则

```
┌─────────────────────────────────────────────────────────────┐
│                 shell.qml（宿主根 / 装配入口）               │
│  微内核宿主：SlotHost 装载与仲裁 · 核心 IPC · 全局快捷键意图   │
│  · 生命周期协调；单例与宿主能力面归 services/                │
└──────────────┬───────────────────────────────┬──────────────┘
               │ 依赖注入 / 动作派发            │
┌──────────────▼──────────────┐ ┌──────────────▼──────────────┐
│     plugins/<domain_a>/     │ │     plugins/<domain_b>/     │
│  manifest.toml + 功能域视图  │ │  manifest.toml + 功能域视图  │
│       与专属 Backend        │ │       与专属 Backend        │
└──────────────┬──────────────┘ └──────────────┬──────────────┘
               │                               │
               └───────────────┬───────────────┘
                               │ 仅依赖纯组件 / 代币 / 服务单例
┌──────────────────────────────▼──────────────────────────────┐
│        commons/ 与 ui/（纯展示）    +    services/（服务层）   │
│  commons/：设计代币、纯算法 JS、i18n、纯展示系统卡片 (cards/)  │
│  ui/：平面原子控件库 + shapes/                                │
│  services/：域服务、配置存储、宿主能力面与跨单元渲染边 (cards/) │
│  【commons/ui：零外部服务、零进程、零文件IO、零网络】           │
└─────────────────────────────────────────────────────────────┘
```

---

## 2. 分层契约与 Import 白名单

| 层级 | 路径 | 核心职责 | 允许 Import | 严禁行为 / 副作用 |
|---|---|---|---|---|
| **宿主根** | `shell/shell.qml` | 纯装配与生命周期协调：微内核宿主骨架、`SlotHost` 装载、核心 IPC 端点、全局快捷键意图；`Paths`/`WidgetState`/`ActionGateway` 等单例与宿主能力面归 `services/` | Qt 原语、`Quickshell`、`qs.commons.*`、`qs.ui`、`qs.services`、按需装配的 `qs.plugins.*` 插件 Host | 禁止在展示组件中写死命令或业务逻辑；禁止绕过 `ActionGateway` 随意执行外部进程（唯一豁免：`plugins/niri/Driver.qml` 与 `plugins/umbriel/Driver.qml` 为各自合成器 argv 的真相地）；非活动合成器驱动插件严禁实例化或建立 IPC 连接 |
| **services** | `shell/services/` | 服务层：域服务与配置存储（`ConfigService`、`SessionState`、`ThemeService`、`NotificationService`、`PersonalizationConfig`、`UiPreferences` 等）、宿主能力面（`Paths`、`WidgetState`（role 状态/屏幕查询/`sidebarPopupInhibited`）、`ActionGateway`（能力面、`unitProtected` 锁屏保护、`requestHostSettings`）、`HotCorners`、`IdleInhibitorSurface`、`FilePickerWindow`、`ShortcutMap`、`WallpaperImageViewport`、`ZenPaletteRenderer`、`BarClickActions`/`BarWidgetRegistry`、`PluginHostContract`、`PluginScanProtocol`/`PluginActionHandlers`、`ServiceHealth`/`ServiceHealthPolicy` 服务监督、`SidebarPolicy` 扩展角色同步）、schema 默认值（`config/PluginSettingsDefaults.js`）、跨单元服务态渲染边（`services/cards/`：`SystemCardContent`、`SystemWeatherCard`、`SystemBatteryTank`、`SystemClockCard`、`SidebarCookieClock`）与按 `[compositor].capabilities` 门控的 held-Super 生产者（`SuperKeyService`：声明 `super-key-a11y` 时监听 a11y keyboard monitor，否则走 `super-key` IPC 通道） | Qt 原语、`Quickshell`、`qs.commons.*`、`qs.ui`、`qs.services`（同层） | 副作用必须有 owner 登记与显式销毁；展示组件不得下沉为服务；不得反向 import `qs.plugins.*`；不得按插件文件路径装载组件；第三方冲突校验与 bar widget 元数据只经 `PluginRegistry` 数据面 |
| **plugins** | `shell/plugins/<domain>/`（`manifest.toml` + 代码同目录） | 12 个功能插件 + 2 个按会话互斥挂载的合成器驱动插件（`niri` / `umbriel`，`[compositor].session` 规则由 `CompositorSession` 解析）：`bar`, `clipboard`, `desktopcards`, `dock`, `launcher`（含 `LauncherState` 外部拖拽单例）, `lock`, `niri`, `notifications`, `power`（`IdleBackend.settingsRouteId`）, `regionselector`, `settings`, `sidebars`（`SidebarHostWindow` 表驱动角色组件）, `umbriel`, `wallpaper`（`desktopwidgets` 已外迁至 [nyxuri-plugins](https://github.com/ech678/nyxuri-plugins)）；第三方可增补 `kinds=["bar-widget"]` 或 `category="compositor"` 插件 | Qt 原语、`Quickshell`、`qs.commons.*`、`qs.ui`、`qs.services`、同域相对路径 `./*`（禁止 `qs.plugins.<自有>` 自引用与跨域路径）；`bar-widget` 贡献由宿主以 `file://` 装载 | **严禁横向私自跨域导入或动态装载**（`import qs.plugins.<other>`、跨域相对 import、`Qt.resolvedUrl`/`Loader.source` 指向他域均违反 ARCH001/ARCH002）；跨域桌面意图必须路由至 `ActionGateway`（`[[actions]]` 或 `registerIntentHandler`）；插件开关真相在 ledger，Shell 只投影（plugin-model §6）；第三方 route/alias/action/id、handler target 冲突由 Host Contract 安装期+运行期拒绝；第三方 action 必须由自身静态可证 handler 承接 |
| **commons / ui** | `shell/commons/`、`shell/ui/` | 纯净原子复用层：`ui/`（原子按钮/卡片/滑动条/指示器等平面控件 + `shapes/` 具名模块桩）、`commons/`（设计代币与字体 token、数学/时间/格式化/TOML 解析纯算法 JS、纯 QML/JS 国际化单例与内存字典 `i18n/`、纯展示系统卡片 `cards/`） | Qt 原语、`Quickshell`（仅 `Singleton`/屏幕枚举等纯类型；`Quickshell.Wayland` 与 `Quickshell.Services.Notifications` 仅 `ui/CompositorBlurRegion.qml`、`ui/NotificationVisual.qml` 两个显式渲染例外）、`M3Shapes`（vendored 纯几何模块）、`qs.commons`、`qs.ui`、`qs.commons.i18n`、`qs.commons.cards` | **绝对零副作用**：严禁 `import qs.app`、`import qs.services`、`import qs.plugins.*`、`Quickshell.Io`、`Process`、`FileView`、`Socket`、`Quickshell.env`、`XMLHttpRequest`、文件写操作或 DBus 发送；纯展示卡片不得裸引用服务单例（由 `services/cards/` 注入） |
| *(已退役)* | `shell/app/`、`shell/modules/`、`shell/native/`、`shell/shared/`、`shell/units/` | `app/` 纯装配层已物理删除，宿主装配归 `shell.qml`；`modules/` 于 KM4.5 整体正名为 `units/`（后随 S0-1 改 `plugins/`）；`native/` 于 R4-C-05 彻底物理删除；`shared/` 与 `units/` 于 S0-1 五件套迁移消解为 `commons/`、`ui/`、`services/` 与 `plugins/` | - | 全库严禁任何 `import qs.app`、`import qs.modules.*`、`import Clavis.*`、`qs.shared.*` 与 `qs.units.*` 导入 |

**支撑代码归宿（KM4.5 裁决，S0-1/P2 路径对位）**：插件之外的复用代码不设额外的层——宿主能力面归 `services/`（`Paths`/`WidgetState`/`ActionGateway`、`HotCorners.qml`、`FilePickerWindow.qml`、`IdleInhibitorSurface.qml`、`ShortcutMap.qml`、`WallpaperImageViewport.qml`、`ZenPaletteRenderer.qml`、`BarWidgetRegistry.qml`、`PluginHostContract.js` 同类；S0-3a 起设置搜索契约面同列——`SettingsSearchAnchor` 原子 + `SettingsSearch` 状态机 + `PluginSettings` schema 值存储 + `PluginSettingsDefaults.js` 单一默认来源；P2 起跨域能力如 `MediaPalette.qml`、`SystemCardDragSession.qml`、`NotificationContent.qml` 归入服务层统一供给）；单消费者组件并入唯一消费插件（`sidebars/quicksettings/`、`wallpaper/WallpaperColorPicker.qml` 由 `wallpaperHost.openColorPicker` 暴露；launcher 外部拖拽状态收在 `plugins/launcher/LauncherState.qml`）；跨插件纯展示卡片归 `commons/cards/`（布局几何 JS、cookieclock 指针组、日历/存储/网络/可视化卡与 `SystemCardDragState.js` 等）；跨域通用无副作用算法提取至 `commons/`（`SpotlightCommands.js`、`SpotlightAppOrder.js`、`SpotlightSearch.js`、`WallpaperSource.js`、`CompositorSession.js`，后者同时提供 `resolve` 与 `label`）；sidebar 角色/视图/组件键/关闭行为/弹窗抑制唯一表住 `commons/SidebarPolicy.js`（`WidgetState`/`ActionGateway`/`SidebarHostWindow`/页面/`SchemaDefs` 全部消费，`SidebarHostWindow` 以 `roleComponents` 表 + `Repeater`/`Loader` 实例化并按 role 注入 `roleId`）；凡直读服务单例的 UI 渲染件归 `services/` 并以 `services/cards/` 成组（KM4.6 起：`SystemCardContent`、`SystemWeatherCard`、`SystemBatteryTank`、`SystemClockCard`、`SidebarCookieClock`——S0-1 随旧 `app/cards` 消解迁入，`NetworkInterfaceHistoryService` 在列）；**域设置页归域插件**（S0-3a：页面文件与 `[[settings]]` 路由同住 `plugins/<domain>/`，聚合窗经注册表 `sourceUrl` 跨插件装载）；插件自有 shader 归 `plugins/<domain>/shaders/`（frag 源 + qsb 产物同迁，`compile-shaders.sh` 全量重编 plugins + services 全部已提交 qsb，归 `scripts/dev/`），宿主能力面 shader 随组件归 `services/shaders/`（`frag/zen-palette.frag` + `qsb/zen-palette.frag.qsb`）；`assets/`、`fallback/`、`packaging/` 已于 KM4.6 处决（M3Shapes 具名模块桩迁 `ui/shapes/M3Shapes/`，lottieqt 死桩删除，第三方许可证折入 `LICENSE` 第三方附录，独立发行管线退役）；扩展作者接入清单见 [extending](extending.md)。

**大文件模块化边界（零包袱收尾，2026-12）**：巨型业务文件只把**纯计算/状态机数学**下沉为 `.pragma library` 模块，QML 宿主保留原有公开函数与属性 facade，外部调用方（设置页、bar 部件、probe、IPC）零改动；模块行为由 Node 行为测试直接执行真实 JS 断言，QML 侧只做装配与信号转发：

- `services/personalization/`：`PersonalizationBar.js` 收敛为稳定 facade；`PersonalizationBarNormalize.js`（`barConfigs` 归一化/默认轴/单例去重）、`PersonalizationBarStore.js`（多 bar 存储 CRUD 与派生视图）、`PersonalizationBarLanes.js`（lane/capsuleGroup 稀疏写与覆盖修改）、`PersonalizationBarCodec.js`（`toJson`/`barSection*`/`loadFromObject` 编解码）；`PersonalizationBarStyle.js`：bar 样式/尺寸/边框/颜色解算（`barStyleBoostFor`、`resolvedBar*`、`barWidgetOutline*`、`barSurfaceBorder*`）；`PersonalizationLifecycle.js`：`mergeDirty` 深合并、`save` 延迟/即时写、`finishLoad` 装载编排；`PersonalizationOptions.js`：纯数据选项/默认布局表（QML 侧经 `_localizedOptions` 做 i18n）；`PersonalizationConfig.qml` 在 `_modulesBound` 中一次性绑定三组模块并保留配置属性、保存/回退/调色盘生命周期；`Appearance.barStyleBoost` 的 `Binding` 显式依赖 `_modulesBound`，避免 QML 惰性求值顺序在模块绑定前触发样式解算。
- `services/NetworkMath.js` / `services/SystemMonitorMath.js` / `services/FilePickerMath.js` / `services/ShortcutMapLayout.js`：图标分级、设备/配置描述符、IPv4/DNS/UTF-8 校验、历史序列与 GPU 解析、快照校验/提交、路径与面包屑编码、快捷键映射的整列几何/分栏装箱/键位行预算/翻页位置；QML 中测试直接抽取的 `_ipv4ToUint`/`_uintToIpv4`、`allocateConsumerId`/`_readSwapMeminfo` 留在宿主以保持契约不变。
- `services/ClipboardState.js` + `services/ClipboardHistory.js` + `services/ClipboardProbe.js` + `services/ClipboardActions.js` + `plugins/clipboard/ClipboardView.js` + `ClipboardKeys.js`（配合既有的 `ClipboardParser.js`）：错误码本地化映射、历史上限/状态编解码、pin 匹配、粘贴快捷键矩阵、过滤/搜索/分类计数/索引/布局循环、覆盖/菜单/搜索/分类/notes-mode 优先级的**纯键控决策表**（QML 只做事件接线与动作派发；菜单/焦点视图状态仍在 QML）；`ClipboardService.qml` 保留公共 API、watcher 重试/编排与命令构造，`ClipboardProcesses.qml` 收敛 10 个 Process 与看门狗定时器，`ClipboardWindow.qml` 只保留窗口/焦点/键控/过滤/布局接线，视图拆为 `ClipboardHeaderBar`/`ClipboardCategoryBar`/`ClipboardEntryList`/`ClipboardEmptyState`/`ClipboardQuickPreview`/`ClipboardActionMenu`/`ClipboardActionToast`/`ClipboardUndoSnackbar`（旧 `ClipboardMasonryView` 等四件继续承载 masonry 卡面）。
- `services/weather/WeatherMath.js` + `WeatherCode.js` + `WeatherData.js` + `WeatherCache.js` + `WeatherLocation.js` + `WeatherSchedule.js`：天气代码语义、逐小时/逐日/空气质量映射、缓存编解码与坐标守卫、手动机位/城市合并/地理编码与 IP 定位归一化、轮询抖动与重试退避；`WeatherBackend.qml` 保留网络请求、租约、刷新调度与缓存恢复。`plugins/sidebars/dashboard/weather/` 的 `WeatherBackground.qml` 通过 `WeatherSceneMath.js`（含 `scenePalette()`）与 `WeatherSceneRenderer.js`（Canvas 绘制）分层，顶层面板拆为 `WeatherSceneBackdrop`/`WeatherHeader`/`WeatherCurrentSummary`/`WeatherDetailsGrid`/`WeatherForecastTabsHeader`/`DailyForecastTrendChart`；`WeatherViewMath.js` 保留格式化与语义映射。
- `plugins/bar/`：`Bar.qml` 保留 Scope 签名、宿主模型/探针与窗口装载序，8 个 IPC 目标收敛到 `host/BarIpc.qml`；`host/BarContent.qml` 保留 lane 树与溢出状态机，纯测量/求解/应用计算下沉 `common/BarOverflow.js`；`island/DynamicIsland.qml` 通过 `island/IslandModel.js` 收敛 provider 仲裁/OSD/电池/录制视图纯逻辑；`settings/BarWidgetPage.qml` 的 Style & Appearance 块拆为 `settings/BarWidgetStyleSection.qml`。公共 `common/BarLayoutEngine.js` + `BarModel.js` 仍承载过滤/溢出测量/胶囊黑名单/滚轮映射与窗口/探针模型。
- `plugins/settings/` 与 `services/FilePickerWindow.qml`：`PluginsPage.qml` 收敛为组合根（状态/标签/挂载/契约面），分区与行拆为 `PluginsInstalledSection`/`PluginsBrowseSection`/`PluginsManualInstallSection`/`PluginsReposSection` 与 `PluginBuiltinRow`/`PluginThirdPartyRow`/`PluginCatalogCard`/`PluginRepoRow`；`ThemePage.qml` 拆为 `ThemeColorSchemeSection`/`ThemeMotionSection`/`ThemeTransparencySection`/`ThemeSurfacesSection`/`ThemeSystemAppearanceSection`/`ThemeFontsSection`/`ThemeTemplatesTab`；`FilePickerWindow.qml` 保留 API/焦点/目录模型/网格委托，拆出 `FilePickerPlacesSidebar`/`FilePickerPathBar`/`FilePickerActionBar`/`FilePickerToolButton`。
- `plugins/bar/common/BarLayoutEngine.js` + `plugins/bar/common/BarModel.js`：bar 过滤/溢出测量/胶囊黑名单/滚轮映射，窗口 horizontalWanted/屏幕快照/探针报告的纯模型；`plugins/sidebars/dashboard/weather/WeatherSceneMath.js`：天气背景分类、流星/落叶/雪花/雨滴/闪电状态工厂、云带剖面与贝塞尔采样几何；`plugins/sidebars/dashboard/weather/WeatherViewMath.js`：天气视图格式化、UV/风/方向/能见度/AQI/降水语义；`plugins/settings/PluginsPageMath.js`：目录过滤、分类聚合、来源副标题与时间格式；`plugins/settings/TemplateGridSectionMath.js`：模板 id 派生、短路径、分类标签、启用/渲染态、tooltip 与副标题；`plugins/wallpaper/BezierCurveMath.js`：贝塞尔曲线归一化/边界/单调/约束求解/文本解析。

行为测试入口：`tests/shell/bar/test_personalization_bar.py`（含 Node mock host 直接跑 CRUD/稀疏写/编解码）、`test_personalization_bar_style.py`、`test_personalization_lifecycle.py`、`test_bar_model.py`、`test_bar_layout_engine.py`、`test_clipboard_keys.py`、`test_network_math.py`、`test_system_monitor_math.py`、`test_file_picker_math.py`、`test_clipboard_view.py`、`test_clipboard_state.py`、`test_clipboard_service_helpers.py`、`test_clipboard_structure.py`、`test_weather_data.py`、`test_weather_scene_math.py`、`test_weather_scene_renderer.py`、`test_weather_location.py`、`test_weather_view_math.py`、`test_plugins_page_math.py`、`test_template_grid_math.py`、`test_bezier_curve_math.py`；QML 静态契约测试通过 `tests/shell/_pc.py` 与 `tests/shell/_clipboard.py` 读取模块源码，避免断言随实现搬移而失效。

---

## 3. 插件详细矩阵与所有者

| 单元 | 目录 | 职责与内聚内容 | 外部依赖输入 | 对外意图输出 |
|---|---|---|---|---|
| **bar** | `plugins/bar/`（根 `Bar.qml`/`GeneralBarPage.qml` + `common/`、`host/`、`widgets/`、`settings/`、`island/`、`options/`） | 桌面状态栏、托盘（内聚 `TrayService`）、工作区指示、时钟、状态条快捷设置、部件池；岛 `plugins/bar/island/`（B1 起为 bar 的布局部件，门控 `islandInLayout`；idle 卫星由 `islandSatellite` 选择，OSD 由岛内服务观察者发布）；内建 widget 走 4 个静态注册点，第三方 `bar-widget` 插件经 `BarWidgetRegistry` 合并装载 | `Quickshell.screens`、`Workspaces`、`ThemeService`、`MediaService`、`NotificationService`、`WidgetState`、`VolumeService`、`BrightnessService`、`KeyboardIndicators`、`MediaPalette`、`BarWidgetRegistry` | 触发面板展开、窗口切换、媒体控制、快速操作、OSD 展示 |
| **clipboard** | `plugins/clipboard/` | 剪贴板历史浮层（`ClipboardHost`/`ClipboardWindow` + `ClipboardService`/`ClipboardProcesses` + `ClipboardKeys.js`） | `ClipboardService`、`ActionGateway` | 打开/关闭历史面板、粘贴条目 |
| **dock** | `plugins/dock/` | 应用停靠栏、常驻应用、活动窗口指示 | `DockService`、`ApplicationService` | 启动应用、激活/最小化窗口 |
| **launcher** | `plugins/launcher/` | Spotlight 聚焦启动器、专属检索与工具（内聚 `FileSearchService`、`SpotlightSearchService`、外部拖拽状态单例 `LauncherState`；`SpotlightToolService` 已退役） | `ApplicationService`、`SearchCatalog`、`ActionGateway` | `ActionGateway.execute(args, "launcher")`、`LauncherState.externalDragActive` |
| **settings** | `plugins/settings/` | 设置聚合窗（S0-3a 起降级为聚合 panel 插件）：双轨窗壳（default / dashboard）+ 宿主级页面（account / theme / network / connected-devices / language-region / shortcuts / shell / about，内聚 `ShellControlService`（控制面采样；脱敏诊断与宿主机诊断 I/O 归 `services/shell/ShellDiagnosticsService.qml`，保留兼容委托））+ schema 通用渲染页；域设置页随各域插件 | `PersonalizationConfig`、`CompositorDriver`、`UiPreferences`、`SettingsSearch`、`PluginSettings`、`ActionGateway`、`ShellDiagnosticsService` | 更新用户配置、重启服务、按门控采样 Shell 自身占用 |
| **sidebars** | `plugins/sidebars/` | 侧边栏（Dashboard、QuickSettings 托板与开关配置、内聚 `TimerService`、`InfoDrawerState`；`TodoService` 在 `services/`）；角色/视图/别名/默认值/组件键/关闭行为/弹窗抑制唯一表 `commons/SidebarPolicy.js`，`WidgetState` 通用 role 状态 + 屏幕查询 + `sidebarPopupInhibited` + 兼容只读属性；`SidebarHostWindow` 以 `roleComponents` 表驱动实例化/关闭/互斥/遮罩，Dashboard/QuickSettings 组件经 `roleId` 注入复用，QuickSettings 子视图映射用 `subViewComponents` 表 | `WidgetState`、`SystemStatusService`、`DesktopPresentationService`、`SidebarPolicy` | 切换视图、系统快捷开关 |
| **notifications** | `plugins/notifications/` | 通知弹窗宿主（PopupHost）、通知卡片视图（消费 `services/NotificationContent.qml`） | `NotificationService`（弹窗抑制读 `WidgetState.sidebarPopupInhibited`） | 点击通知动作、关闭通知 |
| **lock** | `plugins/lock/` | 锁屏界面、PAM/认证交互（动态装载壁纸视口） | `WlSessionLock`、`ActionGateway` | 解锁会话、密码校验 |
| **wallpaper** | `plugins/wallpaper/` | 壁纸背景渲染、视差场景与调色盘提取（内聚 `WallpaperService`、`WallpaperSceneService`、`WallpaperPaletteSession`、`BezierCurveEditor`） | `PersonalizationConfig`、`CompositorDriver`、`ColorExtractionService` | 请求壁纸重绘、注册 ActionGateway.wallpaperHost 宿主 |
| **desktopcards** | `plugins/desktopcards/` | 桌面卡片宿主、画布网格吸附、布局与手势拖放呈现（内聚 `DesktopPresentationService`） | `SystemCardService`、`WallpaperSceneService`、`SystemCardDragSession` | 卡片持久化排布 |
| **power** | `plugins/power/` | 电源与空闲管理（合并原 `session` 会话面板与 `IdleBackend`/`IdleFadeOverlay`，内聚 `PowerPage`/`IdleBehaviorDialog` 设置页） | `ActionGateway`、`ConfigService`、`IdleInhibitorService`、`CompositorDriver` | 注销/重启/关机动作派发、空闲行为执行、全屏渐暗覆盖层与 `ActionGateway.powerHost` 注册 |
| **regionselector** | `plugins/regionselector/` | 截图/取色屏幕区域选择器 | `RegionSelectionService` | 选区坐标上抛并结束交互 |
| **niri** | `plugins/niri/` | 按会话挂载的 Niri 驱动（`category="compositor"`，`kinds=["service"]`；`[compositor].session` 规则声明 `NIRI_SOCKET`/`niri` 桌面优先级；`Driver.qml` 独占 niri argv/Socket，KDL 配置读写与快捷键投影） | `CompositorDriver` 注入；`NiriConfigBackend` | 合成器桌面意图、快捷键目录、配置写入 |
| **umbriel** | `plugins/umbriel/` | 按会话挂载的 Umbriel 驱动（`category="compositor"`，`kinds=["service"]`；`[compositor].session` 规则声明 `UMBRIEL_SOCKET`/`umbriel` 桌面与嵌套优先级；`Driver.qml` 独占 umbriel argv/Socket，TOML 配置读写与快捷键投影） | `CompositorDriver` 注入；`UmbrielConfigBackend` | 合成器桌面意图、快捷键目录、配置写入 |

---

## 4. 生命周期与副作用契约

1. **显式销毁（Explicit Teardown）**：
   - 任何持有 `Process`、`Timer(repeat: true)`、`Socket` 或网络请求的组件，必须提供 `Component.onDestruction` 钩子并在组件卸载时立即取消任务与停止监听。
2. **防陈旧回调（Anti-Stale Callback）**：
   - 涉及异步操作（如外部进程输出解析、网络获取）的 Backend，必须维护递增的 `generation` 计数器；异步回调触发时核对当前 generation，陈旧代次的回调必须丢弃。
3. **参数数组执行（Argv Execution）**：
   - 一次性、无状态的桌面命令派发必须通过 `ActionGateway.execute(args, owner)`，使用严格的参数数组（`["cmd", "arg1", ...]`），禁止拼接 Shell 字符串；`execDetached` 只允许 `ActionGateway` 与两个合成器 Driver。流式/长生命周期子进程归域 `*Service/*Backend`（须有 owner 登记与 teardown），不强行迁入 Gateway。
   - `execute` 的布尔返回值语义是「已受理派发」，不代表命令完成；需要向用户呈现结果的调用点自行反馈（notify-send 等）。
4. **共享层不持有副作用（Shared Layer Hygiene）**：
   - `commons/` 与 `ui/` 仅接收外部传入的数据、几何尺寸与颜色 Tokens；任何共享控件不得自行发起文件读写或读取宿主环境变量。
5. **UI 层无直接 I/O（LIFE008，R10）**：
   - `plugins/` 视图与 `shell.qml` 顶层装配禁止持有 `FileView`/`Process`；文件 I/O 与子进程归 `*Service/*Config/*Backend/*State/*Catalog` 域文件或显式 allowlist（当前 `UI_IO_ALLOWLIST` 仅 `plugins/lock/Lock.qml` 与 `plugins/lock/PreLockCapture.qml`；`MediaPalette` 位于 services 层按其归属豁免）。
   - 用户触发的桌面副作用（如 Dock 强杀进程）由视图发起意图、Gateway/域服务派发并登记 owner（`"dock:force-quit"` 模式）。
6. **主题模式单一真值（R10 / P4 收口）**：
   - Shell 主题模式唯一业务入口为 `ThemeService.setThemeMode/toggleThemeMode`（同值短路防回环）；对外经 `theme` IPC target（`set dark|light`/`toggle`/`status`）暴露。
   - 深浅切换的系统级写入（gsettings、GTK INI、Kvantum、kitty 信号、glow 布局、Noctalia IPC）唯一归 `nyxuri/host/theme.py`（`nyxuri theme` CLI）：Shell 切内部模式后代调 `nyxuri theme`，CLI 缺失时内部照切并经 `UiPreferences.systemThemeLastError` 明示；Shell 自带的 `set-system-color-scheme.sh` 与部署侧 `theme-sync.sh` 已清算。
   - 系统色彩方案变化经 `UiPreferences.systemThemeModeObserved` 信号闭环回写 `PersonalizationConfig.themeMode` 并再生色板（同值 no-op 防回环，且传 `syncExternal=false` 杜绝反向写回引发的 flock 竞争）；`UiPreferences.themePoller` 引入冷启动对齐门控（`startupAligned`），首次轮询以 `PersonalizationConfig` 为准，防止宿主陈旧 gsettings 冲刷覆盖 `config.json`；60s 轮询仅为无 IPC 环境的兜底通道。
   - `nyxuri/host/theme.py` 中的 `mode_from_system` 与 `propagate` 严格依 `active_shell()` 决定查询与广播优先级；`gsettings` 仅在显式出现 `prefer-light` 时判定为 `"light"`，GNOME 默认值 `'default'` 回退到 `DEFAULT_MODE`（dark），杜绝误判为 light。
   - 生成产物位于 `<generated>/nyxuri/`：`colors.json`（50 token 内部热载契约）、`palette-modes.json`（dark+light 双 mode，镜像与渲染的输入）、`scheme-previews.json`（scheme 画廊缓存）。
   - **取色、图标与主题分层（P4 + 解耦收口）**：`ColorExtractionService` 独占取色触发（`generate-matugen-colors.sh --no-previews`）、`colors.json` 热载、`scheme-previews.json` 与受控预览进程；`IconThemeService` 独占图标/光标主题枚举、解析与合成器同步；`ThemeService` 仅留主题模式切换与 `Appearance` Bridge；模板渲染由 `services/TemplateService.qml` 经 `commons/TemplateExpr.js`（Noctalia 兼容表达式子集，块/过滤器/`palettes.*` 显式拒绝）完成，matugen 不再渲染任何应用模板。
   - **模板归属与基面**：内置注册表 `shell/commons/assets/templates/config.toml` 采用 `[catalog.*]` 元信息与 `[templates.*]` 渲染条目分离（kitty/btop/starship vendor 自 Noctalia 5.2.1 MIT + 共享池 `~/.config/nyxuri/templates/` 的 gtk/glow/palette.toml + Fcitx5 NyxMellow 皮肤三模板 `fcitx5_theme/panel/highlight`，通过 `group = "fcitx5"` 在 UI 层聚合）；`ThemePage` 顶部拆为 `外观 / 模板` 子标签页，模板基面 `TemplateGridSection.qml` 基于 Noctalia v4 `TemplatesSubTab.qml`（MIT）Fork & Trim（分类筛选 + 搜索/仅启用 + 3 列瓷砖网格 + 页内添加表单）。kitty include 管理脚本 `kitty-apply.sh` 双向剥离 `noctalia.conf` 与 `current-theme.conf` 并置于 `__custom__.conf` 之前，彻底解决双 Shell include 顺序覆盖导致的配色失效。每次生成双写 16 角色 palette JSON 到 `~/.config/noctalia/palettes/nyxuri.json`（受管生成物，原子写）供 Noctalia `source = custom` 对齐选用；双 Shell 默认各自独立取色，谁 active 谁写全部输出。
   - **派生契约**：terminal 22 token 与 16 角色映射单点实现在 `commons/ThemePalette.js`（HCT 数学 vendor 自 material-color-utilities，Apache-2.0）；golden master 契约测试见 `tests/shell/qml/tst_ThemeContract.qml`，分歧矩阵（Noctalia 对 `on_*_container` 的 tone 重锚定）钉在 `tests/system/test_theme_engine.py::TestP4ThemeEngineContract`。
7. **切换器清场契约（R10 现场修复）**：
   - 切换决策基于 `probe_running_shells()` 全量实例清单，而非首个匹配；"already active" 仅在 target 在场且对侧零实例时成立，否则先清残留并报告被清对象。
   - spawn 前后双清场：`stop_all_shell_instances` 按类全量清扫（SIGTERM → 有界等待 → SIGKILL → 补等观察），`stop_shell_process` 返回真实死亡状态。
   - readiness 探针必须指向真实存在的 IPC 子命令（noctalia 用 `theme-mode-get`）；"进程存活超时"不作为就绪证据，杜绝双 Shell 假成功。
   - 回滚前全场清扫，恢复后必须单 Shell；清场失败向上返回失败而非假装成功。
   - **双轨状态继承契约（State Handoff）**：关停旧 Shell 前由 `capture_active_theme_state` 捕获内存运行态的 `mode`（dark/light）与壁纸路径；目标 Shell 就绪（或回滚恢复旧 Shell）后由 `handoff_theme_state` 注入（Nyxuri Shell 走 `theme.set` / `wallpaper.set` IPC；Noctalia 走 `theme-mode-set` / `wallpaper-set`）并触发全系统同步（`theme.sync`），杜绝切换后深浅模式与壁纸丢失。

8. **扩展边界与依赖（2026-12-24 收口）**：
   - Shell 运行期读取 manifest `dependencies`：Host Contract 安装/更新期校验已安装/无自依赖/无环；`PluginRegistry.units` 按依赖拓扑（`mountDepth` 再按 `(order, id, kind)`）排序，`shell.qml` 的 `dependencySettled` 等待被依赖 Shell 单元挂载就绪后再激活依赖方；仅配置/config 根依赖不阻塞挂载。引擎仍解析 `dependencies` 作为 config/插件启用闭包与顺序的输入。
   - 第三方可扩展的宿主面：`[[barWidgets]]` 多 widget 与 `singleton`（`BarWidgetDefaults.SINGLETON_IDS` 随 registry 同步）；`[sidebar]` 单面板 / `[[sidebars]]` 多面板（`SidebarPolicy.setExtensionRoles`/`extensionIds` + `WidgetState.refreshExtensionRoles` + `SidebarHostWindow.extensionPanels`，与一方角色共用同边互斥/关闭/状态投影，禁用即回收；overview mask 扩展槽位 6..11）；`[service]` 健康契约（`ServiceHealthPolicy.js`/`ServiceHealth.qml` 监督器，`readyProperty`/`errorProperty`/`healthTimeoutMs`/`restart`/`maxRestarts`/`backoffMs`，按配置重挂后 `tripped`，状态进诊断 `services[]`）；`[[tools]]` 工具动作（`nyxuri/host/tools.py` 唯一 resolver）。QML/JS 源热重载：扫描协议为每个插件生成 `sourceRevision`（第三方 = manifest + 全部 `.qml`/`.js` 内容哈希；一方 `shell/plugins/**` = manifest + `.qml`/`.js`/`qmldir` 元数据哈希 `revision` 帧），`qs ipc call plugin rescan`（或第三方 inotify 写触发重扫）后仅变更插件被重实例化，未变更插件保持原对象（`_unitsSignature` 守卫）；开发期 `shell/scripts/dev/hot-reload.sh` 自动重扫一方插件并对宿主 QML 变更执行 restart（`NYXURI_DEV_RESTART_CMD`/`nyxuri shell restart`），宿主不做进程内重载。`ServiceHealth`/`ServiceHealthPolicy` 在 `services/`，`ServiceHealthPolicy.js` 为纯策略模块。
   - `CompositorSession.resolve`/`label`/`capabilities`/`hasCapability` 按真实 registry 行（`id=domain`、`pluginId=插件 id`、`domain`、`label`、`order`、`rules`、`capabilities`）工作；`[compositor]` 的 `outputs_cmd`/`main`/`start_cmd`/`capabilities` 已声明化并由 `discover_compositors()` 从 config 根 manifest 读取（`main` 全仓至多一个 `true`，多个 `true` 发现期拒绝；空仓库回退通用 `unknown`）。SuperKey a11y 能力已声明化：niri 声明 `super-key-a11y`（config 根与 Shell 驱动 manifest），`SuperKeyService` 经 `CompositorDriver.hasCapability("super-key-a11y")` 门控，a11y keyboard-monitor 监听实现归 niri 驱动；umbriel/mango 不声明，走 `super-key` IPC。Niri KDL binds 目录属 niri 插件内部实现（非宿主耦合）；主题模板 compositor 门控是通用字符串匹配（任何 compositor 可用），不再列为宿主方言边界。
   - 第三方 `[[actions]]` 必须由该插件自身静态可证的 `IpcHandler`/`registerIntentHandler` 承接，`IpcHandler`/`registerIntentHandler` target 也纳入 Host Contract；工具类动作（`translate`/`radial-launcher`/`wallpaper-picker`）现由 manifest `[[tools]]` 声明 + `nyxuri/host/tools.py` 共享 resolver 解析（`nyxuri tool <action>`；`nyxuri-shell`/`shell-action.sh` 经 `nyxuri/scripts/action-tools.sh` 共用，legacy 目录名/Noctalia tools 扫描仅作 deprecated 兼容回退，再回退 PATH）；重复 tool action 由 Host Contract 拒收；插件为受信任本地代码（无运行时沙箱/签名），见 [extending](extending.md) §4、§7。
