# Operation Map — 全部 CLI 命令

> 命令分发在 `nyxuri/cli.py` 的 `COMMANDS` dict。退出码自动传播。
> KM3.5 起 `COMMANDS` 收敛为 20 键；S1 起新增 `add` / `remove`、`update` 参数分派；
> 仓库管理阶段新增分组动词 `repo`（= 23 键 = 20 活动词 + enable/disable 长动词 + help）；
> 工具通道新增 `tool`（= 24 键；共享 resolver 声明化后保留的 CLI 入口）；
> 旧命令别名 ×12 与倒计时表已处决——旧名就是普通 unknown command。
> KM5：`install.sh` 退役为一次性引导（无参数透传，常驻入口 = `nyxuri/launcher.sh`）；
> `migrations/` 与 nyxniri 兼容层（别名 / `NYXNIRI_*`）处决。
> T2 M3 起：裸 `nyxuri`（tty）在进程内交接 Textual 面板（`nyxuri/tui/`）；
> python-textual 缺失时先问一次（走 pkg 机直装，装成即原地进面板），
> 拒绝或装败打印指引留在行式动词模式（软依赖，无旧屏回退）。

## 插件动词（生命周期契约见 plugin-model §5；第三方落位见 manifest-schema 第三方章）

| 命令 | 干啥 |
|---|---|
| `list [plugin] [--json]` | 插件全景（开关状态 × 当前形态），或单个插件详情（manifest 声明 × 账本记录 × 对账态）；`--json` 输出含第三方来源元数据 |
| `on <plugin> [--form <name>]`（等价 `enable`） | 启用插件：依赖闭包披露 → 缺失包披露确认（repo/AUR/Flatpak 按 manifest 三方分流）→ 事务落账 + `plugin-changed` 事件 |
| `off <plugin> [--cascade]`（等价 `disable`） | 停用插件：反向依赖强阻断（显式 `--cascade` 才级联）→ 自定义入 Vault → 实机抹白；报告列明幸存外部文件与保留的包 |
| `use <plugin> [list\|<name>\|save <name>\|edit <name>\|delete <name>\|slots\|slot <axis> <name>]` | 形态动词（R0-2 杀词并轨）：整型形态轴裸值直切，`slot` 子动作切槽位轴，`save`/`edit`/`delete` 管用户私有形态 |
| `repo <list\|add\|edit\|remove\|enable\|disable\|refresh\|browse>` | 插件仓库管理：订阅/编辑/启停/删除 Git 合集仓或本地只读目录，按 5 分钟 TTL 刷新镜像缓存并离线浏览索引（内置 `official` 仅为可选预设，默认禁用、不自动拉取、可删可恢复） |
| `add <git-url[#subpath]\|local-dir\|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]` | 安装第三方插件（S1）：支持直填 URL/本地目录、合集仓 `#subpath`/`--path`、`--ref` 分支与已缓存仓库 `<repo>/<plugin>` 解析；clone/copy → staging → 预读 id（简洁裸名或 reverse-DNS，保留前缀拒绝）→ id 冲突拒绝 → 落位 `~/.local/share/nyxuri/plugins/<id>/` → **校验即加载**（loader 拒绝即整体回滚）→ 来源记账（账本 `sources` 键）；默认停用，`--enable` 顺带走 `on`；绝不执行包内代码、无 hook、无 sudo |
| `remove <plugin> [-y]` | 移除第三方插件（仅第三方，官方拒绝）：停用（按所有权账本撤回生活区；输出 off 明细与 Vault 路径，失败即中止）→ 非原始目录（本地安装 / 脏工作树）时间戳备份到 `data_dir/trash/`、纯净 git 树直接删除 → 账本痕迹全抹（记录 / 来源 / 形态槽位） |
| `update <plugin> [-y] \| --check [<plugin>] [--json] \| --all [-y] [--json]` | 更新第三方插件（仅带 git 来源者）：`--check` 非破坏性检查；`--all` 批量更新；单插件 fetch → 拒绝非 fast-forward → diff 预览确认 → ff-only 合并 → **校验即加载**（失败自动回退到原 commit）→ 来源 commit 更新 → 启用中插件经唯一事务管线重新应用；重部署失败会输出失败步骤并标记 `redeploy_ok=false` / `redeploy_error`（CLI 非零退出） |
| `doctor [plugin] [--json] [--no-color] [--strict]` | 插件三态对账（`Synced` / `Drifted` / `Ghost`）；无参时在对账表后附加系统体检段（`sysdoctor`）；`--json` 机器可读，`--strict` 将警告升为失败 |

切换前披露、切换后交报告是产品定论：`plan_on` / `plan_off`（只读）供界面披露，
写入只走 `transaction.plugin_on` / `plugin_off` 唯一事务路径。
第三方生命周期编排住 `nyxuri/deploy/sources.py`（deploy 域；transaction 是唯一编排层）；
`update` 撞名裁决 = 参数分派——带位置参数（插件 id）
即第三方插件更新，无参旗标路径仍是引擎自更新。

## 领域动词（现行保留的 CLI 面；已处决命令见文末）

| 命令 | 干啥 |
|---|---|
| `install [full\|config]` | 旧世界整装流水线（配置 + 壁纸插件 + 钩子重放）；后由 `on <plugin>` 接管；部署前自动快照路径进入完成摘要 Notice |
| `update [--force\|--no-deploy] [--to <tag\|commit>]` | 拉新版本 + 重新部署（KM5：线性迁移机制已清算，账本即真相）；`--to` 锁到指定版本（system 模式 → 提示 pacman）。部署走所有权 carry（#139）：用户改动与自放文件原样搬入、Ghost 插件冻结并提示 `on` 收编；`--force` = 采纳模板侧（payload 名全部认领 + 账本重登记），不是清剿；部署前自动快照路径进入完成摘要 Notice。**S1 参数分派**：带位置参数（插件 id）时此命令改走第三方插件更新，见插件动词表 |
| `theme [toggle\|dark\|light\|sync\|status [--json]]` | 原生切换/同步深浅主题（纯 Python 调度 gsettings、GTK settings.ini、Noctalia IPC 与 Kitty 信号）；`status --json` 输出分源探针 |
| `shell [get\|set <noctalia\|nyxuri-shell> [bin_path]\|switch [\|bin_path]\|restart\|deps [-y]\|status [--json]]` | 查看或切换桌面外壳运行插槽；`deps [-y]` 检查并安装核心运行依赖；`restart` 硬重启当前正在跑的外壳（谁在跑重启谁，锁屏/无图形会话/双端残局拒绝，不改账本偏好）；`status --json` 为机器可读快照。**[EXPERIMENTAL]** nyxuri-shell 开发中，输出带实验性警告 |
| `tool [--exec\|--json] <action> [args...]` | 工具动作解析（`launcher` / `translate` / `wallpaper-picker`）：默认打印解析路径；`--exec` 按解析结果分派执行（含 manifest `args`，供 `nyxuri-shell`/`shell-action.sh` 经 `action-tools.sh` 共用）；`--json` 输出来源/路径/args。顺序：启用插件 `[[tools]]` 声明 → 兼容 legacy 目录名扫描（deprecated）→ `PATH`；未找到退出 1，未知动作退出 2 |
| `deps [core]` | 装软件包：核心依赖勾选单（可选软件供给面已随 R0-2 步 5 处决，插件装包走 `on <plugin>`） |
| `pkg <install\|upgrade\|remove\|search\|info\|installed>` | 包管理直通（Fish 与安装器共用）；搜索支持 `aur` / `pac` 前缀 |
| `clean [-n] [--only <任务>]` | 缓存清理；`-n` 只预览，Fish 的 `clean` 指向此入口 |
| `snapshot [note\|list\|delete [index]]` | 存档当前配置并打印快照路径 / 列出 / 删除快照 |
| `rollback [index] [--keep-custom]` | 从存档恢复，可选保留自定义文件 |
| `uninstall [--all]` | 卸载（勾选式）；`--all` 跳过勾选直达全选（配置不归档） |
| `bug` | 导出诊断报告 |
| `test` | 开发者沙箱部署测试（`HOME=$(mktemp -d) python3 -m nyxuri test` 的落点；install.sh 已不透传参数） |
| `help` | 用法 |

`update` 的重启（命令行与控制面板两条路径都算）一律 `os.execve` 回常驻启动器
`nyxuri/launcher.sh`（`nyxuri/system/env.py:exec_cli`）——repo / standalone 模式下只有 launcher 会把
引擎塞进 `sys.path`，自己拼 `python -m nyxuri` 离开仓库根目录就必炸（#138）。

## 已处决（KM3.5 + KM5 + R0-2 + R0-3，调用即 unknown command）

KM3.5：`deploy` `backup` `restore` `purge` `recommended` `apps` `wp` `wallpapers`
`report` `-h/--help`，以及幽灵指针 `greeter` `fcitx` `gtk` `fisher`。
（`remove` 曾在此处决——S1 以第三方插件生命周期语义复活为全新动词面，
见上方插件动词表；非幽灵指针。）
KM5：系统软链与用户端别名 `nyxniri`、`NYXNIRI_*` 环境变量回退（原「兼容别名」节随
`migrations/` 清算一并处决——一个变量一个前缀 `NYXURI_*`）。
替代能力：`on/off <plugin>`（插件能力，装包同路）、`snapshot`/`rollback`/`uninstall`（状态域）、
`bug`（诊断）；壁纸能力 = `on wallpapers`
（外部大包走 `plugins/wallpapers/hooks/install-pack`）。
R0-2 步 5：`deps apps`（可选软件菜单）处决——推荐软件不再有专用安装入口，
`deps` 收敛为核心依赖勾选单（`deps [core]`）。
R0-3：`preset` 命令别名与 `on --preset` 旗标处决——形态切换入口收敛为 `use`，启用形态参数收敛为 `--form`。
