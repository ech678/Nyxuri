---
name: fork-and-trim
description: >-
  Port or rewrite Nyxuri Shell widgets, services, or plugins from upstream
  reference trees (references/iNiR, Noctalia, end4, Clavis, Caelestia). Use
  whenever adapting mature upstream QML/JS code instead of writing from scratch.
---

# Fork & Trim（整抄再裁）

严禁从零手写残卷冒充整抄。凡有上游成熟实现，一律先物理复制原件再做减法适配。

## 步骤

1. **核对基线**：读 `llms-wiki/shell/references.md`，确认 `references/` 对应上游树与提交版本存在。
2. **物理整抄**：用 `cp` 将上游原件全量复制到目标目录建立基线，保留原版防崩溃与进程守护逻辑。
3. **定向适配（M3E 换血）**：
   - 先读 `m3-expressive` Skill（`.agents/skills/m3-expressive/SKILL.md`）查精确官方规格。
   - 设计代币与反馈：剥离上游私有圆角/间距/动画/预混合 hover 色，统一换接 `M3Tokens`、`M3Motion`、`M3Surface`、`M3StateLayer`（动效用 `M3SpatialAnim`/`M3EffectsAnim`/`M3ColorAnim`，嵌套圆角走 `M3Tokens.innerRadius()`）。
   - 宿主与配置：替换为 `CompositorDriver`、`PersonalizationConfig`、`I18n` 与 `ActionGateway`。
4. **做减法清理**：删掉上游死方言、未消费属性、悬空 import 与无消费者后台（遵守五层架构与按需加载）。
5. **验收**：按 `ui-verify` 自审视觉/运行态（含 `test_m3e_design_gates.py` 门禁），最后跑 `python3 -m tests.check`。
