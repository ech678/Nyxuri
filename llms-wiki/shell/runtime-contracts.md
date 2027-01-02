# Nyxuri Shell 运行时与微内核契约

> 本页是 Nyxuri Shell 微内核宿主、几何插槽与 Quickshell 运行时平台约束契约，以 `shell/` 源码与 `tests/shell/` 为准。

## 微内核宿主与五大几何插槽

Shell 宿主（`shell/shell.qml`）保持极致精简，只承担：装配（`SlotHost`）、动作网关（`ActionGateway`，含 `executeIntent` 跨域意图路由）、合成器驱动面（`CompositorDriver` 单例投影 + `shell/plugins/<compositor>/Driver.qml` 插件实现，按会话单选挂载 `niri` / `umbriel`）、主题代币（`ThemeTokens` / `ThemeService`）与账本投影（`StateProjection`）。

内核侧三条不变量（同一账本、单一事件通道、点分 ID）见 [plugin-model](../plugin-model.md) §6。

- **五大几何插槽**：所有 Shell 插件（一方 `shell/plugins/<domain>/`，三方 `~/.local/share/nyxuri/plugins/<id>/`）向 5 种插槽声明挂载：
  - `edge`：bar / dock
  - `overlay`：launcher / lock / settings / clipboard / regionselector（`power` 的会话面板与 `power-menu` IPC 经其 `overlay` entry 提供）
  - `drawer`：sidebars
  - `surface:desktop`：desktopcards / wallpaper（`desktopwidgets` 已外迁至 [nyxuri-plugins](https://github.com/ech678/nyxuri-plugins)）
  - `popup:notification`：notifications
  - 岛（island）并入 `shell.bar` 作为布局部件（`plugins/bar/island/`，门控 `islandInLayout`），不再是独立单元。
- **插件注册表**：插槽归属声明在插件自己的 `manifest.toml`（`kinds` + `[entryPoints]`），由 `services/PluginRegistry.qml` 运行时读取聚合（Fork & Trim 自 Omarchy，保留守护三件套；扫描改为 `shell/scripts/system/plugin-scan.sh` 的十六进制帧协议 + `PluginScanProtocol.js` 解析/根校验/接收过滤，manifest 文本无法伪造帧；删除 `shell.json` 开关逻辑）。除 `units`/`toggles`/`settingsRoutes`/`settingsAnchors`/`actions` 外，还派生 `tools`（`[[tools]]`）、`barWidgets`（`[barWidget]`/`[[barWidgets]]`，每行一个 widget）、`sidebarPanels`（`[sidebar]`/`[[sidebars]]`，每面板一行）、`compositorPlugins`（`category="compositor"` + `[compositor].session`）；`units` 行带 `dependencies`、`service`、`sourceRevision`，按依赖拓扑 `mountDepth` 再 `(order, id, kind)` 排序；第三方记录按 `(order,id)` 过 `PluginHostContract` 冲突校验（含依赖/工具/bar widget/sidebar/action/handler），冲突整插件拒收进 `failedPlugins`。三方 id 须为合法叶名（裸名或 reverse-DNS，`shell.` / `nyxuri.` 保留；`bar-widget` 插件 id 必须含 `.`；`sidebar` 单面板形态插件 id 必须含 `.`，`[[sidebars]]` 多面板形态允许裸插件 id 但每个面板 id 必须命名空间且以插件 id 为前缀），同步由 `tests/shell/plugins/test_plugin_manifests.py` 强校验。
- **数据驱动装载与槽仲裁**：`shell.qml` 不按名实例化单元组件，由 `Repeater + Loader` 依目录装配，`active` 只读 `StateProjection` 且以 `primed`（首次账本吸收落定）为闸门——禁用单元冷启动零实例化、零读文件、不闪挂。`dependencySettled` 额外等待被依赖 Shell 单元挂载就绪；`hotReloading`/`serviceRestarting` 一次性卸载/重挂触发 `Loader` 重实例化；`ServiceHealth` 按 `[service]` 契约监督 service 单元（`maxRestarts`/`backoffMs` 可配，状态进诊断 `services[]`）；`bar-widget` 与 `sidebar` 单元不进 `units`，分别由 `BarWidgetRegistry`/`SidebarHostWindow` 装载。`Loader.active = false` 即销毁实例并注销 Process/Timer/Socket/回调。槽仲裁按 `kind` 与完整 `unitId` 执行：`shell.lock` 持有期间禁卸载（延迟至解锁）；`shell.bar` 启用且 `islandInLayout` 打开期间，`popup:notification` 行让位；`category="compositor"` 仅挂载 `CompositorSession.resolve` 选中当前会话的驱动。其余 `modelData.id`/`unit.id` 特判已清除；宿主不再直接装载插件文件（`ShortcutMap.qml` 等宿主能力面在 `services/`），跨插件动态装载由 ARCH002 禁止。
- **宿主诊断与横幅**：`services/shell/ShellDiagnosticsService.qml` 组装脱敏诊断与 UI 横幅，`ShellDiagnostics.js` 的 `buildIssueSet`/`selectBannerRows` 是错误与横幅文案的单一来源；`errors[]` 覆盖 compositor、system-monitor、theme、plugin-scan、模板、config、unit、service、插件拒收及 bar widget 装载失败（`widget:<id>`）；`ControlCenterWindow`/`ShellPage`/`PluginsPage` 仅按 `bannerRows(scope)` 消费并在其后附加各自的临时操作反馈。bar widget `Loader` 失败经 `BarWidgetRegistry.reportLoadFailure`/`clearLoadFailure`/`loadFailureRows` 进入诊断，成功加载或卸载时清除。
- **单一开关真相**：Shell 永不直写账本。开关只经 `UnitControlService` 派发 `nyxuri on/off <unitId>`（一方 `shell.<domain>`，三方全名），UI 不乐观翻转——`unit-changed`（`qs ipc call unit reload`，宿主 `IpcHandler target: "unit"`）到达后由 `StateProjection` 重投影（读顶层 `plugins` 键）。账本无记录时：一方 `shell.*` 默认启用，**第三方插件默认关闭**（严格遵循 S1 安装不自动执行契约）；账本损坏 = 全启用降级 + 诊断横幅。外观轴归 `PersonalizationConfig`，与开关轴正交。
- **单元自有 IPC 与通用意图派发**：业务 IPC surface 归各自单元（lock / spotlight / power-menu / control-center / settings / island / clipboard / sidebar），宿主只保留通用面（unit / plugin / shell / theme / shortcut-map / wallpaper / super-key）；`plugin` 提供 `rescan`（重扫 → 第三方与一方 `shell/plugins/**` QML 源热重载）与 `revision`；宿主 QML 变更由开发期 `shell/scripts/dev/hot-reload.sh` 走 restart 路径。`ActionGateway.executeIntent` 优先走内存注册 handler（`registerIntentHandler`）：宿主注册 `shortcut-map`，wallpaper 插件注册 `wallpaper`，`SpotlightCatalog.actionExecutor` 直接指向 `ActionGateway.executeIntent`；未命中时通过参数数组兜底派发 `nyxuri-shell --ipc <target> <method> [args…]`，第三方 `[[actions]]` 零宿主改动即可在 Spotlight 触发。第三方 `[[actions]]`/settings 的全局 id、alias 与 target 冲突由 Host Contract 在安装/更新与运行期拒绝；`ActionGateway.executeIntent` 宿主分支只保留安全/会话等显式意图，其余走 handler 或通用 IPC。`super-key`（`down`/`up`/`state`）是 held-Super 显露的生产者入口：声明 `[compositor].capabilities = ["super-key-a11y"]` 的会话（当前 niri）由 `SuperKeyService` 监听 a11y keyboard monitor 直接写 `GlobalStates.superDown`；未声明能力的合成器（Umbriel/外部）经 `shell-action.sh super-down|super-up` → `nyxuri-shell --action` 调用此入口。宿主能力面（`ActionGateway.<role>Host`）由提供插件根自注册并在销毁时清理，清单见 [extending](extending.md)。
- **第三方侧栏面板**：`kinds=["sidebar"]` 的插件由 `SidebarHostWindow.extensionPanels` 以 `file://` 装载，注入 `roleId`/`panelWidth`/`panelScreen`；`WidgetState.refreshExtensionRoles` 把 `PluginRegistry.sidebarPanels` 注入 `SidebarPolicy.setExtensionRoles`（与一方角色共用同边互斥、关闭、状态投影与 `sidebar` IPC target），禁用/卸载时面板与状态自动回收；扩展角色无设置位置选择器与 overview mask 槽位。
- **共享层与插件独立 i18n**：`shell.qml` 顶层闭包保证 `qs.commons` / `qs.commons.cards` / `qs.commons.cards.cookieclock` / `qs.commons.i18n` / `qs.ui` / `qs.ui.m3` / `qs.ui.preferences` / `qs.ui.legacy` / `qs.services` / `qs.services.cards` 对树外 `file://` 插件稳定可见。插件可在自身目录携带 `i18n/<lang>.toml`，由 `PluginRegistry` 单次扫描并经 `I18nService` 增量合并至全局词典（`Translations.mergeTranslations`）。

## Quickshell 0.3.2 平台约束

以下约束基于 Quickshell 0.3.2 实测（升级运行时或切至 `qs-rs` 后须重新回归）：

1. **Loader 动态装载与 `qs.*` 闭包**：`qmldir` 只为启动扫描闭包（`shell.qml` 静态 import 递归）内的目录合成，Loader source URL 不在其中；缺 `qmldir` 会报 `module not installed / X is not a type` 并导致整单元 `compiled empty`（清缓存下确定性失败）。根因与 `file://` URL 装载形态定案见 [loader-form](loader-form.md)。**推广规则**：任何新建的 `qs.*` 合成池（例如 `commons/cards/`、`services/cards/` 等被动态装载组件引用的模块）只要未被顶层静态 import 覆盖，就必须先纳入注册/预热范围；宿主自愈重试两次后放弃并输出 ERROR，`unit-changed` 会重新武装。宿主能力窗口（如 `shell.qml` 装载的 `services/ShortcutMap.qml`）依赖 `qs.ui` 闭包解析 `ShortcutKeycap`/`ShortcutKeySymbols`，不得把这类共享类型挪到未被 import 的同目录兄弟文件。
2. **QML 磁盘缓存指纹隔离**：旧编译产物可能导致新旧代码混跑。`nyxuri-shell` wrapper 按 QML/JS/qmldir/`manifest.toml` 内容与 `qs` identity 建隔离缓存指纹——源码不变复用产物，变化即切换缓存目录。**不要设置 `QML_DISABLE_DISK_CACHE=1`**，否则每次 Loader 装载都会重踩约束①。
3. **`IpcHandler` 导入模块**：`IpcHandler` 挂在 `Quickshell.Io` 模块下。单元根新增 handler 必须显式 `import Quickshell.Io`（仅 `import Quickshell` 会导致 `IpcHandler is not a type` 且目标静默消失）。
4. **窗口与输入处理器属性差异**：`FloatingWindow` 无 `minimumWidth`/`minimumHeight`（正名为 `minimumSize`，误赋值导致单元 `compiled empty`）；`TapHandler` 无 `hovered`（hover 态一律用 `HoverHandler`）。`qmllint` 对含 `qs.*` VFS 导入的文件不做此类成员校验，Quickshell API 面改动必须实机验证。

## `qs-rs` 运行时切换与兼容层

- **统一解析顺序**（`nyxuri/host/shell_paths.py:resolve_qs_bin`、`shell/nyxuri-shell`、`shell/plugins/lock/lock-snapshot.sh`、`shell/scripts/dev/{probe-bar,probe-thirdparty,hot-reload}.sh`）：`QS_BIN` 环境变量 → `/opt/qs-rs/bin/qs`（`qs-rs-bin` AUR 包）→ `PATH` 中的 `qs-rs` → `PATH` 中的 `qs`。`nyxuri-shell` 启动时导出 `QS_BIN`，使 `lock-snapshot.sh` 与 `SystemIdentityService.qml` 继承同一运行时（未设 `QS_BIN` 时 `SystemIdentityService` 按 `/opt/qs-rs/bin/qs` → `qs-rs` → `quickshell` 顺序探测）。
- **默认运行时与分轨依赖**：`NYXURI_SHELL_REQUIRED_PACKAGES` 与 `packaging/PKGBUILD` 默认依赖已切至 `qs-rs-bin`（AUR，自包含 Qt 6.12.1 + `Qt5Compat`）+ `ttf-material-symbols-variable`（Wave 4 已清零 `Qt5Compat` 导入，移除 `qt6-5compat`；`quickshell` 保留为 `optdepends` 与运行时回退）。`missing_nyxuri_shell_packages` 采用主动迁移提示（仅装上游 `quickshell` 时仍提示安装 `qs-rs-bin`，显式设 `QS_BIN` 或安装 `qs-rs-bin`/`qs-rs` 时豁免）；`ops.install_shell_packages` 按 `NYXURI_SHELL_AUR_PACKAGES` 将 repo 包与 AUR 包分轨安装（必要时引导 AUR helper）。
- **双运行时 QML 兼容层**：
  - `shell/commons/WindowCompat.qml`（封装纯 JS `lib/WindowCompat.js`，经 `qs.commons` 暴露）：`syncTransientParent(win, parentModal)` 上游写 `parentWindow`、`qs-rs` 写 `_backingWindow.transientParent`；`startSystemMove(win)` 上游调 `win.startSystemMove()`、`qs-rs` 调 `_backingWindow.startSystemMove()`。禁止声明式 `parentWindow:` 绑定与裸 `root.startSystemMove(`（`tests/shell/runtime/test_qs_rs_compat.py` 棘轮守门）。
  - `IdleInhibitorService.qml`：首次抑制时惰性探测 `Quickshell.Wayland.IdleInhibitor`，缺失时不挂载空 `IdleInhibitorSurface`，改为在 `isInhibited && !CompositorDriver.fullscreenActive` 期间托管参数数组 `Process`（`systemd-inhibit --what=idle --who=nyxuri-shell ... sleep infinity`）。
  - `CompositorBlurRegion.qml`：单次探测并缓存 `TransformWatcher` 可用性（`qs-rs` 的 `PendingRegion::watch()` 已沿父链监听几何/缩放/旋转/父节点变化）。
- **离线全仓编译门禁**：`qs-rs -p shell check` 自动使用 `QT_QPA_PLATFORM=offscreen`（不创建 Wayland 窗口），可用于发版或升级运行时前校验全仓 `.qml`。

## 降级语义与 `qmldir` 规则

- **降级语义**：能力全开、副作用明示。`off shell.lock` 后 idle 锁请求报失败横幅、无锁挂起直接执行；`off shell.wallpaper` 卸载壁纸视觉、合成器背景透出；基础域服务（通知接收、壁纸状态、主题管线输入）不随视觉单元卸载。第三方 `bar-widget` 插件禁用后条目保留在配置但不渲染（`BarWidgetRegistry.isAvailable`），卸载后 orphan 保留、重装恢复；无 compositor 规则命中时不挂任何驱动，bar/dock 等 UI 正常、compositor 设置/搜索隐藏、依赖合成器的模板不可用。
- **`qmldir` 单例特例**：纯 QML 目录不手写类型清单 `qmldir`；`shell/plugins/**` 内含 `pragma Singleton` 的目录必须登记 `singleton <名> 1.0 <文件>.qml`（详见 [loader-form](loader-form.md)，由 `test_plugin_manifests.py` 强制）。`services/`、`commons/`、`ui/` 的单例依赖 `shell.qml` 顶层 import 合成与 `qmldir` 自动登记，不手写类型清单；native/CMake 链已退役。
- **插件设置页**：域插件在 `manifest.toml` 声明 `[[settings]]` 路由并携带页面文件，聚合窗按 `sourceUrl` 以 `file://` URL 跨插件装载；仅声明五型封闭 `controls` 词表而无页面文件时，由宿主通用渲染，值经 `PluginSettings` 落 `ConfigService` 的 `[plugins."<pluginId>"]` TOML 节。默认值由 `PluginSettingsDefaults.js` 从 `PluginRegistry.settingsRoutes` 解析（manifest `default` → 类型派生默认），宿主页与插件读同一来源（见 [manifest-schema](../manifest-schema.md) 与 [config-architecture](config-architecture.md)）。
