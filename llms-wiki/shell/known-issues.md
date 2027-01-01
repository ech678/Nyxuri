# 已知问题与暂缓缺口

> Nyxuri Shell 完全处于开发阶段，已知问题较多，外观尚未开发，暂不推荐日常使用。
> 本页只记录「现在哪里是坏的」和「今天跳过了什么」；修一个勾一个，不修也不碍事。
> 架构契约见 [AGENTS.md](../../shell/AGENTS.md)，阶段计划见 [ROADMAP.md](../../ROADMAP.md)。

## 未修复 BUG

- [ ] **FloatingWindow `parentWindow` 在部分 Quickshell 构建上不可用**（2026-12-13，PR #190
  外部报告，待确认；2026-12-15 复核；2026-12-19 模板弹窗已改为页内展开，剩余 5 处）：贡献者环境对 5 处 `FloatingWindow` 的
  `parentWindow: root.parentModal` 赋值失败（network 窗 / banner 编辑器 /
  bezier 编辑器 / color picker / file picker），其本地以整行注释规避。钉版 Quickshell 0.3.2
  的 qmltypes 中该属性合法，本地未复现；`parentWindow` 也在 qs-rs 缺口清单中
  （见 [delayed-decisions.md](../delayed-decisions.md)）。主树维持赋值现状，不接受静默注释
  （`requiresParentWindow` 门控仍按存在父窗设计，注释掉赋值会让弹窗父子/模态行为无声回退）。
  再次撞见时先核对报告者 `qs --version` 与是否 qs-rs，再决定 existence-guard 还是属性正名。

- [ ] **Umbriel 1.1.0 `direct_scanout = true` 下全屏 XWayland + Vulkan/DLSS-G 游戏呈帧冻结至 ~4Hz**（2026-12-20，上游 [noctalia-dev/umbriel#1285](https://github.com/noctalia-dev/umbriel/issues/1285)，关联 `#1204`）：
  NVIDIA 620.85.02 + 10-bit 180Hz DP-2 下，全屏 XWayland 游戏（如终末地 `steam_app_default`）开启 DLSS-G 插帧并在零边框规则触发持续 `direct_scanout` 时，进入 3D 场景后画面定格（音频/盲操/GPU 负载正常，仅 `2 commits / 0.5s`）；即使设为 `tearing = false`、`vrr = "disabled"`、`hdr = "off"` 仍复现，仅 `output.<name>.direct_scanout = false` 可恢复（`88 commits / 0.5s`）。
  仓库已在 `7988f4fb` 收敛 `plugins/umbriel/rules.toml`（去掉强推 `tearing`/`hdr`，`vrr = "fullscreen"`）并在 `plugins/umbriel/monitor.toml` 补避坑注释；本机通过 `~/.config/umbriel/monitor.toml` 设 `direct_scanout = false` 规避。
  后续 Umbriel 发布新版本修复 `#1285` 后再复测放开 `direct_scanout = true`。

- [ ] **Umbriel 1.1.0 总览透明预览仍显示阴影框，待新版放开 `colors.overview.shadow`**（2027-01-01，上游 [noctalia-dev/umbriel#1210](https://github.com/noctalia-dev/umbriel/issues/1210)，PR `#1275` / `ad25449` 已合入 `main`）：
  在 `workspace_wallpaper = false`、`background_blur = false`、`workspace_background = "#00000000"` 下，空工作区预览仍会画出圆角阴影框。上游已改为新增可选键 `[colors.overview] shadow`（缺省回退 `colors.shadow`，无布尔开关）。
  `umbriel 1.1.0` 尚未包含该键，实测 `umbriel config validate` 会报 `unknown key colors.overview.shadow` 并使 `test_umbriel_blueprint_validates_with_installed_binary` 失败。
  等 Umbriel 下个正式版本发布后，同步补上 `shadow = "#00000000"`：`plugins/umbriel/colors.toml`、`plugins/theme/umbriel.toml`、`shell/plugins/umbriel/UmbrielConfigModel.js`（`overviewState` 与 `integrationPatch("overview")`），并更新 `tests/shell/compositors/test_umbriel_config_sync.py` 与 `tests/shell/compositors/test_umbriel_config_ipc.py`。

- [ ] **首次调用 `shell diagnostics` 会触发模板初始化并可能改写 `overrides.toml`**（2026-12-31 实机验证于 `b5a9bc1` 基线，移植后待实机复测）：
  在 `TemplateService` 尚未加载的会话调用 `qs ... ipc call shell diagnostics` 后，诊断读取
  `TemplateService.paletteError`/`mirrorError`/`renderErrors` 会实例化该单例并触发 `refresh()` →
  `PersonalizationConfig.discoverMatugenTemplates()` 对缺失模板 ID 调 `save()`；旧基线上把
  `[theme.matugenTemplates]`（全 false）及默认段写入状态目录的 `overrides.toml`（实测 275B → 886B），
  同时还会拉起模板列表进程。诊断应为只读，后续需把模板错误状态与诊断解耦（或避免发现阶段写默认项），
  并补回归测试。


## 基础设施缺口（快速上线时跳过，回来先做这些）

- [ ] **Sidebar 新增一方角色/卡片仍需少量组件落点**：角色/视图/关闭行为/弹窗抑制已由
  `SidebarPolicy` + `SidebarHostWindow` 表驱动，第三方面板可声明 `kinds=["sidebar"]` + `[sidebar]` 或
  `[[sidebars]]`（一插件多面板；`SidebarHostWindow.extensionPanels` + `SidebarPolicy.setExtensionRoles`，
  overview mask 通过面板可选 `blurBackgroundItems` 映射到扩展槽位 6..11）；但新增**一方**角色仍要在
  host 登记 QML `Component`、实现 `roleId`/`panelPresented` 等侧栏接口并补 overview mask 槽位（一方
  6 槽，2 角色 × 3 卡片），`GeneralSidebarPage` 的左右位置选择器仍逐角色落点（第三方扩展角色固定
  side、不参与设置位置选择器）。见 [extending](extending.md) §5。

- [ ] **service 监督为 Shell 进程内策略，不做 OS 级进程守护**：`[service]` 只监督已挂载 QML
  service 单元的 `readyProperty`/`errorProperty`，`maxRestarts`/`backoffMs` 可配；若插件需要独立进程
  常驻/崩溃拉起，应由插件自身或系统级 unit 管理，宿主不代管。见 [manifest-schema](../manifest-schema.md)。
- [ ] **第三方 bar widget 的 `palette`/`materialPill` 在 `capsuleGroup` 内不生效**：独立胶囊已按
  manifest 声明应用（`BarContent.getMaterialPillColor` / `BarLayoutEngine.shouldPaintMaterialPill`），
  但组内成员共用组的胶囊背景，颜色仍按内建 id 的 `groupTintBucket` 分桶，插件成员不参与 palette
  选择，也无法单独关闭 material 胶囊；需要声明调色/材质的插件 widget 应作为独立 lane 条目使用。
  见 [bar-config](bar-config.md) 与 [extending](extending.md) §5。

- [ ] **内置 bar widget 注册面仍多源同步**：`ui/BarWidgetCatalog.qml`、`services/bar/BarWidgetDefaults.js`、
  `plugins/bar/common/lib/BarWidgetFiles.js`、`plugins/bar/common/BarCapsulePaintPolicy.js` 及派生规则
  各维护一份内建 widget 元数据，新增/改名需要多处同步；本轮未合表。见 [bar-config](bar-config.md)。

- [ ] **插件/bar widget 运行期加载失败尚未进入诊断**：`PluginRegistry.pluginLoadFailed`/`localPluginChanged`
  与 bar widget `Loader` 失败仍主要停留在 `console.warn`，未汇总进 `ShellDiagnosticsService` 的
  `errors[]`/`failed_plugins`；`Settings`/`ShellPage`/`PluginsPage`/`ControlCenterWindow` 的诊断横幅
  也仍各自维护。本轮已把诊断归宿主并暴露 `hosts[]`，剩余失败面留待下一轮收敛。

## 已修复

已修复条目直接删除，不留历史归档；本页只保留当前坏项（`[x]` 条目 ≤10 条，由 `tests/test_ai_specs.py` 门禁）。
