# Shell 扩展点与接入指南

> 本页是 Shell 扩展能力的唯一接入清单，以当前源码与契约测试为准。
> 暂缓的扩展边界与已定取舍见 [delayed-decisions](../delayed-decisions.md)；
> manifest 字段权威见 [manifest-schema](../manifest-schema.md)。

## 1. 扩展模型

```
manifest.toml ──PluginRegistry──> units / toggles / settingsRoutes / anchors /
                                   actions / barWidgets / compositorPlugins
                                   │
                     HostContract（第三方冲突运行期拒收）
                                   │
                           StateProjection（账本投影）
                                   │
                        shell.qml（Repeater + Loader）
                                   │
                        plugins/<domain>/entry*.qml

跨域动作：plugins → ActionGateway.executeIntent / [[actions]] → IPC target
跨域能力：ActionGateway.<role>Host（第一方宿主根自注册并销毁时清理；第三方用 registerIntentHandler / [[actions]] / IpcHandler 扩展）
共享层：commons/（纯算法/Token/卡片）· ui/（纯控件）· services/（能力面/域服务）
bar widget：BarWidgetRegistry（内建 catalog + 插件贡献，file:// 外部装载）
compositor：CompositorSession.resolve（manifest 规则）→ CompositorDriver（label 用 CompositorSession.label）
sidebar：SidebarPolicy（角色/视图/组件键/关闭行为/弹窗抑制元数据）→ WidgetState role 状态
         → SidebarHostWindow 表驱动 Loader
settings 值：PluginSettings → manifest controls 默认值（单一默认来源）
```

扩展的硬边界（ARCH001 / ARCH002 / 测试门禁）：

- 插件之间**不得**静态 import，也不得用 `Loader`/`Qt.resolvedUrl` 动态装载另一插件的 QML/JS；
  共享能力上收 `services/`（如 `ShortcutMap.qml`、`WallpaperImageViewport.qml`、`ZenPaletteRenderer.qml`），
  纯展示复用到 `commons/` 或 `ui/`。
- 宿主与插件都不得按插件内部文件路径装载组件；宿主只认 `PluginRegistry` 数据与 `ActionGateway` 能力面。
- `commons/` 与 `ui/` 零副作用：不读配置、不启动进程、不读环境、不写文件；`Quickshell`/`M3Shapes`
  属显式允许的纯类型/渲染例外（见 [architecture-matrix](architecture-matrix.md)）。
  `SidebarPolicy.js`、`CompositorSession.js` 是纯数据/纯算法模块；`LauncherState` 是 launcher 插件内单例。
- 单例文件必须同目录 `qmldir` 登记；`import qs.plugins.<自有>` 自引用同样禁止。
- [[actions]] 的 handler 范围分两层：一方 `[[actions]]` 必须能落到 `IpcHandler` 方法、`ActionGateway`
  显式分支或 `registerIntentHandler`（静态门禁见 §8）；第三方 `[[actions]]` 必须由**该插件自身**的
  `IpcHandler`（target + method 匹配）或 `registerIntentHandler` 静态可达，且 target 不得撞保留 target、
  一方 target 或既有第三方声明；不满足者在安装/更新与运行期都会被拒收（详见 §4）。
- 第三方插件的 settings route id/alias、action id/target、`IpcHandler`/`registerIntentHandler`
  target 与插件 id/domain 由 Host Contract 在安装/更新期与运行期双向校验；一方历史重复 alias
  保持原样，不阻塞安装。
- Shell 运行期读取 manifest `dependencies`：Host Contract 在安装/更新期校验依赖已安装、无自依赖与环；
  `PluginRegistry.units` 按依赖拓扑稳定排序（`mountDepth`），`shell.qml` 在依赖的 Shell 单元挂载就绪前
  不激活依赖方（禁用/缺失的依赖使其保持冷态）；config 根/仅配置插件作为已安装事实，不阻塞挂载。
  引擎的 `dependencies` 解析/启用闭包仍受支持（见 §5 与 delayed-decisions）。
- 第三方插件是**受信任的本地代码**：不做运行时沙箱、不做签名校验；工具类动作还会按文件名扫描执行
  插件目录内可执行文件，见 §7。

## 2. 新增 Shell UI 插件（最小路径）

### 2.1 第三方插件（不需要改宿主）

1. 在 `~/.local/share/nyxuri/plugins/<id>/` 放 `manifest.toml`：
   - `schemaVersion = 1`；`id = "<id>"`（目录名即 id；`shell.` 与 `nyxuri.` 为保留前缀）；
   - `kinds = ["edge" | "overlay" | "drawer" | "surface:desktop" | "popup:notification" | "service" | "bar-widget" | "sidebar"]`
     （或 `["config"]` 走引擎部署，见 manifest-schema；`bar-widget` 需 `[barWidget]` 或 `[[barWidgets]]`，
     `sidebar` 需 `[sidebar]` 或 `[[sidebars]]`，`service` 可声明 `[service]` 健康契约）；
   - `label`、唯一 `order`；`[entryPoints]` 恰好覆盖全部非 `config` kinds，指向真实 QML 根。
2. 入口根放置 `PanelWindow`/`Item`，按需 `IpcHandler`；跨域动作通过 manifest `[[actions]]`、`IpcHandler` 或 `ActionGateway.registerIntentHandler` 注册。`ActionGateway.<role>Host` 是第一方宿主能力面（owner 固定为 `shell.<domain>`），第三方插件不得注册；当前可用能力可由 `ActionGateway.hostRoles()` 查询。
3. 若插件内有 `pragma Singleton`：在目录 `qmldir` 写 `singleton <Name> 1.0 <File>.qml`。
4. 文案走 `I18n.tr` / `qsTr`；插件自有词典放 `i18n/<lang>.toml`，由 `PluginRegistry` 自动合并。
   受支持语言清单唯一维护在 `shell/commons/i18n/Languages.js`（源语言 `en_US`，当前非源语言 `zh_CN`），
   `en_US.toml` 与其他未支持 locale 文件会被忽略并 WARN。
5. 运行 `python3 -m unittest tests.shell.plugins.test_plugin_manifests tests.shell.plugins.test_plugin_decoupling tests.shell.plugins.test_extensibility_contracts -q`。

纯新第三方 UI 插件的挂载、开关、设置路由与搜索动作**不需要修改宿主**：放进
`~/.local/share/nyxuri/plugins/<id>/` 后由 `PluginRegistry` 发现，默认关闭、安装不执行包内代码、
拒绝 hooks；`nyxuri add/remove/update` 负责生命周期。第三方可贡献 **bar widget**（`kinds=["bar-widget"]`
+ `[barWidget]` / `[[barWidgets]]`，见 §5）、**侧栏面板**（`kinds=["sidebar"]` + `[sidebar]`/`[[sidebars]]`，见 §5）、
**compositor 会话规则**（`category="compositor"` + `[compositor]`）、**headless service**（`kinds=["service"]`
+ 可选 `[service]` 健康契约，见 §5）与 **工具动作**（`[[tools]]`，见 §7）；`kinds=["drawer"]` 仍可作
独立窗口。

### 2.2 一方 `shell.<domain>` 插件（仍需宿主落点）

新增一方插件与第三方不同，除 `shell/plugins/<domain>/` 目录外，至少还要检查这些落点：

- Host Contract 常量与测试：保留域名/target、`RESERVED_*`、一方域清单（Python 与 JS 两侧）；
- 设置导航：顶层分组顺序由 `tests/shell/plugins/test_search_catalog.py` 的 `NAV_ORDER` 约束，
  `group` 在导航序中连续；
- 可搜索动作：与 `shell/scripts/system/niri-actions.json` 的 binds 真值逐项对齐，并补所有受支持非源语言
  （清单见 `shell/commons/i18n/Languages.js`，当前 `zh_CN`）词条；
- 若新增宿主级规则/能力面，需同步 `shell.qml` / `services/ActionGateway.qml` / 契约测试 / 文档；
- 若新增 sidebar 角色，还需按 §5 的组件落点登记，不能只改表。
- 第三方裸 id 不得与一方域重名（如 `bar`、`lock`、`settings`、`sidebars`）；`shell.` 与 `nyxuri.`
  为保留前缀，安装与运行时都会拒绝。

### 2.3 重载与依赖边界

- **热发现范围**：`~/.local/share/nyxuri/plugins/` 由 inotify 监听，第三方插件目录/manifest 的增删改
  会触发重扫；已启用插件的开关由账本决定，经 `nyxuri on/off <id>` + `unit reload` 投影，无需重启。
  一方 `shell/plugins/**` 只在启动时扫描，改动需重启 Shell。
- **热重载（QML/JS 源）**：扫描为每个插件记录 `sourceRevision`——第三方取 manifest + 全部 `.qml`/`.js`
  内容哈希（FNV-1a），一方 `shell/plugins/**` 取 manifest + `.qml`/`.js`/`qmldir` 元数据哈希（`sha256`，
  扫描脚本 `revision` 帧）；`plugin rescan`（`qs ipc call plugin rescan`；第三方 inotify 写源自动重扫）后，
  变更插件的 `units` 行变化触发对应 `Loader` 重实例化，已启用插件（第三方**与一方 `shell/plugins/**`**）
  **无需重启 Shell**即可载入新 QML；未变更插件保持原对象（`PluginRegistry._unitsSignature` 防止无关重扫抖动）。
  宿主 QML（`shell.qml`、`services/`、`commons/`、`ui/` 等）不做进程内重载；开发期用
  `shell/scripts/dev/hot-reload.sh`（轮询 mtime）：插件目录变更自动 `plugin rescan`，其余 shell QML 变更
  调 `NYXURI_DEV_RESTART_CMD` 或 `nyxuri shell restart` 重启。启动期缓存指纹仍负责避免陈旧编译单元。
  手动触发的 `plugin rescan` 同时用于无 inotify 环境。
- **`dependencies`**：安装/更新期 Host Contract 校验目标已安装、无自依赖与成环；Shell 侧 `units` 按依赖
  拓扑（`mountDepth` 再按 `(order, id, kind)`）排序，`slotActive` 之外再由 `dependencySettled` 等待依赖
  单元挂载就绪；依赖被禁用或缺失时依赖方保持冷态，不读取未初始化服务。config 根/仅配置插件不阻塞。
- **`kinds=["service"]` + `[service]`**：service 单元可声明 `readyProperty` / `errorProperty` /
  `healthTimeoutMs` / `restart` / `maxRestarts`（1..10，缺省 3）/ `backoffMs`（0..60000，缺省 0）；
  `shell.qml` 为每个 service 单元挂 `ServiceHealth` 监督器，超时或报错按 `on-error` 卸载/重挂（最多
  `maxRestarts` 次，重挂前等待 `backoffMs`，`hotReloading` 等效重挂），耗尽后 `tripped` 并进诊断，重新
  就绪清除；`restart="none"` 直接放弃。监督器状态经 `ShellStartupService.serviceReports` 进入诊断
  `services[]`（`id`/`state`/`restarts`/`maxRestarts`/`lastVerdict`）。监督在 Shell 进程内，非 OS 级进程
  守护。未声明 `[service]` 的旧 service 单元保持“挂载即就绪、不重启”行为。

## 3. 新增设置页 / 搜索锚点 / Schema 控件

三种 manifest 形态恰好取一：`source`（自定义页）、`controls`（schema 通用页）、`route`（搜索锚点）。

自定义页 `source` 的隐式契约（宿主按属性存在性注入/调用）：

| 属性/方法 | 作用 |
|---|---|
| `property var searchLeaf` | 搜索定位的滚动目标；缺省回到页面本身 |
| `property bool rendersPageTitle` | `true` 时页面自绘标题，宿主隐藏通用标题 |
| `property var parentModal` / `presentationActive` | 宿主注入的父窗口与展示状态 |
| `function handleBack()` | 拦截返回键；返回 `true` 表示已处理 |
| `function openSearchPath(path, serial)` | 处理嵌套路由的搜索直达 |

路由规则：`id` 派生路径，嵌套只一层且父路由必须同 manifest；`description`/`group` 必填，`group`
在导航序中连续；顶层可见顺序由 `tests/shell/plugins/test_search_catalog.py` 的 `NAV_ORDER` 约束。
页内锚点用 `SettingsSearchAnchor { anchorId }` 注册，manifest 的 `route` 条目与之一一对应。
注册要求 `anchorId` 已在 `PluginRegistry.settingsAnchors` 中声明，且注册项 `owner` 必须等于声明条目的
`pluginId`（缺失或不匹配一律拒绝并 WARN）；同名只保留首个注册并 WARN。宿主把页面所属 `pluginId`
经 `SettingsPageHost.owner` 传给 `pageLayer.searchAnchorOwner`；`SettingsSearchAnchor` 注册前优先使用
显式 `owner`，否则沿父链读取页面上下文并写入注册项，因此第三方页面无法抢先注册一方 anchor。
嵌套 `SettingsPageHost` 继承外层页面 owner；锚点必须位于 `SettingsPageHost` 承载的页面树内，独立
弹窗/overlay 需显式传 `owner`，否则按缺失 owner 拒绝。仅 `registerAnchor: false` 的页级锚点不参与注册。

schema `controls` 路由只写声明；值存于插件作用域嵌套表 `[plugins."<pluginId>"]`，逻辑全键为
`fullKey = <pluginId>/<key>`（`/` 作无歧义分隔；合法 plugin id 与叶键均不含 `/`；旧
`<pluginId>.<key>` 形式已废弃，用 `PluginSettings.fullKey(pluginId, key)` 生成）。
`setValue(pluginId, key, value)` 只接受该插件自身 `controls` 路由声明过的叶键，未声明或非法键会
拒写并 WARN（非 schema 键不能走 `setValue`）；`resetPlugin(pluginId)` 只清理该插件的表，`a` 与
`a.b` 互不误伤。**读取契约**：插件使用
`PluginSettings.value("<fullPluginId>", "<key>", fallback?)`，并监听
`PluginSettings.valueChanged(fullKey)`（参数为上述 `fullKey`）；`key` 为叶名，`value()` 仍可带
fallback 读取非 schema 的存储键。读取顺序为：

```
存储值（false/0/"" 保留） → manifest controls[].default → 控件类型派生默认 → 调用者 fallback
```

派生默认：`switch → false`、`select → options[0].value`、`slider/spin → min`、`text → ""`。
宿主 `SchemaSettingsPage` 与插件共用 `PluginSettings.value()`，**manifest `default` 是唯一默认来源**，
插件不需要再写一份 fallback（非 schema 键才传 fallback）。默认值查找由 `PluginSettingsDefaults.js`
实现，读取 `PluginRegistry.settingsRoutes` 并随 registry 重扫更新。

插件 i18n 走 `i18n/<lang>.toml`，由 `PluginRegistry` 扫描后并入 `pluginI18n`（只接收通过 Host Contract
与注册表校验的插件）；受支持语言清单唯一维护在 `shell/commons/i18n/Languages.js`（源语言 `en_US`，
当前非源语言为 `zh_CN`），扫描只收集清单内除源语言外的 locale，`en_US.toml` 与其他 locale 文件忽略并
WARN。`I18nService`、`PluginScanProtocol`、配置语言归一化与 manifest 文案校验测试共同消费该清单；
新增语言策略代码只改这一处，再补对应 `commons/i18n/<lang>.toml` 词典。

## 4. 新增 action / IPC 与 Host Contract

1. 自有 IPC target：`IpcHandler { target: "<target>"; function <method>(...): string { ... } }`，
   文件必须 `import Quickshell.Io`。
2. manifest 声明 `[[actions]]`：`id = "nyxuri:<target>:<method>[:<arg>]"`、`target`、`method`、可选
   `args`/`confirmation`/`availability`/`[actions.search]`。`id` 全局唯一，搜索文案必须在受支持非源语言的
   `commons/i18n/<lang>.toml`（按 `[actions.search].context` 或全局；当前 `zh_CN`）有对应词条。
   - 一方 action：必须能落到宿主/插件的 `IpcHandler` 方法、`ActionGateway.executeIntent` 显式分支或
     `registerIntentHandler`；由 `tests/shell/plugins/test_extensibility_contracts.py` 静态校验。
   - 第三方 action：安装期 Python 与运行期 Shell 扫描插件自身源码，要求 `target` 能在**该插件**的
     `IpcHandler` 中找到对应 `method`，或 `target` 由该插件 `registerIntentHandler` 注册；否则拒收。
   - `confirmation = "power-menu"` 只能搭配 `target = "power-menu"`；`availability` 词表只保留实际可执行
     取值（恒不可用的 `dock-previews` 已删除）。
3. 宿主级快速路径（不启子进程）：在 `ActionGateway.registerIntentHandler(target, handler)` 注册，
   例如 `shortcut-map`（宿主）与 `wallpaper`（wallpaper 插件）已采用该方式；
   `ActionGateway.executeIntent` 的显式分支只保留安全/会话等宿主意图（lock、power-menu、sidebar 等）。
4. 未被显式分支/handler 命中的 target 仍可走通用 `nyxuri-shell --ipc <target> <method>` 兜底；该兜底是
   IPC 通道，不会让声明为 action 但没有静态可证 handler 的第三方插件蒙混过关。
5. 一方搜索动作还需与 `shell/scripts/system/niri-actions.json` 的 binds 真值逐项对齐；第三方动作
   不进入该键位目录，用户需自行绑定。

**Host Contract（第三方安装/更新 + 运行期）**：实现为 Python `nyxuri/deploy/host_contract.py` 与
Shell `services/PluginHostContract.js` 两份同策纯函数（`tests/shell/plugins/test_host_contract.py`
做 parity）。第三方候选必须满足：

- 插件 id/domain 不撞保留前缀（`shell.`/`nyxuri.`）、一方域、既有插件 id/domain，也不得等于保留
  action target；运行期 baseline 还包含 config 根（兄弟 `plugins/`，由 `PluginRegistry.configRootDir`
  读取）的 id/domain/claims 作为只读声明来源，不挂载也不 watch；手动投放与 config 根同 id 或同 target
  的插件同样会被运行期拒收。
- 所有 settings route/anchor `id` 与 action `id` 不与一方/既有第三方的 settings id、action id、alias、
  target 冲突；同插件内重复目标/方法拒收。
- 第三方 alias 不得撞既有 id/alias 或候选自身 id/重复（一方历史重复 alias 不回溯校验）。
- 第三方 action id 形状为 `nyxuri:<target>:<method>[:<arg>]`；`target` 不得落入保留词表
  （`unit`/`shell`/`theme`/`super-key`/`shortcut-map`/`wallpaper` 等宿主面 + `bar`/`lock`/`settings`/
  `spotlight`/`sidebar`/`power-menu`/`clipboard`/`island`/`launcher` 等一方 target/域），也不得与既有
  action target / 插件 id / domain / 已声明 `IpcHandler`/`registerIntentHandler` target 冲突。
- 第三方 `[[tools]]` 的 `action` 不得与 config 根/一方/既有第三方声明的工具动作冲突（`launcher`/
  `wallpaper-picker` 归 config 根 `noctalia`）；同插件内重复 tool id/action 由 manifest 校验直接拒绝。
- 第三方 `IpcHandler`/`registerIntentHandler` target 同样受保护：不得撞保留 target、一方 target、
  既有第三方声明 target；`IpcHandler` 的 target/method 与 `registerIntentHandler` target 不得重复，
  同一 target 不得同时两种声明；所有第三方 action 必须能匹配本插件静态扫描到的 handler。
- 安装期：`nyxuri add` 校验失败会删除落位目录、不写 `sources`；`update` / `update_apply` 冲突走既有
  git/subpath 回滚并输出 `validation failed — rolled back to <short>: host contract conflict: ...`；
  `update_all` 单插件失败不阻断其它。
- 运行期：`PluginRegistry` 按 `(order, id)` 顺序对第三方记录复用同一策略，冲突插件整插件拒收（进
  `failedPlugins`，不挂载、不贡献 route/action/widget、不影响一方）；一方永远优先。未在 manifest 声明的
  自定义 `IpcHandler` 仍会被扫描并参与 target 冲突校验，建议 target 使用插件 id。

可用 `shell/scripts/dev/probe-thirdparty.sh` 在隔离 HOME + headless Sway 下验证真实第三方插件：

- 无参 = **固定夹具回归探针**：默认关闭→启用挂载（overlay / `bar-widget` / compositor 驱动）→ schema
  默认值与通用设置页 → IPC → i18n 合并与冲突词典忽略 → action 经 `SpotlightCatalog`/`ActionGateway`
  执行 → bar widget options 注册 → 自定义页与 manifest anchor 注册/owner 拒收/搜索揭示 → Host Contract
  冲突拒收 → 禁用卸载闭环；
- `--plugin-dir <dir>`（可重复或位置参数）= **外部插件冒烟入口**：把给定插件目录复制进隔离 HOME，
  校验 registry 接受、默认关闭、账本启用后无 registry/host 错误、声明非锚点 `[[settings]]` 路由时打开
  设置页并校验 `control-center state` route、禁用回收、QML 日志无
  `TypeError`/`ReferenceError`/`compiled empty`/`is not a type`。它只做通用冒烟，不替代针对
  i18n、action 执行、anchor owner、bar options 等夹具级断言（由无参夹具模式覆盖），也不是任意插件的完整验证器；
  声明了 `[[actions]]` 的外部插件也须自带本插件 `IpcHandler`/`registerIntentHandler` 且 target
  不撞保留/一方/既有插件 target，否则会按新运行期校验被拒收并体现在探针失败中；
- 两种模式都隔离 HOME/XDG/runtime、只清理自启 PID（无全局 `pkill`）、缺 `sway`/`qs`/`dbus-daemon`
  退出 2；QML 错误现为失败项而非警告。`tests/shell/runtime/test_thirdparty_plugin_runtime.py` 在有这些
  工具时自动执行（否则 skip），日常单测不会强制起 Sway。

## 5. 新增 compositor / bar widget / sidebar / 主题模板

| 扩展 | 当前成本与路径 | 是否允许第三方 |
|---|---|---|
| **主题模板** | 数据-only：`commons/assets/templates/config.toml` 加 `[catalog.*]` 与 `[templates.*]`，可选 `compositor` 门控；共享池与用户模板走 `plugins/theme` 与 `TemplateGridSection`。内置模板计数断言在 `tests/shell/runtime/test_matugen_registry.sh` | 数据可放共享池/用户模板；内置清单由仓库维护 |
| **compositor** | `kinds=["service"]` + `category="compositor"` + `[compositor].session` 规则；引擎 `discover_compositors()` 仍按 config 根 `plugins/` 发现；Shell `CompositorDriver` 用 `CompositorSession.resolve` 从 `PluginRegistry.compositorPlugins` 选会话驱动。真实 registry 行字段为 `unitId`、`id`（= domain）、`domain`、`pluginId`（= 插件 id）、`label`、`order`、`rules`、`capabilities`；`CompositorSession._entryId` 优先 `pluginId`，驱动未挂载时 `compositorLabel` 由 `CompositorSession.label`（pluginId 优先、domain 回退）解析 manifest `label`，不再比对错误字段。规则键：`desktop`（冒号 token 匹配 `XDG_CURRENT_DESKTOP \|\| XDG_SESSION_DESKTOP`）、`env`（全部非空）、`priority`（整数，缺省 0）；匹配排序：priority desc → 带 desktop 规则优先 → 插件 order/id → rule index；嵌套时桌面名优先于残留 socket。niri/umbriel 规则见两插件 manifest。config 根 compositor manifest 的 `[compositor]` 还声明引擎事实：`outputs_cmd`（doctor 显示器探测 argv；缺失时 bug report 显示 `outputs probe not defined`）、`main`（首选/fallback 主合成器，全仓至多一个 `true`，多个 `true` 在发现期拒绝；niri 为 `true`）、`start_cmd`（摘要会话启动命令，缺省回退为合成器 id；niri 为 `"niri-session"`）、`capabilities`（驱动能力词表，当前仅 `super-key-a11y`；niri 声明，umbriel/mango 不声明）；niri/umbriel 已声明 outputs，mango 缺省。SuperKey a11y 能力已声明化：`SuperKeyService` 经 `CompositorDriver.hasCapability("super-key-a11y")` 门控（`CompositorSession.capabilities`/`hasCapability` 读取选中行），a11y keyboard-monitor 监听实现归声明该能力的 niri 驱动，不再按方言名判断；未声明能力的合成器（umbriel/mango/第三方）走 `super-key` IPC（Umbriel 物理 `Super_L`/`Super_R` 绑定）。Niri KDL binds 目录属 niri 插件内部实现（`plugins/niri/binds.kdl`，非宿主耦合）；主题模板 compositor 门控是通用字符串匹配（任何 compositor 可用），均不再列为宿主方言边界 | 是（声明规则与能力即可被选中与查询；外围方言能力需自行实现） |
| **bar widget** | `kinds=["bar-widget"]` + `[barWidget]`（单 widget，`entryPoints["bar-widget"]`）或 `[[barWidgets]]`（每项自带 `id`/`entry`/`icon`/`options`/`orientations`/`verticalMode`/`defaults`/`singleton`/`materialPill`/`palette`；`entryPoints` 不再声明 `bar-widget`）。插件 id 必须含 `.`；多 widget id 为 `<插件 id>` 或 `<插件 id>.<后缀>`。`BarWidgetRegistry` 合并内建 `BarWidgetCatalog` 与 `PluginRegistry.barWidgets`（每行一个 widget）：`sourceUrl`、`optionsUrl`、`isAvailable`（账本启用才渲染）、`option/defaultValue`、`materialPill`/`palette`；`BarContent`/`BarCapsule` 按 registry 装载并过滤不可用；`BarWidgetPage` 支持插件 options 页；`BarLayoutEngine.filterLayout` 在 registry 可用性变化时重算；`singleton=true` 的插件 widget 并入 `BarWidgetDefaults.SINGLETON_IDS` 全 bar 唯一约束；宿主点击动作由 `services/BarClickActions.qml` 单例承载（`import qs.services` 可访问）：完整闭词表（`default`/`none`/`dashboard`/`quicksettings`/`launcher`/`settings`/`overview`/`power-menu`/`lock`/`command`）、`label`、`axisForButton`、`option`、`dispatch`、`dispatchMouse`，`command` 只接受 argv 数组经 `ActionGateway.execute`（绝不 shell 字符串）；`BarClickActions.option` 对插件 widget 走 `BarWidgetRegistry.option`（`entry.overrides` → manifest `defaults`），内建走 `BarWidgetDefaults.option`，`dispatchMouse` 双类型兼容；一方兼容名 `BarWidgetActions` 仅委托，保留 `ids`/`label`/`axisForButton`/`dispatch`/`dispatchMouse` API；`materialPill`（缺省 `true`，显式覆盖）与 `palette`（闭词表 `default`/`primary`/`secondary`/`tertiary`，经 `M3Palette.containerFor` 映射容器色、`containerInk` 映射墨色）在 `BarContent`/`BarLayoutEngine`/`BarCapsule` 生效（内建仍按既有黑名单与按 id 分桶）；`consumesRightClick: true` 保留右键编辑；禁用隐藏并保留配置，卸载后按命名空间 orphan 保留，重装恢复；内建 4 个注册点与既有 D4a/D4b/D4g 契约保持不变 | 是（多 widget / singleton、宿主点击动作服务、`materialPill`/`palette` 声明均已支持） |
| **sidebar 角色/视图** | 唯一数据表 `commons/SidebarPolicy.js`（roles/views/aliases/defaults/side/component/closeCancelsDrag/view 元数据/restoredPositions/openRequest/openOnScreen）；`WidgetState` 按 role 的通用状态 API + 只读兼容属性；`SidebarHostWindow` 以 `roleComponents` 表 + `Repeater`/`Loader` 实例化各角色，关闭、同边互斥、`finishClosing`、点击外关、blur 与 overview mask 全部按 role 遍历；`ActionGateway`/Dashboard/QuickSettings 页面/`SchemaDefs.sidebar`/`PersonalizationOptions`/`PersonalizationConfig` 由表驱动。新增一方角色 = 表加一项 + `SidebarHostWindow` 登记一个 Component + 实现 `roleId`/`panelPresented`/`presentationAllowed`/`containsPoint`/`finishClosing`/`blurBackgroundItems` 接口的侧栏组件；新增一方视图 = 表加一项 + 视图组件与子视图映射（QuickSettings 用 `subViewComponents` 表，无 switch）；一方背景项占 overview mask 槽位 0..5（2 角色 × 3 卡片），扩展面板占 6..11；`GeneralSidebarPage` 的左右位置选择器仍逐角色落点 | **是（第三方 `kinds=["sidebar"]` + `[sidebar]` 单面板或 `[[sidebars]]` 多面板）**：`PluginRegistry.sidebarPanels` 每面板一行 → `SidebarPolicy.setExtensionRoles`（与一方角色共用同边互斥/关闭/状态投影）；`SidebarHostWindow` 以 `file://` 装载每个面板并注入 `roleId`/`panelWidth`/`panelScreen`；`WidgetState.refreshExtensionRoles` 随 registry 增删状态；禁用/卸载自动回收。第三方面板固定 side、无设置位置选择器；可通过可选 `blurBackgroundItems` 映射到 overview mask 扩展槽位 6..11；`kinds=["drawer"]` 仍可作独立窗口 |
| **headless service** | `kinds=["service"]` 用于 `niri`/`umbriel` 驱动与 `power` 的 `IdleHost`；可选 `[service]` 声明 `readyProperty`/`errorProperty`/`healthTimeoutMs`/`restart`/`maxRestarts`（1..10，缺省 3）/`backoffMs`（0..60000，缺省 0），`shell.qml` 的 `ServiceHealth` 监督器按契约等待就绪、按 `on-error` 重启（至多 `maxRestarts` 次，重挂前等待 `backoffMs`），耗尽置 `tripped`；监督状态进诊断 `services[]`；未声明时保持“挂载即就绪、不重启”。service 单元可参与 `dependencies`（被依赖时等待就绪）。监督在 Shell 进程内，非 OS 级进程守护 | 是（声明 `kinds=["service"]` + 可选 `[service]`；入口根暴露就绪/错误属性即受监督） |

### bar widget 属性注入契约（第三方组件根）

必选声明（宿主对存在的属性注入活体绑定）：`property var widgetEntry`、`property var widgetBar`、
`property bool vertical`。可选：`hasContent`、`circularWhenCompact`、`consumesRightClick`、
`naturalPrimarySize`、`minimumPrimarySize`、`allottedPrimarySize`、`contentColor`/`iconColor` 系列。
组件只能用 `qs.services` / `qs.ui` / `qs.commons*`，不得 import `qs.plugins.bar.*`。
默认值与实例覆盖读取：`BarWidgetRegistry.option(widgetEntry.widgetId, widgetEntry, key)`，或经
`BarClickActions.option(widgetEntry.widgetId, widgetEntry, key)`（内建/插件自动分流）。点击接入：
在根/鼠标区调用 `BarClickActions.dispatchMouse(widgetEntry.widgetId, widgetEntry, mouse.button)`（先 `import qs.services`），
并可在 manifest 的 `[barWidget]`/`[[barWidgets]]` 声明 `defaults = { clickAction = "command", clickCommand = ["..."] }`
（同键可被条目 `overrides` 覆盖）；`default` 返回 false 交回 widget 自处理。材质与色调由 manifest
`materialPill` / `palette` 声明，宿主胶囊自动应用；`capsuleGroup` 内成员沿用组自身颜色桶（见 known-issues）。

### sidebar 单一表 API（`SidebarPolicy.js`）

`ROLES` 表角色字段：`id`、`aliases`、`component`、`closeCancelsDrag`、`targetViews`、`views`、
`defaultView`、`positionKey`、`sideKey`、`defaultSide`。视图字段：`id`、`aliases`、`label`、`icon`、
`subview?`、`inhibitsPopup?`、`primaryOnly?`、`configLabel`、`configAliases?`。
导出：`roles()`、`role(id)`、`normalizeTarget`、`normalizeView`、`views`、`configViews`、`defaultView`、
`subviewIds`、`restoredPositions`、`resolveOpenState`、`openRequest`、`openOnScreen`、`edgeOpen`、
`targetOpen`、`viewInhibitsPopup(role, view)`、`viewPrimaryOnly(role, view)`、`popupInhibited(states, views)`。

`WidgetState` 提供：`isSidebarOpen(role)`、`sidebarView(role)`、`setSidebarOpen(role, open)`、
`setSidebarView(role, view)`、`sidebarScreenNameFor(role)`、`setSidebarScreenName(role, screenName)`、
`sidebarOpenOnScreen(role, screenName)`、`sidebarOpenStatesOnScreen(screenName)`、
`sidebarPopupInhibited`（由 `SidebarPolicy.popupInhibited` 从当前 role 状态推导，NotificationService
据此抑制弹窗，不再知道 dashboard/info）；旧只读属性（`dashboardSidebarOpen/View`、
`quickSettingsOpen/View/quickSettingsScreenName`）仅保留兼容，不作为新消费者入口。
`WallpaperSceneService` 用 `sidebarOpenStatesOnScreen(screenName)` + `SidebarPolicy.edgeOpen` 按 role/边
元数据推导左右 edge；`NotificationService` 用 `WidgetState.sidebarPopupInhibited`；`SidebarButton` 用
`WidgetState.isSidebarOpen(root.sidebarId)`。现有侧栏组件通过 `roleId` 注入复用通用 API，不再在
`WidgetState` 调用里写死角色名。

## 6. 宿主能力面（ActionGateway role，第一方保留）

| role | 提供者 | 关键方法/属性 | 注册/清理 |
|---|---|---|---|
| `sessionLocker` / `lockEngaged` / `lockUnitId` / `unitProtected(unitId)` | `plugins/lock/Lock.qml` + `services/ActionGateway.qml` | `open()`、`secure`、`active`；锁屏安全谓词 `unitProtected` 同时供 `shell.qml` 槽位保留与 `UnitControlService.canToggle` 使用 | 根自注册 + 销毁清理 |
| `settingsHost` | `plugins/settings/SettingsHost.qml` | `open`/`close`/`toggle`/`openSearch`/`diagnosticsJson` | 根自注册 + 销毁清理 |
| `sidebarHost` | `plugins/sidebars/SidebarHostWindow.qml` | `toggleSidebar`/`openOnScreen`/`setSidebarOpen`/`sidebarOpen`；`rolePanels` 表供内部通用遍历 | 根自注册 + 销毁清理 |
| `islandHost` | `plugins/bar/island/DynamicIsland.qml` | `invoke(method)` | 根自注册 + 销毁清理 |
| `launcherHost` + `LauncherState` | `plugins/launcher/LauncherHost.qml` + `LauncherState.qml` | `toggleWindow()`；外部拖拽状态 `LauncherState.externalDragActive` 已从 ActionGateway 迁回 launcher | 根自注册 + 销毁清理 |
| `clipboardHost` | `plugins/clipboard/ClipboardHost.qml` | `toggle()` | 根自注册 + 销毁清理 |
| `wallpaperHost` / `sceneHost` | `plugins/wallpaper/WallpaperBackground.qml` | `runCatalogAction`、`openColorPicker`/`closeColorPicker`、`setWallpaper`、场景查询 | 根自注册 + 销毁清理 |
| `powerHost` | `plugins/power/IdleHost.qml` | idle 行为查询/触发；`IdleBackend.settingsRouteId` 声明其设置路由，`ActionGateway.requestHostSettings(host)` 通用打开 | 根自注册 + 销毁清理 |
| `sessionHost` | `plugins/power/SessionHost.qml` | `open(screen)`/`close()`/`toggle(screen)`；power-menu IPC 与 QuickSettings 电源按钮经 ActionGateway 直达 | 根自注册 + 销毁清理 |

`ActionGateway.dockHost` 已删除；`externalDragActive` 已迁回 launcher（`LauncherState`），不再属于宿主
网关。`requestSettingsOpen/Close/Toggle/Search` 与 `requestSessionOpen/Close/Toggle` 直接调用对应 host；宿主未加载（插件关闭或熔断）时返回 `false`，不再以广播信号伪造成功。`ActionGateway.hostRoles()` 返回每个宿主角色的 `role`/`owner`/`available`/`registeredOwner`，并进入宿主 `ShellDiagnosticsService` 诊断的 `hosts[]`。
宿主只允许的按名规则（安全白名单）：`unit.unitId` 经 `ActionGateway.unitProtected()` 判定（锁屏中保留
`shell.lock` 并禁止停用）、`unit.category === "compositor"`（按会话互斥）、`popup:notification` 对
`StateProjection.isEnabledUnit("shell.bar") && PersonalizationConfig.islandInLayout` 让位。
其余 `modelData.id` 特判已清除，新增插件不需要改 `shell.qml`。

## 7. 工具通道与信任模型

`shell/nyxuri-shell` 是启动器与 PATH 稳定网关：

- `--ipc <target> <method> [args...]`：直接 `qs -p <shell> ipc call ...`，合成器绑定与外部脚本的通用入口。
- `--action <verb>`：固定映射（不是通用插件命令表）：

| action | 行为 |
|---|---|
| `launcher` / `session` / `settings` / `clipboard` | `qs ipc call spotlight toggle` / `power-menu toggle` / `control-center toggle ""` / `clipboard toggle` |
| `lock` | `qs ipc call lock open`；未运行时先拉起 Shell 再重试 |
| `wallpaper-random` / `wallpaper-picker` | `qs ipc call wallpaper random` / `control-center toggle "wallpaper"` |
| `radial-launcher` / `translate` | 共享 resolver 解析 `[[tools]]` / 兼容回退 / PATH 后执行（动作 `launcher` / `translate`，见下） |
| `super-down` / `super-up` | `qs ipc call super-key down|up` |
| `stage` / `status` / `check-ready` | Shell IPC；`check-ready` 失败时回退 `qs ipc show` |
| `restart` | `nyxuri shell restart`（与 `Mod+Alt+R` 共用 CLI 状态机） |
| `stop` | `qs kill -p <shell>`（仅本 Shell 实例） |

- 另有 `--check-ready` / `--stage` / `--status` / `--stop` 兼容标志，及 `nyxuri/scripts/shell-action.sh`
  （键位入口，按账本 `active_shell` 分流到 Noctalia 或 `nyxuri-shell --action`）。

**工具通道（`[[tools]]` 声明 + 共享 resolver）**：工具动作执行体由 manifest `[[tools]]` 声明，
`nyxuri/host/tools.py` 是唯一解析器（`nyxuri tool <action>` CLI；`nyxuri-shell` 与 `shell-action.sh`
经 `nyxuri/scripts/action-tools.sh` 调用同一 resolver，不再各自扫描目录）。解析顺序：

1. **启用插件的 `[[tools]]` 声明**：`plugins/noctalia/manifest.toml` 声明 `launcher`/`wallpaper-picker`；
   config 根官方插件按已部署生活区路径解析（未部署不执行源目录脚本），第三方插件按生活区/数据根落位解析；
   重复 action 由 Host Contract 拒收，运行时兜底按插件 `order`/`id` 取首个。声明条目只允许插件内安全相对路径
   （禁绝对路径、`..` 与软链；引擎校验文件存在，壳经扫描 inventory 校验）；`args` 由解析器原样追加。
2. **legacy 目录名/文件名扫描（deprecated 兼容回退）**：已启用的 `~/.config/nyxuri/plugins/<id>/` 与
   `~/.local/share/nyxuri/plugins/<id>/`：`<plugin>/*<keyword>*` 或 `<plugin>/tools/*<keyword>*`；跳过
   `.toml/.json/.txt/.md/.bak/.backup/*~`，要求可执行或 `.py`/`.sh`；`noctalia` 启用时再扫
   `~/.config/noctalia/tools/*<keyword>*`（文件名 stem 对应插件也须启用）。外部 `orbit-translate`
   等无 `[[tools]]` 声明的老安装走此通道。
3. **`PATH` 上的同名命令**。

插件启用状态读 `~/.local/state/nyxuri/state.json`（无记录默认启用）。`nyxuri tool <action>` 打印解析路径，
`--exec` 执行（脚本使用），`--json` 输出详情。`nyxuri/scripts/shell-action.sh` 在
`active_shell="nyxuri-shell"` 时仍 `exec nyxuri-shell --action <verb>`；`action-tools.sh` 作为网关脚本之一
由 `ensure_compositor_gateway_scripts` 同步到 `~/.config/nyxuri/scripts/`。
旧 `NyxNiri/state.json` 回退已删除，账本固定为 `~/.local/state/nyxuri/state.json`；测试钉在
`tests/shell/runtime/test_shell_switcher.py`、`tests/system/test_action_tools.py`、
`tests/system/test_config_scripts.py` 与 `tests/system/test_orbit_translate_pipeline.py`
（见 [orbit-translate](orbit-translate.md)）。
`plugins/niri/scripts/niri-scratch-toggle.sh` 的 translate 寻路也优先调用同一 `action_tools_resolve`，
仅保留 `~/.config/noctalia/tools/orbit-translate.py` 的兼容兜底。

**信任模型**：插件是用户信任的本地代码，不做运行时沙箱、签名或权限隔离；`nyxuri add` 不执行包内代码，
但启用后的 QML/JS、hooks 与上述工具声明/兼容回退命中的可执行文件都以用户权限运行。Host Contract 只校验
声明与结构，不证明代码安全；工具声明把入口限制在插件内安全相对路径（禁 `..`/软链），legacy 回退仍按
名字命中；插件作者应优先用 `[[tools]]` 声明而非目录名约定，并优先可执行文件（非 `.py`/`.sh` 回退解释器）。

## 8. 验证与门禁

- 新插件/扩展：`tests/shell/plugins/test_plugin_manifests.py`、`test_plugin_decoupling.py`、
  `test_extensibility_contracts.py`（枚举 parity、action↔handler、全局唯一、i18n、宿主 role、动态装载、
  barWidget/compositor schema、compositor capabilities/tools 行与 SuperKey 能力门控）、`test_host_contract.py`
  （JS 策略与 parity，含 tool action 冲突）。
- 注册表扫描与设置值存储：`tests/shell/plugins/test_plugin_scan_protocol.py`（扫描帧协议/接收与拒收）、
  `test_plugin_settings_store.py`（插件作用域键、归属校验、reset 边界）。
- 架构与依赖：`tests/shell/arch/test_lifecycle_audit.py`（ARCH001/ARCH002）、`test_qml_structure.py`、
  `tests/test_architecture.py`（Python 顶层/全 import 零环、导入闭包、engine 不依赖 UI）。
- 扩展行为：`tests/shell/compositors/test_compositor_session_policy.py`（会话规则真值表 + 真实 row
  形状/label + capabilities/hasCapability）、`tests/system/test_action_tools.py`（[[tools]] 解析、启用账本、
  legacy/PATH 回退、脚本 args 与 CLI）、`tests/shell/runtime/test_sidebar_policy.py`（角色/视图/弹窗抑制/屏幕查询矩阵与 QML
  状态探针 + 侧栏 host 表驱动静态契约）、`tests/shell/runtime/test_fuzz_intent.py`（externalDrag 归属与
  power 设置路由能力）、`tests/shell/runtime/test_thirdparty_plugin_runtime.py`（真实探针；缺工具 skip）。
- manifest 变更：`tests/deploy/test_manifest.py` + `tests/deploy/test_host_contract.py` +
  `tests/deploy/test_sources.py` + `tests/shell/plugins`；文档同步后跑 `tests/test_ai_specs.py`。
- 真实运行：`shell/scripts/dev/probe-thirdparty.sh`（默认固定夹具；`--plugin-dir` 外部冒烟）、
  `probe-bar.sh` 与 Niri/Umbriel 运行脚本；UI 迁移后按 `shell/AGENTS.md` 的路由跑对应定向测试。
