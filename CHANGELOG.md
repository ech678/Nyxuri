# Changelog

此文件记录 Nyxuri 每个版本中用户可感知的重要变化。

格式参考 [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)，
版本号遵循 [Semantic Versioning](https://semver.org/spec/v2.0.0.html)。

## [Unreleased]

### Added
- 新增插件仓库与第三方插件管理：`nyxuri add` / `remove` / `update`（`--check` 非破坏性检查、`--all` 批量更新、失败自动回退）与 `nyxuri repo`（订阅、启停、刷新、离线浏览）。
- 新增 Umbriel 合成器支持：按会话自动激活，配置写入 Umbriel 原生 `--overrides` 层，并接入游戏模式、事件与动作。
- `nyxuri shell restart`：硬重启当前正在跑的外壳（自动判定 Noctalia / Nyxuri Shell，锁屏、无图形会话与双端残局拒绝，不改外壳偏好）；快捷键 `Mod+Alt+R` 与 `nyxuri-shell --action restart` 共用同一入口。
- `nyxuri-shell --ipc <target> <method> [args…]`：供合成器绑定与外部脚本调用的统一 IPC 网关。
- AUR 上架 `nyxuri-git`：`paru -S nyxuri-git` 一次装好管理引擎、配置插件与 Nyxuri Shell，此后更新交给 pacman。
- 新增 `nyxuri tool` 工具解析入口；`doctor`（支持 `--strict`）、`theme status`、`shell status` 新增 `--json` 输出。
- Niri 与 Umbriel 新增按住 Super 显示状态栏（`held-Super reveal`）。

### Changed
- 裸 `nyxuri` 现在直接打开全新交互面板（概览 / 插件 / 形态 / 系统四工作区）；缺少 python-textual 时会询问是否安装，拒绝或装败时才停留在命令行动词模式，旧行式全屏菜单（主菜单、勾选清单、形态与插件工坊）整体退役。
- 无面板环境下命令动词按默认选项直接执行，不再弹出行式选择清单；安装与升级日志区重写，大输出不再越滚越卡。
- 配置目录 `units/` 更名为 `plugins/`；桌面软件不再随安装捆绑，配置插件统一走 `nyxuri on <plugin>`。
- 预设与零件概念并入插件形态字段：整型形态 + 槽位轴，统一由 `nyxuri use` 切换，旧的 `.active` 形态标记退役。
- Nyxuri Shell 按 Material 3 Expressive 重做界面与动效（设置页、侧栏、Bar/Island 与状态栏部件）；状态栏工作区、时钟、系统监控、电池、启动器与电源按钮恢复显示，支持三段布局拖放。
- Shell 的 GUI 调整只把真正改动的项写进覆盖文件；勿扰、仪表盘拖放等易变状态另存会话文件，`config.toml` 保持干净、可进 dotfiles。
- 深浅主题切换不再有固定等待，GTK 应用与 Kitty 终端几乎同拍翻转；Shell 编译缓存按源码内容与 Quickshell 身份隔离复用，启动更轻。
- 天气、Spotlight、Dock、通知、时钟、护眼与 Bar 资源等按需启动并在无人使用时释放，减少常驻开销。
- 上游 Clavis 残留单轨化：`CLAVIS_*` 环境变量、`clavis-*` 临时前缀、`clavis-palette:` 壁纸源前缀全部退役，统一为 `NYXURI` / `nyxuri`；`~/.config/niri/clavis/` 托管片段自动迁移至 `nyxuri/`。

### Fixed
- `nyxuri list` 表头与数据列错位，中英文都对齐。
- 设置页诊断导出引用失效服务而返回空内容；Spotlight 壁纸动作、资源监控缺失采样等不再报错或误报。
- 剪贴板、默认应用查询、插件扫描与 Niri 探测补齐超时与退出清理，取消后不再执行过期回调。
- 状态栏中段在窄屏被压到最左、部件重叠；默认左栏出现重复活动窗口；工作区与媒体封面默认样式、时钟显示已对齐。
- 状态栏右键样式面板恢复可用，并写入个人化配置。
- 从仓库或缓存运行 `nyxuri update` 重启后报 `No module named nyxuri`、新部署被跳过：重启现在回到常驻入口 `launcher.sh`。
- Niri 托管快捷键片段指向不存在的配置名：合成器快捷键统一经 `nyxuri-shell --ipc` 分发，layer-rule 命名空间与实际窗口对齐。

### Removed
- `deps apps` 推荐软件菜单、18 个仅包声明插件及对应 `deploy` / `detect` 清单字段移除，装包统一走 `nyxuri on <plugin>`。
- `preset` 命令别名、`on --preset` 旗标与形态旧兼容层移除；形态切换统一用 `use`，启用时用 `--form`。
- `nyxuri uninstall` 仅保留 `--all`；移除旧版配置自动迁移（v8 之前）与外设电池低电量提醒。

## [v4.0.0-alpha.2] - 2026-10-18

### Added
- 桌面全面单元化：每个部件（合成器、终端、输入法，以及 Shell 的状态栏、启动器、锁屏、通知等）都是可开关的单元，`nyxuri on/off <名称>` 一键启停、即时生效
- 新增交互式控制面板：直接运行 `nyxuri` 浏览、搜索并开关所有单元
- 新增 Mango WM 适配与多窗口管理器支持：保留 Niri 标准模板的同时，接入 Mango 窗口管理器配置、热重载与门户映射
- 安装菜单与部署流程支持窗口管理器互斥单选，并按当前运行环境自动首选，避免同时部署多个 WM 导致冲突

### Changed
- 桌面软件不再随安装捆绑：启用哪个单元，才安装它需要的软件
- `install.sh` 退役为一次性引导，常驻入口是 `nyxuri` 命令；旧软链会在下次运行时自动治愈重指
- 升级或重装管理器不会动你已部署的配置：对账用 `nyxuri list`，想应用新版本模板时再显式 `nyxuri install full`
- `Ctrl+Shift+C/V` 成为 Kitty 唯一复制粘贴路径：Windows 式 Ctrl+C/V 劫持与右键粘贴全部退役，按键还给终端程序
- 沙箱部署测试入口改为 `HOME=$(mktemp -d) python3 -m nyxuri test`（原 `./install.sh test` 随透传退役）

### Removed
- 移除 `nyxniri` 兼容层：旧命令、环境变量与别名全部退役，统一为 `nyxuri` / `NYXURI_*`
- 配置目录 `configs/` 更名 `units/`：目录即单元

## [v4.0.0-alpha.1] - 2026-10-07

### Added
- 新增划词翻译：`Alt+E` 在指针下方弹出 Material 3 译文浮窗，多渠道并行翻译；星环 System Tools 新增 Translate 入口打开渠道设置
- 自研桌面外壳 Nyxuri Shell 作为实验性功能已经加入到main分支：仍在开发中、已知问题较多、外观尚未完成，暂不推荐日常使用；`nyxuri shell` 可随时一键切回 Noctalia，已知问题清单随仓库发布

## [v3.1.0] - 2026-09-26

> 这是 3.x 系列的最后一个过渡版本。下个版本将正式迎来自研桌面外壳 Nyxuri Shell，并依然完整保留对 Noctalia V5 的双轨支持与自由切换。

### Added
- 项目与管理指令全局更名为 `nyxuri`，旧指令 `nyxniri` 与旧环境变量继续兼容并自动平滑迁移
- 新增预设零件（Parts）体系：窗口视觉特效与发光边框支持通过终端与双栏菜单单独装卸，无需重载全部配置
- Niri 特效零件新增 xray-blur 预设，降低半透明窗口的 GPU 渲染开销
- 常用浏览器支持按需开启可变刷新率（VRR），减少滚动与视频播放时的画面撕裂
- 新增 `nyxuri shell` 命令，支持查看当前桌面外壳并在默认外壳与自定义外壳间自由切换
- Kitty 终端 Ctrl+C 智能识别：有划选内容时复制并清除高亮，无选区时发送中断信号
- Kitty 支持鼠标右键直接粘贴剪贴板，关闭划词自动复制避免剪贴板被污染
- 锁屏状态下支持直接调节多媒体音量与静音

### Changed
- 默认不再指定 NVIDIA 驱动，并移除旧 Electron 显示设置；部分旧应用可能改用 XWayland
- 安装器和 Fish 使用同一套包管理规则，支持 Shelly，安装失败或超时会如实反馈
- 安装输入法不再顺带启用皮肤；皮肤设置即时应用且不重启输入法，卸载保留个人修改
- 安装 Fcitx5-Rime 时自动配置好雾凇拼音方案，无需手动初始化
- 未安装星环启动器时，应用快捷键自动回退至系统备选启动器
- 壁纸选择器与星环启动器直接读取系统调色板，色彩表现更一致
- 卸载壁纸时只移除项目自带素材，不再触碰用户的私人壁纸目录
- 启动时若自定义桌面外壳异常，自动弹出桌面通知并回退到 Noctalia 避免黑屏

### Fixed
- 修复深浅模式切换时输入法皮肤未动态跟随的问题，并防止未启动时意外唤醒后台进程
- 修复登录界面同步外观时误弹窗口索要管理员密码的问题
- 修复更新操作在自动确认模式下未创建备份快照的问题，更新前均会自动生成受保快照

---

更早版本（v3.0.5 及以前）的变更记录见 Git 历史与 GitHub Releases；旧版命令名 `nyxniri` 已于 v4.0.0-alpha.2 全部移除。
