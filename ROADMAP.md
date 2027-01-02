# Nyxuri Roadmap

> 全库唯一推进面（硬上限 120 行，进行中 ≤3 项，测试门禁）。
> 分区即状态；复杂持久契约与不做什么的边界见 [llms-wiki](llms-wiki/llms.txt) 与 [shell-scope](llms-wiki/shell/scope.md)，完成即移除（历史见 Git/CHANGELOG）。

## 进行中

### D5 跨表面统一 + 减法剪枝（[design-system](llms-wiki/shell/design-system.md) / [scope](llms-wiki/shell/scope.md)）
- 红线：新代码只消费 `M3Tokens` / `M3Motion` / `M3.*`；`shell/ui/legacy/`、`NexusStyle.qml`、`Metrics.qml` 均已物理删除，棘轮归零防反弹
- [x] Phase 0–3、4–5、D5-Pre、D5-1、D5-2 已落（Settings/Wallpaper/Power/ui-preferences 清零，`legacy/` 14→10）
- [x] D5-3 已收尾：控制中心主面板与侧板已完成；`M3.IconButton` 增 `contentColorOverride`，`WeatherHeader` 白天蓝天图标/副色对比度修复（`clear_day` 1.12→7.02:1 / muted 2.50→5.08:1）
- [x] 减法剪枝（Wave 1 非受限项已完成）：已删 `PreferenceVisualPicker`、`BezierCurve*`、`ZenPalette*` + 4 个多余壁纸 shader、`ProfileBannerEditor`/`AccountProfileHeader`、`ClipboardMasonryView`、`DocktoPanel`、`CaelestiaLock`、`launcher/edge`、`cookieclock`/`SystemClockCard`/`SystemBatteryTank`/`SystemLiquidMetricCard`/`ToolCircularProgress`，合并 `TimeService→DateTime` 与 `TimerService→TimerState`；保留受限项（`FilePicker*`、天气二级简化、`HorizontalClock*`）留待用户实机核对
- [x] D5-4 / D5-5 已收官：Bar、Dock(2)、`FilePicker*`(5)、`WallpaperActions`、`ui/`、`services/`、`commons/cards/`、`regionselector/`、`shell.qml`、`probe-bar.qml`、`probe-thirdparty/` 全量清零；物理删除 `shell/ui/legacy/`、`shell/commons/NexusStyle.qml`、`shell/commons/Metrics.qml`，`legacy_ui_imports`/`nexus_style_refs`/`metrics_refs` 棘轮归零（`appearance_rounding 73→39`、`hardcoded_spacing 120→118`）

### qs-rs 运行时切换（[delayed-decisions](llms-wiki/delayed-decisions.md)）
- [x] 实机隔离跑通（bar/wallpaper/dock/IPC）
- [x] 补齐缺口并打通统一解析链（`WindowCompat` 处理 `parentWindow`/`startSystemMove`、`IdleInhibitor` 惰性探测 + `systemd-inhibit` 兜底、`CompositorBlurRegion` 单次探测 `TransformWatcher`、`ElapsedTimer` 棘轮清零、`Quickshell.Widgets` 原生内置、`QS_BIN`→`/opt/qs-rs/bin/qs`→`qs-rs`→`qs`；离线 `qs-rs -p shell check` 真实 Shell 0 errors）
- [x] 同步 `shell/plugins/umbriel/Driver.qml` 的 `supportsMinimize`（Umbriel 1.1.0 已支持）
- [ ] 待 `qs-rs-bin` 上架 AUR + 实机 Shell 探针回归后切换默认运行时与依赖

### A6/A8 性能与 ServiceRef 收尾（[performance-plan](llms-wiki/shell/performance-plan.md)）
- [x] `ServiceRef` 引用计数生命周期已覆盖 Cava/Updates/KeyboardIndicators/MemoryPressure；`NetworkSpeed.qml` 迁入 `ResourceUsageMonitor`（唯一多屏租约 + 可见性门控）
- [x] `MemoryPressureService`（V4 `(deleted)` memfd 监测）经 `ServiceRef` 按 `samplingEnabled` 门控接入 `ShellDiagnosticsService` + `ShellDiagnostics.js` 白名单；`LyricsService` 已内置 O(log N) 二分 `LyricsMath.activeLineIndex` 与单次 `boundaryTimer`
- [x] 性能长效防退化加固：`MemoryPressureService` 空闲零定时器、`KeepWarm` 单轨回收、`SettingsPageHost` 预热组件销毁与去重、`nyxuri-shell` 快速元数据指纹、`ui/m3`+`ui`+`commons` 全量 `ComponentBehavior: Bound`、`LIFE007`/`LIFE009` + 静态棘轮 + 离线 `qs-rs check` + `pull_request` CI + 只读 `perf-snapshot.py` 回归探针
- [ ] 容器基线复测（受限于本机无 `podman`/`docker`/`sway`/`weston`，留待隔离容器环境补跑）

## 待验收（实机过目，勾完归档）

- [ ] **T2 新 TUI**：裸 `nyxuri` 四工作区排版、外部工具挂起恢复、旧界面零残留（[tui-design-system](llms-wiki/tui-design-system.md)）
- [ ] **Bar 重整 & D4 存量**：外形六配方、竖置翻边、多 bar、智能隐藏、溢出与右键菜单（[bar-config](llms-wiki/shell/bar-config.md)）
- [ ] **侧栏 M3 Shade**：一体化浮层与内嵌详情弹窗、空通知折叠（[design-system](llms-wiki/shell/design-system.md)）
- [ ] **QS Android 16/17 重做**：对比方案 A（真无框纯悬浮）与方案 B（无描边纯面）定默认；核对粗滑块末端图标/右键锁定、双目标同心形变、编辑拖拽/弧柄缩放与下方独立媒体岛
- [ ] **多合成器 & 电源插件**：Niri/Umbriel 按会话自动激活；电源空闲、全屏渐隐与防休眠
- [ ] **T4 可控与透明**：启动失败反馈、`doctor`/`shell status` 诊断、插件崩溃熔断

## 待办队列

| 项 | 域 | 范围 |
| --- | --- | --- |
| **独立 M3E OSD** | Shell | 脱离 `DynamicIsland`，替代现行 `DiOsd.qml`（细节开工前定） |
| **M3E 控件补齐** | Shell | 先上 `M3.Snackbar`、`Linear/CircularIndicator`（收拢 8 个旧进度条）；后补 Chips / CheckBox / RadioButton / Badge / RangeSlider / RichToolTip / Menu |
| **Polkit 与系统守卫** | Shell | 鉴权叠层（Fork `iNiR`）、登出前包管理器守卫、电池预警 + 5s 自动休眠兜底 |
| **音频与蓝牙细节** | Shell | 输出端口切换 + 蓝牙编码切换（纯 `pactl`/`wpexec`） |
| **定时 DND / 防休眠** | Shell | 快捷时长预设 + 倒计时；补齐 Hover/热键仲裁防误重开 |
| **主题管线三件套** | Shell | `terminal_colors = "standard"`、`shell_mode` 解耦 + `pure_black_dark`、模板跳过未变写入/`requires_path`/`hook_async` |
| **日常抛光（Wave 4）** | Shell | Launcher `=` 计算 / `:` Emoji / `dmenu`、录屏列表、Privacy 指示器、`RestWindow`、电池历史图/充电阈值、壁纸收藏预设、通知键盘导航、Workspaces 归并 |
| **Settings 优化 / 硬件测试 / README** | 全局 | 持续优化与补全视觉素材；D 卷收官后跑 P6 整体验收 |
| **Shell 深度显存与单例减负** | Shell | 分批清零 `Qt5Compat`（39 文件）、收口 15 处字面量 `layer.enabled: true` 与高频伪门控、治理 11 处产品 `Canvas` FBO 及 54 个含 I/O/Timer 单例 `ServiceRef` 审计（每批以 `perf-snapshot.py --compare` 留证） |

## 归档与挂起

- **已交付**：历史阶段记录见 Git 历史与 CHANGELOG。
- **暂缓（带触发条件）**：
  - 截图工具增强（工具条 / 批注 / OCR / QR）：作者重启截图需求时再开（届时评估 `iNiR/AnnotationEditor` vs `satty`）
  - 桌面小组件与 `infotools` 架构重做：后续单独排期
  - `LivePins` 实时窗口画中画：`qs-rs` 迁移完成后（依赖 `screencopy-source-rect`）
  - `Lume` 壁纸亮度对比度求解：桌面小卡可读性确有问题时再引入
  - Tailscale / VPN 快捷面：按需走第三方可选插件，不进宿主核
  - Alt-Tab 窗口预览缓存、D3 撑大岛试点（[delayed-decisions](llms-wiki/delayed-decisions.md)）、设置内搜索直通、`legacy/ubuntu-support`（PR #148）
- **储备（不承诺）**：第三方目录站与签名 · 安全 Downdate 体系
