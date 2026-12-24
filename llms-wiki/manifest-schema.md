# Manifest schema — `manifest.toml`

> 一个插件一个 manifest。**没有文件时使用默认值；有文件时必须符合当前形态**（S0-2 协议定稿）：
> `schemaVersion` 起步、词表封闭——退役键或未声明键出现即解析报错，不设兼容期、
> 不做只读采纳、无迁移 shim。引擎（`nyxuri/deploy/manifest.py`）是安装/部署权威：
> 校验完整闭词表、entryPoint/source/options 文件存在性、`.qml` 后缀、软链与第三方策略；壳（`shell/services/PluginManifest.js`）
> 读同一份文件，执行运行时闭词表与同类文件校验（扫描 inventory 提供存在性/类型）；两端的
> UI 词表枚举由 `tests/shell/plugins/test_extensibility_contracts.py` 钉死 parity（契约见 [plugin-model](plugin-model.md)）。
> 语义 1:1 Omarchy 插件协议（schemaVersion / id / kinds / entryPoints / settings
> schema / 禁软链），载体与词面不跟——载体 TOML，词表见下。

## 身份字段（manifest 存在即必填）

| 字段 | 默认 | 作用 |
|---|---|---|
| `schemaVersion` | 无 | 必须为 `1`。缺或异 → 解析报错（旧形态的判别式） |
| `id` | 无 | 插件 id，必须等于 **所在根的前缀 + 目录名**（`plugins/` 根无前缀：`kitty`；`shell/plugins/` 根前缀 `shell.`：`shell.bar`；第三方根无前缀、目录名 = id 全名：简洁裸名如 `orbit-translate` 或 reverse-DNS）。漂移即报错。`shell.` 与 `nyxuri.` 均为保留前缀（安装与运行时双拒）；第三方 id/domain 不得与一方 Shell 域或保留 action target/宿主命名空间重名（`bar`/`lock`/`settings`/`sidebar`/`spotlight`/`theme`/`unit`/`shell` 等，安装/更新与运行期双拒；合法 `probe.*` 与反 DNS id 不受影响）。状态键 = 此 id |
| `kinds` | 无 | 非空数组，枚举封闭：`config`（引擎部署的配置插件）+ 五几何插槽 `edge` / `overlay` / `drawer` / `surface:desktop` / `popup:notification`（壳装载，见 [plugin-model](plugin-model.md) §6；B1 起 `island` 种类随 keystone 并入 bar 而删除，岛是 bar 单元的布局部件）+ `service`（无窗口挂载单元，可声明 `[service]` 健康契约：`niri`/`umbriel` 驱动与 `power` 的 `IdleHost`）+ `bar-widget`（无窗口、向 bar 贡献一个或多个 widget；需 `[barWidget]` 或 `[[barWidgets]]`，见下）+ `sidebar`（无窗口、向侧栏宿主贡献一个或多个侧栏面板；需 `[sidebar]`（单面板，`entryPoints["sidebar"]`）或 `[[sidebars]]`（多面板，每项自带 `entry`），见下）。**消费路由**：引擎消费 config 类，壳注册表消费插槽/bar-widget/sidebar 类 |
| `label` | `<id>` | 展示名（PKGBUILD optdepends 标签 + 插件详情视图 + 壳设置/开关页） |
| `support` | `"official"` | 支持等级（`"official"` / `"community"` / `"experimental"`），只写例外（如 `mango` 标 `"community"`） |
| `description` | `""` | 一句话人话简介（纯字符串或 `{ zh, en }` 双语表），供安装清单与工坊详情露出 |
| `order` | `0` | ui 堆叠序（bottom → top），替代手写镜像里的数组序 |

**形态由 kinds 表达**：kinds 不含 `config` ⇒ 运行态（runtime——无载荷部署、
无生活区、无 Vault、无形态轴，`on`/`off` 纯记录状态 + 一次 `plugin-changed` 事件）。
含 `config` 才谈部署形态，见 `morphology`。`runtime = true` / `merge = true`
布尔键已杀词并轨，出现即报错。

## 部署字段（config 类，只写例外）

| 字段 | 默认 | 作用 |
|---|---|---|
| `target` | `""` | 目标路径例外：单文件插件（如 `starship.toml`）落点 `~/.config/<target>`；目录型插件（源目录无同名顶层文件，如三方 `target = "nvim"`）整目录原子部署到 `~/.config/<target>` 并完整保留 Vault / `preserve` / Dunder / 形态轴。`~/` 前缀声明 `~/.config` 外的**共享生活区**。`xdg:<KIND>/<rest>` 走 XDG 用户目录解析（支持 8 大标准用户目录：`DESKTOP`、`DOWNLOAD`、`TEMPLATES`、`PUBLICSHARE`、`DOCUMENTS`、`MUSIC`、`PICTURES`、`VIDEOS`；未知 KIND 直接拒绝，严禁 `..` 越界——如壁纸 `xdg:PICTURES/Wallpapers`）。单文件 target 插件不支持形态轴 |
| `payload` | `[]` | 可选部署白名单（相对插件目录的 POSIX 路径数组）。声明后部署与撤回仅涉及命中条目，用于完整开发仓库（如 `orbit-translate`）隔离 `tests/`、文档与 CI 资源。`.git`/`.github`/`__pycache__`/`manifest.toml`/`hooks` 恒排除 |
| `morphology` | 推导 | 插件形态矩阵（R0-3 显式契约，config 类三选一：`"atomic"` / `"merge"` / `"hook-only"`；runtime 形态由 kinds 表达，不进此字段）。缺省推导：无可部署内容且无 target → `hook-only`，否则 `atomic`。`"merge"` = 共享生活区：`on` 走 no-clobber 增量合流（已存在文件永不覆盖），快照只记部署落下的文件；`off` 只撤回快照文件，外来内容幸存并报告（见 [plugin-model](plugin-model.md) §3）。`"hook-only"` 插件（如 greeter）无生活区目录，引擎仅执行装包、特权钩子与记录状态，跳过 Vault 与形态轴 |
| `packages` | `[<目录名>]`（ui 类为 `[]`） | pacman 包名。**显式 `packages = []` 保持为空**（Flatpak/AUR-only 插件防名字泄进 pacman） |
| `packages_aur` | `[]` | AUR 包名 |
| `packages_flatpak` | `[]` | Flathub app id——走 `flatpak install`，永不进 pacman/AUR/PKGBUILD |
| `preserve` | `[]` | 跨部署保留的路径（按名声明，如 `monitor.kdl`；与 Dunder 不同机制）。条目可以是**目录**：整目录归运行时管理（如 fish 的 `functions/`），部署前整树注入、off 入 Vault、目录下所有文件不入账不参与 Drifted。**禁令：preserve 目录不得混铺模板 payload**——声明即承诺"模板不在此目录铺设任何文件"，混居会把 payload 永久冻结在旧版 |
| `preserve_values` | `{}` | 跨部署保留指定文本配置里的个别键，形如 `{ "noctalia-config.toml" = ["enable_ddcutil"] }`。旧文件里存在的键按原样带入新文件，缺失的键不携带，沿用新模板的值 |
| `chmod` | `[]` | 部署后设 +x 的 glob（相对插件目录，如 `scripts/*.sh`） |
| `category` | `""` | 插件详情视图分组键 |
| `optional` | `false` | 可选插件：进 PKGBUILD `optdepends`，不占硬依赖（应用菜单已随 R0-2 步 5 处决） |
| `post_install` | `""` | on 侧生命周期钩子：`plugins/<plugin>/hooks/<名字>` 可执行脚本名（如 `"setup-rime"`），执行流在蓝图部署后、状态记录前执行 |
| `post_remove` | `""` | off 侧生命周期钩子：同形态，实机抹白之后执行，负责清理生活区**外**的产物（KM3） |
| `[privilege]` | 无表 | 特权副作用声明：`requires_root = true` + `system_paths = [...]`（如 greeter 的 `/etc/greetd`）。只声明事实供展示与审计，不改变执行方式 |
| `dependencies` | `[]` | 依赖的其他 Nyxuri 插件（插件 id；不得自依赖或成环；安装/更新期 Host Contract 校验目标已安装，Shell 运行期按此排序并等待依赖单元就绪后再挂载；config 根/仅配置插件作为已安装事实，不阻塞 Shell 挂载） |

## 壳侧声明（ui 类）

| 字段 | 默认 | 作用 |
|---|---|---|
| `[entryPoints]` | 无 | 一个 ui kind 一条：`<kind> = "<插件内相对路径>.qml"`，键必须**恰好覆盖** kinds 里的 ui 类（使用 `[[barWidgets]]`/`[[sidebars]]` 时该 kind 由每项 `entry` 提供，不再出现在 `[entryPoints]`）。禁绝对路径、`..` 越界与软链（containment 校验），必须以 `.qml` 结尾且文件真实存在（引擎直接校验；壳经扫描 inventory 校验存在性/类型/后缀，缺 inventory 时按空清单拒绝）。壳注册表以 file:// URL 装载（[loader-form](shell/loader-form.md) 定案） |
| `[[settings]]` | `[]` | settings schema：设置路由（panel 页 / schema 控件）与搜索锚点同一张表（原 `settings-routes.json` + 页内 JSON 字面已收编于此；S0-3a 起路由随 owning 插件声明，聚合窗只聚合） |
| `[[actions]]` | `[]` | 可搜索固定动作（搜索索引的 include 全集；见下） |
| `[[tools]]` | `[]` | 工具动作执行体声明（`launcher` / `translate` / `wallpaper-picker`；见下；共享 resolver 消费，legacy 目录名扫描仅作兼容回退） |

`[[settings]]` 条目（键表封闭：`id` / `title` / `context` / `icon` / `source` /
`controls` / `description` / `group` / `order` / `route` / `aliases`），
三形态恰好取一（`source` / `controls` / `route`）：

- **panel 路由条目**（有 `source`）：`source` 为插件内相对 QML 页面文件（存在性校验）；
  `description`、`group`（导航几何分组键）必填，`order`（导航序，默认 0）可选。
  路由路径由 `id` 派生（`id.split('.')`，`path` 字段已删——恒等冗余）；
  嵌套路由（`bar.island-clock`）只许一层，父路由必须同 manifest 存在。
- **schema 路由条目**（有 `controls`，S0-3b）：无页面文件——宿主用 ui/ 原子
  （Preference 五件套）按控件描述通用渲染，值存宿主 `PluginSettings` 存储
  （键 `<pluginId>.<key>`）。`description` / `group` / `order` 语义同 panel 路由。
  控件词表见下（封闭，未声明键即报错）。
- **锚点条目**（有 `route`）：搜索锚点，`route` 指向同 manifest 的路由条目；
  运行时揭示（滚动定位 + 高亮）由页面的 `SettingsSearchAnchor` 按 id 注册，
  声明数据只住 manifest。注册项必须带与声明条目 `pluginId` 一致的 `owner`：宿主经
  `SettingsPageHost.owner` → `pageLayer.searchAnchorOwner` 注入页面所属 `pluginId`，
  `SettingsSearchAnchor` 优先用显式 `owner`、否则沿父链读取页面上下文；缺失/不匹配 owner、
  未声明 id 或非首占重复注册一律拒绝并 WARN（`registerAnchor: false` 的页级锚点除外）。

`controls` 控件描述词表（Omarchy schema 形态的语义对位：`switch`↔boolean、
`select`↔enum、`slider`/`spin`↔integer 的两种呈现、`text`↔string；multiselect /
path 不进 v1 词表）：

| 字段 | 必填 | 作用 |
|---|---|---|
| `key` | ✓ | 叶名（禁 `.` / `:`——存储命名空间是 `<pluginId>` 表下的叶键），**同一插件的所有 schema 路由内全局唯一**（重复即解析报错） |
| `type` | ✓ | `switch` / `select` / `slider` / `spin` / `text` 五型封闭 |
| `title` | ✓ | 展示名（i18n 键，context 取路由 `context`） |
| `description` | | 副标描述（i18n 键） |
| `icon` | | Material Symbols 图标名 |
| `default` | | 缺省值——switch 为布尔、select 必须是选项值、slider/spin 落在 `[min, max]`、text 为字符串 |
| `options` | select 必填 | 选项数组：`{ value, label, icon? }`，value 唯一 |
| `min` / `max` | slider/spin 必填 | 数值范围，`min < max` |
| `step` | | 步进——slider 缺省 0（连续），spin 缺省 1 |

控件值读取契约：插件使用 `PluginSettings.value("<fullPluginId>", "<key>", fallback?)`，并监听
`PluginSettings.valueChanged(fullKey)`；`key` 为叶名，存储按插件作用域嵌套在 `[plugins."<pluginId>"]`。
`PluginSettings.fullKey(pluginId, key)` 返回无歧义 `<pluginId>/<key>`（合法 id/叶键都不含 `/`）；
`setValue` 校验叶名与归属（key 必须由该插件自己的 `controls` 路由声明，未声明拒写并告警）；
`resetPlugin(pluginId)` 精确清理该插件表（`a` 与 `a.b` 互不误伤）。读取顺序：
存储值（`false`/`0`/`""` 保留）→ manifest `controls[].default` → 控件类型派生默认
（`switch→false`、`select→options[0].value`、`slider/spin→min`、`text→""`）→ 调用者 fallback。
宿主 `SchemaSettingsPage` 与插件共用同一实现（`PluginSettingsDefaults.js` 读取
`PluginRegistry.settingsRoutes`），**manifest `default` 是唯一默认来源**。控件与文案字段是 i18n 键，
必须在受支持非源语言的 `commons/i18n/<lang>.toml`（清单唯一维护在 `shell/commons/i18n/Languages.js`，
源语言 `en_US`，当前非源语言 `zh_CN`）的声明 `context` 或全局表中有对应词条；契约测试对清单内每个非源
语言校验全部 manifest 文案。

`[[actions]]` 条目（键表封闭：`id` / `target` / `method` / `args` /
`confirmation` / `availability` / `search`）：

- `id` 稳定（`nyxuri:<target>:<method>[:<arg>]`）且全局唯一，`target` / `method` 指向
  插件 IPC 面或 `ActionGateway.registerIntentHandler` 注册的宿主 handler；每个声明的
  `target.method` 必须可达（`tests/shell/plugins/test_extensibility_contracts.py` 焊接）；`args` 为固定参数（缺省 `[]`）；
  第三方插件还须过 Host Contract：action `id` 不得撞既有 settings/action/alias，`target` 不得使用保留词表
  或既有 target/id/domain（安装/更新期与运行期双校验，见下「第三方 Host Contract」）；
- 第三方 action 的 `target`/`method` 必须由**该插件自身** QML/JS 中的 `IpcHandler { target: ... }`
  或 `ActionGateway.registerIntentHandler("...")` 静态可达；安装期（`add`/`update_apply`）与运行期
  （`PluginRegistry` 扫描）双校验，缺 handler、方法不匹配、重复声明或保留/撞车 target 均整插件拒收；
  静态扫描覆盖 `.qml`/`.js`（单文件 >2MiB 或单插件 >8MiB 时拒收）；通用 `--ipc` fallback 仅服务已通过校验的 target；
- `confirmation` ∈ `none` / `power-menu`——`power-menu` **仅允许且必须**用于 `target = "power-menu"`
  （打开既有会话确认 UI）；其他 target 配 `power-menu` 在 manifest 校验与 `SpotlightCatalog` 门控双拒；
- `availability` ∈ `always` / `awww` / `nyxuri-wallpaper` / `wallpaper-idle` /
  `island` / `keyboard-lock`（能见度枚举，词表封闭；`SpotlightCatalog.available` 全部有运行时消费者）；
- `[actions.search]`：`title` / `description` / `context` / `icon` 必填，
  `aliases` 可选。`[[actions]]` 即搜索 include 全集：与
  `shell/scripts/system/niri-actions.json` 的 binds 真值按 id 一一焊接（argv 形状
  由契约测试断言，表达式不运行），未声明 = 不进搜索索引；搜索文案同样需在受支持非源语言的
  `commons/i18n/<lang>.toml` 的 `[actions.search].context` 或全局表中有词条（当前 `zh_CN`）。保留 target 词表由
  `nyxuri/deploy/host_contract.py` 与 `services/PluginHostContract.js` 定义并 parity 测试（含宿主通用面
  `unit`/`shell`/`theme`/`super-key`/`shortcut-map`/`wallpaper`、一方 IPC target 与网关分支 target）。

### `[[tools]]`（工具动作执行体声明）

工具类动作的执行体可随插件声明；manifest 是唯一声明来源，`nyxuri/host/tools.py` 是唯一解析器
（`nyxuri tool <action>` CLI 与 `nyxuri-shell`/`shell-action.sh` 共用；两脚本经
`nyxuri/scripts/action-tools.sh` 调用同一 resolver，不各自扫描目录）。条目键表封闭：

| 字段 | 必填 | 含义 |
|---|---|---|
| `id` | ✓ | 工具稳定 id（`[A-Za-z0-9][A-Za-z0-9.:-]*`），同插件内唯一 |
| `action` | ✓ | 动作词表封闭：`launcher` / `translate` / `wallpaper-picker`；同插件内唯一，跨插件重复由 Host Contract 拒绝 |
| `entry` | ✓ | 插件内安全相对可执行路径（禁绝对路径、`..` 与软链；引擎直接校验文件存在，壳经扫描 inventory 校验）；需可执行或 `.py`/`.sh`（解析器按可执行位/解释器分派） |
| `args` | | 可选字符串数组；解析器在入口之后原样追加（不经 shell 解释） |
| `label` / `description` | | 可选非空展示文本（供诊断/后续 UI 消费） |

解析顺序：**启用插件的 manifest 声明**（多个声明按插件 `order`/`id` 取首个；正常由 Host Contract
保证同 action 唯一）→ **legacy 目录名/文件名扫描**（deprecated 兼容通道：
`~/.config/nyxuri/plugins`、`~/.local/share/nyxuri/plugins` 与 `~/.config/noctalia/tools`，仍受启用账本与
文件名关键字约束）→ **`PATH` 同名命令**。`plugins/noctalia/manifest.toml` 声明 `launcher` 与
`wallpaper-picker`；外部 `orbit-translate` 无仓内 manifest/`[[tools]]`，走 legacy 兼容回退；`plugins/niri`
不声明工具。config 根官方插件按已部署生活区路径解析（未部署时不执行源目录脚本）；第三方插件按
生活区/数据根落位解析。`nyxuri-shell --action` 行为不变：`--action launcher` 仍是 Spotlight IPC，
`radial-launcher`/`translate` 走工具解析，`wallpaper-picker` 保持 control-center IPC（Noctalia 通道的
`shell-action.sh wallpaper-picker` 走工具解析）。

`PluginRegistry.tools` 派生 Shell 运行期可见行：`unitId`、`pluginId`、`action`、`id`、`entry`、`entryUrl`、
`args`、`label`、`description`、`available`；`available` 表示扫描期 entry 已通过清单与 inventory 校验，
启用状态仍以 `StateProjection.isEnabledUnit(unitId)` 为准（与 bar widget 同口径）。config 根官方插件
（如 `noctalia`）不挂载进 Shell registry，其工具由共享 resolver 直接扫描 config 根解析。

### `[barWidget]`（bar widget 贡献，第三方可声明）

仅 `kinds` 含 `"bar-widget"` 时允许且必须声明；同时 `[entryPoints]` 必须含
`"bar-widget" = "<root>.qml"`（UI kind 的 entry 规则不变），插件 `id` 必须包含 `.`
（命名空间 id；widget id 即插件 id，天然全局唯一，避免与内建 camelCase id 冲突）。
闭词表：

| 字段 | 必填 | 含义 |
|---|---|---|
| `icon` | ✓ | 非空图标名 |
| `options` | | 安全相对路径（文件必须存在且非软链；可为 QML options 页或 JSON 等数据）；bar 设置页经 `file://` 装载为 options 页，注入 `page` 门面（`value`/`defaultValue`/`set`/`reset`/`entry`） |
| `orientations` | | 非空唯一数组，值 ∈ `horizontal`/`vertical`；缺省 `["horizontal"]` |
| `verticalMode` | 条件 | ∈ `stack`/`rotate`/`iconPopup`；`orientations` 含 `vertical` 时必须提供，否则禁止提供 |
| `defaults` | | table；键匹配 `^[A-Za-z][A-Za-z0-9]*$`，值为标量（bool/int/float/str）或 `list[str]`；缺省 `{}` |
| `materialPill` | | bool，缺省 `true`；显式 `false` 关闭该 widget 的 material 胶囊背景（bar 样式 `tint` 关闭时仍不绘制），`true` 沿用非黑名单默认行为 |
| `palette` | | 闭词表 `default`/`primary`/`secondary`/`tertiary`，缺省 `default`；经 `M3Palette.containerFor` 映射：`default→primaryContainer`、`primary→primary`、`secondary→secondaryContainer`、`tertiary→tertiaryContainer`，并同步决定 capsule 默认墨色（`M3Palette.containerInk`） |

运行时 widget 根接收宿主注入的 `widgetEntry` / `widgetBar` / `vertical`（活体绑定）；可选声明
`hasContent`、`circularWhenCompact`、`consumesRightClick`、`naturalPrimarySize`、`minimumPrimarySize`、
`allottedPrimarySize` 等。`BarWidgetRegistry`（`services/`）合并内建目录与 `PluginRegistry.barWidgets`，
提供 `all`/`byId`/`isAvailable`/`sourceUrl`/`optionsUrl`/`option`/`defaultValue`/`supportsVertical`/
`materialPill`/`palette`；`BarContent.materialPillOverride` 与 `BarLayoutEngine.shouldPaintMaterialPill`
对插件 widget 应用 `materialPill` 覆盖（内建仍按既有黑名单），`BarContent.getMaterialPillColor` 与
`BarCapsule.tintDefaultInk` 按声明 `palette` 取容器色/墨色；
内建 widget 仍走 `BarWidgetDefaults.js`/`BarWidgetCatalog.qml`/`BarWidgetFiles.js` 的 4 个注册点，
第三方不修改这些文件。禁用插件时条目保留在配置但不渲染；卸载后命名空间 id 作为 orphan 保留，
重装即恢复。

### `[[barWidgets]]`（一插件多 widget / singleton）

与 `[barWidget]` 互斥；使用 `[[barWidgets]]` 时由每项自带 `entry`，`[entryPoints]` 不得再声明
`bar-widget`（声明即拒绝）。每项键闭词表：`id`（必填；须等于插件 id 或 `<插件 id>.<后缀>`，同插件唯一）、
`icon`（必填）、`entry`（必填，安全相对 `.qml` 路径且文件存在）、`options` / `orientations` /
`verticalMode` / `defaults` 语义同 `[barWidget]`、`singleton`（bool，缺省 false）。`barWidget` 兼容投影
保留单 widget 声明；`PluginRegistry.barWidgets` 每行按 widget 输出（`id` = widget id、`unitId` /
`pluginId` = 所属插件、`entryUrl`、`optionsUrl`、`defaults`、`orientations`、`verticalMode`、`singleton`、
`materialPill`、`palette`、`dependencies`、`sourceRevision`）。每项同样支持 `materialPill` / `palette`
（语义与缺省值同 `[barWidget]`）。重复 widget id 跨插件冲突由 Host Contract 拒绝；内建 id
（`island`、`capsuleGroup` 等）与保留 target 不得用作 widget id。`singleton = true` 的插件 widget 加入
`BarWidgetDefaults.SINGLETON_IDS` 的全 bar 唯一约束（随 registry 变化同步）。宿主点击动作词表由
`services/BarClickActions.qml` 单例承载（`default` / `none` / `dashboard` / `quicksettings` / `launcher` /
`settings` / `overview` / `power-menu` / `lock` / `command`；`command` 只接受 argv 数组并经
`ActionGateway.execute`）；插件 widget 可 `import qs.services` 直接使用该服务，一方兼容名
`BarWidgetActions` 仅委托。`BarClickActions.option` 对插件 widget 走 `BarWidgetRegistry.option`
（`entry.overrides` → manifest `defaults`），内建走 `BarWidgetDefaults.option`；`consumesRightClick`
仍是插件 widget 保留右键编辑的逃生门。

### `[sidebar]` / `[[sidebars]]`（第三方侧栏面板贡献，第三方可声明）

仅 `kinds` 含 `"sidebar"` 时允许且必须声明，两种形态互斥、恰好取一：

- **`[sidebar]`（单面板）**：`[entryPoints]` 必须含 `sidebar = "<Panel>.qml"`；插件 `id` 必须含 `.`。
  表键：`id`（可选，缺省 = 插件 id；须命名空间 id 含 `.`，不得撞内置 role/别名）、`icon`（必填）、
  `side`（必填 `left` | `right`）、`aliases`（可选非空唯一 lowercase 数组，不得撞内置 role/别名）、
  `width`（可选整数 280..720，缺省 420）。
- **`[[sidebars]]`（多面板）**：非空数组，每项是一张面板表，键为上述五键 + 必填 `entry = "<Panel>.qml"`
  （安全相对路径、`.qml`、禁止软链）；`[entryPoints]` 不得再声明 `sidebar`。插件 `id` 可裸名（如
  `orbit-notes`）或 reverse-DNS；每个面板 `id` 必填、命名空间、且必须等于插件 id 或以其加 `.` 为前缀
  （`orbit-notes.notes`），同一插件内唯一；各面板 `aliases` 共享全局唯一命名空间。

`PluginRegistry.sidebarPanels` 每面板派生一行（`id`、`pluginId`、`unitId`、`pluginDomain`、`label`、`icon`、
`side`、`aliases`、`width`、`entryUrl`、`dependencies`、`order`）；`mountRows` 不包含 sidebar 单元，由
`SidebarHostWindow` 以 `file://` 装载并注入 `roleId` / `panelWidth` / `panelScreen`，与一方角色共用
`SidebarPolicy` 同边互斥/关闭/状态投影（`WidgetState` 通用 role API）；禁用或卸载时全部面板与状态自动
回收。面板根为普通 `Item`；可选暴露 `panelPresented`（bool）、`finishClosing()`、`containsPoint(x,y)` 与
`blurBackgroundItems`（数组）——宿主把背景项映射到 overview mask 扩展槽位 6..11（一方角色占 0..5）。
第三方侧栏面板固定 `side`、不参与设置位置选择器（`GeneralSidebarPage` 仅覆盖内建角色）。

### `[service]`（headless service 健康契约）

仅 `kinds` 含 `"service"` 时允许；无 `[service]` 时旧行为不变（挂载即视为就绪、不重启）。闭词表：
`readyProperty`（安全属性名，缺省 `serviceReady`）、`errorProperty`（缺省 `serviceError`，须与
`readyProperty` 不同）、`healthTimeoutMs`（500..60000，缺省 5000）、`restart`（`none` | `on-error`，
缺省 `on-error`）、`maxRestarts`（1..10，缺省 3）、`backoffMs`（0..60000，缺省 0，重启后等待再计健康
超时的退避）。`PluginRegistry.units` 的 service 行携带归一化 `service` 对象；`shell.qml` 为每个 service
单元挂 `ServiceHealth` 监督器：`readyProperty === true` 且无错误为健康；超时或出错按 `restart` 策略
卸载/重挂，最多 `maxRestarts` 次（每次重挂前等待 `backoffMs`），耗尽后置 `tripped` 并记入诊断；重新
就绪清除 tripped。监督器把最近状态写入 `ShellStartupService.serviceReports`，诊断 payload 的
`services[]`（allowlist：`id`/`state`/`restarts`/`maxRestarts`/`lastVerdict`）对外暴露。服务实现由插件
入口根属性暴露状态，宿主不读取内部字段。监督在 Shell 进程内完成，不做 OS 级进程守护。

### `[compositor]`（会话探测与合成器事实）

仅 `category = "compositor"` 的插件可声明；键闭词表：

- `session`（规则数组）：会话探测规则；Shell 根插件（`shell.*`）与第三方 `category="compositor"`
  必须声明且至少一条，config 根官方插件（`plugins/niri|umbriel|mango`）允许只声明引擎事实或完全省略表。
  每条规则键闭词表：
  - `desktop`（可选，非空字符串）：对 `XDG_CURRENT_DESKTOP || XDG_SESSION_DESKTOP` 做大小写不敏感、
    冒号分隔 token 精确匹配；
  - `env`（可选，非空字符串数组）：每个变量都必须非空；名字匹配 `^[A-Za-z_][A-Za-z0-9_]*$`；
  - `priority`（可选整数，非 bool，缺省 0）。
  每条规则至少含 `desktop` 或 `env` 之一；解析排序：`priority` 降序 → 带 `desktop` 规则
  优先于 env-only → 插件 `order`/`id` → 规则序；嵌套时桌面名优先于残留 socket。
- `outputs_cmd`（可选非空字符串数组）：doctor bug report 查询显示器输出的 argv（如
  `["niri", "msg", "outputs"]`）；缺失时报告显示 `outputs probe not defined`。niri/umbriel 已声明，
  mango 缺省。
- `main`（可选 bool，缺省 false）：首选/fallback 主合成器；整套已配置合成器中至多一个声明 `true`，
  多个 `true` 在 manifest 发现期拒绝；niri 声明 `true`。无声明时回退首个发现的合成器 id。
- `start_cmd`（可选非空字符串）：安装/更新摘要里的会话启动命令；缺省回退为合成器 id
  （niri 显式 `start_cmd = "niri-session"`）。
- `capabilities`（可选非空唯一字符串数组，词表封闭）：驱动能力声明；当前仅 `super-key-a11y`
  （held-Super a11y 监听）。niri 声明该能力，umbriel/mango 不声明；未知/重复能力解析报错。
  Shell `CompositorDriver.capabilities`/`hasCapability(name)` 从选中会话行读取，`SuperKeyService` 以
  `CompositorDriver.hasCapability("super-key-a11y")` 门控 a11y watcher，不再按方言名判断；
  未声明能力的合成器仍走 `super-key` IPC（如 Umbriel 物理 `Super_L`/`Super_R` 绑定）。

`[compositor]` 表不可为空（至少声明 `session` 或上述引擎事实之一）。引擎 `discover_compositors()` 从
config 根 `plugins/` manifest 读取 `outputs_cmd`/`main`/`start_cmd`/`capabilities`（`MAIN_WM` 兼容属性由
`main` 推导）；空仓库回退通用 `unknown` 合成器，不再硬编码 niri。Shell `CompositorDriver` 仍用
`CompositorSession.resolve` 从 registry 行选会话驱动，并用 `CompositorSession.capabilities`/
`hasCapability` 读取选中行的能力声明；第三方声明会话规则与能力即可被选中/查询。SuperKey a11y 能力已
声明化（niri 声明 `super-key-a11y`；a11y keyboard-monitor 监听实现归声明该能力的 niri 驱动，`SuperKeyService`
仅按能力门控）；Niri KDL binds 目录属 niri 插件内部实现（`plugins/niri/binds.kdl`，非宿主耦合）；
主题模板 compositor 门控是通用字符串匹配（任何 compositor 均可使用），均不再列为宿主方言边界。

### 第三方 Host Contract

第三方插件的 route/alias/action/id 冲突在 `nyxuri add`、`update`/`update_apply` 与 Shell
`PluginRegistry` 运行期三处校验（Python `nyxuri/deploy/host_contract.py` 与 JS
`shell/services/PluginHostContract.js` 同策，`tests/shell/plugins/test_host_contract.py` parity）：

- 第三方 id/domain 不得撞 `shell.`/`nyxuri.` 保留前缀、一方域、保留 action target/宿主命名空间
  （`sidebar`/`spotlight`/`theme`/`unit`/`shell`/`shortcut-map`/`power-menu` 等）或既有 id/domain；
- settings route/anchor id 与 action id 不得撞既有 settings id、action id、alias；第三方 alias 不得撞
  既有 id/alias 或自身 id/重复（一方历史重复 alias 保持原样）；
- 第三方 action id 必须为 `nyxuri:<target>:<method>[:<arg>]`，`target` 不得为保留 target 或既有
  target/id/domain（建议 target = 自身插件 id）；
- 第三方 `[[tools]]` 的 `action` 不得与 config 根/一方/既有第三方声明的工具动作冲突（`launcher`/
  `wallpaper-picker` 归 config 根 `noctalia`；同插件内重复 tool id/action 由 manifest 校验直接拒绝）；
/- 第三方 `IpcHandler`/`registerIntentHandler` target 不得撞保留 target、一方 target、既有 id/domain/action/
  handler target；同一插件内重复 handler target、重复 method、同一 target 同时声明两种 handler 均拒收；
- 第三方 `dependencies` 的每个目标必须已安装（config 根 baseline、一方或既有第三方）且不得自依赖或成环，
  否则整插件拒收；`claims.dependencies` 不当作所有权占用，仅用于安装期与运行期拓扑校验；
- 第三方 `[[barWidgets]]`/`[barWidget]` 的 widget id 不得撞既有 widget id、内建 widget id 与保留 target；
  第三方 `[sidebar]`/`[[sidebars]]` 的每个面板 `id` 与 `aliases` 不得撞内置 role/别名或既有插件声明的 sidebar id/alias（同一插件多面板同为独立声明）；
- 安装/更新基线含 config 根（`plugins/`，含无 manifest 的默认插件如 `fastfetch`）的 id/domain/claims；
  Shell 运行期同样扫描 config 根 manifest 作为 baseline（`PluginRegistry.configRootDir` → 兄弟 `plugins/`
  目录，只入 claims，不挂载、不 watch），手动投放同名 id 在运行期同样被拒；
- 插件 i18n（`i18n/<lang>.toml`）只接收**已通过 Host Contract/接收**的插件；受支持语言清单唯一维护在
  `shell/commons/i18n/Languages.js`（源语言 `en_US`，当前非源语言为 `zh_CN`），扫描只收集清单内除源语言外的
  locale（`en_US.toml` 与其他 locale 文件忽略并 WARN），被拒收/冲突插件的 i18n 不进 `pluginI18n`；
- 安装失败删除落位目录且不写 `sources`；更新失败走既有 git/subpath 回滚；运行期冲突插件整插件拒收进
  `failedPlugins`，一方永远优先。

### 插件生命周期钩子（KM3 契约）

钩子是**插件自己的行为**，不是内核业务代码——落点固定为插件目录内
`plugins/<plugin>/hooks/<名字>`（任意解释器，`#!/usr/bin/env python3` 或 `sh` 均可，
必须带可执行位）。`<module>:<function>` 旧形态随 `nyxuri/modules/` 退役。

- **执行归属**：只有 engine 执行钩子（引擎唯一副作用层），注入
  `NYXURI_UNIT` / `NYXURI_UNIT_SRC` / `NYXURI_UNIT_DEST` 环境变量，不解释钩子内部；
- **快照口径**：`post_install` 在状态快照**之前**运行——钩子落进插件自身生活区的
  文件自动进入 `files` 快照，`off` 走正常抹白（如 fisher 装进 `~/.config/fish` 的
  插件文件无需自记录）；
- **生活区外**（`~/.local/share`、`/etc` 等）的产物 `post_remove` 自清；
- `hooks/` 是仓库元数据，永不部署进 `~/.config`，也不计入 `is_deployable`；
- 钩子失败降级 WARN，Step detail 标 `hook-failed: <名字>`，不阻断部署；
- **第三方 v1 拒绝钩子**（S1 安全立场：安装一步绝不执行包内代码）——第三方
  manifest 声明 `post_install` / `post_remove` 在 add / validate 即拒绝。

### 形态轴（`[forms]` 单节，可选——R0-2 并轨）

预设 + 零件已并轨为插件的**形态字段**（`use` 动词承载，见 [forms](forms.md)）。
`[forms]` 单节同住两轴——顶层旋钮管整型轴，子表声明槽位轴：

| 字段 | 默认 | 作用 |
|---|---|---|
| `[forms.<slot>]` 子表 | — | **槽位轴声明**：单文件热插拔（如视觉效果、发光边框），子字段见下 |
| `reload` | `[]` | 形态切换后执行的热重载命令参数列表（如 `["pkill", "-SIGUSR1", "-x", "kitty"]`），两轴共用 |
| `allow` | `[]` | **整型轴白名单**：仅列出的形态开启底版继承（未列出的保持 100% 独立） |
| `standalone` | `[]` | **整型轴黑名单**：强制列出的形态独立部署，绝不继承底版 |
| `inherit` | `false` | 全局继承开关（当 `allow` 与 `standalone` 均为空时的兜底策略） |
| `include` | `[]` | **文件白名单**：仅从底版继承匹配这些 glob 的文件/目录（如 `["scripts/**", "*.kdl"]`） |
| `exclude` | `[]` | **文件黑名单**：从底版继承时排除匹配这些 glob 的文件/目录 |

`[forms.<slot>]` 子字段：

| 字段 | 默认 | 作用 |
|---|---|---|
| `target` | （必填） | 目标配置文件相对路径（如 `"effects_normal.kdl"`）。**引擎解析时会自动将其追加到 `preserve` 保护清单中**，无需重复手动声明。 |
| `source_dir` | `<slot>` | 槽位源文件目录名（位于 `plugins/<plugin>/__forms__/<source_dir>/`） |
| `default` | `""` | 默认选用的变体名称 |

槽位变体文件存放于 `plugins/<plugin>/__forms__/<source_dir>/` 目录（例如 `effects/default.kdl`）；
整型形态目录为 `plugins/<plugin>/__forms__/<名>/`。
### 实际 ship 的 manifest

```toml
# plugins/niri/manifest.toml — monitor.kdl 被 include 引用；effects.kdl 为运行时护眼模式符号链接
schemaVersion = 1
id = "niri"
kinds = ["config"]
preserve = ["monitor.kdl", "effects.kdl", "effects_normal.kdl", "glow.kdl", "colors.kdl", "noctalia.kdl", "eyecare_temp"]
chmod = ["scripts/*.sh", "scripts/*.py"]

[forms.effects]
target = "effects_normal.kdl"
source_dir = "effects"
default = "default"

[forms.glow]
target = "glow.kdl"
source_dir = "glow"
default = "default"

# plugins/starship/manifest.toml — 单文件插件（target 例外）
schemaVersion = 1
id = "starship"
kinds = ["config"]
target = "starship.toml"

# shell/plugins/bar/manifest.toml — 壳 ui 插件：kinds 即形态，无部署面
schemaVersion = 1
id = "shell.bar"
kinds = ["edge"]
label = "Status Bar"
order = 30

[entryPoints]
edge = "Bar.qml"
```

fastfetch **不写 manifest**（目录名 = 包名 = 二进制名 = 无例外），全默认即对。

## 可选插件（optional 轴，全部来自插件 manifest）

可选不再住 sidecar 登记簿，也不再有根 `catalog.toml`（R0-2 已并轨处决）；
packages-only 供给面（`deploy = false` × 18 个推荐软件插件 + `deps apps` 菜单）
已随 R0-2 步 5 处决——供给声明只有一种形状：`plugins/<name>/manifest.toml`，
插件装包统一走 `nyxuri on <plugin>` 部署路径。
- 真插件声明 `optional = true`（optdepends 轴：进 PKGBUILD `optdepends`，
  不占硬依赖；greeter 这类仅声明单元 = 装包 + hooks + 落账，无生活区）；
- 退役键 `deploy` / `detect`（供给面）、`runtime` / `merge`（杀词并轨）
  出现即解析报错。
**zed / mango / greeter / fcitx5-rime 双轴共存**：既有配置目录又声明可选，
两个事实同时为真。例外字段照旧只写差异：

```toml
# plugins/fcitx5-rime/manifest.toml — KM3 起皮肤入插件，配置整文件化
schemaVersion = 1
id = "fcitx5-rime"
kinds = ["config"]
optional = true
packages = ["fcitx5", "fcitx5-gtk", "fcitx5-qt", "fcitx5-configtool", "fcitx5-rime"]
packages_aur = ["rime-ice-git"]
label = "Fcitx5 Rime"
category = "system"
preserve = ["conf/classicui.conf", "profile"]   # 用户层随行：部署不倒灌，off 入 Vault
post_install = "activate"       # → hooks/activate：皮肤落 ~/.local/share + rime patch
post_remove = "deactivate"      # → hooks/deactivate：撤皮肤 + 按 owned 标记回滚 rime patch

# plugins/greeter/manifest.toml — /etc + root + systemd 副作用全声明（仅声明单元）
schemaVersion = 1
id = "greeter"
kinds = ["config"]
morphology = "hook-only"
optional = true
packages = ["greetd"]
packages_aur = ["noctalia-greeter"]
label = "Noctalia Greeter"
category = "system"
post_install = "activate"
post_remove = "deactivate"

[privilege]
requires_root = true
system_paths = ["/etc/greetd/config.toml", "/etc/polkit-1/rules.d/50-noctalia-greeter.rules", "/var/lib/noctalia-greeter"]
```

`label` 直接进 gen-deps `optdepends` 标签（PKGBUILD 轴），插件详情视图
（`nyxuri list <plugin>`）展示 `label` 与 `category`。

## 发现规则

- `plugins/` 顶层**只认目录**——每个子目录即一个插件；散落文件不是插件（测试守卫顶层无散落文件）；
- 「只有 manifest + hooks/」的目录也是插件（greeter 形态仅声明单元，R0-2 步 5 起
  `deploy = false` 否决键已退役——目录内容即契约，多出的实文件即成为可部署插件）；
- `manifest.toml`、`__pycache__`、`hooks/` 是仓库元数据，永不落进 `~/.config`；
- id 由蓝图根前缀派生（不从目录名字面猜命名空间）：`plugins/<id>/` 出裸 id，
  `shell/plugins/<domain>/` 出 `shell.<domain>`；
- 第三方根 `~/.local/share/nyxuri/plugins/`（S1）：只认一级目录，目录名 = manifest
  id 全名（支持纯裸名如 `orbit-translate` 或 reverse-DNS，无前缀派生）；软链拒绝统一在扫描层，与 manifest 校验同一套
  检查。落位与生命周期语义见下节。
- 壳扫描协议（`shell/scripts/system/plugin-scan.sh` → `services/PluginScanProtocol.js`）：输出十六进制编码帧
  （`@@NYXURI-SCAN@@ 1 <role> <type> <dirHex> <keyHex> <bodyHex>`），manifest/i18n/源码原文永不作为分隔标记被解释；
  `role` 与每帧目录所属根严格校验（`firstparty` 记录只能来自 `firstPartyDir`）；`files` inventory 供运行时
  存在性/后缀/软链校验，第三方 `.qml`/`.js` 供 handler 静态校验。

## 第三方插件（S1 生命周期）

第三方插件不住仓库蓝图，物理落位数据域（H4）：`~/.local/share/nyxuri/plugins/<id>/`
（复制不软链，H8；`<id>` = manifest id 全名，官方保留 `shell.` 与 `nyxuri.` 前缀；第三方裸 id 不得与一方 Shell 域重名）。一个位置一份 manifest，两个注册表各取所需——引擎消费 config 类、
壳注册表消费插槽类（消费路由见身份字段 `kinds` 行）。

- **安装**：`nyxuri add <git-url[#subpath]|local-dir|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]`——支持独立仓、官方/自定义合集仓子路径（`#subpath` 或 `--path`）、指定分支（`--ref`）与已缓存仓库索引解析；clone 到 staging、校验（与加载同一套检查）、id 冲突与 **Host Contract** 冲突检查、平铺移入落位目录、来源记账。绝不执行包内代码、无 install hook、无 sudo。默认 off，`--enable` 顺带启用（动词契约见 [plugin-model](plugin-model.md) §5）。
- **仓库索引（`registry.toml`）**：插件仓库根目录首选 `registry.toml`（`schemaVersion = 1` + `[[plugins]]` 表：`id`、`label`/`name`、`kinds`、`source`（支持 `url#subpath`）、`author`、`description`（字符串或 `{zh, en}`）、`external`、`origin`、`target`、`category`、`tags`、`version`、`support`、`deprecated`；仓库内条目自动补充对应 `<subpath>/manifest.toml` 的 `category`/`support`）。同时兼容 `catalog.toml`（`[[plugin]]`），无索引文件时零配置回退扫描 `<repo>/manifest.toml`、平铺 `<repo>/<dir>/manifest.toml` 以及分类 `<repo>/plugins/<dir>/manifest.toml`、`shell/<dir>/manifest.toml`，自动跳过隐藏目录、`.git`、`.github`、软链与含 lifecycle hook 的不兼容插件。
- **来源真相**：状态顶层 `sources` 键 `{id: {url, ref, commit, added, subpath?}}`——与 `forms` 键同模式，不碰插件记录五字段冻结；目录里不藏 sidecar。合集仓安装的插件额外记录 `subpath`，`update` 仅计算该子目录 diff 并按整树校验/回滚。仓库订阅独立存放在顶层 `repos` 键（缓存位于 `data_dir/repos/<slug>/`），内置 `official` 预设默认关闭、不自动拉取、可禁用可删除可恢复。
- **移除**：`nyxuri remove <id>` = 停用 → 按文件归属记录精确撤回 → 非管辖区（用户自有、
  来源不明）内容时间戳备份。绝不整目录抹白。
- **更新**：`nyxuri update <id>` = diff 预览、拒绝非 fast-forward、校验失败（含 Host Contract 冲突）自动回退
  （咬合引擎快照重基线）。无参 `update` 仍是引擎自更新（参数分派裁决）。
- **文件归属记录**：PR #148 素材回植（文件归属与保护路径记录）支撑 remove 的精确撤回；
  启用中插件的文件归属本就住在状态 `files` 字段（快照口径），remove 复用同一记录。

## 边界（含声明式边界，原 declarative 页并入）

不放进 manifest 的（会让它膨胀成小语言）：doctor 检查项、i18n 键、post-install 钩子
以外的命令式副作用。这些是 `DOCTOR_SECTIONS` 列表 / `translations.toml` 的事。
`[[settings]]` 与 `[[actions]]` 的展示文案（title/description）是 i18n 键，
译文住 `commons/i18n/` 词典，manifest 只持键。

声明式与命令式的分界：仓库 `plugins/` = 期望状态，`~/.config` = 当前状态，
`atomic_replace_item` = 一致性比对器，Dunder = 增量保留，snapshot/rollback = 状态存取，
状态里的活动形态 = 显式期望——这半边是声明式。依赖安装、主题同步、
输入法重载是命令式副作用，由对应入口负责；安装可选软件只装包，不自动激活插件。
明确拒绝的规则清单（避免熵增）详见 [delayed-decisions](delayed-decisions.md)。
