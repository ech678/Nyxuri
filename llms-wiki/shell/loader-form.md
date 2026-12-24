# Loader 装载形态（S0-0 spike 定案）

> 本页是 Shell 插件/单元 QML 装载形态的契约权威：Quickshell qs-import 静态扫描闭包
> 缺陷的根因、注册表装载形态定案、落选方案与重估触发条件。行为细节以源码与
> 本页记录的行为证据为准（复跑探针脚本已随零包袱清理移除）；阶段状态见
> [ROADMAP](../../ROADMAP.md)。

## 装载形态定案（S0-0，2026-10-31）

**注册表装载形态 = file:// URL 装载**（即 Omarchy 4 `entryPointUrl` 形态）：

1. 插件入口一律按**绝对 `file://` URL** 装载（`Loader.source` / `Qt.createComponent`）。
   禁用相对路径 source——它被 qs: URL 拦截器接管，落入缺陷区（见根因）。
   第三方 `bar-widget` 贡献的组件与 options 页同样走绝对 `file://`：URL 由 `PluginRegistry`
   校验/生成，`services/BarWidgetRegistry.qml` 提供，bar 宿主不拼接插件相对路径。
2. 插件内部组件互访用**同目录隐式类型 + 相对目录 import**（`import "tools"`）；
   **不得**用 `import qs.<自有模块根>` 引用自己或自己的子目录；插件间零静态 import 与零动态装载
   （`Qt.resolvedUrl`/`Loader.source` 指向他域由 ARCH002 拒绝），共享能力放 `services/`、`commons/`、`ui/`。
   **单例例外**：`pragma Singleton` 文件靠目录内 `qmldir` 的 `singleton` 登记
   才是真单例——隐式/相对解析没登记的 Singleton 文件只会拿到空壳类型对象
   （全部方法调用死于 `TypeError: ... is not a function`，见「单例登记」节）。
   qmldir 的唯一职责就是单例登记表，普通类型不列、继续隐式解析。
3. `import qs.*` 模块 import 只指向启动扫描闭包内的共享层（`commons/` `ui/`
   `services/`）——这些目录由 `shell.qml` 顶层 import 保证 qmldir 合成。第三方
   bar widget / options 页只能 import 共享层，不得 import `qs.plugins.bar.*`。
4. SlotHost 静态预热名单是本缺陷的补丁：S0-1 机械迁移期间保留（现状机制等价），
   S0-2 运行时注册表落地后随四件套一并退役（届时「新增插件 = 加目录 + manifest +
   代码，零宿主改动」不再受静态名单牵制）。
5. config root 之外的插件（S1 第三方 `~/.local/share/nyxuri/plugins/<id>/`）与
   root 内插件同形态，实测同为 20/20——S1 接入清单的装载面由本定案覆盖。
   S1-3 对抗探针补全池覆盖面：`qs.commons` / `qs.commons.i18n` / `qs.services` /
   `qs.services.cards` / `qs.ui` 池 import 从树外 file:// 解析，ui 原子类型实例化成功
   （共享层 qmldir 合成由 shell.qml 顶层 import 保证，与装载来源无关）。

## 单例登记（S0-2 实机教训，2026-11-01）

`pragma Singleton` 文件在三种解析形态下行为不同（最小复现：
`qs -p` + file:// 装载探针，沙箱 XDG）：

| 引用形态 | 无 qmldir | 有 qmldir `singleton` 登记 |
| --- | --- | --- |
| `import qs.<module>`（合成 qmldir） | ✓ 真单例（合成器代写 singleton 行） | —（模块面已退役） |
| 同目录隐式类型 | ✗ 空壳（类型对象，方法全丢） | ✓ 真单例 |
| `import "相对目录"` | ✗ 空壳 | ✓ 真单例 |

S0-2 预热退役当天实机症状：launcher / settings（及 sidebars 局部）全部
插件单例调用报 `Property 'x' of object Y is not a function`——同目录隐式
引用拿到的是未登记的类型对象。修复 = 插件目录补 `qmldir` 单例登记表；
当前（2026-12）共 9 个 `qmldir` / 15 条 `singleton`（S0-2 当日 13 目录 / 23 条为历史快照）。
契约由 `tests/shell/plugins/test_plugin_manifests.py:TestSingletonRegistration`
焊接（双向：pragma Singleton 必登记、登记必真单例、qmldir 只许单例行），范围是
`shell/plugins/**`；`services/`、`commons/`、`ui/` 的单例由 `shell.qml` 顶层 import 合成，
不手写 `qmldir` 类型清单。
S1 第三方插件自带其目录的 qmldir 即同形态成立。

## 根因（源码 + 行为双证）

Quickshell 的 `qs.` 模块 import 不是真模块系统，而是「启动时静态扫描合成 qmldir」：

- `src/core/rootwrapper.cpp:60-61`：每次启动仅 `QmlScanner(rootPath).scanQmlRoot(shell.qml)` 一次。
- `src/core/scan.cpp`：扫描器只解析**文件头 import 语句**（`qs.` 与相对引号 import）
  递归目录，为闭包内目录合成 `qmldir`，经 `fileIntercepts` 网络拦截注入。
  `Loader { source: ... }` 的 URL 不是 import，不进闭包。
- `src/core/qsintercept.cpp`：`qs:` scheme URL 由拦截器处理，非 `@/qs/` 路径被黑洞。
  Loader 相对路径 source 解析为 `qs:` URL——该 scheme 下的组件连同目录隐式类型
  与相对 import 都不可用；`file://` URL 不经拦截，行为正常。
- config root 之外的目录不参与 qmldir 合成（scanner 明确警告
  "outside of the config folder"）——第三方插件只能走 file:// 形态。

行为证据（`--case baseline --scanner-log`，Quickshell 0.3.2）：scanner 仅合成
`.../baseline` 与 `.../baseline/commons` 两个 qmldir，`plugins/*` 全部缺席，随后
`module "qs.plugins.alpha" is not installed`、组件 compiled empty。qmldir 合成集合
与动态装载面的差集 = 缺陷面。

**旧描述修正**：`shell/AGENTS.md` 约束①记录的「不确定地整单元暴毙 / run-to-run
shifting failure sets」不准确——清缓存冷启动下失败是**确定性**的（baseline 0/20）；
游移来自 QML 磁盘缓存与该缺陷的交互。对策（SlotHost 预热、nyxuri-shell 按源码内容和 qs identity 隔离缓存
qmlcache）独立成立。源码内容不变时可复用编译产物；源内容变化会切换缓存身份，继续有效至 S0-2。

## 形态矩阵（2026-10-31，每格 20 次清缓存冷启动）

| case | 形态 | release 0.3.2 | master 9b0f339 |
| --- | --- | --- | --- |
| baseline | Loader 相对路径（qs: URL）+ 自有模块 import | 0/20 | 0/20 |
| warmup | 同 baseline + shell.qml 静态预热 import | 20/20 | 20/20 |
| url-relative | qs: URL + 相对 import / 隐式类型 | 0/20 | 0/20 |
| url-file | **file:// URL + 相对 import / 隐式类型** | **20/20** | **20/20** |
| external | **root 外 file:// URL（S1 第三方形态）** | **20/20** | **20/20** |
| prewarm | baseline + 启动期 Qt.createComponent 预热 | 0/20 | 0/20 |

master = 2026-10-22 上游最新（本地构建，未动系统包）。

**落选方案**：

- **升级 Quickshell**（ROADMAP 二选一的「升级」支）：master 9b0f339 与 release
  逐格同行为，缺陷未修；且 S1 root 外场景无论如何受限。升级不作为解法。
- **启动期 `Qt.createComponent` 预热**（B'）：0/20——运行时预编译同样不在启动
  扫描闭包内，救不回模块 import。不要反复提出。

## 重估触发条件

原复跑探针 `shell/scripts/dev/spike-loader-registry.py` 已随零包袱清理移除；
重估时需临时重建同形态探针（沙箱 XDG、不触真实 `~/.config`）。

触发条件：quickshell 升级（> 0.3.2）时重跑六形态矩阵。若 baseline /
url-relative 转绿可重议简化装载形态，但无需回退本定案——file:// 形态不受该修复
影响，且对 S1 root 外插件仍是唯一形态。
