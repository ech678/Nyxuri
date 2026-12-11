# Shell 静态性能审计与 qs-rs 评估（2026-12-07）

> 范围：只做静态源码审计、可复现的声明清单与早期 qs-rs 元数据评估（注：2026-12-06 实机试用后已在 [delayed-decisions](../delayed-decisions.md) 定案引入 qs-rs）。
> 本文不包含任何运行时验收结论：首帧、CPU、RSS、PSS、GPU、长稳态和交互成本仍以
> [performance-plan](performance-plan.md) 的隔离容器基准为准。当前锁定 Quickshell 0.3.2、
> Qt 6.12.0。

## 1. 方法

- 复用仓库既有静态清单：
  `resource_inventory.py`（Timer/Process/FileView/Connections）、
  `singleton_inventory.py`、`model_cache_inventory.py`。
- 新增只读审计工具 [perf_static_audit.py](../../shell/scripts/dev/perf_static_audit.py)，
  统计声明数、热点文件、`running: true` 与亚秒 interval，输出 JSON 或 Markdown。
- 人工审查热点文件（Bar/Island、服务轮询、壁纸/侧栏渲染层），只提出可回滚的候选改动；
  没有运行证据的行为不写成收益。

复现命令：

```bash
python3 shell/scripts/dev/resource_inventory.py --root shell --format json --output /tmp/resources.json
python3 shell/scripts/dev/singleton_inventory.py --root shell --format json --output /tmp/singletons.json
python3 shell/scripts/dev/model_cache_inventory.py --root shell --format json --output /tmp/models.json
python3 shell/scripts/dev/perf_static_audit.py --root shell --format md
```

## 2. 盘点基线与清理后对比

同一组 `resource_inventory` 口径（静态声明，非实例化）：

| 指标 | 清理前 | 本轮后 | 变化 |
| --- | ---: | ---: | ---: |
| Timer 声明 | 140 | 136 | -4 |
| Process 声明 | 69 | 63 | -6 |
| FileView 声明 | 41 | 31 | -10 |
| Connections 声明 | 168 | 167 | -1 |
| `pragma Singleton` 文件 | 93 | 92 | -1 |
| Canvas 声明 | 19 | 19 | 0 |
| layer 相关声明 | 110 | 108 | -2 |
| `source_files` | 555 | 548 | -7 |

本轮删除的 8 个零消费者文件（4 个 shell 源 + 4 个 UI 旧资产）共约 900 行；其中
`services/ResourceUsage.qml` 一个文件就携带 3 Timer / 6 Process / 9 FileView。
删除依据：全仓 QML/JS/TOML/bash 引用扫描 + qmldir/manifest 入口核对 + 历史清单确认
替代实现存在（`DashboardSidebarContent`、`WallpaperTransitionSurface`、`SystemMonitorService`）。
这些数字是**静态声明减少**，不等于运行时 RSS 下降。

## 3. 当前静态热点

`perf_static_audit.py --root shell` 的声明热度排序（截断）：

| 文件 | 行数 | Timer | Process | FileView | 效果/滤镜 | Loader |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `services/PersonalizationConfig.qml` | 4027 | 0 | 0 | 0 | 0 | 0 |
| `plugins/wallpaper/WallpaperTransitionSurface.qml` | 538 | 1 | 0 | 0 | 9 | 1 |
| `plugins/bar/Workspaces.qml` | 617 | 1 | 0 | 0 | 5 | 3 |
| `plugins/bar/Bar.qml` | 930 | 8 | 0 | 0 | 0 | 4 |
| `plugins/bar/Media.qml` | 560 | 2 | 0 | 0 | 2 | 7 |
| `services/NiriDriver.qml` | 1105 | 6 | 4 | 0 | 0 | 0 |
| `services/ConfigService.qml` | 709 | 4 | 2 | 5 | 0 | 0 |
| `plugins/launcher/SpotlightResultsPanel.qml` | 1120 | 1 | 0 | 0 | 3 | 1 |
| `services/TemplateService.qml` | 590 | 2 | 3 | 6 | 0 | 0 |

重点观察：

1. **启动期单例/配置面偏重**：`PersonalizationConfig` 单文件 4027 行、全仓 92 个
   `pragma Singleton`；其加载/绑定形状比任何单个部件更接近启动成本的主项。该文件
   也被设置页、Bar、壁纸、播放器多处共享，任何拆分都必须先有容器基线和契约测试，
   本轮不做无证据的大拆分。
2. **常驻轮询**：全仓有 17 处 `running: true` 声明；其中 Shell 自愈 Timer
   （`shell/shell.qml`，4 s 永久循环）、`KeyboardIndicators` 的 8 s LED 路径刷新、
   `NotificationService` 的逐通知 Timer 是明确候选。是否真的常驻取决于消费者与实例化，
   需要容器 census 确认后再改。
3. **亚秒 interval**：49 处 < 1000 ms 声明；多数是防抖/动画/一次性触发（如
   `BarContent` 的 `interval: 1` 单次 overflow 回调、`WaveVisualizer` 的 33 ms 节流），
   不能按数量直接判定热点。真正的成本要按“是否 visible/active + 是否被触发”测量。
4. **渲染层**：19 个 Canvas、108 处 layer 相关声明、9 个效果的壁纸过渡面；
   过渡面只在切换期间可见，但 `Workspaces` 的 5 个效果常年挂在 Bar 上，值得在容器内
   单独采帧时间与 CPU。本轮不关闭任何效果。

## 4. 本轮安全改动

| 改动 | 性质 | 证据 |
| --- | --- | --- |
| 删除 4 个零消费者 shell 源文件 | 去冗余/清理死代码 | `tests/shell/test_refactor_cleanup.py`、`test_asset_placement`、全量契约 |
| 删除 4 个零消费者 `ui/` 旧资产 | 清理死代码（与基础 PR 同一目标） | 同上 |
| 删除 `DateTime` 的 `/proc/uptime` 轮询与 FileView | 去重/减少常驻 I/O | `DateTime` 只剩 `SystemClock`；`test_only_system_identity_reads_proc_uptime` |
| Clock 弹层改用 `SystemIdentityService` 租约 + compact 文本 | 统一 uptime 单一数据源，避免常驻轮询 | `ClockWidgetPopup` 只在 `active` 时持有租约；显示格式保持 `Xd, Xh, Xm` |
| 新增 `perf_static_audit.py` | 可复现静态审计工具 | JSON/Markdown 输出，无运行时依赖 |

## 5. qs-rs 引入评估

### 5.1 事实

- qs-rs 是 **Quickshell 0.3.2 的 Rust 重写**，目标只有一个 shell：iNiR；CLI/IPC
  兼容，二进制仍叫 `qs`。
- 官方给的 iNiR 对照数字（2026-11-14，KWin headless，qs-rs 0.1.9）：首帧
  1.53 s → 0.69 s，前 30 s CPU 3.0 s → 1.0 s，线程 79 → 39，RSS
  407 → 308 MB，PSS 311 → 232 MB。
- 缺失项（官方 README 明列，因为 iNiR 不用）：`IdleInhibitor`、`DataStream`、
  `SocketServer`、widget wrappers；Hyprland 仅 IPC；**明确不支持 I3/Sway/Greetd/X11**。
- 发布物只有 `x86_64` bundle（自带 Qt 6.12；依赖系统 glibc/mesa/wayland/pam/pipewire/
  dbus/fonts），无 aarch64 构建；源码构建需要 Qt6、LayerShellQt 和 C++ 工具链。
- 许可证 LGPL-3.0（叠加 GPL 部分），与 Quickshell 同源。

来源：
[qs-rs README](https://raw.githubusercontent.com/snowarch/qs-rs/main/README.md)、
[最新 release v0.1.16](https://github.com/snowarch/qs-rs/releases/tag/v0.1.16)、
[iNiR 架构说明](https://raw.githubusercontent.com/snowarch/iNiR/refs/heads/main/docs/ARCHITECTURE_OVERVIEW.md)。

### 5.2 Nyxuri 兼容性判断

| 面 | 现状 | 结论 |
| --- | --- | --- |
| Quickshell 0.3.2 API | 同版本 API 目标 | 基础兼容 |
| `Quickshell.Wayland`（PanelWindow/WlrLayershell） | 36 处 import | 需运行时验证（iNiR 也是 Wayland 层壳） |
| `Quickshell.Io`（Process/FileView/IpcHandler） | 59 处 import | 基础兼容 |
| `Quickshell.Widgets` | 6 个文件 import | **阻塞**：官方列 widget wrappers 缺失 |
| `IdleInhibitor` | 8 个文件使用（电源/Idle/快捷面板） | **阻塞**：官方缺失 |
| `SocketServer` / `DataStream` | 0 使用 | 不阻塞 |
| 多合成器（Niri/Mango/Sway） | 8 个 Niri/Sway 相关服务；官方 Sway 不在支持范围 | **阻塞/高风险**：Nyxuri 的 Sway 目标不被支持 |
| 架构/分发 | 当前 aarch64 Arch ARM；官方仅 x86_64 bundle | **阻塞**：无预构建，需自行构建并验证 |
| 维护形态 | 单 shell 目标、AI 维护、主分支策略不公开 | 引入后升级/缺陷风险由 Nyxuri 承担 |

### 5.3 建议

**暂不引入，列为观察项。** 理由：当前有 3 个硬阻塞（`IdleInhibitor`、
`Quickshell.Widgets`、aarch64/Sway 支持），而收益数字来自 iNiR + KWin 的对照，
不能外推到 Nyxuri 的 Sway/Niri + 软件渲染环境；qs-rs 的 bundle 还会把 Qt 运行时
从系统包变成随包分发，增加体积与升级面。现阶段的正确顺序是先把 Quartz/Quickshell
侧的静态与容器基准做完（尤其 A6/A8），再判断是否值得为 qs-rs 做移植分支。

重新评估触发条件（全部满足才开实验分支）：

1. qs-rs 发布 aarch64 构建，或 Nyxuri 锁定一个可复现的 aarch64 自构建方案；
2. 官方支持 `IdleInhibitor` 与 `Quickshell.Widgets`（或 Nyxuri 完成等价抽象并去掉这两个依赖）；
3. 官方/社区给出 Sway 或非 iNiR QML 的兼容声明；
4. 在**同一隔离容器、同一配置、同一源码**下对 Quickshell 0.3.2 与 qs-rs 跑出
   首帧、CPU、RSS/PSS、线程、回收与失败路径对比，且不劣化功能矩阵；
5. 明确 Qt 随包分发的体积、许可与更新责任。

实验方式（若触发）：x86_64 容器内解包官方 bundle，把 `INIR_QS_BIN` 之外的启动路径
换成 bundle 的 `bin/qs`，只读挂载 Nyxuri 源码，先跑 `qs check`/静态编译与最小
Bar fixture，再跑完整基准；不修改宿主或用户环境。

## 6. 风险与未覆盖

- 本文所有计数是**源码声明**，不是实例化数量；`PersonalizationConfig` 等大文件的
  解析/绑定成本必须由容器启动基准确认。
- 没有 GPU、真实硬件、长稳态、锁屏安全或输入矩阵数据；不声称 A6/A8 完成。
- 删除死代码不改变用户可见行为，但 `ResourceUsage` 的替代实现差异（SystemMonitorService
  的采样口径）应有容器运行态复核；本轮只以引用扫描和契约测试证明无消费者。
- qs-rs 评估基于其 README 与 release 元数据，未在容器中实际运行 qs-rs。
