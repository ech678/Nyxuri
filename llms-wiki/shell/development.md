# Nyxuri Shell — 开发与调试指南

## 当前架构与调试入口

Nyxuri Shell 在 R4-C 阶段移除了自有 C++ 代码和 CMake 构建链，目前使用 **QML、JavaScript 和外部脚本**。
统一运行入口位于 `shell/nyxuri-shell`（与 `shell.qml` 并列位于根目录）。

按改动选择下面的检查方式：

### 1. 静态检查与测试（无图形会话）

```bash
# 语法与编译检查
python3 -m compileall nyxuri tests shell/scripts

# 按改动路由的最小定向测试（全量含 Qt/Quickshell 集成段，见 tests/check.py）
python3 -m tests.check

# 生命周期与架构矩阵静态审计（0 违规约束）
python3 shell/scripts/dev/audit-lifecycle.py --root shell --scope all --check
```

资源探针只在一次性隔离容器内运行。它把 `/proc` 进程树采样与 QML/JS 静态资源
清单分开记录；宿主机不要直接调用 Shell、`qs`、Weston 或其它桌面入口。容器内的
入口示例（`/workspace` 为只读仓库挂载，`/results` 为独立结果挂载）：

```bash
python3 /workspace/shell/scripts/dev/inventory/resource_probe.py \
  --pid "$SHELL_PID" --qml-root /workspace/shell --samples 6 --interval 1 \
  --output /results/resource-probe.json
python3 /workspace/shell/scripts/dev/inventory/resource_report.py \
  /results/resource-probe.json --output /results/resource-report
```

`resource-probe.json` 的 `runtime.samples` 是容器内实时观察（RSS/PSS/Private、进程、
线程、fd、CPU ticks、page fault、I/O 和 cgroup memory）；`static_qml` 仅是源码计数，
不能替代 Loader/Timer/Process 的运行态证据。`resource-summary.json` 保留首末样本与
增量，缺失值为 `null`，不会伪装成零；`resource-summary.md` 供人工审阅。长稳态和
100 次开关循环应在同一容器中多次调用探针，并保留原始 JSON 与日志。

### 2. 容器内启动与 IPC 交互

性能调查期间不在宿主桌面启动调试实例。以下命令仅在私有 Wayland/D-Bus 容器会话内执行：

```bash
# 隔离前台启动（详细日志流）
shell/nyxuri-shell -v

# 观察实时日志流（另一终端）
qs log --path ./shell --follow

# 检查当前暴露的 IPC 接口
qs ipc --path ./shell show

# 向调试实例派发动作（观察面板弹起与按需析构）
qs ipc --path ./shell call power-menu toggle
qs ipc --path ./shell call spotlight toggle
qs ipc --path ./shell call lock open

# 结束调试实例
qs kill --path ./shell
```

### 2.5 Bar 运行态探针（布局 NaN / compiled empty 专用）

字符串断言拦不住布局求值问题。Bar 改动须在隔离容器的 Wayland 会话内跑探针；下面的 `--session` 指容器会话，不是宿主桌面：

```bash
shell/scripts/dev/probe-bar.sh --json                 # 自动：weston > 当前 Wayland 会话
shell/scripts/dev/probe-bar.sh --json --session       # 现有图形会话，无窗口，私有 HOME/XDG
python3 -m unittest tests.shell.bar.test_bar_runtime             # 无 Wayland 时显式 SKIP
```

探针把 `BarContent` 装进隔离 shell，逐档六套 `stylePreset` 与 `fused`/`capsule`/`flat`
部件样式重建，断言 active `Loader.Ready`、无 pending/failed、几何有限且中段居中、
岛可见，并扫描 TypeError/ReferenceError/compiled empty。退出码 2 = 环境跳过，不是通过。

配置契约：**schema 8 是唯一 TOML 格式**（`ConfigService.schemaVersion = 8`）。
`ConfigMigrations.js` 与 v2–v7 迁移链已删除，旧键/旧 id/旧别名不迁移；契约测试见
`tests/shell/bar/test_d4a_bar_config.py`、`tests/shell/runtime/test_config_stores.py` 与
`tests/shell/runtime/test_fuzz_config.py`。

### 2.6 开发期热重载

```bash
shell/scripts/dev/hot-reload.sh                # 自动：插件变更 -> plugin rescan；宿主 QML 变更 -> restart
shell/scripts/dev/hot-reload.sh --dry-run      # 只打印动作，不派发
shell/scripts/dev/hot-reload.sh --plugins-only # 只处理 shell/plugins/** 热重载
qs ipc call plugin rescan                      # 手动触发重扫（第三方 + 一方插件 QML）
```

- **第三方 `~/.local/share/nyxuri/plugins/**`**：inotify 写源自动重扫（`inotifywait` 可用时）；无 inotify 用 `plugin rescan`。`sourceRevision` 取 manifest + 全部 `.qml`/`.js` 内容哈希。
- **一方 `shell/plugins/**`**：写源后 `plugin rescan` 即可无重启重载该插件 QML（`sourceRevision` 取 manifest + `.qml`/`.js`/`qmldir` 元数据哈希）；`hot-reload.sh` 轮询自动触发。
- **宿主 QML（`shell.qml`、`services/`、`commons/`、`ui/` 等）**：不做进程内重载；`hot-reload.sh` 检测到变化后调用 `NYXURI_DEV_RESTART_CMD`（若设置）或 `nyxuri shell restart`。仅改 Python CLI/引擎代码时重启 CLI 进程即可。
- 真实验证：`tests/shell/runtime/test_hot_reload.py`（watcher 分派 dry-run）与 `tests/shell/plugins/test_plugin_scan_protocol.py::PluginSourceRevisionTest`（一方/三方 revision 变化）；`probe-thirdparty` 覆盖第三方 V1→V2。

### 3. 用户实机验收：双 Shell 切换

以下操作改变当前桌面，仅供用户主动验收时执行。自动性能调查不得在宿主执行：

```bash
# 检查当前双轨状态
nyxuri shell status

# 硬重启当前正在跑的外壳（谁在跑重启谁；锁屏与无图形会话拒绝；快捷键 Mod+Alt+R）
nyxuri shell restart

# 平滑切换至 Nyxuri Shell（停止旧端 -> 启动新端 -> 3.0s 探测就绪 -> 失败回滚）
nyxuri shell set custom "$PWD/shell/nyxuri-shell"
nyxuri shell switch nyxuri-shell

# 验证六大标准动作（快捷键或命令行）
nyxuri-shell --action session        # 呼出会话菜单
nyxuri-shell --action launcher       # 呼出应用搜索
nyxuri-shell --action lock           # 锁屏
nyxuri-shell --action restart        # 硬重启当前外壳（与 Mod+Alt+R 同一入口）

# held-Super 显露生产者通道（未声明 super-key-a11y 的合成器绑定/手工调试；声明该能力的 Niri 由 SuperKeyService 自动监听）
nyxuri-shell --action super-down     # 按下 Super（GlobalStates.superDown=true）
nyxuri-shell --action super-up       # 松开 Super（GlobalStates.superDown=false）

# 随时一键平滑切回 Noctalia
nyxuri shell switch noctalia
```

## 性能基准

宿主只编排 Podman，不启动图形进程：

```bash
python3 shell/scripts/dev/benchmark/benchmark-shell.py \
  --runs 10 --ipc-runs 20 --steady-seconds 600 --reclaim-cycles 100 \
  --profile default-full --output /tmp/nyxuri-benchmark
```

runner 使用 Sway headless/pixman；默认 Bar 需要 layer-shell，Weston headless 不能代替这项验证。代码只读挂载，HOME、XDG、Wayland 和 D-Bus 均在容器内隔离。热启动仍经过生产 wrapper，并复用 run-0 的预热缓存；不再绕过 wrapper 直接调用 `qs`。源码静态计数、已登记对象的 live census 和 `/proc` 采样必须分开报告。

## 日常开发循环

每轮回答：现在什么能用，这一轮证明什么，失败回到哪里。

1. 查看工作区与 `git status`，确认基线绿再动工。
2. 选择一个功能域，遵守 `shell.qml`、`commons/`、`ui/`、`services/`、`plugins/` 五层结构；插件的 `manifest.toml` 与代码同目录（参见 [架构边界矩阵](architecture-matrix.md)）。
3. 修改 QML/JS，按影响选择定向测试；真实启动和预览仅在第 2 节的隔离容器中进行。
4. 更新 ROADMAP 与受影响的 Wiki 页面。

## 国际化与字典更新

Nyxuri Shell 使用 TOML 字典保存多语言文案：

```bash
# 扫描源码并生成语言包（TS 输出仅作审阅，运行时只读 TOML 词典）
python3 shell/scripts/dev/compile-i18n.py \
  --input-dir shell/commons/i18n --output-dir /tmp/nyxuri-i18n
```

## 调试层次与检查

| 改动/问题 | 调试方式 | 注意 |
| --- | --- | --- |
| QML 布局/动画/文案 | 真实 Niri 预览、日志、保存热重载 | 对照上游几何与动画；只格式化改动文件 |
| 跨层引用/边界违规 | `audit-lifecycle.py --check` | 严禁 `commons/`、`ui/` 包含副作用，严禁插件跨域越界 |
| Niri IPC 与通信 | `test_display_preview.py` / `NiriDriver.qml` | 必须通过 `CompositorDriver` → `NiriDriver` 单一运行时入口，禁止直接连接底层 Socket（`niri` argv 字面量仅许存在于 `NiriDriver.qml`；配置域 Python 工具 `niri_config.py`/`display_preview.py` 为登记例外） |
| 后台/关闭/切换 | 完整退出/重启、进程与连接观察 | 退出限时 2.5s 优雅终止，停用必须真实销毁 Process / Timer |
| 锁屏/多屏/通知 | 真实原版 Niri 会话验收 | 遵循 Wayland 安全锁屏与会话互斥契约 |
| 宿主命令/部署 | TempEnv 行为测试、参数数组断言、沙箱部署 | 不写真实 ~/.config，不通过源码字面匹配冒充行为测试 |

## 生命周期与副作用治理规范

持有后台任务的 QML/JS 组件须遵守以下创建、运行和释放规则：

| 代号 | 检查项 | 治理契约与修复要求 |
|---|---|---|
| `ARCH001` | 分层边界违规 | 必须遵循 `shell.qml`（装配）→ `plugins/` → `services/` → `commons/`/`ui/` 的单向依赖边界，`commons/` 与 `ui/` 绝对纯净 |
| `ARCH002` | 动态跨域装载 | `Qt.resolvedUrl`/`Qt.createComponent`/`Loader.source` 字面量路径不得指向 `plugins/<other>/`；宿主与插件都不得按插件文件路径装载组件，共享能力放 `services/`/`commons/`/`ui/`；由 `test_lifecycle_audit.py` 与 `test_extensibility_contracts.py` 覆盖 |
| `LIFE001` | 缺少 owner 声明 | `ActionGateway.execute(args, owner)` 必须传入非空 owner 标识 |
| `LIFE002` | 缺少销毁/清理路径 | 创建 Process、网络请求、长期订阅、周期 Timer 的组件必须具备释放钩子 |
| `LIFE003` | 纯展示层副作用 | `commons/` 与 `ui/` 严禁 Process、FileView、XMLHttpRequest、环境读取及业务服务引用 |
| `LIFE004` | 直接外部命令执行 | `shell.qml` 与 `plugins/` 视图严禁直接调用 `Quickshell.execDetached`，必须走 `ActionGateway`（合成器驱动插件 `plugins/niri/Driver.qml`、`plugins/umbriel/Driver.qml` 的 argv 真相地除外） |
| `LIFE005` | 可选依赖无降级 | 可选插件导入必须具备能力检测与降级提示，缺失时不崩溃 |
| `LIFE006` | 仅通过 visible 隐藏 | 弹窗与面板停用时必须真实卸载或断开流（`active: false`），禁止仅用 `visible: false` |
| `LIFE007` | 事件循环空转 | 禁止 `Timer interval: 0` 隐式空转；帧级批处理统一走 `Qt.callLater` |
| `LIFE008` | UI 层直接 I/O | `plugins/` 视图与 `shell.qml` 顶层装配禁止持有 `FileView`/`Process`；I/O 归 `*Service/*Config/*Backend/*State/*Catalog` 域文件或显式 allowlist，用户意图经 `ActionGateway` 派发 |

跨层与扩展门禁（`tests/shell/plugins/test_extensibility_contracts.py`、`tests/shell/plugins/test_host_contract.py`、`tests/shell/compositors/test_compositor_session_policy.py`、`tests/shell/runtime/test_sidebar_policy.py`）：manifest 枚举 Python↔JS parity、action↔handler 可达、宿主 role 自注册/清理、第三方 Host Contract 与 Python 镜像 parity、barWidget/compositor schema、sidebar 单表与别名矩阵、动态跨插件装载为 0。Python 侧全 import SCC 为空由 `tests/test_architecture.py` 钉死。第三方真实挂载闭环用 `shell/scripts/dev/probe-thirdparty.sh`（隔离 HOME + headless Sway；缺 `sway`/`qs`/`dbus-daemon` 时对应测试 skip）。

```bash
# 一键静态与生命周期集成检查
./shell/scripts/dev/check.sh
