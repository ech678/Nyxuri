# Overview — 一页仓库地图

> Nyxuri 是精选桌面配置的原子部署引擎，收敛为「桌面插件引擎」：
> 插件（plugins/）× 执行与状态（deploy/ · state/ · system/ · host/）× 插件界面（动词面 + TUI 面板）。
> 本页是文件树与分层的一页地图；插件模型契约见 [plugin-model](plugin-model.md)。

## 精神

三条原则（详见 [vision](vision.md)）：**秩序**（每层职责明确）、**做减法**
（一个机制能覆盖两处就用一个）、**无熵**（零 pip 依赖，纯标库，3.11+ 因 tomllib）。

## 仓库地图（P4）

```
Nyxuri/
├─ nyxuri/            引擎（分工正交的目录）
│   ├─ deploy/        部署与蓝图：atomic（原子置换+Dunder）· apply（部署阶段/merge）· catalog（蓝图发现与依赖排序）·
│   │                 engine（部署执行流与安全网）· forms（形态机制）· host_contract（第三方 Host Contract）·
│   │                 manifest · roots（蓝图根/保留前缀 leaf）· source_utils（git/id leaf）· templates · sources · deploy
│   ├─ host/          桌面宿主编排：doctor（体检诊断）· shell（切壳网关）· shell_paths（shell 路径 leaf）·
│   │                 theme（深浅主题）· backup（快照）· uninstall（清理）· workflows（install/update 整装编排 +
│   │                 组件选择）· plugin_packages（manifest 感知的装包适配）· tools（[[tools]] 工具动作 resolver）
│   ├─ state/         状态存储：store（state.json 状态存储）
│   ├─ system/        系统与桌面集成：env（环境+进程锁+日志）· constants（身份/调色板 leaf）· i18n（双语引擎）·
│   │                 pkg（包管理器与依赖检测）· net（网络下载与仓库更新）·
│   │                 compositors（合成器契约）· shell_config（只读配置读取）· clean（缓存清理，无 import 期副作用）· ask（提问 seam：引擎只问，表面作答；
│   │                 无面板时选择给默认值、y/n 走 readline）· steps/width（报告与排版）
│   ├─ tui/           Textual 交互面板（软依赖 python-textual；app.py 只留 NyxuriApp，screens.py 承载界面/模态，flows/ 承载动作；行式提示基座在 system/ask.py）
│   ├─ ops.py         CLI/TUI 共用的服务层：审计报告 · shell 快照/切换/重启 · 依赖检查与安装 ·
│   │                 纯行格式化（audit_lines / shell_status_lines）
│   │                 （无 print/sys.exit/参数解析；CLI 打印共享行，TUI 捕获同一批行）
│   ├─ scripts/       网关脚本（session-shell.sh / shell-action.sh / action-tools.sh）
│   └─ cli.py · translations.toml（双语文案）· launcher.sh
├─ plugins/           蓝图 · 14 目录 = 14 真插件（含 umbriel；wallpapers/theme 为 merge 共享生活区）
├─ shell/             自研 Quickshell 桌面（契约见 shell/AGENTS.md；`shell/plugins/` 为
│                     shell 命名空间蓝图，14 个 runtime 插件 = 12 功能插件 + niri/umbriel 驱动）
├─ tests/             契约测试：deploy/ system/ packaging/ plugins/{orbit,wallpaper_picker}/
│                     state/ shell/ tui/ + 顶层契约测试（含 test_architecture.py 零环/闭包门禁）
├─ packaging/         AUR PKGBUILD + gen-deps.py（单包全量：引擎+插件+Shell；
│                     depends=引擎运行时，optdepends 自动汇聚）+ .install 提示
├─ llms-wiki/ humans-wiki/
└─ install.sh         一次性引导（KM5：无参数透传；常驻入口 = nyxuri/launcher.sh）
```

各目录分工：deploy 管文件置换与部署执行；state 管状态记录；host 管桌面宿主、快照/卸载与整装流程编排；
system 管进程环境、包供给、双语、合成器与配置读取；tui 管终端交互（行式提示基座在 system/ask.py）；
ops 是 CLI/TUI 共用的服务边界（CLI 只做路由、参数解析与渲染，TUI 只做交互与输出捕获）；
data 存引擎静态数据；packaging 是开发者工具不进运行时。
常用推荐软件供给面（18 个仅包声明插件 → `deps apps` 菜单）已随 R0-2 步 5 处决：
插件装包统一走 `nyxuri on <plugin>`。

## 分层、DI 与缓存重置

Python 引擎按 `system → state → deploy → host → ops → tui/cli` 单向依赖，由
`tests/test_architecture.py` 的包级 DAG、全 import（含函数内延迟 import）SCC 空与函数内 import
棘轮钉死。`nyxuri/ops.py` 只返回结构化结果/布尔/`(ok, message)`/纯文本行，不打印、不退出、不解析 CLI 参数；
CLI 的 `_cmd_shell` / `_cmd_doctor` / `_print_audit` / `_print_shell_status` / `exit_usage` 等处理器集中在
`nyxuri/cli.py`，其中两个打印助手只输出 `ops.audit_lines` / `ops.shell_status_lines` 的共享行；TUI 的
shell/doctor 流程直接消费同一批行，不引用 CLI 私有 handler。

公共测试/注入 seam：环境用 `env.reset_environment()` / `set_environment()` / `environment_context()`；
`discover_manifest_apps(root=...)`、`discover_deployable_apps(root=...)`、`discover_optional_apps(root=...)`
与 `discover_compositors(root=...)` 支持显式根注入；缓存重置用 `manifest.clear_manifest_cache()`、
`deploy.clear_config_items_cache()`、`COMPOSITORS.reset()` / `COMPOSITORS.refresh()`；
`engine.get_event_sink()` / `reset_event_sink()` 公开读取与清空事件端口；
`system/clean.py` 的 `HOME` 延迟读取并提供 `reset_state()`；`system/i18n.py` 提供 `reset_language()`。
`tests/utils.py:TempEnv` 只调用这些公开 reset API，不直接写模块私有缓存。

## 三个概念（用户面）

```
默认 config  ←  官方/用户形态  ←  __custom__ 文件
（最低）         （中）            （最高，永远赢）
```

- **Configs**：`plugins/<plugin>/` ship 的默认配置，`nyxuri on <plugin>` 原子部署到实机。
- **Forms**：插件的形态变体（整型形态 + 槽位轴；官方住 `plugins/<plugin>/__forms__/`，
  用户住 `~/.config/nyxuri/forms/`），机制见 [forms](forms.md)。
- **Customs**：`__custom__` 文件跨更新、跨形态切换保留，见 [file-preservation](file-preservation.md)。

## 生命周期动词与新旧命令的分界

`list / on / off / use / doctor` 是已落地的插件动词面（语义等价长动词
enable/disable），任何开关只走 `engine` 一条部署管线记录状态 (`state.json`)；`add / remove /
update`（第三方生命周期）随 S1 落地，契约已定稿（[plugin-model](plugin-model.md)
§5 终态八条）。install/update（引擎自更新）/theme 等是现行保留的领域动词；
已处决命令见 [operation-map](operation-map.md) 文末。

## 运行时拓扑速览

- **会话启动**：niri `spawn-at-startup` → `session-shell.sh`（读 state.json 的
  `active_shell` 路由 Noctalia / 自研 Shell）+ fcitx5 + 护眼同步。
- **动作网关**：快捷键 → `shell-action.sh`（launcher/session/settings/clipboard/
  lock/wallpaper-random/super-down/super-up 等标准动作）→ Noctalia IPC 或自研 Shell；
  `radial-launcher`/`translate`/`wallpaper-picker` 经共享 resolver（`nyxuri/host/tools.py`、
  `nyxuri tool`）优先命中 manifest `[[tools]]` 声明，legacy 目录名扫描仅作兼容回退；
  星环启动器 / 壁纸选择器由 `plugins/noctalia/manifest.toml` 声明（`plugins/noctalia/tools/`
  一次性进程）；划词翻译已外迁上游（S1 起经 `nyxuri add` 以第三方插件回归）。
- **主题调度**：`nyxuri theme` 单一实现——gsettings（portal→GTK4/Brave）、
  settings.ini、Noctalia IPC、Kitty SIGUSR1 四路同步，flock 排他。
- **Shell 事件**：状态记录后发一次 `plugin-changed` 事件（`quickshell ipc unit reload`，
  外层注入，内核不认识投递实现），见 [plugin-model](plugin-model.md) §6。

## 真值分工

运行行为以源码（`nyxuri/` + `plugins/` + `shell/`）与契约测试（`tests/`）为准；
架构契约以本 wiki 为准；阶段状态只在 [ROADMAP](../ROADMAP.md)；历史见 Git 与
CHANGELOG。文档体系自身的规则见 [docs-charter](docs-charter.md)。
