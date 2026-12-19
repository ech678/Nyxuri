# Nyxuri Roadmap

> 全库唯一推进面（硬上限 120 行，进行中 ≤3 项，测试门禁）。
> 分区即状态；复杂持久契约进 [llms-wiki](llms-wiki/llms.txt)，完成即压缩 1 行进 `archive/`。

## 进行中

### D5 跨表面统一 / M3 Expressive（[design-system](llms-wiki/shell/design-system.md)）
- 红线：新代码只消费 `M3Tokens`/`M3Motion`/`M3Surface`/`M3StateLayer`，旧债棘轮只减不增
- [x] Phase 0：引入官方 M3E 技能与 21 篇规范（`.agents/skills/m3-expressive/`）+ 克隆 `QmlMaterial` + 棘轮门禁
- [x] Phase 1：`M3Tokens`（可自定义 `densityScale`）/ `M3Motion` 双 Scheme / 基础原语 / 双模式离屏展板
- [x] Phase 2：L3 M3E 正典控件套件（Button XS–XL / ButtonGroup / SplitButton / Switch / Slider / Loading）
- [x] Phase 3：动效与出生律大改（收口 419 处裸 `NumberAnimation` 与统一弹层生长容器）
- [x] Phase 4（Settings 首站）+ Phase 5 变体旋钮：Android 16 响应式主从壳、实时搜索、原子套件换血、`ThemePage` 密度/动效/减弱动效旋钮
- [ ] Phase 4 续：逐表面换血清账（Sidebars → Launcher → Lock → Bar）

### qs-rs 运行时切换（[delayed-decisions](llms-wiki/delayed-decisions.md)）
- [x] 实机隔离跑通（bar/wallpaper/dock/IPC）
- [ ] 补齐 5 项缺口（IdleInhibitor / parentWindow / TransformWatcher / ElapsedTimer / startSystemMove）
- [ ] 全量 Shell 探针回归后切换默认运行时

### A6/A8 性能收尾（[performance-plan](llms-wiki/shell/performance-plan.md)）
- [ ] 完成剩余资源治理收尾并补齐容器基线

## 待验收（实机过目，勾完归档）

- [ ] **T2 新 TUI**：裸 `nyxuri` 四工作区排版、外部工具挂起恢复、旧界面零残留（[tui-design-system](llms-wiki/tui-design-system.md)）
- [ ] **Bar 重整 & D4 存量**：外形六配方、竖置翻边、多 bar、智能隐藏、溢出与右键菜单（[bar-config](llms-wiki/shell/bar-config.md)）
- [ ] **侧栏 M3 Shade**：一体化浮层与内嵌详情弹窗、空通知折叠（[design-system](llms-wiki/shell/design-system.md)）
- [ ] **多合成器 & 电源插件**：Niri/Umbriel 按会话自动激活；电源空闲、全屏渐隐与防休眠
- [ ] **T4 可控与透明**：启动失败反馈、`doctor`/`shell status` 诊断、插件崩溃熔断
- [ ] **历史基线（B9 / D1–D2 / T3 / P4）**：壁纸切主题、系统图标、媒体宽度钳制（[b9-baseline-matrix](llms-wiki/archive/b9-baseline-matrix.md)）

## 待办队列

| 项 | 域 | 范围 |
| --- | --- | --- |
| Settings 优化 | Shell | Settings 界面继续优化 |
| 桌面表面 | Shell | Launcher、桌面小部件（Dock 已落地） |
| M3 审查 | Shell | Material Design（M3）标准符合性审查 |
| 代码重整 | 全局 | 剩余死代码清理与解耦（首批已落地） |
| 硬件测试 | 全局 | 涉及硬件功能的实机测试 |
| README | 文档 | 丰富说明与视觉素材（保留原意） |
| P6 整体验收 | Shell | D 卷收官后验收离线、缺设备、锁屏、崩溃恢复与多合成器 |

## 归档与挂起

- **已交付**：KM0–KM5 / G0–S1 / P0–P5（[roadmap-history](llms-wiki/archive/roadmap-history.md)）· Shell R1–R12 / D0–D4h（[shell-roadmap-ledger](llms-wiki/archive/shell-roadmap-ledger.md)）
- **暂缓**：D3 撑大岛试点（[delayed-decisions](llms-wiki/delayed-decisions.md)）· 设置内搜索直通 · `legacy/ubuntu-support` 分支（PR #148）
- **储备（不承诺）**：第三方目录站与签名 · 安全 Downdate 体系
