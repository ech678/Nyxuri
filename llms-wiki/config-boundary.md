# Config Boundary — 全局配置边界宪章

> 本页是 Nyxuri 对待一切内部与外部配置文件边界的唯一权威契约。部署期保留判定见 [file-preservation](file-preservation.md)，Shell 自有三层配置见 [shell/config-architecture](shell/config-architecture.md)。

## 三条总原则

1. **用户手写文件只读神圣**：`~/.config/<app>/config.*`、`__custom__.*` 这类人会手写、会进 dotfiles 的文件，运行时（Shell 与后台脚本）**永不自动解析回写**。引擎不假装会“合并配置”。
2. **谁解释语义，谁负责落盘**：语法解析、`include` 合并、Schema 校验、原子写入和失败回滚归目标程序自己。Nyxuri 不替第三方程序背语法维护债。
3. **领地按路径划死**：
   - `plugins/<app>/`：只读蓝图（仓库所有）；
   - `~/.config/<app>/`：用户生活区（用户与部署引擎所有；Shell 仅允许写入 manifest `preserve` 声明的单用途生成物）；
   - `~/.local/state/nyxuri/`：机器态与 GUI 差量层（`state.json`、`overrides.toml`、`session.toml`、支持原生 `--overrides` 的外部程序 `<app>-overrides.toml`）。卸载或清理时无残留。

## 四级决策阶梯

严格按序优先；能走上层绝不降级到下层：

| 级别 | 机制 | 适用范围 | 边界与禁令 |
| --- | --- | --- | --- |
| **L1 静态蓝图与形态**（默认首选，管 90%） | `plugins/<app>/` 原子部署 + `__custom__` + `[forms]`（`nyxuri use`） | 外观、布局、默认键位、动画与细参偏好 | 零解析；不把合成器/应用细参搬进设置页 |
| **L2 官方协议 / 持久覆盖层**（GUI 控制首选） | 目标程序原生 IPC / CLI / D-Bus / `--overrides`（如 Umbriel post-1.1.0、`gsettings`、`nmcli`、`wpctl`） | 显示器、权限、光标、网络等确需 GUI 或联动的控制面 | 持久差量放 `~/.local/state/nyxuri/`；校验、原子写、回滚全归目标程序；未启用协议时诚实降级为只读 |
| **L3 单用途机器生成物**（零解析整写） | 目标程序 `include` 的纯机器文件（如 `colors.toml`、`noctalia.kdl`、`eyecare.toml`、`nyxuri.conf`） | 主题配色渲染、单开关规则注入 | **一文件一职责、整文件 `tmp + rename`、只写不解析、manifest `preserve` 登记**；严禁把多类设置揉进单一托管大杂烩文件（如 `nyxuri-integration.toml`） |
| **L4 解析并局部改写外部配置**（历史特例 / 默认禁止） | Python/脚本解析 AST 打补丁 | 仅限历史存量，禁止新增 | 见下方禁令与冻结台账 |

### L4 禁令与历史特例台账

- **严禁**在 QML 中用 `FileView.setText` 直接覆写外部应用 `~/.config/<app>/` 文件。
- **默认禁止**为新应用或新合成器新建 Python/JS 配置解析回写器（含 TOML/KDL/conf 补丁器）。
- 目标程序既无 L2 原生协议、又无法拆成 L3 单用途文件时，**诚实不做 GUI**，把主权交还用户手改文件。
- 轻量只读投影（如 `ShortcutMap` 读取键位）仅作目标程序缺少查询 IPC 时的临时妥协，必须严格只读；上游补齐查询 IPC 即删。

当前登记的历史特例（一律冻结扩展——只修明确 Bug，不再叠加新功能）：

- `shell/scripts/system/niri_config.py`（及 `vendor/kdl`、`niri_outputs.py`、`display_preview.py`）：Niri 缺少持久覆盖层与显示预览 IPC 时的历史妥协。
- `shell/scripts/theme/sync-firefox-m3.py`：Firefox `userChrome.css` / `userContent.css` 历史适配脚本。
- `manifest.toml` `preserve_values`：跨部署保留少量旧键的受限机制（不作为通用配置合并器扩张）。

> 极特殊情况下若需新增 L4 破例，须作者显式批准，并同时满足四条底线：① 独立外部脚本原子写 + 文件锁；② 写前通过目标程序官方 `validate`；③ 仅动隔离块或独立文件；④ 任何故障零破坏原文件。

## Umbriel 官方配置接口速查（post-1.1.0 / `main` 起）

Umbriel 在 `main`（post-1.1.0，下一发行版）原生内置了与 Nyxuri Shell `overrides.toml` 同构的分层覆盖与事务 IPC（走 `$UMBRIEL_SOCKET`，一行 JSON 请求/响应），因此 Umbriel **绝不**走本地解析或写入 `~/.config/umbriel/nyxuri-integration.toml`：

| 能力 | 协议 / 命令 | 行为要点 |
| --- | --- | --- |
| 挂载持久差量层 | `umbriel --overrides ~/.local/state/nyxuri/umbriel-overrides.toml` | 叠在用户 `config.toml` 与全部 `include` 之上，永不改用户文件。通过用户级 systemd drop-in 启用（安装钩子会先探测 `--help`，`v1.1.0` 跳过写入以防登录崩溃） |
| 读取配置真值 | `{"cmd":"config-dump"}` | 返回 `{ base, overrides, runtime_overrides, effective, overrides_path }`，零本地解析；未带 `--overrides` 时 `overrides_path` 为 `null` |
| 事务保存差量 | `{"cmd":"config-overrides","set":{...},"unset":[...]}` | Umbriel 先校验候选配置（新报错或警告即拒），通过后原子写入 `--overrides` 文件并热重载；清空自动删文件 |
| 15 秒防黑屏预览 | `{"cmd":"output-preview","set":{...}}` → `output-confirm` / `output-revert` | 先测 DRM 再切换、不碰磁盘；合成器自身 `wl_event_loop` 计时 15s，断连或 Shell 崩溃也自动回滚 |
| 临时内存覆写 | `config-set` / `config-get` / `config-unset` | 仅在内存中生效，重启失效（`v1.1.0` 已有） |
| 离线校验与 Schema | `umbriel config validate --json` / `umbriel config schema --json` | 无需运行合成器，供单测和诊断直接消费（`v1.1.0` 已有） |

- 在已发版的 `v1.1.0` 上尚无 `--overrides` / `config-dump` / `config-overrides` / `output-preview`；Shell 探测到命令不支持或 `overrides_path: null` 时，诚实降级为只读展示 + 提示，不写任何旁路文件。

## 多合成器长期定位（Niri vs Umbriel）

- **架构平等、能力诚实**：拒绝为了“表面对等”给 Niri 伪造缺失协议，也拒绝因为 Niri 缺协议而强迫 Umbriel 模仿 `niri_config.py`。
- **Niri**：保持官方稳定一等插件（Umbriel 会话下零加载）；`niri_config.py` 维护冻结，仅修 Bug。跨合成器收益（如游戏全屏免打断）落到 `CompositorModel.js` / `CompositorDriver.qml`，Niri 免费受益。
- **Umbriel**：按 L2 原生协议标杆建设，实机稳定后再考虑将 `support` 从 `"experimental"` 升格为 `"official"`。
- **门面边界**：`CompositorDriver.qml` 只暴露跨合成器桌面意图（窗口、工作区、输出、全屏/游戏态、概览、`submap`、`screencast`、能力旗标）；禁止把单合成器私有属性/方法平铺进公共门面，各合成器设置页通过 `CompositorDriver.activeDriver` 访问本插件驱动。
