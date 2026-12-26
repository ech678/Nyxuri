# Orbit Translate — 外迁工具边界

> 划词翻译浮窗独立于 Nyxuri：开发、测试、CI、issue、文档在上游
> [WALKERKILLER/orbit-translate](https://github.com/WALKERKILLER/orbit-translate)
> （R0-5 取消自带；PDF 划词问题随迁上游 issue #1）。S1-4 起上游声明 `manifest.toml`，
> 由 `nyxuri add <repo-url>`（裸名 `orbit-translate`）直接接管，物理落位于 Nyxuri
> 数据域 `~/.local/share/nyxuri/plugins/orbit-translate/`。

## Nyxuri 接线契约（S1-4 终态）

- 插件管理：`nyxuri add <git-url>`、`nyxuri on orbit-translate`。
- 网关动态解析：`Alt+E` → `binds.kdl` → `shell-action.sh translate` 经共享 resolver
  （`nyxuri/host/tools.py`，`nyxuri tool` CLI）优先解析启用插件的 `[[tools]]` 声明；上游尚未声明
  `[[tools]]` 时走 deprecated 的 legacy 目录名回退（`~/.local/share/nyxuri/plugins/` 或老安装
  `~/.config/noctalia/tools/`），最后回退 `PATH`。迁移到 manifest 声明只需在上游 manifest 增加
  `[[tools]]`（`action = "translate"`、`entry = "orbit-translate.py"`）。
- Orbit 菜单 `translate` 项 → `niri-scratch-toggle.sh` → 经同一共享 resolver 寻路（未命中时保留
  `~/.config/noctalia/tools/orbit-translate.py` 兼容兜底）→ 设置 TUI（动态寻路交付 Kitty 浮窗）。
- 巡检与诊断：`nyxuri doctor` 动态巡检插件脚本执行权限，并校验 GtkLayerShell 环境。

工具未安装时动作失败但不影响其他功能，装回即恢复。Nyxuri 侧接线与配置边界以本页与
[config-boundary](../config-boundary.md) 为准，测试钉在
`tests/shell/runtime/test_shell_switcher.py`、`tests/system/test_action_tools.py`、
`tests/system/test_config_scripts.py` 与 `tests/system/test_orbit_translate_pipeline.py`。
