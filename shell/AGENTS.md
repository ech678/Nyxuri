# Nyxuri Shell 开发约定

> 适用于 `shell/`，继承仓库根 [AGENTS.md](../AGENTS.md)。产品名 **Nyxuri Shell**，程序/配置标识 **nyxuri-shell**。
> 运行行为以源码与行为测试为准；阶段与验收以根 [ROADMAP.md](../ROADMAP.md) 为准。

## 设计精神与红线

极简是秩序：几何精度、对齐规整、砍掉不必要的东西。核心质量不将就，依赖、后台与配置清楚可控。
扩展性由真实功能证明——先做通一个域，再用第二个域检验边界，不提前造通用框架。

1. **完整母体上动刀与物理整抄（Fork & Trim）**：在现有树内改造，保留 QML 上下文与绑定。引入上游参考树能力（插件注册表、控件套件等）时，**必须先全量物理 `cp` 原件建立基线，再定向剪裁适配**；严禁从零手写残卷冒充整抄。
2. **冷启动隔离与按需加载**：重型附加功能不进冷启动、不驻留后台；`visible: false` 不算隔离。Cava、歌词等仅在消费者可见且活跃时实例化，停用即释放。
3. **视觉守护**：删依赖/删字体不换来裁切、错位、图标缺失或简陋占位；保留资产来源与许可证。
4. **原版 Niri 基线**：支持官方原版 Niri，不要求魔改合成器。工作区、窗口、输出对接标准 IPC；高级扩展逐项核实、按能力降级，不盲删也不全量绑定。
5. **语言按必要性选择**：界面与普通逻辑用 QML/JS；新增 C++ 须说明能力缺口或实测性能理由。
6. **干净可控**：普通验证不装依赖、不改真实配置、不起持久服务、不执行上游安装器。无消费者且无保留理由的死代码核实后删除。

## 纯正五层架构

运行代码严格保持 5 层（`shell.qml` 宿主根、`commons/`、`ui/`、`services/`、`plugins/`）：

- **`shell.qml`**：**微内核宿主**骨架。托管数据驱动 `SlotHost`（`Repeater` + `Loader`）、环境感知、核心 IPC 端点、全局快捷键意图与生命周期协调；业务执行归明确 backend。
- **`services/`**：单例（`ActionGateway`、`Paths`、`WidgetState`）、域服务与配置存储（`ThemeService`、`NotificationService`、`PersonalizationConfig`、`UiPreferences` 等）、宿主能力面（`HotCorners`、`FilePickerWindow`、`IdleInhibitorSurface`）与跨插件渲染边。
- **`plugins/`**：功能域自治，一插件一目录（`manifest.toml` + 视图/模型/专属 backend），依赖显式注入；禁止跨域随手调全局 Service，跨插件协调走 `ActionGateway` 窄接口。
- **`commons/` & `ui/`**：纯展示层。`ui/` 放平面原子控件与区域几何；`commons/` 放设计 Token、纯算法 JS、`assets/`、`i18n/`、`cards/`。**不得读配置/环境、写文件、发请求、起进程或持业务连接**。

## 微内核与插槽要点

Shell 向**五大几何插槽**（`edge`、`overlay`、`drawer`、`surface:desktop`、`popup:notification`）声明挂载；`SlotHost` 以 `Loader` 按 `StateProjection` 数据驱动装配，禁用单元零实例化，跨域意图统一经 `ActionGateway` 路由。
完整的插槽仲裁、单一开关真相、单元自有 IPC、**Quickshell 0.3.2 运行时约束①–④**、降级语义与 `qmldir` 单例特例，详见 [runtime-contracts](../llms-wiki/shell/runtime-contracts.md)。

## 生命周期、隔离与文案

- 面板收起即停专属任务，关闭动画结束后卸载；重开取消旧卸载，旧异步回调不污染新实例。停用域须销毁窗口、停 Timer/重连、断连接、杀专属子进程。
- 退出/切换只清理自管实例，不 `pkill qs`，不杀用户应用。锁屏中禁止销毁安全锁或热切换。
- UI 只呈现与响应输入；命令/文件/网络由明确 backend 执行，外部命令用参数数组，禁 eval / shell 拼接。
- 源码与 `~/.config/` 物理隔离，部署只经 `nyxuri.deploy.atomic.atomic_replace_item` 原子复制，保留 `__custom__` 与 manifest `preserve` 协议；Python 引擎保持纯标库。
- UI 文案沿用 `qsTr`/`qsTranslate`，遵循 [writing-voice](../llms-wiki/writing-voice.md) 与 [i18n](../llms-wiki/i18n.md)。

## Shell 按需路由

| 改动主题 | 必读契约 | 定向验证 |
| --- | --- | --- |
| 微内核、插槽、`Loader`、Quickshell API、IPC | [runtime-contracts](../llms-wiki/shell/runtime-contracts.md), [loader-form](../llms-wiki/shell/loader-form.md) | `tests/shell/arch/test_shell_architecture.py` `tests/shell/plugins/test_plugin_manifests.py` |
| 视觉 Token、圆角/间距/字号/状态层、动效、侧栏 | [design-system](../llms-wiki/shell/design-system.md), [m3-expressive](../.agents/skills/m3-expressive/SKILL.md) | `tests/shell/ui/test_m3e_design_gates.py` `tests/shell/ui/test_d1_design_unification.py` + `ui-verify` |
| Bar / Island 配置、布局、迁移、样式 | [bar-config](../llms-wiki/shell/bar-config.md), [bar-island](../llms-wiki/shell/bar-island.md) | `shell/scripts/dev/probe-bar.sh` + `tests/shell/bar/test_bar_runtime.py` |
| 分层 TOML 配置 / 主题管线 | [config-architecture](../llms-wiki/shell/config-architecture.md), [theme-pipeline](../llms-wiki/shell/theme-pipeline.md) | 对应 `tests/shell/` 单测 |
| 性能、启动、资源回收 | [performance-plan](../llms-wiki/shell/performance-plan.md), [startup-resource-map](../llms-wiki/shell/startup-resource-map.md) | `shell/scripts/dev/audit-lifecycle.py` |
| 调试循环与上游参考树 | [development](../llms-wiki/shell/development.md), [references](../llms-wiki/shell/references.md) | `python3 -m tests.check` |

## 验证与完成定义

- 先看 `git status`，只改请求范围，不主动 commit；改动后运行 `python3 -m tests.check`（文档免跑运行态测试）。
- QML 只格式化改动文件；Quickshell API 面变动须实机验证（`qmllint` 不校验 `qs.*` VFS 成员）。
- 生命周期用可观测窗口/进程/连接验证，禁拿 grep 冒充行为测试；工具缺失或无 Wayland 须明确注明跳过。
- 架构/接口/命令变更同步对应 wiki 与 `ROADMAP.md`；完成后说明真实改动、验证结果与阻断项。
