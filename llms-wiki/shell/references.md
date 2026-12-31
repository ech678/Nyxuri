# 上游参考资料与重现指南

> 本页说明本地参考树的来源、重现命令与检索方式；运行契约以源码与测试为准。

本工程在演进过程中参考了以下上游参考树。本地检出位置为仓库根 `references/` 与 `shell/references/`（均由根目录 `.gitignore` 排除），新环境中未必存在；缺少时按以下来源获取，不凭本地搜索结果判断上游是否包含某个控件。当前本地树的实际提交与差异见 `references/README.md`。

Bar 资源控件的补齐版本为 `pctrade/end4-pC` 提交 `b881970bfc25ff92b0f72b751c810a178c5fc677`（GPL-3.0-or-later）：`BarWidgetSwitcherArea`、`ClippedOutlineCircularProgress`、`ResourceCard`、`StyledProgressBar` 均先复制完整原件，再适配导入路径。颜色和动画仍使用本项目 Token；常用采样与显示默认值采用该版 Config 的 resources 字段。

其余参考：

## 1. 母体参考：Clavis (`clavis-15403b9`)
- **上游来源**：[StatIndet/quickshell](https://github.com/StatIndet/quickshell)
- **基准提交**：`15403b9`（对应主干 commit `91cdecb`）
- **本地位置**：`shell/references/clavis-15403b9/shell/`（上游当前 main 为 `fc1d5fa`；旧基准 `15403b9` 已不在上游 refs 中，按 main 提取供检索）
- **重现与提取命令**（若在新环境需要重新考证）：
  ```bash
  git clone --depth 1 --branch main https://github.com/StatIndet/quickshell.git /tmp/clavis
  mkdir -p shell/references/clavis-15403b9/shell
  cp -a /tmp/clavis/. shell/references/clavis-15403b9/shell/
  rm -rf shell/references/clavis-15403b9/shell/.git
  ```
- **检索方式**：参考树被 Git 忽略，检索原版须显式使用
  `rg --no-ignore shell/references/clavis-15403b9/shell`，
  不得因普通 `rg` 未命中而判断原功能不存在。
- **参考内容**：历史 UI 布局、参数 Token、动效曲线参考。Nyxuri Shell 在此基础上移除了 113 项自有 C++ 插件与 CMakeLists.txt，改用纯 QML/JS。

## 2. 纯逻辑架构参考：iNiR
- **设计启发**：按功能域组织模块、Niri IPC 集中式单一状态源服务（`app/services/NiriService.qml`）、去 C++ 化纯 QML 取向。
- **现行状态**：部分纯逻辑工具与资源消费者采用 Fork & Trim，文件头保留来源；`plugins/bar/widgets/ResourceUsageMonitor.qml` 基于 `snowarch/iNiR` 的 `28365436c2a00d083d29503aacfc0b5b321d67c6`（GPL-3.0），适配现有 SystemMonitorService 租约，不另起采样后端；`plugins/umbriel/UmbrielModel.js` 与 `UmbrielToml.js` 基于 `snowarch/iNiR` 的 `6f808a11527c33e36fbb324b1f52c584bd21c99a`（GPL-3.0）Fork & Trim，承接 Umbriel JSON-lines IPC 与 TOML 键位解析。

## 3. 设置界面与安卓视觉范式参考：Caelestia Shell (`caelestia`)
- **上游来源**：[caelestia-dots/shell](https://github.com/caelestia-dots/shell)
- **基准提交**：`2e1c51f`
- **检索方式**：参考树保持在本地 `shell/references/caelestia/`，由 `.gitignore` 排除。检索使用 `rg --no-ignore shell/references/caelestia`。
- **参考内容**：T3 Nexus 安卓风味（Material Design 3 Master-Detail）视窗与分组卡片范式——双行信息流分类导航（NavPane）、连通偏好设置原件（`ConnectedRect` 几何派生 `InfoRow` / `ToggleRow` / `SliderRow`）、大标题头部与 Hero Banner 设计参考。Nyxuri 在此基础上坚持纯 QML/JS、无外部二进制插件绑定并兼容现有 `SettingsBackend` 统一状态。

## 4. 插件系统与宿主骨架参考：Omarchy (`omarchy`)
- **上游来源**：[basecamp/omarchy](https://github.com/basecamp/omarchy)
- **基准提交**：`0740d1bbaeaa7bf08ccb1b9f3c8507575068351b`
- **本地现状**：已按 `0740d1b` 钉住并按下方规则裁剪（`shell/` + `docs/` + `agents/` + `manual/32-shell-plugins.md`）。
- **重现命令**（全量 tarball 较大，推荐 blobless + sparse-checkout；`manual/` 只留 32 号插件指南）：
  ```bash
  git clone --filter=blob:none --no-checkout https://github.com/basecamp/omarchy shell/references/omarchy
  cd shell/references/omarchy
  git sparse-checkout init --cone
  git sparse-checkout set shell docs agents manual
  git fetch --depth 1 origin 0740d1bbaeaa7bf08ccb1b9f3c8507575068351b
  git checkout FETCH_HEAD
  find . -mindepth 1 -maxdepth 1 ! -name shell ! -name docs ! -name agents ! -name manual -exec rm -rf {} +
  find manual -mindepth 1 -maxdepth 1 ! -name 32-shell-plugins.md -exec rm -rf {} +
  rm -rf .git
  ```
- **检索方式**：参考树由 `.gitignore` 排除，检索使用 `rg --no-ignore shell/references/omarchy`（协议文档在 `shell/` 之外，勿把检索范围写死为 `omarchy/shell`）。
- **参考内容**：S0 骨架整抄的原始蓝本——`shell.qml` 常驻宿主 + `Commons/` `Ui/` `services/` `plugins/` 结构、`PluginRegistry` 运行时插件注册表、manifest 协议（`schemaVersion` / reverse-DNS `id` / `kinds` / `entryPoints`）的装载与校验实现、Quickshell 0.3.2 上插件动态加载的实跑解法。协议与骨架照抄、目录名小写化；其 `shell.json` 开关状态不抄（单一真相留在引擎账本）。协议文档位于参考树 `docs/omarchy-shell.md`、`manual/32-shell-plugins.md`、`agents/skills/shell-dev.md`。

## 5. 纯 QML 视觉参考：end-4 (`end4-pC`)
- **上游来源**：[pctrade/end4-pC](https://github.com/pctrade/end4-pC)（GPL-3.0-or-later）
- **基准提交**：`b881970bfc25ff92b0f72b751c810a178c5fc677`
- **本地位置**：`shell/references/end4-pC/`（`.gitignore` 排除）；检索用 `rg --no-ignore shell/references/end4-pC`。
- **重现命令**：
  ```bash
  mkdir -p shell/references/end4-pC && cd shell/references/end4-pC
  git init -q && git remote add origin https://github.com/pctrade/end4-pC.git
  git fetch -q --depth 1 origin b881970bfc25ff92b0f72b751c810a178c5fc677
  git checkout -q FETCH_HEAD && rm -rf .git
  ```

## 6. Bar 自定义引擎参考：dux-shell (`dux-shell`)
- **上游来源**：[duxlabs-dev/dux-shell](https://github.com/duxlabs-dev/dux-shell)（DMS，MIT）
- **基准提交**：`6933f9893334cfd742656950540aa0e6bd3940ff`（2026-11-07，本地 git 检出钉住）
- **本地位置**：仓库根 `references/dux-shell/`（`.gitignore` 排除）；检索用 `rg --no-ignore references/dux-shell`。
- **参考内容**（D4 卷，MIT 兼容直接 Fork & Trim）：「GUI 设置面板驱动」流派的 bar 自定义引擎——
  `quickshell/Common/settings/SettingsSpec.js`（SPEC 表：def/coerce/onChange/persist + barConfigs 数组默认值）、
  `quickshell/Common/settings/BarWidgetDefaults.js`（每部件默认值表 + `option()` 回退链 + `MIGRATED_GLOBALS` 显式键名映射）、
  `quickshell/Modules/DBar/WidgetModel.js`（lane 字符串/对象混排 `normalize()` + `componentNames` 注册表）、
  `quickshell/Modules/DBar/OverflowLayout.js` / `SegmentRoles.js` / `DensityPresets.js`（D4c/D4d/D4e 来源件）。
- **不搬清单**（ROADMAP D4 头注）：Go 后端、matugen 全量联动、插件市场与 lock、Frame、哥特切角、多合成器修补层。

## 7. Bar 极度解耦与风格化参考：Noctalia (`noctalia-legacy-v4`)
- **上游来源**：[noctalia-dev/noctalia](https://github.com/noctalia-dev/noctalia/tree/legacy-v4)（`legacy-v4` 分支，MIT）
- **基准提交**：`f6c7c01bb`（2026-12-05；当前本地树按 `legacy-v4` 分支浅克隆，旧短提交未单独钉住）
- **本地位置**：仓库根 `references/noctalia-legacy-v4/`（`.gitignore` 排除）；检索用 `rg --no-ignore references/noctalia-legacy-v4`。
- **重现命令**：
  ```bash
  git clone --depth 1 --branch legacy-v4 https://github.com/noctalia-dev/noctalia.git references/noctalia-legacy-v4
  ```
- **参考与复用内容**（ROADMAP `Bar 重整`）：
  - `Commons/Style.qml` + `Modules/Panels/Settings/Tabs/Bar/AppearanceSubTab.qml`（零预设卡片墙的正交造型系统：`barType` Simple/Floating/Framed、`density` `mini..spacious` 派生尺寸、`fontScale`/`widgetSpacing`/`contentPadding`/`showCapsule`/`capsuleColor`/`showOutline`）；
  - `Modules/MainScreen/Backgrounds/ShapeCornerHelper.qml` + `BarBackground.qml`（4 态拐角与 `OddEvenFill` 全屏相框挖空）、`BarExclusionZone.qml`（排他区与 1px 渗色）；
  - `Modules/Bar/Bar.qml` + `Modules/Bar/Extras/BarWidgetLoader.qml` + `BarPillHorizontal.qml` + `BarPillVertical.qml`（纯矩形底布 + 无胶水融合的平等自绘原子部件模型与双向 hover 胶囊，本库以 `BarCapsule.qml` + `BarHoverPill.qml` 落地）；
  - `Modules/Bar/Widgets/*` + `Modules/Panels/Settings/Bar/WidgetSettings/*` + `BarWidgetSettingsDialog.qml` + `Modules/Panels/Settings/Tabs/Bar/WidgetsSubTab.qml` + `Widgets/NSectionEditor.qml`（纵向堆叠 Left/Center/Right 三区 × 区内 3 列圆角矩形控件筹码、跨区拖放与弹窗编辑；沿用 Nexus 原件换血，不搬 `N*` 基础控件与 `MainScreen` 单窗合并架构）。

## 8. 纯声明式 QML Material 3 / M3E 参考：QmlMaterial (`QmlMaterial`)
- **上游来源**：[hypengw/QmlMaterial](https://github.com/hypengw/QmlMaterial)（MIT，Qt 6.8+）
- **基准提交**：`dcf1d0d1ed94e588e27fb715de0ca5abb7152f93`（2026-12-19，本地浅克隆钉住）
- **本地位置**：仓库根 `references/QmlMaterial/`（由 `.gitignore` 排除）；检索用 `rg --no-ignore references/QmlMaterial`。
- **重现命令**：
  ```bash
  git clone --depth 1 https://github.com/hypengw/QmlMaterial.git references/QmlMaterial
  ```
- **参考内容**（无 `QtQuick.Controls`/`QtQuick.Templates` 隐式皮肤包袱，纯声明式组合）：
  - `qml/Token.qml`：单一全局 Token / 字体 / 主题模式出口；
  - `qml/motion/ButtonMotion.qml`：`_synchronizing` 首帧防闪烁/防乱弹守卫 + `CornerSpringMotion`；
  - `src/anim/motion_spec.cpp`：解析解弹簧采样（stiffness + dampingRatio + 初速度继承，参考数学公式）；
  - `qml/button/ButtonSurface.qml`、`SplitButton.qml`、`qml/navigation/FloatingToolbar.qml`、`qml/indicator/CircleIndicatorWaveShape.qml`、`qml/visual/RippleShape.qml`、`qml/visual/Elevation.qml`。
- **不搬清单**：C++ 插件与 CMake 构建体系（Nyxuri Shell 坚守纯 QML/JS 零自编译插件）。
