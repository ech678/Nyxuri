# Plugin Model — 插件模型、内核架构与契约

> 本页是 Nyxuri 插件模型、内核架构、状态机与 Manifest Schema v2 的唯一权威契约；
> 运行时行为与单测以 `tests/test_plugin_model.py` 为准。

---

## 1. 物理空间三对偶与不变量

系统由三个物理隔离的空间与一条单向中轴连接，互不侵犯：

```
┌────────────────────────────────┐
│   空间 A：源码蓝图 (Blueprint)  │  只读，版本受控，平铺所有插件目录
│   路径：plugins/<plugin>/          │  （永不向此处写入运行时状态）
└───────────────┬────────────────┘
                │
                │  中轴：nyxuri.deploy.atomic
                │  （哈希比对、原子替换、模板渲染、Dunder/Preserve 继承）
                ▼
┌────────────────────────────────┐       停用归档 (Vault In)       ┌─────────────────────────────────┐
│   空间 B：实机生活区 (Living)   │ ──────────────────────────────► │   空间 C：状态与保险域 (State)   │
│   路径：~/.config/<target>/    │ ◄────────────────────────────── │   路径：~/.local/state/nyxuri/  │
│   （用户的日常桌面生活环境）    │       启用恢复 (Vault Out)      │   - state.json (运行时状态真相)    │
└────────────────────────────────┘                                 │   - vault/<plugin>/ (自定义备份)  │
                                                                   │   - backups/ (30 个滚动快照)    │
                                                                   └─────────────────────────────────┘
```

### 空间不变量
1. **源码绝对只读**：`plugins/` 永远是只读蓝图。严禁在源码树建软链接，严禁向源码树写状态（插件钩子注入 `PYTHONDONTWRITEBYTECODE=1`，钩子引引擎代码也不得落 `__pycache__`）。
2. **实机白纸洁癖**：未启用的插件在实机 `~/.config/<target>` 必须 100% 抹净，不留任何受管文件或幽灵残留。
3. **心血零丢失**：插件停用时，用户的自定义文件（`__custom__` 与 `preserve`）原样存入空间 C 的 `vault/<plugin>/`；实机还原纯白，心血在归档区有据可查。

---

## 2. 三词法定术语 (The 3 Canonical Primitives)

全库统一且仅承认以下三个词（vision §1 术语纪律，2026-10-31 架构重塑卷定案）：

| 术语 | 英文 | 本质定义 | 物理承载 | 行为边界 |
|---|---|---|---|---|
| **插件** | `Plugin` | 桌面上**一切可独立开关**的原子能力实体。 | `plugins/<plugin>/` 目录 | 拥有独立的生命周期与状态，可声明依赖、文件与形态。 |
| **引擎** | `Engine` | Nyxuri 常驻骨架，负责部署、状态、环境与终端交互（纯 Python 标库）。 | `nyxuri/{deploy, state, system, tui}` | **引擎不是插件**，不可插件化、不可开关，是承载一切的物理底座。 |
| **manifest** | `Manifest` | 插件的自描述规格书。全库统称 `manifest.toml`。 | `plugins/<plugin>/manifest.toml` | 纯声明式静态元数据，**全字段可选，无文件 = 全默认**。 |

「源（Source）」概念已随 R0-2 删除——git URL 即源（S1 落地时兑现），引擎不设供给方抽象。

### 严正排除项
* **系统软件包（pacman / AUR / Flatpak 包）**：不是插件！它们只是插件声明书里写的 `packages` / `packages_aur` / `packages_flatpak`（`dependencies` 是插件之间的依赖，见 [manifest-schema](manifest-schema.md)）。
* **仅声明单元（declaration-only，greeter 形态）**：是插件！`greeter` 这类
  「只声明副作用、无生活区」的可选单元（optional + packages + hooks + [privilege]，
  磁盘上只有 manifest 与 hooks/）；`on` = 装包 + hooks + 落状态，`off` = 纯落状态，
  doctor 恒 `Synced`。R0-2 的 packages-only 供给面（`deploy = false` × 18 个推荐软件
  插件 + `deps apps` 菜单）已随 R0-2 步 5 处决：插件装包统一走 `nyxuri on <plugin>`
  部署单路径；退役键 `deploy` / `detect` 在 manifest 解析层即报错。

### 引擎分层契约（依赖方向冻结）

P4 架构下，引擎收敛至 `system/`、`state/`、`deploy/`、`host/`、`ops`、`tui/`、`cli` 的清晰分层（`system/` 供低层环境与工具，`state/` 只存状态，`deploy/` 管部署原语，`host/` 承载 shell/theme/doctor/快照/卸载与整装编排，`ops`/`tui`/`cli` 是上层表面）：**包级依赖 DAG 逐层向下冻结**（`system`→无、`state`→`system`、`deploy`→`system`/`state`、`host`→`system`/`state`/`deploy`、`ops`→`system`/`state`/`deploy`/`host`、`tui`/`cli` 依赖下方各层与 `ops`，`cli` 可懒加载 `tui`），**顶层与全 import（含函数内延迟 import、lazy export 与动态 import）图均无环**，由 `tests/test_architecture.py` 的 SCC 空门禁、包级 DAG 与函数内跨包 import 棘轮钉死；模块导入闭包保持最小，重编排经独立 ops/apply 模块而非反向 import。

```
engine（部署执行流：原子置换、快照收存与安全网）
 ├─► catalog   插件发现与依赖排序（Kahn 纯函数），消费 manifest；蓝图根经 deploy/roots.py 解析
 │             （`plugins/` → 裸 ID，`shell/plugins/` → `shell.` 前缀）
 ├─► manifest  manifest 闭词表与解析，只依赖 roots/env，不反向 import catalog
 └─► store     唯一读写 state.json 的模块（纯净状态域，纯标库 json）
```

* 禁止绕过 store 直写 state.json；蓝图扫描以 `catalog`/`manifest` 为主入口，合成器注册（`system/compositors.py`）、
  repo 索引（`deploy/repos.py`）与 `host/doctor.py` 的只读诊断是显式例外；
* `deploy/roots.py` 是路径/保留前缀策略 leaf（不 import manifest/catalog/state）；`state.store` 导入闭包只含
  `system.env`/`system.i18n`，`deploy.manifest` 导入闭包不含 catalog/atomic/deploy/forms/host（由 `tests/test_architecture.py` 钉死）；
* `atomic` 由 engine 与 deploy 域内（forms/deploy）及 `host/backup.py` 回滚直接调用；Vault、事件通知、插件生命周期钩子
  （`post_install` / `post_remove`，执行插件目录内 `hooks/<名字>` 脚本，注入 `PYTHONDONTWRITEBYTECODE=1`）归 engine；
* `host/backup.py`、`host/uninstall.py` 是使用 deploy 原语的应用层操作（位于 host 域，允许 import system/state/deploy）；
  `host/doctor.py`、`host/shell.py`、`host/theme.py` 是高层桌面编排（`theme` 的 shell 路径 helper 住 `host/shell_paths.py`），
  `host/workflows.py` 承载 install/update 整装编排与组件选择；
* `deploy/apply.py`（原子部署阶段与 merge）被 `engine` 与 `deploy.deploy` 共同消费；`deploy/source_utils.py` 是 deploy/tui 共用的 git/id/subpath leaf（含 `git_output`）；`deploy/host_contract.py` 是第三方 Host Contract 纯策略 leaf（与 `shell/services/PluginHostContract.js` parity）；`nyxuri/ops.py` 是 CLI/TUI 共用的服务层（`audit_report`、shell 快照/切换/重启、缺失依赖检查与安装、`audit_lines`/`shell_status_lines` 纯行格式化；无 `print`/`sys.exit`/参数解析），CLI 的打印助手与参数解析在 `cli.py`，TUI 直接消费 `ops` 而不引用 CLI handler；
* doctor 三态状态校验（`audit_plugins`：`Synced` / `Drifted` / `Ghost`）是只读能力，
  收敛在 engine（受管文件元数据知识只此一家）。

---

## 3. 正交模型与状态机 (Orthogonal State Machine)

插件与形态各管各的，两轴严格垂直正交（形态由 `use` 动词承载，R0-2 杀词并轨）：
* **开关状态（横轴，存在性）**：用不用该软件？（`enabled` ↔ `disabled`）
* **外观形态（纵轴，呈现参数）**：软件长什么样？（整型形态 + 槽位轴，见 [forms](forms.md)）

```
                [ Disabled ] (停用态：实机无文件，自定义配置收存)
                     │
           on / enable       off / disable
         (预检清单与安装)   (归档抹净还原白纸)
                     ▼
                [ Enabled ]  (启用态：实机存在配置，服务活跃)
                     │
                     └── 内部形态切换：use（不改变 Enabled 状态）
```

### 插件状态机规则
1. **启用动作 (`on` / `enable`)**：
   - 依赖解析器遍历依赖链：若下游依赖未启用，一同列入启用预检清单；
   - 检查外部包：若缺少 pacman/AUR 包，调用 `nyxuri.system.pkg` 提示安装；
   - 从 `vault/<plugin>/` 捞回自定义文件与最新蓝图合并（捞回即消费：归档移入实机后
     Vault 清空，用户已删除的自定义不会被下次启用复活）；
   - 原子置换进 `~/.config/<target>` 并完成模板渲染；
   - 状态经 store 写入 `state.json`，随后发出一次 `plugin-changed` 事件（见 §6，尽力而为，无订阅者即 no-op）；
2. **停用动作 (`off` / `disable`)**：
   - 反向依赖检查：若有其他已启用插件依赖它且未带 `--cascade`，强行阻断并报警；
   - 将 `~/.config/<target>` 中的 `__custom__` 与 `preserve` 文件原子移入 `vault/<plugin>/`；
   - 彻底删除受管文件，空目录删除，实机恢复纯白；非受管的外来文件不吞——
     幸存并在报告中列明（doctor 记 `Ghost`），绝不背地里吃掉用户文件；
   - 状态经 store 写入 `state.json`；
   - 真诚报告交底：明确告知配置已归档，二进制包保留在系统（不背着用户 sudo 卸包）；
   - 发出同一 `plugin-changed` 事件，Shell 据此摘除挂件。

### 状态记录形状（KM0 冻结）

`state.json` 中每条插件记录只含五个字段。状态校验与 doctor 全部建立在其上，实现不得私加：

| 字段 | 类型 | 含义 |
|---|---|---|
| `state` | `enabled` / `disabled` | 开关轴唯一状态 |
| `form` | `string` | 整型形态轴当前选择（R0-2 由 `preset` 改名迁移） |
| `files` | `map<相对路径, sha256>` | 受管文件哈希快照，`Drifted` 判定依据 |
| `vault` | `路径?` | 停用时自定义文件的归档位置；有归档物才落路径（R0-2 修订：`use`-only 记录为 null） |
| `updated` | `ISO 时间戳` | 最近一次状态更新时间 |

插件记录统一挂在 `state.json` 顶层的 `plugins` 键下，以插件 ID 为键；`updated` 为带时区的
ISO 8601 时间戳。插件记录的读写只经 `nyxuri.state.store`，任何模块不得绕过。

`files` 快照口径（KM2 落地，KM3 扩展，#139 收敛）：只记**引擎铺设的模板产物**——
`__custom__` 与 manifest `preserve` 文件属用户心血，不入快照、不参与 `Drifted` 判定；
`preserve_values` 目标文件计入；symlink 记 `link:<目标>`；`post_install` 钩子在快照**之前**
运行，钩子落进插件自身生活区的产物自动入快照、`off` 走正常抹白（钩子落生活区外的产物由
`post_remove` 自清，见 [manifest-schema](manifest-schema.md) 钩子契约）。

**carry 不变式（#139）**：部署时按基线判定搬入的用户文件（改动文件与自放文件）**永不入受管记录**
——若计入受管，下次部署会把它当作"引擎铺设过且未被动过"的文件用新模板覆盖，导致自吞用户数据。
推论：所有权只经 `on`（收编）增长，`update` 永不把新路径登记为受管。`update`/install 在
部署 + 钩子重放之后经 `resnapshot_plugins` 重登记受启用插件（搬入文件剔除），使受管快照始终
等于"引擎上次铺设的内容"；`on` 的快照同样剔除搬入文件。doctor 状态校验按受管条目逐文件
比对（缺文件、内容漂移各自成立），搬入的用户文件不构成 Drifted 噪音。
领地按受管基线划：基线里有、用户没动过、这次 payload 不再含的路径（钩子产物）随 swap
退场、由钩子重放重铺、resnapshot 重新登记——KM3「产物受管、off 抹白」在 carry 下
依然成立，且不进搬运报告。`__pycache__`/`*.pyc` 两侧 walk 剪除，永不搬入或报告。

停用时无受管快照（`files` 空：从未经状态开关，或停用后再现内容）的插件按**蓝图具名**
撤回——引擎 payload 文件回收，其余内容原地幸存并报 `foreign-left`（#139：v3 时代
未登记的实机目录不得被 `off` 整域吞掉）；单文件插件（`target=`）无 Vault 进出，
其唯一实机文件若不在受管快照内同样幸存并上报。

**merge 插件（KM3.5，共享生活区）**：manifest 声明 `merge = true` + `~/` 前缀
或 `xdg:<KIND>/…` 的 `target`（如壁纸落 `xdg:PICTURES/Wallpapers`，解析为
XDG 图片目录下的 `Wallpapers`，与 Noctalia、壁纸选择器、doctor 同源）
即声明「生活区是共享空间」——
`on` 走 no-clobber 增量合流（已存在的文件永不覆盖、永不删除），快照只记部署实际
落下的文件；`off` 只撤回快照文件，pack、用户自有壁纸等外来内容原地幸存并在报告
列明（`foreign-left`），目录本身只在清空后消失；doctor 对停用 merge 插件的
Ghost 判据 = 蓝图具名文件残留，共享目录因外来内容存在不构成 Ghost。merge 插件
同样无 Vault 进出、不支持形态轴。

---

## 4. Manifest Schema v2 极简规范

坚持**约定优于配置（Zero-Config by Default）**：
* 插件名称 = 目录名；
* 部署目标 = `~/.config/<目录名>`（除非显式指定 `target`）；
* 系统包名 = `[<目录名>]`（除非显式指定 `packages`）；
* **无 `manifest.toml` = 100% 采用全默认**（如 `kitty/` 目录不需要任何 TOML 文件）。

### 差异化字段范式（只写例外）

```toml
# 目标路径例外（如单文件目标）
target = "starship.toml"

# 系统包名例外（如带连字符或特殊命名）
packages = ["mission-center"]
packages_aur = ["brave-bin"]
packages_flatpak = ["com.qq.QQ"]

# 依赖的其他 Nyxuri 插件
dependencies = []

# 跨部署保留文件与可执行脚本权限
preserve = ["monitor.kdl"]
chmod = ["scripts/*.sh"]

# 形态轴（整型轴旋钮 + 槽位轴声明，R0-2 并轨单节）
[forms]
reload = ["niri", "msg", "action", "reload-config"]

[forms.effects]
target = "effects_normal.kdl"
source_dir = "effects"
default = "default"

# 特权声明（涉及 /etc 修改）
[privilege]
requires_root = false
system_paths = []
```

### 声明边界

manifest 只声明上述字段，不追求覆盖一切。插件的外部副作用走**插件本地钩子**：
`post_install` / `post_remove` 指向 `plugins/<plugin>/hooks/<名字>` 可执行脚本，
由 transaction 执行（KM3 契约，`<module>:<function>` 旧形态已随 `nyxuri/modules/`
退役；详见 [manifest-schema](manifest-schema.md) 钩子契约）。systemd 服务启停等
跨系统声明字段仍暂不进 manifest：属插件内部行为，出现真实需求再议（登记于
[delayed-decisions](delayed-decisions.md)）。完整字段参考（含 `label` / `category` / `optional` / `preserve_values` 等展示与包元数据字段）见 [manifest-schema](manifest-schema.md)。

---

## 5. 生命周期动词（终态八条）

命令行动词终态八条：`list` / `on` / `off` / `use` / `add` / `remove` / `update` / `doctor`。
`on` / `off` 另有语义等价长动词（`enable` / `disable`）。不设更短的缩写别名——动词
已经够短，别名只是要供养的表面：

```bash
# 1. 查看全景清单或单个详情
nyxuri list [plugin]

# 2. 开启插件（支持指定形态）
nyxuri on <plugin> [--form <f>]       # 等价: enable

# 3. 关闭插件（默认拒绝级联，显式 --cascade 才级联关闭下游依赖）
nyxuri off <plugin> [--cascade]       # 等价: disable

# 4. 形态轴切换（整型轴 + 槽位轴，机制见 forms.md）
nyxuri use <plugin> [list|<name>|save <name>|...]

# 5. 安装第三方插件（独立仓 git URL、合集仓 #subpath/--path、本地目录或已缓存仓库 <repo>/<plugin>）
nyxuri add <git-url[#subpath]|local-dir|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]

# 6. 移除第三方插件（停用 → 按所有权账本撤回 → 非管辖区时间戳备份）
nyxuri remove <plugin>

# 7. 更新第三方插件（diff 预览、拒绝非 fast-forward、校验失败自动回退；支持 --check / --all）
nyxuri update <plugin>                # 无参 update = 引擎自更新（参数分派，撞名裁决 S1-0）

# 8. 对账检查（实机文件 vs 账本三态审计）
nyxuri doctor [plugin]

# 9. 插件仓库管理（分组动词：list / add / edit / remove / enable / disable / refresh / browse）
nyxuri repo <subcommand> ...
```

安装语义（S1 契约）：`add` 绝不执行包内代码、无 install hook、无 sudo——clone 到
staging、校验（与加载同一套检查）、id 冲突检查、落位第三方根
`~/.local/share/nyxuri/plugins/<id>/`、来源记账（账本顶层 `sources` 键），默认
off（`--enable` 顺带启用）。`remove` 撤回只认所有权记录；非管辖区（用户自有、
来源不明）内容时间戳备份，绝不抹白。第三方落位、id 规则（简洁裸名或 reverse-DNS）与禁软链词表见
[manifest-schema](manifest-schema.md) 第三方章。

仓库订阅语义：插件仓库配置保存在账本顶层 `repos` 键（与记录已装插件来源的 `sources`
键相互独立），镜像缓存位于 `~/.local/share/nyxuri/repos/<slug>/`（避开 standalone
模式下 `env.cache_dir == env.repo_dir` 的冲突），采用 `flock` 并发锁与 5 分钟 TTL 戳；
仓库刷新只更新镜像缓存，不触碰已装插件，移除仓库也不删除已装插件。内置官方社区仓库
`official`（`https://github.com/ech678/nyxuri-plugins`）仅作为**可选预设**（默认禁用、
不自动拉取、可禁用、可编辑、可删除；删除后记 `official_repo_removed = true` 防复活，
可经 `nyxuri repo add official` 或 UI 按钮恢复）。

---

## 6. Shell 内部插件化与协同契约 (Shell Pluginization & Coordination)

> **层次边界（KM4 已兑现）**：内核只关心本节三件事——同一账本、单一事件通道、
> 点分 ID。插槽分类学与微内核宿主实现细节已迁归 [Shell 契约](../shell/AGENTS.md)。
>
> **设计初衷**：当前 Shell 中有不少借用的过渡组件，后续可能重写。微内核与几何插槽把组件和宿主隔开：
> 插件间零静态/动态互载，共享能力上收 `services/`/`commons/`/`ui/`；替换一个组件不需要改动其他模块。
> 运行期跨域协调走 `ActionGateway`（`[[actions]]`/`registerIntentHandler`），宿主按名规则仅保留 lock/compositor/island 三条白名单（见 [extending](shell/extending.md)）。
> 第三方扩展由数据面声明：`bar-widget` 插件（`[barWidget]` 或 `[[barWidgets]]` 多 widget/singleton）经 `BarWidgetRegistry` 装载（`file://`、可用性过滤、配置 orphan 保留），`kinds=["sidebar"]` + `[sidebar]`/`[[sidebars]]` 经 `SidebarPolicy` 扩展角色并入 `SidebarHostWindow`（一插件可贡献多个面板），`category="compositor"` 插件经 `[compositor].session` 规则由 `CompositorSession` 选中，`kinds=["service"]` 可按 `[service]` 健康契约受 `ServiceHealth` 监督，`[[tools]]` 声明工具动作经 `nyxuri/host/tools.py` 唯一 resolver 解析；`dependencies` 安装期校验且 Shell 运行期按依赖拓扑排序并等待就绪；第三方与一方 `shell/plugins/**` QML/JS 源变更经 `plugin rescan` 热重载（宿主 QML 走开发期 restart 路径，见 [development](shell/development.md) §2.6）。第三方 settings/action/handler/widget/sidebar/依赖冲突由 Host Contract 在安装/更新与运行期拒绝（见 [manifest-schema](manifest-schema.md)）。

Nyxuri Shell 绝非特权单体，其内部亦彻底插件化（宿主侧契约见 Shell AGENTS）。
内核只冻结以下三条：

1. **单一状态源**：Shell 设置面板拨动开关仅派发 `nyxuri on/off shell.<domain>` 调用
   部署引擎；Shell 永远只是 `state.json` 在屏幕上的**只读投影**，不持有私有开关
   状态（Shell 私有开关字段已随 KM4 处决，见 §7）。
2. **单一事件通道**：状态更新后只发一次 `plugin-changed` 事件。这是抽象端口，不是
   引擎命令——当前唯一投递实现是 `quickshell ipc unit reload`，由外层注入
   （`nyxuri/host/shell.py`，CLI 入口 `wire()` 统一接线），引擎不
   import、不 subprocess quickshell；无订阅者时为 no-op（测试与无 Shell 环境
   零负担）。
3. **点分 ID 约定**：Shell 域插件以 `shell.<domain>` 命名（如 `nyxuri off
   shell.dock`），统一挂入 `state.json` 与生命周期动词管辖（§5 终态八条）。内核只认
   点分 ID 本身，
   不特判任何前缀。

**内核侧承载（KM4 落地，KM4.5 正名）**：Shell 插件物理住在 `shell/plugins/<domain>/`
（文件树表达架构；manifest 与代码同目录，目录即插件），registry 扫描 `manifest.toml` 并消费
`kinds` / `[entryPoints]` / `[[settings]]` / `[[actions]]` / 插件 `i18n/*.toml`；`state.json` 只存开关与形态。
registry 以**命名空间根**解析——`plugins/` 产裸 ID，`shell/plugins/` 产 `shell.` 前缀 ID，
前缀属于根不属于逐 ID 特判；manifest `id` 必须等于根前缀 + 目录名（账本键、Vault 路径、报告所见即 registry ID）。
Shell 运行态插件由 `kinds` 不含 `config` 表达（`runtime = true` 已退役）：无载荷、无生活区、无 Vault 进出，
`on`/`off` = 账本落记 + 一次事件，运行中的 Shell 据事件装载/卸载该域；`off` 永不触碰实机同名目录（无目标即无抹白），
doctor 恒 `Synced`。deploy/deps 的包世界（`discover_manifest_apps`）只扫 `plugins/`，Shell 插件对包体系不可见。
第三方裸 id 不得与一方 Shell 域冲突；`shell.`/`nyxuri.` 为保留前缀。

---

## 7. 深层防御

1. **包管理非对称**：`disable` 只撤回配置与桌面集成，绝不私自调用 sudo 卸载系统包，以避免打断和破坏系统依赖；结果在执行报告中如实写明。
2. **目录平铺**：全库 100% 目录平铺化，蓝图根 `plugins/` 下每个插件一个目录，不引入 sidecar 机制。
3. **Vault 纯文件平铺**：`~/.local/state/nyxuri/vault/<plugin>/` 保持目录镜像平铺，不建数据库，不打包压缩，用户肉眼直观可见。
4. **旧世界兼容层已清算**：已退役的旧路径、旧命令别名、旧品牌兼容层与迁移代码（KM1–KM5 / R0 各阶段）不再保留；历史迁移记录见 git 历史。当前实现不为已退出结构保留运行时兼容分支。
---

## 8. 路径与环境术语表（原 concept-glossary，KM3.5 并入）

路径在 `nyxuri/system/env.py` 的 `Environment` 定义：

| 术语 | 定义 | 实际路径 |
|---|---|---|
| `repo_dir` | 源码所在地（cache / clone / system 三选一，谁被跑谁赢） | `~/.cache/nyxuri` / clone 路径 / `/usr/share/nyxuri` |
| `config_dir` | 部署目标，恒定 | `~/.config` |
| `nyx_dir` | Nyxuri 自己的家：backups / 用户形态 / hooks | `~/.config/nyxuri` |
| `state_dir` | 运行时状态存储（`state.json`）与瞬态（lock + log） | `~/.local/state/nyxuri`（XDG_STATE_HOME） |
| `data_dir` | 第三方插件物理落位根（数据域，H4；复制不软链，H8） | `~/.local/share/nyxuri`（XDG_DATA_HOME）；插件住 `data_dir/plugins/<id>/` |
| `plugins_src` | 仓库插件蓝图源（原 `configs_src`） | `repo_dir/plugins` |
| `forms_dir` | 用户私有形态存储 | `nyx_dir/forms`（R0-2 从 `nyx_dir/presets` 一次性迁移） |
| 用户部署钩子 | 用户自定义部署后置钩子脚本（无 `Environment` 属性，调用方取 `nyx_dir/hooks`） | `nyx_dir/hooks` |

边界规则：Nyxuri 元数据**只许在 `~/.config/nyxuri/`**，不许往 `~/.config/<plugin>/`
里塞 Nyxuri 自己的东西（`__custom__` 是约定保留名，属插件配置的一部分；`manifest.toml`
是仓库元数据，部署时被跳过）。`~/.config/nyxuri/` 放用户数据（backups、forms）；
`~/.local/state/nyxuri/` 放运行时账本与瞬态（lock、log）。第三方插件是数据不是配置
（H4），住 `data_dir/plugins/`；来源（url / commit / added）记账本顶层 `sources`
键——账本仍是唯一真相，不在插件目录里藏 sidecar。不混用。
