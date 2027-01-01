# 测试契约 (Testing Contract)

> 本页是 Nyxuri 测试与验证体系的唯一契约：以 `tests/` 源码与 `tests/check.py` 为准，性能棘轮见 [shell/performance-contracts](shell/performance-contracts.md)。

## 1. 隔离与环境铁律

- **真实目录零写入**：所有测试必须经 `tests/utils.py:TempEnv` 隔离 `HOME` / `XDG_*` 并重置模块缓存（`reset_environment()`、`clear_manifest_cache()`、`COMPOSITORS.reset()`、`reset_event_sink()`），严禁碰触真实 `~/.config` / `~/.local` / `~/.cache`。
- **宿主机零 GUI 启动**：严禁在宿主机直接拉起真实 Quickshell、Weston、Sway、Niri 或桌面窗口；依赖外部二进制（`niri`/`quickshell`/`matugen`/`weston`）的用例必须显式 `skipTest`/`skipUnless`。
- **参考树隔离**：`references/`、`shell/references/` 不参与扫描与测试。

## 2. 三档分级契约

日常只跑快档，重探针不混入默认路径：

| 档位 | 入口 | 耗时量级 | 内容 |
| --- | --- | --- | --- |
| **fast**（默认） | `python3 -m tests.check`（及 `Stop` 钩子） | ~10s | 架构边界、`test_ai_specs`、静态性能/熵棘轮、`test_i18n_catalog`、`test_refactor_cleanup`、核心 Node/Python 契约 |
| **unit**（按需全量非 GUI） | `python3 -m tests.check --full` / `unittest discover -s tests/shell` | ~45s（133 文件） | 全部纯 Python、Node JS 行为与静态契约（不含 GUI/合成器探针） |
| **probe**（手动/隔离容器） | `probe-bar.sh`、`probe-thirdparty.sh`、`ShellPresentationTests`、`tests/tui` | 数分钟 | headless Wayland 渲染、真实挂载/IPC、Textual pilot（约 6–7 min） |

## 3. 写法准入与禁令

1. **优先真行为**：JS 纯逻辑用真实 `node` 执行；Python 部署/状态/CLI 用 `TempEnv` 跑真实路径；外部命令必须断言参数数组形状。
2. **禁新增脆弱字面快照**：不要用「去空格源码字符串匹配」锁死实现细节（重构必报假红灯，如 `HotCorners` 与 `ClipboardService` 曾反复踩坑）。结构性约束走架构/棘轮单测，行为约束走 Node/`TempEnv`。
3. **禁新增历史坟场清单**：不要持续堆积「某个已删文件不存在」或手工镜像副本同步测试（仅允许极少数防退役核心工具回潮的门禁，如 `test_dev_tooling_paths.py`）。
4. **Mock 紧贴源模块**：被测代码用函数内懒加载，测试 `patch` 源模块或公开 DI seam（`env.reset_environment` / `COMPOSITORS.reset` 等）；验证函数本身永不 mock（例：`Popen` 后测 `/proc/<pid>/cmdline` 必须用真实子进程并轮询等待）。
5. **宣称配对抗测试**：「零宿主改动 / 自动发现」类契约须以真实临时插件做端到端断言。
6. **offscreen `qml` 日志**：Qt 6.12 非 TTY 下可能吞掉 `console.log`，探针子进程显式设 `QT_ASSUME_STDERR_HAS_CONSOLE=1`。

## 4. 目录归属契约

| 目录 | 只放什么 |
| --- | --- |
| `tests/` 根 | `check.py` 路由、`test_architecture.py`、`test_ai_specs.py`、`test_cli.py`、`test_i18n.py`、`test_plugin_model.py`、`test_lock.py` |
| `tests/deploy/`、`tests/state/`、`tests/system/`、`tests/tui/` | 引擎部署/形态/host contract、快照与卸载、系统供给/脚本契约、Textual pilot |
| `tests/shell/arch/` | 纯 Shell 架构边界、生命周期审计、静态棘轮与退役防回潮（不含离线工具自测） |
| `tests/shell/tooling/` | `shell/scripts/dev/{benchmark,inventory}/` 离线工具自测 |
| `tests/shell/{bar,clipboard,compositors,config,media,plugins,runtime,sidebars,theme,ui,weather}/` | 按功能域归属的 Node 行为、运行时契约、UI 视觉门禁与扩展探针 |

## 5. 权威工具地图

| 工具 | 职责 | 档位 |
| --- | --- | --- |
| `tests/check.py` | 主力 diff 路由（默认 `fast`，`--full` 跑全量，`--dry-run` 预演，`Stop` 钩子入口） | 主力 |
| `shell/scripts/dev/check.sh` | Shell 本地检查（`qml-format`、`shellcheck`、`lint-qml.sh`、`audit-lifecycle.py`；`--full` 委托 `unittest discover`） | 日常 |
| `shell/scripts/dev/audit-lifecycle.py` | `ARCH001–002` 与 `LIFE001–008` 静态边界审计 | 日常 |
| `shell/scripts/dev/probe-bar.sh` + `probe-bar.qml` + `fake-sni.py` | Bar/Island/Tray 运行态探针 | probe |
| `shell/scripts/dev/probe-thirdparty.sh` + `probe-thirdparty/` | 第三方插件隔离挂载/IPC/设置/卸载闭环 | probe |
| `shell/scripts/dev/showcase/render_m3e_showcase.py` | M3E 组件离屏基准图渲染 | 视觉 |
| `shell/scripts/dev/render_readme_shots.py` | 整机展示截图（配合 `ui-verify`） | 视觉 |
| `shell/scripts/dev/inventory/` & `shell/scripts/dev/benchmark/` | 静态资源盘点与隔离容器性能基准（待 `qs-rs` 复测时复用） | 离线 |

*(遗留 R5 分类脚本 `run-tests.py` 已退役，由 `tests/shell/arch/test_dev_tooling_paths.py` 防回潮。)*

## 6. 常用命令

```bash
python3 -m tests.check                                    # 默认快验（~10s）
python3 -m tests.check --full                             # 显式跑全量定向/discover
python3 -m unittest tests/test_ai_specs.py                # 纯文档链接/索引闭包（<0.1s）
python3 -m unittest discover -s tests/shell/tooling -t .  # 离线工具自测
HOME=$(mktemp -d) python3 -m nyxuri test                  # 隔离沙箱部署
```

- GitHub Actions（`.github/workflows/tests.yml`）当前保持 `workflow_dispatch` 手动触发，日常防反弹以本地 `tests/check.py` 与 `Stop` 钩子为主。
