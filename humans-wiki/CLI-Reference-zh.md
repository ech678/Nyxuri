`nyxuri` 管理安装、快照和系统诊断。交互式部署默认先在 `~/.config/nyxuri/backups/` 创建快照。

> 旧版 Bash 布局（v3.1 之前）的用户需先运行当前引导入口，再用以下命令。

---

## 插件管理

| 指令 | 作用 |
| :--- | :--- |
| `nyxuri list [插件] [--json]` | 列出插件的开关状态和当前形态，或查看单个插件详情；`--json` 附带第三方来源数据 |
| `nyxuri on <插件> [--form <形态>]` | 启用插件（先披露依赖与缺失包），等价 `enable` |
| `nyxuri off <插件> [--cascade]` | 停用插件——自定义文件收存、受管文件抹净，等价 `disable` |
| `nyxuri use <插件> [list\|<形态>\|save\|edit\|delete\|slots\|slot <轴> <变体>]` | 切换 / 管理形态（详见 [形态与槽位轴](Forms-zh)） |
| `nyxuri doctor [插件] [--json] [--no-color] [--strict]` | 插件三态对账（`Synced` / `Drifted` / `Ghost`）+ 系统体检；`--strict` 将警告升为失败 |
| `nyxuri add <git-url[#subpath]\|local-dir\|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]` | 安装第三方插件：克隆 → 校验 → 落位 `~/.local/share/nyxuri/plugins/` → 记录来源；不执行包内代码、无 hook、无 sudo |
| `nyxuri remove <插件> [-y]` | 移除第三方插件及其受管文件 / 来源记录 |
| `nyxuri update <插件> [-y] \| --check [<插件>] [--json] \| --all [-y] [--json]` | 更新第三方插件；`--check` 预览，拒绝非 fast-forward，校验失败自动回退 |
| `nyxuri repo <list\|add\|edit\|remove\|enable\|disable\|refresh\|browse>` | 管理插件仓库并离线浏览其目录 |

桌面上一切皆插件——壁纸也是：`nyxuri on wallpapers` 部署内置 fallback 到
`~/Pictures/Wallpapers`；完整视频包属用户内容，用 `plugins/wallpapers/hooks/install-pack` 安装。

---

## 部署与主题

| 指令 | 作用 |
| :--- | :--- |
| `nyxuri install [full\|config]` | 旧式整装流水线（配置 + 壁纸插件 + 钩子重放），或只同步配置 |
| `nyxuri update [--force\|--no-deploy] [--to <tag\|commit>]` | 更新源码，强制部署或跳过；`--to` 锁定版本 |
| `nyxuri theme [toggle\|dark\|light\|sync\|status [--json]]` | 切换或同步系统深浅主题；`status --json` 输出各探针分源状态 |
| `nyxuri shell [get\|set <noctalia\|nyxuri-shell> [bin_path]\|switch [<目标> [bin_path]]\|restart\|deps [-y]\|status [--json]]` | 查看或热切换桌面外壳插槽；`restart` 硬重启当前运行外壳；`deps` 检查/补装运行依赖；`status --json` 为机器可读视图（实验性） |
| `nyxuri tool [--exec\|--json] <动作>` | 解析工具动作（`launcher` / `translate` / `wallpaper-picker`）；`--exec` 执行，`--json` 输出 source/path/args |

---

## 供给

| 指令 | 作用 |
| :--- | :--- |
| `nyxuri deps [core]` | 核心依赖勾选单（常用软件安装已退役——装插件统一走 `nyxuri on <插件>`） |
| `nyxuri pkg <install\|upgrade\|remove\|search\|info\|installed>` | 包管理直通；搜索支持 `aur` / `pac` 前缀 |
| `nyxuri clean [-n] [--only <任务>]` | 缓存清理；`-n` 只预览 |

---

## 快照

| 指令 | 作用 |
| :--- | :--- |
| `nyxuri snapshot [备注]` | 保存当前配置快照 |
| `nyxuri snapshot list` | 查看快照列表 |
| `nyxuri snapshot delete [序号]` | 删除快照（未指定序号则可批量勾选） |
| `nyxuri rollback [序号] [--keep-custom]` | 恢复历史快照（可选保留自定义文件） |

---

## 系统

| 指令 | 作用 |
| :--- | :--- |
| `nyxuri doctor [插件] [--json] [--no-color] [--strict]` | 插件对账 + 依赖与系统健康检查 |
| `nyxuri bug` | 生成诊断报告 |
| `nyxuri test` | 开发者沙箱测试部署（不备份、保留 monitor.kdl） |
| `nyxuri uninstall [--all]` | 勾选式卸载——逐项选择清理内容；`--all` 跳过勾选直达全选（配置不归档） |
| `nyxuri help` | 显示命令行帮助与用法 |

---

## 已移除的旧命令（KM3.5）

`deploy` `backup` `restore` `purge` `recommended` `apps` `wp` `wallpapers`
`report` 与模块动词 `greeter` `fcitx` `gtk` `fisher` 已全部退役——调用即未知命令。
请改用插件动词（`on` / `off` / `use`）与状态动词（`snapshot` / `rollback` / `uninstall`）。
带插件参数的 `update` 与 `remove` 现属上方第三方插件动词；`preset` 与 `--preset` 已退役，分别由 `use` / `--form` 取代。

---

## Fish 终端助手

定义于 `plugins/fish/config.fish`：

| 指令 | 作用 |
| :--- | :--- |
| `proxy_on [port\|addr]` | 开启终端代理（默认 `127.0.0.1:7890`） |
| `proxy_off` | 清除代理环境变量 |
| `proxy_status` | 检查代理环境变量、连通性与 IP 归属 |
| `up` / `update` | `nyxuri pkg upgrade` 快捷入口 |
| `in [pkg]` | 安装软件包；无参数时自动打开 `se` |
| `se [keyword]` | 模糊搜索并安装软件包（支持 `aur` / `pac` 前缀） |
| `un [keyword]` | 模糊搜索并卸载已安装包 |
| `clean [-n]` | `nyxuri clean` 快捷入口（`-n` 仅预览） |
