# Testing — 策略、形状、隔离

> 对照 AGENTS.md 测试规范（TempEnv 隔离、参数形状契约、mock 紧贴被测代码）。

## 隔离（铁律）

**所有测试必须用 `tests/utils.py:TempEnv`，禁止碰真实 `~/.config` / `~/.local` / `~/.cache`。**

TempEnv 把 HOME 指向 tmpdir、建目录骨架、override `XDG_*` 环境变量、reset
`nyxuri.system.env` 的环境与目录缓存（公开 `reset_environment()`），以及模块级缓存
（`manifest.clear_manifest_cache()`、`deploy.clear_config_items_cache()`、`COMPOSITORS.reset()`、
`engine.reset_event_sink()`），并拦截会写宿主主题的子进程调用，防止跨测试泄漏。
反例：早期测试把实仓库 `plugins/niri/config.kdl` 写成桩文件——已修。

## 本地测试为主，轻量架构 CI 兜底

测试与静态检查以本地执行为主；GitHub Actions 只跑 `ubuntu-latest` + Python 3.12 + Node 22 上稳定可跑的轻量门禁
（`.github/workflows/tests.yml`）：
- **静态与架构门禁**：`compileall`、扫描/探针脚本 `bash -n`、`tests.test_architecture` + `tests.test_check` +
  `tests.test_ai_specs`。
- **便携契约套件**：`tests.deploy.test_host_contract` / `test_manifest` / `test_repos` / `test_sources` /
  `test_timeout_degrade`、`tests.shell.plugins.test_host_contract` / `test_plugin_scan_protocol` /
  `test_plugin_settings_store`、`tests.test_plugin_model`、`tests.test_i18n`、`tests.test_lock`、
  `tests.system.test_env_reset`、`tests.system.test_network`。Node 由 `actions/setup-node` 提供；这些用例不依赖
  Qt/Quickshell/Sway/Arch 工具链，也不读写真实宿主配置。
- **留在本地或专用环境**：TUI 全套 `tests/tui`（Textual pilot，实测约 6–7 分钟）、Shell QML/运行态探针（headless Sway/
  Quickshell、`probe-*.sh`）、`tests/shell` 其余集成段、`tests/deploy` 的沙箱部署/事务/形态/硬件/诊断重集成、
  `tests/system` 的 fcitx/greeter/主题同步等宿主二进制相关段，以及全量 `unittest discover` 与
  `HOME=$(mktemp -d) python3 -m nyxuri test`。
- **定向测试按域返回、全量含集成段**：多数纯 Python 状态/部署/CLI 单测秒级返回（`tests.test_architecture` 约 20s）；全量 `unittest discover`
  含 Qt/QML/Quickshell、`niri`/`matugen`/Node 等条件集成段，会按环境跳过或耗时数分钟，不属于日常必跑。
- **免非 Arch 杂音**：依赖宿主二进制或路径的测试应显式 `skipIf`（缺 `niri`/`quickshell`/`matugen` 等），
  避免在非 Arch 或最小环境中出现虚假报错；参考树 `references/`、`shell/references/` 不参与扫描。
- **按改动选测**：遵循根 AGENTS 路由；纯文档/规划改动免跑运行态测试，涉及链接/索引/预算时仅跑
  `tests/test_ai_specs.py`；代码改动用 `python3 -m tests.check` 定向路由；全量回归与沙箱部署仅在
  发版或重大重构时执行。

## mock 层级（紧贴被测代码）

mock 打得太高会绕过命令构造逻辑。反例：测 `safe_git_pull` 时 mock `run_git_transfer` 跳过了
`_with_git_progress` 的参数变形。

**更隐蔽的反例**：`test_orbit_lock` 曾 mock `_is_orbit_process` 本身——被测函数读 `/proc` 的
argv[0]（shebang 直启下是解释器名，不是脚本名），验证恒假、orbit toggle 失灵，mock 把回归
盖得严严实实。修正：真实子进程 + 真实 `/proc` 验证匹配逻辑，**验证函数本身永不 mock**。
（附带发现：`Popen` 返回后立即读 `/proc/<pid>/cmdline` 大概率还是空的，argv 发布与 exec
有竞态——测试需轮询等 cmdline 落地，真实运行场景不受影响。）

正确做法：被测代码**懒加载**（函数内 `from nyxuri.deploy.atomic import X`），测试
`patch("nyxuri.deploy.atomic.X")` 直接打**源模块**——运行时懒加载读到 patched 属性。
（re-export 绑定在 `__init__` import 时，patch 源不影响 re-export，所以测试用直接子模块路径。）
`deploy/__init__.py` 与 `host/__init__.py` 现为 PEP 562 懒导出（`state/__init__.py` 仅保留 store 域文档）：`import nyxuri.deploy.manifest`
只加载 `manifest/roots/env/i18n` 等最小闭包，不再拉起 atomic/deploy/forms/catalog/ask/host；边界由
`tests/test_architecture.py` 钉死。`tests/check.py` 已补齐 manifest/sources/repos 与 host 下
shell/theme/doctor/backup/uninstall/workflows、`nyxuri/ops.py`、`system/clean.py`、`tests/utils.py`、
系统脚本与 `tests/**.py` 自身改动的路由，并对任意 `nyxuri/` 改动追加架构测试；`tests/**.py` 测试文件
改动跑自身，非 `test_` 模块（包 `__init__.py` 与辅助模块）改跑所在包目录的 discover。
`deploy/claim_utils.py` / `deploy/source_utils.py`（含 `tests/tui/test_upgrade_probe.py`）/
`deploy/templates.py` 已有专门路由。2026-12-31 补齐：`system/steps.py`/`deploy/engine.py`/`deploy/sources.py` → `tests/system/test_steps.py` + `tests/test_cli.py`；`cli.py`/`workflows.py`/`backup.py`/`env.py` → `tests/test_cli.py` + `tests/system/test_startup_transparency.py`；`tui/__main__.py` 只跑 startup 透明化定向；`host/tools.py` → `test_action_tools.py`；R7 透明化接入 shell/ops/cli/doctor/theme/tools/backup 路由；插件目录改动跑 `tests/plugins` discover 与 fcitx/greeter/niri 专项。TUI 快速定向：`flows/upgrade.py` → `test_upgrade_probe.py`；
`flows/ops.py` → `test_shell_menu.py`；`cli.py` / `ops.py` → `test_cli.py`（`cli.py` 另加
`test_ai_specs.py`）+ shell ops/cli 定向子集 + `test_shell_menu.py` + `test_upgrade_probe.py` +
`tests/tui/test_tui.py` 的 `TestTextualIsolation` 与 CLI↔TUI 映射/移除确认两条；`system/clean.py` →
`test_config_scripts.py` + `test_text_width.py` + clean 渲染/空选三条 pilot；其余 `nyxuri/tui/`
仍跑 `tests/tui` 全量（约 6–7 分钟），保留为安全默认。

**公共 DI / reset seam**：环境用 `env.reset_environment()` / `set_environment()` / `environment_context()`；
manifest 与 compositors 发现支持 `root=` 注入并可 `clear_manifest_cache()` / `COMPOSITORS.reset()` 清缓存；
`system/clean.py` 无 import 期副作用（`HOME` 延迟读取，`reset_state()` 清运行标志）；
`system/i18n.py` 提供 `reset_language()`；`deploy/engine.py` 提供 `get_event_sink()` / `reset_event_sink()`。
编排/渲染 seam 同样公开：`host.theme` 的 `nyxuri_shell_ipc` / `mode_from_system` / `propagate` /
`noctalia_set` / `nyxuri_shell_dir`，`host.workflows` 的 `finish_successful_deploy` /
`phase_post_install_services`，`host.shell.shell_ipc_dir`，`host.doctor.run_cmd`，
`deploy.templates.render_templates`，`system.net.run_git_transfer` / `run_cancellable_process`，
`deploy.source_utils.git_output`，`tui.flows.core.run_outcome_task` 与 `TuiBackend.answer`，
`deploy.forms.open_forms_dir` / `open_child_dir`，`deploy.apply.phase_atomic_deployment`，
`deploy.engine.run_plugin_hook`，`TuiBackend.stream_tail` / `probe_sudo`，`SystemPane.run_bg` /
`post_refresh`，`WorkspaceScreen.plugin_action` / `form_action`。
测试优先打这些公开 seam，不直接读写私有缓存。

**服务层边界**：`nyxuri/ops.py` 是 CLI/TUI 共用的纯服务层（`audit_report` / `shell_snapshot` /
`shell_switch` / `shell_restart` / `missing_shell_packages` / `install_shell_packages`，以及纯行格式化
`audit_lines` / `shell_status_lines`），不含 `print`、`sys.exit` 与参数解析；CLI 的 `_print_audit` /
`_print_shell_status` 只负责打印共享行，TUI 只负责打印/捕获同一批行，两侧不再各存一份渲染实现。方向与静态
约束由 `tests/test_architecture.py` 断言。

## 核心测试覆盖（按功能）

| 功能领域 | 契约与测试形状 | 测试文件 |
|---|---|---|
| 形态机制（整型轴 + 槽位轴） | 四分支解析、写时序、槽位热插拔、单一 apply 路径重放、账本写入 | `tests/deploy/test_forms.py` |
| 桌面外壳路由与网关 | `active_shell` 路由、自研 Shell 崩溃回退告警、账本记录 | `tests/shell/runtime/test_shell.py` |
| Fcitx5 与输入法生态 | 雾凇方案挂载与预编译、皮肤解耦激活、深浅切换无损跟随、对等卸载 | `tests/system/test_fcitx.py` |
| 登录器模块 | Noctalia Greeter 安装、状态侦测、Polkit 规则、对等卸载 | `tests/system/test_greeter.py` |
| 主题同步中枢 | `nyxuri.host.theme` 动态同步 GTK3/4 与 Qt、原子写 INI | `tests/system/test_theme_sync.py` |
| 合成器与网关脚本 | `session-shell.sh`、`shell-action.sh` 动作分发契约与回退行为（含 held-Super 动作） | `tests/system/test_config_scripts.py` |
| Held-Super 显露 | Niri a11y keyboard-monitor 监听（mock D-Bus 服务集成）、Umbriel 物理 Super press/release 绑定、`super-key` IPC 与 `superReveal` 运行态显现 | `tests/shell/bar/test_super_key_watch.py`, `tests/shell/bar/test_super_key_reveal.py`, `tests/shell/bar/test_bar_runtime.py` |
| 原子部署与保留 | 文件/目录原子 swap、中断保护栈、`__custom__` 与 preserve 保留 | `tests/deploy/test_deploy.py`, `tests/deploy/test_manifest.py` |
| 勾选卸载与安全清除 | 依赖按需清理、受管壁纸清单过滤（绝不误删私人壁纸）、孤儿清理 | `tests/state/test_uninstall.py` |
| 系统安装模式探测 | System / Repo / Standalone 三模式识别与 PATH 遮蔽警告 | `tests/deploy/test_system_mode.py` |
| 硬件诊断与驱动中立 | PCI 设备分类、默认不强制 NVIDIA 环境变量、跨应用隔离 | `tests/deploy/test_hardware.py` |
| i18n 完整性约束 | AST 符号 vs `translations.toml`，无孤儿、无缺失，参数对齐 | `tests/test_i18n.py` |
| 包管理抽象与 Shelly 适配 | 后端分流、超时控制、取消不重试、Shelly 解析 | `tests/system/test_pkg.py`, `tests/system/test_deps.py` |
| 网络弹性 | HTTP 超时、直连下载校验、网络中断软降级 | `tests/system/test_network.py` |
| Python 架构边界 | 顶层/全 import（含 lazy）SCC 为空、package lazy 导入闭包、engine/host 方向、ops 无 print/sys.exit 且不依赖 cli/tui、TUI 不引用 CLI handler、manifest/roots 方向 | `tests/test_architecture.py` |
| DI 与 reset 公共 seam | TempEnv 公开 reset、env 注入/上下文、manifest/compositors `root=` 注入与缓存 reset、clean 无 import 副作用、engine event sink、i18n reset_language | `tests/system/test_env_reset.py`, `tests/system/test_text_width.py`, `tests/deploy/test_manifest.py`, `tests/deploy/test_mango_adaptation.py`, `tests/test_i18n.py` |
| Shell 扩展契约 | manifest 枚举 Python↔JS parity、action↔handler 可达、全局 id 唯一、manifest 文案 i18n、宿主 role 自注册/清理、动态跨插件装载、ARCH002、barWidget/compositor schema | `tests/shell/plugins/test_extensibility_contracts.py`, `tests/shell/arch/test_lifecycle_audit.py`, `tests/shell/plugins/test_plugin_decoupling.py` |
| 第三方 Host Contract | Python/JS 保留 target、id/domain/route/alias/action 冲突；add/update 回滚；Node parity | `tests/deploy/test_host_contract.py`, `tests/deploy/test_sources.py`, `tests/shell/plugins/test_host_contract.py` |
| Compositor 会话规则 | desktop/env/priority 真值表、嵌套优先级、niri/umbriel 等价、manifest 归一化 | `tests/shell/compositors/test_compositor_session_policy.py`, `tests/deploy/test_manifest.py`, `tests/shell/compositors/` |
| Sidebar 角色/视图 | 单一表别名矩阵、同边互斥/恢复、通用状态、SchemaDefs/Options 派生、页面落点 | `tests/shell/runtime/test_sidebar_policy.py`, `tests/shell/sidebars/` |
| 第三方运行时探针 | 隔离 HOME + headless Sway：默认关闭→overlay/bar widget 挂载→IPC→设置页→禁用卸载；缺工具 skip | `tests/shell/runtime/test_thirdparty_plugin_runtime.py`（驱动 `shell/scripts/dev/probe-thirdparty.sh`） |
| diff 路由 | `tests/check.py` 改动路由覆盖、测试自身变更与新增架构/扩展套件 | `tests/test_check.py` |

## 按改动选择测试

**严禁一刀切乱跑全量测试，禁止无谓耗时**：
- **默认一键路由**：直接跑 `python3 -m tests.check`（按 `git diff` 自动选取最小定向测试；支持 `--staged` / `--base REF` / `--dry-run`）。
- **纯文档 / 文本 / 规划改动**：免跑引擎测试；涉及相对链接或索引时仅需 `python3 -m unittest tests/test_ai_specs.py`（秒级）。
- **日常单域代码改动**：只跑上表对应的定向测试文件（秒级返回）。
- **发版或重大引擎重构全量把关**：
  ```bash
  python3 -m compileall nyxuri                                    # 语法/静态检查
  bash -n install.sh plugins/noctalia/*.sh plugins/niri/scripts/*.sh
  shellcheck install.sh
  python3 -m unittest discover -s tests -q                        # 全量行为契约
  HOME=$(mktemp -d) python3 -m nyxuri test                        # 沙箱隔离部署
  ```

## 同步型测试门禁与对抗性验证（架构重塑卷新增）

- **禁新增「手工同步」型测试**：凡断言两处副本必须人工保持一致的测试（如旧
  `UnitCatalog.qml` 手写镜像的同步测试）视为伪解耦信号，不予合入；存量此类测试
  随 S0 改造为构建期代码生成或运行时发现。
- **宣称必须配对抗性测试**：任何「零宿主改动 / 自动发现」类架构宣称，须以真实
  临时插件做端到端断言（塞入 → 发现 → 启用 → 移除，全程零宿主文件改动），
  不得以目录存在或字符串匹配充当证明。
- **契约宣称配行为断言**：wiki 写明的账本字段语义、状态机分支，测试断到同一级别
  （范式：`tests/test_ai_specs.py` 的形态契约测试）——链接门禁查得出
  死链，查不出语义失实。
- **配置 schema 冻结门禁**：`tests/shell/bar/test_d4a_bar_config.py::SchemaFreezeTest`
  断言 `ConfigMigrations.js` 不存在、`ConfigService.schemaVersion = 8` 与
  `PersonalizationConfig.loadFromObject` 直接读取解析树；`test_fuzz_config.py` /
  `test_config_stores.py` 锁定无迁移路径与旧键不迁移。
- **视觉回归基线**：组件层用 `python3 shell/scripts/dev/showcase/render_m3e_showcase.py --suite all`
  渲染 8 张离屏基准图，重构前后必须逐像素一致；整机层在 headless Sway/Quickshell 下依次截图
  desktop、dashboard、quicksettings、settings（home/theme/account/plugins）、clipboard、spotlight、
  power-menu、lock 并做像素 diff，除时钟、持续波形动画、动态系统/加载状态与环境错误横幅外须零差异。
- **模块化行为测试（零包袱收尾）**：抽出的纯逻辑 JS 模块用真实 Node 执行断言，不用源码字面匹配代替行为：
  `test_personalization_bar.py` 以 mock host 跑 `PersonalizationBar` 的归一化、CRUD、稀疏写与编解码，
  `test_personalization_bar_style.py` / `test_personalization_lifecycle.py` 覆盖样式解算与 mergeDirty/save/finishLoad；
  `test_clipboard_keys.py` 穷举覆盖层键控优先级与动作派发；`test_bar_model.py`、`test_network_math.py`、
  `test_system_monitor_math.py`、`test_clipboard_view.py`、`test_clipboard_state.py`、`test_clipboard_service_helpers.py`、
  `test_clipboard_structure.py`、`test_weather_data.py`、`test_weather_scene_math.py`、`test_weather_scene_renderer.py`、
  `test_weather_location.py`、`test_weather_view_math.py`、`test_plugins_page_math.py`、`test_template_grid_math.py`、`test_bezier_curve_math.py`、
  `test_bar_layout_engine.py`、`test_file_picker_math.py` 同形。QML 宿主侧保留公开函数/属性 facade，静态契约测试经 `tests/shell/_pc.py` 读取模块源码；
  `NetworkService._ipv4ToUint/_uintToIpv4`、`SystemMonitorService.allocateConsumerId/_readSwapMeminfo`
  仍留在 QML，保证既有抽取型测试与运行期调用点不变。
- **bar 运行态探针**：headless Sway（`XDG_RUNTIME_DIR=/r`、pixman、1280×720）会话内运行
  `tests/shell/bar/test_bar_runtime.py`，真实驱动 `probe-bar.sh` 的六种样式、自隐藏 lane、tray SNI pin/unpin、
  settings sweep、island OSD/keyboard OSD；通过时 `Ran 1 test ... OK`（约 183s），不依赖 weston。
- **offscreen `qml` 探针输出**：Qt 6.12 的 `qml` runner 在非 TTY 环境下可能吞掉 `console.log`；`test_m3e_controls.py`
  与 `test_m3e_motion.py` 在子进程 env 中显式设置 `QT_ASSUME_STDERR_HAS_CONSOLE=1`（等价 `QT_FORCE_STDERR_LOGGING=1`），
  保证 probe JSON 稳定到达 stdout/stderr，而非被误判为「无输出」失败。
