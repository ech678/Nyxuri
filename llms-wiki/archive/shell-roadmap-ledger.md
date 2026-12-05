# Nyxuri Shell 阶段台账（追加式归档）

> 本文件是 shell/ROADMAP.md 的明细账：2026-10-06 路线图压缩时整卷迁入，此后**只追加、不修改**。
> 每当路线图中一个阶段转为「已完成」，把该阶段的任务分解与验收记录追加到本文件末尾。
> 当前状态与活跃阶段以 [shell/ROADMAP.md](../../shell/ROADMAP.md) 为准；本页只回答「当时承诺了什么、逐项如何验收」。

---


本路线图只描述尚待执行的阶段、依赖与验收。源码和行为测试是运行事实；[Shell 开发约定](AGENTS.md)是当前设计契约；[Wiki 导航](wiki/index.md)负责指向可维护的架构、生命周期与开发资料。阶段状态仅在有可复现证据时更新，不以目录、字符串、Loader 存在或隐藏 UI 作为完成证明。

## 目标与边界

- Shell 冷启动路径小而可解释；可选功能按需加载，停用后释放实例及其 Timer、Process、请求、连接、监听和回调。
- 模块按功能域自治；UI 通过 Action Gateway 表达桌面意图，领域服务拥有对应 I/O；全局 singleton 仅用于确有跨域共享状态的能力。
- 设置 UI 的 Default、Minimal、Dashboard 均是正式可选呈现，支持热切换；它们共享设置模型、路由、搜索、动作和持久化逻辑，不复制业务。
- 清理和重构不得降低视觉品质、动效、可读性、几何精度或对齐。
- 以原版 Niri 为基础兼容目标；外部能力缺失时局部降级，不让可选依赖阻断核心 Shell。
- Wiki 只保留能指导实现、审查、验证或排障的现行契约；历史资料可归档，但不能冒充当前事实。

## 状态规则

任务状态只使用 `待开始`、`进行中`、`阻断`、`待验收`、`已完成`。合并前置、实现、行为验证和视觉验收分别记录；测试失败、环境跳过与未验证不得混为通过。每项任务明确旧实现的保留、迁移、归档或删除方式。

## 已完成阶段：原任务分解与验收记录

以下保留改写前 R1–R6 的逐项任务、前置关系和原验收描述，供追溯阶段承诺与实现来源。它们是历史交付记录，不表示本次重新运行了所有旧验收；发现现状变化时以源码、测试和对应证据为准。

### R1 状态与事实收口（P0）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 统一路线图状态，删除互相矛盾的历史完成语句 | 无 | 正文只保留当前任务；历史内容进入本页简表；完成项有证据链接 |
| 已完成 | 建立当前测试与环境证据索引 | R1-01 | 每项证据包含命令、环境、日期、结果和跳过/阻断原因 |

### R2 启动闭包与可选模块（P0/P1）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 盘点 `AppShell.qml` 真实消费者，区分核心、按需和封存宿主 | R1 | 冷启动不实例化非核心后台；LauncherHost 按需装配；DesktopCardHost/RegionSelector/DisplayOverlays/Sidebars 按需挂载；ShellStartupService 阶段观测全链路（INIT, FIRST_FRAME, READY, IPC_READY） |
| 已完成 | 拆分高成本宿主与可选 native 插件（按作者指令彻底移除 Cava、地图、歌词、窗口预览） | R2-01 | 彻底物理移除 Cava、地图、歌词、窗口预览 native 插件、fallback 及 UI；相关消费者（AudioSpectrum, WindowPreviewService, WeatherMapBridge）转化为零开销安全桩，QML 零相关导入 |
| 已完成 | 建立启动取消、崩溃、SIGTERM 和正常退出验收 | R2-01 | wait_shell_ready 进程崩溃即刻失败，SIGTERM 2.5s 优雅停止，热切换崩溃自动安全回滚至 Noctalia |

### R3 品牌、路径与构建边界（P1）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 决定 `Clavis` 标识、旧路径、旧变量、IPC 和 QML module 的兼容期限 | R1 | 公开接口与运行时收敛为 nyxuri，Paths.qml 默认 ~/.config/nyxuri；薄兼容层 nyxuri_paths.py / nyxuri-paths.sh 承接旧变量；作者拍板 CPP 内部暂不动并直接对接 R4-C 去 C++ 化 |
| 已完成 | 收敛 CMake、安装目录、脚本、fallback、日志和翻译命名 | R3-01 | 彻底物理删除 2.6 万行臃肿 XML (.ts) 翻译文件；全面切换为纯净 TOML 字典 (zh_CN.toml, en_US.toml) 并通过 compile_i18n.py 驱动 Qt 运行时构建；Paths.qml 与构建树一致解析 |
| 已完成 | 确定生成文件、qsb、vendor、fixture 和构建缓存的版本控制策略 | R1 | qsb 二进制保留免工具链离线运行；SearchCatalog.js 脚本生成并入库由单测契约约束；vendor/kdl 严格忽略并清理 __pycache__；fixtures 仅留存于测试树 |

### R4 架构、生命周期与结构收敛（P1/P2）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 建立文件级 owner、允许 import、输入/输出和副作用矩阵 | R2 | 编制 [架构边界矩阵](wiki/architecture-matrix.md)，明确四层分工、所有者与 import 白名单；升级 audit-lifecycle.py 增加 ARCH001 静态边界检查与 shared/ 零副作用约束 |
| 已完成 | 修正跨域 singleton、backend 归属和 shared 越界 | R4-01 | 剥离 Launcher 冗余导入；Dashboard 跨域导入收敛于白名单；SplitMenuButton 移入 shared/controls 消除 SystemCards 越界；NotificationContent 提升至 notifications 域并消除 Keystone 重复副本；shared 层经契约断言绝对纯净 |
| 已完成 | 把生命周期静态审计与行为证据分开 | R4-01 | lifecycle-inventory.json 升级为 schema v2，明确分离 static_inventory（0 违规）与 runtime_evidence；tests/test_shell.py 固化全量分层契约测试 |

### R4-C 结构收敛与全面去 C++（P0/P1）

参考实现：`shell/references/iNiR`。重点参考其按功能域组织模块、将长期系统能力集中到少量服务、按需装配低频服务的方式；Niri 相关服务可参考
`shell/references/iNiR/services/NiriService.qml`，但不复制代码、命名或未经验证的依赖。

目标不是按目录名机械删改，而是让每个文件都有清楚归属，每项能力只有一个实现和一个状态源。`shared/`、`bin/`、`packaging/`
#### 架构与美学审计基准（灵魂拷问：这是最简洁优雅的状态了吗？）

在 R4-C 初期整理后，以艺术品和极致秩序感标准排查，源码仍存六重严重破坏几何精度的熵增与杂质：

1. **`app/services/` 依旧臃肿（48 个文件）与局部状态外溢**：
   - 壁纸域碎片（`WallpaperService`, `WallpaperSceneService`, `WallpaperPaletteSession`, `AwwwWallpaperService` 4 个文件）散落在全局；
   - 桌面卡片拖拽与展示（`DesktopPresentationService`, `SystemCardDragSession`, `SystemCardDragState.js`）等领域私有状态外溢到 app；
   - 侧边栏抽屉番茄钟（`TimerService`, `InfoDrawerState`）私有状态未归域。
2. **死功能空壳与僵尸目录残留（做减法未彻底）**：
   - Keystone 歌词整套目录（`modules/keystone/lyrics/` 5 个文件）全库零消费，纯死代码；
   - Dock 假预览（`modules/dock/preview/DockCaptureImage.qml` 8 行空白 Item）；
   - 已放弃的 Cava（`AudioSpectrum.qml`）与窗口预览（`WindowPreviewService.qml`）伪单例空桩依然在多处被调用；
   - `cava-colors.ini` 模板残留。
3. **服务命名三权割据与同名污染**：
   - 裸名词混乱：`Volume.qml`（Pipewire 复杂音频）、`Brightness.qml`（背光控制）、`Time.qml`（系统时钟）；
   - **同名污染**：`modules/bar/quicksettings/Brightness.qml`（UI 按钮）与全局服务 `Brightness.qml` 同名冲突；
   - 伪插件名不副实：`WeatherPlugin.qml` 既非原生插件亦非扩展，实为 QML 单例服务；
   - Manager 与 Service 混用：`NotificationManager`、`MediaManager` 破坏一致性。
4. **JS 工具脚本孤例怪胎与开发脚本风格混杂**：
   - 全库 40 个 JS 文件中 39 个遵循 `PascalCase.js`，唯独孤立一个 `calendar_layout.js`（而 QML 导入却写 `as CalendarLayout`）；
   - `scripts/` 目录下短横线（`audit-lifecycle.py`）与下划线（`compile_i18n.py`, `lock_snapshot.sh`）五五开混杂；双语脚本如 `clavis_paths.py` 与 `clavis-paths.sh` 连分隔符都对不齐。
5. **功能域重名与嵌套冗余（Stuttering）**：
   - `modules/quicksettings/`（弹窗）与 `modules/sidebars/quicksettings/`（侧边栏）同名混淆；
   - `modules/sidebars/quicksettings/QuickSettingsSidebar.qml` 产生语义三重叠床架屋。
6. **`shell/bin/` 目录形式大于实质（单文件孤岛）**：
   - `bin/` 目录下仅有唯一的 `nyxuri-shell` 脚本，与 `scripts/` 功能割裂，作者已拍板直接砍掉 `bin/`，将 `nyxuri-shell` 提升至 `shell/` 根目录。

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 建立全树结构清单和迁移映射 | R4 | 完成全树 631 文件全量盘点并输出 [结构清单与迁移映射](wiki/tree-inventory.md)；标定 616 保留、12 移动、2 删除、1 合并；每项记录 owner、consumers、I/O 与副作用；tests/test_shell.py 契约全绿 |
| 已完成 | 按功能域重组运行代码 | R4-C-01 | 12 项专属服务（FileSearchService、SpotlightSearchService、SpotlightToolService、AudioRecordingService、RecordingService、MediaPalette、TrayService、QuickToggleConfig、NetworkInterfaceHistoryService、TodoService、AutostartService、DisplayConfigService）成功迁回所属功能域；物理删除 ToolsBackend.qml 与 settings/SplitMenuButton.qml 冗余代理；清理 settings/backend 与 native/tools 空目录；静态审计 0 违规，tests/test_shell.py 与全量单测全绿 |
| 已完成 | 统一全库命名法典与清理死代码假桩 | R4-C-02 | 确立全库艺术级命名法典（QML 类型/单例统一 PascalCase `*Service.qml`/`*Config.qml`，JS 工具统一 PascalCase.js 镜像别名，CLI 脚本统一 kebab-case，目录统一全小写）；物理删除 Keystone 歌词僵尸代码（5 文件）、Dock 假预览空壳（DockCaptureImage.qml）与废弃 Cava 模板（cava-colors.ini）；拔除 AudioSpectrum 与 WindowPreviewService 空桩并解除调用点假绑定；消除 Brightness 与 Bar 按钮同名冲突及 WeatherPlugin 伪命名；暂不动 native C++；单测与生命周期审计全绿 |
| 已完成 | 收敛 `app/` 全局边界 | R4-C-02a | 彻底解决 app/services 局部状态外溢；壁纸域（WallpaperService、WallpaperSceneService、WallpaperPaletteSession、AwwwWallpaperService 4 文件）归入 modules/wallpaper；桌面卡片拖拽与展示（DesktopPresentationService、SystemCardDragSession、SystemCardDragState.js 3 文件）归入 modules/desktopcards；侧边栏抽屉番茄钟（TimerService、InfoDrawerState 2 文件）归入 modules/sidebars/dashboard/infotools；app/ 规模严格收敛至 42 文件（app/services/ 降至 38 个纯粹全局服务）；白名单与清单闭环，单测契约全绿 |
| 已完成 | 建立 Niri 单一运行时入口 | R4-C-02 | 建立 `app/services/NiriService.qml` 成为唯一运行时 IPC 入口；统一管理 EventStream Socket、Action Socket 与 Process 异步查询；内置指数退避抖动自动重连与防陈旧 generation 校验；提供 workspacesModel/outputsModel/windowsModel 统一状态源及丰富查询/动作接口；全面移除全库所有 QML 业务模块中的 `import Clavis.Niri` 与直接 IPC 连接（11 个消费者完全安全重定向接入 NiriService）；生命周期审计与测试全绿 |
| 已完成 | 迁移纯逻辑与系统边界 | R4-C-03 | 纯计算、数据整形、路径、天气、图标和媒体辅助逻辑全部迁移至纯 QML/JS；文件、设备、亮度、网络、音频、显示和通知按真实边界归属；彻底砍掉 `bin/` 目录，将 `nyxuri-shell` 提升至 `shell/` 根目录与 `shell.qml` 并列；CLI/Niri 脚本全面接入自动自愈机制；单测与生命周期审计全绿 |
| 已完成 | 彻底解耦全部 Native 插件与统一生态体验 | R4-C-04 | 业务层除 I18nManager 双轨兼容桥外实现 0 `import Clavis.*`；7 项插件（Gamma/Runtime/Weather/Files/Media/Keyboard/DesktopCards）全面解耦为纯 QML/JS，I18n 提供纯 QML fallback 桩保证离线免编译运行；DisplayColor 深度整合 Niri `toggle-eyecare.sh` 与 `effects.kdl` 单一真值源；笔记本背光（brightnessctl 降级）与系统色彩模式（theme-sync 广播）在 Noctalia 与 Nyxuri Shell 达成 100% 体验统一；全库 517 项单测与生命周期审计全绿 |
| 已完成 | 删除 Nyxuri 自有 C++ 构建链 | R4-C-05 | 物理删除 113 项自有 C++ 源码、fallback 桩目录、native 测试与 CMake 构建系统（CMakeLists.txt）；全面清理 check.sh、lint-qml.sh、PKGBUILD.in 与 dependencies.json，构建环境免除 C++ 编译器与 CMake/CTest 依赖；I18nService 纯 QML 化且 100% 保持原有 API；单测与生命周期审计全绿 |
| 已完成 | 完成结构与行为收口 | R4-C-06 | 架构彻底收敛为 app/ -> modules/ -> shared/ 3 级纯 QML 体系；每个功能域从单一目录追踪到界面、状态与动作；Niri 确立单一运行时状态源（NiriService）；shared 层零副作用；生命周期审计 0 违规，全量契约测试与沙箱部署全绿 |

### R5 资源、文档与测试收口（P2）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 盘点图标、翻译、shader、主题和第三方资源消费者 | R2/R3 | 彻底盘点全库资产并消除死资产（物理删除 SvgIcon.qml 与无消费 Font Awesome 图标）；修复 Zen 着色器断裂缺陷（预编译 zen-palette.frag.qsb，消除 qrc: 悬空路径，路径收敛为 Paths.fileUrl）；清理 zh_CN.toml 孤立歌词段落；Simple Icons 许可证自包含；Meteocons 保持构建时拉取机制；全量着色器存在性与有效性闭环 |
| 已完成 | 统一 README、wiki、注释和上游参考资料职责 | R1/R3 | 物理删除 4 篇违背物理隔离的冲突母体文档；P3 近 600KB 恢复比对档案移至 wiki/archive/ 解除认知过载；翻新 wiki/development.md 为 100% 纯 QML 调试指南；编制 wiki/references.md 固化母体 commit 15403b9 提取指令；index.md 与 llms.txt 确立 architecture-matrix 为核心真值；PKGBUILD.in 与 AwwwWallpaperService 命名空间收敛为 nyxuri |
| 已完成 | 按逻辑、运行时资源、native、图形环境和静态规则分类测试 | R4 | 建立 run-tests.py 分类测试运行器，将测试体系解耦为 [STATIC]、[LOGIC]、[RESOURCE]、[NATIVE]、[GRAPHICS] 五大独立分类；修复 Presentation 测试因 Clavis/Runtime 遗留检测导致的硬跳过阻断；集成至 check.sh；独立输出五分类成绩单，杜绝单一总数掩盖缺陷 |

### R6 能耗基线、事件循环与稳态治理（P0）

| 状态 | 任务 | 前置 | 验收 |
| --- | --- | --- | --- |
| 已完成 | 天气资产做减法：淘汰 meteocons 臃肿依赖，原生化图标映射 | R5 | 彻底移除 48.5MB (3,806 文件) 的 meteocons 外部资源包与构建依赖；MeteoIcon 切换为纯字体图标（Fonts.materialSymbolsOutlined）与 24 状态字典映射；零网络依赖、零磁盘冗余、零 Lottie/SVG 异步加载开销 |
| 已完成 | MPRIS DBus 频繁失效重连与位置轮询治理 | R5 | MediaService 建立 positionSubscribers 引用计数与按需轮询机制（仅在 Keystone 媒体前台展开且活跃播放时订阅）；移除外部伪触发 player.positionChanged()；挂接 onObjectRemovedPost 瞬时注销断开播放器，彻底消除“Remote peer disconnected”无意义会话日志风暴 |
| 已完成 | 根除 `interval: 0` 事件循环空转与高频定时器降频 | R5 | 消除全库 7 处 Timer `interval: 0` 隐式空转，统一重构为帧级安全的 `Qt.callLater` 批处理；TimerService 秒表定时器由 10ms (100Hz) 平滑降频至 50ms (20Hz)；ClockContent 时钟定时器绑定 visible 属性；静态审计新增 LIFE007 门禁，全库零违规 |
## 已确认的历史决策


以下决策已由作者确认并落实，不是待拍板事项；保留它们是为避免后续重构反复打开已关闭的问题。
- 自有 C++ 构建链已移除；运行实现收敛为 QML/JS/脚本，公开标识统一为 `nyxuri`。
- 原版参考树仅用于本地查阅，不进入运行时；上游历史材料与 Nyxuri 契约分开维护。
- Cava、地图、歌词和窗口预览不属于当前核心能力；相关死代码按已完成阶段清理。
- 资源策略区分运行时资产、生成文件、缓存和测试 fixture；qsb 保留为离线运行资产，搜索目录生成物由测试校验。
- 天气图标采用 Material Symbols；自有 Meteocons 资源与构建拉取已移除。

## 当前阶段：设置体系与架构收口

R1–R7 是已交付基线。下一步从 R8 开始；P4 及之后保留在后续阶段，不因插入新工作而丢失。

### R7 多套设置 UI 与 PR #120 前置审查（已完成）

**目标：** 将三套设置呈现收敛为同一业务系统的可切换外壳。PR #120 作为候选实现来源完成前置架构治理与审查验收。

**已完成治理与验收：**
- 完成 PR #120 全量 12 提交逐项代码审查；将 Apache-2.0 Material 3 形状引擎完整纳入并收敛为符合法典的 PascalCase.js 工具；保留 Noto Sans 默认字体并将 MiSans 作为优质 UI 回退首项。
- 歌词服务彻底领域收敛至 `shell/modules/settings/dashboard/lyrics/`，消除全局 `app/` 污染与常驻轮询后台定时器（仅在歌词面板展开且处于播放态时按需激活）；`app/` 规模严格守住 43 文件架构契约。
- `SettingsHost.qml` 实现无缝动态热切换与路由保留（Default / Minimal / Dashboard），热切换时完整卸载旧 UI 窗口及子窗口生命周期，杜绝常驻内存泄漏。
- 全量契约测试（519 测试）、五大分类测试（105 测试）、生命周期审计（550 文件 0 违规）、i18n 完整度审计（0 缺失）与沙箱隔离部署全面通过。

### R8 设置导航纯一级分类扁平化与 M3 信息架构（已完成）

**目标：** 消除 General 与 Advanced 杂项多级嵌套容器，将设置导航与页面选项彻底扁平化为纯一级分类（Flat Top-Level Categories）；保持 Nyxuri 原生纯 QML 架构与严谨规整的 Material 3（M3）设计语言（对齐规整、M3 色阶体系、容器圆角与几何精度）；Default 与 Minimal 统一外壳；保留搜索直达与历史路由别名兼容。不 1:1 复刻外部复杂控件族或移动端视觉元素，坚守低熵与秩序感。

**实施：**
- **消除嵌套容器与返回堆栈**：彻底废弃多级包裹层（`GeneralPage.qml`、`AdvancedPage.qml`）与索引跳转瓦片（`GeneralOverviewPage.qml`），消除子页面内部“返回”（Back）跳转与多级路由状态。
- **纯一级分类直达呈现**：将原有嵌套子页面（主题外观、壁纸、模糊与效果、状态栏、程序坞、显示器、Keystone、快捷键、Spotlight、网络、蓝牙与设备、自启动、默认应用、语言与区域、关于等）直接提升为左侧导航的一级直达列表，点击直接在右侧主视图渲染对应功能域页面，选项在页面内直接展开呈现。
- **坚守 M3 设计语言与几何秩序感**：
  - 严格保持 Material Design 3（M3）视觉体系：复用现有的 M3 色彩 Token（`m3colors.m3surfaceContainerLow`、`colSecondaryContainer`、`colOutlineVariant` 等）、M3 字体排版与圆角阶梯；
  - 侧边栏（`NavigationRail`）采用规范的 M3 SecondaryContainer 胶囊高亮、Filled/Outlined 图标切换与微动效；
  - 保持 Nyxuri 艺术秩序感（几何精度 + 做减法）：拒绝引入与桌面环境冲突的过度装饰（不引入 Android 式 FAB 悬浮操作按钮、复杂异形遮罩或抽屉拖拽手柄）；
  - 控件全面采用 Nyxuri 既有的 M3 纯 QML 控件（`MaterialSymbol`、`StyledSwitch`、`MaterialSlider`、`SettingsRow`、`SettingsSection` 等），不自造或搬入未经验证的平行外来组件。
- **统一外壳自适应**：Default 与 Minimal 维持单组件统一外壳呈现，通过 `isMinimal` 模式驱动窗口缩放（`styleScale`）、紧凑内边距与侧边栏精简，杜绝多套外壳维护成本。
- **深链与别名兼容闭环**：`settings-routes.json` 重构为扁平一级路由，为原 `general.*` 等旧 route ID 保留别名（`aliases`）重定向映射，保证 Spotlight / Action Gateway / CLI（`nyxuri-shell settings <route>`）直达调用无缝兼容。
- **派生重建搜索索引**：同步派生更新 `SearchCatalog.js`，通过搜索契约与漂移门禁测试。

**验收：** 侧边栏为纯一级分类列表且分类按功能域可预测；General 和 Advanced 多级容器与返回按钮彻底消除；视觉风格严谨符合 Material Design 3 规范与几何秩序感；Default 与 Minimal 为同一组件且自适应紧凑切换生效；旧 route ID 别名映射有效，Spotlight 搜索与 CLI 直达不中断；`SearchCatalog.js` 派生检查与契约测试全绿。

### R9 功能开关与真实生命周期（已完成）

**目标：** 功能开关控制实例存在，而非仅控制可见性；按用户理解的能力域设开关，不为每个视觉子组件造开关。明确 `enabled`（用户允许）、`active`（存在消费者）、`mounted`（实例已创建）严格生命周期语义。

**实施与完成：**
- **AppShell 根装配真卸载**：
  - `DisplayOverlays.qml` 包装进条件 Loader（仅在 `DisplayConfigService.identify || confirming` 时挂载）；
  - `Bar.qml` 包装进条件 Loader（`PersonalizationConfig.barEnabled` 关闭时真实卸载物理 layer-shell PanelWindow）；
  - `DockHost.qml` 包装进条件 Loader（`DockService.enabled` 停用时销毁全部 dock 窗口与监听）；
  - `NotificationPopupHost.qml` 仅在 `!PersonalizationConfig.keystoneEnabled` 时挂载 fallback 宿主。
- **Layer-shell 背景与表面零僵尸实例**：
  - `OverviewWallpaper.qml` 将 Variants model 绑定为 `PersonalizationConfig.overviewEnabled ? Quickshell.screens : []`，关闭后即刻销毁后台 Background 表面；
  - `DesktopWallpaper.qml` 将 Variants model 绑定为 `AwwwWallpaperService.quickshellContentVisible ? Quickshell.screens : []`，启用外部 awww 后端时物理销毁 Quickshell 壁纸窗口，杜绝双重渲染开销；
  - `HotCorners.qml` 严格过滤 `PersonalizationConfig.hotCornerIds`，仅针对未设为 `"disabled"` 的物理热角实例化 Overlay PanelWindow；
  - `RegionSelector.qml` 将 Variants model 绑定为 `RegionSelectionService.active ? Quickshell.screens : []`，闲置时零 Loader 与零窗口常驻。
- **领域服务与设置后台防泄漏收敛**：
  - `DockService.qml`：`rebuild()` 增加停用判定，禁用时清空数据模型并停止 `launchTimeout` 定时器；`Connections` 目标与 `root.enabled` 绑定，禁用时完全断开 Niri、ApplicationService 及 SpotlightAppUsage 信号响应；
  - `WallpaperSceneService.qml`：增加 `pruneScenes()` 动态感知屏幕插拔并销毁离线 screen 的 scene 实例；增加 `Component.onDestruction` 完整清理所有场景；
  - `DisplayConfigService.qml`：增加 `cancelPreview()` 接口；在 `Component.onDestruction` 中严谨停止 `identifyTimer` 与 `pollTimer`，终止 dangling 外部操作；
  - `AutostartService.qml`：显式跟踪动态创建的 `deleteProcess` 句柄，销毁时强制终止并析构，杜绝孤儿进程泄漏；
  - `SettingsBackend.qml`：增加 `Component.onDestruction`，销毁时调用 `cancelSearch()` 停止 `searchDeadline` 并重置搜索状态。

**验收：** 静态生命周期审计全量覆盖 549 个文件零违规（`audit-lifecycle.py --scope full --check` clean）；五大分类测试套件全部 105 用例独立通过（STATIC 20, LOGIC 48, RESOURCE 9, NATIVE 26, GRAPHICS 2）；契约断言全面覆盖 R9 挂载语义与清理守卫。

### R10 Action Gateway 与模块自治（待验收）

**目标：** 桌面意图有统一边界，功能域拥有自身状态与副作用。

**实施与完成：**
- **动作契约收口**：`ActionGateway.execute(args, owner)` 头注释固化为全库唯一结果语义——布尔返回值表示「已受理派发」，不追踪命令完成态，参数必须是纯数组、owner 非空（LIFE001/LIFE004 门禁保持）；删除零消费者的 `actionDispatched` 死信号（R11 控制面需要错误流时随真实消费者重建）；secure-power 8 秒未锁自动丢弃的取消路径保留并由契约测试覆盖。
- **AppShell 瘦身至纯装配**：壁纸目录动作分发与 `pendingCycleAction` 兜底细节迁入 `WallpaperService.runCatalogAction(method)`（纯搬运，IPC 返回码与 PENDING 语义逐条不变）；sidebar 搜索动作复用 `ActionGateway.requestSidebarToggle` 消除第三份校验拷贝；`executeSearchAction` 收敛为单行委托映射；修复 IpcHandler 区三层错位缩进。AppShell 只保留根装配、跨模块连接与公开 IPC，不承载领域业务。
- **UI 直接 I/O 归零（LIFE008 新门禁）**：`audit-lifecycle.py` 新增 LIFE008——`modules/` 视图与 `app/` 顶层文件禁止持有 `FileView`/`Process`（`*Service/*Config/*Backend/*State/*Catalog` 后缀与显式 allowlist 豁免）；Dock 预览弹层的强杀进程 `Process` 迁为 `ActionGateway.execute(["kill","-KILL",…], "dock:force-quit")`；主题页 scheme-previews `FileView` 迁入 `MatugenTemplateService`；allowlist 仅保留域自有 I/O（`lock/Lock.qml` 会话标记、`lock/PreLockCapture.qml` 抓屏、`keystone/media/MediaPalette.qml` 取色）。
- **死代码与单例减法**：物理删除零消费者失败桩 `WeatherMapBridge.qml`，audit 豁免表清空并反转既有测试断言（必须不存在）。
- **可选依赖显式降级**：新建 keystone 域 `ColorPickerService`（一次性 `probe-tool.sh` PATH 探活 → 缺失时 notify-send 明示 "hyprpicker is missing"，存在时走 Gateway 派发），消除 hyprpicker 静默失败；外部命令降级矩阵：硬依赖 `systemctl`/`niri`（目标环境必在），可选 `wl-copy`（ClipboardService/Spotlight 已有缺失提示）、`hyprpicker`（本轮补齐）、`notify-send`（缺失时通知渠道整体不可用，属环境级降级）。
- **generated 路径去 clavis 化**：`assets/matugen/config.toml`、`generate-matugen-previews.sh`、`ThemeService.colorsPath` 全部改写 `<generated>/nyxuri/`，读取侧保留旧 `clavis/` 目录一次性回退（含显式 reload，杜绝 path 重绑不加载），改名不丢已生成调色板（GRAPHICS 行为测试以旧路径 fixture 实证回退成立）。
- **双轨主题统一（T7）**：Shell 新增 `theme` IPC target（`set dark|light`/`toggle`/`status` → `ThemeService.setThemeMode` 唯一业务入口）；`nyxuri theme` CLI 传播链对齐 bash 版语义——`noctalia msg status` 探活 → Nyxuri Shell IPC → 两者皆无仅同步系统，全程捕获子进程 stderr，杜绝第三方 `error:` 裸漏，单行汇总注明传播去向（`shell: noctalia|nyxuri|none running`）；`theme.py` 补齐 Kvantum ini 切换（仅主题已安装时）与 niri glow layout 明暗 kdl 原子切换（preset active 为 glow 且字节有差异才写，reload 有 `niri` 探活守卫）；`UiPreferences` 轮询新增 `systemThemeModeObserved` 信号，`ThemeService` 闭环回写 `PersonalizationConfig.themeMode` 并重跑 matugen（同值 no-op 防回环，60s 轮询保留为兜底）。

- **切换器多实例治理（R10 现场修复）**：`shell_switcher` 修复双 Shell 并存缺陷链——`probe_running_shells()` 全量清单化双端实例（旧 probe 单返回且 nyxuri 优先，对侧残留被无视）；"already active" 早退收紧为「target 在场且对侧零实例」，残留先清场并在成功消息中列出被清对象；`stop_shell_process` 返回真实死亡状态并在 SIGKILL 后补等观察，`stop_all_shell_instances` 按类全量清扫（原 lingering 分支在 target=noctalia 时方向写反，恰是残留 noctalia 阻断后续切换的根源）；`wait_shell_ready` 的 noctalia 探针由不存在的 `noctalia msg ping`（永不通过，靠"活过 1 秒即放行"兜底假成功）换为真实存在的 `noctalia msg theme-mode-get`（returncode 0 即 IPC 应答）；回滚与 spawn 失败路径先全场清扫再复活旧 shell，保证恢复后单 Shell。行为测试：残留清理、方向修正、readiness 双分支、SIGKILL 升级链共 6 项。

**验收：** UI 不直接启动桌面命令或写配置（LIFE004 + LIFE008 双门禁，547 文件 0 违规）；动作有参数形状与失败清理契约测试（`test_r10_action_gateway_and_module_autonomy` + secure-power drop 路径断言）；可选服务缺失时模块仍装载并明示降级（ColorPickerService 探活模式）；架构 import/副作用契约通过（五分类 108 用例全绿，`test_shell.py` 45 用例全绿）；双轨主题跟随性矩阵——GTK3/4 ini、Libadwaita portal、Chromium prefer-dark、Kitty SIGUSR1+matugen 模板、Qt/Kvantum、niri glow、Shell M3 调色板、zen 着色器全部跟随且 `nyxuri theme` 三场景（noctalia 在 / 仅 nyxuri shell / 都不在）输出一致无裸 error；Noctalia 专属 wallpaper picker 不在迁移范围，双轨切换与部署链路零触碰。

### R11 Nyxuri Shell 控制面与透明度（已完成）

**目标：** 提供按需加载、用户可理解且可行动的 Shell 管理页面，不做开发者对象检查器。

**实施与完成：**
- **控制面页面（一级路由 `shell`，导航末位）**：新建 `modules/settings/ShellPage.qml`（纯视图，零 `FileView`/`Process`/`Timer`），三个搜索锚点 section（模块与依赖 / 资源采样 / 诊断与路径）。模块行直接绑定 owner 单例——启动阶段（`ShellStartupService`）、Niri 集成、Bar/Dock/Keystone/概览壁纸（复用既有 setter 的真卸载开关）、网络/蓝牙可用性、剪贴板（cliphist/wl-copy/wl-paste 逐项）、取色器（hyprpicker 探活）、系统监视器（key-cli 状态 + 重试）；每条错误带行动按钮（重连/重试/开关/提示），notify-send 按既有决策如实标注为环境级不可探测。路由与别名进入 `settings-routes.json`（`control-plane`/`diagnostics`），Dashboard 风格补 `"shell": "settings"` 别名防路由落空，`SearchCatalog.js` 派生再生成。
- **采样引擎（`ShellControlService.qml`，settings 域唯一 I/O 归属）**：采样对象为 Shell 自身进程——`Timer(5s 固定低频)` + 两个服务自有 `FileView` 重读 `/proc/self/status`（VmRSS）与 `/proc/self/stat`（CPU jiffies），不派生子进程、不依赖 `QML_XHR_ALLOW_FILE_READ` 环境变量（QML 默认禁止本地文件 XHR，采样不得依赖启动方式）。双重门控 `samplingActive = pageMounted && UiPreferences.controlPlaneResourceSampling`：开关默认 **false** 并持久化（`UiPreferences.controlPlaneResourceSampling` 四处对称：属性/setter/save/load）；门开立即首采、第二次采样起给 CPU% 基线差值；门关停 Timer、清全部数值，迟到的 /proc 回调在写状态前复查门控，无法复活已清数字。纯解析数学在 `ShellSamplerMath.js`（`.pragma library`，无 Qt 无 I/O）。
- **诊断脱敏与导出**：`ShellDiagnostics.js` 纯函数按 **allowlist** 构造负载（schema 键固定：shell/compositor/modules/dependencies/errors/sampling/paths），每个字符串经 `maskHome`（`$HOME`→`~` + 残余 `/home/<user>` 正则兜底）、空白折叠、512 字符截断；零环境变量、零配置内容。导出经 `mkdir -p`（argv 数组）+ `FileView` 原子写 `cacheHome/diagnostics/nyxuri-shell-<时间戳>.json`，失败路径分「目录创建失败」与「写入失败」双提示。IPC `shell diagnostics()` 一行薄委托返回同一脱敏 JSON（`nyxuri-shell ipc call shell diagnostics` 即可无 UI 抓诊断）。
- **NiriService 公开化**：补 `readonly property bool reconnecting` 与幂等 `reconnect()`（重置退避、按需重连，健康时 no-op），控制面展示「正在重新连接」并提供重连按钮。
- **i18n 与既有债务**：zh_CN.toml 补 34 键（本阶段 24 键 + 修复 HEAD 上已存在的 10 个先存缺失——ColorPickerService 2 键、Dashboard 卡片 8 键，`audit-i18n` 在本轮之前即为 exit 1），并为 Niri 语境的 `Disconnected` 增加 `[ShellPage]` 上下文覆盖（全局键是「网络未连接」网络语义）；`audit-i18n: clean`。

**验收：** `tests/test_shell.py` 53 用例全绿（新增 `test_r11_shell_control_plane_and_transparency` 静态契约：路由注册、页面零 I/O、双门控表达式、UiPreferences 默认 false 四处对称、IPC 薄委托、JS 纯净与掩码规则、搜索目录含 3 个 section）；五分类 111 用例（STATIC 24, LOGIC 48, RESOURCE 9, NATIVE 26, GRAPHICS 4）——GRAPHICS 新增 2 项真实行为测试：`test_r11_sampling_gate_lifecycle`（headless Weston 真实 QML：挂载未开关键是零采样 → 开关后 RSS>0 且第二次采样 CPU%>0 → 卸载即停且数值全清 → 关开关保持空闲）与 `test_r11_diagnostics_sanitized_and_exported`（毒化负载断言 `/home/nyxuser` 不泄漏、控制符折叠、512 截断、路径变 `~`；端到端负载 schema 键恰等于 allowlist 且无 `$HOME`/`NIRI_SOCKET`；导出文件真实落盘并复验脱敏）；生命周期审计 552 文件 0 违规，inventory 再生成（236 项）；搜索目录契约（16 个一级 id）通过。页面关闭零监控开销与状态-生命周期吻合由 Loader 卸载语义 + 门控行为测试共同背书；视觉与交互冒烟（M3 对齐、几何精度）已经作者实机确认，随本段落定标记「已完成」。

### R12 全局文档架构重塑与单一真值体系

**目标：** 终结文档熵增，重塑覆盖项目全局（根目录契约、`llms-wiki/`、`shell/wiki/`、路线图及各域指南）的文档架构。建立优雅、精简、具备自愈与可检验能力的单一真值体系，消除冗余、陈旧与多重权威冲突，为后续 Agent 协作留出清晰边界与高度发挥空间。

**核心哲学与自治空间（秩序感与充分发挥）：**
- **真值拓扑分层 (Tiers of Truth)**：
  - **L0 运行与测试事实**：源码、模板与自动化契约测试；
  - **L1 架构契约与行动路由**：`AGENTS.md` 与 `llms-wiki/`，作为 Agent 和开发者的最高意图准则，直达改动范围，拒绝全库盲目遍历；
  - **L2 领域演进与路线图**：项目全局及各模块 `ROADMAP.md`，记录阶段事实、前置依赖与验收证据，只保留未完成任务与已确认交付，淘汰悬空承诺；
  - **L3 历史档案与外部参考**：上游母体、比对记录、历史审计结论严格隔离归档，绝不允许冒充当前事实。
- **Agent 自治与演化空间**：
  - **全权重组与演进**：Agent 拥有对项目全局文档体系充分的自由裁量权与设计空间。可以爱怎么搞就怎么搞——自由决策全局文档拓扑整合、跨域 Wiki 与路线图的重构、拆分、提炼或深度归档；
  - **结构重组与做减法**：支持统一全局文档标准，消除各自为政的死角；将过往沉重脆弱的手工统计（如全树盘点、清单枚举）转为轻量、可自动派生或单测断言的活契约（Living Contracts）；
  - **克制精炼的文风标准**：坚守几何精度与去 AI 味的表达艺术，用最少最凝练的文字直击本质，给未来维护者留下经得起反复审视的高品质秩序感。

**实施要点：**
- **全局真值对齐与去歧义**：排查并消灭全库所有多头权威；使各级 `README`、`ROADMAP`、`wiki/`、`llms-wiki/` 形成单向闭环的引用拓扑，严禁同一事实在两处独立维护且口径漂移。
- **Wiki 与演进文档脱虚向实**：重整 `shell/wiki/` 与全局知识库，历史审计结论移入归档或删除；将 R7–R11 的真实工程交付与生命周期事实同步闭环至对应架构文档中。
- **轻量化自愈与校验探索**：鼓励 Agent 按需探索或集成轻量级校验（如相对链接有效性、术语一致性、契约一致性测试），让文档演进与 CI/单测同频。

**验收标准：**
- 全库文档拓扑规整，任何架构事实与设计决策均有且仅有唯一真值源；
- 内部链接与引用 100% 有效，无悬空断链与虚假现状描述；
- 现行文档中的每一处契约与参数皆能与代码、测试或真实决策相互印证；
- 自动化单测与静态语法验证保持全绿通过。

## 后续阶段

### P4：壁纸、调色与模板兼容

**前置：** R7–R12 完成；壁纸、主题与调色状态源及领域归属明确；生命周期已验证。

- 核对 Noctalia 模板、变量、过滤器和 `palette.toml` 字段，不自行发明兼容语法。
- 复用已验证的壁纸、M3 调色与模板算法；以源码证据决定 native/外部工具的必要性和失败降级。
- GTK、Fcitx、Kitty、Starship 与用户模板无需重写；用户覆盖不会被覆盖；写入失败可回滚且不破坏当前主题/壁纸状态。

### P5：完整宿主、部署与双轨生态

**前置：** P4 完成，六动作及核心 Shell 行为已验收。

- 验收 launcher、session、settings、clipboard、lock、wallpaper-random 六动作及兼容入口。
- 按原子复制、Dunder、manifest、快照、回滚和卸载契约接入可选部署流程。
- Noctalia 模式与自研模式按需运行；切换失败不损失配置、不留下受管残留。

### P6：整体验收与未来移植

**前置：** P5 完成。

- 固定机器、版本、分辨率、缩放和字体，记录冷/暖启动及稳态资源基线。
- 验收核心离线、缺插件/设备、锁屏、会话结束、SIGTERM、目标崩溃和失败恢复。
- 完成视觉、行为、资源和文档证据后，才接纳封存功能或多合成器移植。

## P4 实施记录（追加式，2026-10-06）

**状态：实现完成、契约测试全绿；行为与视觉验收待作者实机确认（待验收）。**

### M0 前置 spike（已完成）

- matugen 4.2.0 实测：`--json hex` 一次输出全 mode，`.colors` 与退役的内部 Tera
  模板 50 键同构（含 `source_color`）；`--source-color-index` 可用 → 采用
  「纯取色 + 脚本组装」方案，Tera 渲染路径全量退役。
- Noctalia 5.2.1 `noctalia theme <img> --scheme X --both -o` 离线可用，作为黄金参照；
  golden fixtures（确定性 ffmpeg 图像 + 参照输出）入库
  `shell/tests/fixtures/theme/`（再生命令见其 README）。
- matugen↔Noctalia scheme 映射：m3-tonal-spot/fruit-salad/rainbow/monochrome ↔
  scheme-* 全等；`m3-content ↔ scheme-content` 含已知 3 键分歧（见 M5）；
  vibrant/faithful/soft/muted/dysfunctional 为 Noctalia 自有算法，无对等。

### M1 契约层（已完成）

- `generate-matugen-colors.sh` 重写：单次 matugen 提取 → 双写
  `colors.json`（50 键热载契约不变）与 `palette-modes.json`（dark+light+source_color）；
  `--generated-home` 改为显式必传（ThemeService 传 `Paths.generatedHome`），
  消除旧 placeholder 依赖。`generate-matugen-previews.sh` 同步改 `--json`。
- 16 角色 palette JSON（Noctalia 自定义色板 schema，dark/light + terminal 段）
  由 `shared/utils/ThemePalette.js` 单点派生，TemplateService 原子写入
  `~/.config/noctalia/palettes/nyxuri.json`（受管生成物，用户自建色板不触碰）。

### M2 引擎收口（已完成）

- matugen 注册表资产（`assets/matugen/`）删除；新内置注册表
  `assets/templates/config.toml`（kitty/btop/starship vendor 自 Noctalia 5.2.1 MIT
  并品牌化为 nyxuri；gtk3/gtk4/niri_glow/palette_toml 指向共享池
  `~/.config/noctalia/templates/`——P4 不迁移池位置，留 P5 随部署接入处理）。
- yazi 模板全链删除；cava 设置项死条目一并清除。
- doctor 新增 `_check_matugen`：缺失报 WARN + 内置回退色说明，不阻断。
- kitty 落地机制改为 Noctalia 式 include 行管理（`themes/nyxuri.conf`），
  弃 `current-theme.conf` 整文件覆盖；starship apply 双向剥离 nyxuri/noctalia
  托管块，保证双 Shell 交替写时文件不积累第二块。

### M3 渲染层（已完成）

- `shared/utils/ThemeColor.js`：material-color-utilities 0.3.0（Apache-2.0）
  整合 vendor，往返精确；`ThemePalette.js`（terminal 22 token + 16 角色派生）、
  `TemplateExpr.js`（表达式子集渲染，块/过滤器/`palettes.*` 显式拒绝）。
- `MatugenTemplateService` 更名 `TemplateService`：注册表管理 + palette-modes
  热载 + 镜像写入 + 串行渲染队列（读→渲→原子写→hook，参数数组 +
  `TEMPLATE_DIR` 环境注入，失败按模板登记不阻塞队列）。
- terminal 派生规则（逆向并 golden 验证）：黑=`surface_variant`、红=`error`、
  绿=`primary`、黄=`secondary`、蓝=`tertiary`、magenta=`surface_tint`、
  cyan=`secondary_fixed_dim`、白=`on_surface`、bright 黑=`outline`；
  light 模式 magenta/cyan = dark 值在 tone 48.4 的 HCT 变体（参照引擎求解器
  微差，契约容差 ΔE00 ≤ 1.5，实测最差 1.44）。

### M4 深浅单一写手（已完成）

- 删除 `set-system-color-scheme.sh` 与 `configs/noctalia/theme-sync.sh`
  （manifest chmod、doctor 脚本清单、部署注释同步）；`configs/noctalia/README.md`
  现行事实节改写、历史 Problem Log 加注。
- `UiPreferences.writeSystemColorScheme` 改为代调 `nyxuri theme <mode>`
  （binHome 探测，缺失 → 内部照切 + i18n 明示）；观察回路保持只读。
- `ThemeService.setThemeMode` 加同值短路：CLI 经 IPC 回写时无回环。

### M5 色差实测（已完成，矩阵钉值）

- 分歧矩阵（solid fixture，matugen vs Noctalia golden）：dark tonal-spot 全等；
  light tonal-spot 与双 mode content 在 `on_{primary,secondary,tertiary,error}_container`
  分歧（Noctalia 将 container 前景色重锚定至 tone≈30，ΔE00 ≈ 10，可见）。
- 钉在 `tests/test_shell.py::TestP4ThemeEngineContract.test_extraction_diff_matrix`；
  对齐路径为镜像色板 + `noctalia msg color-scheme-set custom nyxuri`（文档化，
  未自动接线——是否长期切换 Noctalia 至 custom 属策略决策，留验收时拍板）。

### M6 验证（契约层全绿；行为证据待实机）

- 契约测试：`TestP4ThemeEngineContract`（qmltestrunner golden master 6 项 +
  MD3 向量 + 分歧矩阵）；`shell/tests/test_matugen_registry.sh` 重写为
  --json 管线行为测试（真实 matugen，缺依赖 exit 77）；宿主 550 测试全绿；
  `check.sh`（shellcheck/qml-lint/qml-format/lifecycle-audit）与分类测试
  111 项全绿。
- 行为证据（待实机）：壁纸切换→色板再生+模板渲染+镜像更新；深浅切换→CLI
  代调链路（GTK/Kvantum/kitty/glow 跟随）；kitty include、btop 信号、starship
  托管块；用户模板注册渲染与失败呈现。

### P4 遗留与边界

- 双 Shell 输出仲裁（ kitty 双 include、gtk.css 交替写）按「谁 active 谁写」
  运行；切换残留清理归 P5 部署域。
- 共享池位置迁移（`configs/theme/templates/` 中立化）需部署引擎配合，P5 处理。
- 后置收口（不阻断 P5）：MCU 全量 vendor 替换取色位、matugen 资产与命名清算。

## 已交付基线

以下只标记路线图改写前的历史基线，不替代后续行为验收：

| 阶段 | 历史交付 | 说明 |
| --- | --- | --- |
| R1–R3 | 状态/证据收口、启动闭包、品牌路径与构建边界 | 当前仍受新阶段回归门禁约束 |
| R4-C | 纯 QML 结构、Niri 单一状态入口、移除自有 C++ 构建链 | 结构变化不代表所有运行时生命周期已动态验证 |
| R5 | 资源清理、开发文档和分类测试 | 后续 Wiki 重置须保留仍有效的测试契约 |
| R6 | 天气资源精简、MPRIS 订阅轮询、定时器稳态治理 | 新增常驻行为仍需单独审计 |
| P3 | 功能恢复及结构整理历史 | 明细仅作归档追溯，不作为当前完成证据 |

## 当前门禁

- 不合并 PR #120，直至 R7 审查、修正与验收完成；其目标是接纳多 UI 能力，不是照单全收实现细节。
- 任何新依赖、直接副作用、跨域 singleton、常驻资源或未解释的视觉回退都需有明确 owner、理由和验证。
- 每个保留文件必须有真实消费者；每个设置项和动作必须有唯一业务 owner。
- Niri 运行态只允许单一服务状态源；模块不得复制窗口、工作区或输出状态。
- 新抽象必须减少重复、状态或生命周期复杂度；仅转发的文件不得作为结构性成果保留。
- 每阶段完成前源码、测试、资源、部署和文档状态相互一致；测试跳过与环境阻断单独报告。

## KM4 实施记录（追加式，2026-10-17）

**状态：M1–M6 实现完成、全量契约测试绿；行为、视觉与六动作实机验收待作者确认。**
阶段台账在根 ROADMAP；本节按台账约定留可复现证据。

### M1 引擎侧（已完成，此前提交 afc781b）

- registry 命名空间根（`units/` → 裸 ID，`shell/units/` → `shell.` 前缀）；12 个
  Shell 单元 `runtime = true` 蓝图；`unit-changed` 事件端口 + `desktop/bridge.py`
  投递（`qs ipc call unit reload`，无订阅者 no-op）；契约同步 unit-model §6 /
  manifest-schema。

### M2 微内核宿主（已完成）

- `app/services/StateProjection.qml`：FileView 只读挂 `Paths.stateHome/state.json`
  （与 ledger 同一文件）；`isEnabled()` 无记录 = 默认启用；账本解析失败 = `degraded`
  全启用降级；`watchChanges: false`——重投影只发生在启动与 `unit` IPC 事件。
- `app/UnitCatalog.qml`：12 单元 × 六插槽目录（id/label/slot/source），堆叠序保持
  旧 AppShell 声明序；`app/SlotHost.qml`：`Repeater + Loader` 目录驱动装配，
  `active = slotActive(unit)`。
- `AppShell.qml` 377 → 238 行：零按名实例化；宿主保留通用 IPC
  （unit/shell/theme/shortcut-map/wallpaper——wallpaper 是能力面，视觉单元 off
  不影响 set/random 语义）+ 宿主级意图源（HotCorners）+ lock 冻结 Binding +
  IdleService 降级接线。搜索目录执行器留在宿主（模块能力桥接），网关自有意图
  归 `ActionGateway.executeIntent()`（unit-model §6 命名兑现）。
- 单元自有 IPC 迁入单元根：lock→`Lock.qml`、power-menu→`SessionHost.qml`、
  spotlight→`LauncherHost.qml`、control-center+settings→`SettingsHost.qml`
  （keystone 原已自有）。宿主引用倒置：Lock/SettingsHost/Keystone/Sidebars
  自注册 ActionGateway（onCompleted 注册 / onDestruction 注销），
  `lockEngaged` 成网关只读安全事实。
- 槽仲裁（宿主唯一冲突裁决点）：lock 持有期禁卸载（`off` 延迟至解锁）；
  keystone 在场独占 `popup:notification` 槽（拆掉 `!keystoneEnabled` 私有互斥）。
- 降级：`shell.lock` off → idle 锁请求报真实失败（横幅可见）；无锁挂起直接执行
  （不再 park 等 `secured()` 8 秒超时）；`shell.wallpaper` off → 合成器背景透出。
- `DesktopCardHost` 原宿主侧数据门（desktopCardIds）移入单元（`model: []` 门），
  槽装载保持纯存在性。

### M3 单一开关真相（已完成）

- `app/services/UnitControlService.qml`：Process 参数数组派发
  `nyxuri on/off shell.<domain>`（binHome 探测、15s 有界 watchdog、失败显横幅）；
  lock 持有期 `canToggle` 拒绝。UI 零乐观翻转。
- `ShellPage` 模块区改 12 单元全景开关（Repeater over UnitCatalog）+ 应用中/失败/
  账本降级横幅；`SettingsControlCatalog` keystone/bar/dock 开关改走 UnitControl；
  子页（GeneralBarPage/KeystonePage/DockPage）私有开关移除（单一投影面）。
- 私有开关状态干净断裂退役（拍板：不迁移旧值）：PersonalizationConfig 删
  `barEnabled`/`keystoneEnabled`（属性/toJson/loadFromObject），残留旧键由既有的
  repair-on-load 重写自然清除；DockModel/DockService 删 `enabled` 选项，
  `DockService.enabled` 变账本投影读（后台订阅随之精确 gate）。
- 死刑清单登记 + 执法（unit-model §7）：Shell 私有开关字段、AppShell 硬编码组件
  与宿主代管单元 IPC、noctalia 命名空间共享池。

### M4 闭包与证据（静态/契约层完成）

- `shell/tests/test_unit_catalog.py`（+11 契约）：目录↔目录（ids ≡ `shell/units/`）、
  label↔manifest、插槽六分类、source 存在性、宿主闭包（AppShell 零单元组件、
  SlotHost 唯一装配点、lock 安全规则原文）、事件回路（bridge 原文 ↔ `target: "unit"`
  ↔ StateProjection 只读）、开关动词回路（UnitControl 无 state.json 写入）。
- 旧架构契约测试重写为 KM4 语义：`test_r2_startup_closure_and_lazy_hosts`（槽驱动
  闭包）、`test_r9_feature_toggles`（存在性 = 投影）、`test_r10_action_gateway`
  （executeIntent + 单元自有 IPC）、`test_p3_notification_fallback`（槽仲裁）、
  `test_p3_settings_wiring`（自注册）、`test_unit_model.test_shell_coordination`
  （§6 三条 + 迁移断言）。
- `run-tests.py` 陈旧 import 修复（`tests.test_shell` → `tests.shell.test_shell`，
  KM3.5 测试镜像树遗留——分类套件此前在 main 上整体不可运行）。
- 宿主 118 分类测试 + 引擎 966 测试 + check.sh（qml-lint advisory 与存量同类）
  + i18n audit 全绿。

### M5 P5 平移项（已完成）

- 共享池中立化：`units/noctalia/templates/`（5 文件）→ 新 `units/theme/` 单元
  （`target = "~/.config/nyxuri/templates"` + `merge = true` 共享生活区：用户已改
  模板永不覆盖，off 只撤蓝图具名文件）；`noctalia-config.toml` 5 处 input_path 与
  shell `assets/templates/config.toml` 4 处 input_path 同源改指新池；部署流程
  （install/update/test）自动 `on theme`（`deploy.enable_theme_unit`，镜像
  wallpapers 模式）；蓝图 12 → 13 目录。
- 双 Shell 输出仲裁：kitty include 去重 + noctalia BEGIN_KITTY_THEME 块剥离既有
  （`kitty-apply.sh`）；gtk.css/niri colors 同池同输出，切换后活动 Shell 启动即
  全量重渲（ThemeService.reloadColors 启动路径），无跨 Shell 受管残留。
- 顺带清算（shell/KNOWN-ISSUES）：quickshell 入根 `catalog.toml`（deps 菜单 +
  gen-deps optdepends 同源）；修复 KM3.5 搬家遗留的 PKGBUILD 生成标记 stale
  （`nyxuri/packaging/` → `packaging/`）导致 `gen-deps --update` 静默 no-op 的
  预存 bug；`nyxuri-shell` 卸载残留复核——清理代码已在，沙箱实证
  `uninstall --all` 双软链清零，条目过时勾销。TUI 缺口按拍板保留不动。

### M6 契约与文档（已完成）

- unit-model §6 兑现自身承诺：插槽分类学迁 `shell/AGENTS.md`（微内核宿主/六插槽/
  数据驱动装载/单一开关真相/单元自有 IPC/降级语义），§6 只留内核三条 + 内核侧
  承载；§7 死刑清单补 KM4 执法三行。
- overview.md 蓝图数、architecture-matrix 池路径、units/noctalia README、
  install.sh 蓝图卫 Statement、两级 ROADMAP 同步。
- 已知边界（如实）：mango.conf 模板仅 noctalia 侧注册渲染，nyxuri TemplateService
  未加 mango 条目——双合成器过渡形态既有债务（delayed-decisions 在册），不随
  池迁移扩大战场。

### 运行时调试记录（2026-10-17，实机首切失败定位）

首次实机 `nyxuri shell switch` 探针超时回滚。离屏（offscreen）实跑替代 qmllint
（其对 Quickshell 合成 qmldir 全盲，322 条 advisory 淹没了真错）逐层定位；随后
接入 LogService（会话日志环 + `qs ipc call shell log` + 设置页会话日志节 +
state/logs/shell.log）后，日志点失踪暴露出第三个根因（缓存陈旧化）。共四个
独立缺陷、全部已修并有干净启动与全链路证据：

1. **qs-import 装载缺陷**：Loader 装载的组件首次解析 qs.* import 图不可靠，
   败者不确定地报「module not installed / X is not a type」整单元暴毙（与
   磁盘缓存无关，复现稳定）。修复：SlotHost 静态预热 import 12 个单元模块
   ——只注册不实例化，零实例化契约不变。
2. **QML 磁盘缓存陈旧化**：quickshell qmlcache 在源码改动后仍供应旧编译
   产物——新旧代码混跑（「改了没生效」的另一半真相；曾使诊断日志点整体
   失踪）。修复：nyxuri-shell wrapper 每次启动清空 qmlcache。实测注意：
   `QML_DISABLE_DISK_CACHE=1` 不可替代——无缓存写入时每次 Loader 装载都会
   重新触发缺陷 1（冷编译 + 缓存写入的组合反而干净）。
3. **IpcHandler 模块归属**：0.3.2 的 IpcHandler 挂在 Quickshell.Io；三个新增
   handler 的单元根（Session/Settings/Launcher）缺 `import Quickshell.Io`，
   目标静默消失（mod+i 无响应的直接原因）。已补。
4. **DockModel decodeConfig 严格校验回归**：退役 `enabled` key 导致现存
   dock.json 全员被拒读（「无法读取 Dock 设置」横幅）。修复：退役/未知
   key 丢弃而非拒读，损坏值维持原拒绝语义。

修复后同机实测：零类型错误、READY→IPC_READY 46ms；IPC 面全通——`unit reload`
回 OK、`control-center toggle` OPENING/CLOSING、`spotlight toggle` OPENING、
`shell isReady` true；`nyxuri on/off shell.bar` 经 bridge 端到端驱动运行中实例
无错误。两项约束已登记 shell/AGENTS.md（quickshell 升级后重估）。

### 待实机验收清单（作者签字项）

1. 冷启动闭包：`off` 若干单元后启动 quickshell，未启用域零窗口/零后台；
2. 开关回路：Shell 设置页翻转 12 单元开关 ↔ `state.json` 落账 ↔ 界面投影
   （含失败横幅、lock 持有期禁关）；
3. lock 安全：锁屏中 `off shell.lock` 被拒、`unit reload` 不撕锁、解锁后摘除；
4. 六动作：`nyxuri-shell --action launcher|session|settings|clipboard|lock|wallpaper-random`
   全通过，对应单元 off 时得到真实失败而非假成功；
5. 池迁移：实机 `nyxuri on theme` 后 `~/.config/nyxuri/templates/` 五文件落位，
   双 Shell 主题渲染正常，旧 `~/.config/noctalia/templates/` 随 noctalia 重部署
   自然消失；
6. Noctalia + Wallpaper Picker 双轨互不干扰、各自纯白（P5 平移验收项）。

## T3 实施记录（追加式，2026-10-24）

### M0 配置轴 3 ➔ 2 收敛与路由元数据（已完成）

**实现**：
- `PersonalizationConfig.settingsPanelStyles` 收敛为 `default` + `dashboard` 两值；
  历史配置中的 `"minimal"` 经既有 `normalizedOption(..., "default")` 在 load 与
  setValue 两条通路上自动折叠为 `default`，无特判分支，不主动写回文件。
- 消费面收缩：`ControlCenterWindow` 剥离 `isMinimal`/`styleScale` 及 7 处三元
  分支（尺寸全落 default 档）；`SettingsPanelStyleCard` 删硬编码 minimal 选项；
  `DashboardStyleCard` 删 `decoration.minimal`；`DashboardSettingsCatalog` 关键词
  去 minimal；`zh_CN.toml` 清 3 个死键（Minimal / Compact rail / Compact overlay）。
- 路由元数据：`settings-routes.json` 全部 20 条路由补顶层 `description`（英文
  源串，M2 NavPane 双行导航副标消费；数据随 catalog 透传，`render()` 不改）。
  compiler `required` 增补 `description` 必填——缺描述在生成时即失败。
- 基线测试：新增 `tests/shell/test_settings_shell.py`（轴恰两值、折叠通路保持、
  `"minimal"` 零存活消费者、路由描述非空）；
  `shell/tests/test_search_catalog.py` fixtures 同步并新增缺描述拒绝用例。

**验证**：`tests/shell` 130 绿（11 跳过 = 基线）；`shell.tests.test_search_catalog`
+ `test_i18n_catalog` 10 绿；`check.sh` changed scope 全绿（104 advisory 为既有
基线）；lifecycle-audit clean。`SearchCatalog.js` 已重新生成（+40 行，纯数据）。

**验收（2026-10-25）**：作者实机复核通过，M0 转已完成。

### M1 偏好原子套件纯 QML 拷入与重构（已完成，2026-10-24）

**实现**（11 原件全落 `shell/units/settings/controls/`，100% 纯 QML/JS，
零 Caelestia/Quickshell-native 依赖）：
- `ConnectedRect`：first/last 大圆角、中间 extraSmall 平接的连通基座，
  驱动全部行卡分组形态（`m3surfaceContainer`）。
- `PreferenceToggle`：ConnectedRect 行 + 双行文本 + `StyledSwitch` 药丸；
  整行 MouseArea 互补命中区（开关保有自己的 hit area，点文本同样切换），
  全行 StateLayer 按压反馈。
- `PreferenceSlider`：图标 + 主标 + 当前值 + 全宽纤细滑块。滑块按
  Caelestia StyledSlider 原件重构为无样式 `QtQuick.Templates` Slider
  （视觉全在 contentItem：渐隐剩余轨、端点圆点、按压生长细柄、拖拽
  Binding 覆写 pos 实现指跟手）；外包滚轮条带以 `wheelStep` 微调，
  滚轮不再滚动页面。
- `PreferenceInput`：双行标签 + 内嵌圆角输入框（焦点呼吸边框 1→2px
  primary、错误态翻转 error 色）+ 清除按钮 + validate（RegExp/函数）/
  errorText/`Component.onDestruction` 未提交编辑 flush——关页不丢输入。
- `PreferenceSelect`：`SplitMenuButton` 药丸桥接（model/currentValue/
  selected），合成器 input region 由页面注入（默认 null，原子不读
  app 服务）。
- `PreferenceStepper`：`MaterialStepper` 桥接（- 数值 +，按住重复），
  moved(int) 语义与底层 valueModified 一致。
- `PreferenceAction`：图标 + 双行文本 + 默认 chevron_right 尾箭头；
  副标 `animateChange` 滚动换值；禁用态 0.5 透明度动画。
- `PreferenceInfo`：纯只读属性行（图标 + 属性名 + 右对齐值），
  契约测试钉死无 MouseArea/StateLayer/clicked。
- `PreferenceHeader`：卡片组上方小节标（labelMedium 辅助色，
  `first` 免顶距并按父列 spacing 补偿）。
- `NexusSearchBar`：全圆角胶囊搜索框（search/clear 图标、聚焦呼吸
  边框、清除按钮随文本淡入）；root 即 TextField，消费方直绑
  text/accepted。
- `NexusPageBase`：详情页脚手架——大标题（titleLarge）+ isSubPage
  返回箭头（`backRequested` 信号，导航状态留在宿主，M2 接线）+
  maxContentWidth 封顶的滚动列（`StyledFlickable`，default property
  contentChild 注入 contentItem）。
- 桥接真相：全部走 `Appearance.m3colors/rounding/spacing`、
  `Typography`、`Metrics`、`Fonts`、`I18n`；零硬编码色值/字体。
  行节奏：panelPadding(20) 横距、spacing.medium(16) 纵距、
  spacing.small(8) 内距（对位 Caelestia 20/16/12 节奏，Nyxuri 值域）。
- KM4.6 预热规则落实：新合成池 `qs.units.settings.controls` 进
  SlotHost 预热名单（无顶层消费者的 qs.* 池首次解析不得落在
  Loader 内）。
- i18n：新增 `"Go back" = "返回"`；清除/搜索复用既有键。

**验证**：新增 `tests/shell/test_preference_atoms.py` 17 测试（池形状
恰 11 文件、无上游/副作用导入、零硬编码色、连通圆角契约、各原子 API
面钉死、搜索胶囊/页面脚手架契约、SlotHost 预热与 i18n 键）；
`tests/shell` 全量 147 绿（11 跳过 = 基线）；`test_i18n_catalog` +
`test_search_catalog` 10 绿；`check.sh` changed scope 全绿
（qml-lint 161 advisory 全为既有 missing-property 类——动态 QtObject
token 的已知限制，全库 --all 同类 3902 条为基线；unqualified 与
id-shadows（MouseArea.drag 遮蔽）已修零）；lifecycle-audit clean；
qmlformat 全量格式化通过。

**验收（2026-10-25）**：作者实机复核通过（比例、动画手感、StateLayer
反馈；页面消费者随 M3 接入），M1 转已完成。

### M2 视窗外壳与 NavPane 双行导航骨架（已完成，2026-10-24）

**实现**（chrome-only 重塑，业务面零改动）：
- `ControlCenterWindow` 重写外壳：退役 titlebar 框与 `navExpanded` 展开
  轨道；无边框 `rounding.extraLarge(28)` 视窗 + 既有 `CompositorBlurRegion`；
  顶部仅留极简拖拽带（DragHandler → `startSystemMove`）与右上角内嵌
  关闭按钮；外部 API 面（`openPage`/`openPageSection`/`prepareSearchTarget`/
  `advanceSearchTarget`/`currentRouteId`/`popoutClosed`/child-window 清理）
  与 `title: "nyxuri-settings"`（`focusWindow` 按名匹配）原样钉死。
- `NexusNavPane.qml`（units/settings 根，不开新 qs.* 池、预热零变更）：
  顶部 `NexusSearchBar` → 分组连通列表（Flickable）→ 底部两条
  `PreferenceAction` 配置快捷动作（编辑/复制路径，复制走既有 1400ms
  toast 键）。分组为 QML 侧呈现表（个性化/桌面/网络与设备/搜索与输入/
  系统，5 组 × 16 条顶层路由），表外 id 落尾部无标组兜底，改名不孤儿。
- `NexusNavRow.qml`：双行导航行——圆形强调色徽章（激活 primary /
  常态 secondaryContainer）+ DemiBold 主标 + 副标描述；激活整行
  secondaryContainer 胶囊、按压圆角收缩形变（对位参考树 NavLocations
  的 RadiusBehavior）；激活行自动滚入视野（`ensureRowVisible`）。
- 药丸搜索双通路：输入实时过滤导航行（title/description/sourceTitle/
  aliases 归一匹配）；同时弹层列出匹配的**深层**条目（`path.length > 1`
  且 `available()`，上限 8），点选/回车兜底走既有
  `SettingsBackend.openSearch` 深链（唯一业务 owner 保持在窗口）；
  Enter 优先首个可见路由，Esc 清空。
- `ConnectedRect` 增 `uniformRadius`（默认 -1 不生效；≥0 四角统一），
  承载激活/按压形变；四角加 radius Behavior，分组重排时组形平滑过渡。
- 路由描述翻译通路补全：`generate-search-catalog.py` 的 `description(id)`
  增设 settings 条目（路由）cases，`SpotlightCatalog.description(id)` 桥
  接；20 条路由描述 + 分组标签 + 快捷动作文案共 24 键补入 zh_CN。
- 处决 4 文件：`NavigationRailButton.qml`、`NavigationRailTabArray.qml`、
  `NavigationRailExpandButton.qml`、`FloatingActionButton.qml`（均唯一
  消费者旧 chrome，死刑断言进测试；`references/` 参考树不计）。

**验证**：新增 `tests/shell/test_settings_navpane.py` 17 测试（死刑断言、
窗口 API 面钉死、title 稳定性、chrome 事实、NavPane 组合原子、分组
全覆盖、零硬编码色、i18n 键）；`test_preference_atoms` 同步
uniformRadius 契约（断言空白不敏感化，钉语义不钉 qmlformat 换行）；
`tests/shell` 164 绿（11 跳过 = 基线）；`shell/tests` 81 绿（含
search-catalog 契约与 i18n 完整性）；check.sh changed scope 全绿
（104 advisory 全为既有 missing-property 基线）；lifecycle-audit clean；
qmlformat 全量格式化通过。

**验收（2026-10-25）**：作者实机复核通过（连通组形态、激活胶囊形变、拖拽、
路由标题 switchAnim；后续 fidelity 修订见下），M2 转已完成。

### M2-fidelity 修订：逐项对齐 Caelestia 实测值 + About 页（已完成，2026-10-25）

> 起因：作者对照实机截图指出与原版差距大（搜索框大小/窗口圆角/胶囊
> 形变/搜索结果真实性四项）。逐行比对参考树与 C++ 侧 tokens.hpp 后
> 全量修订；值全部以原版 token 实测为准。

**实现**：
- **token 扩充**：`Appearance.rounding` 增 `medium: 16`（窗口圆角 =
  Caelestia `rounding.large`）与 `extraLargeIncreased: 32`（激活胶囊），
  填自家梯子空位、零改名零冲突；按压收缩用既有 `small`(12)。
- **搜索框对齐原版**：无边框（原版 StyledRect border.width=0，NavPane
  只绑不可见的 border.color）、背景 surfaceContainerLowest、高度=内容
  +32 节奏、图标 `clear`（原为 `close`，杜撰）、未聚焦按压 StateLayer、
  图标边距 20/12；**杜撰的 1px 边框与聚焦呼吸边框处决**。
- **搜索框回归原版占位**：查明原版 `searchOpen` 全树零消费者、无任何
  结果 UI——M2 的过滤+建议弹层属 Nyxuri 原创，按拍板处决（routeMatches/
  suggestions/弹层/Enter-Esc 全灭），设置内搜索转后续独立立项（深链
  机器保留给 Spotlight）。占位钉死进测试（相关函数名死刑断言）。
- **NavRow 对值修正**：激活 `extraLargeIncreased(32)`、按压 `small(12)`、
  组边 28/中间 4 不变；**行距 4px**（原为 0 紧贴）+ 组间 +12px；未激活
  底色 `colSurfaceContainerHigh`（原 m3surfaceContainer 错值）；标题
  bodyMedium **恒定 Normal 恒定色**（原 bodyLarge+激活 DemiBold+变色，
  双杜撰）；描述 labelSmall；行内距 16、图标距 12；徽章 fillHeight
  ±1 出血、图标 grade 25（MaterialSymbol 增 GRAD 变量轴支持）。
- **分类纯几何**：原版 NavLocations **无分组标题**（杜撰的 PreferenceHeader
  导航标签移除）；单列扁平 + groupStart 驱动组间间隙与连通首尾；死键
  "Network & devices"/"Search & input" 清除。
- **窗口对齐**：圆角 28→`medium(16)`、去 1px 描边（原版无边框）；尺寸
  = 屏高×0.7、宽=高×16:9、min 800×500（原固定 980×665）；关闭钮对齐
  windowBtn（12px 圆角衬底 surfaceContainerLow、hover 变 m3error、按压
  scale 0.8、无 StateLayer）。
- **切页动画对齐 Pages.qml**：容器级淡出 200ms → 方向感知垂直 28px 滑入
  300ms（导航序向决定进出轴向）；`SettingsPageHost` 增
  `animationsEnabled` 开关（窗口侧关内部层动画，宿主仍管异步加载与
  搜索重试）；路由标题对齐 `title.large` 22px Medium。
- **渐隐列表**：`VerticalFadeFlickable` 纯 QML 移植（Mask+Gradient 渐隐
  遮罩 + 内容不足时渐隐收起）入 `shared/controls`；导航列表去滚动条。
- **About 页（新增需求）**：路由 `about`（icon `info`，导航底部独立分组）
  + `AboutPage.qml`——hero 连通卡（夜弧记号 + Nyxuri Shell + Quickshell
  版本）+ System 段（Hostname/Device/Distro/Kernel/Firmware）+ Software
  段（Quickshell/Qt/合成器）；数据全取 `SystemIdentityService`，版本探针
  （`quickshell --version` 定参）按需归服务层单次缓存（LIFE002/008 审计
  纠偏：视图零进程）；首个纯 M1 原子页面，M3 打样。引擎无版本通道，
  hero 版本行用 Shell 运行时（Quickshell）版本，如实映射。
- i18n：+8 键（About/Software/Hostname/Device/Distro/Firmware/Compositor/
  路由描述），-2 死键；路由描述经 catalog `description(id)` 翻译桥（生成
  器 settings 条目补 cases）。

**验证**：`tests/shell` 170 绿（11 跳过 = 基线；navpane 契约重写：搜索
占位钉死、原版比例/圆角/形变值钉死、About 路由与命令形状钉死）；
`shell/tests` 81 绿（catalog 路由集合补 about、死键清零）；check.sh
changed scope 全绿（249 advisory = missing-property 基线类 + 2 既有
singleton 提示；SettingsPageHost `id: layer` 遮蔽顺手正名
`pageLayer`）；qmlformat 全量通过。

**验收（2026-10-25）**：作者实机复核通过（搜索框比例、胶囊 32/12 形变、
渐隐列表、方向感知切页、About 页；后续像素级修订见第二轮）。

**事故修复（2026-10-25，mod+i 失灵）**：`FloatingWindow.minimumWidth/
Height` 并非 Quickshell 属性（正名 `minimumSize`），误赋值使 settings
单元 compiled empty、IPC 目标消失——已改 `minimumSize: Qt.size(800, 500)`
+ 尺寸下限并入 implicit 计算；同场修 `TapHandler.hovered` 运行时
undefined（hover 态改 `HoverHandler`）。两条陷阱钉进测试与
shell/AGENTS Quickshell 运行时约束 ④；`lint-qml.sh` import 集补 Quickshell
插件路径（注：qs.* VFS 混合导入下 qmllint 仍不做成员校验，Quickshell
API 面改动以实机为准）。IPC 实测 `--action settings` 返回 OPENING。

### M2-fidelity 第二轮：像素级对齐 + 双色分区 chrome（已完成，2026-10-25）

> 起因：作者实机复核提出三项（导航行过宽且右侧页面无法显示／全部
> 字体控件尺寸／关闭钮不对），要求逐细节对准原版。

**诊断（实测证据）**：
- `niri msg` 实测窗口 **800×1016**：`minimumSize` 赋值在 Quickshell
  0.3.2 把宽度钉死在下限（高度未受影响）——窗口半宽导致详情区仅
  ~430px，老页面挤爆；"导航过宽 + 右侧无法显示"同根因。
- 全局 0.85 缩放 vs 原版原生值的系统性差距（搜索框 48 vs 53px、图标
  20.4 vs 24、行高 56 vs 66、字号全线 -15%）。
- 关闭钮位置/尺寸/按压三处不符；且查明原版窗口为**双色分区**
  （BlobGroup 单色实证：左区面板 + 12px 框带 + 关闭钮同用
  surfaceContainerLow，中部 m3surface 承载页面）。

**实现**：
- **`NexusStyle.qml`**（units/settings 单例）：tokens.hpp + 字号权重 +
  Nexus 比例常量 1:1 移植，设置界面（chrome + 11 原子 + About）整体
  **脱离 0.85 缩放**；全部 `small+xSmall=12` 式组合算术消灭；原子池
  新契约禁 `Typography.*`/`Metrics.*`（颜色/动画仍归 Appearance）。
- **窗口 chrome 重构**：双色分区纯 QML 复刻——左区矩形（导航宽+32、
  左角 16）+ 关闭钮与框带同色融合；详情区按 Pages.qml 锚位（框带 12 +
  内距 16 = 窗边 28、距左区 28）；**size minimums 全面禁止赋值**
  （Quickshell 0.3.2 陷阱，下限由 Math.max 承担，测试钉死）。
- **关闭钮**：贴角零边距、36×32、r12、24px 图标、仅图标缩压 0.8、
  hover error 红、无 StateLayer、Accessible 保留。
- **NavPane 宽度 bug**：三边锚接漏设 width 退化成内容隐式宽——补
  `width: navPaneWidth`（实机坐实修复）。
- **搜索框/行/原子/About 全值归位**：53px 节奏、24/20 图标、14/11 字
  号、行内距 16-12、按压 12/激活 32 圆角、hero 28px 记号 48px。
- 拖拽：左区面板 + 详情标题带双 DragHandler。

**验证**：`tests/shell` 175 绿（11 跳过 = 基线；新增 NexusStyle 逐值
对照 tokens.hpp 的 parity 测试 + 双区 chrome/关闭钮/禁 minimums 契约）；
`shell/tests` 81 绿；check.sh changed scope 全绿；qmlformat 22 文件通过；
实机 IPC OPENING/CLOSING 双向、窗口宽度恢复（niri 按应用记忆用户拖动
尺寸 1664×1047 为用户偏好保留）。

**验收（2026-10-25）**：作者实机复核通过（分区、搜索框 53px、行高 66、
窗口宽度恢复）。

### M2-fidelity 第三轮：作者三项裁决 + About 页静默死亡修复（已完成，2026-10-25）

**作者裁决的刻意偏离原版**（钉死防未来对照回改）：
- 导航宽度：原版 `min(600, 窗宽/3)`（33%）观感偏宽——改 **`min(480, 窗宽/4)`**
  （稳定 25%），`NexusStyle.maxNavWidth` 600→480，测试钉死公式。
- 配置快捷动作：原版本无 footer，我们的扩展在导航底部观感突兀——从
  `NexusNavPane` 处决（信号/属性全清），**迁入 About 页「配置」段**（两条
  `PreferenceAction` 直调 `ApplicationService`/剪贴板，ShellPage 先例；
  复制反馈 = 行内副标 "Path copied" + 页面内 Timer）。
- 关闭按钮：原版有 windowBtn，作者裁决**完全不要**——贴角芯片处决，
  chrome 只剩左区面板；关窗走 mod+i toggle / 合成器；`"Close"` 键其余
  5 处消费者不受影响。

**About 页静默死亡修复（运行时日志实锤）**：
- `NexusPageBase` 的 default property 是单 `Item`（contentChild）——页面根
  直接挂 `Timer` 触发 "Cannot assign Timer to QQuickItem*" 类型错误 →
  整页实例化失败 → 宿主保留旧页、标题仍随路由更新（作者现象：动画重放、
  内容停在上页、标题已是"关于"）。修复：Timer 移入内容列（ColumnLayout
  data 接受非可视子项）；陷阱注释钉在代码位。
- 同场修 `Qt.version`（Quickshell QML 全局无此属性，undefined 静默击穿
  QString 绑定）→ 正名 **`Qt.qmlVersion`**，日志归零。

**验证**：`tests/shell` 177 绿（11 跳过 = 基线；导航宽 /4+480、关闭钮死刑、
NavPane 无 footer、About 配置段四组新契约）；`shell/tests` 81 绿；check.sh
changed scope 全绿；qmlformat 通过；实机 `--ipc settings open about`
日志零警告（Timer/Qt.version 两类错误前后对照）。

**追修（同日）**：About 页"双关于"——窗口路由标题垫片与 NexusPageBase
自带标题叠加。定则**标题归页面**：`NexusPageBase` 暴露
`rendersPageTitle`，窗口垫片对自绘标题页自动退位（隐藏 + 高度塌缩，
旧页面继续用垫片）；此即 M3 全页面化后的通用机制。另：Quickshell 的
QML 全局无任何 Qt 版本属性（`Qt.version`/`qtVersion`/`qmlVersion` 三者
皆 undefined，首次"干净"系旧实例未重载假象）——Software 段删 Qt 行
（Quickshell + 合成器），注释钉因。实机两轮开合日志零警告。

### M3 核心页面首批积木化翻新（待验收，2026-10-25）

> 范围拍板（作者裁决）：Gamma 全量 + DisplayConfiguration 行级归原子
> （画布/事务流/高级区/缩放对话框保留，深度重设计留 M4）；M0–M2 同日
> 作者实机过目转已完成。

**实现**（四页一页一 commit，About 页模式推广）：
- **通用模式**：`NexusPageBase` 脚手架（自绘大标题 → 窗口垫片退位）+
  `PreferenceHeader` 小节标 + 连通组原子行（接缝 `extraSmall/2`=2px，
  无组容器）；`searchLeaf`/`parentModal`/`presentationActive`/
  `navigateRequested`/`closeChildWindows` 窗口契约面逐页保命；
  `SettingsSearchAnchor` 声明字节级不变（catalog 零重生成）；非视觉
  子项（Timer/弹窗/Binding/Connections）一律挂内容列（About 事故定则）；
  几何只用 `NexusStyle`，颜色只用 m3 系。
- **AccountPage**（618→837 行重构）：hero 保留 `AccountProfileHeader`；
  语言/蓝牙/快捷键/个性化四组归原子（select×2 注入 PopupInputRegion、
  toggle、action）；设备行（图标+双行+连接钮+溢出菜单）与壁纸 6 格
  快选为原子无形状的 sanctioned 自定义行；MaterialCard 双列布局退役
  （Nexus 单列）。
- **ThemePage**（1007→约 900 行）：透明度/模糊/锁屏/光标（主题选择器
  包 ConnectedRect、尺寸滑杆、双隐藏）/图标主题/四字体归原子（滑杆
  值显示含 Off/毫秒语义）；页内私有 Section/ToggleSettingRow/
  SliderSettingRow/SearchSelectSettingRow 四件套处决；预览卡对、
  面板样式卡、matugen 色板按钮组、Super 键键帽、模板列表（SettingsRow
  平行清单入单卡）保留；requestTemplateDeletion 对外 API 不动。
- **WallpaperPage**（1010→约 950 行）：预览 hero×2、循环/填充/转场
  按钮组、Bézier 编辑器+坐标对话框、文件浏览器/取色器×2 保留；
  Per-monitor/Overview 开关、输出选择×2、视差四开关、缩放/行程、
  图像效果四滑杆归原子；chartSide 下限 360→240 适配 800 封顶列宽。
- **Displays**：壳声明 `rendersPageTitle: true` 令窗口垫片退位，子页
  各自渲染大标题（SpotlightCatalog title 桥）；GammaControlPage 全量
  原子化（`SidebarFlickable`/gapFor/pullExpansion 机制随页退役；时间
  输入正则校验、经纬度范围函数校验、只读状态行归 `PreferenceInfo`；
  first/last 随可见性动态绑定保连通几何）；DisplayConfigurationPage
  行级归原子（DisplayChoice×5→PreferenceSelect、Enabled 行→Toggle、
  逻辑坐标→Input(smallField)、高级展开→Action；画布+事务栏+高级/
  热角区块+缩放对话框保留，对话框 token 换 NexusStyle；滚轮让位 Binding
  `flickable.interactive`）。
- i18n：新增 Color scheme 键；死键三批清除（Choose language/Choose
  color mode/Choose icon theme/Select * font×4/Hide the cursor after
  inactivity…/Select output/Desktop|Overview wallpaper output/Enable
  vertical parallax first/The current transition does not use */过渡
  tooltip 等 16 键）。
- 旧组件生态核查：SidebarFlickable（sidebars 仍在用）、
  GeneralSliderSetting（Dock/Keystone 仍在用）、DisplayChoice（高级/
  热角区块仍在用）、SettingsSection（未翻新页面仍在用）全部保留，
  零消费者文件为零——M4 全页面化时再清算。

**验证**：新增 `tests/shell/test_settings_pages.py` 28 测试（四页+壳：
脚手架/标题、窗口契约面、锚 id 钉死、原子在场、业务 owner 钉死、
sanctioned 自定义件在场、页内私有行组件与旧词汇死刑、壳路由保命）；
`tests/shell` 206 绿（11 跳过 = 基线）；`shell.tests` 10 绿；
check.sh changed scope 全绿（27 advisory = 既有 missing-property 基线）；
qmlformat 全量通过；lifecycle-audit clean。

**待验收**：实机视觉/交互（四页连通组形态、select 药丸菜单越界输入
区域、滑杆拖拽/滚轮、Gamma 动态分组几何、DisplayConfig 事务流与新行
的交互、深链搜索锚滚动定位）；深链回归（Spotlight→displays.gamma
深两级路径）。M4（全页面覆盖与废弃代码清算）待开始。

**修订（2026-10-25，作者 M3 验收反馈）**：Account 壁纸快选格子仍按旧
~450px MaterialCard 调参（152px 上限），进 800px Nexus 列后被
GridLayout 拉伸、比例失真且两侧空洞。改自适应满宽条：列数 ≥640px 取
6 否则 3（6 项恒整除铺满，无尾格无死区），格宽=(行宽-缝)/列数、5:4
恒定，`wallpaperPreviewMaximumWidth` 处决；当前壁纸叠 2px primary 内缩
描边选中态；空态占位 `columnSpan` 跨全列。列数公式与 152 上限死刑钉
进 test_settings_pages（207 绿）。

### S0-4 资产收编与实机验收·收窄版（已收口，2026-11-01）

> 拍板：dashboard 双轨**终局保留**（退出功能阉割档候选）；「页面内容收编进各
> 插件」依赖 S0-3 去中心化落位，挪入 S0-3；本站先行收口清算 + 收编核查 + M3/M4
> 机器验收证据。执行序调整为 S0-4（收窄版）→ S0-3，站号不动。`shell/archive/`
> 作者裁决保留，补 README 封存登记（引用关系：test_shell_architecture 落位契约
> 钉住两份服务文件存在性，动 archive 必须先动测试）。

**清算**：`ui/MaterialCard.qml`（M3 后零消费者，LEGACY_VOCABULARY 死刑词表
保留防复活）、`ui/SidebarStagger.qml`（抽屉删除后零消费者）处决；
`plugins/settings/AppBrowserPopup.qml`（autostart 页伴生弹窗，唯一消费者在
archive）迁 `archive/settings/autostart/` 与家族同放。零消费者扫描（词边界，
含 manifest source 与脚本引用）覆盖 ui/ 平面池、settings 根、dashwindow、
commons、services——其余全部有真实消费者。扫描升格常驻契约
`tests/shell/test_asset_placement.py`：消费者语料 = 运行时树（qml/js/py/sh/toml），
测试源不算消费者；处决名单防回流断言。

**测试对齐（S0-1/S0-2 遗留 22 处预存在红全数改写绿）**：
- 锚点词表：`"id":"…"` JSON 字面 → `anchorId: "…"` 运行时注册（test_settings_pages
  全量跟词；Displays/DefaultApps 封存页测试类处决，archive fallback 退役）。
- 四件套尸体：settings-routes.json / SearchCatalog.js 读取点全部改读
  `manifest.toml`（test_settings_navpane 路由+分组、test_settings_shell 描述、
  test_shell_architecture p3/r11）；生成器 generate-search-catalog.py 升格死刑
  断言（必须保持退役）。
- i18n：r3 的 qsTranslate 词表断言（Account/Bar/Dock/Theme）随 S0-2 词表进
  manifest 失实——新契约为「manifest 全部 settings 词条（16 路由 + 53 锚点的
  title/description）必须在 zh_CN.toml 经 context-or-default 可解析」，翻译桥
  真相是 SpotlightCatalog `I18n.tr(title, context)`。

**实机验收证据（隔离实例：独立路径防 IPC 串台，账本预置 11 单元 disabled 只开
settings）**：`shell status` → `IPC_READY`、零 compiled empty；16 路由
`settings open` 全 OK；双轨 default↔dashboard 经 config watcher 翻转后以合成器
toplevel 标题作证（`nyxuri-settings` ↔ `nyxuri-settings-dashboard`，窗口粒度
切换如 SettingsHost 设计）；spotlight 单元临时启用 + `unit reload` 后
`spotlight search` → `SEARCH` 相位（深链点击属 UI 面，归作者视觉验收）。
启动告警（QQmlVMEMetaObject invalid context / Tray barVisualBounds /
FilePickerWindow buildBreadcrumbItems）与 HEAD 干净副本对照实例逐条一致——
0.3.2 冷编译预热闭包预存在产物，非本站回归。

**验证**：`tests/shell` 282 绿（11 跳过=基线，净变化 +2 契约、−2 封存页类）；
`run-tests.py --all` 五分类 106 绿（5 跳过=基线）。

**待办归位**：M3/M4 视觉过目归作者（过目后 shell/ROADMAP M3/M4 转已完成）；
dashwindow 手写目录接不接 PluginRegistry 随 S0-3 设计定夺。

## KM4.5 拆迁与正名（追加式，2026-10-17；2026-11-07 自 shell/ROADMAP.md 迁入归档，正文逐字保留）

### KM4.5 拆迁与正名（2026-10-17，随主线 KM4.5）

> 起因：`modules/`（16 域，混居 4 个非单元支撑目录）与 `units/`（12 个纯 manifest
> 存根）两棵树表达同一概念且数目对不上，"bar 在哪"要查三处——文件树不表达架构，
> KM3.5 的成果在 Shell 侧未兑现。本阶段模仿 KM3.5：先处决、再正名、一次契约同步。
> 单元 ID（`shell.<domain>`）不变，ledger/state/IPC 零影响；实机验收与 KM4 合并。

**处决清单（全部落地）**：
`hotcorners/` → `app/services/HotCorners.qml`（唯一消费者 AppShell，宿主能力面）；
`filepicker/` → `app/services/FilePickerWindow.qml`（keystone + settings 共用对话框
能力）；`quicksettings/` → 并入 `sidebars/quicksettings/`（唯一消费者）；`systemcards/`
拆分——纯展示 27 文件 → `shared/cards/`，直读 app 单例的 6 文件
（SystemCardContent、SystemWeatherCard、SystemBatteryTank、SystemClockCard、
SidebarCookieClock、NetworkInterfaceHistoryService）→ `app/services/`，其中两时钟卡
按 LIFE002 服务层规则补齐 `Component.onDestruction` teardown；SlotHost 重复注释块、
全树 `__pycache__` 清除。

**正名**：`modules/<12 域>` 物理并入 `units/<域>/`，manifest.toml 与代码同目录——
目录即单元，兑现内核「Adding a unit = adding a directory」承诺；顶层目录 10 → 8，
`shell/modules/` 消失；`qs.modules.*` → `qs.units.*` 全量正名（实树 96 行 import +
SlotHost 预热 12 行 + UnitCatalog source ×12 + 工具链与测试）。

**契约同步**：shell/AGENTS 三层边界重写（app/units/shared + 支撑代码归宿规则）；
architecture-matrix 重写（12 单元矩阵）；plugin-model §6 承载修订；shell/development
分层词表；audit-lifecycle / generate-search-catalog / run-tests / check.sh /
test_unit_catalog 路径改判；契约测试改测新真相（test_shell 61 绿、
test_bugfix_regressions 109 绿，含 app/ 56 文件收敛断言与 units/ 死刑断言：
`shell/modules/` 必须不存在、4 个已处决支撑目录不得复辟）。

**验证**：全量引擎 970 测试绿（14 跳过 = 基线）+ Shell 分类 118 测试绿 +
audit-lifecycle clean（560 文件）+ 单例纯度扫描零 offender。实机行为/视觉验收与
KM4 合并进行。
- **KM4.6 Shell 结构微整**（2026-10-17，结构层不碰行为；先行提交 KM4.5 后开工）：
  处决——`packaging/`（死独立发行管线：release.py 已不存在，gen-deps 只写仓库根
  packaging/，dependencies.json 引用旧 modules 树）整目录处决；`fallback/` 解散
  （lottieqt 桩零消费者删除；M3Shapes 具名模块桩以真身份迁
  `shared/controls/shapes/M3Shapes/`，wrapper `FALLBACK_QML_PATH` →
  `SHAPES_QML_PATH` 指向 shapes 目录——桩紧邻其未来要吸收的 vendored 数学）；
  `assets/` Junk Drawer 解散——shaders 按域归 `units/{keystone,launcher,wallpaper}/
  shaders/`（frag+qsb 同迁，消费改 unit 相对 `Qt.resolvedUrl`），i18n 词典 →
  `app/i18n/`，icons → `app/icons/`，内置模板注册表 → `app/templates/`
  （matugen-registry.sh builtin 根同步），第三方许可证 12 件折入 `LICENSE`
  第三方附录（逐字保留）；Paths 死属性清算（builtinMatugenDir/audioScriptsDir/
  weatherIconsDir/weatherScriptsDir/scriptsDir 旁挂）。
  分池——`app/cards/` 新建：SystemCardContent/SystemWeatherCard/SystemBatteryTank/
  SystemClockCard/SidebarCookieClock 5 个直读单例的 UI 渲染件出 `services/`
  （services 50 → 45 只剩服务+配置+能力面；NetworkInterfaceHistoryService 留列）。
  scripts 收拢 9 → 5（dev/lib/media/system/theme）：build→dev、lyrics+cava→media、
  capture 解散（LockSnapshot.qml + lock-snapshot.sh 一体归 `units/lock/`——
  QML 混居 scripts 的错位纠正）。
  正名——`settings/dashboard` → `settings/dashwindow`（语义钉死：它是
  settingsPanelStyle==="dashboard" 的卡片窗变体，非页面）；`bar/quicksettings` →
  `bar/quickpanel`；`sidebars/{dashboard,quicksettings}` 保留（对齐
  `WidgetState.dashboardSidebarView` 的运行时 view id）。
  验证：全量引擎 970 + Shell 分类 118 + audit-lifecycle clean（562 文件）+
  单例纯度零 offender + check.sh + 沙箱部署绿。终态顶层：app/units/shared/scripts/
  tests 五目录 + 8 根文件。
  实机验收修正（同日）：settings 窗口 on/off 实测暴露 `shell.desktopcards`
  永久 compiled empty 刷屏——`qs.app.cards` 新池无顶层 import、首次解析落在
  Loader 内（0.3.2 约束①），SlotHost 预热名单补行；顺带坐实自愈上限（原 "/2"
  为写死字符串，无限重试刷到 pass 11/2）——per-unit `failedHeals` 计数、超限
  给决断性日志、unit-changed 清零重新武装。登记 KNOWN-ISSUES 已修复段；
  AGENTS 约束①增补推广条款：新 qs.* 池必须进预热名单。
  同日复核：上述修正未根治 compiled empty——真因是重构残留的失效相对 import
  （DesktopCardCanvas import `../systemcards/…`、SystemCardContent import
  `../shared/cards/…` 少一级 `../`，SystemCards 模块解散后真身在 `shared/cards/`），
  文件不存在属硬错误；两处正名后恢复，settings ShellPage 误引 `UnitControl`
  一并正名 `UnitControlService`（预热与自愈上限修正独立成立，保留）。
  开关无反应同场根治——`probe_running_shells` 误排 `getppid()`，shell 派生的
  nyxuri 探测不到自己的 qs 父进程，bridge 静默丢 unit-changed；修为只排除
  自身，真实进程拓扑回归测试坐实（tests/test_bugfix_regressions）。

## B 卷实施记录（追加式，2026-11-07）

### B0 整抄基线入库（待验收，2026-11-07）

**入库**：三能力源之二物理 `cp` 入 `shell/plugins/bar/vendor/`（保源相对
子路径，inert、无消费者、不进装载闭包）——end4 皮肤件 8 件（Bar/
BarContent/BarGroup/BarGroupStylePopup/Divisor/StyledPopupHeaderRow/
StyledPopupValueRow + common 的 RoundCorner，B3 消费）、dux 机制件 6 件
（WidgetModel.js + SurfaceWidgetFactory/Host/Context + BarWidgetDefaults/
DensityPresets，B4 消费）；各带 README（来源、inert 状态、消费者计划、
B5 清算条款）。第三源（树内 QuickSettings.qml 范式 + keystone morph 引擎）
为保护对象无需拷贝。裁剪清单成文：[bar-island](../shell/bar-island.md)
（四类裁剪逐件过堂 + 不抄清单 8 项裁决 + 晋升/豁免机制），llms.txt 已索引。

**verbatim 偏离登记**：仅 end4 Bar.qml/BarContent.qml 剥离行尾空白共 9 行
（git whitespace 门禁），其余 12 件与源逐字节一致（cmp 核验）。

**豁免登记（B0 起 B5 止）**：① files.sh `nyxuri_qml_files` 跳过 `*/vendor/*`
（qmlformat/qmllint 不吃基线原格式）；② test_qml_structure 单例 import 扫描
排除 `vendor` 路径段（上游自带 import 形态，如 dux `qs.Common` 读 `I18n.tr`）；
③ test_i18n_catalog 语料排除 `vendor`（基线字面量 `I18n.tr` 非我方词典义务、
基线文本不算真实消费者）；④ test_shell_architecture 三处树级扫描排除
`vendor`（plugins 目录小写卫牛——基线保源相对布局含 `Modules/` 驼峰、
废弃 import 禁令——基线上游词表 `qs.Common`/`qs.Services`/`qs.modules.*`、
`Quickshell.execDetached` 禁令——dux factory 内 exec 属④类裁剪目标）；
⑤ audit-lifecycle 本就按 `vendor` 路径段排除，零改动；⑥ 消费者门禁扫描池
（ui/ 平面池、plugins/settings 根）本不含 plugins/bar/，零改动——B5 结账
统一清算。许可证附录 provenance 两节挂起（作者自领，verbatim 文本已在
shell/LICENSE 附录：end-4 GPL-3 / DankMaterialShell MIT）。

**验证**：tests/shell 全量绿（405 测试、11 跳过=基线，含
test_qml_structure/test_plugin_decoupling/test_plugin_manifests/
test_asset_placement/test_i18n_catalog/test_shell_architecture 门禁面）+
test_ai_specs 绿 + check.sh 绿（changed scope：whitespace/qml-format/
shell-lint/qml-lint/lifecycle-audit 五步）+ `HOME=$(mktemp -d) python3 -m
nyxuri test` 沙箱部署绿。运行零变化论证：零 manifest/entryPoint/SlotHost
预热/引用改动，vendor/ 文件惰性，PluginRegistry/装载闭包不触及。

## B 卷实施记录（追加式，2026-11-14，B8.1–B8.3）

### B8.1 end4 样式基线整抄（待验收）

**做法**：`cp references/end4-pC/modules/ii/bar/{BarGroup,BarContent}.qml` 覆盖
目标文件后剪裁，不再手改融合体。

**BarGroup**：保留 `resolvedGroupColor`（`Config.options.bar.groupColor` 桥）、
`paintBackground`、`segmented`（1px 边框 + 圆角 0）、`isPanel`/`isMaterialHug`
（cornerStyle 4/5）、每部件右键编辑与 `BarGroupStylePopup`。删除
`followFrameColor`/`frameColor`（无 UI、常量 false）与频谱辅助
`spectrumClip*`/`backgroundVisible`/`empty`（随背景频谱下架）。样式持久化改走
`PersonalizationConfig.barWidgetStyles`（`normalizedBarWidgetStyles` 归一化，
TOML 读写）；桥对象保持只读，不再持有可变 `widgetStyles`。

**BarContent**：删除 iNiR 的 hostScale/hostGap/`centerHostX` 压缩链（NaN 温床）、
DynamicIsland 左右卫星 Loader（岛已是 middle 部件）、BarContent 内重复的
左右 pill 圆角（窗口层 `Bar.qml` 唯一持有）；`hyprland.general.gapsOut` →
`bar.m3.gapsOut`，`Config.options.bar.layouts` → `bar.m3.layouts`；空 lane 宽度
归零（无幻影 host）。保留 end4 三栏、material pill、`paintBackground`、
`anchors.centerIn` 中段、滚动亮度/音量（改用 `BrightnessService`/`VolumeService`，
原 `Brightness.stepBrightness`/`Audio.incrementVolume` 是不存在类型）。
material 黑名单 = end4 原名单 + `island` + `rightSidebarButton`。背景频谱
（`CavaProcess` + `SurfaceSpectrum`）按作者决定下架；`CavaProcess.qml` 仍被
岛内 `Visualizer.qml` 使用，文件保留。

**弹层依赖补齐**：`BarGroupStylePopup` 原先引用树内不存在的 `ConfigSlider`。
按整抄补 `shell/ui/{ColorSelectionArray,ContentSubsectionLabel,DialogButton}.qml`，
三个滑杆改用既有 `PreferenceSlider`（`onCommitted` 提交，避免每 tick 写盘）。

**设置**：`GeneralBarPage` 增 Group color 五档；`PersonalizationConfig` 增
`barGroupColorOptions`/`barWidgetStyles` 及 setter，读入归一化。

### B8.2 部件池整抄（待验收）

- `DateTime.qml`：iNiR 原件剪裁，`Config.options.time` → `UiPreferences`，
  `Translation.locale` → `Qt.locale`，补 `longDate` 别名；供时钟/岛 idle/弹层。
- `LauncherButton.qml`：end4 原件；按压改走 `ActionGateway.executeIntent({"target":"launcher"})`。
  `ActionGateway.launcherHost` 由 `LauncherHost.qml` 注册/注销（同 islandHost 形态），
  单元缺席时返回 false。
- `PowerButton.qml`：对齐 end4（`contentColor`、`wrappedShape`、3||4 material）。
- `SystemIcons.qml`：直接消费 `VolumeService`/`NetworkService`（`signalStrength`
  派生 wifi 图标）/`BluetoothService`/`NotificationService`/`KeyboardLockService`，
  不建 `Audio`/`Network`/… 转发单例（守「仅转发不留」门禁）。
- 基件整抄：`BarWidgetSwitcher`、`BarWidgetSwitcherArea`、`ClippedProgressBar`、
  `ClippedFilledCircularProgress`、`ClippedOutlineCircularProgress`、
  `StyledProgressBar`、`ResourceCard` 落 `plugins/bar/`；`ResourceUsage`（iNiR
  租约版）、`ResourceUsageMonitor` 落 `services/`。`clock`/`systemMonitor`/`battery`
  回选装集，默认布局对齐 end4（launcher/workspaces/activeWindow + tray/quickSettings/
  systemIcons/powerButton）。
- `information` 删除：它是 iNiR 的 bar 样式名，不是部件；`getWidgetUrl` 回退成
  `Information.qml` 导致默认左栏重复活动窗口与冷启动 file-not-found。
- Config 桥补 `resources.historyLength/autoStopDelay/monitorGpu`；
  `Appearance.animationsEnabled` 补 token（此前 5 处引用 undefined）。

### B8.3 workspaces 真体（待验收）

`cp references/iNiR/modules/ii/bar/Workspaces.qml` 后剪裁为 Niri-only：
删 Hyprland monitor/分支/`HyprlandData`、`NiriService`（改 `CompositorDriver`）、
`AppSearch`（改 `ApplicationService.iconSource`）、zzz/angel/aurora 皮肤分支、
column 模式（无配置键选择、驱动无 column 焦点动词）；end4 视觉保留
（占用态圆角拼接、当前指示器 `AnimatedTabIndexPair`、数字/`numberMap`、应用图标 +
单色化叠加、dot/icon marker）。新增 `NiriDriver.workspaceList` 排序数组投影并经
`CompositorDriver.workspaceList` 暴露（`workspaces` 仍是 ListModel）；配置直接绑定
`Config.options.bar.m3.workspaces`，零 interval Timer（`Qt.callLater`）。

**视觉补丁（同日验收）**：工作区默认值补齐 end4（`showAppIcons=false` /
`alwaysShowNumbers=true` / `numberMap=[]`），默认渲染数字 + 当前工作区胶囊；
三个键接入 `GeneralBarPage` 的 Workspaces 段并落 `[bar]` 持久化；
`Media.qml` 的 `artRect` 补 `OpacityMask` 圆角遮罩，修复专辑封面方角。

**验证**：`python3 -m unittest tests.shell.test_bar_end4 test_island_end4
test_i18n_catalog test_shell_architecture test_settings_pages test_plugin_manifests
test_qml_structure test_dashboard_catalogs`（214 通过）；`shell/scripts/dev/check.sh`
绿（whitespace/qml-format/qml-lint/lifecycle-audit）。运行态：wrapper 冷启动
（清 qmlcache）后 `--ipc bar toggle` 往返 `CLOSED/OPEN`、`--ipc island state` →
`idle`，日志无 compiled empty / TypeError / ReferenceError。部件池另用独立
`qs -p` 探针（`/tmp` 副本 + `QML_IMPORT_PATH=ui/shapes`、qmldir 补齐类型表）
逐件装载 13 个部件，全部 `Loader.Ready` 并给出非负 `implicitWidth/Height`
（BatteryIndicator 因桌面无电池为 0×0 属预期）。视觉过目与截图待作者。

## B 卷实施记录（追加式，2026-11-14，B8.4–B8.6）

### B8.4 岛收口（待验收）

- OSD 空壳修复：`GlobalStates.osdKind` 单通道；`DynamicIsland` 监听
  `VolumeService`/`BrightnessService`/`KeyboardLockService`，主屏岛发布、1.4s 收起；
  `DiOsd` 改 `di.osdKind` 与真实 `osdValueText()`（此前调用不存在的方法）。
  `KeyboardLockService` 改读 `/sys/class/leds/*::capslock|numlock/brightness`：
  key-cli 已于 2026-11-07 退役，旧 backend 让 caps/num 永远 unavailable（Caps/Num
  OSD 消失的根因）；现 service 以 FileView watch 免外部进程，SystemIcons 指示器同步复活。
  `BrightnessService` 补 backlight sysfs FileView watch，外部 `brightnessctl` 变化也发
  `brightnessChanged`。
- `islandEnabled` 真门控：`BarContent.filterLayout()` 移除 island，不再只释放
  popup:notification 槽；`GlobalStates.dynamicIslandEnabled` 与
  `Config.options.bar.dynamicIsland` 桥对象删除。
- 卫星可选：`islandSatellite`（clock/weather/none，默认 clock）+ 设置页 Select；
  DiIdle 分支修正（旧 `leftWidget="clockWidget"` 反而显示天气），天气图标接
  `WeatherService.currentIconName`。
- 媒体面 end4 基线：隐藏播放按钮，播放时显示 cava 点阵；删 wave 分支与
  `GlobalStates.visualizerPoints`，cava 仍按需租约。

### B8.5 设置与形态（待验收）

- 死键清算：`islandStyle/islandOverlay/islandPosition/islandHoverAction/
  islandLeftClickAction/islandMiddleClickAction/islandMedia{Progress,Cover,Color}Style/
  islandKeyholeCard` 从 `PersonalizationConfig`、`IslandPage`、两套 settings catalog、
  manifest 搜索锚点/动作与 `zh_CN.toml` 全部移除；保存/加载/迁移/needsRewrite 同步。
- material 单一真值：新增 `barIsMaterial/barIsMaterialHug/barIsPanel`，替换
  BarGroup/BarContent/Island/Media/SysTray/UtilButton(s)/Divisor/Visualizer/
  BatteryIndicator/Launcher/Power/SystemIcons 的 `=== 3` 自算。
- cornerStyle 4/5 窗口层：`Bar.qml` 补 hug/panel `exclusiveZone +4`、4 档
  `roundDecorators`（按左右 lane 是否为空显示）与 decoratorColor。
- `ActiveWindow.qml` 按 end4 94 行原件重抄：focusedWindow/activeWorkspaceForOutput/
  windowsForWorkspace 投影、双行 appId/title、contentColor API，去掉上游 console.log。
- BarContent 隐藏分支生命周期：材质/非材质两套 lane 仍声明，但部件 Loader 以
  `active` 门控，杜绝每屏两个岛与隐藏岛抢 `ActionGateway.islandHost`。

### B8.6 护栏与收口（待验收）

- `scripts/dev/probe-bar.sh` + `scripts/dev/probe-bar.qml`：私有 HOME/XDG、隔离 shell
  副本、`file://` 装载（qs: 不能解析隐式同级类型）、`PersonalizationConfig.ready`
  后再建 BarContent；IPC `bar-probe` 提供 `ping/layout/cornerStyle/reload`。逐档
  cornerStyle 1/3/4/5 重建并断言 active Loader 全 Ready、无 pending/failed、几何有限、
  中段居中、岛可见；另验证 OSD 通道（`islandState=osd`）与 `islandEnabled=false`
  时中段清空。无 Wayland 退 2（显式 SKIP）。首次运行即撞出上文双岛与 material lane
  0 宽问题。
- `tests/shell/test_bar_runtime.py`：消费 probe JSON；无合成器时 skip。
- island IPC 事实收口：manifest 5 个 island 搜索动作摘除，
  `SpotlightCatalog.islandAvailable` 改看 `ActionGateway.islandHost`；
  `DEFAULT_BINDINGS` 移除 Mod+Shift+W/T；niri-actions 旧条目保留作迁移映射。

**验证**：`python3 -m unittest tests.shell.test_bar_end4 test_island_end4
test_settings_pages test_dashboard_catalogs test_plugin_manifests test_config_stores
test_i18n_catalog test_shell_architecture test_qml_structure test_search_catalog
test_niri_config test_settings_navpane test_settings_shell test_shell_switcher
test_resource_integrity test_preference_atoms test_toml test_migrate_config
test_bar_runtime`（380 通过，runtime 实跑）；`shell/scripts/dev/check.sh` 绿
（whitespace/qml-format/shell-lint/python-syntax/settings-schema/qml-lint/lifecycle-audit；
qml-lint 629 条 advisory 警告为既有 qs.* 成员解析噪声）。`probe-bar.sh --session --json`
四档 `ok:true`、`logErrors:[]`。视觉过目与截图待作者。

### B8.4 修订（2026-11-14，键盘指示与 SystemIcons 归还 iNiR）

- **整抄回退**：放弃自研固定槽位 SystemIcons，`cp` iNiR `barM3/SystemIcons.qml` +
  `barM3/HyprlandXkbIndicator.qml` 后剪裁；服务层以 iNiR `KeyboardIndicators.qml` 为
  基线 Fork & Trim（sysfs LED 聚合、panel/popup 分离、多键盘状态、popup sequence），
  裁掉 evdev 分支（Nyxuri 无 accel-run keyboard-lock daemon）。
- **布局数据面**：新增 `KeyboardLayoutService.qml`，从 `niri msg -j keyboard-layouts` +
  `NiriDriver` 事件流 `KeyboardLayoutsChanged` / `KeyboardLayoutSwitched` 投影
  `currentLayoutName/Code`；`CompositorDriver` 仍是唯一对外面。
- **配置语义**：`PersonalizationConfig` 新增 `[keyboardIndicators]`
  showPopup/showPanel + popup/panel × layout/caps/num；旧 `[island] capsLockOsd/
  numLockOsd` 在加载时折算到 popup.caps/num；默认 caps 开、num 关（iNiR 同值）。
- **OSD**：`KeyboardIndicators.popupSequence` 触发岛 OSD，`osdKind="keyboard"`，
  文本/图标取 `popupText/popupMaterialIcon`；音量/亮度通道不变。
- **尺寸**：新增 `Appearance.sizes.barIconSize=19` / `barUtilIconSize=17` /
  `barPowerButtonSize=28`；SystemIcons 的 `larger`（22）与 UtilButton 的 `large`（16）
  改为基线值。`UtilButton` 恢复 end4 hover 26→54 扩大动画；未读/锁状态的 Flow
  宽度变化保留（上游行为）。
- **验证**：302 tests OK；probe-bar 四档 `ok=true`，OSD/keyboard/islandOff 全绿；
  `check.sh` 绿。实机键位与视觉过目待作者。

### B8.6 补档：媒体空胶囊与探针矩阵（2026-11-14）

- **媒体空胶囊修复**（`14a56e1`）：`BarGroup` 新增 `barWidgetVisible` 契约
  （缺省视为可见）与 `hasContent`，`implicitWidth/visible` 随内容收缩；内容宽度用
  `loadedWidget.implicitWidth` 兜底 GridLayout 的 stale 值。`Media` 以独立属性暴露
  自隐状态——`Item.visible` 是有效可见性，父级隐藏后无法恢复。`BarContent` 三条 lane
  的 material 胶囊、hug 外角与 center-only pill 按 lane 内容宽度收缩。
- **探针矩阵扩展**：`probe-bar.sh` 的 cornerStyle 循环从 1/3/4/5 扩到 0–5；
  新增 `borderless` 四模式（pills/separated/segmented/transparent，固定在非材质档跑
  segmented 分支）与 `scene mediaOnly`（左 lane 仅 `media`、中右清空）；
  `layout` IPC 输出 `leftWidth/rightWidth/borderless`。`BarContent` 新增
  `laneLeftWidth/laneRightWidth` 观测属性。
- **断言**：六档全部 `Loader.Ready`、无 failed/pending、几何有限且中段居中、岛可见；
  四个 borderless 模式 `ok` 且回读一致；媒体隐藏场景在 cornerStyle 1（plain capsule）
  与 3（material capsule）下左 lane 与中段宽度都必须为 0、无岛宿主。
- **验证**：`probe-bar.sh --json` 本机 session 模式全绿（`styles` 0–5，
  `borderless.modes` 四模式，`mediaHidden.cases` 2 例，`logErrors: []`）；
  `python3 -m unittest tests.shell.test_bar_runtime tests.shell.test_bar_end4` 18 tests OK。

### B9.0 实施记录（2026-11-14，token 冻结与样式高度）

- **字号**：`commons/Typography.qml` 全局 `scale` 0.85→1.0（作者拍板：不再让全壳字体
  整体缩水）；`commons/Appearance.qml` 的 `font.pixelSize` 不再转译 M3 token，直接钉
  end4 的 10/12/13/15/16/17/19，`huge`/`title` 取 22。Settings/dashboard 中 4 处误读
  `Appearance.font` 的调用点（`DashboardGroupRail` ×3、`DashboardThemesPage`、
  `ui/ColorSelectionArray`）改回 `Typography`，把该面收敛为 bar/island 专属。
- **圆角**：`unsharpenmore` 10→6、`screenRounding` 20→23、`windowRounding` 16→18；
  三者在 bar 之外的消费点仅 `SysTrayMenu`，无扩散。
- **高度**：`Appearance.sizes.barHeight = baseBarHeight + barStyleBoost`。boost 由
  `PersonalizationConfig.barStyleHeightBoost` 经 `Binding` 注入：Float +10
  （5×2）、M3 Hug/Panel +4、其余 0；`barThickness` 仍为用户自由可调值。
  `exclusiveZone` 公式保持 base 厚度 + 外露 gap，改动留给 B9.5 外边距一并核对。
- **lane inset**：`BarContent.laneMargin`（material hug 0 / material 5 /
  Float·Panel 4 / 其余 8）落地；两处 lane 锚点此前引用未定义属性而恒为 0。
- **正名**：cornerStyle 2 标签 “Plain”→“Islands”，`zh_CN.toml` 同步（普通直角→岛屿）。
- **验证**：`tests/shell` 449 tests OK（11 skipped，均为既有环境跳过）；
  `probe-bar.sh --session --json` 六档高度 36/46/40/36/40/40、island 与中段居中、
  `logErrors: []`；`check.sh` 绿。
- **未验证**：settings/dashboard/sidebars/dock 在 1.0 字号下的实机视觉过目（作者）。
  静态裁切审计未发现固定高度文本行冲突。

### B9.1 实施记录（2026-11-14，SysTray 真实化）

- **服务层**：`plugins/bar/TrayService.qml` 以 iNiR `services/TrayService.qml` 物理
  整抄为基线后剪裁：删 xembedsniproxy 自拉起（systemd-run/sv/pgrep）、
  problematicApps/smartActivate/smartToggle 启动表；保留 passive 过滤、pin/unpin、
  tooltip 拼装。`pin()/unpin()` 改为按“可见性”解析列表归属，并感知
  `invertPinnedItems`，避免 “Pin” 反而把项目藏起来。
- **持久化**：`PersonalizationConfig` 新增 `bar.tray` 五键
  （pinnedItems/filterPassive/invertPinnedItems/showItemId/monochromeIcons），
  load/serialize 双向；缺键保持出厂默认（pin-by-default 与 tint 均为 true，
  不被 `=== true` 误读为关闭）。`setBarTrayPinnedItems()` 去重后仅在变化时落盘。
- **视图**：`SysTray.qml` overflow 改接 `StyledPopup.closeOnOutsideClick` +
  `onRequestClose`，`closeOverflowMenu()` 真正关闭 `trayOverflowOpen`；
  `SysTrayItem` 的 tint 经 `Config.options.bar.m3.tray.monochromeIcons` 读真属性。
  新增 `pinnedCount/unpinnedCount/overflowVisible` 探针面。
- **设置**：Bar 页新增 Tray 段（tint / hide-passive / show-id / pin-by-default /
  reset pin list），manifest 增 `bar.section.tray` 路由与搜索锚点。
- **运行态护栏**：`scripts/dev/probe-bar.sh` 改为自建 `dbus-daemon` 会话总线
  （原 `dbus-run-session` 包裹 qs 无法让外部客户端进入同一总线），新增
  `scripts/dev/fake-sni.py` 三个假 StatusNotifierItem（两 active 一 passive）；
  probe 新增 `tray/trayHide/trayReset/trayOpen/trayClose` IPC，断言
  首批可见 2 项 → unpin 后 overflow 出现且仅 1 项 → 关闭后 `overflowOpen=false`
  → `config.toml` 出现 pin 列表 → reset 后 overflow 消失。`fake-sni.py` 需要
  python-dbus + PyGObject，缺失时 probe 以 exit 2 显式跳过。
- **验证**：`tests/shell/test_bar_end4.py` 新增 TrayContractTest（剪裁边界、落盘令牌、
  tint 真属性、设置项消费者）；`tests/shell/test_bar_runtime.py` 消费 probe 的 tray
  报告；`test_settings_pages` 增锚点；`test_config_stores` 增 `bar.tray` 段强制
  object 化断言。全量 `tests/shell` 449 tests OK；`probe-bar.sh --session --json`
  `tray.ok=true`、`logErrors: []`；`check.sh` 绿。
- **未验证**：真实托盘项（FlClash、arch-update-tray 等）的实机右键菜单、
  overflow 弹层位置与视觉过目（作者）。

### B9.2 实施记录（2026-11-14，状态图标固定槽与外设电池）

- **服务**：`services/PeripheralBattery.qml` 从 end4 原件物理整抄后剪裁——翻译改
  `I18n.tr`，`notify-send` 经 `ActionGateway.execute(args, "bar:peripheral-battery")`，
  新增 `deviceSource` 注入点；`Config.options.battery` 补
  `peripheralLow=20 / peripheralCritical=5 / peripheralNotify=true`；`zh_CN` 补低电文案。
- **视图**：新增 `SystemIconSlot.qml`（`UtilButton` 整抄剪裁）：固定 26×26、17px 图标、
  hover 胶囊、`M3ToolTip`、`clicked/wheeled`、`contentColor` 覆盖、默认子项槽。
  `SystemIcons.qml` 重写为七个固定槽，独立点击打开 quick settings 对应页；音量槽
  中键静音 + 滚轮 ±5%；外设低电由 `PeripheralBattery.lowDevices` 驱动、危险档用
  `colError`；`NotificationUnreadCount.qml` 并入通知槽后删除。
- **护栏**：probe 新增 `systemIcons` / `systemIconsFakeDevices` / `systemIconsResetDevices`
  IPC 与 `systemIcons` 报告；断言槽宽恒 26、可见槽 tooltip 非空、组宽公式、
  假外设（mouse 15% / headset 3%）两槽且恰一个 critical、reset 清空。
- **验证**：`tests/shell` 457 tests OK（11 skipped）；`probe-bar.sh --session --json`
  `systemIcons.ok=true`、`logErrors: []`；`check.sh` 绿。
- **未验证**：真实外设低电通知、SystemIcons 点击手感与 material/非 material 视觉效果（作者）。

### B9.3 实施记录（2026-11-14，岛真相与横向时钟接线）

- **单一真相**：`PersonalizationConfig.islandInLayout` + `setIslandInLayout()`；
  `islandEnabled` 降为加载期 legacy 读取，序列化不再写 `enabled`；
  `BarContent.filterLayout` 去掉岛门，`shell.qml` 通知槽仲裁改看布局成员；
  `IslandPage` / `SettingsControlCatalog` 的 Show Island 改接布局成员开关。
- **迁移键**：加载改为 `island.layoutMigrated`；播种/迁移收敛为纯函数
  `resolveBarLayouts(bar, island, legacyIslandEnabled)`，一次播种、空 lane 不复活、
  legacy `enabled=false` 摘岛。
- **idle 面**：头像改吃 `AvatarService.avatarUrl` + `person` 兜底，并新增
  `islandShowAvatar` 开关（默认显示，隐藏时 idle 宽按头像块收缩）；`ClockContent` 补
  `implicitWidth/Height` 后接管 clock satellite（日期 + 风格化数字），`islandHideDate`
  成为真实开关；顺带修正 `NotificationService.unreadCount` 误读；删除
  `Config.options.profile` 死桥。
- **护栏**：probe 新增 `islandInLayout` / `islandLayoutMigration` / `idleFace` IPC 与
  `islandRestored`、`islandMigration`、`idleFace` 报告；断言删岛后中段为空、
  重新加入恢复 `islandHost`、`layoutMigrated=true` 不复活、legacy 关闭摘岛、
  idle 宽 185 + 时钟可见 + 无头像时 fallback 可见。
- **验证**：`tests/shell` 457 tests OK（11 skipped）；`probe-bar.sh --session --json`
  `islandOff/islandRestored/islandMigration/idleFace` 全绿、`logErrors: []`；
  `check.sh` 绿。
- **未验证**：idle 横向时钟的实机视觉（宽度/字号/日期默认值）、通知弹窗宿主整壳恢复、
  多屏与竖排下的岛表现（作者）。

### B9.4 实施记录（2026-11-14，竖向 bar）

- **单一真值**：`Config.options.bar.edge` 取代 `bar.bottom` 的二次推导，`bottom`/`vertical`
  降为派生视图；`StyledPopup`、`BarGroupStylePopup`、`NotificationPopupHost` 改读 `edge`
  （同时修掉右边缘弹层锚到左侧与通知避让用旧 0.85 `Sizes` token 的偏差）。
- **内容层**：新增 `plugins/bar/VerticalBarContent.qml`，从
  `references/end4-pC/modules/ii/verticalBar/VerticalBarContent.qml` 物理整抄后剪裁：
  纵向三 lane（沿用 left/middle/right 数组）、material 竖排胶囊、centerOnly 竖向药丸、
  自隐藏 lane 收缩、竖向 `laneMargin` 与 end4 竖向间距阶梯；岛被过滤出竖向布局。
- **窗口层**：`Bar.qml` 单 Scope 内按 `vertical` 分支 anchors/implicitWidth/mask/auto-hide
  滑出方向/圆角装饰/药丸上下桥接；内容由单个 `contentLoader` 在
  `BarContent` 与 `VerticalBarContent` 间二选一，避免两套服务同时实例化。
- **竖向厚度**：新增 `PersonalizationConfig.barVerticalThickness`（28–64，默认 36）+
  setter + 落盘；`Appearance.verticalBarThickness` 注入，`verticalBarWidth =
  baseVerticalBarWidth + barStyleBoost`；设置页仅左右边缘时显示该滑块，并注明竖向暂不
  显示岛（B9.6 重排）。
- **通知仲裁**：`shell.qml` 在 `bar.vertical` 时不再把 `popup:notification` 让给岛，
  避免通知交给被布局过滤的部件。
- **护栏**：probe 新增 `edge()` / `margins()` IPC、竖向 1440 高舞台；断言 left/right ×
  style 1/3 的宽度 46/36（Float +10 加成）、默认场景中段为空、centerOnly 中段居中、
  `logErrors` 无新增。

### B9.5 实施记录（2026-11-14，外边距）

- **设置**：`barEdgeMargin`（0–48，法向）与 `barSideMargin`（0–96，两端）双向落盘；
  Bar 页新增「外边距」段（屏幕边缘边距 / 两端边距）。
- **几何共用**：`shell/commons/BarGeometry.js` 提供纯函数 `margins()` 与
  `exclusiveZone()`；`Bar.qml` 的 `margins` 与 `shownExclusiveZone` 直接绑定，
  probe 评估同一实现，不做第二份算式。
- **链路**：`StyledPopup` 的弹层起点 = 厚度 + 边距 + M3 外间距；通知宿主按真实
  `Appearance.sizes` + 边距避让，竖向右边缘同样生效。
- **验证**：`tests/shell` 464 tests OK（11 skipped）；`probe-bar.sh --json` 的
  `vertical/margins` 全绿、`logErrors: []`；`check.sh` 绿。
- **未验证**：Niri 实机左右 exclusive zone 排布、弹层/通知手感、0/12/24 与竖向
  bar 的截图（作者）。

### B9.4 修订记录（2026-11-14，条件 anchor 残留与窗口级探针）

- **症状**：实机切到 left 后竖向 bar 只剩 69px 窗口里的横向内容切片（黑色胶囊 + 一段
  media 彩虹）；切回 top 后 bar 不显示（部件垂直居中在 69px 窗口外）。
- **根因**：内容 Loader 的方向切换用 `anchors.top: cond ? parent.top : undefined`，QML
  不会因赋 `undefined` 清除已生效的 anchor；实测 `content.width` 残留 2519、
  切回 top 后 `content.height` 残留 1440。`BarContent` 的 material hug 胶囊与外翻圆角
  有同类写法（上↔下切换同样会残留）。
- **修复**：内容 Loader 改为显式 `x/y/width/height`（含左/右、上/下边界偏移与
  dead-pixel 补偿），滑动动画从 anchor margin 迁到 `x`/`y`；`BarContent` 胶囊与
  外翻圆角改显式几何/满高。
- **护栏**：`Bar.qml` 新增 `windowProbe` 接入点；`probe-bar.sh` 在内容阶段后加载真实
  `Bar.qml`，走 `top→left→right→bottom→top`，断言窗口高度/宽度、内容两轴尺寸、
  内容边界偏移（右 left 0 / 右边缘 23、下 23）、竖向 lane 非零、岛被过滤，并比较
  两次 top 快照一致；`test_bar_end4` 增加「禁止条件 anchor」静态契约。
- **验证**：`tests/shell` 465 tests OK（11 skipped）；`probe-bar.sh --json`
  `windowProbe.ok=true`、`roundTrip=true`、`logErrors: []`；`check.sh` 绿。

### B9.6 实施记录（2026-11-14，表现基线归零）

- **Workspaces 重做**：`Workspaces.qml` 按 end4 原件骨架重写（`ButtonMouseArea` +
  occupied 挤压层 + `TrailingIndicator` + Colorizer 数字着色 + `WorkspacesAlt` 四样式），
  数据面保留 end4 `WorkspaceModel` 接口、Niri 投影建于 `CompositorDriver`；
  `Colorizer`/`MaskMultiEffect`/`StateOverlay`/`StateLayer`/`FadeLoader`/`StyledRectangle`/
  `ButtonMouseArea`/`Box`/`Pill`/`Circle`/`WorkspacesAlt` 物理整抄入 `shell/plugins/bar/`。
  剪裁声明：Hyprland special 面与 blur 层、Kirigami `AppIcon`（IconImage 顶替）、
  nerd-font 数字分支。material 槽宽 30；右键 `CompositorDriver.toggleOverview()`，
  右键长按样式编辑器；空槽点击 `focus-monitor + focus-workspace Index`
  （`NiriDriver.focusWorkspaceOnOutput` 新动词）。
- **槽位语义（作者实机三轮定案）**：end4 固定 `shown` 网格被否决（8 个虚构尾巴）；
  「existing+1」「meaningful+1」两版也被否决（切工作区时尾巴跟着长 / 空存在的槽被
  误删）。终局 = iNiR 原件 `dynamicCount` 口径（iNiR Workspaces.qml:176-183）：槽位 =
  本输出实际工作区数（`niri msg -j workspaces` 实证空工作区持久保留，尾巴真实且在
  移动时稳定）；`workspaceShown`（1–50，默认 10）只作上限与翻页宽度。设置页新增
  「工作区样式」四选 + 「显示工作区数」步进（`workspaceStyle`/`workspaceShown` 双向落盘）。
- **contentColor 全链路**：`ClockWidget`（AM/PM 不补零、徽标 colPrimary、
  colDefault letterSpacing −0.9）、`Resources`/`Resource`、`BatteryIndicator`
  （hover 让位 click-to-show）、`Divisor`（dot 分支 + `"• "`）、`UtilButtons`/
  `UtilButton`（end4 hover 语言）、`Media`（topMargin −13、next 右 margin −2、
  hover 0.87/0.9、右键长按样式编辑器）。`BarGroup` 本体未动——其
  `"contentColor" in loadedWidget` 探测在属性补齐后自动接管。
- **几何归零**：PowerButton 32；ActiveWindow 去 rightMargin 6 与 `desktop_windows`
  兜底；岛胶囊 material/centerOnly 透明；`centerPill` 岛分支（−4/+8 满高，
  `middleRowImplicitWidth` 探针面）；DiNotifs 4/12、14/2、0/4；OSD 全通道 132
  （gamma 登记有意差异：Niri 无 gamma 服务）。
- **弹层令牌**：StyledPopup `colLayer1Base`/`large+5`(28)/8/`colLayer0Border`；
  SysTrayMenu/SysTrayMenuEntry 剥 zzz/angel/inir 死皮肤分支；M3ToolTip 恢复 end4
  外边距；BarGroupStylePopup 换 `ConfigSlider`/`StyledSlider`（Wavy 分支剪裁）/
  `OptionalMaterialSymbol` + backdrop 外点关闭。
- **结案三笔**：角落出现动画（end4 `showCorners`+65ms 参考树零消费者——死代码，
  不移植）；Media 字号 13/12（B9.0 Typography 1.0 已解）；SysTrayMenu 圆角 16
  （死分支假象）。
- **探针修正**：`collectLoaders` 不再把无 `source`/`sourceComponent` 的 Loader 计为
  pending（end4 `FadeLoader` 包裹器惯用法）；新增 `b96` 阶段（样式链端到端、动态
  槽位、岛 hug 两态 + 胶囊透明、`centerIsland` 场景）；`findGroup` 跳过 material
  分支的未加载孪生组；岛宿主解析优先 `ActionGateway.islandHost`、回落内容树。
- **验证**：`tests/shell` 469 tests OK（11 skipped；含 `test_b9_6_*` 四组钉值）；
  `probe-bar.sh --json` 全绿含 `b96`、`logErrors: []`；`check.sh` 绿（qmlformat 已过）。
- **未验证（作者）**：四样式/Colorizer、右键 overview、改色弹层外点关闭、弹层令牌
  视觉、动态槽位日常手感。
- **遗留登记**：`mapFromItem` stderr 噪音（gate 外）；`islandHost` 多实例清空时序。

### B9.7 实施记录（2026-11-14，设置清账）

§1.7 八个死键逐一「接消费者或处决」，可见设置全部拿到唯一 owner。作者两项拍板：
`barOverlay`（Floating）**下架**，`numberMap` **接三预设**。

- **处决两笔**：
  - `barOverlay` 全链（Clavis 遗产、end4 选项面没有 overlay，重叠场景由
    Float + autoHide 覆盖）：属性、序列化 `overlay` 键、读取行、GeneralBarPage
    "Floating" toggle（`first` 移交 Screen edge，独行组 `first+last` 全圆角）、
    SettingsControlCatalog `bar:Overlay`、DashboardSettingsCatalog Overlay 卡。
  - Recorder 僵尸（B-4 没收干净的尾）：`showScreenRecord` Loader + M3/legacy
    两组件、`RecorderStatus.qml`（恒 false 孤儿桩）、`GlobalActions` 的
    `screen-record` 分支（指向全树不存在的 `Directories.recordScriptPath`）、
    桥内 `showScreenRecord` 键、孤儿 i18n 词条（`Recording`/`Stop recording`/
    `[RecordingService]`/`Overlay`；`Cancel recording` 保留——归档语料
    ShortcutsPage.qml 有字面调用，死键门禁按语料判定存活）。
- **接线七组**（属性 → 序列化 bar 块 → Config 桥 → 页面行，end4
  `BarConfig.qml` 原件裁剪进 `GeneralBarPage`）：
  `barShowBackground`（桥摘 `?? true` 兜底；UI 仅 Hug/Float 可用，end4 同款约束）、
  `barAutoHide`（桥 `autoHide.enable`；pushWindows/hoverRegionWidth/Super 显出
  保持内部默认——有消费者不可见不算死键）、`barScreenList`（`normalizedScreenList`
  去重；Screens 段 >1 屏才出现，All 收拢规则 = 全选存 `[]`）、`barDividerSpacing`
  （4–400 step 2 钳制；`bar.divider` 与 `m3.divider` 两处桥归一同一 owner；UI 仅
  space 样式出现）、`utilButtons` 七键（tray 同款子对象序列化；行按 `layoutUses`
  门控）、`resources` 七键（5 个 alwaysShow + Filled/Outline + Show percentage；
  轮询服务面保持内部默认）、`numberStyle` 三预设（Normal/汉字/罗马；预设名为
  单一真相，桥派生数组——end4 序列化裸数组但 UI 只出三预设，登记偏离）。
- **utilButtons 部件复活**：`barComponentIds` 白名单里从来没有 `utilButtons`，
  `normalizedBarLayoutIds` 会剥掉它——整个部件不可达。按 end4 `allWidgets` 加回
  白名单 + 选项表（icon `widgets`）。
- **顺手处决两颗预存暗雷**（新 scene 首次加载这两个部件时被探针炸出）：
  - `Divisor.qml` 缺 `import qs.ui`——`StyledText` 解析失败，部件一旦真进 lane
    即 compiled empty（默认布局无 divisor，从未暴露）。
  - `shell/services/ResourceUsageMonitor.qml` 零消费者死重复（唯一使用方都在
    plugins/bar 用本地 fork），同名类型在 Loader 闭包里与 services 合成池撞名，
    令 Resources/ResourcesPopup 的 `modules` 赋值打在错误类型上。处决 services
    副本，名字归一。
- **探针 `b97` 阶段**：`b97Set` 通用透传（JSON 解析保类型）+ `b97Dump` 鸭子类型
  遍历（`barBackground` objectName、Divisor、Resource 节点、UtilButton 图标、
  工作区子树数字标签）+ windowDump 增 `exclusiveZone`/`autoHide`/`screenList`；
  新 scene `utilOnly`/`monitorOnly`/`divisorLeft`；断言背景 colLayer0→transparent、
  space 宽度物化 20、keyboard 槽随键消失（按 icon 匹配，避开 i18n）、swap 节点
  `shown` 翻转、汉字/罗马预设落到工作区标签（限定工作区子树——岛时钟自带汉字
  数字，全文扫描会假阳）、未知屏幕名回退全屏、autoHide 0↔41 reservation 往返、
  config.toml 落盘。
- **验证**：`tests/shell` 595 tests OK（11 skipped；新增 `BarB9_7SettingsSweepTest`
  五组钉值 + anchors/selects 断言更新）；`probe-bar.sh --session --json` 全绿含
  `b97`、`logErrors: []`；`check.sh` 绿。
- **未验证（作者）**：Screens 段多屏实机选择、autoHide 滑出手感、space 分隔条
  宽度视觉、utilButtons 七槽实机点击、Resources 五表盘视觉。

## D1 Bar 收尾与快修包（2026-11-21）

- **D0 尾巴·交互反馈合一（随 D1 落地）**：`ui/StateLayer.qml` 补 `dragged` 态
  （press 10% > drag 16% > hover 8% > focus 10% 单层互斥）成为全库唯一状态层；
  bar 私有 end4 枚举 `StateLayer.qml` 与唯一消费者 `StateOverlay.qml` 退役，
  Workspaces 内联消费 ui/ 版（`dragged: true` 承接原 16% 常驻指示 tint）。
  `RippleButton`：`colBackgroundToggled/ToggledHover/colRippleToggled` 死属性
  激活（toggled 换背景填充 + ripple 色，墨色状态层照常叠加——托盘箭头 hover
  近黑的三层根因收口）；`stateLayerOpacity:1` 隐形压制链删除，四个透明度默认
  直取 `Appearance.interaction`（hover .08/focus .10/press .10/selected .10，
  press 由 0.12 对齐契约 0.10，新增 drag .16）；全库 25 处
  `stateLayerOpacity: Appearance.interaction.hoverStateLayerOpacity` 手动绕行
  赋值随属性删除清除（IconButton/ActionButton 显式补 `hoverStateLayerOpacity`，
  保留预混色×全不透明体制）。教训两条：**qs IpcHandler 带参函数必须类型标注**
  （裸参静默返回空）；**`visible:false` 父项会冻结子树 visible 绑定的后续求值**
  （探针 stub 改 `opacity:0`）。
- **快修① Media 溢出（根因修正）**：隔离复刻（真 StyledText + 精确结构，活会话
  qs）证明 `Layout.maximumWidth` **参与**布局 implicitWidth 求值（224px 钳制
  正常），known-issues 原诊断机制有误；真机制是 lane 压缩把部件指配宽压到
  implicitWidth 之下时 material 分支（`centerIn` + 无 fillWidth + 无 clip）既不
  收缩也不省略、整簇按原宽居中两侧出血（非 material 分支 anchors.fill+fillWidth
  天生免疫）。修法：material Loader `anchors.fill` + 四文本 `Layout.fillWidth`
  （保留 120 帽）+ 根 Item `clip` 兜底；iNiR 钳制公式与默认 160/300 不动
  （作者拍板「media 就原大小」）。
- **快修②③ DiIdle 一次动刀**：铃铛处决（未读 Revealer 块删除，未读唯一归宿
  SystemIcons 通知槽；接受边界：无 systemIcons 布局时 idle 面无未读指示）+
  三段式重排（头像左锚/时钟簇 centerIn/状态图标右锚；`computedIdleWidth` 三段
  合计喂 `di.idleTextContentWidth`）。修完曾撞「Type DiIdle unavailable」——根因
  是根对象上两个 `Component.onCompleted`（天气租约 + 宽度喂给）报 Property
  value set multiple times，合并收口。probe 钉死 `clockCenterX == faceWidth/2`
  （实测 93.07 = 186.14/2）。
- **B-10 岛媒体面解冻**：`PersonalizationConfig.islandShowMediaControls`（默认
  false）+ `islandVisualizerStyle`（dots/wave/none，默认 dots，end4 默认态），
  IslandPage 新增 toggle+select；DiMedia 按 end4 原件补 mediaControlsRow 三按钮、
  WaveVisualizer（60/50 宽、blur Canvas，已在 ui/）与 dots 可见性链（dots 让位
  controls、none 全无）；wave 的 `CavaProcess` 仅在 wave 选中且播放时 active
  （`IslandVisualizerService` 单进程租约），生命周期审计要求实例级
  `Component.onDestruction` 显式收口。probe stub 走 `Loader.setSource(url, {di})`
  （required 属性无法用 source 字符串初始化）。
- **天气接线**：WeatherBar/Popup 换绑 `WeatherService`（`allocateLeaseId`+acquire/
  release 消费租约模式，不建 `Weather` 转发别名；`Icons.getWeatherIcon` 死引用
  → `WeatherService.currentIconName`）；无数据降级 `--°`/cloud；日出日落取
  dailyForecast[0]（epoch→HH:mm）、降雨概率与降水量取 hourlyForecast[0]、
  能见度/气压/湿度/风取 current* 字段；`weather` 进 `barComponentIds/Options`
  白名单。修 WeatherPopup `MaterialShape.Shape` 未定义（本树枚举在
  `MaterialShapeCanvas.Shape`）。
- **Visualizer 接线**：进白名单（barComponentIds/Options + getWidgetUrl）；
  probe 断言 lane 挂载可实例化、移除后 `subscribers` 归零（挂载瞬间的订阅数
  时序非确定，不钉）。
- **`time.dateFormat`**：iNiR 语义——Qt 格式串覆盖长日期形态（"ddd, dd/MM" →
  "Fri, 28/08"），空回退 `dddd, dd/MM`；`DateTime.date` 读 Config 桥
  （`PersonalizationConfig.timeDateFormat` 持久化于 `time` 段），`shortDate`
  保持固定 `dd/MM`；Bar 设置页 Appearance tab 新增 PreferenceInput。
- **Xkb 结论**：niri IPC 有键盘布局数据面（`niri msg -j keyboard-layouts`，
  B8.4 起 KeyboardLayoutService 消费进 SystemIcons 键盘槽）；独立部件同类
  重复，登记不做（写回 ROADMAP D1）。
- **probe 扩展**：`d1` 报告段（六态矩阵/天气租约/visualizer 租约/dateFormat/
  mediaGeometry）+ idleFace 三段几何字段；`wait_edge_window`（轮询窗口盒宽高
  比等翻转，修 2026-11-21 会话负载下窗口改尺寸 >0.9s 的预存时序失败——HEAD
  对照坐实非 D1 回归）；load_tsv_rows 容错空 ipc 载荷。
- **验证**：`tests/shell` 618 tests，仅 6 个 R 系失败为预存（HEAD stash 对照
  同名同数）；`probe-bar.sh --session --json` 全绿（exit 0，`logErrors: []`）；
  i18n 词条 8 条补齐（zh_CN）。新门禁
  `tests/shell/test_d1_design_unification.py`（状态层合一/交互 token/Media fill
  契约/天气接线/白名单/dateFormat）。
- **未验证（作者）**：四快修实机过目（托盘箭头 hover 浅深两模式、DiIdle 三段、
  铃铛不复活）、岛媒体面六态实机截图对照 end4 原图、天气有/无数据视觉、
  visualizer 实机频谱（本机未装 cava）、dateFormat 实机切换、预存 ColorUtils
  "undefined" 警告（Media material 无播放分支，HEAD 已有，另行立项）。

## D4a 配置架构与部件目录（2026-11-21）

- **dux 来源注册**：`references/dux-shell`（duxlabs-dev/dux-shell，MIT，提交
  `6933f989` 2026-11-07 本地检出钉住）登记入 references.md 第 6 节；Fork & Trim
  三件：`SettingsSpec.js`（SPEC 形态参考）、`BarWidgetDefaults.js`（DEFAULTS 表 +
  `option()` 回退链 + MIGRATED_GLOBALS 显式映射模式）、`WidgetModel.js`
  （字符串/对象混排 normalize + 注册表形状）。
- **schema 分层**：`[[bar.configs]]` 数组真相（单条起步、多 bar 就绪）；lane 条目
  字符串或 `{id, enabled, ...overrides}`；内存条目 `{widgetId, uid, enabled,
  overrides}`，uid 会话身份永不落盘（`widgetId@zone序号`）；island 单例去重
  （SINGLETON_IDS），其余部件放行多实例；缺失 lane 回退默认 lane、显式空 lane
  保持空——**该回退是本轮最大的根因修复**：初版把缺失当空数组，全新配置经
  `normalizeBarConfigs(undefined)` 得三条空 lane（probe styles sweep 全空坐实，
  bootstrap d4aBootState 逐步收窄到 `normalizeConfigLanes` 的 `: []` 兜底）。
- **默认值回退 + 注入协议**：`services/BarWidgetDefaults.js` `option()` 三层
  （entry overrides → 类型默认 → 全局兜底）；宿主 `injectWidgetEntry(loader,
  entry)` 向声明 `widgetEntry` 的部件注入（BarContent/VerticalBarContent 六个
  delegate 统一）；首个消费者 `Spacer.qml`（`size` 轴，默认 20 =
  design-system largeIncreased）。存量 16 部件的扁平轴读取按计划留 D4b 随每部件
  配置逐个收编。
- **最小化写入（[bar] 段）**：`barSectionJson() = diffSparseSection(barSectionRaw(),
  barSectionDefaults())`；全默认段整段消失（toJson 删空 bar 键）；条目无偏离坍缩
  回字符串、override 等于默认自我删除；fresh-boot 空段/单键落盘/恢复空段三态由
  probe `d4aPersistence` 钉死。其余段维持全量写（决策 3，全文件最小化另立项）。
- **版本链**：顶层 `configVersion` 键 + 头戳升 `nyxuri-config-schema: 3`（快路径
  探针同时接受 2/3——v2 文件的 bar 迁移在 QML 载入期完成，不走 python
  legacy-JSON 助手）；`ConfigMigrations.js` 逐级幂等迁移 + `LEGACY_LAYOUT_KEYS`
  显式键名映射；迁移种子复用纯函数 `resolveBarLayouts`（岛 one-shot 种子、
  legacy island.enabled 闸门、双区映射）——**v2→v3 else 分支曾漏调
  stripLegacyLayoutKeys**（probe legacyStripped 坐实后补）；迁移后
  configVersionDirty 一次落盘。
- **部件注册三处 + 目录归一**：`BarWidgetDefaults.js`（IDS/DEFAULTS/别名/单例，
  存储白名单 `barComponentIds` 改为派生）+ `ui/BarWidgetCatalog.qml`（label/icon
  共享目录，label 惰性翻译沿 DashboardBarWidgets 前例）+ `plugins/bar/
  BarWidgetFiles.js`（id→组件文件，大小写兜底处决、未知 id warn 落空）；三处 id
  集相等由 test_d4a 钉死。退役三份分散目录：`barComponentOptions`（服务层选项
  表）、`ui/DashboardBarWidgets.qml`（dashboard 私有 7 件目录）、
  BarContent/VerticalBarContent 双份内联 getWidgetUrl map。
- **id 更名与别名**：`divisor`→`separator` + 新 `spacer`；legacy 别名六组在
  load/normalize 归一（clockWidget/sysTray/resources/batteryIndicator/divider/
  dynamicIsland）；`normalizedBarWidgetStyles` 同步归一存量样式键。
- **UI 升级（不重建）**：SortableMultiSelectField 支持条目值 + `enabled` 列 +
  chip visibility 开关（禁用态 0.45 透明度保持几何）+ `allowDuplicates`（bar lane
  开、池关）+ uid 拖拽身份（重复 chip 各自隐藏/移动，不再互吸）；/
  LayoutDragCoordinator `dropped(uid, id, zone, index)`（uid 空 = 池新增）；
  BarComponentsCard 接条目视图 + 共享目录；entry 级 API：addBarEntry/moveBarEntry/
  removeBarEntry/toggleBarEntryEnabled/setBarLaneEntries/setBarEntryOverride
  （D4b 写侧就位）。Dashboard 布局卡继续走 setBarLayouts id 替换（有意边界，
  不感知 per-entry 状态）。
- **根因修复两笔（probe 抓出）**：①缺失 lane 回退默认（上述）；②moveBarComponent
  误加 `moving.length===0 → return false` 早退，杀死「不在场即添加」语义，岛
  恢复链路（islandInLayout true → idleFace/b96/b97）全断——改为不在场时以
  目标索引插入新条目。
- **probe 扩展**：`d4a` 报告节（entries/migration/persistence 三组 + 全局 ok 门
  纳入）；IPC 新增 d4aEntriesSet/d4aEntriesDump/d4aSingletons/d4aMigration/
  d4aPersistence/d4aBootState（启动诊断）；set/dump 两相分离修 delegate 重建与
  测量的竞态；IPC 字符串参数须裸词传参（`'"disabledOnly"'` 引号形式会带引号命中
  else 分支——沿 `ipc scene mediaOnly` 先例）；b97_persisted 换非默认轴验证
  写入（showMicToggle，最小化写入下 showBackground 默认值不再落盘）；
  `NYXURI_PROBE_KEEP=1` 保留 staged 树作事后取证。
- **验证**：`tests/shell/test_d4a_bar_config.py` 32 例全绿；定向回归 292 tests
  全绿（test_bar_runtime 探针门 exit 0，styles 六档真实 lane、d4a 三组证据齐）；
  test_shell_architecture 6 个 R 系失败为预存（stash 对照同名同数，非本轮引入）。
  更新既有契约钉：test_bar_end4（url map→注册表）、test_d1（白名单字面量→
  BarWidgetDefaults）、test_settings_pages（业务 owner 新名）、
  test_shell_architecture（双区同步→单真相派生视图）。
- **未验证（作者）**：实机 chip 显隐开关手感、spacer/separator 添加与拖拽、
  设置页目录 17 项过目、真实 v2 配置升级一次迁移零感知（本机 live 配置迁移）。

## D4b 每部件实例配置（2026-11-21 实现落地）

- **轴表**：`BarWidgetDefaults.DEFAULTS` 填充 13 部件轴（默认值全部 = D4b 前行为：
  迁移键照搬、新轴默认现视觉）；`workspaceNumberMap()` 纯函数承接 han/roman 字形
  （原 PersonalizationConfig 派生属性退役）；quickSettings/utilButtons 一组件
  （BarWidgetFiles 同映射 UtilButtons.qml）一表按引用共享
  （`DEFAULTS.quickSettings = DEFAULTS.utilButtons`）。
- **消费迁移**：Workspaces（shown/style/showAppIcons/alwaysShowNumbers/
  indicatorStyle 六轴 + active/occupied 状态色，默认皮肤限定，WorkspacesAlt 改读
  host.style）、UtilButtons 七槽、Resources/Resource 七轴（Resource 收注入
  iconStyle/showValue）、SysTray/SysTrayItem/TrayService、Divisor、ClockWidget
  （showDate/dateFormat 逐实例格式化，DateTime.date/longDate 全局长格式退役）、
  BatteryIndicator（showPercent/showPower 新轴 + 功耗行 W 文本 + 光学居中偏移）、
  Media（minWidth/maxWidth/showTitle/scrollAction 滚轮音量）、ActiveWindow
  （maxWidth + 点击）、WeatherBar/LauncherButton/PowerButton（点击）。Config 桥
  被取代的映射全部退役（m3.verbose/divider/resources 指针/utilButtons/tray/
  workspaces 四键/media 宽度/time.dateFormat）。
- **点击协议**：`plugins/bar/BarWidgetActions.qml` 单例（qmldir 登记）——9 预设
  （default/none/dashboard/quicksettings/launcher/overview/power-menu/lock/
  command）经 ActionGateway 分发（overview 走 CompositorDriver）；`command` 存
  **argv 数组**、`execute` 前 Array.isArray + 非空串校验——**不存 shell 字符串、
  不 sh -c**（红线）；`dispatchMouse(widgetId, entry, button)` 一行接入；设置页
  输入按空白拆分、不支持引号（登记边界）。
- **v3→v4 迁移**：`MIGRATED_WIDGET_GLOBALS` 显式键名映射（entryKey→[section,
  flatKey]，quickSettings 按引用共享 utilButtons 映射）；dux
  migrateBarWidgetGlobals 语义（逐实例复制/条目已有键赢/等于默认跳过/折叠后删
  全局键/幂等）；`[time].dateFormat` 折叠进 clock 条目；头戳升 4、快路径收
  2/3/4；seed 增 `defaults: BarWidgetDefaults.DEFAULTS`（默认值比对来源）。
- **设置面**：第四注册点 `ui/BarWidgetCatalog.qml optionsFiles`（契约：keys ⊆
  IDS、文件存在、quickSettings==utilButtons 页）；`BarWidgetPage` 实例编辑页
  （uid 定位、value()/set() facade、通用卡显隐+lane、Loader 载
  `plugins/bar/options/` 13 页并注入 page；死条目守卫回 overview）；chip 齿轮
  （SortableMultiSelectField `configureRequested` → Card → Section →
  GeneralBarPage.openWidgetEditor）；**非 manifest 路由**——uid 参数化页面不进
  导航/搜索（bar.modules.tray 锚点迁 TrayOptions 页内）。
- **tray 边界**：tintIcons/hidePassive/showItemId 逐实例（passive 过滤移 SysTray
  部件侧——`visibleNotInList` 本地计算，TrayService 只供原始桶、isPinned 改成员
  资格取模反转推导）；pinnedItems/invertPinnedItems 留 `[bar.tray]` 域共享
  （pin 单事实）。
- **退役清账**：BarModulesSection widget-scoped 组（~25 行）+ end4 isUsed 门；
  Appearance divider 三行 + Clock dateFormat 段；`barShowValues/barShowNames`
  **非死键**（quickpanel 弹层数据面，B9.7 落地时 UI 挂错卡片——本轮误判处决后
  probe 对照发现，恢复属性并把入口迁 UtilButtonsOptions "Hover popouts"）。
- **明确不迁（登记）**：island* 轴（岛页独立架构，待 D4c/D4e）、barWidgetStyles
  （右键改色 = D4c）、quickSettingsComponents（quickpanel 域）、overflow/
  placement/pill（D4c/D4d）。
- **probe 扩展**：`d4b` 报告节（migration/instances/clickVocabulary 三组 + 全局
  ok 门）；IPC 新增 d4bSet/d4bMigration/d4bInstances/d4bClickVocabulary；
  b97 系列全部改走 d4bSet 条目路径（divider/util/resources/number/micToggle
  持久化——后者须用 quickSettings id，默认右 lane 无 utilButtons）；dateFormat
  probe 自带 clock 舞台（默认 lane 无 clock 条目，staged 加入/恢复）；probe 引
  `plugins/bar` 目录 import（root 语境，qml_structure 豁免登记）。**修 probe 三
  bug**：sparseBarConfigs 返回数组（`sparse[0].lanes`）、迁移 legacy 键名
  （numberStyle 非 workspaceNumberStyle）、d4bInstances TypeError 抢在 lane 恢复
  前抛出把右 lane 变 3 clock（连锁杀死 tray 探测——TypeError 修复后自愈）。
- **验证**：`tests/shell/test_d4b_bar_config.py` 38 例全绿；probe 全绿（703 tests
  仅剩 test_shell_architecture 6 个预存 R 系失败，stash 对照同数）；i18n 词典补
  30 键（28 新 + D2 遗留 DND/Eth，test_i18n_catalog 回绿）；顺手修 D4a 遗留两红
  （test_weather_lifecycle STAMP 2→4、test_plugin_manifests island_loader 内联
  map 断言→注册表）；旧契约更新钉：test_bar_end4 7 项、test_d1 3 项、
  test_settings_pages 3 项、test_d4a 版本钉 4。
- **未验证（作者）**：chip 齿轮进 13 页实机过目、双实例隔离手感、电池功耗行、
  工作区状态色三模式、点击动作实跑（含自定义命令）、v4 升级零感知（本机 live
  配置）。

## D4c bar 级几何与样式（2026-11-22 实现落地）

- **范围拍板过程**：作者基准「跟 dux 对齐、不用管 Noctalia」（2026-11-21 对话）——
  dux D4c 键域零遗漏对齐（surfaceColor/surfaceCustomColor 补入效果组）；Noctalia
  特有项（胶囊厚度比/面板重叠/接触阴影/bar 级字体族）登记不拿。执行序修订：
  D4c 提前于 D5（作者「继续 D4」指令拍板，引擎连贯性优先）。
- **存储侧**：`services/BarDefaults.js`（新，bar 级轴正典表 + per-style 基线函数 +
  哨兵解析）；`ConfigMigrations.js` v5（`MIGRATED_BAR_GLOBALS` 框轴折叠 +
  `WIDGET_STYLE_KEYS` 当前档折叠，跳默认/幂等/头戳 5/快路径 2–5）；
  `PersonalizationConfig` bar 框属性全转条目派生视图（`setBarAxis` 写通道 +
  20 个具名 setter + `normalizeBarAxes` 全表钳制），`barSectionRaw` 只剩域数据面
  （showValues/showNames/quickSettingsComponents/tray）；右键样式 API 退役换
  `setBarEntryStyle/resetBarEntryStyle`（uid 寻址）。
- **视觉侧**：`plugins/bar/SegmentRoles.js`（dux 整抄）+ BarGroup `segmentRole`
  协议（融合角修复：隐藏端组不再吃掉 last 圆角）；BarContent/VerticalBarContent
  走 `resolvedBarSpacing/InnerPadding`（竖向基线独立：-4/-2）；`shellRadius` 别名
  ×3 宿主收敛 42 处 screenRounding 消费；BarGroup padding/描边/部件层不透明度
  轴化（优先级：实例覆写 > bar 轴 > segmented 基线）；flat 第五档（裸部件，
  transparent 语义保留）。
- **缩放**：`plugins/bar/BarScale.qml` 单例（qmldir 登记）× 115 处 bar 表面
  type-scale 绑定（python 扫乘，权值豁免）；settings 页/双表面卡/options 页不缩放；
  island 子目录与 quickpanel 回退不乘（隐式单例解析不可达——test_qml_structure
  拦截，岛时钟为 display 档几何，登记边界）。
- **窗口**：`Bar.qml` `sideMarginPx`（percent → 沿轴屏宽换算，0 = 沿用 px 轴）。
- **登记边界**：iconScale → D4e 密度（97 处 end4 字面图标槽，B-2 基线）；shadow×5
  → D4e 窗口增长基建（dux 阴影长在 Frame 翼形窗口上，今日窗口内画必裁切）。
- **验证**：`test_d4c_bar_config.py` 34 例（轴表哨兵/v5 映射/存储形态/消费面/设置页）
  + d4a(32)/d4b(38) 版本钉升 5；weston 沙箱 probe 全绿（d4c 三节 + d4a/d4b/b96/b97/
  六档样式回归）；tests/shell 全量 737 例仅剩 6 个存量失败（test_shell_architecture
  R 表断言，stash 净树复跑证实与本改动无关）。旧契约更新钉：test_bar_end4（style
  API/settled 形态）、test_settings_pages（appearance select 4→7）、
  test_weather_lifecycle（STAMP 5）、test_i18n（zh_CN 22 键，含 TOML 表头序修复）。
- **未验证（作者）**：见 ROADMAP 验收积压表 D4c 行（三几何轴/% 长度/flat/缩放/
  效果分组/融合角重排/v5 零感知）。

## D4d 行为与溢出（2026-11-22 实现落地，补录自 54c621a）

- **溢出系统**：`OverflowLayout.js` + `CenterLayout.js` dux verbatim 整抄（契约
  钉死）；BarContent/VerticalBarContent 双宿主各挂一引擎（活跃分支 Repeater
  测量、1ms Timer 防抖——禁 Qt.callLater（孵化期触发崩溃，probe 实证）、迟滞
  恢复）；`LaneOverflowHost` 溢出按钮（BarGroup 胶囊 + StyledPopup
  `pinnedOpen` 宿主）；BarGroup 迁居协议——widgetLoader 完成期一次性捕获，
  部件实例 lane↔弹层 re-parent 永不销毁；Media flexible 协议
  （natural/min/allotted）；spacer/separator/island 按 dux pinned 永不离开。
- **行为轴**（默认全部 = 现行，无版本迁移）：`autoHideDelay`(0) /
  `autoHideStrict`（只解弹层类锚定，D4d-2 拍板）/ `hideOnFullscreen`
  （NiriDriver `is_fullscreen` 透传 + CompositorDriver 门面，抬 Overlay）/
  `clickThrough`（掩码缩三条 lane 矩形 + dux 边缘条揭示与 settle 防抖）/
  `hoverPopouts`（吸收退役 tooltips 硬编码）+ `hoverPopoutDelay`（150ms，
  D4d-1 拍板）。
- **设置面**：Bar 页 Behavior 组七行；BarWidgetPage 共享 Overflow 组（四档
  overflowMode + 优先级，pinned id 不渲染）；zh_CN 词典 12 新键。
- **验证**：probe `d4d` 节（行为轴往返/解算器单跑——词表/priority 让位/always/
  迟滞恢复/300px 挤压实况/弹层迁居双程）+ `test_d4d_bar_config.py`（30 例）；
  全量 767 例绿。

## D4e 多 bar 与编辑体验（2026-11-22 / 11-28 实现落地，补录自 dc11133 + a14a358）

- **e1 存储**（dc11133）：`normalizeBarConfigs` 多条保留（id 去重/确定性生成、
  island 跨数组单例桶）、uid 带 bar 域、条目根 `enabled` 键、per-entry 稀疏写
  （多条目时纯净兄弟以 `{id}` 保留）、`selectedBarId` 会话态、
  `withBarConfig(barId)` 核心、add/delete/setEnabled/rename、单例守卫全链。
- **e2 窗口**：`Item{Repeater}×Variants` 两级相乘（Repeater 需 Item 父级；
  Component 须声明在 delegate 内），`barLayoutStateJson` 签名重建，横向先行
  装载序（exclusiveZone 声明序），窗口根持 per-entry `barConfig`/`axes`。
- **e3 轴穿线**：`barStyleContextOf(axes)` + `resolved*`/描边函数可选 axes
  尾参；宿主与 BarGroup 注入自己的 axes；`widgetBar` 第二注入协议覆盖
  hoverPopouts/hoverPopoutDelay/弹层锚定轴。顺修：Workspaces
  elementMoveSmall 死令牌（end4 同名 = expressiveFastSpatial → elementMoveFast）、
  DynamicIsland callLater 销毁竞态；新增动画令牌有效性门禁（test_d1）。
- **e4 设置面**（a14a358）：`ui/` 新增 `PreferenceGroup` /
  `PreferenceCollapsibleGroup` / `PreferenceControlledBy` /
  `PreferenceVisualPicker`，Header + 输入原子补齐复位槽；`BarManagerCard`
  多 bar 管理；`BarLaneSection` + `BarWidgetPickerPopup` +
  `QuickSettingsListCard` 列表化取代退役 `BarComponentsCard` chip 卡（-250 行）；
  `BarAppearanceSection`/`BarWidgetPage` 接四级复位与视觉选择器；13 页手写
  `options/*.qml` 评估后保留（manifest 5 型 `controls` 词表无法表达节标题/
  `visibleWhen`/hex 校验/`PreferenceAction`/argv/搜索锚点）。
- **e5 岛接入**：`DEFAULTS.island` 五键迁入 `island` lane 条目；`ConfigMigrations`
  v6（`MIGRATED_ISLAND_KEYS`）剥离平铺键与 `layoutMigrated`；
  `DynamicIsland.option()` 与 `IslandOptions.qml`（保留 `horizontalClock` 与
  `bar.island` 状态灯）。
- **e6 密度与叶级收口**：`DensityPresets.js` Fork & Trim；`iconScale` 轴 +
  `BarScale.fontFor/iconFor`；全部 bar 叶组件按 `widgetBar`/`barAxes` 与
  `resolvedBarHeight`/`resolvedVerticalBarWidth` 渲染；zh_CN 39 键。
- **验证**：probe `d4e` 节（store/signature/windows 三段：双 bar 存储往返、
  uid 唯一、单例归属、签名只随路由变化、窗口 two/off/clean 场景）+
  `test_d4e_bar_config.py`（16 例）；全量 784 例绿。

## D4f 样式原子化（2026-11-28 实现落地，补录自 896cf9f）

- **轴退役**：`cornerStyle`（6 档）× `borderless`（5 档）× `showBackground`
  → 正交原子轴（D-7）：`backplate`/`lanePill`/`tint`、`widgetStyle`
  （fused/separate/flat）、`capsuleRadius`（pill/rounded/px + `widgetRadius`）、
  `groupColor` 增 `transparent`、`edgeMargin`（0 贴边 / >0 悬浮）+ `sideMargin`
  （-1 Auto 推算）；六档旧观感逐档可由轴值复现（外形起点只写轴不落盘）。
- **纯解析器**：`plugins/bar/BarStyle.js`（零行为改先行抽取）→
  `services/BarDefaults.js` `deriveStyle`/`styleBoost`/`resolvedSideMargin`
  驱动；`services/BarStylePresets.js` 六档「外形起点」配方
  （applyBarStylePreset 写入、`currentPreset` 匹配失亮）。
- **单一外边距真值 + D-8 暗加成清账**：`Bar.qml` `windowMargins` 收敛
  （废 `layerGap`/`m3OuterGap`/`anchors.margins` 叠套）；`styleBoost` 仅保留
  `isLaneHug` +4 贴角装饰；退役 Islands −6 exclusiveZone、Islands 8px 内角
  （统一 6）、Panel +4。
- **schema v7**：显式映射迁移历史样式键（跳默认/幂等/头戳 7/快路径 2–7）；
  约 30 文件 57 处 `cornerStyle` 比较与 320 处派生旗标随解析器切换退役。
- **设置面重排**：`BarAppearanceSection` 外形起点 → 布局/+Advanced → 屏幕 →
  构成 → 材质/+Widget layer → 行为。
- **验证**：`test_d4f_bar_style.py` + tests/shell 回归绿；probe `d4f` 节
  （v7 迁移/预设写入/自定义失亮/D-8 退役校验/`capsuleRadius` + transparent
  groupColor）与 Weston 运行态 probe 全绿；实机视觉过目归作者。

## D4g 批一：单宿主并回（2026-11-28 实现落地）

> 台账缺口已补：D4d/D4e/D4f 三条系 2026-11-28 依提交史实（54c621a / dc11133 /
> a14a358 / 896cf9f）与 bar-config.md 证据节补录；当时未按追加式纪律即时入账，
> 流程教训记此处。

- **宿主侧**：`plugins/bar/AxisContext.qml`（新，dux `DBar/AxisContext.qml`
  整抄剪裁——留 edge/isVertical/isHorizontal/primarySize/crossSize，剪信号面
  与锚/位置变更 helper，宿主全程显式几何不吃它那套）；`VerticalBarContent.qml`
  退役删除（-716 行），轨行为并回 `BarContent.qml`（+268 净行）：orientation
  真相 = `axes.position`，`vertical` 为派生只读标记；三个 lane 的
  RowLayout/ColumnLayout 合并为单 `GridLayout`（`columns: vertical ? 1 :
  lane.length + 1`，子项 fill 轴翻转）；材质胶囊/融合角/中心胶囊圆角全部轴
  条件化（行镜像 top/bottom、轨镜像 left/right，逐角与原件等价核对）；
  `Bar.qml` 双 Component 切换退役（翻边不重建内容——`injectWidgetEntry` 增
  `vertical` 绑定注入，部件活体换轴）；边缘滚动条轨上零延展（轨向滚动归 D4h）。
- **probe 侧**：`probe-bar.qml` 装载轴驱动（双向 stage 同一文件，弃文件名选择）；
  probe 面（layout/windowDump）不改读取名——宿主横竖并集导出
  （laneCenterX/Width + laneCenterY/Height 等八几何 + 三 mask 面）。
- **注释/文案**：BarGroup/PersonalizationConfig/BarWidgetFiles/SegmentRoles/
  OverflowLayout 五处双宿主提法收敛为单宿主。
- **契约测试迁移**：`test_bar_end4`（竖向文件钉改为单文件轴钉 + Bar.qml 单挂载
  反向断言）、`test_d4a`（注入协议单文件）、`test_d4c/d4d`（双宿主元组改单宿主，
  溢出按钮 12 处/6 id 归一，mask 面钉更新）。
- **验证**：bar 相关 275 例绿（end4/d4a–f/runtime/manifests/architecture）；
  会话 probe 两轮全绿零 logErrors（`vertical` 六例几何与并轨前一致：36/40 宽、
  居中 678/84、岛过滤；`windowProbe` top→left→right→bottom→top 往返零残留）；
  check.sh qml-format 绿（BarContent/Bar/probe/PersonalizationConfig 六文件
  format 归一，其中 probe-bar 245 行与 PersonalizationConfig 24 行为 HEAD 既有
  漂移随改动文件契约一并归一，如实在案）。
- **环境阻断（如实报告）**：check.sh `qml-lint` 无法运行——Quickshell 针对
  Qt 6.12.0 构建、系统 Qt 已升 6.12.1（包需重编），且实机会话已有 qs 实例
  占用 tooling；lint 缺位由运行态 probe（零 logErrors）与 275 例契约测试覆盖，
  不视为通过。
- **未验证（作者）**：左右轨排布与融合角/材质胶囊角视觉（B9.4 验收项不变）。

## D4g 批二：部件能力目录（2026-11-28 实现落地）

- **目录侧**：`ui/BarWidgetCatalog.qml` 17 条目全量声明 `orientations`，轨可用部件
  再加 `verticalMode`——词表闭合 D-9 三语法（`stack`/`rotate`/`iconPopup`），
  **缺字段 = 无轨面判定**，无第四值；导出 `verticalModes` 词表 +
  `supportsVertical(id)` / `verticalMode(id)` 纯函数 helper。
- **逐部件审计分类（钉真值，非愿望）**：`stack`×11（tray/systemIcons/
  utilButtons+quickSettings/workspaces/visualizer/weather/separator/spacer/
  launcherButton/powerButton——沿轨重排或单图标格）；`rotate`×1（battery，
  进度条 -90°）；`iconPopup`×2（activeWindow/media——轨面是裸图标退化面，
  dux `FocusedApp`/`Media` 竖向退化基线，悬停弹层半边未建，注释如实标注不预支
  批三）；无轨面×3（island——轨上被 middle lane 过滤，紧凑面归批三；clock——
  批三首位；systemMonitor——表盘未适配轨宽）。
- **设置面三处消费 `supportsVertical()`**（选中 bar 为轨时生效，互不删除用户
  配置）：`BarWidgetPickerPopup` `blockedOrientation`（复用 blockedSingleton
  模式：block 图标 + subtext）、`BarLaneSection` 在册行 subtitle 链追加说明、
  `BarWidgetPage` `editingOnRail` capability 提示行（PreferenceInfo）。
  **引擎零消费**——`BarContent` 不读能力数据（`test_d4g` 反向钉死），装载
  不变，批三语法落地前轨上照挂现状。
- **文案**：zh_CN 三键（「竖向状态栏」「这个部件还没有竖向形态」「竖向状态栏上
  暂不可用」）；en 走键名回退（en_US.toml 只承载复数特例的既有形态）。
- **probe**：`d4gCatalog` IPC 节（catalog 数据级断言：17 行分类、词表闭合、
  auditVerdict、逐行 vertical⟺mode 配对）+ `probe-bar.sh` 采集/report.d4g
  接线；设置面禁用手感本身归实机。
- **验证**：`tests/shell/test_d4g_bar_config.py` 11 例绿 + bar 系定向回归
  250 例绿（d4a–f/end4/island/resources/manifests）；会话 probe exit=0 全绿
  零 logErrors（d4g 节 + vertical 六例 / windowProbe 往返 / d4a–f / b96 /
  b97 全部回归）；qml-format 归一（BarLaneSection 含 HEAD 既有漂移两处随改动
  文件契约归一，如实在案）。
- **环境阻断（如实报告）**：qml-lint 仍不可用——Quickshell 针对 Qt 6.12.0
  构建、系统 Qt 已升 6.12.1（包需重编，承批一）；由运行态 probe 零 logErrors
  与契约测试覆盖，不视为通过。
- **存量发现（非本批引入，HEAD stash 复现归属 D4f）**：`test_i18n_catalog`
  2 处失败——D4f 设置面重排遗留 16 个 I18n.tr 字面量缺 zh 键（"Margins,
  spacing, and content scaling"/"Structure"/"Bar backplate"/"Lane pill"/
  "Material tint"/"Widget style"/"Capsule radius" 等）+ 4 个 D-7 退役死键
  （"Borderless mode"/"Corner radius"/"Corner style"/"Show background"）。
  归 D4f 清账，未顺手修。
- **未验证（作者实机）**：picker 禁用与说明手感、在册行标注、实例页提示行
  视觉；轨上 activeWindow/media 裸图标面维持现状的观感确认。

## D4g 批三：竖向岛紧凑面 + clock 轨面升级（2026-11-28 实现落地）

- **批二勘误（证据拨正）**：roadmap「clock 与 systemMonitor 没有竖向处理」
  与代码不符——两者自 B9.4 起即有轨面（`BarWidgetSwitcher/Area` 换轴的
  colDefault/colMaterial：clock 时间分段竖排、systemMonitor 五仪表竖列），
  probe centerOnly 场景轨上 clock 早已渲染。批二按 roadmap 钉的「无轨面」
  判定随之修正：island/clock/systemMonitor → 轨可用（stack），「缺
  verticalMode = 无轨面」协议保留（现行 17 部件全部轨可用，判定空集待未来
  部件）；`test_d4g` EXPECTED_CAPABILITY 与 probe `d4gCatalog` 判定同步翻转，
  `test_island_end4`/`test_bar_end4` 的过滤钉随形态升级。
- **竖向岛**：撤销 end4 的轨上岛过滤（`BarContent.filterLayout` 的
  `if (root.vertical)` 块退役）——岛作为 middle lane 成员在轨上装载。pill
  沿轨生长：宽 = 轨厚 `railCrossSize`（`resolvedVerticalBarWidth`），高 =
  活动面沿轨长度 `railPillLength`（各 provider 带 `railLength`，idle 经
  `idleRailContentLength` 回调上报，2× 轨厚为上报前下限）；整胶囊
  `min(w,h)/2` 代 dux 贴边角拆分（岛住 middle lane 不贴边）；宽/高动画各随
  己轴（`Behavior enabled` 门）；`x:0/y:0` 显式定位（禁条件锚）。四面 column
  变体（dux `compactColumn`/`pillTarget(along, cross)`/SystemLevelCompact
  `verticalFace` 血统）：idle 三段竖排（头像上/`ClockContent` vertical 卫星
  中/状态图标列下，inline component 复用三件套）、OSD 图标上+数值下、媒体
  封面上+播放键下（文字/控制/频谱半边 `!di.vertical` 门控为行面专属）、会话
  四动作竖排（`ActionDelegate` inline component）、通知图标面（文本面挂窗口
  增长基建）、电池图标+百分数（**修一个 Component 双根——单根约束下编译
  empty，包 Item 壳**）；badges 行仍横面专属。
- **clock 轨面升级**：caelestia `modules/bar/components/Clock.qml` Fork &
  Trim 换血 colDefault/colMaterial——单 `RailClockFace` inline component
  （`materialSkin` 分色），日期块（weekday/日/分隔线，`showDate` 轴门控）+
  HH/MM 逐行 TextMetrics 光学匹配（`railLineScale`：`fontFor` 血统，窄行最多
  +5%、"11" 固定 +15%）+ am/pm 行；dateFormat 长格式仍行面专属。两处对原件
  偏离如实登记：fit 阶段（`railFitScale`，轨厚 28–64 轴、基号向最宽行收缩，
  原件内宽固定充裕；内边距预算 8px）与像素缩放代可变字体 width 轴（钟体可
  配置不保证 variable）。退役失去消费者的 `hasAmPm`。
- **顺手修复（D4e 引入的存量损坏）**：`NetworkSpeed.qml` colDefault 分支
  `BarScale.fontFor(root.widgetBar)For(root.widgetBar)` 重复尾缀——竖排分支
  语法错误（该文件竖面会 compiled empty），删冗余尾缀。归属 D4e 引入、批三
  轨面工作触碰时发现，如实在案。
- **probe**：`d4gCatalog` 判定翻转（17 全轨可用 + auditVerdict）；
  probe-bar.sh 竖排段增 `d4g_rail_state` 采集（left/floating/default 实况：
  idle 紧凑胶囊 + `ipc osd volume` 触发 OSD 轨面，用后复位）；竖排 default
  场景判定翻转（middle == ["island"]、岛宽 = 轨厚、高 > 轨厚、沿轨生长）；
  windowDump 竖排判定取条目对象 `widgetId`（layout() 与 windowDump 形态不
  同，第一版判定取错形态——两轮 probe 才校准，如实在案）。
- **验证**：契约 286 例绿（d4a–g/end4/island/resources/manifests/ai_specs；
  i18n 2 处失败仍为批二登记的 D4f 存量，未顺手修）；qml-format 14 文件过；
  **会话 probe exit=0 全绿零 logErrors**——d4g 节（17 全轨可用 + rail：
  idle 36×132 沿轨居中生长、OSD 实况触发 36×76）+ vertical 六例（default
  场景 middle=[island]、centerOnly=[clock]）+ windowProbe 翻边往返零残留 +
  osd/keyboardOsd/idleFace/islandRestored/d4f/b96/b97/tray/d1/d2 全部回归。
  过程实录：第一轮 DynamicIsland 编译失败（battery 组件双根），Loader
  status 3 + qs 日志 `Expected token '}'`（626:1）定位——一处是双根、一处是
  重构吞掉 pill 收尾括号，qmlformat/括号计数脚本兜底（qmllint 仍被 Qt 版本
  阻断，见批一）。
- **未验证（作者实机）**：轨上岛 idle/OSD 面观感与手感（132 长度的时钟卫星
  视觉、OSD 换装节奏）、clock caelestia 堆叠轨宽适配实观、媒体/会话轨面
  （probe 契约钉 + 实况未覆盖：媒体面无播放器不出、会话面需 diSessionOpen
  触发）、SystemIcons 轨面未动（批二维持）。


## D0 交互反馈合一（2026-11-21 随 D1 落地）

- 两份 `StateLayer`（bar 私有 end4 枚举版 + `ui/` M3 版）合一：end4 枚举版与 `StateOverlay` 退役，`ui/` 版补 `dragged` 态（press 10 > drag 16 > hover 8 > focus 10）成为唯一正典，`Workspaces` 内联消费。
- `RippleButton.colBackgroundToggled/ToggledHover` 死属性激活为真背景填充、`stateLayerOpacity:1` 隐形压制链删除（全库 25 处手动绕行赋值清除，四项透明度默认直取 `Appearance.interaction`）；press 0.12→0.10 对齐契约。门禁 `tests/shell/test_d1_design_unification.py`。

## D4g 批四：默认布局与避让审计（2026-11-28 实现落地）

- **批四a（默认布局与桥收敛）**：`defaultRailLayout*` 裁剪版独立成表、`defaultBarLayoutsFor` 单入口解析、未定制 lanes 翻边活体重解析、sparse 写入方向感知；`Config.options.bar.vertical` / `bar.bottom` 派生桥视图退役，仲裁改 `islandInLayout`，probe 舞台改读条目轴。
- **批四b（避让审计）**：`ScreenBarLayout` 投影单例 + `BarScreenLayout` 纯库（dux `LayoutResolver` Fork & Trim）；横竖双 bar 转角 = 先建图占角（`configOrder` 裁决）、后建图者让 `band+4` 接缝；通知/侧栏 per-screen 纯几何让位（启动器登记不动；dock 角接合与窄屏左轨登记边界）。

## D4h 行为补遗（2026-11-28 实现落地）

- **四条目轴**（`autoHideSmart`/`pushWindows`/`superReveal`/`peekOnWorkspaceSwitch`，全默认 = 现行行为，无版本迁移，版本链停在 7）：
  - 三态分段控件（关/开/智能）经 `setBarAutoHideMode` 写两键；smart 复用 autoHide 通道机器（`workspaceHasWindows` 经 `CompositorDriver` 门面，无窗 → 常驻+占位、有窗 → 边缘条揭示）。
  - `pushWindows`/`superReveal` 由桥内部键升格条目轴（`Bar.qml` 与 `Workspaces` 图标演示面读所在 bar，100ms 延迟收归共享常量 `SUPER_REVEAL_DELAY_MS`）。
  - `peek` 80ms 去抖 / 450ms 停留接 `mustShow` 链（`PEEK_DEBOUNCE_MS` / `PEEK_STAY_MS` 常量不设轴；有效 → 有效 id 转换才算切换）。
- **轨滚动区**：`BarContent` 滚轴条方向感知（轨 = 沿轨上下半、按中道几何旋转；沿用 start/end 轴对零新键；`ScrollHint` 增 top/bottom 侧语义）。
- **设置面与边界**：桥收敛 `autoHide.enable` + `hoverRegionWidth`；设置面三态 picker 替换 toggle、五行 `mode != off` 可见 + manifest 锚 `bar.behavior.autohide`。`ScreenBarLayout` 避让跟随轴不跟随实况可见性（实况级让位挂 D5 窗口增长基建）。
- **验证**：probe `d4h` 节 + 契约测试 25 例 + `tests/shell` 全量 859 例绿。

## 存量待实机验收明细快照（2026-12-05 自 shell/ROADMAP 迁入）

> 下表留存各期人工过目细项（状态仍均为 `待验收`，主线仅以域级摘要呈现）：

| 项 | 剩余人工验收细目 |
| --- | --- |
| B9.0 token/圆角基线 | bar 六档样式截图对照 |
| B9.1 SysTray | 实机托盘 pin/unpin、菜单开合、外点关闭、重启保留、Tray 四设置落盘 |
| B9.2 SystemIcons | 实机 hover/tooltip/滚轮音量、真实外设低电通知 |
| B9.3 岛真相 | 岛增删/重启不复活、通知宿主恢复、idle 横向时钟视觉 |
| B9.4 竖向 bar | 左右边缘实机排布、弹层/通知避让手感 |
| B9.5 外边距 | 0/12/24 三档截图与 exclusiveZone 跟随 |
| B9.6 表现基线归零 | 四工作区样式、右键改色弹层、弹层令牌逐项过目 |
| B9.7 设置清账 | 多屏选择、autoHide 手感、space 分隔条、utilButtons 七槽、Resources 五表盘 |
| D1 Bar 收尾与快修包 | 四快修实机过目（托盘箭头 hover 浅深两模式、DiIdle 三段几何、铃铛不复活）、岛媒体面六态截图、天气有/无数据视觉、visualizer 实机频谱、dateFormat 实机切换 |
| D2 SystemIcons QS 化 | 实机 hover 手感、150ms intent 防误触体感、浅深两底色可读性 |
| D4a 配置架构与部件目录 | 实机 chip 显隐开关手感、spacer/separator 添加与拖拽、设置页目录 17 项过目、升级配置一次迁移零感知 |
| D4b 每部件实例配置 | 实机 chip 齿轮进实例编辑页（13 页过目）、双实例隔离手感、电池功耗行视觉、工作区状态色三模式、点击动作实跑（含自定义命令）、升级 v4 迁移零感知 |
| D4c bar 级几何与样式 | 实机过目：间距/lane 内边距/部件内边距三轴（Auto↔显式值）、两端边距 % 模式、flat 档裸部件 + 右键弹层逐部件背景、方角/圆角覆写链、内容缩放、表面色/不透明度/边框与部件层描边分组、隐藏部件融合角重排、升级 v5 迁移零感知 |
| D4d 行为与溢出 | 实机过目：窄屏/加件触发溢出按钮手感与弹层迁居、overflowMode 四档/优先级实跑、autoHide 延迟与 strict 节奏、全屏进出 reveal、点击穿透空隙点击与边缘揭示、hover 弹层 150ms 体感、Behavior 设置组七行 |
| D4e 多 bar 与设置面 | 实机过目：多 bar 创建/切换/启停/删保护、双 bar 排布与不同厚度/缩放/screenList、列表式部件拖拽与溢出收拢、灵动岛参数迁入 entry 与密度预设 |
| D4f 样式原子化 | 实机过目：外形起点六配方视觉等价（除 D-8 退役三项）、原子开关正交组合、Appearance 重排与 Advanced/Widget layer 折页、升级 v7 迁移零感知 |
| D4g 竖置成型 | 实机过目：左右轨排布与翻边活体换轴（单宿主不重建）、岛紧凑面四态、clock 轨面栈排与光学匹配、能力目录三处禁用说明、双 bar 转角接合与通知/侧栏让位、轨默认布局与 sparse 修复零感知 |
| D4h 行为补遗 | 实机过目：智能隐藏有窗/无窗切换手感、切工作区 peek 体感（80/450 节奏）、按住 Super 显出与 Workspaces 图标演示、隐藏时占位的窗口避让、轨滚轮上下半动作与 ScrollHint 视觉、设置面三态 picker 与五行门控 |
| T3 M3/M4 设置页积木化 | 核心四页 + 全页面实机视觉过目 |
| P4 主题契约/取色引擎 | 壁纸切换、深浅代调链路、模板 hooks 实机行为；镜像色板长期策略拍板 |


## B 卷定案与已确认历史决策（2026-12-05 自 shell/ROADMAP 迁入归档）

### 沿用定案（B 卷，2026-11-14）

B-1 三 lane 自由拖拽、空 lane 不占位 · B-2 end4 相对几何为准绳（**字号条款已被 D-1 修订、高度加成条款已被 D-8 修订**）、Float/Hug/Panel 高度加成、padding/间距/圆角关系照 end4 · B-3 岛的唯一真相是布局成员 · B-4 Timer/Recording 下架 · B-5 验收只认运行态 · B-6 有上游源一律 cp 原件再剪裁 · B-7 SysTray Windows 式可见区+overflow · B-8 SystemIcons 抄 UtilButton 按钮语言（展开交互由 D-2 增补）· B-9 外边距两项设置 · B-10 岛媒体面恢复 end4 原样（执行归 D1）。

### 已确认的历史决策（不重开）

- 自有 C++ 构建链已移除；运行实现收敛为纯 QML/JS/脚本，公开标识统一为 `nyxuri`。
- 原版参考树仅本地查阅，不进运行时；上游历史材料与 Nyxuri 契约分开维护。
- Cava、地图、歌词和窗口预览不属核心能力；Cava 与歌词以按需消费者形态保留（媒体面可见且播放时才拉起，停用即释放）。
- 设置双轨终局保留（dashboard 不合并）；Caelestia nexus 原子为 settings 正典；blob C++ 形状系统不移植（同色矩形 + blur 近似，见 D-5 澄清）；设置搜索框对齐原版纯视觉占位，过滤+深层直通独立立项暂缓（深链机器保留由 Spotlight 通达）。
- 资源策略区分运行时资产、生成文件、缓存和测试 fixture；天气图标用 Material Symbols。
- 文档体系按 [docs-charter](../docs-charter.md) 分层治理；归档只进不改。


## D 卷定案登记（D-1 ~ D-10）与 D3 试点归档（2026-12-05 自 shell/ROADMAP 迁入）

| # | 决策 | 结论 |
| --- | --- | --- |
| D-1 | 字号一张表 | 全库唯一 type scale = `NexusStyle` 的 M3 表（caelestia/M3 官方数值），bar 一并迁移。**修订 B-2 字号条款**：end4 基线保留几何/间距/圆角，字号升级 M3 |
| D-2 | SystemIcons 交互 | hover 展开 + 数据（26↔54px / 200ms / 150ms 防误触）；登记有意原创 |
| D-3 | 岛屿终局 | end4 岛为默认形态；Clavis 撑大岛为 opt-in 可选风格，兼联动机制试点（D3）；不催办不关闭 |
| D-4 | 旧账处置 | B 卷差异矩阵冻结为 [b9-baseline-matrix](b9-baseline-matrix.md)，作 B9 验收依据 |
| D-5 | 抄件宪章 | 分层认亲/四问/换血纪律/出生律为唯一抄法，契约落 design-system；「不移植 blob C++ 形状系统」维持，但纯 QML SDF ShaderEffect 融合不在此限 |
| D-6 | D3 试点处置 | 撑大岛联动试点暂时放弃（恢复触发条件登记 [delayed-decisions](../delayed-decisions.md)）；主线转入 D4 按既定执行序推进 |
| D-7 | 样式真相 | 轴是唯一存储真相；`cornerStyle`/`borderless`/`showBackground` 退役为外形起点配方（一键写轴、不落盘），六档旧观感逐档可由轴值复现 |
| D-8 | 老预设暗加成 | 三处暗加成退役：Islands 预留 −6、Islands 内角 8、Panel +4 高度。**修订 B-2 高度加成条款**：Float 的 +2×gap 与 Material hug 的 +4 改由几何推导保留 |
| D-9 | 竖置范式 | 竖置 bar 是轨：部件能力目录 + 竖置默认布局 + 三种竖向部件语法，同一组轴横竖同值；竖向岛进 D4g，只做沿轨紧凑面，文本面挂窗口增长基建 |
| D-10 | 风格三层 | 全局刻度 → bar 轴（跟随/覆写）→ 部件实例；全局刻度落主题页「外形」组 |

### D3 岛屿定案评审 + 联动机制试点（暂时放弃，2026-11-21）

- 产出三形态收益表：end4 固定厚度岛（现状默认）/ Clavis 撑大岛 / dux 多模式（docked/overlay/floating）。
- 撑大岛作为联动重武器机制验证试点：clavis Keystone 三窗口架构整抄剪裁——全屏交互窗（`exclusiveZone -1`）+ 贴边细条预留窗 + 1×1 键盘窗；窗内 Item 锚边向屏内生长（500ms 弹性贝塞尔）；窗口级 mask Region 限定输入；SDF 融合用 clavis `long_split.frag.qsb`（纯 QML ShaderEffect）。
- 定位（D-3）：opt-in 可选风格，默认仍是 end4 岛；全屏常驻窗的性能代价进 probe 度量（A 卷口径）。
