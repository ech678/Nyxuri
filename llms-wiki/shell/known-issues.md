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


## 基础设施缺口（快速上线时跳过，回来先做这些）

（当前无登记项。）

## 已修复

历史已修复记录已归档至 [shell-fixed-issues](../archive/shell-fixed-issues.md)（本页 `[x]` 条目超 10 条时触发除草，由 `tests/test_ai_specs.py` 门禁）。
