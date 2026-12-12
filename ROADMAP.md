# Nyxuri Roadmap

> 全库唯一演进路线。只记「做什么 + 状态 + 链接」；细节进 [llms-wiki](llms-wiki/llms.txt)，历史进 `archive/`，动态工单按需走 GitHub Issues。
> 状态只用五态：`待开始` · `进行中` · `阻断` · `待验收` · `已完成`。

## 进行中

| 项 | 范围 | 状态 |
| --- | --- | --- |
| T2 新 TUI | Textual 上线并退役旧界面：M0–M4 完成，待 M5 实机验收（[tui-design-system](llms-wiki/tui-design-system.md)） | 进行中 |
| A6/A8 性能收尾 | Shell 性能与资源治理遗留收尾（[performance-plan](llms-wiki/shell/performance-plan.md)） | 进行中 |
| D5 跨表面统一 | 几何一张表 → 外形语言全局刻度 → 窗口增长基建 → bar/sidebar/launcher 同窗联动与七条检查表过堂（已收口 tooltip 与首批单域控件归位，[design-system](llms-wiki/shell/design-system.md)） | 进行中 |

## 待办队列（执行前补充细则）

| 项 | 域 | 范围 | 状态 |
| --- | --- | --- | --- |
| Settings 优化 | Shell | Settings 界面继续优化 | 待开始 |
| 桌面表面 | Shell | Dock、Launcher、桌面小部件 | 待开始 |
| M3 审查 | Shell | Material Design（M3）标准符合性审查 | 待开始 |
| 合成器设置插件 | Shell | 合成器驱动与设置独立为 `shell/plugins/niri/`、`shell/plugins/umbriel/`（`category = "compositor"` 按会话激活），待实机过目 | 待验收 |
| 深度性能优化 | Shell | qs-rs 实机评估完成：决定引入；补齐缺失类型并回归后切换（[delayed-decisions](llms-wiki/delayed-decisions.md)） | 进行中 |
| 硬件测试 | 全局 | 所有涉及硬件功能的实机测试 | 待开始 |
| 代码重整 | 全局 | 首批死代码清理与 uptime 单源化已落地；其余去冗余/解耦待续 | 进行中 |
| README | 文档 | 丰富 README（保留原意，不添油加醋） | 待开始 |
| T5 多合成器解耦 | 跨端 | `CompositorDriver` 插件化、清退 `NiriConfigService`/`DisplayColor` 硬编码、接入 `iNiR` Umbriel IPC 与 `plugins/umbriel/`，待实机过目（[delayed-decisions](llms-wiki/delayed-decisions.md)） | 待验收 |
| P6 整体验收 | Shell | D 卷主体完成后，验收离线、缺设备、锁屏、崩溃恢复与多合成器适配 | 待开始 |

## 待实机验收（存量清账）

| 项 | 范围 | 状态 |
| --- | --- | --- |
| 存量待过目 | B9.0–B9.7、D1–D2、D4a–D4h、T3 M3/M4、P4 机器证据已齐，攒批人工实机验收（[b9-baseline-matrix](llms-wiki/archive/b9-baseline-matrix.md) / [shell-roadmap-ledger](llms-wiki/archive/shell-roadmap-ledger.md) / [bar-config](llms-wiki/shell/bar-config.md)） | 待验收 |
| Bar 重整 | Bar 去冗余并接入 Noctalia v4 解耦与自由风格化体系，保持现行外观可复现（[bar-config](llms-wiki/shell/bar-config.md)） | 待验收 |
| T4 可控与透明 | 启动失败反馈、`doctor`/`shell status` 诊断透明度、UI 插件崩溃熔断已落地，待实机过目 | 待验收 |
| 侧栏审查 | 双侧栏以 `iNiR` 去方言化 Fork & Trim 收敛为一体化 Material You Shade 与内嵌详情浮层，已通过离屏与契约单测，待实机过目（[design-system](llms-wiki/shell/design-system.md)） | 待验收 |
| 电源插件化 | 独立为电源插件并落地空闲行为、全屏渐隐与防休眠控制（Session 面板后续治理），待实机过目 | 待验收 |

## 已交付与归档

| 卷 / 期 | 交付摘要 | 归档 / 契约 |
| --- | --- | --- |
| 主线 KM0–KM5 / G0–S1 / P0–P5 | 内核、Plugin 协议、Omarchy 五件套、TOML 统一、引擎四域、T0/T1 | [roadmap-history](llms-wiki/archive/roadmap-history.md) / [reconstruction-history](llms-wiki/archive/reconstruction-history.md) |
| Shell R1–R12 / D0–D4h | 纯 QML 五层、Bar 自定义引擎八期、D-1..D-10 定案与 B 卷基线 | [shell-roadmap-ledger](llms-wiki/archive/shell-roadmap-ledger.md) / [bar-config](llms-wiki/shell/bar-config.md) |

## 挂起与储备

- **暂缓**：D3 撑大岛联动试点（[delayed-decisions](llms-wiki/delayed-decisions.md)）、设置内搜索过滤直通、Shell 功能阉割档（设置 dashboard 模式已移除）。
- **分支暂存**：PR #148（Ubuntu 支持）建 `legacy/ubuntu-support` 参考分支，待拍板执行。
- **储备（不承诺）**：第三方目录站与签名、README 视觉素材（`.github/assets/`）、安全 Downdate 体系。

## 门禁

1. 五原则证据与单一开关真相以 [vision](llms-wiki/vision.md)、[plugin-model](llms-wiki/plugin-model.md) 与 [AGENTS.md](AGENTS.md) 为准。
2. 改动架构 / 命令 / manifest 须同步 `llms-wiki/`；施工明细只追加进 `archive/`，不回填本页。
3. 改「已完成」须有独立复核命令原始输出作证，查无证据即回退。
