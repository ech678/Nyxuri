# Nyxuri Roadmap

> 全库唯一推进面（硬上限 120 行，进行中 ≤3 项，测试门禁）。
> 分区即状态；复杂持久契约进 [llms-wiki](llms-wiki/llms.txt)，完成即移除（历史见 Git/CHANGELOG）。

## 进行中

### D5 跨表面统一 / M3 Expressive（[design-system](llms-wiki/shell/design-system.md)）
- 红线：新代码只消费 `M3Tokens` / `M3Motion` / `M3.*`，禁止向 `shell/ui/legacy/` 新增引用；每清零一表面即下压棘轮并删除归零旧件
- [x] Phase 0–3：引入官方 M3E 规范与棘轮、`M3Tokens`/`M3Motion` 双 Scheme、L3 控件套件（Button/ButtonGroup/Switch/Slider/Loading）、动效与出生律大改
- [x] Phase 4（Settings 首站）+ Phase 5：响应式主从壳、实时搜索、原子换血、密度/动效旋钮
- [x] D5-Pre 底座重整：`shell/ui/` 分区（`m3/`、`preferences/`、`legacy/`）+ 18 单域归位 + 退役 3 单例 + 根治 `M3.Label`/Elevation/FocusIndicator/真缺口 `TextField`/滑块气泡 + 棘轮封顶
- [x] D5-1：修复 `M3.StateLayer` 两段式涟漪（对标 `QmlMaterial`）与复位 bug + 全库 `qs.ui*` 导入完备门禁
- [x] D5-2：Settings(12) + Wallpaper(5) + Power(2) + `ui/preferences/` 收净（0 legacy / 0 `NexusStyle` / 0 `Metrics`），`SplitMenuButton` 晋升出 `legacy/`，首批物理删除 `ButtonLabel`/`InlineBusyIndicator`/`MaterialFilledTextField`（`legacy/` 14→10）
- [ ] D5-3（收尾中）：左侧 `dashboard` M3E 一体化侧板 + 右侧 6 个 M3E 分段子菜单已落；控制中心主面板已按 Android 16 QPR1 重做并精修（统一侧板、默认 `auto` 高度与 `440dp` 宽度、Header 操作按钮、分体磁贴 `4dp` 内角连通、末行等分拉满、滑块静止态去多余刻度、编辑模式防裁切），Settings 导航激活行圆角已修、`zh_CN.toml` 遗键与缺译已清零；物理删除 `QuickMaterialSlider`/`FloatingCardSurface`/`SettingsActionRow`/`QuickSettingsFooter`（`plugins/sidebars` 归零，`legacy/` 5→4）；仅剩 `WeatherHeader` 白天图标对比度待清
- [ ] D5-4：Launcher(6) + Clipboard(8) + Lock(3) 已清零（锁屏 `Metrics` 常量下沉 `LockMetrics.qml`，物理删除 `ActionButton`/`MaterialLoadingIndicator`/`StyledButtonGroup`，`legacy/` 8→5）；待续 Dock(2) 换血
- [ ] D5-5：Bar(17) + FilePicker + `ui/` 共享件收官，物理删除 `shell/ui/legacy/`、`NexusStyle.qml`、`Metrics.qml`（棘轮归零）

### qs-rs 运行时切换（[delayed-decisions](llms-wiki/delayed-decisions.md)）
- [x] 实机隔离跑通（bar/wallpaper/dock/IPC）
- [ ] 补齐 5 项缺口（IdleInhibitor / parentWindow / TransformWatcher / ElapsedTimer / startSystemMove）
- [ ] 全量 Shell 探针回归后切换默认运行时

### A6/A8 性能收尾（[performance-plan](llms-wiki/shell/performance-plan.md)）
- [ ] 完成剩余资源治理收尾并补齐容器基线（2026-12-31：KeyboardIndicators 租约、ServiceHealth 停表/降频、healTimer 按需、UpdatesService 租约、启动 probe 后置、Bar 阴影缓存已落；容器首帧/CPU/RSS 基线待复测）

## 待验收（实机过目，勾完归档）

- [ ] **T2 新 TUI**：裸 `nyxuri` 四工作区排版、外部工具挂起恢复、旧界面零残留（[tui-design-system](llms-wiki/tui-design-system.md)）
- [ ] **Bar 重整 & D4 存量**：外形六配方、竖置翻边、多 bar、智能隐藏、溢出与右键菜单（[bar-config](llms-wiki/shell/bar-config.md)）
- [ ] **侧栏 M3 Shade**：一体化浮层与内嵌详情弹窗、空通知折叠（[design-system](llms-wiki/shell/design-system.md)）
- [ ] **多合成器 & 电源插件**：Niri/Umbriel 按会话自动激活；电源空闲、全屏渐隐与防休眠
- [ ] **T4 可控与透明**：启动失败反馈、`doctor`/`shell status` 诊断、插件崩溃熔断

## 待办队列

| 项 | 域 | 范围 |
| --- | --- | --- |
| Settings 优化 | Shell | Settings 界面继续优化 |
| 桌面表面 | Shell | Launcher、桌面小部件（Dock 已落地） |
| M3 审查 | Shell | Material Design（M3）标准符合性审查 |
| 硬件测试 | 全局 | 涉及硬件功能的实机测试 |
| README | 文档 | 丰富说明与视觉素材（保留原意） |
| P6 整体验收 | Shell | D 卷收官后验收离线、缺设备、锁屏、崩溃恢复与多合成器 |
| 残余熵减 | 全局 | D5-4/D5-5 legacy 清零；内置 bar widget 单表；插件加载失败入诊断与诊断横幅收敛；配置来源/诊断查询面 |

## 归档与挂起

- **已交付**：历史阶段记录见 Git 历史与 CHANGELOG。
- **暂缓**：D3 撑大岛试点（[delayed-decisions](llms-wiki/delayed-decisions.md)）· 设置内搜索直通 · `legacy/ubuntu-support` 分支（PR #148）
- **储备（不承诺）**：第三方目录站与签名 · 安全 Downdate 体系
