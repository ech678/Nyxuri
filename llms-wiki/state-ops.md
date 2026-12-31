# State Ops — 快照生命周期与勾选式卸载

> 状态域两件事：snapshot（30 个滚动快照，防灾回滚点）与 uninstall（勾选式清理）。
> 更新/安装前自动快照有 Notice 路径；中断 swap 恢复与 append-only 只读日志见下方快照/CLI 说明。
> 源码：`nyxuri/host/backup.py`、`nyxuri/host/uninstall.py`；CLI 动词见
> [operation-map](operation-map.md)。

---

# 快照（snapshot / rollback）

## 快照存储拓扑

所有状态信息放在 Nyxuri 自己的目录内，不在 `~/.config/` 根目录散放元数据：

```
~/.config/nyxuri/backups/
├── snapshot_20260912_140000/
│   ├── niri/
│   ├── kitty/
│   └── noctalia/
└── pre_rollback_20260912_143000/
```

## 核心机制

### 1. 自动容量修剪 (Prune)
- **硬限制**：`MAX_SNAPSHOTS = 30`。
- 每次创建新快照后，按时间戳升序排序，自动删除最旧的历史快照，防止磁盘无限膨胀。
- **保护机制**：支持传入 `protected_snapshot`，当前正在操作的目标快照绝不被意外 prune。

### 2. 回滚前自保 (Pre-rollback Safety)
执行 `rollback_configs()` 从历史快照还原配置之前，引擎会**强制为当前实机配置生成一份 `pre_rollback_` 快照**。回滚错版本时，可以从这份快照恢复回滚前的配置。

### 3. 精确恢复与参数化保留模式 (Preserve Custom Contract, #56)
调用 `atomic_replace_item` 执行回滚还原时，默认传入 `preserve_custom=False`：
- 回滚默认还原快照当时的状态，不混入之后新增的自定义文件，确保还原一致性。
- 参数化显式保留（#56）：若用户显式指定 `--keep-custom`，则保留当前实机侧产生的 `*__custom__*` 自定义文件并在终端明确提示，兼顾灵活性与安全性。
- 回滚同样不走所有权 carry（#139）：裸调用默认 `carry=False`，受管文件精确还原快照内容，不保留实机侧偏离快照的改动（回滚前已有 `pre_rollback_` 快照兜底）。

创建成功路径由 CLI 打印；`update`/`install` 的部署前自动快照路径进入完成摘要 Notice；中断 swap 在下一个非只读启动由 `workflows.recover_startup_swaps()` 恢复并提示目标路径与 `install.log`。只读/无锁命令以 append-only 方式写 `install.log`（不轮转、不写会话头、不拿全局锁）。

## CLI 接口

```bash
nyxuri snapshot [note]                  # 创建新快照并打印路径
nyxuri snapshot list                    # 列出所有可用快照（带序号与时间）
nyxuri snapshot delete [index]          # 删除指定序号的快照
nyxuri rollback [index] [--keep-custom] # 回滚到指定快照（默认精确恢复，可选显式保留自定义配置）
```


---

# 卸载（uninstall）

## 勾选清单

默认勾选 = 归档配置（`configs`）+ 删 CLI（`cli`）+ 已启用且声明生命周期钩子的插件。其余默认不勾。

```
用户配置          Nyxuri 自身        已启用且声明钩子的插件（动态发现）
[✓] configs       [✓] cli            [✓] <uid>  (post_install / post_remove)
[ ] nyx_dir       [ ] state
[ ] archives      [ ] cache
[ ] wallpapers
```

插件项只列出当前已启用且声明 `post_install` / `post_remove` 的插件；没有固定 `HOOK_PLUGINS` 常量。

## CLI 适配

- `nyxuri uninstall`（无参）→ 交互勾选清单（默认 standard 范围）
- `nyxuri uninstall`（无参）→ 交互勾选清单（默认勾选如上）
- `nyxuri uninstall --all` → 跳过勾选、全选 + 确认（配置不归档；旧 `standard` / `restore` / `purge` 模式已退役）
- 非交互式（管道，非 TTY）→ 同一套默认勾选 + 归档配置
- 检测到 system 模式 → 清单末尾提示"源码包归 pacman 管，完全卸载请再跑 `sudo pacman -R nyxuri-git`"
- `data_dir`（`~/.local/share/nyxuri`：第三方插件、仓库缓存、trash）不在卸载清单内；需要时手动删除

## 插件钩子

卸载时先动态发现“已启用且声明了 `post_install`/`post_remove` 钩子”的插件，勾选后统一经 `engine.plugin_off(uid, cascade=True)` 调度执行其专属清理钩子；没有固定 `HOOK_PLUGINS` 常量。

钩子失败会写入 `Step.hook_failed`，由 `steps_succeeded()` 计入失败：CLI 非零退出、TUI 标 fail，并保留 off 明细与 Vault 路径（不会静默继续删除）。

## 卸载执行顺序

```
1. 插件钩子清理 FIRST   已启用且声明钩子的插件执行 plugin_off
                        （fcitx 读 state_dir 的 .prev 备份；greeter 的 sudo 在这步）
2. configs              归档后删（交互）/ 直接删（--all）
3. nyx_dir              ~/.config/nyxuri/（快照 + 用户形态）
4. archives             只删预存的 Nyxuri_archive_*（保护 step 2 刚建的归档）
5. wallpapers           <XDG 图片目录>/Wallpapers/（如 ~/图片/Wallpapers，经 get_pics_dir 解析；读 .nyxuri-managed.json 仅清理受管壁纸，绝不误伤用户私人壁纸）
6. cli                  ~/.local/bin/nyxuri
7. state                ~/.local/state/nyxuri/（AFTER 插件钩子）
8. cache                ~/.cache/nyxuri/
```

**核心时序**：插件恢复先于 `~/.config/nyxuri/` 删除——fcitx 的 classicui/quickphrase 恢复要读 state_dir/nyx_dir 里的备份，备份目录必须活到插件恢复完成之后。删 Nyxuri dir 永远排在所有插件钩子之后。

> greeter（sudo / 系统领地）在 step 1（插件钩子阶段），技术上早于用户领地删除（step 2-8）。这优先满足钩子先于 nyx_dir 删除的原则；sudo 若失败时用户领地尚未删，反而更安全（未破坏用户环境，可重试）。
